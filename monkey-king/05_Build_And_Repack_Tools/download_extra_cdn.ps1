param(
    [ValidateSet("base_hotpatch", "extra_base", "extra_hotpatch", "all")]
    [string]$Target = "base_hotpatch",
    [string]$OutputDir = ""
)
if (-not $OutputDir) { $OutputDir = Join-Path (Split-Path $PSScriptRoot -Parent) "04_Extra_CDN_Assets" }

# URL CDN Resmi (Ditemukan dari endpoint ConfigManager sea-opresty.monkeykingaoh.com)
$urls = @{
    "base_hotpatch"  = @{
        Url  = "http://cdn-sea.monkeykingaoh.com/international/update_base/3.5.70/3.5.52_3.5.70.sha"
        File = "3.5.52_3.5.70_base_update.sha"
        Size = 54502575
        Desc = "Update Base 3.5.52 -> 3.5.70 (~52 MB)"
    }
    "extra_base"     = @{
        Url  = "https://cdn-sea.monkeykingaoh.com/international/extra/2.1.99/extra.assets"
        File = "extra.assets"
        Size = 2051023083
        Desc = "Extra Expansion Pack Base v2.1.99 (~1.91 GB - Sisa 387 Animasi Spine Hero/Skin/Monster)"
    }
    "extra_hotpatch" = @{
        Url  = "http://cdn-sea.monkeykingaoh.com/international/update_extra/3.5.70/1.4.0_3.5.70.sha"
        File = "1.4.0_3.5.70_extra_update.sha"
        Size = 1852153673
        Desc = "Update Extra Pack -> 3.5.70 (~1.72 GB)"
    }
}

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

$code = @"
using System;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Security.Cryptography;

public class ExtraPackExtractor {
    public static void ExtractPack(string packFilePath, string extractDir) {
        if (!File.Exists(packFilePath)) {
            Console.WriteLine("File not found: " + packFilePath);
            return;
        }
        Directory.CreateDirectory(extractDir);
        byte[] buf = File.ReadAllBytes(packFilePath);

        // Cek apakah formatnya ZIP (PK\x03\x04) atau Cocos2d PackageFile
        if (buf.Length > 4 && buf[0] == 0x50 && buf[1] == 0x4B && buf[2] == 0x03 && buf[3] == 0x04) {
            Console.WriteLine("Detected ZIP archive format, extracting...");
            ZipFile.ExtractToDirectory(packFilePath, extractDir);
            Console.WriteLine("Extracted ZIP to " + extractDir);
            return;
        }

        Console.WriteLine("Detected Cocos2d Custom PackageFile format (XXTEA + Zlib), unpacking...");
        int limit = buf.Length - 32;
        int pos = 24;
        int count = 0;
        using (var md5 = MD5.Create()) {
            while (pos + 32 <= limit) {
                uint h0 = BitConverter.ToUInt32(buf, pos + 0);
                uint h1 = BitConverter.ToUInt32(buf, pos + 4);
                uint h2 = BitConverter.ToUInt32(buf, pos + 8);
                uint h5 = BitConverter.ToUInt32(buf, pos + 20);
                uint h6 = BitConverter.ToUInt32(buf, pos + 24);
                uint h7 = BitConverter.ToUInt32(buf, pos + 28);

                uint entryOff = h1 + (~h5);
                if (entryOff != (uint)pos) break;
                uint dataSize = h6 + (~h5);
                uint nameLen = h7 + (~h5);
                if (nameLen > 300 || pos + 32 + nameLen + 1 + dataSize > limit + 32) break;

                string origPath = Encoding.UTF8.GetString(buf, pos + 32, (int)nameLen);
                int dataStart = pos + 32 + (int)nameLen + 1;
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
                    using (var outMs = new MemoryStream(val1 > 0 ? val1 : 4096)) {
                        ds.CopyTo(outMs);
                        payload = outMs.ToArray();
                    }
                }

                if (payload != null) {
                    string safePath = origPath.Replace('?', '_').Replace(':', '_');
                    string fullOut = Path.Combine(extractDir, safePath.Replace('/', Path.DirectorySeparatorChar));
                    Directory.CreateDirectory(Path.GetDirectoryName(fullOut));
                    File.WriteAllBytes(fullOut, payload);
                    count++;
                }
                pos = dataStart + (int)dataSize;
            }
        }
        Console.WriteLine(string.Format("Done! Extracted {0:N0} files to {1}", count, extractDir));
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

$keysToRun = if ($Target -eq "all") { @("base_hotpatch", "extra_base", "extra_hotpatch") } else { @($Target) }

foreach ($k in $keysToRun) {
    $info = $urls[$k]
    $outFile = Join-Path $OutputDir $info.File
    Write-Output "Downloading [$k] $($info.Desc) ..."
    Write-Output "  URL: $($info.Url)"
    & curl.exe -L -C - -o $outFile $info.Url
    if (Test-Path $outFile) {
        $extractSub = Join-Path $OutputDir ("extracted_" + $k)
        [ExtraPackExtractor]::ExtractPack($outFile, $extractSub)
    }
}
