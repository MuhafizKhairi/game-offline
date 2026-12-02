# Peta Aset — Azur Lane Offline

> Tanggal: 2 Des 2026. Sumber data: file hash Azurex + data JSON lokal + docs PaintingExtract.
> **Semua angka di bawah ini dihitung langsung dari file lokal** (`wc -l` dan Python).
> **Tidak ada APK/bundle yang di-download dalam pekerjaan ini.**
>
> ⚠️ **Yang SUDAH terpetakan** = ada bukti langsung di file hash/data lokal.
> ⚠️ **BELUM TERVERIFIKASI** = hanya diketahui dari docs/repo lain, belum ada bukti
> di file hash lokal — baru bisa dipetakan setelah APK/bundle di-download.
> Jangan baca bagian "belum terverifikasi" sebagai fakta.

Sumber utama peta ini: `research/Azurex/ClientAssets/EN/` (versi `version.txt` = **9.3.397**)

---

## 1. Ringkasan hitungan bundle (dari file hash Azurex, EN 9.3.397)

File hash dihitung dengan `wc -l` (jumlah baris). Format tiap baris:
`<nama-bundle>,<ukuran-byte>,<md5>`.

| File hash | Baris (`wc -l`) | Isi |
|---|---|---|
| `hashes.csv` | 26.031 | Daftar bundle utama (semua kategori kecuali painting/cv/manga/pic yang dipisah) |
| `hashes-painting.csv` | 10.569 | Bundle `painting/` |
| `hashes-cv.csv` | 2.828 | Bundle `cue/cv-*.b` (voice) |
| `hashes-manga.csv` | 401 | Bundle `mangapic/` |
| `hashes-pic.csv` | 155 | Bundle `gallerypic/` |
| `hashes-bgm.csv` | **0 (file kosong, 0 byte)** | ❌ TIDAK ADA di snapshot ini |
| `hashes-cipher.csv` | **0 (file kosong, 0 byte)** | ❌ TIDAK ADA di snapshot ini |
| `hashes-dorm.csv` | **0 (file kosong, 0 byte)** | ❌ TIDAK ADA di snapshot ini |
| `hashes-live2d.csv` | **0 (file kosong, 0 byte)** | ❌ TIDAK ADA di snapshot ini |
| `hashes-map.csv` | **0 (file kosong, 0 byte)** | ❌ TIDAK ADA di snapshot ini |
| **Total 5 file non-kosong** | **39.984 baris** | |

Catatan hitung: Python membaca 1 baris lebih banyak di `hashes.csv` (26.032) dan
`hashes-painting.csv` (10.570) — baris terakhir file tidak diakhiri newline, jadi
angka `wc -l` di atas yang dipakai sebagai acuan.

File `version-*.txt` di folder yang sama **bukan jumlah bundle** — isinya kode versi
per kategori: `version.txt` = 9.3.397, painting = 674, cv = 856, live2d = 977,
manga = 151, map = 106, dorm = 309, bgm = 35, cipher = 85, pic = 41.
Jangan baca angka-angka itu sebagai jumlah file.

**Yang penting dari tabel di atas:** kategori bgm, cipher, dorm, live2d, dan map
punya file hash **kosong** di clone Azurex ini — artinya daftar bundle untuk
kategori itu **belum terpetakan dari sumber ini**, meskipun nomor versinya ada.
Live2D dan dorm terutama rawan: jangan klaim sudah terpetakan sebelum bundle-nya
benar-benar di-download dan dihitung ulang.

---

## 2. Isi `hashes.csv` — 26.031 bundle utama (SUDAH terpetakan, per prefix)

Dihitung langsung dari file (prefix = bagian sebelum `/` pertama):

