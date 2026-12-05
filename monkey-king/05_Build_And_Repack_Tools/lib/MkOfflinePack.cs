// =============================================================================
// MkOfflinePack.cs - library bersama untuk repack_modified_lua.ps1 & build_rog_offline_package.ps1
// (dimuat lewat Add-Type di Windows PowerShell 5.1 -> hanya sintaks C# 5)
//
//  * Crypto     : rumus cocos2d::abc (Zlib 78 9C + XXTEA, key = MD5("k=<k>s=<s>" + SECRET)[0..16])
//  * PackInfo   : pembaca cocos2d::PackageFile (base.assetsNNN / extra.assets)
//  * PackWriter : penulis PackageFile (header 24 B, entri 32 B ter-obfuscate, footer 32 B)
//  * StoredZip  : penulis ZIP "stored" (tanpa kompresi) untuk split APK asset pack
//  * LuaCheck   : pemeriksa sintaks Lua 5.2+ yang tidak didukung LuaJIT/Lua 5.1 di game
//
// Format entri PackageFile (uint32 h[8], key = h[5], nk = ~key):
//   h0 = isCompressed (1)      h1 = entryOffset - nk     h2 = isEncrypted (1)
//   h3 = totalSize - nk        h4 = 0                     h5 = key (acak)
//   h6 = dataSize - nk         h7 = nameLen - nk
//   lalu nama UTF-8 + '\0', lalu payload: int32 k (ukuran asli), int32 s (salt), XXTEA(zlib(data))
// Footer 32 byte: uint32[4] (EOF-16) = jumlah file; field lain disalin apa adanya dari pack asli.
// =============================================================================
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Security.Cryptography;
using System.Text;

namespace MkOffline
{
    public static class Crypto
    {
        public const string Secret = "YFdjRYXNEYSIcOGhNcHimxjuKwpvrsRe";
        const uint Delta = 0x9E3779B9;

        public static byte[] Key16(int k, int s)
        {
            string seed = "k=" + k.ToString(CultureInfo.InvariantCulture) + "s=" + s.ToString(CultureInfo.InvariantCulture) + Secret;
            using (MD5 md5 = MD5.Create())
            {
                byte[] h = md5.ComputeHash(Encoding.ASCII.GetBytes(seed));
                StringBuilder sb = new StringBuilder(32);
                foreach (byte b in h) sb.Append(b.ToString("x2"));
                return Encoding.ASCII.GetBytes(sb.ToString().Substring(0, 16));
            }
        }

        static uint[] ToU32(byte[] data, bool includeLength)
        {
            int len = data.Length;
            int n = ((len & 3) == 0) ? (len >> 2) : ((len >> 2) + 1);
            uint[] r = new uint[includeLength ? n + 1 : n];
            if (includeLength) r[n] = (uint)len;
            for (int i = 0; i < len; i++) r[i >> 2] |= (uint)data[i] << ((i & 3) << 3);
            return r;
        }

        static byte[] ToBytes(uint[] v, bool includeLength)
        {
            int n = v.Length << 2;
            if (includeLength)
            {
                int m = (int)v[v.Length - 1];
                if (m < n - 7 || m > n - 4) return null;
                n = m;
            }
            byte[] r = new byte[n];
            for (int i = 0; i < n; i++) r[i] = (byte)(v[i >> 2] >> ((i & 3) << 3));
            return r;
        }

        static uint[] FixKey(byte[] key)
        {
            uint[] k = ToU32(key, false);
            if (k.Length < 4) Array.Resize(ref k, 4);
            return k;
        }

        static uint MX(uint sum, uint y, uint z, int p, uint e, uint[] k)
        {
            return (((z >> 5) ^ (y << 2)) + ((y >> 3) ^ (z << 4))) ^ ((sum ^ y) + (k[(p & 3) ^ e] ^ z));
        }

        // XXTEA "includeLength" (sama dengan xxtea_encrypt cocos2d-x / abc_encrypt)
        public static byte[] XxteaEncrypt(byte[] data, byte[] key)
        {
            if (data.Length == 0) return data;
            uint[] v = ToU32(data, true);
            uint[] k = FixKey(key);
            int n = v.Length - 1;
            uint z = v[n], y, sum = 0, e;
            int p, q = 6 + 52 / (n + 1);
            unchecked
            {
                while (q-- > 0)
                {
                    sum += Delta;
                    e = (sum >> 2) & 3;
                    for (p = 0; p < n; p++)
                    {
                        y = v[p + 1];
                        z = v[p] += MX(sum, y, z, p, e, k);
                    }
                    y = v[0];
                    z = v[n] += MX(sum, y, z, p, e, k);
                }
            }
            return ToBytes(v, false);
        }

