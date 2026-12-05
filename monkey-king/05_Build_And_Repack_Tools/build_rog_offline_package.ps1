<#
.SYNOPSIS
    BATCH_8 / Plan 23 - Builder paket instalasi offline untuk HP asli (ASUS ROG Phone / POCO).

.DESCRIPTION
    Hasil di 06_Output_Release\ROG_Offline\ :
      apk\com.playbest.zzxy.apk, config.arm64_v8a.apk, config.en.apk, config.mdpi.apk,
          install_time_asset_pack.apk   <- base.assets ter-patch (Lua offline + hotpatch base 3.5.70)
          (semua split di-zipalign + ditandatangani ulang dengan SATU kunci lewat uber-apk-signer)
      push\offline\extra.assets          <- extra 2.1.99 + hotpatch extra 3.5.70 digabung (ExtraMode Merged)
      MonkeyKing_Offline_3.5.70.xapk     <- opsional (-MakeXapk), untuk installer XAPK di HP
      package_info.json                  <- dibaca push_to_real_device_usb.ps1

    Mengapa extra.assets tidak di dalam APK: total > 4 GB (apksig tidak mendukung ZIP64), dan
    getWritablePath() game ada di memori internal. Jadi extra.assets ditaruh lewat USB di
    /sdcard/Android/data/com.playbest.zzxy/files/offline/ lalu GameAssetManager (patch offline)
    menyalinnya ke writablePath saat game pertama dibuka (tanpa internet).

.PARAMETER ExtraMode
    Merged   (default) extra.assets + hotpatch extra 3.5.70 jadi satu pack (~3,3 GB, < 4 GB offset uint32)
    Original extra.assets 2.1.99 apa adanya (tanpa hotpatch extra; cadangan bila Merged bermasalah)
    None     tidak menyiapkan extra.assets

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File build_rog_offline_package.ps1
    powershell -ExecutionPolicy Bypass -File build_rog_offline_package.ps1 -SkipRepack -ExtraMode None
#>
param(
    [ValidateSet("Merged", "Original", "None")]
    [string]$ExtraMode = "Merged",
    [string]$XapkPath = "",
    [string]$ExtraDir = "",
    [string]$OutDir = "",
    [string]$WorkDir = "",
    [switch]$SkipRepack,
    [switch]$MakeXapk,
    [switch]$ForceExtra,
    [string]$KeyStore = "",
    [string]$KeyAlias = "",
    [string]$KeyStorePass = "",
    [string]$KeyPass = "",
    [string]$JavaExe = "java"
)
$ErrorActionPreference = "Stop"
$tools = $PSScriptRoot
$root = Split-Path $tools -Parent
if (-not $XapkPath) { $XapkPath = Join-Path (Split-Path $root -Parent) "Monkey+King_+Arena+of+Heroes_3.5.52_APKPure.xapk" }
if (-not $ExtraDir) { $ExtraDir = Join-Path $root "04_Extra_CDN_Assets" }
if (-not $OutDir)   { $OutDir   = Join-Path $root "06_Output_Release\ROG_Offline" }
if (-not $WorkDir)  { $WorkDir  = Join-Path $root "06_Output_Release\_work" }
$patched = Join-Path $root "06_Output_Release\base_assets_patched"
$signer = Join-Path $tools "uber-apk-signer-1.3.0.jar"
$PKG = "com.playbest.zzxy"
$SPLITS = @("com.playbest.zzxy.apk", "config.arm64_v8a.apk", "config.en.apk", "config.mdpi.apk", "install_time_asset_pack.apk")

Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
if (-not ("MkOffline.Crypto" -as [type])) {
    Add-Type -Path (Join-Path $tools "lib\MkOfflinePack.cs") -ReferencedAssemblies System.IO.Compression, System.IO.Compression.FileSystem
}
function Write-Step($t) { Write-Host "`n== $t" -ForegroundColor Cyan }
function Stop-Fail($t) { Write-Host "GAGAL: $t" -ForegroundColor Red; exit 1 }
function Get-Sha256($path) { return (Get-FileHash -Algorithm SHA256 -Path $path).Hash.ToLower() }

