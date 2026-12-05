<#
.SYNOPSIS
    BATCH_8 / Plan 22 - Compiler patch Lua offline + repacker base.assetsNNN (cocos2d::PackageFile).

.DESCRIPTION
    1. Validasi semua .lua di 02_Offline_Client_Patches (luac -p + larangan sintaks Lua 5.2+ + BOM).
    2. Self-test kripto: entri asli base.assets021 didekripsi lalu dienkripsi ulang harus identik byte-per-byte.
    3. Ambil base.assets000..021 asli dari XAPK (cache di 06_Output_Release\_work).
    4. Lipat hotpatch base 3.5.70 (3.5.52_3.5.70.sha: zip/src/* & zip/res/*) lalu patch Lua offline
       (bit64/<path>.luac & bit32/<path>.luac, plain-text Lua -> Zlib 78 9C -> XXTEA cocos2d::abc).
       Entri yang sudah ada diganti DI PACK ASALNYA (posisi & key tetap, h1 dihitung ulang),
       file baru (app/offline/*, aset baru hotpatch) ditambahkan ke base.assets021, footer count diperbarui.
       Patch offline selalu menang atas hotpatch (config.lua, FunctionCheck.lua).
    5. Verifikasi pack hasil (rantai entri, footer, isi entri patch, sampel entri salinan).
    Hasil: 06_Output_Release\base_assets_patched\base.assetsNNN (hanya pack yang berubah) + repack_report.txt

    Catatan: getWritablePath() game = memori internal, jadi pack hasil harus masuk ke APK
    (build_rog_offline_package.ps1 / Plan 23), bukan di-adb push.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File repack_modified_lua.ps1
    powershell -ExecutionPolicy Bypass -File repack_modified_lua.ps1 -ValidateOnly
#>
param(
    [string]$PatchesDir = "",
    [string]$XapkPath = "",
    [string]$HotpatchBase = "",
    [string]$WorkDir = "",
    [string]$OutputDir = "",
    [string]$LuaDir = "C:\Lua\lua-5.5.0_Win64_bin",
    [switch]$NoHotpatchBase,
    [switch]$ValidateOnly,
    [int]$Seed = 20261125
)
$ErrorActionPreference = "Stop"
$tools = $PSScriptRoot
$root = Split-Path $tools -Parent
if (-not $PatchesDir)   { $PatchesDir   = Join-Path $root "02_Offline_Client_Patches" }
if (-not $XapkPath)     { $XapkPath     = Join-Path (Split-Path $root -Parent) "Monkey+King_+Arena+of+Heroes_3.5.52_APKPure.xapk" }
if (-not $HotpatchBase) { $HotpatchBase = Join-Path $root "04_Extra_CDN_Assets\3.5.52_3.5.70.sha" }
if (-not $WorkDir)      { $WorkDir      = Join-Path $root "06_Output_Release\_work" }
if (-not $OutputDir)    { $OutputDir    = Join-Path $root "06_Output_Release\base_assets_patched" }
$PatchesDir = (Resolve-Path $PatchesDir).Path.TrimEnd('\')

Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
if (-not ("MkOffline.Crypto" -as [type])) {
    Add-Type -Path (Join-Path $tools "lib\MkOfflinePack.cs") -ReferencedAssemblies System.IO.Compression, System.IO.Compression.FileSystem
}

function Write-Step($t) { Write-Host "`n== $t" -ForegroundColor Cyan }
function Stop-Fail($t) { Write-Host "GAGAL: $t" -ForegroundColor Red; exit 1 }

# -----------------------------------------------------------------------------
Write-Step "1. Validasi patch Lua ($PatchesDir)"
$luaFiles = @(Get-ChildItem $PatchesDir -Recurse -File -Filter *.lua | Sort-Object FullName)
if ($luaFiles.Count -eq 0) { Stop-Fail "tidak ada file .lua di $PatchesDir" }
$luac = Join-Path $LuaDir "luac55.exe"
$haveLuac = Test-Path $luac
if (-not $haveLuac) { Write-Host "  (luac55.exe tidak ditemukan di $LuaDir -> cek sintaks luac dilewati)" -ForegroundColor Yellow }
$bad = 0
$sources = @{}
foreach ($f in $luaFiles) {
    $rel = $f.FullName.Substring($PatchesDir.Length + 1).Replace('\', '/')
    $bytes = [IO.File]::ReadAllBytes($f.FullName)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        Write-Host "  BOM dibuang: $rel" -ForegroundColor Yellow
        $bytes = [byte[]]$bytes[3..($bytes.Length - 1)]
    }
    if ($haveLuac) {
        $ErrorActionPreference = "Continue"
        $out = (& $luac -p $f.FullName 2>&1 | ForEach-Object { "$_" }) -join "`n"
        $ErrorActionPreference = "Stop"
        if ($out.Trim()) { Write-Host "  ERR luac $rel`n      $($out.Trim())" -ForegroundColor Red; $bad++ }
    }
    $issues = [MkOffline.LuaCheck]::Scan([Text.Encoding]::UTF8.GetString($bytes))
    foreach ($i in $issues) { Write-Host "  ERR Lua5.1 $rel $i" -ForegroundColor Red; $bad++ }
    $sources[$rel] = $bytes
}
if ($bad -gt 0) { Stop-Fail "$bad masalah sintaks" }
Write-Host "  OK $($luaFiles.Count) file (luac -p + tanpa sintaks Lua 5.2+)"

# round-trip enkripsi setiap file patch
$rng = New-Object Random $Seed
$encoded = @{}
foreach ($rel in ($sources.Keys | Sort-Object)) {
    $payload = [MkOffline.Crypto]::EncodePayload($sources[$rel], $rng.Next(1000, 10000))
    $back = [MkOffline.Crypto]::DecodePayload($payload)
    if (-not [MkOffline.Util]::BytesEqual($back, $sources[$rel])) { Stop-Fail "round-trip enkripsi gagal: $rel" }
    $encoded[$rel] = $payload
}
Write-Host "  OK round-trip Zlib+XXTEA $($encoded.Count) file"
if ($ValidateOnly) { Write-Host "`nVALIDASI SELESAI (-ValidateOnly)" -ForegroundColor Green; exit 0 }

# -----------------------------------------------------------------------------
Write-Step "2. Ambil base.assets000..021 asli dari XAPK"
if (-not (Test-Path $XapkPath)) { Stop-Fail "XAPK tidak ditemukan: $XapkPath" }
New-Item -ItemType Directory -Force (Join-Path $WorkDir "base_orig") | Out-Null
$assetApk = Join-Path $WorkDir "install_time_asset_pack.apk"
$xz = [IO.Compression.ZipFile]::OpenRead($XapkPath)
try {
    $ent = $xz.GetEntry("install_time_asset_pack.apk")
    if (-not $ent) { Stop-Fail "install_time_asset_pack.apk tidak ada di XAPK" }
    if (-not (Test-Path $assetApk) -or (Get-Item $assetApk).Length -ne $ent.Length) {
        Write-Host "  ekstrak install_time_asset_pack.apk ($([math]::Round($ent.Length/1MB)) MB) ..."
        [IO.Compression.ZipFileExtensions]::ExtractToFile($ent, $assetApk, $true)
    }
} finally { $xz.Dispose() }
$az = [IO.Compression.ZipFile]::OpenRead($assetApk)
$origPacks = @()
try {
    foreach ($e in ($az.Entries | Where-Object { $_.FullName -match '^assets/base\.assets\d{3}$' } | Sort-Object FullName)) {
        $dst = Join-Path $WorkDir ("base_orig\" + $e.Name)
        if (-not (Test-Path $dst) -or (Get-Item $dst).Length -ne $e.Length) {
            Write-Host "  ekstrak $($e.Name)"
            [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dst, $true)
        }
        $origPacks += $dst
    }
} finally { $az.Dispose() }
Write-Host "  $($origPacks.Count) pack base siap di $WorkDir\base_orig"

$packs = @()
foreach ($p in $origPacks) { $packs += ,([MkOffline.PackInfo]::Read($p)) }
$owner = @{}
foreach ($pi in $packs) { foreach ($e in $pi.Entries) { if (-not $owner.ContainsKey($e.Name)) { $owner[$e.Name] = $pi } } }
Write-Host "  indeks: $($owner.Count) path unik"

# -----------------------------------------------------------------------------
Write-Step "3. Self-test kripto (enkripsi ulang entri asli harus identik)"
$last = $packs[$packs.Count - 1]
$okCnt = 0
for ($i = 0; $i -lt $last.Entries.Count; $i += [math]::Max(1, [int]($last.Entries.Count / 200))) {
    $pl = $last.ReadPayload($last.Entries[$i])
    if (-not [MkOffline.Crypto]::ReencryptMatches($pl)) { Stop-Fail "enkripsi ulang tidak identik: $($last.Entries[$i].Name)" }
    $okCnt++
}
Write-Host "  OK $okCnt entri $([IO.Path]::GetFileName($last.Path)) identik byte-per-byte"

# -----------------------------------------------------------------------------
Write-Step "4. Susun penggantian (hotpatch base 3.5.70 + patch offline)"
$repl = New-Object 'System.Collections.Generic.Dictionary[string,MkOffline.IPayload]'
$kind = @{}
$hz = $null
if (-not $NoHotpatchBase) {
    if (-not (Test-Path $HotpatchBase)) { Stop-Fail "hotpatch base tidak ditemukan: $HotpatchBase (pakai -NoHotpatchBase untuk melewati)" }
    $hz = [IO.Compression.ZipFile]::OpenRead($HotpatchBase)
    foreach ($e in $hz.Entries) {
        if ($e.FullName.EndsWith('/') -or $e.Length -lt 8) { continue }
        $name = $null
        if ($e.FullName.StartsWith('zip/src/')) { $name = $e.FullName.Substring(8) }
        elseif ($e.FullName.StartsWith('zip/res/')) { $name = $e.FullName.Substring(8) }
        if (-not $name) { continue }
        $repl[$name] = [MkOffline.ZipEntryPayload]::new($e)
        $kind[$name] = "hotpatch"
    }
    Write-Host "  hotpatch base: $($repl.Count) file"
}
$patchNames = @{}
foreach ($rel in $encoded.Keys) {
    foreach ($arch in @("bit64", "bit32")) {
        $name = "$arch/$($rel)c"
        $repl[$name] = [MkOffline.BytesPayload]::new([byte[]]$encoded[$rel], "patch:$rel")
        $kind[$name] = "offline"
        $patchNames[$name] = $rel
    }
}
Write-Host "  patch offline: $($patchNames.Count) entri (bit64 + bit32)"

# -----------------------------------------------------------------------------
Write-Step "5. Tulis pack hasil ke $OutputDir"
New-Item -ItemType Directory -Force $OutputDir | Out-Null
Get-ChildItem $OutputDir -Filter "base.assets*" -ErrorAction SilentlyContinue | Remove-Item -Force
$newNames = @($repl.Keys | Where-Object { -not $owner.ContainsKey($_) } | Sort-Object)
$report = New-Object System.Collections.Generic.List[string]
$report.Add("repack_modified_lua.ps1  $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
$report.Add("hotpatch base dilipat : $(-not $NoHotpatchBase)")
$report.Add("file patch Lua        : $($encoded.Count)")
$written = @()
try {
    for ($pidx = 0; $pidx -lt $packs.Count; $pidx++) {
        $pi = $packs[$pidx]
        $pname = [IO.Path]::GetFileName($pi.Path)
        $isLast = ($pidx -eq $packs.Count - 1)
        $hits = 0
        foreach ($e in $pi.Entries) { if ($repl.ContainsKey($e.Name) -and [object]::ReferenceEquals($owner[$e.Name], $pi)) { $hits++ } }
        if ($hits -eq 0 -and -not ($isLast -and $newNames.Count -gt 0)) { continue }
        $plan = [MkOffline.PackPlan]::new($pi.Header, $pi.Footer, $Seed + $pidx)
        $plan.AddFromPack($pi, $repl, $null)
        if ($isLast) { foreach ($n in $newNames) { $plan.AddNew($n, $repl[$n]) } }
        $out = Join-Path $OutputDir $pname
        $plan.Write($out)
        $line = "{0}: ganti {1}, tambah {2}, salin {3} -> {4:N1} MB" -f $pname, $plan.Replaced, $plan.Added, $plan.Copied, ((Get-Item $out).Length / 1MB)
        Write-Host "  $line"
        $report.Add($line)
        $written += ,@($pi, $out, $plan)
    }

    # -------------------------------------------------------------------------
    Write-Step "6. Verifikasi pack hasil"
    $vrng = New-Object Random 7
    $checkedPatch = 0; $checkedHot = 0; $checkedCopy = 0
    foreach ($w in $written) {
        $src = $w[0]; $outPath = $w[1]; $plan = $w[2]
        $np = [MkOffline.PackInfo]::Read($outPath)      # rantai entri + footer count
        if ($np.Entries.Count -ne $plan.Entries.Count) { Stop-Fail "$outPath jumlah entri $($np.Entries.Count) != rencana $($plan.Entries.Count)" }
        for ($i = 0; $i -lt $np.Entries.Count; $i++) {
            $ne = $np.Entries[$i]; $oe = $plan.Entries[$i]
            if ($ne.Name -ne $oe.Name) { Stop-Fail "$outPath urutan entri berubah di #$i" }
            if ($oe.Origin -eq "copy") {
                if ($vrng.Next(0, 100) -ge 3) { continue }
                $want = $oe.Payload.ReadAll()
                $checkedCopy++
            } else {
                $want = $oe.Payload.ReadAll()
                if ($patchNames.ContainsKey($ne.Name)) {
                    $raw = [MkOffline.Crypto]::DecodePayload($np.ReadPayload($ne))
                    if (-not [MkOffline.Util]::BytesEqual($raw, $sources[$patchNames[$ne.Name]])) { Stop-Fail "isi $($ne.Name) tidak sama dengan sumber" }
                    $checkedPatch++
                } else { $checkedHot++ }
            }
            if (-not [MkOffline.Util]::BytesEqual($np.ReadPayload($ne), $want)) { Stop-Fail "payload $($ne.Name) berbeda di $outPath" }
        }
    }
    foreach ($n in $patchNames.Keys) {
        $found = $false
        foreach ($w in $written) { if ($w[2].Contains($n)) { $found = $true; break } }
        if (-not $found) { Stop-Fail "entri patch tidak tertulis: $n" }
    }
    $msg = "OK patch offline $checkedPatch entri didekripsi = sumber, hotpatch $checkedHot entri identik, sampel salinan $checkedCopy entri identik"
    Write-Host "  $msg"
    $report.Add($msg)
} finally {
    if ($hz) { $hz.Dispose() }
}

# sidik jari sumber (dipakai build_rog_offline_package.ps1 untuk mendeteksi pack basi)
$sha = New-Object Security.Cryptography.SHA256Managed
$ms = New-Object IO.MemoryStream
foreach ($rel in ($sources.Keys | Sort-Object)) {
    $nb = [Text.Encoding]::UTF8.GetBytes($rel); $ms.Write($nb, 0, $nb.Length); $ms.Write($sources[$rel], 0, $sources[$rel].Length)
}
$flag = [Text.Encoding]::UTF8.GetBytes("hotpatch=" + (-not $NoHotpatchBase)); $ms.Write($flag, 0, $flag.Length)
$fp = -join ($sha.ComputeHash($ms.ToArray()) | ForEach-Object { $_.ToString("x2") })
Set-Content -Path (Join-Path $OutputDir "patch_fingerprint.txt") -Value $fp -Encoding ASCII
$report.Add("fingerprint: $fp")
$report.Add("file baru di base.assets021: " + $newNames.Count)
foreach ($n in $newNames) { $report.Add("  + $n [" + $kind[$n] + "]") }
$report | Set-Content -Path (Join-Path $OutputDir "repack_report.txt") -Encoding UTF8
Write-Host "`nREPACK SELESAI -> $OutputDir ($($written.Count) pack berubah, $($newNames.Count) file baru)" -ForegroundColor Green