| Prefix | Jumlah | Keterangan |
|---|---|---|
| `squareicon` | 2.934 | Ikon kapal persegi (UI dock / daftar kapal) |
| `qicon` | 2.880 | Ikon kapal kecil |
| `shipyardicon` | 2.621 | Ikon shipyard |
| `herohrzicon` | 2.613 | Ikon hero horizontal |
| `shipmodels` | 2.580 | Model kapal (tampilan 3D/sprite kapal di battle?) — **arti pastinya belum terverifikasi dari isi bundle** |
| `paintingface` | 2.282 | Ekspresi/difference wajah (dipasang di atas painting) |
| `cue` | 2.203 | Audio `.b` — BGM + voice campur (contoh: `cue/bgm-battle-boss-4.b`, `cue/bgm-backyard.b`) |
| `skillicon` | 1.865 | Ikon skill |
| `equips` | 1.823 | Ikon/asset equipment |
| `props` | 1.637 | Ikon/asset item & props |
| `bg` | 1.322 | Background (contoh: `bg/bg_aircraft_future`, `bg/bg_amahara_3`) |
| `enemies` | 358 | Asset musuh |
| `spweapon` | 257 | Senjata spesial / special weapon |
| `emoji` | 221 | Emoji / stiker |
| `aircrafticon` | 201 | Ikon pesawat |
| `commandertalenticon` | 106 | Ikon talent commander |
| `commanderskillicon` | 32 | Ikon skill commander |
| `commanderhrz` | 22 | Commander horizontal |
| `commandericon` | 22 | Ikon commander |
| `commanderpainting` | 22 | Painting commander |
| `prints` | 17 | Prints |
| `paintings` | 5 | (kategori kecil, beda dari `painting/`) |
| `paintingsother` | 4 | (kategori kecil) |
| `painting_filte` | 2 | (kategori kecil) |
| `attricon` | 1 | Ikon atribut |
| `shiptype` | 1 | Ikon tipe kapal |
| `dependencies` | 1 | File dependensi bundle (lihat §5) |

## 3. Isi file hash per kategori (SUDAH terpetakan)

### 3.1 `painting/` — 10.569 bundle (SUDAH terpetakan)

Dari `hashes-painting.csv`, contoh: `painting/2b`, `painting/2b_2_n`, `painting/abeikelongbi`,
`painting/2b_n_bj1_tex`, `painting/2b_n_hx_tex`.

Pembagian kasar (dihitung dari nama file):
- Berakhiran `_tex` (texture atlas): **6.208**
- Berakhiran `_n_hx`: **104**
- Lainnya (prefab/mesh/layer, contoh `painting/2b_2_n`, `painting/abeikelongbi_2_dark_shadow`): **4.258**

Distinct "base name" kasar (token pertama sebelum `_`): **±937** — angka kasar saja,
bukan jumlah kapal (satu kapal bisa punya banyak skin/layer).

**Kenapa painting harus di-restore (SUDAH terpetakan dari docs):** painting bukan satu PNG
utuh. Di bundle, painting adalah prefab Unity berisi komponen MeshImage: mesh yang dipotong
dari texture atlas, vertex dalam piksel gambar asli dan UV di atlas. AssetStudio hanya
memberi potongan texture + mesh mentah; gambar utuh didapat dengan menempel ulang tiap
segitiga mesh pada posisi vertex-nya sesuai UV (metode `imgrecon.py` / `azurpaint` /
`internal/unity/painting.go` Belfast). Syarat minimal: 1 Texture2D + 1 Mesh.

### 3.2 `cue/cv-*.b` — 2.828 bundle voice (SUDAH terpetakan)

Dari `hashes-cv.csv`, contoh: `cue/cv-10000-gift.b`, `cue/cv-10001-battle.b`.
Ini daftar voice per kapal/aksi. Catatan: `cue/` juga muncul 2.203 entri di `hashes.csv`
(BGM + voice campur) — kedua file ini adalah **daftar VersionType yang berbeda**;
apakah ada overlap antar keduanya **belum terverifikasi** — jangan dijumlah mentah
sebagai bundle unik sebelum dibandingkan isi md5-nya.

### 3.3 `mangapic/` — 401 bundle (SUDAH terpetakan)

Dari `hashes-manga.csv`, contoh: `mangapic/10`, `mangapic/11`, `mangapic/12` (gambar manga/komik).

### 3.4 `gallerypic/` — 155 bundle (SUDAH terpetakan)

Dari `hashes-pic.csv`, contoh: `gallerypic/bg_12_t`, `gallerypic/bg_2_t` (gambar galeri).

