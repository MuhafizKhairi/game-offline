# game-offline — Azur Lane Offline (rebuild)

> Repo ini **lokal saja** untuk sekarang — jangan push dulu sebelum isinya dicek.
> Prinsip: **pakai repo yang sudah ada apa adanya, jangan bikin dari 0.**
> Yang sudah jadi dipakai ulang; hanya yang bolong yang dicari pakai REA / deep research.

## Apa ini

Paket gabungan untuk menjalankan Azur Lane secara offline / di server sendiri:

- **Server:** Belfast (Go) — private server, gateway + game server + SQLite + back-office.
  Client resmi dipakai apa adanya, dialihkan ke server lokal lewat hosts/DNS.
- **Data:** JSON game (kapal, skin, skill, equipment) dari AzurLaneTools + `data/` Belfast.
- **Logika client:** Lua hasil extract (AzurLaneLuaScripts) — juga sumber definisi proto Belfast.
- **Aset:** di-download/extract sendiri dari APK/CDN resmi — **tidak ada di repo ini.**

## Status (2 Des 2026)

- ✅ Pemetaan repo selesai — lihat `docs/` dan `../INVENTARIS-REBUILD.md`, `../PETA-ASET.md`
- ✅ Belfast, AzurLaneData, LuaScripts, Azurex, PaintingExtract, Moli sudah di-clone lokal
  di `../research/` (total ±5,9 GB — **tidak** di-copy ke repo ini)
- ⏳ Menunggu APK dari user (EN 9.3.23, 67 MB) untuk REA — lihat `../apk/REA-AZUR-LANE-9.3.23.md`
- ❌ Belum ada build/test Belfast yang dijalankan di pekerjaan ini
- ❌ Belum ada bundle/aset yang di-download

## Struktur

```
game-offline/
├── README.md            # file ini
├── .gitignore           # assets/, decompile, db, cache, apk/obb — JANGAN push itu
├── submodules.txt       # daftar submodule yang direncanakan + commit pin
├── docs/
│   ├── README.md        # indeks laporan (link ke laporan di luar repo ini)
│   └── SUBMODULES.md    # rencana submodule, cara tambah, dan catatannya
├── server/              # (kosong dulu) submodule Belfast — lihat docs/SUBMODULES.md
├── data/                # (kosong dulu) submodule AzurLaneData — lihat docs/SUBMODULES.md
├── lua/                 # (kosong dulu) submodule AzurLaneLuaScripts — lihat docs/SUBMODULES.md
├── tools/               # (kosong dulu) submodule Azurex — lihat docs/SUBMODULES.md
├── assets/              # LOKAL SAJA, di-.gitignore — bundle mentah + hasil extract
├── client/              # LOKAL SAJA, di-.gitignore — hasil REA/decompile APK
└── docs/                # laporan pemetaan (link ke ../research/ dan ../apk/)
```

Folder `server/`, `data/`, `lua/`, `tools/` sengaja dibiarkan kosong di sini:
isinya adalah submodule dari repo upstream, bukan copy clone besar (total clone lokal
saja sudah ±5,9 GB). Lihat `docs/SUBMODULES.md` sebelum mengisi.

## Cara jalan lokal (ringkas — detail di ../research/PEMETAAN-AZUR-LANE.md §7–§8)

Opsi yang direkomendasikan: **client asli + Belfast di LAN**.

1. Build Belfast (dari repo Belfast): `make all` lalu `make build` → `bin/belfast`.
   Butuh Go 1.27.2, `protoc` + `protoc-gen-go`, Python (generate proto dari Lua).
2. Jalankan: `belfast --region EN --db .cache/belfast.db`
   (listen default `0.0.0.0:80`, admin `127.0.0.1:8081`).
3. Arahkan `blhxusgate.yo-star.com` ke IP mesin server (file `hosts` / DNS lokal).
4. Install APK EN yang cocok dengan versi Belfast (EN 9.3.395, lihat `data/versions.json`
   di Belfast), biarkan client download semua data dari CDN resmi sekali.
5. Main. Setelah bundle lengkap di HP + hash ter-cache, kebutuhan internet tinggal
   relay `CS_10800` — itu target riset berikutnya untuk dimatikan total.

Opsi lain (belum diuji): Belfast di HP via Termux (bind port 80 butuh root),
dan rebuild client Unity baru dari aset extract (sangat berat, belum ada repo jadi —
jangan dulu).

## Yang boleh / tidak boleh masuk repo publik

**Boleh:** code server (Belfast), struktur, data JSON publik, Lua, docs, script, mapping.
**Tidak boleh:** aset hasil rip (painting, Live2D, suara, BGM, UI art), APK/XAPK/OBB,
hasil decompile, database SQLite hasil jalan, cache.
Semua yang tidak boleh itu sudah ada di `.gitignore` — periksa dengan
`git status` sebelum push pertama, dan pastikan `assets/` dan `client/` tetap kosong di git.

## Versi yang dipakai

| Sumber | Versi EN |
|---|---|
| Belfast `data/versions.json` — client EN | 9.3.395 |
| AzurLaneLuaScripts `versions/EN.txt` | 9.3.397 |
| Azurex commit terakhir | 9.3.397 |
| AzurLaneData `versions/EN.txt` | 9.2.557 (tertinggal — pakai data Belfast) |
| APK store (laporan REA, belum terverifikasi sama) | 9.3.23 (versionCode 93023) |

Jangan campur versi: samakan client ↔ data ↔ Lua.

## Dokumen terkait

- `../INVENTARIS-REBUILD.md` — inventaris lengkap tiap komponen (lokasi, commit, ukuran, cara pakai)
- `../PETA-ASET.md` — peta aset dari file hash Azurex (mana sudah terpetakan, mana belum)
- `../research/PEMETAAN-AZUR-LANE.md` — laporan pemetaan lengkap
- `../apk/REA-AZUR-LANE-9.3.23.md` — laporan REA APK (APK belum ada, download diblokir mirror)