if (-not (Test-Path $XapkPath)) { Stop-Fail "XAPK tidak ditemukan: $XapkPath" }
if (-not (Test-Path $signer)) { Stop-Fail "uber-apk-signer tidak ditemukan: $signer" }
$ErrorActionPreference = "Continue"
$jv = & $JavaExe -version 2>&1 | Out-String
$jexit = $LASTEXITCODE
$ErrorActionPreference = "Stop"
if ($jexit -ne 0) { Stop-Fail "Java tidak ditemukan (butuh Java 8+ untuk uber-apk-signer)" }

# -----------------------------------------------------------------------------
Write-Step "1. Repack patch Lua ke base.assets (Plan 22)"
if (-not $SkipRepack) {
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $tools "repack_modified_lua.ps1") -XapkPath $XapkPath -WorkDir $WorkDir
    if ($LASTEXITCODE -ne 0) { Stop-Fail "repack_modified_lua.ps1 gagal" }
} elseif (-not (Test-Path (Join-Path $patched "base.assets021"))) {
    Stop-Fail "-SkipRepack dipakai tetapi $patched belum berisi hasil repack"
}
$patchedPacks = @{}
foreach ($f in Get-ChildItem $patched -Filter "base.assets*") { $patchedPacks["assets/" + $f.Name] = $f.FullName }
Write-Host "  pack ter-patch: $($patchedPacks.Count) ($(($patchedPacks.Keys | ForEach-Object { $_.Substring(7) }) -join ', '))"

# -----------------------------------------------------------------------------
Write-Step "2. Ekstrak split APK asli dari XAPK"
$origDir = Join-Path $WorkDir "splits_orig"
$unsignedDir = Join-Path $WorkDir "splits_unsigned"
New-Item -ItemType Directory -Force $origDir, $unsignedDir | Out-Null
$xz = [IO.Compression.ZipFile]::OpenRead($XapkPath)
try {
    foreach ($s in $SPLITS + @("manifest.json", "icon.png")) {
        $e = $xz.GetEntry($s)
        if (-not $e) { Stop-Fail "$s tidak ada di XAPK" }
        $dst = Join-Path $origDir $s
        if (-not (Test-Path $dst) -or (Get-Item $dst).Length -ne $e.Length) {
            Write-Host "  ekstrak $s ($([math]::Round($e.Length / 1MB, 1)) MB)"
            [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dst, $true)
        }
    }
} finally { $xz.Dispose() }

# -----------------------------------------------------------------------------
Write-Step "3. Bangun install_time_asset_pack.apk baru (entri stored, base.assets ter-patch)"
Get-ChildItem $unsignedDir -File | Remove-Item -Force
$srcApk = Join-Path $origDir "install_time_asset_pack.apk"
$newApk = Join-Path $unsignedDir "install_time_asset_pack.apk"
$az = [IO.Compression.ZipFile]::OpenRead($srcApk)
try {
    $names = New-Object 'System.Collections.Generic.List[string]'
    $payloads = New-Object 'System.Collections.Generic.List[MkOffline.IPayload]'
    $replacedCnt = 0
    foreach ($e in $az.Entries) {
        if ($e.FullName.StartsWith("META-INF/") -or $e.FullName.EndsWith("/")) { continue }   # tanda tangan lama dibuang
        $names.Add($e.FullName)
        if ($patchedPacks.ContainsKey($e.FullName)) {
            $p = $patchedPacks[$e.FullName]
            $payloads.Add([MkOffline.FileRangePayload]::new($p, 0, (Get-Item $p).Length))
            $replacedCnt++
        } else {
            $payloads.Add([MkOffline.ZipEntryPayload]::new($e))
        }
    }
    if ($replacedCnt -ne $patchedPacks.Count) { Stop-Fail "hanya $replacedCnt dari $($patchedPacks.Count) pack ter-patch yang cocok dengan isi APK" }
    [MkOffline.StoredZip]::Write($newApk, $names, $payloads)
} finally { $az.Dispose() }
# periksa ulang: setiap pack di APK baru = file pack ter-patch / pack asli
$chk = [IO.Compression.ZipFile]::OpenRead($newApk)
try {
    if ($chk.Entries.Count -ne $names.Count) { Stop-Fail "jumlah entri APK baru tidak cocok" }
    foreach ($k in $patchedPacks.Keys) {
        $e = $chk.GetEntry($k)
        if (-not $e -or $e.Length -ne (Get-Item $patchedPacks[$k]).Length -or $e.CompressedLength -ne $e.Length) { Stop-Fail "entri $k di APK baru salah ukuran / ter-kompresi" }
    }
} finally { $chk.Dispose() }
Write-Host "  OK $($names.Count) entri, $replacedCnt pack diganti -> $([math]::Round((Get-Item $newApk).Length / 1MB, 1)) MB"
foreach ($s in $SPLITS) { if ($s -ne "install_time_asset_pack.apk") { Copy-Item (Join-Path $origDir $s) (Join-Path $unsignedDir $s) -Force } }

