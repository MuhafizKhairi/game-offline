# REA — Azur Lane EN 9.3.23 (com.YoStarEN.AzurLane)

**Status: SELESAI — XAPK 1,88 GB dari Drive user berhasil di-download, APK + OBB di-extract, REA jalan.**
**REDAKSI: file `assets/SDKConfigSettings.json` di APK berisi kredensial (kunci log Aliyun, token Facebook, kunci Aihelp) — nilainya TIDAK ditulis di laporan ini. Yang dicatat hanya endpoint/hostname-nya.**

Tanggal: 2 Des 2026 (WIB)
Folder kerja: `~/workspace/azur-lane-offline/apk/`
Sumber file: XAPK APKPure yang di-upload user ke Drive 400GB (`Azur+Lane_9.3.23_APKPure.xapk`, id Drive `1ZgL8cJPiLopdLQWuPAtmG9qfmDn_LQdN`)

---

## 1. File yang diterima — hash terverifikasi

| File | Ukuran | SHA256 |
|---|---|---|
| `AzurLane-9.3.23.xapk` (XAPK APKPure) | 1.880.737.900 byte (1,88 GB) | `85c5c60091555dd793d166fdb4b6b88d2463c6cec768eb43564bae6465231173` |
| `xapk-extracted/com.YoStarEN.AzurLane.apk` (APK dasar) | 70.391.596 byte (67,13 MB) | `f6e3f826df334b0f8125fd459967d99ad2974bc0b5ed27e0ad6ae1bfc1e15ed8` |
| `obb/.../main.93023.com.YoStarEN.AzurLane.obb` | 1.810.147.633 byte (1,69 GB) | `1265d94b73577ceef24fb6116200e44e274999eee4055be36c395da03b46b775` |

Catatan: SHA256 XAPK ini **beda** dari SHA256 XAPK Uptodown (`4f0e0aca…`) — wajar, kemasan APKPure vs Uptodown berbeda. Hash APK dasar di atas adalah hash yang benar untuk file dari APKPure ini (sebelumnya tidak ada di sumber publik mana pun).

Isi XAPK (ZIP, 4 file): APK dasar + OBB + `icon.png` (193.321 byte) + `manifest.json` (4.684 byte).
Manifest XAPK: `version_code 93023`, `version_name 9.3.23`, min SDK 24, target SDK 35, 27 permission, `total_size 1880539229`.

Download mirror yang dulu gagal (APKMirror/APKPure 403 Cloudflare, Uptodown Turnstile) sudah tidak relevan — file didapat dari Drive user.

---

## 2. REA — ringkasan APK (`inspect_android_package`, jadx-headless-mcp 0.8.0)

Evidence ID: `ev_b8aaea072ac594e6ac424124ff3dee5b82f56bd5c0f095195c4567582150b603`

| Item | Nilai |
|---|---|
| Package | `com.YoStarEN.AzurLane` |
| Versi | 9.3.23 (versionCode 93023) |
| Min / Target SDK | 24 (Android 7.0) / 35 (Android 15) |
| Kelas DEX | 11.040 kelas (`classes.dex` + `classes2.dex` + `classes3.dex`) |
| Resource | 1.454 file |
| Komponen manifest | 71 (27 activity, 16 service, 17 receiver, 11 provider) |
| Permission | 27 (lihat manifest XAPK §1 + REA: INTERNET, BILLING, RECORD_AUDIO, CAMERA, VIBRATE, WAKE_LOCK, FOREGROUND_SERVICE, POST_NOTIFICATIONS, DETECT_SCREEN_RECORDING, dsb.) |
| MainActivity | `com.manjuu.azurlane.MainActivity` |
| Signature APK | tidak diverifikasi REA (`not_performed`) |

**APK dasar TIDAK berisi AssetBundle (0) dan TIDAK berisi file `.lua` (0).** Semua aset + Lua datang dari OBB / hot-update CDN.

---

## 3. Unity + IL2CPP (terverifikasi dari file APK)