        public static byte[] XxteaDecrypt(byte[] data, byte[] key)
        {
            if (data.Length == 0) return data;
            uint[] v = ToU32(data, false);
            uint[] k = FixKey(key);
            int n = v.Length - 1;
            if (n < 1) return null;
            uint z, y = v[0], sum, e;
            int p, q = 6 + 52 / (n + 1);
            unchecked
            {
                sum = (uint)(q * Delta);
                while (sum != 0)
                {
                    e = (sum >> 2) & 3;
                    for (p = n; p > 0; p--)
                    {
                        z = v[p - 1];
                        y = v[p] -= MX(sum, y, z, p, e, k);
                    }
                    z = v[n];
                    y = v[0] -= MX(sum, y, z, 0, e, k);
                    sum -= Delta;
                }
            }
            return ToBytes(v, true);
        }

        public static uint Adler32(byte[] data)
        {
            uint a = 1, b = 0;
            int i = 0, len = data.Length;
            while (len > 0)
            {
                int t = len < 3800 ? len : 3800;
                len -= t;
                while (t-- > 0) { a += data[i++]; b += a; }
                a %= 65521; b %= 65521;
            }
            return (b << 16) | a;
        }

        public static byte[] ZlibCompress(byte[] raw)
        {
            using (MemoryStream ms = new MemoryStream())
            {
                ms.WriteByte(0x78); ms.WriteByte(0x9C);
                using (DeflateStream ds = new DeflateStream(ms, CompressionLevel.Optimal, true))
                {
                    ds.Write(raw, 0, raw.Length);
                }
                uint ad = Adler32(raw);
                ms.WriteByte((byte)(ad >> 24)); ms.WriteByte((byte)(ad >> 16));
                ms.WriteByte((byte)(ad >> 8)); ms.WriteByte((byte)ad);
                return ms.ToArray();
            }
        }

        public static byte[] ZlibDecompress(byte[] z, int expected)
        {
            if (z == null || z.Length < 6 || z[0] != 0x78) throw new InvalidDataException("bukan stream zlib");
            byte[] outb;
            using (MemoryStream ms = new MemoryStream(z, 2, z.Length - 6))
            using (DeflateStream ds = new DeflateStream(ms, CompressionMode.Decompress))
            using (MemoryStream o = new MemoryStream(expected > 0 ? expected : 4096))
            {
                ds.CopyTo(o);
                outb = o.ToArray();
            }
            uint want = ((uint)z[z.Length - 4] << 24) | ((uint)z[z.Length - 3] << 16) | ((uint)z[z.Length - 2] << 8) | z[z.Length - 1];
            if (Adler32(outb) != want) throw new InvalidDataException("adler32 zlib tidak cocok");
            return outb;
        }

        // payload entri = int32 k + int32 s + XXTEA(zlib(raw))
        public static byte[] EncodePayload(byte[] raw, int salt)
        {
            byte[] z = ZlibCompress(raw);
            byte[] c = XxteaEncrypt(z, Key16(raw.Length, salt));
            byte[] o = new byte[8 + c.Length];
            BitConverter.GetBytes(raw.Length).CopyTo(o, 0);
            BitConverter.GetBytes(salt).CopyTo(o, 4);
            Buffer.BlockCopy(c, 0, o, 8, c.Length);
            return o;
        }

        public static byte[] DecodePayload(byte[] payload)
        {
            int k = BitConverter.ToInt32(payload, 0);
            int s = BitConverter.ToInt32(payload, 4);
            byte[] c = new byte[payload.Length - 8];
            Buffer.BlockCopy(payload, 8, c, 0, c.Length);
            byte[] z = XxteaDecrypt(c, Key16(k, s));
            if (z == null) throw new InvalidDataException("XXTEA: panjang hasil dekripsi tidak valid");
            byte[] raw = ZlibDecompress(z, k);
            if (raw.Length != k) throw new InvalidDataException("ukuran asli != k");
            return raw;
        }

