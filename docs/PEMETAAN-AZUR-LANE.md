# Pemetaan Azur Lane Offline — Rebuild dengan Repo yang Sudah Ada

> Tanggal pemetaan: 2 Des 2026. Lokasi kerja lokal: `~/workspace/azur-lane-offline/research/`
> Prinsip yang dipakai (sesuai arahan user): **jangan bikin dari 0 — pakai repo yang sudah ada apa adanya**.
> Yang sudah jadi dipakai ulang; hanya yang **bolong** yang nanti dicari pakai REA / deep research.
> **Tidak ada push ke GitHub, tidak ada download APK / aset besar dalam pemetaan ini.**

---

## 1. Ringkasan eksekutif

- **Repo paling matang: Belfast (`ggmolly/belfast`)** — private server Go yang paling lengkap dan paling aktif
  (commit terakhir 21 Nov 2026). Gateway + game server + SQLite + back-office web sudah satu paket,
  data game 5 region sudah ikut di dalam repo, dan client resmi bisa dipakai **tanpa root/jailbreak**
  (yang dialihkan hanya DNS/hosts gateway-nya).
- **Versi APK EN yang cocok: 9.3.395** (dari `belfast/data/versions.json`). Package `com.YoStarEN.AzurLane`.
  Catatan: repo data `AzurLaneTools/AzurLaneData` EN terakhir yang terlacak di sini masih **9.2.557** —
  data Belfast (yang ikut di repo) lebih baru daripada AzurLaneData, jadi untuk 9.3.395 pakai `data/` bawaan Belfast.
- **Bisa jalan lokal tanpa internet setelah data di-sync? Jawaban: sebagian besar ya, dengan 3 syarat**
  (lihat §7): (1) client harus sudah download semua AssetBundles dari CDN resmi sebelumnya
  (atau bundle di-seed manual), (2) cek versi/hash aset `CS_10800` yang secara default di-relay Belfast
  ke gateway resmi harus diakali (cache / `--upstream-gateway` diarahkan ke diri sendiri),
  (3) client harus diarahkan ke server lokal lewat hosts/DNS — di HP non-root ini butuh trik
  (DNS lokal di LAN yang sama / aplikasi VPN-hosts / HP root).
