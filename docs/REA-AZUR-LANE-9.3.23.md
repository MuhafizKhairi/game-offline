# REA — Azur Lane EN 9.3.23 (com.YoStarEN.AzurLane)

**Status: APK BELUM berhasil di-download. Download via curl mentok di bot-protection semua mirror. REA belum bisa jalan tanpa file APK. Laporan ini mencatat target yang sudah terverifikasi, bukti blokir, dan rencana REA yang fokus ke gap.**

Tanggal: 2 Des 2026 (WIB)
Folder kerja: `~/workspace/azur-lane-offline/apk/`
XAPK 1,52 GB **di-skip** atas instruksi user (berat). Fokus: APK dasar 67 MB + REA.

---

## 1. Target (terverifikasi dari APKMirror + Uptodown, 2 Des 2026)

| Item | Nilai |
|---|---|
| Versi | 9.3.23 (versionCode 93023) |
| Rilis | 15 Okt 2026, 14:10 UTC (APKMirror, uploader HoldTheDoor); Uptodown 16 Okt 2026 |
| Package | `com.YoStarEN.AzurLane` |
| Developer | Yostar Limited / YOSTAR (HONG KONG) LIMITED |
| APK dasar | 67,13 MB (APKMirror) |
| Bundle + OBB | 1,52 GB (1.630.776.910 byte, APKMirror: "BUNDLE 1 OBB") |
| XAPK Uptodown | 1,52 GB, SHA256 `4f0e0aca98ebca3a7d131a80ae40141dee48fdf7a15edcb5ff6db1bb68ea1c63` |
| Cert signature (Uptodown) | `70e044f46bca8e3aca38e0a36c55c6b4` |
| Arch | arm64-v8a (varian ini; ada varian lama arm64-v8a+armeabi-v7a) |
| Min / Target SDK | Android 7.0 (API 24) / Android 15 (API 35) |
| DPI | nodpi |
| Permissions / Features / Libraries | 27 / 11 / 2 (APKMirror) |
| Patch notes | Non-mandatory update. Tambah mode play-while-downloading, perbaikan bug minor. Patch 9.3.6 sebelumnya: mandatory, perkenalan sistem Yostar Account |
| Google Play | "Matches the published version" (Uptodown); Play listing update 7 Okt 2026 |

Sumber:
- https://www.apkmirror.com/apk/yostar-limited/azur-lane/azur-lane-9-3-23-release/azur-lane-9-3-23-android-apk-download/
- https://azur-lane.en.uptodown.com/android/download

---

## 2. Hasil percobaan download (curl, semua gagal — bot protection)

| Mirror | Hasil | Bukti |
|---|---|---|
| APKMirror (varian 9.3.23) | **403 Cloudflare challenge** | `CF-RAY: a636eb4f6aeaace0-ORD`, `Cf-Mitigated: challenge`, halaman challenge `challenges.cloudflare.com` |
| APKPure `d.apkpure.com/b/APK/com.YoStarEN.AzurLane?version=9.3.23` | **403 Cloudflare challenge** | `CF-RAY: a636ec94da75e672-DEN`, sama seperti di atas |
| Uptodown `/android/download` | Halaman HTML 165.089 byte ter-download, **bukan file** | Tombol download butuh Cloudflare Turnstile; file tidak ada di HTML |
| Uptodown AJAX `POST /ajax/app/735910/file/1227567914/download-url` tanpa token | `{"success":0,"errorCode":-51,"errorMsg":"Bad Request"}` | Token Turnstile wajib — tidak bisa dipalsukan via curl |
| APKCombo `/download/apk` | **410 Gone** | URL tidak valid untuk paket ini |
| APKMonk `/download-app/com.YoStarEN.AzurLane/` | Tidak ada respons file | Tidak dilanjutkan |

**Mekanisme Uptodown (dari `download.js` yang sempat diambil):**
- Tombol `#detail-download-button`: `data-app-id="735910"`, `data-file-id="1227567914"`, `data-only-xapk="0"`, class `button download xapk`
- Alur: Turnstile (`#download-turnstile-widget`, `execution:"execute"`) → token → `POST /ajax/app/{appID}/file/{fileID}/download-url` body `{token, onlyXapk}` → respons `{downloadURL}` → file di `https://dw.uptodown.com/dwn/<downloadURL>`
- Jadi satu-satunya jalan: browser sungguhan yang bisa menyelesaikan Turnstile/Cloudflare, atau download dari HP/PC user lalu transfer file-nya ke sini.

**Yang dibutuhkan dari browser task (untuk parent agent):**
1. Buka https://azur-lane.en.uptodown.com/android/download , klik Download, selesaikan Turnstile, simpan file ke `~/workspace/azur-lane-offline/apk/AzurLane-9.3.23.apk`
   - Alternatif: APKMirror, buka varian 9.3.23 (arm64-v8a, Android 7.0+) lalu Download APK.
2. Verifikasi setelah download: ukuran ≈ 67,13 MB dan `sha256sum` — bandingkan dengan SHA256 XAPK Uptodown di atas (catatan: itu hash XAPK 1,52 GB, **bukan** hash APK 67 MB; hash APK dasar belum tersedia dari sumber mana pun — catat hash yang didapat apa adanya).
3. Jangan download XAPK 1,52 GB (sudah di-skip user).