| Item | Nilai |
|---|---|
| Unity | **2022.3.62f3** (dari `libunity.so` + `globalgamemanagers`; cocok dengan fallback Unity Azurex) |
| Runtime | **IL2CPP, bukan Mono** — `libil2cpp.so` 122.112.088 byte + `global-metadata.dat` 18.607.828 byte |
| `global-metadata.dat` | SHA256 `03e46d96ddb59ae14bf91c96ad5677da15b58de6894dcd2f1eac9f4add04f9ac`, metadata version 31 |
| IL2CPP inventory (`inspect_il2cpp_metadata`, metadata-only) | 127 image, **17.645 type, 154.206 method, 72.591 field, 27.244 property, 480 event, 175.714 parameter, 29.986 string literal** — Evidence bundle: `rea-work/il2cpp-evidence.json` (22 MB) |
| Native lib utama (`lib/arm64-v8a/`, 27 file) | `libil2cpp.so` (122 MB), `libunity.so` (25 MB), `libtolua.so` (Lua), `libLive2DCubismCore.so` (Live2D), `libcri_ware_unity.so` (CRIWARE audio), `libys-core.so`, `libsigner.so` (1.366.632 byte — kemungkinan cek signature/anti-tamper, fungsi belum diverifikasi), `libgtc4core.so`, `lib_burst_generated.so`, Firebase (`libFirebaseCppApp-12_10_1.so` 6 MB + Crashlytics), `libsqlite3.so`, `libUnityARCore.so`, `libarcore_sdk_*` |
| Assembly C# penting (130 DLL di metadata) | `Assembly-CSharp.dll`, `azurlane.tolua.main.dll`, `azurlane.references.dll`, `YoStarSDK.dll`, `Yongshi.BLHotUpdate.Runtime.dll` (hot-update), `Yongshi.BLRP.Runtime.AOT.dll` + `.Runtime.dll` (render pipeline kustom), `HybridCLR.Runtime.dll` (hot-update assembly C# — client bisa memuat DLL dari CDN), `spine-unity.dll` (Spine), `Live2D.Cubism.dll`, `CriMw.CriWare.Runtime.dll`, `MultiFileDownloader.dll`, `BetterStreamingAssets.dll`, `YSLitJson.dll`, `ys.vibrate.dll`, `uLipSync.Runtime.dll` |

Catatan IL2CPP: linking method address ke `libil2cpp.so` **gagal di batas default** REA (`native-index-capacity`, butuh `--max-native-index-bytes` lebih besar dari 1 GB) — inventaris di atas adalah mode metadata-only (tanpa alamat native). Untuk decompile fungsi spesifik (mis. fungsi gateway/login) perlu Ghidra + seed dari metadata, itu deep research lanjutan.

---

## 4. Endpoint / gateway — DITEMUKAN (plaintext di APK)

### 4.1 `assets/SDKConfigSettings.json` — region EN (GooglePlay)

| Kunci | Nilai |
|---|---|
| `Sdk_Url` (EN) | `https://en-sdk-api.yostarplat.com` |
| `Sdk_Url_Lb` (backup) | `https://en-sdk-api-bk.yostarplat.com` |
| `Push_Sdk_Url` | `https://sdk-callback.yo-star.com` |
| `Sdk_Pid` | `US-AZURLANE` |
| Internet-detection `Auto_Url` (HTTP/PING/TCPPING/MTR/DNS) | `https://blhxusstatic.yo-star.com/img_test1.png`, `https://en-sdk-api.yostarplat.com`, `http://blhxusgate.yo-star.com/?cmd=test?` |

Region lain (Kr/Jp/Tw/Mn) di file ini kosong — file ini khusus build EN.

### 4.2 String literal di `global-metadata.dat` (IL2CPP)

- `blhxusgate.yo-star.com` ✅ (gateway game, port 80 — **sama dengan yang dipakai Belfast**)
- `blhxusproxy.yo-star.com` ✅ (proxy gateway)
- Simbol terkait gateway: `GATEWAY_HOST`, `GATEWAY_PORT`, `INIT_GATEWAY_HOST`, `INIT_GATEWAY_PORT`, `PROXY_GATEWAY_HOST`, `PROXY_GATEWAY_PORT`, `_gateway_ip`, `_gateway_port`, `OnGatewayLogined`, `OnLoginGatewayFailed`, `InitGatewayState` — host/port gateway **bisa diubah runtime** (INIT_ + PROXY_), jadi client tidak hardcode satu host saja.
- `https://game.bilibili.com/blhx/` (string lama, rujukan CN)
- `blhxusstatic` **tidak** ada sebagai literal di metadata — CDN statis hanya muncul di `SDKConfigSettings.json` (`blhxusstatic.yo-star.com`).

