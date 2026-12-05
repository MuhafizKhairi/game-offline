param(
    [string]$XapkPath = "",
    [string]$OutputDir = "",
    [string]$FilterPrefix = "" # Contoh: "temp/", "proto/", "i18n/ids/", "audio/voice/", atau kosongkan untuk ekstrak semua
)
if (-not $XapkPath) { $XapkPath = Join-Path $PSScriptRoot "Monkey+King_+Arena+of+Heroes_3.5.52_APKPure.xapk" }
if (-not $OutputDir) { $OutputDir = Join-Path $PSScriptRoot "extracted_assets" }

$code = @"
using System;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Security.Cryptography;

public class XapkAssetUnpacker {
    public static void Unpack(string xapkPath, string outDir, string filterPrefix) {
        int extractedCount = 0;
        using (var md5 = MD5.Create())
        using (var zip = ZipFile.OpenRead(xapkPath)) {
            var assetEntry = zip.GetEntry("install_time_asset_pack.apk");
            if (assetEntry == null) throw new Exception("install_time_asset_pack.apk not found in XAPK");

            using (var assetZip = new ZipArchive(assetEntry.Open(), ZipArchiveMode.Read)) {
                for (int i = 0; i <= 21; i++) {
                    string pkgName = string.Format("assets/base.assets{0:D3}", i);
                    var e = assetZip.GetEntry(pkgName);
                    if (e == null) continue;

                    Console.WriteLine(string.Format("Reading {0} ({1:N0} bytes)...", pkgName, e.Length));
                    byte[] buf = new byte[e.Length];
                    using (var s = e.Open()) {
                        int total = 0;
                        while (total < buf.Length) {
                            int r = s.Read(buf, total, buf.Length - total);
                            if (r <= 0) break;
                            total += r;
                        }
                    }

                    int limit = buf.Length - 32;
                    int pos = 24;
                    while (pos + 32 <= limit) {
                        uint h0 = BitConverter.ToUInt32(buf, pos + 0); // isCompressed (offset +0x10 in desc)
                        uint h1 = BitConverter.ToUInt32(buf, pos + 4);
                        uint h2 = BitConverter.ToUInt32(buf, pos + 8); // isEncrypted (offset +0x14 in desc)
                        uint h5 = BitConverter.ToUInt32(buf, pos + 20);
                        uint h6 = BitConverter.ToUInt32(buf, pos + 24);
                        uint h7 = BitConverter.ToUInt32(buf, pos + 28);

                        uint entryOff = h1 + (~h5);
                        if (entryOff != (uint)pos) break;
                        uint dataSize = h6 + (~h5);
                        uint nameLen = h7 + (~h5);
                        if (nameLen > 300 || pos + 32 + nameLen + 1 + dataSize > limit + 32) break;

                        string name = Encoding.ASCII.GetString(buf, pos + 32, (int)nameLen);
                        int dataStart = pos + 32 + (int)nameLen + 1;

                        if (string.IsNullOrEmpty(filterPrefix) || name.StartsWith(filterPrefix, StringComparison.OrdinalIgnoreCase)) {
                            int val1 = BitConverter.ToInt32(buf, dataStart);
                            int val2 = BitConverter.ToInt32(buf, dataStart + 4);
                            int payloadLen = (int)dataSize - 8;
                            byte[] payload = new byte[payloadLen];
                            Array.Copy(buf, dataStart + 8, payload, 0, payloadLen);

                            if (h2 == 1) {
                                string seed = string.Format("k={0}s={1}YFdjRYXNEYSIcOGhNcHimxjuKwpvrsRe", val1, val2);
                                byte[] hash = md5.ComputeHash(Encoding.ASCII.GetBytes(seed));
                                var sb = new StringBuilder(32);
                                foreach (byte b in hash) sb.Append(b.ToString("x2"));
                                byte[] keyBytes = Encoding.ASCII.GetBytes(sb.ToString().Substring(0, 16));
                                payload = XxteaDecrypt(payload, keyBytes);
                            }

                            if (h0 == 1 && payload != null && payload.Length > 2) {
                                using (var ms = new MemoryStream(payload, 2, payload.Length - 2))
                                using (var ds = new DeflateStream(ms, CompressionMode.Decompress))
                                using (var outMs = new MemoryStream()) {
                                    ds.CopyTo(outMs);
                                    payload = outMs.ToArray();
                                }
                            }

                            if (payload != null) {
                                string fullOut = Path.Combine(outDir, name.Replace('/', Path.DirectorySeparatorChar));
                                Directory.CreateDirectory(Path.GetDirectoryName(fullOut));
                                File.WriteAllBytes(fullOut, payload);
                                extractedCount++;
                            }
                        }

                        pos = dataStart + (int)dataSize;
                    }
                }
            }
        }
        Console.WriteLine(string.Format("Done! Extracted {0:N0} files to {1}", extractedCount, outDir));
    }

    static byte[] XxteaDecrypt(byte[] data, byte[] key) {
        if (data.Length == 0) return data;
        uint[] v = ToUInt32Array(data, false);
        uint[] k = ToUInt32Array(key, false);
        int n = v.Length - 1;
        if (n < 1) return data;
        uint z = v[n], y = v[0], delta = 0x9E3779B9, sum, e;
        int p, q = 6 + 52 / (n + 1);
        sum = (uint)(q * delta);
        while (sum != 0) {
            e = (sum >> 2) & 3;
            for (p = n; p > 0; p--) {
                z = v[p - 1];
                y = v[p] -= (((z >> 5) ^ (y << 2)) + ((y >> 3) ^ (z << 4))) ^ ((sum ^ y) + (k[(p & 3) ^ e] ^ z));
            }
            z = v[n];
            y = v[0] -= (((z >> 5) ^ (y << 2)) + ((y >> 3) ^ (z << 4))) ^ ((sum ^ y) + (k[(p & 3) ^ e] ^ z));
            sum -= delta;
        }
        return ToByteArray(v, true);
    }

    static uint[] ToUInt32Array(byte[] data, bool includeLength) {
        int length = data.Length;
        int n = (((length & 3) == 0) ? (length >> 2) : ((length >> 2) + 1));
        uint[] result = new uint[includeLength ? n + 1 : n];
        if (includeLength) result[n] = (uint)length;
        for (int i = 0; i < length; i++) result[i >> 2] |= (uint)data[i] << ((i & 3) << 3);
        return result;
    }

    static byte[] ToByteArray(uint[] data, bool includeLength) {
        int n = data.Length << 2;
        if (includeLength) {
            int m = (int)data[data.Length - 1];
            if (m < n - 7 || m > n - 4) return null;
            n = m;
        }
        byte[] result = new byte[n];
        for (int i = 0; i < n; i++) result[i] = (byte)((data[i >> 2] >> ((i & 3) << 3)) & 0xff);
        return result;
    }
}
"@

Add-Type -TypeDefinition $code -ReferencedAssemblies System.IO.Compression, System.IO.Compression.FileSystem
[XapkAssetUnpacker]::Unpack($XapkPath, $OutputDir, $FilterPrefix)
