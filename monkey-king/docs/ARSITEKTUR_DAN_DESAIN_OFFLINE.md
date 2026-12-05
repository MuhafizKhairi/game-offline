# Monkey King: Arena of Heroes (v3.5.52 / Patch v3.5.70) — Master README & Panduan AI (Full Offline Edition)

> **[!IMPORTANT] INSTRUKSI WAJIB UNTUK SEMUA AI (ATURAN KEASLIAN GAME & PROTOKOL HEMAT TOKEN)**
> Jika Anda adalah AI (Claude, GPT, Gemini, Antigravity, DeepSeek, dll.) yang baru memulai sesi baru di proyek ini, **PATUHI 7 ATURAN UTAMA BERIKUT**:
> 1. **100% GAME ASLI (DILARANG MEMBUAT UI / ASET PALSU ATAU BIKIN GAME DARI NOL!):**
>    * Proyek ini **BUKAN** membuat game tiruan/kloningan dari nol, melainkan **memodifikasi script Lua asli dari game *Monkey King: Arena of Heroes* (`com.playbest.zzxy`)** agar berjalan 100% offline dengan **seluruh UI asli (`.csb`), animasi Spine asli (`.sab`), suara/voice asli (`.acb`), video cutscene asli (`.usm`), dan 1.403 tabel database asli (`app/config/*.lua`)** yang sudah 100% lengkap di `d:\buat ba\MonkeyKing_Project\`.
>    * **DILARANG KERAS** membuat gambar/UI placeholder buatan sendiri atau menghapus menu asli game. Semua tampilan, popup, efek, dan mekanik visual harus 100% sama persis dengan game aslinya, kecuali penyesuaian sistem offline yang tertulis di dokumen ini!
> 2. **WAJIB MEMBACA FILE ASLI DI `d:\buat ba\MonkeyKing_Project\` SESUAI PETUNJUK `BATCH_X.md`:**
>    * Anda **BOLEH dan WAJIB** membaca file source code `.lua` asli di `d:\buat ba\MonkeyKing_Project\02_Lua_Source_Code\`, skema protokol di `03_Server_Protocol\proto\cs.proto`, serta mengecek aset di folder `04` s/d `11`.
>    * Agar **Hemat Token**, di setiap file **`BATCH_1.md` s/d `BATCH_8.md`** sudah dicantumkan **Path File Asli di `d:\buat ba\MonkeyKing_Project\...`** yang harus Anda baca dan ambil untuk setiap Plan. Jadi Anda tinggal langsung membuka file tersebut tanpa perlu menebak-nebak!
> 3. **CARA CEK ASET TANPA MENGHABISKAN TOKEN:**
>    * Yang tidak boleh dilakukan adalah menjalankan perintah *list seluruh 96.319 file sekaligus ke layar chat* (seperti `Get-ChildItem -Recurse d:\buat ba\MonkeyKing_Project` tanpa filter) karena output 96.319 baris akan langsung memenuhi batas token Anda.
>    * Jika Anda butuh mencari path aset tertentu (misal nama file `.csb`, `.sab`, `.acb`, `.png`, atau `.usm`), **gunakan salah satu dari 3 cara hemat token ini**:
>      1. Baca file fungsi path asli game: `d:\buat ba\MonkeyKing_Project\02_Lua_Source_Code\app\utils\Path.lua` & `PathNew.lua`.
>      2. Baca tabel konfigurasi asli di `d:\buat ba\MonkeyKing_Project\02_Lua_Source_Code\app\config\<nama_tabel>.lua` (misal `hero_res.lua`, `system_sound.lua`, `function_level.lua`).
>      3. Cari nama file spesifik dengan `Select-String -Path "d:\buat ba\MonkeyKing_Project\build_manifest.tsv" -Pattern "<kata_kunci>"`.
> 4. **KERJAKAN PER FILE BATCH (`BATCH_1.md` S/D `BATCH_8.md`, 3 PLAN PER FILE):**
>    * Pertama cek `d:\buat ba\MonkeyKing_Offline_Build\LOG.md` untuk melihat Batch dan Plan nomor berapa yang terakhir selesai, lalu buka file Batch aktif tersebut (misal `BATCH_1.md`) dan kerjakan maksimal **3 Plan di dalam file Batch tersebut**.
> 5. **SISTEM FOLDER OVERRIDE (`02_Offline_Client_Patches`):**
>    * Agar file asli di `d:\buat ba\MonkeyKing_Project\02_Lua_Source_Code\` tetap aman sebagai referensi murni, setiap kali Anda ingin mengedit file `.lua` asli, **salin (copy) dulu file asli tersebut dari `MonkeyKing_Project\02_Lua_Source_Code\<path>` ke `MonkeyKing_Offline_Build\02_Offline_Client_Patches\<path>`**, lalu edit file salinannya. Saat proses *build/repack*, script di `05_Build_And_Repack_Tools\` akan otomatis menggabungkan patch tersebut ke dalam paket aset game asli (`base.assets` / `extra.assets`).
> 6. **UPDATE CHECKBOX PROGRES DI `LOG.md` & `BATCH_X.md`:**
>    * Setiap selesai mengerjakan 1 Plan, wajib ubah statusnya di file `BATCH_X.md` yang sedang dikerjakan menjadi `[x]`, dan **update tabel status serta Handoff Log di `LOG.md`** agar ketika User berganti AI dengan menyebut `@LOG.md`, AI berikutnya langsung tahu persis progres terakhir!

---

## 1. Tujuan Proyek, Perangkat Target (ROG Phone / POCO), & Testing Real Device via USB (Tanpa Android Studio!)

Proyek ini mengubah game **Monkey King: Arena of Heroes** (`com.playbest.zzxy`, v3.5.52 dengan full expansion & hotpatch v3.5.70) menjadi **Game RPG Idle/Card Full Offline Mandiri (100% Tanpa Internet)** yang berjalan langsung di perangkat Android asli tanpa membutuhkan server eksternal.

* **Perangkat Target & Pengujian Langsung (Real Device via Kabel USB):**
  * **HP Utama / Gaming:** **ASUS ROG Phone** (Snapdragon 8 Elite, RAM besar, Storage 1 TB).
  * **HP Kedua / Testing:** **POCO** (Android ARM64).
* **TIDAK Menggunakan Emulator & TIDAK Perlu Android Studio:**
  * Pengujian dan instalasi dilakukan **langsung di Real Device (HP ROG Phone atau POCO yang dicolokkan ke PC via kabel USB)**.
  * User **TIDAK PERLU mengunduh Android Studio** (yang berat dan berukuran puluhan GB). Cukup menggunakan **ADB (`Android SDK Platform-Tools` ringan ~15 MB)** dari PowerShell untuk:
    1. Mengirim (*push*) update patch aset (`base.assets021` / `extra.assets`) langsung ke folder data game di HP (`adb push ... /sdcard/Android/data/com.playbest.zzxy/files/`).
    2. Membaca log Lua secara *real-time* saat game berjalan di HP jika dibutuhkan debugging (`adb logcat | Select-String "LUA|cocos"`).
* **Prioritas Utama:** Performa sangat *smooth* (60–120 FPS di ROG Phone & POCO), 0% *network stutter/timeout*, 100% UI asli utuh (tidak ada tombol/menu multiplayer yang dihapus), dan seluruh progres tersimpan aman secara lokal di memori internal HP (`/sdcard/Android/data/com.playbest.zzxy/files/userdata/`).

---

## 2. Peta Lokasi Workspace & Direktori Penting

Seluruh pekerjaan berada di `d:\buat ba\` yang dibagi menjadi **2 folder utama**:

### A. Folder Referensi Game Asli (READ-ONLY — 96.319 File / 5,57 GB)
Lokasi: `d:\buat ba\MonkeyKing_Project\`
* `01_APK_Base_And_Native/`
  * `base_apk/` — Isi `com.playbest.zzxy.apk` (`AndroidManifest.xml`, `classes.dex`..`classes5.dex`, `assets/sdk/`)
  * `native_arm64/` — Isi `config.arm64_v8a.apk` (`lib/arm64-v8a/libcocos2dlua.so` — **Simbol C++ tidak di-strip**)
  * `launcher_asset_pack/` — `assets/config.json`, `assets/langSys`, `assets/logo.usm`, `assets/HYWenHei-75W.ttf`
* `02_Lua_Source_Code/` — **8.519 file `.lua` plain-text asli (dengan komentar developer!)**
  * `main.lua` & `config.lua` — Entry point Lua & URL konfigurasi
  * `app/App.lua` & `app/init.lua` — Inisialisasi seluruh manajer global (`G_UserData`, `G_NetworkManager`, `G_SceneManager`, dll.)
  * `app/config/` — **1.403 tabel database Lua** (`hero.lua`, `hero_res.lua`, `function_level.lua`, `shop_fix.lua`, `shop_random.lua`, `pay_sea.lua`, `act_peakpvp_robot.lua`, dll.)
  * `app/config/i18n/` — Kamus teks 7 bahasa termasuk **Bahasa Indonesia (`ids/config/TextDictionary_lang.lua` & `TextDictionary_2_lang.lua`)**
  * `app/network/` — `NetworkManager.lua`, `Request.lua`, `services/RequestService.lua`, `HeartBeatService.lua`, `ServerTimeService.lua`
  * `app/manager/` — `SocketManager.lua`, `ConfigManager.lua`, `ServerListManager.lua`, `GatewayListManager.lua`, `RoleListManager.lua`, `StorageManager.lua`, `AudioManager.lua`, `HeroVoiceManager.lua`, `SpineManager.lua`, `AssistantManager.lua`
  * `app/agent/` — `GameAgent.lua` (fungsi login & `GameAgent:pay`), `NativeAgent.lua`, `VoiceAgent.lua`
  * `app/data/` — **572 file struktur data pemain (`UserData.lua`, `UserBaseData.lua`, `HeroData.lua`, `ArenaData.lua`, `GuildData.lua`, `ShopData.lua`, `MailData.lua`, dll.)**
  * `app/fight/` — **120 file engine pertarungan client-side penuh (`Engine.lua`, `FightLogicEngine.lua`, `FightViewEngine.lua`, `BuffManager.lua`, dll.)**
  * `app/scene/view/` — **190+ folder scene UI lengkap** (`login/`, `create/`, `main/`, `team/`, `arena/`, `complexrank/`, `guild/`, `shop/`, `drawCard/`, `stage/`, `tower/`, `mineCraft/`, `auction/`, `mail/`, `test/fightSkill/`, dll.)
* `03_Server_Protocol/proto/cs.proto` — **Skema penuh Protobuf Client-Server (`package cs`, 946 KB)** yang memuat seluruh ID pesan `ID_C2S_*` dan `ID_S2C_*` beserta struktur field-nya.
* `04_Localization_i18n/` — 14.005 file UI/Icon/Voice multi-bahasa (`ids_Bahasa_Indonesia/`, `en_English/`, `jp_Japanese/`, `tw_Traditional_Chinese/`, `th_Thai/`, `kr_Korean/`, `vn_Vietnamese/`).
* `05_Audio_Voice_BGM/` — 4.374 file `.acb` (CRIWARE ADX2).
* `06_Video_Cutscenes_USM/` — 282 file `.usm` (CRIWARE Sofdec2).
* `07_Character_Spine_Models/` — 4.130 file (`spine/*.sab` 391 model hero/boss/skin & `storyspine/*.sab`).
* `08_Battle_Actions_And_Effects/` — 1.807 file (`fight/action/*.ani` & `fight/effect/`).
* `09_UI_Layouts_And_Textures/` — 38.895 file (`csui/*.csb`, `csui/storyPlayJson/*.json`, `ui2/`, `ui_effect/`, `icon/`).
* `10_Maps_And_Stages/` — 5.778 file (`mline/` & `maplist/`).
* `11_Fonts_Shaders_Misc/` — 183 file (`fonts/`, `shaders/`, `particle/`, `pcm/`).
* `12_Compiled_LuaJIT_Bytecode/` — 17.186 file bytecode (`bit64/*.luac` & `bit32/*.luac`).
* `build_manifest.tsv` — Tabel indeks seluruh file beserta paket asalnya (`base.assets000`–`021`, `extra.assets`, `hotpatch_base_3.5.70`, `hotpatch_extra_3.5.70`).

### B. Folder Workspace Aktif Build & Rencana Offline (READ-WRITE)
Lokasi: `d:\buat ba\MonkeyKing_Offline_Build\`
* `README.md` — Dokumen Master ini (dibaca pertama kali oleh setiap AI).
* `LOG.md` — **File Log & Tracker Progres Estafet Multi-AI (Terpisah!)** zodat User cukup ketik `@LOG.md` untuk mengecek sudah sampai Batch/Plan berapa dan AI mana yang terakhir mengerjakan.
* `BATCH_1.md` s/d `BATCH_8.md` — **8 File Rencana Kerja Terpisah (Masing-masing berisi tepat 3 Plan)** sehingga User cukup mention `@BATCH_1.md`, `@BATCH_2.md`, dst. tanpa membebani token dengan batch lainnya.
* `01_Plans_And_Docs/` — Catatan teknis tambahan & dokumentasi skema JSON save data.
* `02_Offline_Client_Patches/` — **Folder kerja utama untuk semua script Lua yang dimodifikasi atau dibuat baru** (misal `app/offline/OfflineServerMock.lua`, `app/App.lua`, `app/network/NetworkManager.lua`, dll.).
* `03_Local_Server_Emulator/` — Berisi salinan `proto/cs.proto` untuk referensi struktur pesan Protobuf.
* `04_Extra_CDN_Assets/` — Menyimpan file mentah hasil unduhan CDN (`extra.assets` 1,91 GB, `3.5.52_3.5.70.sha` 52 MB, `1.4.0_3.5.70.sha` 1,72 GB) yang siap di-copy ke HP Android.
* `05_Build_And_Repack_Tools/` — Script PowerShell/C# untuk mengenkripsi ulang (XXTEA + Zlib) dan mengemas patch Lua ke dalam `base.assets021` / folder patch HP.
* `06_Output_Release/` — Hasil akhir build offline siap pakai di HP ROG.

---

## 3. Rahasia Teknis Engine & Cara Kerja Patching Lua (Penting untuk AI!)

1. **Cara Engine Menjalankan Lua (`AppScene::executeGame` di `libcocos2dlua.so`):**
   * Saat game berjalan di HP 64-bit (ARM64), binary `libcocos2dlua.so` menambahkan search path `bit64/` dan memuat `bit64/main.lua` (yang di dalam sistem file `FileUtils` membaca `bit64/main.luac`).
   * **Fakta Penting LuaJIT:** Fungsi `luaL_loadbuffer` di `libcocos2dlua.so` **menerima source code `.lua` plain-text secara langsung meskipun ekstensi filenya `.luac`**! Kita **TIDAK PERLU** mengompilasi `.lua` menjadi bytecode LuaJIT. Cukup simpan kode `.lua` plain-text kita dengan nama `bit64/<path>.luac` (dan `bit32/<path>.luac`).
2. **Format Arsip `base.assets000`–`021` & `extra.assets` (`cocos2d::PackageFile`):**
   * Header file: 24 byte di awal file, footer 32 byte di akhir file (`EOF - 32`, di mana offset `+16` menyimpan `uint32` jumlah file dalam arsip tersebut).
   * Tiap entri memiliki header 32 byte (`uint32 hdr[8]`):
     * `key = hdr[5]`
     * `entryOffset = hdr[1] + (~key)`
     * `totalSize = hdr[3] + (~key)`
     * `dataSize = hdr[6] + (~key)`
     * `nameLen = hdr[7] + (~key)`
     * `isCompressed = hdr[0]` (`1`), `isEncrypted = hdr[2]` (`1`)
   * Diikuti string path UTF-8 sepanjang `nameLen + 1` (termasuk null byte `\0`).
   * Diikuti payload sepanjang `dataSize`:
     * 4 byte pertama (`int32 k`) = ukuran data asli sebelum kompresi (`uncompressedSize`).
     * 4 byte kedua (`int32 s`) = *salt* acak.
     * `dataSize - 8` byte berikutnya = data yang dikompresi dengan **Zlib (`78 9C`)** lalu dienkripsi dengan **XXTEA**.
     * **Rumus Key XXTEA (16 byte):** Ambil 16 karakter ASCII hex pertama (huruf kecil) dari:
       `MD5("k=" + k + "s=" + s + "YFdjRYXNEYSIcOGhNcHimxjuKwpvrsRe")`.
3. **Arsitektur Penyimpanan Progres Offline di HP (`StorageManager` / `FileUtils:getWritablePath()`):**
   * Di Android, `cc.FileUtils:getInstance():getWritablePath()` mengarah ke direktori internal aplikasi.
   * Seluruh progres offline disimpan dalam format JSON yang rapi di `writablePath .. "userdata/"`:
     * `offline_global_meta.json` — Daftar 31 server, status aktif/tidaknya tiap server (`is_initialized`), jam buka server (`open_time`), offset hari server (`day_offset`), dan pengaturan global (`freepay_mode`, `gacha_rate_mult`, dll.).
     * `offline_server_<id>.json` (misal `offline_server_1.json` s/d `offline_server_31.json`) — **Lazy Creation** (file hanya dibuat jika user benar-benar pernah membuat akun di server tersebut!). Menyimpan daftar akun user di server itu (maks 60 akun), daftar Guild di server itu (maks 20 Guild), data Lelang, Rekor *First Clear* server, dan status *seed* Bot server tersebut.

---

## 4. Spesifikasi Lengkap Fitur & Mekanik Offline (100% Sudah Disepakati)

Seluruh AI yang mengerjakan proyek ini **WAJIB** mengikuti aturan desain yang telah disepakati bersama User di bawah ini:

### A. Sistem 31 Server & Aturan "Server Kosong Sebelum Dihuni" (*Dormant Server Rule*)
1. **Pembagian 31 Server di `ServerListManager` & `PopupServerList`:**
   * **`SEA-1` s/d `SEA-15` (15 Server Normal — Balanced Grind):**
     * Tingkat progres normal dengan kurva QoL menengah (~50% syarat level/hari).
     * Kolam *Cross-Server (Antar-Server)* **hanya mempertemukan sesama server aktif di grup `SEA-1` s/d `SEA-15`** (agar tidak dirugikan oleh server Fantasy).
   * **`SEA-16` s/d `SEA-30` (15 Server Booster — Official Fantasy Server Mode):**
     * Mengaktifkan fitur resmi **Fantasy Server (`isFantasy_server = true`)**: bonus EXP, perolehan Gold/Jade/Drop 2x–3x lipat, dan hadiah *Hero Red/Gold* harian.
     * Kolam *Cross-Server* **hanya mempertemukan sesama server aktif di grup `SEA-16` s/d `SEA-30`**.
   * **`DEV-31` (1 Server Khusus Developer & Global Observatory):**
     * **Hanya berisi 1 Akun khusus User** (tanpa bot di dalam server ini kecuali dipanggil untuk tes battle).
     * Mode `FREEPAY_ON` aktif permanen, bebas memanggil/menguji seluruh 74+ Event, Mini-Games, Hero, Skin, dan tool debug kapan saja.
     * **Global All-Server Observatory Leaderboard:** Saat membuka Leaderboard di `DEV-31`, tabel Top 100 menampilkan **gabungan peringkat dari SELURUH server aktif di `SEA-1` s/d `SEA-30` sekaligus** (lengkap dengan label `[SEA-1]`, `[SEA-16]`, dll. di depan nama pemain/bot).
2. **Aturan Server Kosong (*Dormant Server Rule*):**
   * Jika User **belum pernah membuat akun satu pun** di suatu server (misal `SEA-5` belum pernah dimasuki), maka **`SEA-5` berstatus Kosong (`is_initialized = false`)**: tidak ada bot, tidak memakan memori save (`0 KB`), dan **tidak muncul** di Leaderboard Cross-Server maupun di Leaderboard Observatory `DEV-31`.
   * Begitu User membuat **akun pertama** di `SEA-5`, barulah `SEA-5` aktif dimulai dari **Hari ke-1 (Server Day 1)** dan membangkitkan populasi bot virtualnya!

### B. Kapasitas 60 Akun per Server, Penomoran ID Anti-Bentrok, & Clone Akun
1. **60 Slot Akun per Server:**
   * Di setiap server (`SEA-1` s/d `SEA-30`), User dapat membuat hingga **60 Akun berbeda** (dan 1 Akun di `DEV-31`).
   * Pemilihan/pergantian akun dilakukan lewat tombol **Switch Account (Ganti Akun)** di layar Login atau di menu Pengaturan Profil.
   * Jika memilih slot kosong -> masuk ke layar **Create Character (Pilih Gender/Nama)**. Bisa memilih mulai dari **Level 1 Murni** atau **Clone Progres dari Akun Lain**.
2. **Skema Penomoran `User ID (UID)` 8 Digit Anti-Bentrok:**
   * **Akun Asli User (Awalan `10`):** `10` + `[2 Digit Server: 01..31]` + `[4 Digit Slot Akun: 0001..0060]`
     * Contoh `SEA-1` Akun 1 = `10010001`, Akun 60 = `10010060`.
     * Contoh `DEV-31` Akun 1 = `10310001`.
   * **Bot / NPC Virtual (Awalan `90`):** `90` + `[2 Digit Server: 01..30]` + `[4 Digit Nomor Bot: 0001..1000]`
     * Contoh `SEA-1` Bot 1 = `90010001` s/d Bot 1000 = `90011000`.
   * *Manfaat:* 0% risiko ID tabrakan, dan kode dapat langsung membedakan Akun User (`uid < 20000000`) vs Bot (`uid >= 90000000`).

### C. Populasi 1.000 Bot Virtual per Server Aktif & Dinamika Leaderboard Top 100
1. **1.000 Bot Prosedural per Server Aktif (`0 KB` Bloat):**
   * Begitu sebuah server aktif, sistem membangkitkan **1.000 Bot Virtual** secara deterministik di RAM (`Seed = ServerID + BotIndex`) menggunakan kombinasi nama dari `name1_place.lua`, `name2_surname.lua`, `name3_name.lua`, dan formasi dari `act_peakpvp_robot.lua` / `monster_team.lua`.
   * Setiap bot memiliki identitas tetap (nama, faksi *Xian/Sheng/Ming/Yao*, avatar, dan kurva pertumbuhan CP harian mengikuti *Server Day*).
2. **Aturan Batas CP Bot (Bot Tidak Boleh Melampaui User Tertinggi):**
   * CP Bot ikut tumbuh setiap *Server Day* bertambah, **TETAPI** CP Bot peringkat tertinggi di server tersebut dikunci maksimal pada **`85% – 92%` dari CP Akun Tertinggi User di server tersebut** (dengan *minimum floor* wajar saat akun baru dibuat di Level 1 agar masih ada tangga progres Arena).
   * Dengan demikian, Akun Utama User selalu bisa menduduki **Rank #1**, sedangkan ketika User baru membuat **Akun ke-2 / ke-3 (Level 1, CP kecil)**, akun baru tersebut memulai dari peringkat bawah (di bawah ratusan bot) dan harus *grinding* menaikkan CP untuk merangkak naik ke papan atas!
   * Bot-bot di peringkat menengah ke bawah mengalami variasi pertumbuhan CP setiap beberapa jam sehingga daftar 20–50 terbawah di Leaderboard terus berkompetisi dan berganti urutan secara hidup.
3. **Semua Leaderboard Menampilkan Top 100 & Ter-update *Real-Time*:**
   * Seluruh 15 kategori Leaderboard di `ComplexRankView` (Total CP, Cross-Server CP, Level, Arena, Guild, Koleksi Hero, Main Story Star, Elite Star, Shie, Tower, Gem Maze, Pet Stage, Battle Soul Tower, Puppet Theatre, hingga **Single Hero Rank / Pemilik Hero Spesifik Terkuat**) mengirimkan **100 baris peringkat (Top 100)**.
   * **Update Real-Time:** Setiap kali User mengganti Line-Up/Formasi, memasang/melepas Equipment, Pet, atau Silkbag, CP akun langsung dihitung ulang detik itu juga dan urutan Leaderboard maupun formasi lawan di Arena langsung berubah secara *real-time*.
4. **Aturan Mutlak *First Clear* & Leaderboard Stage/Dungeon/Tower (User Selalu Top 1):**
   * **Bot DILARANG mengambil rekor *First Clear* (`ID_S2C_ServerRecord`)!** Rekor *First Clear* server 100% hanya bisa dibuka oleh Akun User (dan begitu salah satu akun User membukanya, semua akun User di server itu bisa mengklaim hadiah *Server Record*-nya).
   * Pada seluruh Leaderboard berbasis progres Stage / Bintang Chapter / Lantai Tower / Dungeon (`STORY_STAR`, `ELITE_STORY_STAR`, `TOWER_RANK`, dll.), capaian maksimal seluruh Bot dikunci **minimal 1 stage/lantai di bawah capaian tertinggi Akun User** (atau `0` jika User belum pernah memainkannya). Jadi di semua Leaderboard Stage/Dungeon, **User selalu Top 1**.

### D. Ekosistem Guild Dinamis (Maks 20 Guild/Server) & Tombol "Join Semua / Auto-Fill"
1. **User Adalah Pelopor Guild Pertama:**
   * Sebelum User membuat Guild pertama di suatu server, belum ada Guild Bot di server tersebut.
2. **Tombol "Join Semua / Auto-Fill Anggota" (Penting untuk 1 Akun maupun Banyak Akun!):**
   * Di menu Pengaturan/Aplikasi Masuk Guild (`guild`), tersedia tombol **"Masukkan Semua / Auto-Fill"** (juga bisa dipicu via Gift Code `GUILD_FILL` / `GUILD_JOIN_MY`):
     * **Opsi 1:** Memasukkan seluruh akun lain milik User di server tersebut yang belum punya Guild ke dalam Guild ini.
     * **Opsi 2:** Mengisi penuh sisa kursi anggota Guild yang kosong (sampai kapasitas penuh 30–50 anggota) dengan **Bot Loyal**!
   * Jadi walaupun User **hanya bermain 1 Akun saja** (atau membuat 3 Guild berbeda dengan akun-akunnya), cukup klik tombol tersebut maka Guild langsung penuh dan seluruh anggota Bot di dalamnya otomatis aktif melakukan *Guild Check-in*, *Donasi Guild*, *Pukul Guild Boss*, *Sebar Angpao (Red Packet)*, dan *Menyumbang Fragmen Hero (Guild Wishing/Help)* setiap hari!
3. **Kemunculan Guild Rival Bot (Maks 20 Guild per Server):**
   * Setelah User mendirikan Guild pertamanya di server tersebut, ratusan bot lain di luar Guild User secara otomatis membentuk **hingga 19 Guild Rival** (total maksimal **20 Guild per Server**), sehingga Leaderboard Guild, *Guild War (`guildWar`)*, *Cross-GVG*, dan *MineCraft* langsung hidup dan kompetitif!

### E. Simulasi Keramaian Pita Pengumuman (`rollnotice`) Mengikuti Jam Main Asli HP
* Frekuensi kemunculan pita pengumuman (`RollNoticeService`) di atas layar menyesuaikan **jam lokal HP (`os.date("%H")`)**:
  * **01:00 – 05:59 (Dini Hari / Subuh):** Sepi — pengumuman bot jarang muncul (jeda acak tiap **2–4 menit**).
  * **06:00 – 11:29 (Pagi):** Mulai aktif — jeda tiap **45–90 detik**.
  * **11:30 – 13:59 (Istirahat Siang):** Ramai siang — jeda tiap **15–35 detik**.
  * **14:00 – 18:29 (Sore):** Sedang — jeda tiap **30–60 detik**.
  * **18:30 – 23:59 (Prime-Time Malam):** **Puncak Keramaian!** — muncul dinamis (kadang beruntun **8–20 detik** lalu jeda alami), mengumumkan bot atau akun User lain yang berhasil gacha dapat Hero Mythic, upgrade Awakening, atau naik peringkat Arena sesuai *Server Day*.

### F. Sistem Top-Up Popup Konfirmasi, Voucher Grinding, & `FREEPAY_ON` / `FREEPAY_OFF`
1. **Intersepsi Tunggal di `GameAgent:pay(...)` (`app/agent/GameAgent.lua` baris 2496):**
   * Setiap kali User menekan tombol beli paket berbayar apa pun (Top-Up Jade, *First Recharge*, *Monthly Card*, *Battle Pass / Growth Fund*, *Daily Pack*, *Event Bundle*), game memunculkan **Popup Konfirmasi Asli**:
     > *"Konfirmasi Pembelian: Lanjut beli [Nama Paket]?"* — **[Batal]** | **[Lanjut Beli]**
2. **Dua Mode Pembayaran (`FREEPAY_OFF` vs `FREEPAY_ON`):**
   * **Saat `FREEPAY_OFF` (Default di `SEA-1..30` — Mode Grinding Seru):**
     * User mengumpulkan **Saldo Voucher Top-Up ($)** dari hasil bermain (*Daily Mission 100%*, *First Clear Stage/Boss*, *Arena Rank*, *Mini-Games*, *Achievement*).
     * Saat klik **[Lanjut Beli]**, harga paket dipotong dari Saldo Voucher Top-Up Anda.
   * **Saat `FREEPAY_ON` (Diaktifkan via Redeem Code `FREEPAY_ON`, atau Default di `DEV-31`):**
     * Saat klik **[Lanjut Beli]**, paket langsung masuk **100% Gratis TANPA memotong Saldo Voucher Top-Up sedikit pun**!
     * Seluruh Voucher Top-Up yang Anda dapatkan selama `FREEPAY_ON` **tetap utuh ditabung** dan baru akan terpakai lagi jika Anda mematikan mode gratis lewat kode `FREEPAY_OFF`.
   * Dalam kedua mode, pembelian yang berhasil langsung mencairkan Jade/Item, menambah **VIP EXP (`vip_level.lua`)**, serta otomatis menghitung progres **First Top-Up (`first_pay.lua`)** dan **Cumulative Top-Up (`accumulate_pay.lua`)**!

### G. Shop Harian, Rotasi 74+ Event & Mini-Games, `NEXTDAY` Se-Server, & QoL Mid-Grind
1. **Toko Tetap (`shop_fix.lua`) & Toko Random Refresh (`shop_random.lua`):**
   * Kuota toko tetap reset setiap ganti hari. Toko random mengacak item dari `shop_random_items.lua` sesuai level akun, reset otomatis tiap jadwal jam refresh, dan bisa di-refresh manual pakai token/Jade.
2. **Rotasi Seluruh 74+ Event & Mini-Games Arcade + Semua Hero/Skin Bisa Dikoleksi:**
   * Akun di server baru menjalani rangkaian *New Player Event (7-Day Carnival, Login, Open Rank)*.
   * Seluruh event terbatas (*Red/Gold Hero Gacha*, *Labyrinth*, *Grand Festival*, *Seasonal Festival*) dan **Mini-Games** (*Memancing `fishing`, Tower Defense `td`, Monopoli `monopoly`, Catur, Liar's Bar `liarBar`, Balap Perahu, Panen Persik*) berputar otomatis dalam siklus mingguan abadi sehingga **100% Hero, Pet, Mount, Artifact, dan Skin di Handbook bisa dikoleksi lewat grinding**.
3. **Tutorial Asli `New Guide 2.0`, Kurva Buka Fitur "Smart Mid-Grind (~50% untuk Lv.21+)", & Bebas Jam Event 24 Jam:**
   * **Tutorial Asli `New Guide 2.0` Aktif Penuh:** Akun baru di `SEA-1` s/d `SEA-30` menjalani alur resmi `New Guide 2.0` (`CONFIG_TUTORIAL_ENABLE = true`, `is_new_guide = true`, `new_process = 1`) lengkap dengan Prolog Battle, pilih 4 faksi & nama (`ChangeCampAndNameAvatar`), misi panduan kiri bawah (`AimGuide`), lingkaran fokus kuning, tangan pengarah (`effect_chuping_shou`), dan balon penjelasan NPC Chang'e (`TutorialNpcTalk`) sesuai data asli `guide_new2.lua` & `aim_guide_new2.lua`.
   * **Smart Tiered Unlock Curve di `FunctionCheck.lua`:** Agar fase awal & tutorial sama persis dengan game asli tanpa ada menu/event yang bocor prematur, syarat di `function_level.lua` (setelah `new_guide_paramter.lua`) menggunakan kurva bertingkat:
     * Untuk fitur dengan syarat **`level <= 20`** (atau `show_level <= 20`) dan **`day <= 2`** (atau `show_day <= 2`): **100% ASLI (tidak dipotong)**. Banner event terbatas siklus (`drawActive`) di `SEA-1..30` juga baru dibuka setelah pemain mencapai **Lv.15+** (sedangkan di `DEV-31` terbuka penuh sejak Lv.1 untuk testing).
     * Untuk fitur mid-to-endgame dengan syarat **`level > 20`**: dipangkas secara progresif dengan rumus **`20 + math.ceil((v - 20) * 0.5)`** (dan untuk **`day > 2`** menggunakan **`2 + math.ceil((day - 2) * 0.5)`**), sehingga tidak ada fitur level tinggi yang bocor ke bawah Lv.20 namun grinding menuju endgame tetap ~50% lebih ramah.
   * Event harian yang aslinya terkunci jam sempit (*World Boss, Country Boss, Guild Quiz `guildAnswer`, Running Man, Dinner Stamina*) dibuka **24 Jam** (bisa dimainkan jam berapa pun selama kuota harian masih ada dan level fiturnya sudah terbuka).
   * Frame rate dibuka ke **60 / 120 FPS** untuk layar ROG Phone.
4. **Sistem Waktu Nyata, Tabungan AFK Se-Server, & Kode Redeem `NEXTDAY`:**
   * Waktu berjalan mengikuti jam HP (`os.time()`). Saat bermain di 1 akun, seluruh akun lain di server yang sama otomatis ikut menabung hasil *Patroli AFK & Stamina*.
   * Ketika User memasukkan kode redeem **`NEXTDAY`** di kolom *Gift Code*: **seluruh kalender Server tempat akun tersebut berada (misal `SEA-1`) beserta semua akun User dan pertumbuhan Bot di `SEA-1` maju `+1 hari` secara serempak**, sementara server lain (`SEA-2` s/d `SEA-30`) **tidak berubah**.

---

## 5. Daftar Kode Perintah Cepat (Diinput Lewat Menu *Gift Code* In-Game)

Agar UI asli game tetap 100% bersih tanpa tombol cheat yang merusak layar, seluruh kontrol spesial dilakukan dengan mengetik kode di menu **Gift Code (Kode Hadiah)** di profil pemain:

| Kode Gift Code | Fungsi & Efek |
| :--- | :--- |
| **`NEXTDAY`** | Memajukan waktu **1 Server yang sedang aktif** (`+1 Hari`): me-reset kuota Shop harian, Daily Quest, Dungeon, Patroli AFK, klaim surat ranking harian, & memajukan semua akun/bot di server tersebut. |
| **`FREEPAY_ON`** | Mengaktifkan **Top-Up Gratis Bebas**: beli paket berbayar apa pun langsung masuk tanpa memotong Saldo Voucher Top-Up (voucher tetap utuh). |
| **`FREEPAY_OFF`** | Mengembalikan ke **Mode Grinding Voucher**: beli paket berbayar menggunakan Saldo Voucher Top-Up hasil grinding. |
| **`GUILD_FILL`** | Mengisi penuh Guild Anda saat ini dengan seluruh akun Anda yang lain di server tersebut + anggota Bot aktif. |
| **`CLONE_<NoSlot>`** | (Misal `CLONE_1`) Menyalin level, progres stage, dan koleksi hero dari Akun Slot #1 di server yang sama ke akun saat ini. |
| **`BOT_ON` / `BOT_OFF`** | Mengaktifkan (`BOT_ON`, default) atau menyembunyikan (`BOT_OFF`) 1.000 Bot Virtual dari tampilan Leaderboard. |
| **`RATE_ORI` / `RATE_2X` / `RATE_5X`** | Mengatur pengali peluang (*Drop Rate*) Gacha: Rate Asli (`RATE_ORI`), 2x Lipat (`RATE_2X`), atau 5x Lipat (`RATE_5X`). |
| **`FPS_60` / `FPS_120`** | Mengatur batas kecepatan refresh layar ke 60 FPS atau 120 FPS (khusus ROG Phone). |
| **`EVENT_<ID>`** | Memunculkan event atau mini-game tertentu secara instan di server saat ini. |

---

## 6. Alur Estafet Multi-AI (Sistem Pecah File `@LOG.md` & `@BATCH_1.md`..`@BATCH_8.md`)

Agar sangat hemat token dan mudah dipakai saat berganti-ganti AI, seluruh rencana kerja dipecah menjadi **1 file Log terpisah (`LOG.md`)** dan **8 file Batch terpisah (`BATCH_1.md` s/d `BATCH_8.md`, masing-masing berisi 3 Plan)**:

* **[`LOG.md`](file:///d:/buat%20ba/MonkeyKing_Offline_Build/LOG.md)** — Buku catatan estafet & tabel status seluruh 8 Batch (24 Plan).
* **[`BATCH_1.md`](file:///d:/buat%20ba/MonkeyKing_Offline_Build/BATCH_1.md)** — **Plan 1–3:** Core Offline Engine, Save Data JSON Per-Server, & Bypass Login/31 Server List.
* **[`BATCH_2.md`](file:///d:/buat%20ba/MonkeyKing_Offline_Build/BATCH_2.md)** — **Plan 4–6:** Sistem 60 Akun/Server (UID `10_SS_AAAA`), Paket Login `S2C_GetAll` Lengkap, & QoL Mid-Grind (~50%).
* **[`BATCH_3.md`](file:///d:/buat%20ba/MonkeyKing_Offline_Build/BATCH_3.md)** — **Plan 7–9:** Generator 1.000 Bot Virtual (`90_SS_BBBB`), 15 Kategori Leaderboard Top 100 + `DEV-31`, & Pita `rollnotice` Jam Asli HP.
* **[`BATCH_4.md`](file:///d:/buat%20ba/MonkeyKing_Offline_Build/BATCH_4.md)** — **Plan 10–12:** Pertarungan Story/First Clear User Top 1, Arena PvP + Log Defend Bot, & Gacha/Shop Harian/Random Refresh.
* **[`BATCH_5.md`](file:///d:/buat%20ba/MonkeyKing_Offline_Build/BATCH_5.md)** — **Plan 13–15:** Progresi Hero/Equipment/Red-Point Real-Time, Pet/Mount/Silkbag/Totem/Soul, & Patroli AFK + Gift Code (`NEXTDAY`).
* **[`BATCH_6.md`](file:///d:/buat%20ba/MonkeyKing_Offline_Build/BATCH_6.md)** — **Plan 16–18:** Top-Up Popup + Voucher Grinding (`FREEPAY_ON`/`OFF`), Guild Dinamis + Tombol **"Join Semua / Auto-Fill"**, & Lelang/World Boss 24 Jam.
* **[`BATCH_7.md`](file:///d:/buat%20ba/MonkeyKing_Offline_Build/BATCH_7.md)** — **Plan 19–21:** Mode Cross-Server Terpisah (`1..15` vs `16..30`), Rotasi 74+ Event, & 7+ Mini-Games Arcade.
* **[`BATCH_8.md`](file:///d:/buat%20ba/MonkeyKing_Offline_Build/BATCH_8.md)** — **Plan 22–24:** Gudang Koleksi Lengkap + Fitur `DEV-31`, Optimasi 60/120 FPS ROG Phone, & Script Repack Otomatis `base.assets021` + APK.

### Protokol Kerja untuk AI di Setiap Sesi Baru:
1. **Langkah 1:** Baca [`LOG.md`](file:///d:/buat%20ba/MonkeyKing_Offline_Build/LOG.md) untuk mengecek Batch dan Plan mana yang berstatus `[ ]` (Belum) atau `[~]` (Sedang Dikerjakan), lalu buka file `BATCH_X.md` yang sesuai.
2. **Langkah 2:** Baca **HANYA** file-file asli di `d:\buat ba\MonkeyKing_Project\` yang tertera pada bagian `"File Asli di MonkeyKing_Project yang WAJIB Dibaca"` di Plan tersebut. **Jangan memindai folder lain secara membabi buta!**
3. **Langkah 3:** Tulis atau edit kode di dalam `d:\buat ba\MonkeyKing_Offline_Build\02_Offline_Client_Patches\`.
4. **Langkah 4:** Setiap selesai 1 Plan, centang `[x]` di file `BATCH_X.md` tersebut **DAN wajib perbarui [`LOG.md`](file:///d:/buat%20ba/MonkeyKing_Offline_Build/LOG.md)** (tabel status + catatan Handoff di bagian bawah) serta ucapkan laporan progres di chat.
5. **Langkah 5:** Setelah 3 Plan dalam 1 file Batch selesai, berhenti dan laporkan ke User agar User bisa lanjut ke `@BATCH` berikutnya.
