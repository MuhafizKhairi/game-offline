# Rencana Submodule

> Folder `server/`, `data/`, `lua/`, `tools/` di repo ini sengaja masih kosong.
> Isinya adalah submodule dari repo upstream — **bukan** copy clone lokal
> (clone lokal di `../research/` total ±5,9 GB, jangan di-copy ke sini).
> Jangan tambah submodule sebelum membaca catatan di bawah.

## Daftar yang direncanakan

| Path di repo ini | Upstream | Commit pin (dari clone lokal, 2 Des 2026) | Ukuran clone lokal | Peran |
|---|---|---|---|---|
| `server/` | https://github.com/ggmolly/belfast | `8eaa50b` (21 Nov 2026) | 484 MB | Server utama: gateway + game + SQLite + admin + data 5 region |
| `data/` | https://github.com/AzurLaneTools/AzurLaneData | `4cca5c2` (8 Mei 2026) | 2,1 GB | Data JSON game (EN 9.2.557 — tertinggal; data terbaru ada di `server/data/`) |
| `lua/` | https://github.com/AzurLaneTools/AzurLaneLuaScripts | `1281be757` (1 Des 2026) | 2,9 GB | Lua client EN 9.3.397; sumber definisi proto Belfast |
| `tools/` | https://github.com/Fernando2603/Azurex | `f1fd344` (25 Nov 2026) | 70 MB | Downloader + extractor + parser aset |
| `tools/painting-extract/` (opsional, arsip) | https://github.com/azurlane-doujin/AzurLanePaintingExtract-v1.0 | `0aaeae2` (17 Nov 2021) | 3,2 MB | Referensi restore painting (tool 2021) |
| — (referensi saja, JANGAN jadi submodule) | https://github.com/Moli13337/Azurlane | `f3c4533` (24 Jun 2026) | 456 MB | Server Kotlin setengah jadi — pembanding saja |

Daftar yang sama, dalam bentuk mesin-baca, ada di `../submodules.txt`
(nama file di root repo ini: `submodules.txt`).

## Cara menambah (nanti, saat repo sudah siap di-push)

Perintah umumnya (jalankan dari root repo ini, satu per satu):

```
git submodule add https://github.com/ggmolly/belfast server
git submodule add https://github.com/AzurLaneTools/AzurLaneData data
git submodule add https://github.com/AzurLaneTools/AzurLaneLuaScripts lua
git submodule add https://github.com/Fernando2603/Azurex tools
```

Lalu pin tiap submodule ke commit di tabel di atas (`git -C <path> checkout <commit>`)
dan commit perubahan `.gitmodules` + pointer submodule.

## Catatan / risiko sebelum menambah

1. **Ukuran:** `data/` (2,1 GB) + `lua/` (2,9 GB) besar sekali untuk clone GitHub
   biasa. Pertimbangkan: submodule dengan `--depth 1`, atau **jangan** jadikan `data/`
   dan `lua/` submodule sama sekali — cukup andalkan `server/data/` bawaan Belfast
   (data 5 region sudah ikut di Belfast, EN 88 MB) dan ambil Lua hanya saat perlu
   generate proto (`make all`).
2. **AzurLaneData EN tertinggal** (9.2.557 vs client Belfast 9.3.395) — kalau tetap
   dipakai, samakan dulu versinya atau pakai `server/data/` sebagai sumber utama.
3. **Lisensi / upstream:** Belfast, AzurLaneData, dan LuaScripts adalah repo komunitas
   hasil reverse-engineering/extract. Hormati lisensi dan README masing-masing repo
   sebelum mem-fork atau mem-vendor isinya.
4. **Jangan vendor aset:** submodule di atas tidak berisi aset biner game — dan memang
   harus tetap begitu. Aset tetap di `assets/` lokal yang di-`.gitignore`.
