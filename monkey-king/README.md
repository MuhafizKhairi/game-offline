# Monkey King: Arena of Heroes — Full Offline Edition (v3.5.52 + Hotpatch v3.5.70)

Modifikasi **Full Offline (100% Tanpa Internet)** untuk game Android **Monkey King: Arena of Heroes (`com.playbest.zzxy`)** menggunakan **100% client, UI, animasi Spine, voice/BGM, cutscene, dan database asli game** dengan server emulator lokal berbasis Lua.

---

## Fitur Utama

- **100% Offline & Mandiri:** Tidak butuh server eksternal maupun koneksi internet.
- **100% Aset & UI Asli:** Seluruh tampilan, suara/sulih suara, animasi Spine, video cutscene, dan tabel database asli game tetap utuh.
- **Sistem Multi-Server Lengkap:**
  - `SEA-1` s/d `SEA-15`: Server Normal (*Balanced Grind*, Cross-Server khusus grup Normal).
  - `SEA-16` s/d `SEA-30`: Server Prestise / *Official Fantasy Server Mode* (bonus EXP/drop/benefit harian).
  - `DEV-31`: Server khusus Developer & Global Observatory (FreePay aktif permanen).
  - `TEST-32` & `TEST-33`: Server Endgame khusus testing (Normal & Fantasy).
- **60 Slot Akun per Server:** Mendukung buat akun baru, ganti akun, dan kloning progres antar slot di server yang sama.
- **Ekosistem Offline Hidup:** 1.000 bot dinamis per server aktif, leaderboard real-time, Sekte/Guild, Lelang, Arena, Event rotasi, serta chat sistem & bot.
- **Konsol Gift Code / Redeem Code Lengkap:** Mendukung `FREEPAY_ON`, `NEXTDAY`, `FPS_120`, spawn hero/skin/item, ganti rate gacha, dll. (lihat [Panduan Lengkap Redeem Code](docs/Panduan_Lengkap_Redeem_Code_MonkeyKing_Offline.pdf)).
- **Save Lokal Aman & Auto-Backup:** Disimpan dalam format JSON dengan proteksi `.tmp`/`.bak` serta cermin backup otomatis ke `/sdcard/Android/data/com.playbest.zzxy/files/offline_saves/`.

---

## Cara Install Cepat di HP Android (Via Kabel USB, Tanpa Android Studio)

> Paket aplikasi jadi sudah tersedia lengkap di folder [`06_Output_Release/ROG_Offline/`](06_Output_Release/ROG_Offline/).

### 1. Persiapan
- **PC (Windows):** Pasang **ADB Platform-Tools** sekali saja:
  ```powershell
  winget install Google.PlatformTools
  ```
  *(Tutup dan buka ulang PowerShell setelah selesai).*
- **HP Android (ARM64, ruang kosong minimal ±10 GB):**
  - Aktifkan **Opsi Pengembang → Debugging USB**.
  - Khusus **POCO / Xiaomi (HyperOS/MIUI):** aktifkan juga **Instal via USB** dan **Debugging USB (Setelan keamanan)**.
  - Colok kabel data USB → pilih mode **Transfer file** → ketuk **Izinkan** pada dialog debugging USB di layar HP.
  - Jika versi Play Store masih terpasang di HP, uninstall terlebih dahulu (tanda tangan APK berbeda).

### 2. Install ke HP
- **Cara Termudah:** Klik ganda file **[`INSTALL_KE_HP.bat`](INSTALL_KE_HP.bat)**.
- **Atau via PowerShell:**
  ```powershell
  powershell -ExecutionPolicy Bypass -File 05_Build_And_Repack_Tools\push_to_real_device_usb.ps1
  ```

Script akan otomatis:
1. Memasang 5 split APK (`com.playbest.zzxy.apk`, `config.arm64_v8a.apk`, `config.en.apk`, `config.mdpi.apk`, `install_time_asset_pack.apk`).
2. Mengirim `extra.assets` (~3,08 GB) ke folder offline game di HP.
3. Membuka game — saat pertama dibuka, game akan otomatis mengimpor `extra.assets` secara offline lalu restart sekali. Setelah itu game siap dimainkan 100% offline.

Panduan instalasi lengkap, perintah `SafeUpdate`, backup/restore save, dan solusi kendala umum tersedia di:
- **[`06_Output_Release/CARA_PASANG_DI_ROG_DAN_POCO.md`](06_Output_Release/CARA_PASANG_DI_ROG_DAN_POCO.md)**

---

## Struktur Repository

| Folder / File | Isi & Fungsi |
| :--- | :--- |
| `06_Output_Release/ROG_Offline/` | **Aplikasi jadi siap install** (5 split APK ter-sign ulang, `extra.assets`, `package_info.json`). |
| `INSTALL_KE_HP.bat` | Shortcut 1-klik untuk memasang aplikasi ke HP via kabel USB. |
| `02_Offline_Client_Patches/` | Source code utama seluruh patch Lua offline (111 file). |
| `03_Local_Server_Emulator/proto/` | Skema Protobuf client-server (`cs.proto`) untuk referensi & validasi. |
| `05_Build_And_Repack_Tools/` | Script instalasi USB (`push_to_real_device_usb.ps1`), repack/build APK, download aset CDN, `uber-apk-signer`, dan suite unit test (`test_harness/`). |
| `docs/` | Panduan PDF Redeem Code, dokumentasi arsitektur offline, dan log perubahan (`LOG_BUILD_BATCH_1_8.md` & `LOG_FIX_BUG.md`). |

---

## Panduan Gift Code Singkat

Buka **Pengaturan → Gift Code** di dalam game, lalu ketik:
- `HELP` — Tampilkan ringkasan kode di dalam game
- `FREEPAY_ON` / `FREEPAY_OFF` — Aktifkan / matikan Top-Up gratis
- `FPS_60` / `FPS_120` — Atur batas frame rate
- `NEXTDAY` / `NEXTDAY_<n>` — Majukan hari server (+1 s/d +30 hari)
- `MONKEYKING`, `ROGPHONE`, `JADE88888`, `VOUCHER100` — Hadiah resource & saldo Voucher

Daftar lengkap seluruh kode hero, skin, pet, mount, item, dan mini-game ada di [`docs/Panduan_Lengkap_Redeem_Code_MonkeyKing_Offline.pdf`](docs/Panduan_Lengkap_Redeem_Code_MonkeyKing_Offline.pdf).

---

## Catatan Upload ke GitHub (File Besar)

Di dalam `06_Output_Release/ROG_Offline/` terdapat 2 file berukuran besar:
- `apk/install_time_asset_pack.apk` (~1,53 GB)
- `push/offline/extra.assets` (~3,08 GB)

Karena GitHub membatasi ukuran file standar `git push` maksimal **100 MB per file**, gunakan salah satu cara berikut saat push:
1. **Git LFS (`git lfs track "*.apk" "*.assets"`):** Untuk menaruh file besar langsung di repository GitHub (membutuhkan kuota Git LFS sesuai ukuran file).
2. **GitHub Releases + External Mirror:** Push source code, tools, docs, dan 4 APK kecil (<40 MB) lewat Git biasa, lalu unggah `install_time_asset_pack.apk` (<2 GB) ke **GitHub Releases** dan `extra.assets` (3,08 GB) dipecah 2 bagian (<2 GB/bagian) atau ditautkan via Google Drive / MEGA.