---

## 3. Kesiapan REA (terverifikasi, 2 Des 2026)

- REA CLI durable: `~/workspace/rea-cli/node_modules/.bin/rea` — versi **7.0.0**, jalan.
- Env Android: `JAVA_HOME=~/workspace/rea-tools/jdk-17.0.21.1+2` (java ada), `REA_JADX_MCP_JAR=~/workspace/rea-tools/jadx-headless-mcp-0.8.0-all.jar`, `apktool` di `~/workspace/rea-tools/` — semua ada.
- Disk: 145 GB kosong (`/home/hatch`, 150 GB total) — cukup untuk APK 67 MB + hasil extract. XAPK 1,52 GB pun sebenarnya muat, tapi tetap di-skip sesuai instruksi.
- Skill: `~/workspace/custom-skills/rea/SKILL.md` (rea-agents v63).

**Perintah REA yang disiapkan (jalankan begitu APK ada):**
```bash
export JAVA_HOME=~/workspace/rea-tools/jdk-17.0.21.1+2
export REA_JADX_MCP_JAR=~/workspace/rea-tools/jadx-headless-mcp-0.8.0-all.jar
export PATH=~/workspace/rea-tools:$PATH
cd ~/workspace/azur-lane-offline/apk
sha256sum AzurLane-9.3.23.apk
~/workspace/rea-cli/node_modules/.bin/rea inspect-android-package AzurLane-9.3.23.apk --json
# lalu: open_binary + inspect_artifact detail summary, dan
# inspect_il2cpp_metadata bila ada global-metadata.dat + libil2cpp.so
```

---

## 4. Fokus REA: yang BELUM ADA di repo GitHub (jangan diulang dari 0)

Sesuai arahan user — pakai repo yang sudah ada apa adanya. Yang sudah dipetakan agen lain / riset sebelumnya, cukup jadi referensi:

| Sudah ada di repo (referensi saja) | Repo |
|---|---|
| Private server Go (protokol, handler, DB) | `ggmolly/belfast` (+ `belfast-data`) |
| Private server Kotlin, setengah jadi | `Moli13337/Azurlane` |
| Raw data JSON game (ship, skin, skill, equipment, sharecfgdata) | `AzurLaneTools/AzurLaneData` |
| Script Lua hasil extract, update otomatis | `AzurLaneTools/AzurLaneLuaScripts` |
| Extract + restore painting dari Unity AssetBundle | `azurlane-doujin/AzurLanePaintingExtract` |
| Dataset JSON turunan (ship/skin/skill) | `Fernando2603/Azurex` |
| Skala data: ±896 kapal, ±1.590 skin (database publik) | — |

**Yang harus dicari REA di APK 9.3.23 (gap):**
1. **Endpoint / server config client** — URL login, gateway, version-check, hot-update/CDN, dan region EN. Ini yang menentukan cara client diarahkan ke server lokal (Belfast) — belum terpetakan dari repo.
2. **Unity versi berapa + IL2CPP vs Mono** — `libil2cpp.so` / `global-metadata.dat` ada atau tidak, versi Unity dari `libunity.so`, daftar native lib di `lib/arm64-v8a/`.
3. **AssetBundle di APK dasar vs OBB/hot-update** — daftar folder `assets/AssetBundles/` yang ikut di APK 67 MB (diduga cuma sebagian kecil / bootstrap), dan mana yang cuma ada di OBB 1,52 GB atau baru ke-download setelah login (±6 GB hot-update). Bandingkan dengan peta `painting/`, `paintingface/`, `char/`, `live2d/`, `bg/`, `squareicon/`, `qicon/` dari PaintingExtract.
4. **Lua yang ter-embed di APK** — apakah ada Lua di dalam APK atau semuanya di-download belakangan (LuaScripts repo diambil dari mana?).
5. **Manifest + version file client** — file yang menentukan versi AssetBundle dan URL hot-update.
6. **Permissions (27) + fitur (11)** — catat dari AndroidManifest hasil REA, bandingkan dengan info APKMirror.
7. **Certificate pinning / anti-tamper** — kalau ada, catat sebagai hambatan buat redirect ke server lokal (deep research lanjutan, jangan dipaksakan di sini).

---

## 5. Yang masih kurang / langkah berikutnya

1. **Download APK 67 MB via browser task** (lihat §2) — blocker utama saat ini; curl tidak bisa lewat Turnstile/Cloudflare.
2. Setelah APK ada: jalankan perintah REA §3, isi §4 poin 1–6 dari hasil nyata.
3. **Deep research lanjutan (dicatat, belum dikerjakan):** endpoint login/gateway + cara redirect client ke Belfast; isi OBB 1,52 GB (butuh XAPK — tunda sampai user bilang lanjut); hot-update 6 GB pasca-login (butuh akun + server Yostar, di luar scope offline); certificate pinning.
4. Jangan upload APK / aset hasil extract ke GitHub (risiko DMCA) — laporan dan mapping saja yang boleh naik ke repo.