        // Uji byte-exact: dekripsi payload asli lalu enkripsi ulang dengan k/s yang sama
        public static bool ReencryptMatches(byte[] payload)
        {
            int k = BitConverter.ToInt32(payload, 0);
            int s = BitConverter.ToInt32(payload, 4);
            byte[] c = new byte[payload.Length - 8];
            Buffer.BlockCopy(payload, 8, c, 0, c.Length);
            byte[] key = Key16(k, s);
            byte[] z = XxteaDecrypt(c, key);
            if (z == null) return false;
            ZlibDecompress(z, k);
            byte[] again = XxteaEncrypt(z, key);
            if (again.Length != c.Length) return false;
            for (int i = 0; i < c.Length; i++) if (again[i] != c[i]) return false;
            return true;
        }

        public static string Sha256Hex(byte[] data)
        {
            using (SHA256 h = SHA256.Create())
            {
                StringBuilder sb = new StringBuilder(64);
                foreach (byte b in h.ComputeHash(data)) sb.Append(b.ToString("x2"));
                return sb.ToString();
            }
        }
    }

    // -------------------------------------------------------------------------
    // Sumber payload entri
    // -------------------------------------------------------------------------
    public interface IPayload
    {
        long Length { get; }
        void CopyTo(Stream dst);
        byte[] ReadAll();
        string Describe();
    }

    public class BytesPayload : IPayload
    {
        readonly byte[] data; readonly string desc;
        public BytesPayload(byte[] data, string desc) { this.data = data; this.desc = desc; }
        public long Length { get { return data.Length; } }
        public void CopyTo(Stream dst) { dst.Write(data, 0, data.Length); }
        public byte[] ReadAll() { return data; }
        public string Describe() { return desc; }
    }