# -----------------------------------------------------------------------------
Write-Step "4. Zipalign + tanda tangan ulang SEMUA split dengan satu kunci (uber-apk-signer)"
$apkOut = Join-Path $OutDir "apk"
$signTmp = Join-Path $WorkDir "splits_signed"
New-Item -ItemType Directory -Force $apkOut, $signTmp | Out-Null
Get-ChildItem $signTmp -File | Remove-Item -Force
$sargs = @("-Xmx3g", "-jar", $signer, "-a", $unsignedDir, "-o", $signTmp, "--allowResign")
if ($KeyStore) {
    if (-not (Test-Path $KeyStore)) { Stop-Fail "keystore tidak ditemukan: $KeyStore" }
    $sargs += @("--ks", $KeyStore, "--ksAlias", $KeyAlias)
    if ($KeyStorePass) { $sargs += @("--ksPass", $KeyStorePass) }
    if ($KeyPass) { $sargs += @("--ksKeyPass", $KeyPass) }
    Write-Host "  kunci: $KeyStore ($KeyAlias)"
} else {
    Write-Host "  kunci: debug keystore bawaan uber-apk-signer (sama di setiap build -> update berikutnya tidak perlu uninstall)"
}
$ErrorActionPreference = "Continue"
$log = (& $JavaExe @sargs 2>&1 | ForEach-Object { "$_" }) -join "`n"
$ErrorActionPreference = "Stop"
Set-Content -Path (Join-Path $WorkDir "uber-apk-signer.log") -Value $log -Encoding UTF8
if ($LASTEXITCODE -ne 0 -or $log -notmatch "Successfully processed 5 APKs and 0 errors") {
    Write-Host $log
    Stop-Fail "uber-apk-signer gagal (log: $WorkDir\uber-apk-signer.log)"
}
$verified = ([regex]::Matches($log, "signature verified")).Count
Get-ChildItem $apkOut -Filter *.apk | Remove-Item -Force
foreach ($s in $SPLITS) {
    $base = [IO.Path]::GetFileNameWithoutExtension($s)
    $signed = Get-ChildItem $signTmp -Filter "$base-aligned-*Signed.apk" | Select-Object -First 1
    if (-not $signed) { Stop-Fail "hasil tanda tangan $s tidak ditemukan" }
    Move-Item $signed.FullName (Join-Path $apkOut $s) -Force
}
Write-Host "  OK 5 split zipalign + v1/v2/v3 ($verified verifikasi lulus) -> $apkOut"

