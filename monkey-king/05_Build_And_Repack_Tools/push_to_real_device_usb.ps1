<#
.SYNOPSIS
    BATCH_8 / Plan 23 - Pasang & update Monkey King Offline ke HP asli (ROG Phone / POCO) lewat kabel USB.
    Hanya butuh ADB (platform-tools), tanpa Android Studio / emulator.

.DESCRIPTION
    Membaca 06_Output_Release\ROG_Offline\package_info.json hasil build_rog_offline_package.ps1.
    Aksi (-Action):
      Status     info HP, ruang kosong, status paket & file extra titipan
      Install    adb install-multiple 5 split APK (sudah ditandatangani ulang)
      PushExtra  adb push extra.assets -> /sdcard/Android/data/com.playbest.zzxy/files/offline/
                 (game menyalinnya sendiri ke memori internal saat dibuka, lalu restart otomatis)
      Launch     buka game
      Logcat     log Lua/cocos game secara langsung (Ctrl+C untuk berhenti)
      PullSaves  salin cadangan save (offline_saves/) dari HP ke PC
      PushSaves  kirim cadangan save dari PC (-SavesIn <folder>) + RESTORE_NOW -> dipulihkan saat game dibuka
      All        Install + PushExtra + Launch + Logcat   (default)
      SafeUpdate update paling aman setelah patch Lua berubah: PullSaves -> Uninstall -> Install ->
                 PushExtra -> PushSaves (RESTORE_NOW) -> Launch. Perlu karena native hanya menyalin
                 base.assets ke memori internal sekali (penanda baseCopy) selama versionCode sama.
      Uninstall  hapus game (SEMUA data/save di HP ikut terhapus) - wajib -ConfirmUninstall

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File push_to_real_device_usb.ps1
    powershell -ExecutionPolicy Bypass -File push_to_real_device_usb.ps1 -Action Install
    powershell -ExecutionPolicy Bypass -File push_to_real_device_usb.ps1 -Action Logcat -LogFilter "Offline|traceback"