### 4.3 DEX (`classes.dex`–`classes3.dex`)

- Hanya URL staging/test SDK: `https://test-payment.yo-star.com`, `https://staging-payment.yo-star.com`, `https://uat-web-account.yo-star.com`, `https://test-web-account.yo-star.com` — **bukan** gateway game. Gateway game tidak ada di DEX; ia hidup di config JSON + IL2CPP/Lua.

### 4.4 CDN hot-update (pola dari pemetaan + file OBB)

- CDN EN: `https://blhxusstatic.yo-star.com` — pola `<cdn>/android/hash/<version>` (daftar bundle) → `<cdn>/android/resource/<md5>` (bundle). `version.txt` di OBB = `9.3.23`.

**Kesimpulan endpoint:** cara Belfast mengarahkan client (redirect DNS/hosts `blhxusgate.yo-star.com:80` → server lokal) **terkonfirmasi benar dari APK ini** — hostname itu memang gateway yang dipakai client, dan SDK config juga memakai hostname itu untuk tes koneksi.

---

## 5. OBB — isi terverifikasi (38.141 file, 1.812.051.334 byte)

| Item | Nilai |
|---|---|
| `assets/AssetBundles/` | **37.798 file, 1.771.647.178 byte** |
| `assets/bin/Data/` | 320 file hash-named, 37.985.052 byte — file data Unity (serialized asset, diawali string `2022.3.62f3`; direferensikan dari `globalgamemanagers` di APK) |
| `assets/hashes.csv` | 2.413.101 byte, **37.588 baris** (manifest bundle OBB) |
| `assets/hashes-painting.csv` | 4.447 byte, 73 baris |
| `assets/hashes-live2d.csv` | 397 byte, 6 baris (5 entri) |
| `assets/hashes-cv.csv` | 119 byte |
| `assets/hashes-bgm.csv` / `-cipher.csv` / `-dorm.csv` / `-manga.csv` / `-map.csv` / `-pic.csv` | 0 byte (kosong) |
| `assets/version.txt` | `9.3.23` |

**Folder AssetBundles terbesar di OBB:** `furnitureicon` 3.997, `artresource` 2.936, `squareicon` 2.826, `qicon` 2.781, `shipyardicon` 2.533, `herohrzicon` 2.530, `skillicon` 1.797, `equips` 1.738, `item` 1.735, `props` 1.547, `sfurniture` 1.188, `effect` 1.056, `memoryicon` 675, `neweducateicon` 674, `chargo` 458, `helpbg` 368, `activityuitable` 350, `enemies` 346, `levelmap` 318, `world` 241, `spweapon` 239, `emoji` 218, `ui` 217, `aircrafticon` 198, `mapres` 83, `map` 40, `bg` 16, `cue` 15.

**Yang penting — OBB hanya subset starter:**
- `painting/` di OBB: **74 bundle = 37 kapal × 2** (`<nama>.ys` + `<nama>_tex.ys`, contoh `beianpudun`, `biaoqiang`, `bisimai`, `haman`…) — bandingkan dengan daftar CDN lengkap 10.569 bundle di `hashes-painting.csv` Azurex. **Sisanya (~10.495) hanya ada di hot-update CDN, bukan di OBB.**
- `live2d/` di OBB: **7 bundle** — `biaoqiang`, `lafei`, `lingbo`, `mingshi`, `shengluyisi_2`, `xuefeng`, `z23` (hashes-live2d.csv hanya 5 entri; 2 sisanya tanpa baris hash di file itu — detail di PETA-ASET §8).
- `paintingface/`: 6 bundle di OBB (daftar lengkap 2.282 ada di CDN).
- `char/` (Spine chibi): **0 bundle di OBB, 0 entri di semua file hash OBB** — chibi Spine **hanya dari hot-update CDN** (atau di dalam bundle lain; belum terverifikasi). Azurex `extract.py` juga melewati `char`.
- `cue/` 15, `bg/` 16, `map/` 40 bundle di OBB; `dorm/` 0 (furniture ada sebagai `furnitureicon`/`sfurniture`/`furnitures`, bukan folder `dorm/`).
- `hashes.csv` OBB (37.588 baris) **lebih besar** dari `hashes.csv` Azurex (26.031) — OBB memuat manifest bundle yang ikut di OBB, bukan daftar CDN lengkap. Jangan dijumlah mentah dengan file hash Azurex (kategori/versionType berbeda, overlap belum dibandingkan md5).

