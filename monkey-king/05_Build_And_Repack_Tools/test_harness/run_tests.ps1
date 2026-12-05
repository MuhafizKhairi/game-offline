# =============================================================================
# run_tests.ps1 - Uji patch offline di PC (tanpa HP)
#   1. luac -p  : cek sintaks semua .lua di 02_Offline_Client_Patches
#   2. harness  : jalankan alur Login/Create/Flush/ChangeName/Clone (test_batch*.lua)
#   3. proto    : validasi semua pesan S2C yang dihasilkan terhadap cs.proto
# Pemakaian:  powershell -ExecutionPolicy Bypass -File run_tests.ps1
# Catatan: Lua 5.5 lebih longgar dari Lua 5.1/LuaJIT di game -> hindari sintaks 5.2+
#          (//, goto, <const>, operator bitwise). BaseData asli butuh ffi -> di-stub di env.lua.
# =============================================================================
param(
    [string]$LuaDir = "C:\Lua\lua-5.5.0_Win64_bin"
)
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$patch = Resolve-Path (Join-Path $here "..\..\02_Offline_Client_Patches")
$lua = Join-Path $LuaDir "lua55.exe"
$luac = Join-Path $LuaDir "luac55.exe"
$fail = 0

Write-Host "== 1. Cek sintaks (luac -p)"
Get-ChildItem $patch -Recurse -Filter *.lua | ForEach-Object {
    $out = & $luac -p $_.FullName 2>&1 | Out-String
    if ($out.Trim()) { Write-Host "  ERR $($_.FullName)`n      $($out.Trim())"; $fail++ }
}
if ($fail -eq 0) { Write-Host "  OK semua file" }

$writable = Join-Path $env:TEMP "mk_offline_harness_writable"
foreach ($test in Get-ChildItem $here -Filter "test_*.lua") {
    Write-Host "== 2. Harness $($test.Name)"
    if (Test-Path $writable) { Remove-Item -Recurse -Force $writable }
    New-Item -ItemType Directory $writable | Out-Null
    $env:HARNESS_WRITABLE = "$writable/"
    Push-Location $here
    try {
        & $lua $test.Name 2>&1 | Where-Object { $_ -match "FAIL|HASIL|attempt|traceback|error" } | ForEach-Object { Write-Host "  $_" }
        if ($LASTEXITCODE -ne 0) { $fail++ }
    } finally { Pop-Location }

    Write-Host "== 3. Validasi proto ($($test.Name))"
    $json = Join-Path $writable "captured_s2c.json"
    if (Test-Path $json) {
        python -I (Join-Path $here "validate_proto.py") $json | ForEach-Object { Write-Host "  $_" }
        if ($LASTEXITCODE -ne 0) { $fail++ }
    } else { Write-Host "  (tidak ada captured_s2c.json)"; $fail++ }
}

Write-Host "== 4. Audit require (Batch 8 / Plan 24)"
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here "audit_requires.ps1") -PatchesDir $patch | ForEach-Object { Write-Host $_ }
if ($LASTEXITCODE -ne 0) { $fail++ }

if ($fail -eq 0) { Write-Host "`nSEMUA UJI LULUS" -ForegroundColor Green } else { Write-Host "`n$fail TAHAP GAGAL" -ForegroundColor Red; exit 1 }