#>
param(
    [ValidateSet("All", "Status", "Install", "PushExtra", "Launch", "Logcat", "PullSaves", "PushSaves", "SafeUpdate", "Uninstall")]
    [string]$Action = "All",
    [string]$Serial = "",
    [string]$PackageDir = "",
    [string]$LogFilter = "Offline|OFFLINE|GameAssetManager|AppScene|LUA|lua|cocos2d|traceback|error|Error|FATAL",
    [switch]$VerifyHash,
    [switch]$Force,
    [switch]$ConfirmUninstall,
    [string]$SavesOut = "",
    [string]$SavesIn = ""
)
$ErrorActionPreference = "Stop"
$PKG = "com.playbest.zzxy"
$tools = $PSScriptRoot
$root = Split-Path $tools -Parent
if (-not $PackageDir) { $PackageDir = Join-Path $root "06_Output_Release\ROG_Offline" }
if (-not $SavesOut) { $SavesOut = Join-Path $root ("06_Output_Release\save_backup\" + (Get-Date -Format "yyyyMMdd_HHmmss")) }
$EXT_DIR = "/sdcard/Android/data/$PKG/files"

function Write-Step($t) { Write-Host "`n== $t" -ForegroundColor Cyan }
function Stop-Fail($t) { Write-Host "GAGAL: $t" -ForegroundColor Red; exit 1 }

# ---------------------------------------------------------------- adb
function Find-Adb {
    $c = Get-Command adb -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    $cands = @(
        (Join-Path $tools "platform-tools\adb.exe"),
        "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe",
        "C:\platform-tools\adb.exe"
    )
    $wg = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Filter "Google.PlatformTools*" -Directory -ErrorAction SilentlyContinue
    foreach ($d in $wg) { $cands += (Join-Path $d.FullName "platform-tools\adb.exe") }
    foreach ($p in $cands) { if (Test-Path $p) { return $p } }
    return $null
}
$ADB = Find-Adb
if (-not $ADB) { Stop-Fail "adb tidak ditemukan. Pasang platform-tools: winget install Google.PlatformTools (lalu buka ulang PowerShell)" }

function Invoke-Adb {
    param([string[]]$AdbArgs, [switch]$Quiet)
    $all = @()
    if ($script:Serial) { $all += @("-s", $script:Serial) }
    $all += $AdbArgs
    $ErrorActionPreference = "Continue"
    $out = (& $ADB @all 2>&1 | ForEach-Object { "$_" })
    $code = $LASTEXITCODE
    $ErrorActionPreference = "Stop"
    if (-not $Quiet) { $out | ForEach-Object { Write-Host "    $_" } }
    return [pscustomobject]@{ Code = $code; Text = ($out -join "`n") }
}
function Get-Shell([string]$cmd) { return (Invoke-Adb -AdbArgs @("shell", $cmd) -Quiet).Text.Trim() }

# ---------------------------------------------------------------- pilih HP
& $ADB start-server 2>$null | Out-Null
$devs = @()
foreach ($l in ((& $ADB devices -l) | Select-Object -Skip 1)) {
    if ($l -match '^(\S+)\s+(device|unauthorized|offline)\b(.*)$') { $devs += [pscustomobject]@{ Serial = $Matches[1]; State = $Matches[2]; Info = $Matches[3].Trim() } }
}
if (-not $Serial) {
    $ready = @($devs | Where-Object State -eq "device")
    if ($ready.Count -eq 0) {
        if ($devs | Where-Object State -eq "unauthorized") { Stop-Fail "HP terdeteksi tapi belum diizinkan: buka layar HP lalu ketuk 'Izinkan debugging USB' (centang 'Selalu izinkan')." }
        Stop-Fail "tidak ada HP. Aktifkan Opsi Pengembang -> Debugging USB, colok kabel data (bukan kabel charge saja), mode USB 'Transfer file'."
    }
    if ($ready.Count -gt 1) { Stop-Fail ("lebih dari satu HP: " + (($ready | ForEach-Object { $_.Serial + " " + $_.Info }) -join " | ") + " -> pakai -Serial <id>") }
    $Serial = $ready[0].Serial
}
$model = Get-Shell "getprop ro.product.model"
$brand = Get-Shell "getprop ro.product.brand"
$sdk = Get-Shell "getprop ro.build.version.sdk"
$rel = Get-Shell "getprop ro.build.version.release"
$abi = Get-Shell "getprop ro.product.cpu.abi"
$kind = "Android"
if ($model -match "ASUS_AI|ROG" -or $brand -match "asus") { $kind = "ROG Phone / ASUS" }
elseif ($brand -match "POCO|Xiaomi|Redmi" -or $model -match "POCO") { $kind = "POCO / Xiaomi (HyperOS/MIUI)" }
Write-Host "HP: $brand $model ($kind) | Android $rel (SDK $sdk) | $abi | serial $Serial" -ForegroundColor Green
if ($abi -ne "arm64-v8a") { Write-Host "  PERINGATAN: paket hanya berisi library arm64-v8a" -ForegroundColor Yellow }

# ---------------------------------------------------------------- paket
$infoPath = Join-Path $PackageDir "package_info.json"
$info = $null
if (Test-Path $infoPath) { $info = Get-Content $infoPath -Raw -Encoding UTF8 | ConvertFrom-Json }
function Need-Info { if (-not $info) { Stop-Fail "package_info.json tidak ada di $PackageDir -> jalankan build_rog_offline_package.ps1 dulu" } }

function Get-FreeKB([string]$path) {
    $df = Get-Shell "df -k $path | tail -n 1"
    $parts = $df -split '\s+'
    if ($parts.Count -ge 4) { return [int64]$parts[3] }
    return -1
}
function Test-Installed { return ((Get-Shell "pm path $PKG") -match "package:") }

# ---------------------------------------------------------------- aksi
function Show-Status {
    Write-Step "Status"
    Write-Host "  terpasang       : $(if (Test-Installed) { 'ya' } else { 'tidak' })"
    $ver = Get-Shell "dumpsys package $PKG | grep -m1 versionName"
    if ($ver) { Write-Host "  versi           : $($ver.Trim())" }
    Write-Host ("  ruang /sdcard   : {0:N1} GB" -f ((Get-FreeKB "/sdcard") / 1MB))
    Write-Host ("  ruang /data     : {0:N1} GB" -f ((Get-FreeKB "/data") / 1MB))
    $st = Get-Shell "ls -l $EXT_DIR/offline/ 2>/dev/null"
    Write-Host "  titipan extra   : $(if ($st) { "`n$st" } else { '(kosong - sudah diimpor game atau belum dipush)' })"
    $sv = Get-Shell "ls -l $EXT_DIR/offline_saves/ 2>/dev/null"
    Write-Host "  cadangan save   : $(if ($sv) { "`n$sv" } else { '(belum ada - dibuat game setiap menyimpan progres)' })"
    if ($info) { Write-Host "  build PC        : $($info.built)  ($($info.version))" }
}

function Install-Apks {
    Need-Info
    Write-Step "Install 5 split APK"
    $files = @()
    foreach ($a in $info.apks) {
        $f = Join-Path $PackageDir ($a.file -replace '/', '\')
        if (-not (Test-Path $f)) { Stop-Fail "tidak ada: $f" }
        if ((Get-Item $f).Length -ne $a.size) { Stop-Fail "ukuran $f tidak cocok dengan package_info.json (build ulang?)" }
        $files += $f
    }
    $need = 0; foreach ($a in $info.apks) { $need += $a.size }
    $free = Get-FreeKB "/data"
    if ($free -gt 0 -and $free * 1KB -lt $need * 2.2) { Stop-Fail ("ruang /data kurang: butuh ~{0:N1} GB" -f ($need * 2.2 / 1GB)) }
    Write-Host ("  mengirim {0:N2} GB (asset pack besar, bisa 1-3 menit) ..." -f ($need / 1GB))
    $r = Invoke-Adb -AdbArgs (@("install-multiple", "-r") + $files)
    if ($r.Code -ne 0 -or $r.Text -notmatch "Success") {
        if ($r.Text -match "INSTALL_FAILED_UPDATE_INCOMPATIBLE|signatures do not match") {
            Stop-Fail "di HP sudah ada versi Play Store (tanda tangan berbeda). Cadangkan progres lalu jalankan: -Action Uninstall -ConfirmUninstall (SEMUA data game di HP terhapus), kemudian ulangi Install."
        }
        if ($r.Text -match "INSTALL_FAILED_USER_RESTRICTED") {
            Stop-Fail "POCO/Xiaomi: aktifkan Opsi Pengembang -> 'Instal via USB' (dan 'Debugging USB (Setelan keamanan)'), login Mi Account bila diminta, lalu ulangi."
        }
        if ($r.Text -match "INSUFFICIENT_STORAGE") { Stop-Fail "memori HP penuh" }
        Stop-Fail "install gagal (lihat pesan adb di atas)"
    }
    Write-Host "  OK terpasang" -ForegroundColor Green
}

# Android 11+: folder Android/data/<pkg> harus dibuat oleh game (pemilik u0_aNNN). Folder buatan
# "adb mkdir/push" dimiliki shell (2770) -> game tidak bisa membacanya (terbukti di ROG Phone 9).
# OfflineDB.ensureExternalAppDir() membuat files/offline & files/offline_saves saat game dibuka.
function Ensure-AppDirs {
    $pkgOwner = Get-Shell "stat -c %U /sdcard/Android/data/$PKG 2>/dev/null"
    if ($pkgOwner -eq "shell") {
        Write-Host "  folder Android/data/$PKG dibuat adb (pemilik shell) -> dihapus agar game membuatnya ulang" -ForegroundColor Yellow
        Invoke-Adb -AdbArgs @("shell", "rm -rf /sdcard/Android/data/$PKG") -Quiet | Out-Null
    }
    $own = Get-Shell "stat -c %U $EXT_DIR/offline 2>/dev/null"
    if ($own -and $own -ne "shell") { return }
    Write-Host "  membuka game sebentar agar folder titipan dibuat oleh game sendiri ..."
    Invoke-Adb -AdbArgs @("shell", "monkey -p $PKG -c android.intent.category.LAUNCHER 1") -Quiet | Out-Null
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep -Seconds 1
        $own = Get-Shell "stat -c %U $EXT_DIR/offline 2>/dev/null"
        if ($own -and $own -ne "shell") { break }
    }
    Invoke-Adb -AdbArgs @("shell", "am force-stop $PKG") -Quiet | Out-Null
    if (-not $own -or $own -eq "shell") { Stop-Fail "game tidak membuat $EXT_DIR/offline (pemilik: $own). Buka game manual sampai layar login, lalu ulangi." }
    Write-Host "  OK folder milik game ($own)"
}

function Push-Extra {
    Need-Info
    Write-Step "Push extra.assets (aset Spine/voice/efek tambahan, tanpa internet)"
    if (-not $info.extra) { Write-Host "  build tanpa extra.assets (-ExtraMode None) -> dilewati"; return }
    if (-not (Test-Installed)) { Stop-Fail "pasang APK dulu (-Action Install): folder Android/data harus milik paket yang sudah terpasang" }
    $src = Join-Path $PackageDir ($info.extra.file -replace '/', '\')
    if (-not (Test-Path $src)) { Stop-Fail "tidak ada: $src" }
    $dst = $info.extra.device_path
    $size = [int64]$info.extra.size
    Ensure-AppDirs
    $cur = Get-Shell "stat -c %s $dst 2>/dev/null"
    if (-not $Force -and $cur -eq "$size") {
        Write-Host "  sudah ada di HP dengan ukuran sama (pakai -Force untuk push ulang)"
    } else {
        $free = Get-FreeKB "/sdcard"
        # titipan + salinan internal (titipan dihapus game setelah impor)
        if ($free -gt 0 -and $free * 1KB -lt $size * 2 + 512MB) { Stop-Fail ("ruang kurang: butuh ~{0:N1} GB kosong (titipan + salinan internal)" -f (($size * 2 + 512MB) / 1GB)) }
        Write-Host ("  adb push {0:N2} GB -> {1} (USB 3: ~1-3 menit, USB 2: ~5-10 menit) ..." -f ($size / 1GB), $dst)
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $r = Invoke-Adb -AdbArgs @("push", $src, $dst)
        if ($r.Code -ne 0) { Stop-Fail "adb push gagal" }
        $cur = Get-Shell "stat -c %s $dst"
        if ($cur -ne "$size") { Stop-Fail "ukuran di HP ($cur) != PC ($size)" }
        Write-Host ("  OK {0:N0} detik" -f $sw.Elapsed.TotalSeconds)
    }
    if ($VerifyHash) {
        Write-Host "  verifikasi SHA-256 di HP ..."
        $h = (Get-Shell "sha256sum $dst") -split '\s+' | Select-Object -First 1
        if ($h -ne $info.extra.sha256) { Stop-Fail "SHA-256 berbeda: HP $h / PC $($info.extra.sha256)" }
        Write-Host "  OK SHA-256 cocok"
    }
    Write-Host "  Saat game dibuka: muncul 'Memasang aset offline ... %' lalu game restart sendiri (sekali saja)." -ForegroundColor Green
}

function Start-Game {
    Write-Step "Buka game"
    Invoke-Adb -AdbArgs @("shell", "monkey -p $PKG -c android.intent.category.LAUNCHER 1") -Quiet | Out-Null
    Write-Host "  dikirim perintah buka $PKG"
}

function Watch-Log {
    Write-Step "Logcat langsung (filter: $LogFilter) - Ctrl+C untuk berhenti"
    Invoke-Adb -AdbArgs @("logcat", "-c") -Quiet | Out-Null
    $gamePid = ""
    for ($i = 0; $i -lt 30 -and -not $gamePid; $i++) { $gamePid = Get-Shell "pidof $PKG"; if (-not $gamePid) { Start-Sleep -Seconds 1 } }
    $largs = @()
    if ($Serial) { $largs += @("-s", $Serial) }
    $largs += @("logcat", "-v", "time")
    if ($gamePid) { $largs += "--pid=$($gamePid.Split(' ')[0])"; Write-Host "  pid game: $gamePid" } else { Write-Host "  (game belum jalan, tampilkan semua log yang cocok filter)" }
    $ErrorActionPreference = "Continue"
    & $ADB @largs | ForEach-Object { if (-not $LogFilter -or $_ -match $LogFilter) { $_ } }
}

function Pull-Saves([switch]$Optional) {
    Write-Step "Cadangan save -> $SavesOut"
    Invoke-Adb -AdbArgs @("shell", "am force-stop $PKG") -Quiet | Out-Null    # flush terakhir sudah terjadi saat masuk background
    $ls = Get-Shell "ls $EXT_DIR/offline_saves/ 2>/dev/null"
    if (-not $ls) {
        if ($Optional) { Write-Host "  (belum ada cadangan save di HP - dilewati)"; return $false }
        Stop-Fail "belum ada $EXT_DIR/offline_saves/ di HP (dibuat otomatis setiap game menyimpan progres)"
    }
    New-Item -ItemType Directory -Force $SavesOut | Out-Null
    $r = Invoke-Adb -AdbArgs @("pull", "$EXT_DIR/offline_saves/.", $SavesOut)
    if ($r.Code -ne 0) { Stop-Fail "adb pull gagal" }
    Write-Host "  OK -> $SavesOut" -ForegroundColor Green
    return $true
}

function Push-Saves {
    Write-Step "Pulihkan save dari PC: $SavesIn"
    if (-not $SavesIn -or -not (Test-Path $SavesIn)) { Stop-Fail "pakai -SavesIn <folder hasil PullSaves>" }
    $files = @(Get-ChildItem $SavesIn -File | Where-Object { $_.Name -match "^offline_(global_meta|server_\d+)\.json$" })
    if ($files.Count -eq 0 -or -not ($files | Where-Object Name -eq "offline_global_meta.json")) { Stop-Fail "folder tidak berisi offline_global_meta.json / offline_server_N.json" }
    if (-not (Test-Installed)) { Stop-Fail "pasang game dulu (-Action Install)" }
    Ensure-AppDirs
    Invoke-Adb -AdbArgs @("shell", "am force-stop $PKG") -Quiet | Out-Null
    foreach ($f in $files) {
        $r = Invoke-Adb -AdbArgs @("push", $f.FullName, "$EXT_DIR/offline_saves/$($f.Name)") -Quiet
        if ($r.Code -ne 0) { Stop-Fail "push $($f.Name) gagal" }
    }
    Invoke-Adb -AdbArgs @("shell", "echo 1 > $EXT_DIR/offline_saves/RESTORE_NOW") -Quiet | Out-Null
    Write-Host "  OK $($files.Count) file + RESTORE_NOW. Buka game: save di HP ditimpa (salinan lama disimpan sebagai *.before_restore)." -ForegroundColor Green
}

function Remove-Game {
    Write-Step "Uninstall $PKG"
    if (-not $ConfirmUninstall) { Stop-Fail "Uninstall menghapus SEMUA data & save game di HP. Ulangi dengan -ConfirmUninstall bila yakin (jalankan -Action PullSaves dulu untuk cadangan)." }
    $r = Invoke-Adb -AdbArgs @("uninstall", $PKG)
    if ($r.Text -notmatch "Success") { Stop-Fail "uninstall gagal" }
    Write-Host "  OK dihapus"
}

switch ($Action) {
    "Status"    { Show-Status }
    "Install"   { Install-Apks }
    "PushExtra" { Push-Extra }
    "Launch"    { Start-Game }
    "Logcat"    { Watch-Log }
    "PullSaves" { Pull-Saves }
    "PushSaves" { Push-Saves }
    "Uninstall" { Remove-Game }
    "SafeUpdate" {
        Need-Info
        $had = $false
        if (Test-Installed) {
            Write-Host "Tips: buka game lalu tekan Home sekali sebelum SafeUpdate agar autosave terakhir masuk cadangan." -ForegroundColor Yellow
            $had = Pull-Saves -Optional
            $script:ConfirmUninstall = $true
            Remove-Game
        }
        Install-Apks
        Push-Extra
        if ($had) { $script:SavesIn = $SavesOut; Push-Saves }
        Start-Game
    }
    "All"       { Install-Apks; Push-Extra; Start-Game; Watch-Log }
}