    public class FileRangePayload : IPayload
    {
        readonly string path; readonly long pos; readonly long len;
        public FileRangePayload(string path, long pos, long len) { this.path = path; this.pos = pos; this.len = len; }
        public long Length { get { return len; } }
        public void CopyTo(Stream dst)
        {
            using (FileStream fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 16))
            {
                fs.Position = pos;
                Util.CopyExact(fs, dst, len);
            }
        }
        public byte[] ReadAll()
        {
            using (MemoryStream ms = new MemoryStream((int)len)) { CopyTo(ms); return ms.ToArray(); }
        }
        public string Describe() { return path + "@" + pos; }
    }

    public class ZipEntryPayload : IPayload
    {
        readonly ZipArchiveEntry entry;
        public ZipEntryPayload(ZipArchiveEntry e) { entry = e; }
        public long Length { get { return entry.Length; } }
        public void CopyTo(Stream dst) { using (Stream s = entry.Open()) Util.CopyExact(s, dst, entry.Length); }
        public byte[] ReadAll() { using (MemoryStream ms = new MemoryStream((int)entry.Length)) { CopyTo(ms); return ms.ToArray(); } }
        public string Describe() { return "zip:" + entry.FullName; }
    }

    public static class Util
    {
        public static void CopyExact(Stream src, Stream dst, long len)
        {
            byte[] buf = new byte[1 << 20];
            long left = len;
            while (left > 0)
            {
                int n = src.Read(buf, 0, (int)Math.Min(buf.Length, left));
                if (n <= 0) throw new EndOfStreamException("sumber terpotong (sisa " + left + " byte)");
                dst.Write(buf, 0, n);
                left -= n;
            }
        }

        public static bool BytesEqual(byte[] a, byte[] b)
        {
            if (a == null || b == null || a.Length != b.Length) return false;
            for (int i = 0; i < a.Length; i++) if (a[i] != b[i]) return false;
            return true;
        }
    }

    // -------------------------------------------------------------------------
    // Pembaca PackageFile
    // -------------------------------------------------------------------------
    public class PackEntry
    {
        public string Name;
        public long Pos;
        public uint Total, Key, H0, H2, H4, DataSize, NameLen;
        public long DataPos;
    }

    public class PackInfo
    {
        public string Path;
        public long Length;
        public byte[] Header = new byte[24];
        public byte[] Footer = new byte[32];
        public uint FooterCount;
        public List<PackEntry> Entries = new List<PackEntry>();
        public Dictionary<string, PackEntry> ByName = new Dictionary<string, PackEntry>(StringComparer.Ordinal);

        public static PackInfo Read(string path)
        {
            PackInfo pi = new PackInfo();
            pi.Path = path;
            using (FileStream fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 16))
            {
                pi.Length = fs.Length;
                ReadFull(fs, pi.Header, 24);
                fs.Position = fs.Length - 32;
                ReadFull(fs, pi.Footer, 32);
                pi.FooterCount = BitConverter.ToUInt32(pi.Footer, 16);
                long limit = fs.Length - 32;
                long pos = 24;
                byte[] h = new byte[32];
                byte[] nameBuf = new byte[1024];
                while (pos + 32 <= limit)
                {
                    fs.Position = pos;
                    ReadFull(fs, h, 32);
                    uint[] w = new uint[8];
                    for (int i = 0; i < 8; i++) w[i] = BitConverter.ToUInt32(h, i * 4);
                    uint nk = ~w[5];
                    uint off = unchecked(w[1] + nk);
                    if (off != (uint)pos) throw new InvalidDataException(path + ": rantai entri rusak di offset " + pos);
                    PackEntry e = new PackEntry();
                    e.Pos = pos; e.Key = w[5]; e.H0 = w[0]; e.H2 = w[2]; e.H4 = w[4];
                    e.Total = unchecked(w[3] + nk);
                    e.DataSize = unchecked(w[6] + nk);
                    e.NameLen = unchecked(w[7] + nk);
                    if (e.NameLen > 1000 || e.Total != 32 + e.NameLen + 1 + e.DataSize)
                        throw new InvalidDataException(path + ": header entri tidak konsisten di offset " + pos);
                    ReadFull(fs, nameBuf, (int)e.NameLen + 1);
                    e.Name = Encoding.UTF8.GetString(nameBuf, 0, (int)e.NameLen);
                    e.DataPos = pos + 32 + e.NameLen + 1;
                    pi.Entries.Add(e);
                    if (!pi.ByName.ContainsKey(e.Name)) pi.ByName[e.Name] = e;
                    pos += e.Total;
                }
                if (pos != limit) throw new InvalidDataException(path + ": entri terakhir tidak berakhir tepat di footer");
                if (pi.FooterCount != (uint)pi.Entries.Count)
                    throw new InvalidDataException(path + ": footer count " + pi.FooterCount + " != entri " + pi.Entries.Count);
            }
            return pi;
        }

        public byte[] ReadPayload(PackEntry e)
        {
            using (FileStream fs = new FileStream(Path, FileMode.Open, FileAccess.Read, FileShare.Read))
            {
                fs.Position = e.DataPos;
                byte[] b = new byte[e.DataSize];
                ReadFull(fs, b, b.Length);
                return b;
            }
        }

        public static void ReadFull(Stream s, byte[] buf, int len)
        {
            int got = 0;
            while (got < len)
            {
                int n = s.Read(buf, got, len - got);
                if (n <= 0) throw new EndOfStreamException();
                got += n;
            }
        }
    }

    // -------------------------------------------------------------------------
    // Penulis PackageFile
    // -------------------------------------------------------------------------
    public class OutEntry
    {
        public string Name;
        public IPayload Payload;
        public uint Key;
        public uint H0 = 1, H2 = 1, H4 = 0;
        public string Origin;     // "copy" | "replace" | "new"
    }

    public class PackPlan
    {
        public byte[] Header;
        public byte[] Footer;
        public List<OutEntry> Entries = new List<OutEntry>();
        public int Replaced, Added, Copied;
        readonly Random rng;
        readonly HashSet<string> names = new HashSet<string>(StringComparer.Ordinal);

        public PackPlan(byte[] header, byte[] footer, int seed)
        {
            Header = (byte[])header.Clone();
            Footer = (byte[])footer.Clone();
            rng = new Random(seed);
        }

        // salin semua entri pack asli; entri yang ada di 'replace' diganti payload-nya (posisi & key tetap)
        public void AddFromPack(PackInfo src, Dictionary<string, IPayload> replace, HashSet<string> drop)
        {
            foreach (PackEntry e in src.Entries)
            {
                if (drop != null && drop.Contains(e.Name)) continue;
                if (names.Contains(e.Name)) continue;      // duplikat di pack sumber: pakai yang pertama
                OutEntry o = new OutEntry();
                o.Name = e.Name; o.Key = e.Key; o.H0 = e.H0; o.H2 = e.H2; o.H4 = e.H4;
                IPayload p;
                if (replace != null && replace.TryGetValue(e.Name, out p))
                {
                    o.Payload = p; o.H0 = 1; o.H2 = 1; o.Origin = "replace"; Replaced++;
                }
                else
                {
                    o.Payload = new FileRangePayload(src.Path, e.DataPos, e.DataSize); o.Origin = "copy"; Copied++;
                }
                names.Add(e.Name);
                Entries.Add(o);
            }
        }

        public bool Contains(string name) { return names.Contains(name); }

        public void AddNew(string name, IPayload payload)
        {
            if (names.Contains(name)) throw new InvalidOperationException("entri ganda: " + name);
            OutEntry o = new OutEntry();
            o.Name = name; o.Payload = payload; o.Key = (uint)rng.Next(1000, 10000); o.Origin = "new";
            names.Add(name);
            Entries.Add(o);
            Added++;
        }

        public long EstimateSize()
        {
            long size = 24 + 32;
            foreach (OutEntry o in Entries) size += 32 + Encoding.UTF8.GetByteCount(o.Name) + 1 + o.Payload.Length;
            return size;
        }

        public void Write(string outPath)
        {
            long est = EstimateSize();
            if (est >= 0xFFFFFFFFL) throw new InvalidOperationException("pack > 4 GB tidak didukung offset uint32: " + est);
            string tmp = outPath + ".tmp";
            using (FileStream fs = new FileStream(tmp, FileMode.Create, FileAccess.Write, FileShare.None, 1 << 20))
            {
                fs.Write(Header, 0, 24);
                byte[] h = new byte[32];
                foreach (OutEntry o in Entries)
                {
                    long pos = fs.Position;
                    byte[] nb = Encoding.UTF8.GetBytes(o.Name);
                    long dsz = o.Payload.Length;
                    long total = 32 + nb.Length + 1 + dsz;
                    uint plus = unchecked(o.Key + 1);  // x - ~key == x + key + 1
                    PutU32(h, 0, o.H0);
                    PutU32(h, 1, unchecked((uint)pos + plus));
                    PutU32(h, 2, o.H2);
                    PutU32(h, 3, unchecked((uint)total + plus));
                    PutU32(h, 4, o.H4);
                    PutU32(h, 5, o.Key);
                    PutU32(h, 6, unchecked((uint)dsz + plus));
                    PutU32(h, 7, unchecked((uint)nb.Length + plus));
                    fs.Write(h, 0, 32);
                    fs.Write(nb, 0, nb.Length);
                    fs.WriteByte(0);
                    long before = fs.Position;
                    o.Payload.CopyTo(fs);
                    if (fs.Position - before != dsz) throw new IOException("ukuran payload berubah: " + o.Name);
                }
                byte[] f = (byte[])Footer.Clone();
                Buffer.BlockCopy(BitConverter.GetBytes((uint)Entries.Count), 0, f, 16, 4);
                fs.Write(f, 0, 32);
            }
            if (File.Exists(outPath)) File.Delete(outPath);
            File.Move(tmp, outPath);
        }

        static void PutU32(byte[] h, int idx, uint v)
        {
            h[idx * 4] = (byte)v; h[idx * 4 + 1] = (byte)(v >> 8); h[idx * 4 + 2] = (byte)(v >> 16); h[idx * 4 + 3] = (byte)(v >> 24);
        }
    }

    // -------------------------------------------------------------------------
    // Penulis ZIP stored (untuk install_time_asset_pack.apk). zipalign + tanda tangan
    // dilakukan uber-apk-signer sesudahnya.
    // -------------------------------------------------------------------------
    public static class StoredZip
    {
        static uint[] table;
        static uint[] Table()
        {
            if (table != null) return table;
            uint[] t = new uint[256];
            for (uint i = 0; i < 256; i++)
            {
                uint c = i;
                for (int k = 0; k < 8; k++) c = (c & 1) != 0 ? 0xEDB88320u ^ (c >> 1) : c >> 1;
                t[i] = c;
            }
            table = t;
            return t;
        }

        class CrcStream : Stream
        {
            readonly Stream inner; public uint Crc = 0xFFFFFFFF; public long Count;
            public CrcStream(Stream s) { inner = s; }
            public override void Write(byte[] buffer, int offset, int count)
            {
                uint[] t = Table(); uint c = Crc;
                for (int i = 0; i < count; i++) c = t[(c ^ buffer[offset + i]) & 0xFF] ^ (c >> 8);
                Crc = c; Count += count;
                inner.Write(buffer, offset, count);
            }
            public override bool CanRead { get { return false; } }
            public override bool CanSeek { get { return false; } }
            public override bool CanWrite { get { return true; } }
            public override long Length { get { return Count; } }
            public override long Position { get { return Count; } set { throw new NotSupportedException(); } }
            public override void Flush() { inner.Flush(); }
            public override int Read(byte[] b, int o, int c) { throw new NotSupportedException(); }
            public override long Seek(long o, SeekOrigin s) { throw new NotSupportedException(); }
            public override void SetLength(long v) { throw new NotSupportedException(); }
        }

        public static void Write(string outPath, IList<string> names, IList<IPayload> payloads)
        {
            if (names.Count != payloads.Count) throw new ArgumentException("jumlah nama != payload");
            List<long> offs = new List<long>(); List<uint> crcs = new List<uint>(); List<long> sizes = new List<long>();
            using (FileStream fs = new FileStream(outPath, FileMode.Create, FileAccess.ReadWrite, FileShare.None, 1 << 20))
            using (BinaryWriter bw = new BinaryWriter(fs))
            {
                for (int i = 0; i < names.Count; i++)
                {
                    byte[] nb = Encoding.UTF8.GetBytes(names[i]);
                    long off = fs.Position;
                    if (off > 0xFFFFFFF0L) throw new InvalidOperationException("APK > 4 GB (ZIP64) tidak didukung apksig");
                    bw.Write(0x04034b50u); bw.Write((ushort)10); bw.Write((ushort)0x0800); bw.Write((ushort)0);
                    bw.Write((ushort)0); bw.Write((ushort)0x21);          // waktu/tanggal DOS tetap (1980-01-01)
                    long crcPos = fs.Position;
                    bw.Write(0u); bw.Write(0u); bw.Write(0u);
                    bw.Write((ushort)nb.Length); bw.Write((ushort)0);
                    bw.Write(nb);
                    bw.Flush();
                    CrcStream cs = new CrcStream(fs);
                    payloads[i].CopyTo(cs);
                    uint crc = cs.Crc ^ 0xFFFFFFFF;
                    long size = cs.Count;
                    if (size > 0xFFFFFFFEL) throw new InvalidOperationException("entri > 4 GB: " + names[i]);
                    long end = fs.Position;
                    fs.Position = crcPos;
                    bw.Write(crc); bw.Write((uint)size); bw.Write((uint)size);
                    bw.Flush();
                    fs.Position = end;
                    offs.Add(off); crcs.Add(crc); sizes.Add(size);
                }
                long cdStart = fs.Position;
                for (int i = 0; i < names.Count; i++)
                {
                    byte[] nb = Encoding.UTF8.GetBytes(names[i]);
                    bw.Write(0x02014b50u); bw.Write((ushort)0x031E); bw.Write((ushort)10); bw.Write((ushort)0x0800);
                    bw.Write((ushort)0); bw.Write((ushort)0); bw.Write((ushort)0x21);
                    bw.Write(crcs[i]); bw.Write((uint)sizes[i]); bw.Write((uint)sizes[i]);
                    bw.Write((ushort)nb.Length); bw.Write((ushort)0); bw.Write((ushort)0); bw.Write((ushort)0);
                    bw.Write((ushort)0); bw.Write(0u); bw.Write((uint)offs[i]);
                    bw.Write(nb);
                }
                long cdEnd = fs.Position;
                if (cdEnd > 0xFFFFFFF0L || names.Count > 65535) throw new InvalidOperationException("ZIP terlalu besar untuk format non-ZIP64");
                bw.Write(0x06054b50u); bw.Write((ushort)0); bw.Write((ushort)0);
                bw.Write((ushort)names.Count); bw.Write((ushort)names.Count);
                bw.Write((uint)(cdEnd - cdStart)); bw.Write((uint)cdStart); bw.Write((ushort)0);
            }
        }
    }

    // -------------------------------------------------------------------------
    // Pemeriksa sintaks Lua 5.2+ (game memakai LuaJIT = Lua 5.1)
    // -------------------------------------------------------------------------
    public static class LuaCheck
    {
        static int LongBracketLevel(string s, int i)
        {
            // s[i] == '[' ; kembalikan level jika "[=*[" , -1 jika bukan
            int j = i + 1, lvl = 0;
            while (j < s.Length && s[j] == '=') { lvl++; j++; }
            return (j < s.Length && s[j] == '[') ? lvl : -1;
        }

        static int SkipLong(string s, int i, int lvl)
        {
            string close = "]" + new string('=', lvl) + "]";
            int end = s.IndexOf(close, i + lvl + 2, StringComparison.Ordinal);
            return end < 0 ? s.Length : end + close.Length;
        }

        // kode tanpa string & komentar (diganti spasi, baris dipertahankan)
        public static string StripStringsAndComments(string s)
        {
            StringBuilder sb = new StringBuilder(s.Length);
            int i = 0;
            while (i < s.Length)
            {
                char c = s[i];
                if (c == '-' && i + 1 < s.Length && s[i + 1] == '-')
                {
                    int j = i + 2;
                    int lvl = (j < s.Length && s[j] == '[') ? LongBracketLevel(s, j) : -1;
                    int end = lvl >= 0 ? SkipLong(s, j, lvl) : s.IndexOf('\n', j);
                    if (end < 0) end = s.Length;
                    Blank(sb, s, i, end); i = end; continue;
                }
                if (c == '[')
                {
                    int lvl = LongBracketLevel(s, i);
                    if (lvl >= 0) { int end = SkipLong(s, i, lvl); Blank(sb, s, i, end); sb.Append(' '); i = end; continue; }
                }
                if (c == '"' || c == '\'')
                {
                    int j = i + 1;
                    while (j < s.Length && s[j] != c && s[j] != '\n') { if (s[j] == '\\') j++; j++; }
                    int end = Math.Min(j + 1, s.Length);
                    sb.Append(" \"\""); Blank(sb, s, i + 3 > end ? end : i + 3, end); i = end; continue;
                }
                sb.Append(c); i++;
            }
            return sb.ToString();
        }

        static void Blank(StringBuilder sb, string s, int from, int to)
        {
            for (int k = from; k < to && k < s.Length; k++) sb.Append(s[k] == '\n' ? '\n' : ' ');
        }

        public static List<string> Scan(string src)
        {
            List<string> issues = new List<string>();
            string code = StripStringsAndComments(src);
            string[] lines = code.Split('\n');
            for (int ln = 0; ln < lines.Length; ln++)
            {
                string l = lines[ln];
                Check(issues, ln, l, "//", "pembagian bulat // (Lua 5.3)");
                Check(issues, ln, l, "::", "label goto :: (Lua 5.2)");
                Check(issues, ln, l, "<<", "operator bitwise << (Lua 5.3)");
                Check(issues, ln, l, ">>", "operator bitwise >> (Lua 5.3)");
                Check(issues, ln, l, "<const>", "atribut <const> (Lua 5.4)");
                Check(issues, ln, l, "<close>", "atribut <close> (Lua 5.4)");
                for (int k = 0; k < l.Length; k++)
                {
                    char c = l[k];
                    if (c == '&' || c == '|')
                        issues.Add("baris " + (ln + 1) + ": operator bitwise " + c + " (Lua 5.3)");
                    else if (c == '~' && (k + 1 >= l.Length || l[k + 1] != '='))
                        issues.Add("baris " + (ln + 1) + ": operator bitwise ~ (Lua 5.3)");
                }
                int g = 0;
                while ((g = IndexOfWord(l, "goto", g)) >= 0) { issues.Add("baris " + (ln + 1) + ": goto (Lua 5.2)"); g += 4; }
            }
            return issues;
        }

        static void Check(List<string> issues, int ln, string l, string tok, string what)
        {
            if (l.IndexOf(tok, StringComparison.Ordinal) >= 0) issues.Add("baris " + (ln + 1) + ": " + what);
        }

        static int IndexOfWord(string l, string w, int from)
        {
            int i = from;
            while ((i = l.IndexOf(w, i, StringComparison.Ordinal)) >= 0)
            {
                bool left = i == 0 || !(char.IsLetterOrDigit(l[i - 1]) || l[i - 1] == '_' || l[i - 1] == '.' || l[i - 1] == ':');
                int r = i + w.Length;
                bool right = r >= l.Length || !(char.IsLetterOrDigit(l[r]) || l[r] == '_');
                if (left && right) return i;
                i += w.Length;
            }
            return -1;
        }
    }
}