# -----------------------------------------------------------------------------
Write-Step "5. extra.assets ($ExtraMode)"
$pushDir = Join-Path $OutDir "push\offline"
New-Item -ItemType Directory -Force $pushDir | Out-Null
$extraOut = Join-Path $pushDir "extra.assets"
$extraSrc = Join-Path $ExtraDir "extra.assets"
$hotExtra = Join-Path $ExtraDir "1.4.0_3.5.70.sha"
$extraInfo = $null
if ($ExtraMode -eq "None") {
    if (Test-Path $extraOut) { Remove-Item $extraOut -Force }
    Write-Host "  dilewati"
} else {
    if (-not (Test-Path $extraSrc)) { Stop-Fail "extra.assets tidak ditemukan: $extraSrc (jalankan download_extra_cdn.ps1 -Target extra_base)" }
    $stamp = Join-Path $pushDir "extra.build_stamp"
    $want = "$ExtraMode|$((Get-Item $extraSrc).Length)|$((Get-Item $extraSrc).LastWriteTimeUtc.Ticks)"
    if ($ExtraMode -eq "Merged") {
        if (-not (Test-Path $hotExtra)) { Stop-Fail "hotpatch extra tidak ditemukan: $hotExtra (atau pakai -ExtraMode Original)" }
        $want += "|$((Get-Item $hotExtra).Length)"
    }
    if (-not $ForceExtra -and (Test-Path $extraOut) -and (Test-Path $stamp) -and ((Get-Content $stamp -Raw).Trim() -eq $want)) {
        Write-Host "  sudah terbangun sebelumnya (pakai -ForceExtra untuk membangun ulang)"
    } elseif ($ExtraMode -eq "Original") {
        Write-Host "  menyalin extra.assets asli ($([math]::Round((Get-Item $extraSrc).Length / 1GB, 2)) GB)"
        Copy-Item $extraSrc $extraOut -Force
        Set-Content -Path $stamp -Value $want -Encoding ASCII
    } else {
        $ep = [MkOffline.PackInfo]::Read($extraSrc)
        Write-Host "  extra.assets 2.1.99: $($ep.Entries.Count) entri"
        $hz = [IO.Compression.ZipFile]::OpenRead($hotExtra)
        try {
            $repl = New-Object 'System.Collections.Generic.Dictionary[string,MkOffline.IPayload]'
            foreach ($e in $hz.Entries) {
                if ($e.FullName.EndsWith('/') -or $e.Length -lt 8) { continue }
                if ($e.FullName.StartsWith('zip/res/') -or $e.FullName.StartsWith('zip/src/')) {
                    $repl[$e.FullName.Substring(8)] = [MkOffline.ZipEntryPayload]::new($e)
                }
            }
            $plan = [MkOffline.PackPlan]::new($ep.Header, $ep.Footer, 3570)
            $plan.AddFromPack($ep, $repl, $null)
            $newNames = @($repl.Keys | Where-Object { -not $ep.ByName.ContainsKey($_) } | Sort-Object)
            foreach ($n in $newNames) { $plan.AddNew($n, $repl[$n]) }
            $est = $plan.EstimateSize()
            Write-Host ("  hotpatch extra 3.5.70: {0} file (ganti {1}, baru {2}) -> perkiraan {3:N2} GB" -f $repl.Count, $plan.Replaced, $plan.Added, ($est / 1GB))
            Write-Host "  menulis pack gabungan (beberapa menit) ..."
            $plan.Write($extraOut)
            $np = [MkOffline.PackInfo]::Read($extraOut)
            if ($np.Entries.Count -ne $plan.Entries.Count) { Stop-Fail "jumlah entri extra gabungan tidak cocok" }
            $vr = New-Object Random 11
            $checked = 0
            for ($i = 0; $i -lt $np.Entries.Count; $i++) {
                $oe = $plan.Entries[$i]
                if ($oe.Origin -eq "copy" -and $vr.Next(0, 100) -ge 1) { continue }
                if ($oe.Origin -ne "copy" -and $vr.Next(0, 100) -ge 5) { continue }
                if (-not [MkOffline.Util]::BytesEqual($np.ReadPayload($np.Entries[$i]), $oe.Payload.ReadAll())) { Stop-Fail "payload extra berbeda: $($oe.Name)" }
                $checked++
            }
            # sampel dekripsi penuh (format payload hotpatch = format pack)
            $dec = 0
            foreach ($e in ($np.Entries | Where-Object { $_.Name -like "*.json" -or $_.Name -like "*.atlas" } | Select-Object -First 20)) {
                [void][MkOffline.Crypto]::DecodePayload($np.ReadPayload($e)); $dec++
            }
            Write-Host "  OK $($np.Entries.Count) entri, sampel $checked payload identik, $dec entri didekripsi penuh"
        } finally { $hz.Dispose() }
        Set-Content -Path $stamp -Value $want -Encoding ASCII
    }
    $len = (Get-Item $extraOut).Length
    if ($len -ge 4294967295) { Stop-Fail "extra.assets >= 4 GB" }
    Write-Host "  menghitung SHA-256 extra.assets ..."
    $extraInfo = [ordered]@{ file = "push/offline/extra.assets"; device_path = "/sdcard/Android/data/$PKG/files/offline/extra.assets"; size = $len; sha256 = (Get-Sha256 $extraOut); mode = $ExtraMode }
}

