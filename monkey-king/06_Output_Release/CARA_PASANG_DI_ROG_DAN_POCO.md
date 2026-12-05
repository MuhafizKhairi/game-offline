# Cara Pasang Monkey King Offline di ROG Phone & POCO (Kabel USB, Tanpa Android Studio)

> Paket: Monkey King: Arena of Heroes 3.5.52 + hotpatch base 3.5.70 (dilipat ke APK) + extra 2.1.99 + hotpatch extra 3.5.70 + seluruh patch Lua offline Batch 1–8.
> Semua perintah di bawah dijalankan di **Windows PowerShell** dari folder `D:\buat ba\MonkeyKing_Offline_Build\05_Build_And_Repack_Tools`.

---

## 0. Isi paket (`06_Output_Release\ROG_Offline\`)

| File | Ukuran | Fungsi |
| :--- | ---: | :--- |
| `apk\com.playbest.zzxy.apk` | ~32 MB | APK utama (tanda tangan ulang) |
| `apk\config.arm64_v8a.apk` | ~37 MB | library native `libcocos2dlua.so` 64-bit |
| `apk\config.en.apk`, `apk\config.mdpi.apk` | <1 MB | split bahasa & resolusi |
| `apk\install_time_asset_pack.apk` | ~1,5 GB | `base.assets000–021` **ter-patch** (Lua offline + hotpatch base 3.5.70) |
| `push\offline\extra.assets` | ~3,1 GB | Spine/voice/efek tambahan (extra 2.1.99 + hotpatch extra 3.5.70, 43.123 file) |
| `MonkeyKing_Offline_3.5.70.xapk` | ~1,6 GB | opsional: 5 split di atas dalam satu XAPK (extra tetap dipush terpisah) |
| `package_info.json` | – | ukuran + SHA-256 semua file (dibaca skrip USB) |

**Mengapa extra.assets terpisah?** Data game (`getWritablePath()`) berada di memori internal HP yang tidak bisa diisi lewat USB tanpa root, dan APK > 4 GB tidak bisa ditandatangani. Jadi `extra.assets` dititipkan di `/sdcard/Android/data/com.playbest.zzxy/files/offline/`, lalu **game sendiri** menyalinnya ke memori internal saat pertama dibuka (tanpa internet), kemudian restart otomatis satu kali.

---

## 1. Persiapan PC (sekali saja)

1. **ADB (platform-tools)** – tanpa Android Studio:
   ```powershell
   winget install Google.PlatformTools
   ```
   Tutup lalu buka lagi PowerShell. Cek: `adb version`.