### 3.5 `paintingface/` — 2.282 bundle (SUDAH terpetakan, dari `hashes.csv`)

Ekspresi wajah untuk dipasang di atas painting dasar (lihat §3.1).

### 3.6 `bg/` — 1.322 bundle (SUDAH terpetakan, dari `hashes.csv`)

Background stage/dorm/lokasi (contoh: `bg/bg_aircraft_future`, `bg/bg_amahara_3`).

---

## 4. Folder logis aset (peta gabungan)

| Folder logis | Sumber bukti | Status |
|---|---|---|
| `painting/` | `hashes-painting.csv` (10.569) | ✅ SUDAH terpetakan |
| `paintingface/` | `hashes.csv` (2.282) | ✅ SUDAH terpetakan |
| `squareicon/` / `qicon/` | `hashes.csv` (2.934 / 2.880) | ✅ SUDAH terpetakan |
| `bg/` | `hashes.csv` (1.322) | ✅ SUDAH terpetakan |
| `cue/` (BGM + voice) | `hashes.csv` (2.203) + `hashes-cv.csv` (2.828) | ✅ SUDAH terpetakan (daftarnya; overlap antar file belum terverifikasi) |
| `mangapic/` / `gallerypic/` | `hashes-manga.csv` (401) / `hashes-pic.csv` (155) | ✅ SUDAH terpetakan |
| `skillicon/` / `equips/` / `props/` / `emoji/` / `aircrafticon/` | `hashes.csv` | ✅ SUDAH terpetakan |
| `shipmodels/` / `shipyardicon/` / `herohrzicon/` | `hashes.csv` | ✅ SUDAH terpetakan (daftarnya; fungsi persis tiap bundle belum terverifikasi) |
| `enemies/` / `spweapon/` | `hashes.csv` (358 / 257) | ✅ SUDAH terpetakan |
| `char/` (Spine chibi) | Hanya dari docs PaintingExtract + Azurex `extract.py` | ❌ **BELUM TERVERIFIKASI** — 0 entri `char/` di `hashes.csv` |
| `live2d/` | Hanya dari docs + `internal/unity` Belfast; `hashes-live2d.csv` **kosong** | ❌ **BELUM TERVERIFIKASI** — tidak ada daftar bundle di snapshot ini |
| `dorm/` (furniture/dekor) | Hanya dari docs; `hashes-dorm.csv` **kosong** | ❌ **BELUM TERVERIFIKASI** |
| `map/` | Hanya dari docs; `hashes-map.csv` **kosong** | ❌ **BELUM TERVERIFIKASI** |
| `bgm/` (terpisah dari `cue/`) | `hashes-bgm.csv` **kosong** | ❌ **BELUM TERVERIFIKASI** sebagai daftar terpisah (BGM ada di dalam `cue/` di `hashes.csv`) |
| `cipher/` | `hashes-cipher.csv` **kosong** | ❌ **BELUM TERVERIFIKASI** |
| `shipyard` / `banner` (gambar pelabuhan & banner skin) | Hanya dari docs pemetaan | ❌ **BELUM TERVERIFIKASI** dari file hash lokal |
| `emoji/` | `hashes.csv` (221) | ✅ SUDAH terpetakan |

**Skin — data, bukan bundle (SUDAH terpetakan dari JSON):**
`ship_skin_template.json` di AzurLaneData EN berisi **2.705 skin**; tiap skin punya kunci
`painting` (dengan background khusus) vs `painting_n` (tanpa background), plus
`background`, `background2` (blur), `bgm`, `chibi`, `icon`.
Skala publik lain (database publik, dari riset sebelumnya): ±896 kapal, ±1.590 skin —
angka itu dari database publik, **bukan** dari hitungan file lokal di sini; hitungan lokal
yang terverifikasi adalah 2.705 skin di `ship_skin_template.json` dan 896 grup kapal
di `ship_data_group.json` (Belfast EN).

---

## 5. Yang ADA di repo Azurex vs yang TIDAK ADA