- **Yang TIDAK ADA source aslinya: client Unity Azur Lane itu sendiri** (C# hasil IL2CPP, closed source).
  Yang ada hanya: server hasil reverse-engineering (Belfast, Moli), data JSON + Lua hasil extract,
  dan aset hasil extract dari APK/bundle. Rebuild client Unity baru dari nol **belum ada repo jadinya**
  dan jauh lebih berat daripada opsi "client asli + server lokal".
- **Batasan hukum: aset hasil rip (painting, Live2D, suara, BGM) TIDAK BOLEH di-push ke repo publik**
  (risiko DMCA/takedown). Repo publik hanya boleh berisi: code server, struktur, mapping, dan dokumentasi.
  Aset disimpan lokal dari APK/CDN milik sendiri.

---

## 2. Tabel repo (semua di-clone shallow `--depth 1` ke `research/`)

| Repo | Commit / tanggal | Ukuran clone | Bahasa | Status |
|---|---|---|---|---|
| `ggmolly/belfast` | `8eaa50b8` — 21 Nov 2026, "chore(data): add the juus posts 679, 680, 20017" | 484 MB (termasuk `data/` 5 region ±87–89 MB/region) | Go 1.27.2 | **Aktif, paling matang** |
| `Moli13337/Azurlane` | `f3c4533b` — 24 Jun 2026, "更新 README.md" | 456 MB (termasuk `resources/CN` 429 MB) | Kotlin (Gradle) | Setengah jadi, diakui penulisnya sendiri |
| `AzurLaneTools/AzurLaneData` | (clone selesai; versi data di `versions/`, lihat §4) | 2,1 GB (EN saja 401 MB) | JSON (data hasil extract) | Auto-update ("Will update automatically") |
| `AzurLaneTools/AzurLaneLuaScripts` | pin Lua Belfast: `69edd04e6d`; versi data: EN **9.3.397** (lihat §4.2) | **2,9 GB** — 237.156 file, ±47,5 ribu file `.lua` per region | Lua (script client hasil extract) | Auto-update; clone selesai 2 Des 2026 |
| `azurlane-doujin/AzurLanePaintingExtract-v1.0` | `0aaeae28` — 17 Nov 2021, "add inplace change location" | 3,2 MB | Python (GUI) | **Terakhir update 2021**, konsep masih valid |
| `Fernando2603/Azurex` | `f1fd3447` — 25 Nov 2026, "9.3.397" | 70 MB | Python | Aktif; parser sebagian |
| `Fernando2603/AzurLane` (data hasil parse Azurex) | — | — | JSON | `ship.json` baru ~20% lengkap (lihat §4) |

Catatan verifikasi nama repo:
- `Moli13337/Azurlane` — nama benar. Klaim "versi 9.7.205" dari hasil search **tidak terverifikasi**
  di file repo yang dibaca (`config.yaml` punya `version: []` kosong, tidak ada string 9.7.x).
  Repo ini CN-focused dan terakhir commit Juni 2026.
- `azurlane-doujin/AzurLanePaintingExtract-v1.0` — nama benar.
- Fork `AzurLaneData` milik Fernando2603: **tidak terverifikasi ada/tidak** dalam pemetaan ini.
  Yang terverifikasi: Azurex mengambil data dari `Fernando2603/AzurLane` (repo data hasil parse),
  dan `config.py` Azurex menunjuk `https://raw.githubusercontent.com/Fernando2603/AzurLane/main`.

---

## 3. Arsitektur Belfast (repo utama — PAKAI LANGSUNG)

### 3.1 Yang sudah diimplementasikan

- **Gateway + game server dalam satu binary, satu port.** `belfast` tanpa subcommand = server.
  - `--listen` default `0.0.0.0:80` — gateway dan game server berbagi port ini.
  - `--region` default `EN`, pilihan `EN, CN, JP, KR, TW` (`internal/region/region.go`).
  - `--db` default `.cache/belfast.db` — **SQLite** (`modernc.org/sqlite`), bukan Postgres.
    Tidak ada Postgres di `go.mod`. Satu file DB = gampang dibawa lokal.
  - `--server-host` (default `127.0.0.1`) + `--server-port` (default `80`) — alamat game server
    yang dikasih ke client lewat server list.
  - `--admin` default `127.0.0.1:8081` — back-office web (kosongkan untuk disable),
    password lewat `--admin-password` / env `BELFAST_ADMIN_PASSWORD`.
  - `--upstream-gateway` — gateway resmi untuk relay `CS_10800` (cek hash aset); default gateway
    resmi region yang aktif. Subcommand: `mail`, `notice` (kirim mail/notice ke DB).
- **Cakupan handler sangat luas:** 219 file di `internal/game/`, ~510 registrasi handler di
  `Game.Register()` (login/player, dorm/backyard, build, battle, chapter, world/Operation Siren,
  guild, exercise, commissions, shops, skins, meowfficer, island, educate, apartment, dsb.),
  654 packet ID di `internal/protocol/packets_gen.go`, 1.886 file protobuf di `internal/protobuf/`.
  Tool `cmd/packet_progress` mengukur status per paket: `missing / stub / static / stateful`
  (badge progres di README — nilainya tidak dibaca di sini karena butuh fetch gambar).
  Artinya: banyak yang sudah stateful, tapi sebagian masih stub/static — **belum bisa diasumsikan
  semua fitur jalan penuh**.
- **Data game ikut di repo** (`data/<region>/`): `sharecfgdata/` (20 file EN),
  `ShareCfg/` (281 file EN), `GameCfg/story.json`, `server/` (konten yang dikirim server resmi
  tapi tidak ada tabelnya: `battle_exp.json`, `build_times.json`, `drop_packs.json`,
  `meowfficer_talents.json`, `juus_posts.txtpb`, …). Bisa di-override lewat env `BELFAST_DATA`
  (layout yang diterima = layout AzurLaneData).
- **Back-office (`internal/admin/`, ~40 file):** pemain, dock, inventory, mail, shop, guild,
  progress, world, live2d, painting, aset, moderasi, log — plus `internal/unity/` yang bisa
  **parse AssetBundle sendiri** (painting, live2d, mesh, texture, ASTC/ETC).
  Aset game **tidak** disertakan di Belfast: back-office mengambil bundle dari CDN resmi saat
  pertama diminta, lalu cache di `.cache/assets` (kunci = md5 bundle).
- **Tool `tap` (`cmd/tap`):** capture proxy transparan — client diarahkan ke tap, semua paket
  di-relay verbatim ke upstream sambil di-decode ke JSONL. Ini alat REA-nya Belfast untuk
  menambah paket baru. Berguna saat nanti riset paket yang masih bolong.
- **Proto digenerate dari Lua:** `Makefile` — `lua-proto` (`internal/tools/proto_from_lua.py`)
  lalu `protoc` ke `internal/protobuf/`. Jadi LuaScripts adalah sumber kebenaran untuk definisi paket.
- **Build:** `make all` (lua-proto + proto) lalu `make build` → `bin/belfast`.
  Butuh Go 1.27.2, `protoc` + `protoc-gen-go`, dan Python untuk `proto_from_lua.py`.
  Target `make admin` build back-office web (`npm ci && npm run build` di `admin/`).

### 3.2 Cara client diarahkan ke Belfast

- Client resmi menghubungi gateway resmi per region lewat port 80:
  EN `blhxusgate.yo-star.com:80`, JP `blhxjploginapi.azurlane.jp:80`,
  CN `line1-login-bili-blhx.bilibiligame.net:80`, KR `bl-kr-gate.xdg.com:80`,
  TW `prod-all-login.azurlane.tw:10080`.
- Belfast **tidak** mem-patch APK: yang dialihkan adalah resolusi hostname gateway itu ke IP server
  lokal — lewat **file `hosts` / DNS lokal**. Bukti pola ini: repo Moli menyertakan file `hosts`
  contoh (`your.server.ip  line1-login-bili-blhx.bilibiligame.net`, dst.).
  Di HP: butuh root untuk edit `/etc/hosts`, atau DNS lokal di LAN yang sama, atau aplikasi
  VPN-based hosts/DNS. Di sinilah letak "cara jalanin di HP nanti dia yang akalin sendiri".
- Setelah login gateway, server list yang dikirim Belfast berisi 1 server "Belfast"
  (`--server-host`/`--server-port`), client lalu connect TCP ke sana (game server).
- **Ketergantungan internet yang tersisa:**
  1. `CS_10800` (cek versi/hash aset) di-relay ke gateway resmi (cache 10 menit, retry 30 detik).
     Tanpa internet, reply ini gagal/stale — client bisa menolak lanjut kalau hash tidak cocok.
     Opsi: `--upstream-gateway` diarahkan ke diri sendiri / serve hash dari cache lokal
     (perlu riset kecil; belum ada flag "offline murni" yang eksplisit).
  2. **Download AssetBundles dari CDN resmi** (`blhxusstatic.yo-star.com` untuk EN, dst.):
     client download bundle list `$azhash$` dari `<cdn>/android/hash/<version>` dan bundle dari
     `<cdn>/android/resource/<md5>`. Ini hanya perlu sekali — setelah semua bundle ada di HP,
     game bisa jalan offline. Bundle bisa di-seed lebih dulu dari PC (mis. via `azl download EN`).
  3. Back-office Belfast mengambil aset dari CDN on-demand (cache lokal setelahnya) — ini hanya
     untuk tampilan admin, bukan untuk gameplay client.

### 3.3 Region & versi client yang didukung (`belfast/data/versions.json`)

| Region | Client | Lua |
|---|---|---|
| CN | 9.7.445 | 69edd04e6d |
| EN | **9.3.395** | 69edd04e6d |
| JP | 9.3.511 | 69edd04e6d |
| KR | 8.5.85 | 69edd04e6d |
| TW | 8.5.210 | 69edd04e6d |

Zona waktu server per region sudah di-hardcode di `region.go`
(EN UTC-7, CN/TW UTC+8, JP/KR UTC+9, tanpa daylight saving).

---

## 4. Peta data — AzurLaneTools (PAKAI LANGSUNG)

### 4.1 AzurLaneData — data JSON hasil extract, auto-update

- Struktur: `<region>/{GameCfg, ShareCfg, sharecfgdata, buffCfg.json, skillCfg.json}`.
- Versi data yang terlacak di `versions/*.txt` (lebih lama dari versi client Belfast):
  CN 9.6.667, **EN 9.2.557**, JP 9.2.821, KR 8.4.137, TW 8.4.272.
- Hitungan isi EN (dihitung langsung dari file lokal):
  - `sharecfgdata/`: 24 file — `ship_data_template` **3.765** entri, `ship_data_statistics` **3.885**,
    `equip_data_template` **9.188**, `ship_data_breakout` **3.315** (di repo AzurLaneData;
    di `data/` Belfast angkanya sedikit lebih besar: 3.962 / 4.082 / 9.514 / 3.479 —
    konsisten dengan Belfast yang lebih baru).
  - `ShareCfg/`: 590 file — `ship_skin_template` **2.705** skin, `ship_data_group` **851** grup kapal,
    `skill_data_template` **3.018** skill.
  - File kunci lain: `ship_skin_words.json`, `item_data_statistics.json`,
    `item_virtual_data_statistics.json`, `chapter_template.json`, `world_chapter_template.json`,
    `task_data_template.json`, `shop_template.json`, `expedition_data_template.json`,
    `spweapon_data_statistics.json`, `enemy_data_statistics.json`, `gametip.json`,
    `weapon_property.json`, `bullet_template.json`, `barrage_template.json`, `aircraft_template.json`.
- Cara update: repo menyatakan "Will update automatically" — bot menarik data dari client terbaru
  tiap rilis dan commit JSON-nya. Konsumsi: `git pull` berkala (atau jadikan submodule di paket gabungan).

### 4.2 AzurLaneLuaScripts — logika client (Lua hasil extract)

- **Clone selesai 2 Des 2026: 2,9 GB, 237.156 file**, ±47,5 ribu file `.lua` per region
  (CN 47.599 / 556 MB, EN 47.636 / 573 MB, JP 47.341 / 553 MB, KR 47.116 / 553 MB, TW 47.452 / 549 MB).
  Repo menyatakan "Will update automatically".
- Versi Lua per region (`versions/*.txt`): CN 9.7.456, **EN 9.3.397**, JP 9.3.514, KR 8.5.86, TW 8.5.213.
  Catatan: Lua EN 9.3.397 sedikit lebih baru dari client EN Belfast (9.3.395) dan sama dengan
  versi commit terakhir Azurex ("9.3.397") — ketiganya konsisten dalam satu generasi rilis.
- Struktur EN (level atas): file root `main.lua`, `const.lua`, `config.lua`, `localconfig.lua`,
  `include.lua`, `classes.lua`, `skillcfg.lua`, `buffcfg.lua`, `cardcfg.lua`, `hotfix.lua`, `tolua.lua`,
  plus direktori: `controller/` (681 file), `framework/` (117), `gamecfg/` (**39.002** — mayoritas
  file Lua adalah data config yang digenerate), `mgr/` (158), `mod/` (1.605), `model/` (464:
  `const/`, `proxy/`, `util/`, `vo/`), `net/` (36 — termasuk `packer.lua`, `protocol.lua`,
  `protocol/`), `nodecanvas/`, `rouge/`, `sharecfg/` (1.474), `sharecfgdata/`, `support/`,
  `view/` (3.954 — UI), `fixed/`.
- Belfast memakainya sebagai sumber kebenaran: proto digenerate dari Lua
  (`internal/tools/proto_from_lua.py`), dan `versions.json` mem-pin commit Lua `69edd04e6d`
  untuk semua region.
- File kunci yang dikutip di code Belfast: `const.lua` (konstanta server: `TIME_ZONE_DATA`,
  `SERVER_TIME_ZONE_SWITCH_TIME`, `SERVER_DAYLIGHT_SAVEING_TIME = false`),
  `model/vo/server.lua` (definisi SERVERINFO/server list), `net/packer.lua` (framing paket),
  `yostarmgr.lua` (info gateway JP).
- AzurLaneData README menunjuk ke repo ini sebagai pasangan resminya.

### 4.3 Azurex (`Fernando2603/Azurex`) — downloader + extractor + parser aset/data

- **PAKAI LANGSUNG** untuk: download bundle dari CDN + extract + parse ke JSON.
  - Download: `azl download EN` (lewat lib `azlassets`); versi diambil dari gateway via protobuf
    (`download.py:get_version` — parsing `$az...$` version string per `VersionType`:
    AZL, PAINTING, MANGA, PIC, …). Versi jalan pertama default **9.3.125** (disebut di README).
  - Extract (`extract.py`, Unity 2022.3.62f3 sebagai fallback): `painting/` direkonstruksi via
    `azurpaint`, `cue/` diekstrak audionya, `emoji/` diproses khusus, Texture2D/Sprite lain
    di-export PNG (melewati `char` — Spine chibi — dan sprite `UISprite`).
  - Parser yang **sudah jalan**: BGM, Equipment, Meowfficer, Meowfficer Talent, Skill, Skin, Voiceline.
  - `ClientAssets/EN/`: hanya berisi version, hashes, dan difflog — **folder `AssetBundles`
    sengaja di-ignore** (terlalu besar, git tidak sanggup). File hash tersedia per kategori:
    `hashes-painting.csv`, `hashes-live2d.csv`, `hashes-bgm.csv`, `hashes-cv.csv`,
    `hashes-dorm.csv`, `hashes-manga.csv`, `hashes-map.csv`, `hashes-cipher.csv`.
  - Repo data hasil parse (`Fernando2603/AzurLane`): `ship.json` **baru ~20% lengkap**,
    `ship_wrapper.json` berisi raw data per kapal; penulis menyatakan tidak akan merilis
    script datamine/parser-nya (khawatir disalahgunakan untuk cheat) dan update ship.json
    tidak akan segera datang. **Jadi: Azurex bagus untuk aset + skin/skill/equipment,
    tapi JANGAN jadikan satu-satunya sumber data kapal — sumber kapal tetap AzurLaneData/Belfast.**
- Commit terakhir "9.3.397" (25 Nov 2026) — dekat dengan versi client EN Belfast (9.3.395).

---

## 5. Peta aset — PaintingExtract + Live2D + lokasi di APK/OBB (PAKAI LANGSUNG tool-nya)

### 5.1 Lokasi aset

- **Package Android:** EN `com.YoStarEN.AzurLane`, CN `com.bilibili.azurlane`.
  Data game di `Android/data/<package>/files/` (AssetBundles hasil download dari CDN,
  bukan di dalam APK itu sendiri — APK hanya bootstrap + sebagian kecil aset).
- **Bundle list & CDN (dari `gateway.go` Belfast):**
  EN `https://blhxusstatic.yo-star.com`, JP `https://blhxstatic.yo-star.com`,
  CN `https://line3-patch-blhx.bilibiligame.net`, KR `http://blcdn.imtxwy.com`,
  TW `http://blhxstatic.azurlane.tw`.
  Pola: `<cdn>/android/hash/<version>` (daftar bundle) → `<cdn>/android/resource/<md5>` (bundle).
- **Jalur di dalam bundle (nama logis, dari Azurex `extract.py` + docs SKIN):**
  `painting/<nama>` (standing art), `paintingface/` (ekspresi/difference wajah),
  `char/` (Spine chibi — sprite + `.atlas`), `live2d/<nama>` (model Live2D),
  `bg/` (background), `squareicon/` / `qicon` (ikon kapal), `cue/` (audio/voice/BGM, file `.b`),
  `emoji/`, `shipyard` / `banner` (gambar pelabuhan & banner skin), `manga/`, `map/`, `dorm/`.
  Skin punya kunci: `painting` (dengan background khusus skin) vs `painting_n`
  (tanpa background), plus `background`, `background2` (blur), `bgm`, `chibi`, `icon`.

### 5.2 Kenapa painting harus di-"restore" dari Texture2D + Mesh

- Painting di Azur Lane **bukan satu file PNG utuh**. Di bundle, painting adalah **prefab Unity
  berisi komponen MeshImage**: sebuah mesh yang dipotong dari texture atlas yang di-pack
  (`painting/<...>_tex`), vertex mesh dalam piksel gambar asli (`mRawSpriteSize`) dan UV di atlas.
  Prefab root biasanya keseluruhan painting (atau background), child-nya layer di atasnya
  (`layers/<nama>_rw` karakter resolusi lebih tinggi, `<nama>_bj1`, …).
- Karena itu AssetStudio saja hanya memberi potongan texture + mesh mentah. Untuk gambar utuh,
  tiap quad/segitiga mesh harus ditempel ulang pada posisi vertex-nya sesuai UV
  (metode `nobbyfix/AzurLane-AssetDownloader` `imgrecon.py`, dipakai ulang oleh
  `azurpaint` di Azurex dan `internal/unity/painting.go` di Belfast — per segitiga,
  jadi mesh apapun bisa).
- Syarat minimal PaintingExtract: **minimal 1 Texture2D (.png) + 1 Mesh (.obj)**.
  Fitur tambahannya: tempel ekspresi wajah (`paintingface`, masih rencana pakai Path_ID),
  potong Spine chibi (butuh Texture2D + `.atlas`), potong Sprite Unity (butuh Texture2D + Dump `.txt`).
- **Tool yang dipakai:** AssetStudio (Perfare) untuk unpack, UABE (DerPopo) untuk Path_ID
  dan re-pack Unity, UnityPy (dipakai Azurex), `azurpaint`, UnityLive2DExtractor (untuk Live2D),
  dan `internal/unity` Belfast (Go, untuk serve painting/live2d di back-office).
- **PaintingExtract sendiri sudah tua (2021)** — GUI Python (Tkinter), berorientasi Windows
  (ada path `core\assets\...` hardcode backslash di `Main.py`), dokumentasi Mandarin + tutorial Bilibili.
  Konsepnya masih benar, tapi untuk pipeline modern **pakai Azurex/`azurpaint`/UnityPy**
  dan/atau `internal/unity` Belfast; PaintingExtract disimpan sebagai referensi/arsip.

### 5.3 APK EN — sumber & ukuran (TIDAK di-download di pemetaan ini)

- **Versi yang cocok dengan Belfast: EN 9.3.395** (package `com.YoStarEN.AzurLane`).
- Sumber: Google Play (resmi) / situs YoStar; mirror APKPure dan sejenisnya.
  **Link dan ukuran pasti TIDAK dicatat di sini karena belum diverifikasi lewat browser**
  — perlu cek langsung (APK saja biasanya ratusan MB, total install + data download
  dari CDN mencapai hitungan GB; jangan download file >500 MB tanpa konfirmasi ukuran dulu).
  Tindak lanjut untuk parent agent: verifikasi link APKPure + ukuran APK EN 9.3.395 via browser.

---

## 6. Inventaris lengkap untuk rebuild (paket gabungan)

### 6.1 Klasifikasi sumber — mana yang ADA, mana yang TIDAK ADA

| Komponen | Status sumber | Keterangan |
|---|---|---|
| Server code (gateway + game + DB + admin) | ✅ **ADA — Belfast (Go)** | Paling lengkap; pakai langsung |
| Server code alternatif | ✅ ADA — Moli (Kotlin) | Setengah jadi, CN-focused; referensi saja |
| Data kapal/skin/skill/equipment (JSON) | ✅ **ADA — AzurLaneData + `data/` Belfast** | Auto-update; hitungan di §4 |
| Lua script client (logika + definisi proto) | ✅ **ADA — AzurLaneLuaScripts** | Clone masih jalan; pin commit `69edd04e6d` |
| Downloader + extractor + parser aset | ✅ **ADA — Azurex + azlassets** | Parser kapal belum lengkap (§4.3) |
| Painting restore | ✅ **ADA — PaintingExtract / azurpaint / `internal/unity` Belfast** | Pakai Azurex/Belfast, bukan PaintingExtract 2021 |
| Aset Unity (painting, Live2D, Spine, bg, UI, ikon, suara/BGM) | ⚠️ **HANYA DARI APK/CDN — tidak ada di repo manapun** | Download dari CDN resmi / extract dari APK sendiri; **jangan push ke repo publik** |
| Config client (server list, version, manifest bundle) | ⚠️ **HASIL EXTRACT / runtime** | Server list dikirim gateway; version+hash dari `CS_10800`/CDN; manifest = hash list di `ClientAssets` Azurex |
| **Client Unity asli Azur Lane (C# / IL2CPP)** | ❌ **TIDAK ADA source aslinya** | Closed source. Yang ada hanya decompile / metadata IL2CPP — ini target REA (lihat §8) |
| SDK pembayaran/login (bilibili/YoStar) | ⚠️ **SEBAGIAN — Moli punya skeleton SDK emulation** | Belfast tidak mengemulasi SDK (login langsung gateway); payment tidak relevan untuk offline |

### 6.2 Struktur folder usulan paket gabungan `~/workspace/azur-lane-offline/`

```
azur-lane-offline/
├── research/                      # (sudah ada) clone + laporan ini
│   ├── belfast/                   # clone ggmolly/belfast (jangan edit di sini; upstream)
│   ├── AzurLaneData/              # clone AzurLaneTools/AzurLaneData
│   ├── AzurLaneLuaScripts/        # clone AzurLaneTools/AzurLaneLuaScripts
│   ├── Azurlane-Moli/             # clone Moli13337/Azurlane (referensi)
│   ├── AzurLanePaintingExtract/   # clone (arsip/referensi)
│   ├── Azurex/                    # clone Fernando2603/Azurex
│   └── PEMETAAN-AZUR-LANE.md      # laporan ini
├── server/                        # YANG DIPAKAI: Belfast (submodule / copy kerja)
│   └── belfast/                   # + config lokal: .cache/belfast.db, BELFAST_DATA
├── data/                          # data game (submodule AzurLaneData + data/ Belfast)
│   ├── EN/  CN/  JP/  KR/  TW/    # sharecfgdata, ShareCfg, GameCfg, server/
│   └── versions.json
├── lua/                           # AzurLaneLuaScripts (submodule; sumber proto)
├── assets/                        # LOKAL SAJA — JANGAN PUSH KE GIT PUBLIK
│   ├── bundles/                   # AssetBundles mentah dari CDN/APK (GB-an)
│   ├── extracted/                 # hasil extract: painting/, live2d/, char/, bg/, cue/, ...
│   └── hashes/                    # hash list per versi (dari Azurex ClientAssets)
├── client/                        # (kosong dulu) hasil REA client — lihat §8
│   ├── decompiled/                # IL2CPP dump / decompile (lokal saja)
│   └── notes/                     # temuan REA: endpoint, enkripsi, format bundle
├── docs/                          # mapping, cara jalan, catatan versi
└── .gitignore                     # assets/, client/decompiled/, *.db, .cache/
```

Aturan repo publik nantinya: yang masuk git hanya `server/`, `data/` (JSON publik),
`lua/`, `docs/`, dan script. `assets/` + `client/decompiled/` **selalu di-`.gitignore`**.

---

## 7. PAKAI LANGSUNG vs BELUM ADA (perlu REA / deep research)

### ✅ PAKAI LANGSUNG — sudah ada, jangan tulis ulang

1. **Belfast** — server, gateway, SQLite, admin, data 5 region, parser Unity, tap capture.
2. **AzurLaneData** — semua tabel JSON (kapal 3.7–3.9k entri, skin 2.7k, skill 3.0k,
   equipment 9.1–9.5k). Auto-update via git pull.
3. **AzurLaneLuaScripts** — Lua client + sumber definisi proto Belfast.
4. **Azurex (+ azlassets, azurpaint, UnityPy)** — download bundle dari CDN, extract,
   rekonstruksi painting, parse skin/skill/equipment/BGM/voiceline.
5. **PaintingExtract** — referensi metode restore painting (tool 2021, arsip).
6. **Moli (Kotlin)** — referensi arsitektur kedua + contoh `hosts` + skeleton emulasi SDK
   bilibili (port 443/8081). **Bukan** basis utama (setengah jadi, terakhir Jun 2026).
7. **Alur client → server lokal** — hosts/DNS redirect gateway `:80` + server list Belfast.

### ❌ BELUM ADA — bolong, ini yang dicari pakai REA / deep research

1. **Client Unity asli (source C#)** — tidak open source. Yang bisa didapat: IL2CPP dump
   (`libil2cpp.so` + `global-metadata.dat`) via REA/Ghidra/Il2CppDumper, dan decompile
   `Assembly-CSharp.dll` hasil dump. Target: tahu cara client memuat bundle, memverifikasi
   hash, dan meng-handle paket — supaya bisa (a) memastikan Belfast kompatibel penuh,
   (b) kalau mau, mem-patch client (mis. ganti gateway bawaan) tanpa hosts.
2. **Detail protokol yang masih stub/static di Belfast** — daftar paket `missing/stub`
   dari `cmd/packet_progress` + capture `tap` terhadap server resmi untuk paket yang belum
   dijawab stateful (terutama battle/world boss/guild/event terbaru).
3. **Aset bundle itu sendiri** — belum di-download (GB-an). Perlu: `azl download EN` versi
   9.3.395 (atau versi yang cocok), lalu extract; catat hash list per versi.
4. **Data kapal hasil parse Azurex (`ship.json`)** — baru 20%; bukan prioritas karena
   AzurLaneData sudah lengkap, tapi perlu dicek apakah ada field yang hanya ada di sana.
5. **Mode offline murni Belfast** — belum ada flag resmi: relay `CS_10800` ke upstream +
   CDN download aset masih butuh internet saat pertama kali. Perlu riset: serve hash dari
   cache lokal / `--upstream-gateway` ke diri sendiri, dan pre-seed bundle ke client.
6. **Cara jalan di HP (non-root)** — belum diuji: hosts tanpa root, DNS LAN, Termux
   (port 80 butuh root di Android), atau server di laptop satu LAN. Ini ranah user
   ("nanti dia yang akalin sendiri") — dicatat sebagai opsi di §9, bukan dikerjakan di sini.
7. **Patch client (opsional, kalau mau tanpa hosts)** — ganti hostname gateway di dalam
   APK (smali/IL2CPP patch) — butuh REA; belum ada repo jadi yang melakukannya untuk EN 9.3.x.

---

## 8. Cara offline yang realistis (urut dari paling gampang)

### Opsi A — Client asli + Belfast di LAN (direkomendasikan, paling sedikit kerja baru)

1. Build Belfast (`make build`), jalankan di laptop/PC/server kecil satu LAN dengan HP:
   `belfast --region EN --db .cache/belfast.db` (listen `:80`, admin `:8081`).
2. Arahkan `blhxusgate.yo-star.com` ke IP laptop (DNS lokal / hosts di HP root / aplikasi
   VPN-hosts). Install APK EN **9.3.395**, biarkan download semua data dari CDN resmi sekali.
3. Main. Setelah bundle lengkap di HP + hash ter-cache, kebutuhan internet tinggal
   relay `CS_10800` (lihat §3.2) — target berikutnya untuk dimatikan total.

### Opsi B — Belfast di HP (Termux / root)

- Go bisa jalan di Termux, tapi bind port 80 butuh root; tanpa root, jalankan Belfast di
  port tinggi + forward — client tetap menghubungi gateway di port 80, jadi tetap butuh
  sesuatu yang mendengarkan di 80 (root / `iptables` redirect). **Belum teruji — perlu eksperimen user.**

### Opsi C — Rebuild client Unity baru pakai aset extract (JANGAN dulu)

- Butuh: semua aset extract + semua data JSON + Lua + tulis ulang seluruh UI/battle/client
  dari nol di Unity. **Tidak ada repo jadi yang lengkap untuk ini.** Estimasi kerja: orde
  bulan–tahun, bukan akhir pekan. Jalur ini hanya masuk akal sebagai proyek jangka panjang
  setelah Opsi A jalan dan semua aset + protokol sudah dipetakan.

---

## 9. Opsi jalan di HP lokal (ringkas)

| Opsi | Cara | Berat |
|---|---|---|
| A. Client asli + Belfast di laptop/LAN | hosts/DNS redirect gateway → server di LAN; APK resmi 9.3.395 | Ringan; server sudah jadi |
| B. Client asli + Belfast di HP | Termux + root (port 80) atau redirect port | Menengah; belum teruji |
| C. Rebuild client Unity baru | Tulis ulang client dari aset extract | Sangat berat; belum ada repo jadi |

---

## 10. Batasan & risiko

- **DMCA / hak cipta:** aset (painting, Live2D, suara, BGM, UI art) milik Manjuu/Yongshi/YoStar.
  Jangan push aset hasil rip ke repo publik; repo publik = code + data JSON publik + docs saja.
  Data JSON/Lua hasil extract selama ini dibiarkan hidup oleh komunitas (AzurLaneTools dkk.),
  tapi aset biner adalah garis merah yang berbeda.
- **Belfast masih partial/unstable:** banyak handler masih stub/static; update client resmi
  (versi baru) bisa mematahkan kompatibilitas sampai Belfast ikut update; tidak ada jaminan
  semua event/battle terbaru jalan.
- **Version drift:** AzurLaneData EN (9.2.557) tertinggal dari client Belfast (9.3.395);
  selalu samakan versi client ↔ data ↔ Lua (`69edd04e6d`).
- **Akun & ToS:** main di server sendiri tidak menyentuh akun resmi, tapi memodifikasi client
  / memakai APK dari mirror punya risiko keamanan sendiri (pastikan sumber APK terpercaya).
- **Ukuran:** AzurLaneData 2,1 GB, Belfast 484 MB, Moli 456 MB — paket gabungan + bundle
  game (GB-an) butuh disk besar; jangan taruh bundle di git.
- **Yang tidak dikerjakan di pemetaan ini:** tidak ada push GitHub, tidak ada download APK/bundle,
  tidak ada build/test Belfast, tidak ada REA client. Clone `AzurLaneLuaScripts` selesai
  (2,9 GB, 237.156 file) dan sudah dihitung isinya di §4.2.

## 11. Langkah berikutnya yang disarankan

1. **(Selesai — lihat §4.2)** Clone `AzurLaneLuaScripts` selesai: 2,9 GB, 237.156 file,
   EN 47.636 file Lua (versi 9.3.397); modul utama `view/` 3.954, `mod/` 1.605,
   `sharecfg/` 1.474, `controller/` 681, `model/` 464, `net/` 36, `gamecfg/` 39.002.
2. **Verifikasi via browser (parent agent):** link + ukuran APK EN 9.3.395 (APKPure/Play) —
   jangan download >500 MB sebelum ukuran dikonfirmasi.
3. **Coba build & jalanin Belfast lokal (laptop):** `make build`, jalankan `--region EN`,
   cek admin di `127.0.0.1:8081` dan login client lewat DNS/hosts redirect.
4. **Download bundle EN 9.3.395 via Azurex/`azl download EN`** ke `assets/bundles/` (lokal saja),
   lalu extract painting/Live2D sampel untuk validasi pipeline.
5. **REA client (nanti, kalau ada yang bolong):** dump IL2CPP APK EN 9.3.395, cari:
   gateway/hostname bawaan, verifikasi hash aset, dan paket yang masih stub di Belfast.
   Gunakan `tap` Belfast untuk capture paket vs server resmi.
6. **Baru setelah itu** bentuk repo publik gabungan sesuai struktur §6.2 (code + docs saja),
   dengan `.gitignore` untuk `assets/` dan hasil decompile.