2. **Java 8+** (hanya untuk *membangun* paket; `uber-apk-signer` sudah ada di folder tools).
3. File sumber (sudah ada): XAPK asli di `D:\buat ba\`, `04_Extra_CDN_Assets\extra.assets`, `3.5.52_3.5.70.sha`, `1.4.0_3.5.70.sha`.
4. Ruang kosong PC: ±12 GB (cache kerja + hasil).

## 2. Persiapan HP

### ASUS ROG Phone
1. **Setelan → Tentang ponsel → Informasi perangkat lunak →** ketuk **Nomor build** 7×.
2. **Setelan → Sistem → Opsi pengembang →** aktifkan **Debugging USB**.
3. Colok **kabel data** (port samping/bawah), pilih mode USB **Transfer file**.
4. Di layar HP muncul *“Izinkan debugging USB?”* → centang **Selalu izinkan** → **Izinkan**.

### POCO / Xiaomi (HyperOS / MIUI)
1. **Setelan → Tentang ponsel →** ketuk **Versi OS (HyperOS/MIUI)** 7×.
2. **Setelan → Setelan tambahan → Opsi pengembang →** aktifkan:
   * **Debugging USB**
   * **Instal via USB** (wajib, kalau tidak install gagal `INSTALL_FAILED_USER_RESTRICTED`; kadang perlu login Mi Account + SIM aktif)
   * **Debugging USB (Setelan keamanan)**
3. Saat install, HyperOS bisa memunculkan dialog konfirmasi di layar HP → ketuk **Instal** (dalam 10 detik).
4. Mode USB **Transfer file**, izinkan sidik jari RSA seperti di ROG.

Cek koneksi:
```powershell
powershell -ExecutionPolicy Bypass -File push_to_real_device_usb.ps1 -Action Status
```

Kebutuhan ruang HP: ±10 GB kosong (APK 1,6 GB + salinan base internal 1,5 GB + titipan extra 3,1 GB + salinan extra internal 3,1 GB; titipan dihapus game setelah impor).

---

## 3. Bangun paket di PC

```powershell
powershell -ExecutionPolicy Bypass -File test_harness\run_tests.ps1
```
Harus berakhir **SEMUA UJI LULUS**. Lalu:
```powershell
powershell -ExecutionPolicy Bypass -File build_rog_offline_package.ps1 -MakeXapk
```
Langkahnya: repack Lua → `install_time_asset_pack.apk` baru → zipalign + tanda tangan v1/v2/v3 untuk 5 split dengan **satu** kunci → `extra.assets` gabungan (build pertama ±5–10 menit; berikutnya dipakai ulang) → `package_info.json`.

Opsi berguna:
* `-SkipRepack` – pakai hasil repack terakhir.
* `-ExtraMode Original` – cadangan: pakai `extra.assets` 2.1.99 apa adanya bila versi gabungan bermasalah.
* `-KeyStore my.jks -KeyAlias nama` – kunci sendiri (simpan baik-baik; ganti kunci = harus uninstall).

---

## 4. Pasang pertama kali (satu perintah)

> Kalau di HP sudah ada Monkey King versi Play Store, keduanya bertanda tangan beda → harus di-uninstall dulu (**semua data game Play Store di HP terhapus**):
> `push_to_real_device_usb.ps1 -Action Uninstall -ConfirmUninstall`

```powershell
powershell -ExecutionPolicy Bypass -File push_to_real_device_usb.ps1
```
(= `-Action All`: Install → PushExtra → Launch → Logcat.)

Yang terjadi (terukur di ROG Phone 9):
1. Install 5 split (~1 menit).
2. Skrip **membuka game sebentar** agar game sendiri membuat folder `Android/data/com.playbest.zzxy/files/offline/` & `offline_saves/` (Android 15 menolak membaca folder buatan adb), lalu menutupnya.
3. `adb push extra.assets` 3,01 GB (~90 detik, 34 MB/s).
4. Game dibuka: salin `base.assets` APK → memori internal (~2 detik), layar login, tip **“Memasang aset offline 3.01 GB … 10% … 100%”** (~6 detik), **“Aset offline terpasang. Game dimulai ulang…”** → restart sendiri sekali; titipan di folder `offline/` terhapus otomatis.
5. Setelah restart: ikon download hilang, versi pojok kanan atas `a 3.5.52:302161_3.5.70 r 2.1.99_0.0.0`. Pilih server (SEA-1…30 / DEV-31) & slot → **GAME START** → layar buat karakter. Tanpa internet.

Hentikan log dengan **Ctrl+C** (game tetap jalan).

---

## 5. Update cepat setelah mengubah Lua

1. Edit file di `02_Offline_Client_Patches\`, jalankan `test_harness\run_tests.ps1` sampai lulus.
2. `build_rog_offline_package.ps1` (extra.assets tidak dibangun ulang bila sumbernya sama).
3. Kirim ke HP — **disarankan**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File push_to_real_device_usb.ps1 -Action SafeUpdate
   ```
   Urutan otomatis: cadangkan save ke PC → uninstall → install → push extra lagi (±3 GB) → pulihkan save (`RESTORE_NOW`) → buka game.

   *Kenapa tidak cukup `-Action Install`?* **Terbukti di ROG Phone 9:** setelah `install -r`, log native berbunyi `AppScene::copyApkBase2WriteblePath not need copy` dan game tetap memakai Lua lama. Native menyalin `base.assets` ke memori internal **sekali** (penanda `baseCopy`) dan baru menyalin ulang bila versionCode APK naik (paket offline tetap 299771). Jadi setiap perubahan Lua **wajib** lewat `SafeUpdate` (atau uninstall + install).

Aksi lain:

| Perintah (`push_to_real_device_usb.ps1 …`) | Fungsi |
| :--- | :--- |
| `-Action Status` | model HP, ruang kosong, status paket, titipan extra, cadangan save |
| `-Action Install` | install/update 5 split (`install-multiple -r`) |
| `-Action PushExtra [-VerifyHash] [-Force]` | kirim ulang `extra.assets` (cek SHA-256 di HP dengan `-VerifyHash`) |
| `-Action Launch` | buka game |
| `-Action Logcat [-LogFilter "regex"]` | log Lua/cocos langsung dari HP |
| `-Action PullSaves` | salin cadangan save ke `06_Output_Release\save_backup\<waktu>\` |
| `-Action PushSaves -SavesIn <folder>` | pulihkan save dari PC (menimpa save HP; salinan lama `*.before_restore`) |
| `-Serial <id>` | pilih HP bila ROG & POCO dicolok bersamaan (`adb devices`) |

---

## 6. Save & auto-backup

* Save utama: `<memori internal>/files/userdata/offline_global_meta.json` + `offline_server_<1..31>.json` (server dibuat saat pertama dipakai).
* Setiap simpan: file lama → **`.bak`**, file baru ditulis ke **`.tmp`** lalu di-rename (anti korup bila HP mati). Saat dibaca: utama → `.tmp` utuh → `.bak`.
* Autosave tiap 30 detik + saat game masuk background (`G_OfflineDB:flush()`).
* **Cermin cadangan USB (Batch 8):** salinan JSON otomatis ke `/sdcard/Android/data/com.playbest.zzxy/files/offline_saves/` (maks. 1×/60 dtk per file, selalu saat autosave/background) → bisa diambil dengan `-Action PullSaves`.
* Pulihkan otomatis: bila save internal kosong (install ulang) **atau** ada file `RESTORE_NOW` di folder cermin, save dari cermin disalin ke internal sebelum game memuat data.
* ⚠️ Uninstall / *Hapus data* aplikasi menghapus **semua** folder di atas. Selalu `PullSaves` dulu (SafeUpdate melakukannya otomatis).

---

## 7. Daftar lengkap Gift Code (konsol offline)

Buka **Pengaturan → Gift Code** di dalam game, ketik kode (huruf besar/kecil bebas, spasi diabaikan). Ketik `HELP` untuk ringkasan.

| Kode | Efek |
| :--- | :--- |
| `HELP` | daftar kode singkat |
| `NEXTDAY` / `NEXTDAY_<n>` | server aktif maju +n hari (maks 30); kembali ke layar login agar data hari baru dimuat |
| `FREEPAY_ON` / `FREEPAY_OFF` | Top-Up gratis tanpa memotong Voucher / kembali memotong Voucher |
| `VOUCHER100` | Saldo Voucher Top-Up +$100 (1× per akun) |
| `MONKEYKING` | 8.888 Jade + 888.888 Silver (1× per akun) |
| `ROGPHONE` | 5.000 Jade + 20 item #7 (1× per akun) |
| `JADE88888` | 88.888 Jade (1× per akun) |
| `RATE_ORI` / `RATE_2X` / `RATE_5X` | pengali peluang gacha |
| `FPS_60` / `FPS_120` | batas frame rate (ROG Phone: 120) |
| `FUNC_HALF` / `FUNC_ORI` | syarat buka fitur Mid-Grind (~50%) / asli |
| `GUILD_FILL` | isi penuh guild (akun User lain + bot) |
| `CLONE_<slot>` | salin progres slot `<slot>` di server yang sama ke akun aktif |
| `BOT_ON` / `BOT_OFF` | tampil/sembunyikan 1.000 bot di leaderboard |
| `TITLE_ALL` | buka semua Title (118) & Head Frame (61) |
| `HERO_<id>` `SKIN_<id>` `PET_<id>` `MOUNT_<id>` `SOUL_<id>` `SILKBAG_<id>` `TITLE_<id>` `FRAME_<id>` | Peti Pilihan koleksi berdasarkan ID config (contoh `PET_7301`, `MOUNT_8301`, `SILKBAG_101`) |
| `ITEM_<id>_<n>` `FRAG_<id>_<n>` `RES_<id>_<n>` `EQUIP_<id>_<n>` | item / pecahan / resource / equipment bertumpuk, contoh `ITEM_7_100`, `FRAG_17101_160`, `RES_1_5000` (hero/pet/equip maks 20 per kode) |
| `EVENT_<KEY>` / `EVENT_LIST` / `EVENT_RESET` | paksa event rotasi aktif / daftar event / kembali ke rotasi 7 hari |
| `PLAY_<GAME>[_<skor>]` | main Mini-Game Arcade → Voucher + Jade (mail). `<GAME>`: `FISHING`, `TD`, `BONE3HIT`, `MONOPOLY`, `NINEGRIDCHESS`, `WESTLAKECHESS`, `PUSHBOX`, `LIARBAR`, `GAMEPEACH`, `GAMESHOOT`, `SOULCARDVOYAGE` |
| `MERCENARY` | pinjam hero terkuat dari Akun Utama di server yang sama |

---

## 8. Masalah umum

| Gejala | Solusi |
| :--- | :--- |
| `adb devices` kosong | kabel data (bukan kabel charge), mode **Transfer file**, aktifkan Debugging USB, coba port USB lain |
| `unauthorized` | buka kunci layar HP, izinkan RSA (centang *Selalu izinkan*) |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | ada versi Play Store / kunci lain → `-Action Uninstall -ConfirmUninstall` (data terhapus) lalu install |
| `INSTALL_FAILED_USER_RESTRICTED` (POCO) | aktifkan **Instal via USB** & **Debugging USB (Setelan keamanan)** |
| Tip “Ruang kosong kurang” di layar login | kosongkan memori HP (±4 GB untuk salinan extra) lalu buka ulang game |
| Hero/skin tertentu tampil kosong / crash saat dibuka | lihat `-Action Logcat`; coba `build_rog_offline_package.ps1 -ExtraMode Original -ForceExtra` lalu `-Action PushExtra -Force` |
| Perubahan Lua tidak terasa setelah `-Action Install` | pakai `-Action SafeUpdate` (lihat bagian 5) |
| Ikon download “0%” tetap ada / tip impor tidak muncul | folder titipan dibuat adb (pemilik `shell`): jalankan ulang `-Action PushExtra` (skrip menghapus folder itu, membuka game agar folder dibuat game, lalu push) |
| Ingin melihat log patch offline | `-Action Logcat -LogFilter "OfflineDB|offlineImport|GameAgent|LUA ERROR"` (patch memakai `release_print`; `print` biasa difilter build rilis) |
| Game langsung tertutup setelah install | kirim log: `-Action Logcat -LogFilter "."` (tanpa filter) dan periksa error native/tanda tangan |

---

## 9. Status verifikasi (jujur)

* ✅ PC: semua uji harness lulus (Batch 2–8), semua pesan S2C valid `cs.proto`, audit `require` 0 modul hilang, enkripsi XXTEA+Zlib identik byte-per-byte dengan pack asli, 5 split lulus verifikasi zipalign + tanda tangan v1/v2/v3.
* ✅ **Diuji di ASUS_AI2401_D (ROG Phone 9, Android 15), 25-11-2026:** APK ter-sign ulang terpasang & berjalan (tidak ada blokir tanda tangan); Lua teks di dalam `.luac` dimuat; layar login offline `SEA-1 | Slot 1` + versi 3.5.70; impor `extra.assets` 3,01 GB → restart → `AppScene::mapExtra1 .../files/extra.assets`; folder `offline_saves/` dibuat; **GAME START** → `loginGame OFFLINE sid=1 slot=1` → scene buat karakter, Main City, Story Chapter 1 (`100101..100104`), SFX tombol/UI, sulih suara dialog (`PopupStoryChat`) + SFX dialog (`effects_story_*.acb`), serta audio skill/senjata tempur berjalan normal (`AudioManager:isSoundValid()` & fallback multi-bahasa `Path.getVoiceLanguagePath` telah diperbaiki dan dipasang lewat `SafeUpdate` dengan pemulihan save otomatis `RESTORE_NOW`).
* ⏳ Belum diuji di HP: fitur mid/late-game Batch 5–7.5 lebih jauh di dalam game; POCO.
