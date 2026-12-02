# Inventaris Rebuild — Azur Lane Offline

> Tanggal: 2 Des 2026. Lokasi kerja lokal: `~/workspace/azur-lane-offline/`
> Prinsip: **jangan bikin dari 0 — pakai repo yang sudah ada apa adanya.**
> Semua angka di bawah ini dihitung/dibaca langsung dari clone lokal di `research/`
> (bukan dari ingatan). Tidak ada file besar yang di-copy ke sini — hanya referensi path.
> Tidak ada push GitHub, tidak ada download APK/bundle dalam pekerjaan ini.

Sumber pemetaan utama: `research/PEMETAAN-AZUR-LANE.md`
Laporan REA (APK belum ada): `apk/REA-AZUR-LANE-9.3.23.md`

---

## 1. Ringkasan: apa yang dipakai langsung, apa yang bolong

| Komponen | Status | Sumber |
|---|---|---|
| Server (gateway + game + SQLite + admin) | ✅ ADA, pakai langsung | `research/belfast/` (ggmolly/belfast) |
| Data game JSON (kapal/skin/skill/equipment) | ✅ ADA, pakai langsung | `research/AzurLaneData/` + `research/belfast/data/` |
| Lua script client (logika + definisi proto) | ✅ ADA, pakai langsung | `research/AzurLaneLuaScripts/` |
| Downloader + extractor + parser aset | ✅ ADA, pakai langsung | `research/Azurex/` |
| Restore painting (Texture2D + Mesh) | ✅ ADA (referensi/arsip) | `research/AzurLanePaintingExtract/` |
| Server alternatif (Kotlin) | ✅ ADA, referensi saja | `research/Azurlane-Moli/` |
| Aset Unity (painting, Live2D, Spine, bg, UI, suara/BGM) | ⚠️ TIDAK ADA di repo manapun — hanya dari APK/CDN | Harus di-download sendiri, **jangan push ke repo publik** |
| Client Unity asli Azur Lane (C# / IL2CPP) | ❌ TIDAK ADA source aslinya (closed source) | Target REA setelah APK dari user ada |
| Mode offline murni Belfast (tanpa relay upstream) | ❌ Belum ada flag resmi | Riset lanjutan (lihat §7) |

---

## 2. Belfast — server utama (PAKAI LANGSUNG)

- **Lokasi lokal:** `research/belfast/`
- **Upstream:** https://github.com/ggmolly/belfast
- **Commit lokal:** `8eaa50b` — 21 Nov 2026, "chore(data): add the juus posts 679, 680, 20017"
- **Ukuran clone:** 484 MB (termasuk `data/` 5 region, masing-masing ±87–89 MB)
- **Bahasa / toolchain:** Go 1.27.2 (`go.mod`: `module github.com/ggmolly/belfast`, `go 1.27.2`);
  butuh `protoc` + `protoc-gen-go` dan Python untuk generate proto dari Lua
- **Isi kunci (dihitung/dibaca dari repo):**
  - `internal/game/` — 219 file handler; ~510 registrasi handler di `Game.Register()`
    (login/player, dorm, build, battle, chapter, world/Operation Siren, guild, exercise,
    commissions, shops, skins, meowfficer, island, educate, apartment, dst.)
  - `internal/protocol/packets_gen.go` — 654 packet ID
  - `internal/protobuf/` — 1.886 file protobuf (digenerate dari Lua, lihat `Makefile`)
  - `internal/unity/` — parser AssetBundle sendiri (painting, live2d, mesh, texture, ASTC/ETC)
  - `internal/admin/` — ~40 file back-office web (pemain, dock, inventory, mail, shop, guild, aset, moderasi, log)
  - `cmd/belfast`, `cmd/tap` (capture proxy transparan, relay paket ke upstream sambil decode ke JSONL),
    `cmd/packet_progress` (status per paket: missing / stub / static / stateful)
  - `data/<region>/` — data game ikut di repo: `sharecfgdata/` (EN: 20 file), `ShareCfg/` (EN: 281 file),
    `GameCfg/story.json`, `server/` (battle_exp, build_times, drop_packs, meowfficer_talents, juus_posts, …)
  - `admin/` — back-office web (build: `npm ci && npm run build`, target `make admin`)
- **Versi client yang didukung (`data/versions.json`, dibaca langsung):**

  | Region | Client | Lua pin |
  |---|---|---|
  | CN | 9.7.445 | 69edd04e6d |
  | EN | **9.3.395** | 69edd04e6d |
  | JP | 9.3.511 | 69edd04e6d |
  | KR | 8.5.85 | 69edd04e6d |
  | TW | 8.5.210 | 69edd04e6d |

- **Cara build (dari `Makefile` repo):** `make all` (lua-proto + proto) lalu `make build` → `bin/belfast`
- **Cara jalan (dari pemetaan §3.1 — flag yang dibaca dari repo):**
  - `belfast` tanpa subcommand = server; `--listen` default `0.0.0.0:80`
    (gateway + game server berbagi port ini)
  - `--region` default `EN` (pilihan EN, CN, JP, KR, TW)
  - `--db` default `.cache/belfast.db` — **SQLite** (`modernc.org/sqlite`); tidak ada Postgres di `go.mod`
  - `--server-host` default `127.0.0.1`, `--server-port` default `80`
  - `--admin` default `127.0.0.1:8081` (kosongkan untuk disable); password via `--admin-password` / env `BELFAST_ADMIN_PASSWORD`
  - `--upstream-gateway` — gateway resmi untuk relay `CS_10800` (cek hash aset); default gateway resmi region aktif
  - Subcommand: `mail`, `notice`
  - Override data: env `BELFAST_DATA` (layout yang diterima = layout AzurLaneData)
- **Cara client diarahkan:** client resmi menghubungi gateway per region lewat port 80
  (EN `blhxusgate.yo-star.com:80`). Belfast tidak mem-patch APK — yang dialihkan adalah
  resolusi hostname gateway itu ke IP server lokal lewat file `hosts` / DNS lokal.
  Setelah login, server list Belfast berisi 1 server "Belfast" dan client connect TCP ke sana.
- **Ketergantungan internet yang tersisa (belum offline murni):**
  1. `CS_10800` (cek versi/hash aset) di-relay ke gateway resmi (cache 10 menit, retry 30 detik).
  2. Download AssetBundles dari CDN resmi (EN `https://blhxusstatic.yo-star.com`) — sekali saja,
     setelah bundle lengkap di HP, game bisa jalan offline.
  3. Back-office mengambil aset dari CDN on-demand (cache lokal setelahnya) — hanya untuk tampilan admin.
- **Catatan:** banyak handler masih stub/static — jangan asumsikan semua fitur jalan penuh.
  Data EN Belfast lebih baru daripada AzurLaneData EN (lihat §3).

## 3. AzurLaneData — data JSON game (PAKAI LANGSUNG)

- **Lokasi lokal:** `research/AzurLaneData/`
- **Upstream:** https://github.com/AzurLaneTools/AzurLaneData
- **Commit lokal:** `4cca5c2` — 8 Mei 2026, "update [KR]: 8.4.136 -> 8.4.137"
- **Ukuran clone:** 2,1 GB (EN saja 401 MB)
- **Struktur:** `<region>/{GameCfg, ShareCfg, sharecfgdata, buffCfg.json, skillCfg.json}`, plus `versions/`
- **Versi data (`versions/*.txt`, dibaca langsung):** CN 9.6.667, **EN 9.2.557**, JP 9.2.821, KR 8.4.137, TW 8.4.272
  — EN di sini **tertinggal** dari client Belfast (9.3.395); untuk versi terbaru pakai `data/` bawaan Belfast.
- **Hitungan isi EN — dihitung langsung dari file JSON lokal (Python `len()`):**

  | File | Entri |
  |---|---|
  | `sharecfgdata/ship_data_template.json` | 3.765 |
  | `sharecfgdata/ship_data_statistics.json` | 3.885 |
  | `sharecfgdata/equip_data_template.json` | 9.188 |
  | `sharecfgdata/ship_data_breakout.json` | 3.315 |
  | `ShareCfg/ship_skin_template.json` | 2.705 |
  | `ShareCfg/ship_data_group.json` | 851 |
  | `ShareCfg/skill_data_template.json` | 3.018 |

  `sharecfgdata/`: 24 file. `ShareCfg/`: 590 file. File kunci lain: `ship_skin_words.json`,
  `item_data_statistics.json`, `item_virtual_data_statistics.json`, `chapter_template.json`,
  `world_chapter_template.json`, `task_data_template.json`, `shop_template.json`,
  `expedition_data_template.json`, `spweapon_data_statistics.json`, `enemy_data_statistics.json`,
  `gametip.json`, `weapon_property.json`, `bullet_template.json`, `barrage_template.json`,
  `aircraft_template.json`.
- **Perbandingan dengan `data/` Belfast EN (dihitung langsung, lebih baru):**
  ship_data_template 3.962, ship_data_statistics 4.082, equip_data_template 9.514,
  ship_data_breakout 3.479, ship_data_group 896, skill_data_template 3.235.
  Catatan: di Belfast, `ship_skin_template.json` ada di `sharecfgdata/`, bukan di `ShareCfg/`
  (di `ShareCfg/` Belfast hanya ada `equip_skin_template.json` dan `island_skin_template.json`).
- **Cara update:** repo menyatakan "Will update automatically" — konsumsi via `git pull` berkala
  (atau jadikan submodule di paket gabungan).

## 4. AzurLaneLuaScripts — logika client (PAKAI LANGSUNG)

- **Lokasi lokal:** `research/AzurLaneLuaScripts/`
- **Upstream:** https://github.com/AzurLaneTools/AzurLaneLuaScripts
- **Commit lokal:** `1281be757` — 1 Des 2026, "update [JP]: 9.3.514 -> 9.3.514"
- **Ukuran clone:** 2,9 GB; total 237.156 file (angka dari pemetaan sebelumnya)
- **EN saja:** 573 MB, **47.636 file `.lua`** (dihitung langsung dengan `find -name '*.lua'`)
- **Versi Lua per region (`versions/*.txt`, dibaca langsung):** CN 9.7.456, **EN 9.3.397**,
  JP 9.3.514, KR 8.5.86, TW 8.5.213
- **Struktur EN — hitungan file `.lua` per direktori (dihitung langsung):**

  | Direktori | File `.lua` |
  |---|---|
  | `gamecfg/` (mayoritas = data config hasil generate) | 39.002 |
  | `view/` (UI) | 3.954 |
  | `mod/` | 1.605 |
  | `sharecfg/` | 1.474 |
  | `controller/` | 681 |
  | `model/` (const/, proxy/, util/, vo/) | 464 |
  | `mgr/` | 158 |
  | `framework/` | 117 |
  | `net/` (termasuk `packer.lua`, `protocol.lua`, `protocol/`) | 36 |

  File root: `main.lua`, `const.lua`, `config.lua`, `localconfig.lua`, `include.lua`,
  `classes.lua`, `skillcfg.lua`, `buffcfg.lua`, `cardcfg.lua`, `hotfix.lua`, `tolua.lua`, dst.
- **Peran:** sumber kebenaran definisi proto Belfast (`internal/tools/proto_from_lua.py`);
  `versions.json` Belfast mem-pin commit Lua `69edd04e6d` untuk semua region.
  File kunci yang dikutip code Belfast: `const.lua`, `model/vo/server.lua`,
  `net/packer.lua`, `yostarmgr.lua`.
- **Catatan versi:** Lua EN 9.3.397 sedikit lebih baru dari client EN Belfast (9.3.395) —
  ketiganya (Lua, Azurex, Belfast) konsisten dalam satu generasi rilis.

## 5. Azurex — downloader + extractor + parser aset (PAKAI LANGSUNG)

- **Lokasi lokal:** `research/Azurex/`
- **Upstream:** https://github.com/Fernando2603/Azurex
- **Commit lokal:** `f1fd344` — 25 Nov 2026, "9.3.397"
- **Ukuran clone:** 70 MB
- **Bahasa:** Python (`pyproject.toml`); script utama: `download.py`, `extract.py`, `parse.py`,
  `update.py`, `check.py`, `commit.py`, `config.py`, `linker.py`, `reload_painting.py`
- **Fungsi (dari README + `extract.py`):**
  - Download bundle dari CDN via lib `azlassets` (`azl download EN`); versi diambil dari
    gateway via protobuf (`download.py:get_version`). README menyebut versi jalan pertama
    default **9.3.125**.
  - Extract (`extract.py`, Unity 2022.3.62f3 sebagai fallback): `painting/` direkonstruksi via
    `azurpaint`, `cue/` diekstrak audionya, `emoji/` diproses khusus, Texture2D/Sprite lain
    di-export PNG (melewati `char` — Spine chibi — dan sprite `UISprite`).
  - Parser yang sudah jalan: BGM, Equipment, Meowfficer, Meowfficer Talent, Skill, Skin, Voiceline.
- **Data hash yang ikut di repo:** `ClientAssets/EN/` — hanya version, hashes, dan difflog;
  folder `AssetBundles` sengaja di-ignore (terlalu besar). Detail hitungan ada di `PETA-ASET.md`.
- **Batasan (dari pemetaan):** repo data hasil parse (`Fernando2603/AzurLane`) — `ship.json`
  baru ~20% lengkap; penulis menyatakan tidak akan merilis script datamine/parser-nya.
  **Jadi Azurex bagus untuk aset + skin/skill/equipment, tapi JANGAN jadikan satu-satunya
  sumber data kapal — sumber kapal tetap AzurLaneData/Belfast.**

## 6. AzurLanePaintingExtract — restore painting (ARSIP / REFERENSI)

- **Lokasi lokal:** `research/AzurLanePaintingExtract/`
- **Upstream:** https://github.com/azurlane-doujin/AzurLanePaintingExtract-v1.0
- **Commit lokal:** `0aaeae2` — 17 Nov 2021, "add inplace change location"
- **Ukuran clone:** 3,2 MB
- **Bahasa:** Python, GUI (entry `Main.py`, `core/src/frame_classes/main_frame.py`, dsb.)
- **Fungsi (dari README repo, Mandarin):**
  - Restore painting: minimal 1 Texture2D (`.png`) + 1 Mesh (`.obj`)
  - Tempel ekspresi wajah (`paintingface`)
  - Potong Spine chibi: Texture2D + `.atlas`/`.atlas.txt`
  - Potong Sprite Unity: Texture2D + Dump (`.txt`, pakai Path_ID)
  - Tool pendukung yang disebut: AssetStudio (Perfare), UABE (DerPopo)
- **Status:** terakhir update 2021, berorientasi Windows (ada path `core\assets\...` hardcode
  backslash di `Main.py`), dokumentasi Mandarin + tutorial Bilibili.
  Konsepnya masih benar, tapi untuk pipeline modern **pakai Azurex/`azurpaint`/UnityPy**
  dan/atau `internal/unity` Belfast; PaintingExtract disimpan sebagai referensi/arsip.

## 7. Azurlane-Moli — server Kotlin (REFERENSI SAJA, BUKAN BASIS UTAMA)

- **Lokasi lokal:** `research/Azurlane-Moli/`
- **Upstream:** https://github.com/Moli13337/Azurlane
- **Commit lokal:** `f3c4533` — 24 Jun 2026, "更新 README.md"
- **Ukuran clone:** 456 MB (termasuk `resources/` 429 MB, CN-focused)
- **Bahasa:** Kotlin (Gradle: `build.gradle.kts`, `settings.gradle.kts`, `gradlew`)
- **Modul:** `azurlane-app`, `azurlane-core`, `azurlane-data`, `azurlane-infra`,
  `azurlane-proto`, `azurlane-sdk`, `azurlane-server`, `azurlane-admin`, `azurlane-test`
- **Yang berguna:** contoh file `hosts` (redirect gateway), skeleton emulasi SDK,
  arsitektur kedua sebagai pembanding Belfast.
- **Catatan:** penulisnya sendiri mengakui setengah jadi; klaim "versi 9.7.205" dari hasil
  search **tidak terverifikasi** di file repo (`config.yaml` punya `version: []` kosong).
  Terakhir commit Juni 2026 — jangan jadikan basis utama.

## 8. Yang TIDAK ADA di repo manapun (bolong — perlu APK / REA / deep research)

1. **Aset Unity itu sendiri** — painting, Live2D, Spine chibi, background, UI art, ikon,
   suara, BGM. Tidak ada di repo manapun. Jalur dapatnya: download bundle dari CDN resmi
   via Azurex (`azl download EN`) atau extract dari APK/OBB sendiri. Peta hash-nya ada di
   `PETA-ASET.md`. **Jangan push aset hasil rip ke repo publik (DMCA).**
2. **Client Unity asli (source C# / IL2CPP)** — closed source. Yang bisa didapat setelah APK
   ada: IL2CPP dump (`libil2cpp.so` + `global-metadata.dat`), decompile, dan temuan REA
   (endpoint bawaan, verifikasi hash aset, paket yang masih stub di Belfast).
   Perintah REA yang disiapkan ada di `apk/REA-AZUR-LANE-9.3.23.md` §3.
3. **Detail protokol yang masih stub/static di Belfast** — daftar paket missing/stub dari
   `cmd/packet_progress` + capture `tap` terhadap server resmi untuk paket yang belum
   dijawab stateful.
4. **Mode offline murni Belfast** — belum ada flag resmi: relay `CS_10800` ke upstream +
   CDN download aset masih butuh internet saat pertama kali. Riset: serve hash dari cache
   lokal / `--upstream-gateway` ke diri sendiri, dan pre-seed bundle ke client.
5. **Cara jalan di HP (non-root)** — belum diuji: hosts tanpa root, DNS LAN, Termux
   (bind port 80 butuh root di Android). Ini ranah user ("nanti dia yang akalin sendiri").
6. **Patch client (opsional)** — ganti hostname gateway di dalam APK (smali/IL2CPP patch)
   supaya tidak butuh hosts — butuh REA; belum ada repo jadi untuk EN 9.3.x.
7. **Data kapal hasil parse Azurex (`ship.json`)** — baru ~20%; bukan prioritas karena
   AzurLaneData sudah lengkap.

## 9. Rencana submodule paket gabungan (tidak di-copy, hanya referensi)

Struktur repo `game-offline/` (lokal, lihat folder `game-offline/`):
`game-offline/submodules.txt` berisi daftar submodule yang direncanakan beserta commit pin.
Aturan: yang masuk git hanya code server, data JSON publik, Lua, docs, dan script.
`assets/`, `client/decompiled/`, `*.db`, `.cache/`, `*.apk`, `*.xapk`, `*.obb`
**selalu di-`.gitignore`** (lihat `game-offline/.gitignore`).

## 10. Catatan versi (penting — jangan campur)

| Sumber | Versi EN |
|---|---|
| Belfast `data/versions.json` — client EN | 9.3.395 |
| AzurLaneLuaScripts `versions/EN.txt` | 9.3.397 |
| Azurex commit terakhir | 9.3.397 |
| AzurLaneData `versions/EN.txt` | 9.2.557 (tertinggal) |
| APK store (laporan REA) — **belum terverifikasi sebagai build yang sama** | 9.3.23 (versionCode 93023) |

Skema penomoran store (9.3.23) dan internal client (9.3.395) berbeda — jangan diasumsikan
sama sebelum APK dari user diperiksa hash + `global-metadata.dat`-nya.