- **Ada:** `ClientAssets/EN/hashes*.csv`, `version*.txt`, dan subfolder `difflog/`
  (`azl`, `cv`, `manga`, `painting`, `pic` — folder-folder ini **kosong** di clone ini).
- **Ada (satu-satunya file bundle di repo):** `ClientAssets/EN/AssetBundles/dependencies`
  (6,4 MB, file biner UnityFS) — subfolder `azl/`, `cv/`, `manga/`, `painting/`, `pic/`
  di bawah `AssetBundles/` **kosong** (placeholder saja).
- **Tidak ada:** bundle mentah itu sendiri. Folder `AssetBundles` sengaja di-ignore di repo
  Azurex karena terlalu besar untuk git.
- **Jalur dapat bundle:** download dari CDN resmi via Azurex (`azl download EN`,
  EN `https://blhxusstatic.yo-star.com`, pola `<cdn>/android/hash/<version>` lalu
  `<cdn>/android/resource/<md5>`) atau extract dari APK/OBB sendiri.
  Bundle **tidak boleh** di-push ke repo publik.

---

## 6. Animasi, UI, dan suara — apa yang diketahui dari data lokal

- **Animasi Spine chibi (`char/`):** ❌ BELUM TERVERIFIKASI dari hash lokal (0 entri).
  Yang diketahui hanya dari docs: butuh Texture2D + `.atlas` untuk memotong sprite;
  Azurex `extract.py` secara eksplisit **melewati** `char` saat extract.
- **Live2D:** ❌ BELUM TERVERIFIKASI dari hash lokal (`hashes-live2d.csv` kosong).
  Yang diketahui hanya dari docs: model Live2D ada di folder `live2d/`, diekstrak dengan
  UnityLive2DExtractor, dan Belfast `internal/unity` bisa mem-parse-nya untuk back-office.
- **UI:** ✅ Sebagian SUDAH terpetakan — ikon-ikon UI ada di `hashes.csv`
  (`squareicon`, `qicon`, `skillicon`, `props`, `equips`, `herohrzicon`, `shipyardicon`,
  `commandericon`, dsb.). Tapi **layout UI / prefab UI** (tampilan layar, bukan ikon)
  ❌ BELUM TERVERIFIKASI — layout UI ada di Lua `view/` (3.954 file, lihat INVENTARIS §4),
  bukan di daftar bundle.
- **Suara / voice / BGM:** ✅ Daftarnya SUDAH terpetakan — `cue/` 2.203 entri di `hashes.csv`
  + `cue/cv-*.b` 2.828 entri di `hashes-cv.csv`. File audio berformat `.b` (perlu diekstrak
  dari bundle; Azurex `extract.py` mengekstrak audio `cue/`).

---

## 7. Yang baru bisa dipetakan setelah APK/bundle di-download (BELUM TERVERIFIKASI)

1. Daftar bundle `live2d/`, `dorm/`, `map/`, `bgm/`, `cipher/` yang sebenarnya
   (file hash-nya kosong di snapshot ini).
2. Isi `char/` (Spine chibi) — folder, jumlah atlas, dan nama file-nya.
3. Bundle apa saja yang ikut di APK dasar 67 MB vs yang hanya ada di OBB 1,52 GB
   vs yang baru ke-download setelah login (±6 GB hot-update) — butuh APK dari user.
4. Apakah ada overlap antara `hashes.csv` dan `hashes-cv.csv` / `hashes-painting.csv`
   (bandingkan md5, jangan jumlah mentah).
5. Versi Unity + IL2CPP vs Mono + daftar native lib — butuh REA APK
   (rencana ada di `apk/REA-AZUR-LANE-9.3.23.md`).
6. Endpoint/server config client (login, gateway, version-check, hot-update CDN) — butuh REA APK.
7. `shipmodels/` — fungsi persis tiap bundle (baru daftar namanya yang terpetakan).

Setelah APK dari user diterima: jalankan `azl download EN` (atau extract APK/OBB),
hitung ulang semua file hash di atas, dan perbarui file ini — pindahkan baris
"belum terverifikasi" ke "sudah terpetakan" hanya dengan angka hasil hitung yang baru.