---

## 6. Lua — TIDAK ter-embed di APK

0 file `.lua` di APK. Lua client hidup di data hasil hot-update (repo `AzurLaneLuaScripts`, EN 47.636 file, versi 9.3.397) — bukan di APK dasar. `libtolua.so` + `azurlane.tolua.main.dll` adalah runtime Lua-nya.

---

## 7. Certificate pinning / anti-tamper — hasil

- **Tidak ada bukti certificate pinning kustom** di metadata IL2CPP: yang ada hanya nama API .NET generik (`ServerCertificateValidationCallback`, `RemoteCertificateValidationCallback`) dan `_pinningHandle` (thread pinning, bukan cert pinning). Tidak ada string `jailbreak` / `emulator` / `Frida` di metadata.
- `libsigner.so` (1,37 MB) ada di APK — kemungkinan cek signature/anti-tamper; fungsinya **belum diverifikasi** (butuh Ghidra deep research kalau mau patch client).
- Gateway game memakai **HTTP port 80 (bukan HTTPS)** — `http://blhxusgate.yo-star.com` — jadi redirect via DNS/hosts ke Belfast tidak terhalang TLS/pinning di jalur game (login SDK-nya sendiri HTTPS ke `yostarplat.com`, itu jalur terpisah).

---

## 8. Kecocokan versi dengan Belfast — JAWABAN

**Tidak sama persis angkanya, tapi satu generasi — kemungkinan besar cocok, belum terbukti lewat tes login.**

- APK (store version): **9.3.23** (versionCode 93023; `version.txt` OBB juga 9.3.23; DEX berisi string `9.3.23`).
- Belfast `data/versions.json` EN `client`: **9.3.395**.
- Lua EN terbaru (AzurLaneLuaScripts `versions/EN.txt`): **9.3.397**.

Penjelasannya: `9.3.23` adalah **versi toko** (Play Store), sedangkan `9.3.395` / `9.3.397` adalah **versi konten/Lua** (data + script hasil hot-update). Belfast mem-pin Lua commit `69edd04e6d` (generasi 9.3.395), sedangkan Lua terbaru di repo sudah 9.3.397 — selisih 2 patch konten. Protokol paket kemungkinan besar tidak berubah dalam 2 patch Lua, tapi **ini belum terbukti**: bukti pastinya hanya dari tes login client 9.3.23 ke Belfast (belum dilakukan — butuh build + jalanin Belfast + redirect DNS, di luar scope REA statis ini).

Langkah berikutnya untuk membuktikan: build Belfast (`make build`, `--region EN`), jalankan, arahkan `blhxusgate.yo-star.com` ke IP server lewat hosts/DNS, login dari client 9.3.23 ini, lihat apakah `CS_10800` + login lolos.

---

## 9. Yang masih kurang / langkah berikutnya

1. **Tes login Belfast + client 9.3.23** (bukti kompatibilitas definitif) — belum dilakukan.
2. **Hot-update CDN penuh** (±6 GB pasca-login: sisa painting ~10.495 bundle, semua `char/` Spine, sisa Live2D, voice/BGM) — belum di-download; butuh `azl download EN` atau login client sekali. Ini yang mengisi sisa PETA-ASET.
3. **Ghidra deep research (opsional):** fungsi `libsigner.so`; fungsi gateway/login di `libil2cpp.so` (seed dari `rea-work/il2cpp-evidence.json`); cara client memverifikasi hash aset (`CS_10800`).
4. **Jangan upload APK / OBB / aset hasil extract ke GitHub** (risiko DMCA) — laporan dan mapping saja yang naik ke repo.