# -----------------------------------------------------------------------------
Write-Step "6. package_info.json (+ XAPK opsional)"
$apks = @()
foreach ($s in $SPLITS) { $f = Join-Path $apkOut $s; $apks += [ordered]@{ file = "apk/$s"; size = (Get-Item $f).Length; sha256 = (Get-Sha256 $f) } }
$info = [ordered]@{
    package = $PKG
    version = "3.5.52 (+hotpatch base 3.5.70, Lua offline Batch 1-8)"
    built = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
    signer = $(if ($KeyStore) { "custom:" + [IO.Path]::GetFileName($KeyStore) } else { "uber-apk-signer debug" })
    patch_fingerprint = $(if (Test-Path (Join-Path $patched "patch_fingerprint.txt")) { (Get-Content (Join-Path $patched "patch_fingerprint.txt") -Raw).Trim() } else { "" })
    apks = $apks
    extra = $extraInfo
}
$info | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $OutDir "package_info.json") -Encoding UTF8
if ($MakeXapk) {
    $xapk = Join-Path $OutDir "MonkeyKing_Offline_3.5.70.xapk"
    $man = Get-Content (Join-Path $origDir "manifest.json") -Raw | ConvertFrom-Json
    $total = 0; foreach ($a in $apks) { $total += $a.size }
    $man.total_size = $total
    $manPath = Join-Path $WorkDir "manifest.json"
    [IO.File]::WriteAllText($manPath, ($man | ConvertTo-Json -Depth 5 -Compress), (New-Object Text.UTF8Encoding $false))
    $xn = New-Object 'System.Collections.Generic.List[string]'
    $xp = New-Object 'System.Collections.Generic.List[MkOffline.IPayload]'
    foreach ($s in $SPLITS) { $f = Join-Path $apkOut $s; $xn.Add($s); $xp.Add([MkOffline.FileRangePayload]::new($f, 0, (Get-Item $f).Length)) }
    foreach ($s in @(@("manifest.json", $manPath), @("icon.png", (Join-Path $origDir "icon.png")))) { $xn.Add($s[0]); $xp.Add([MkOffline.FileRangePayload]::new($s[1], 0, (Get-Item $s[1]).Length)) }
    [MkOffline.StoredZip]::Write($xapk, $xn, $xp)
    Write-Host "  XAPK: $xapk ($([math]::Round((Get-Item $xapk).Length / 1MB)) MB) - extra.assets tetap dipush terpisah"
}
Write-Host "  $OutDir\package_info.json"
Write-Host "`nBUILD SELESAI. Lanjut: powershell -ExecutionPolicy Bypass -File push_to_real_device_usb.ps1" -ForegroundColor Green
