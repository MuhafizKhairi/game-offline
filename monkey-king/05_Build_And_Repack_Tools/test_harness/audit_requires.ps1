<#
.SYNOPSIS
    BATCH_8 / Plan 24 - audit keterhubungan require(...) seluruh patch offline.
    Setiap require("a.b.c") literal & setiap string modul "app.offline.*" (HANDLER_MODULES,
    EXTRA_INIT_MODULES, pcall(require, ...)) harus bisa di-resolve ke salah satu:
      1. 02_Offline_Client_Patches\a\b\c.lua          (patch kita, ikut repack)
      2. MonkeyKing_Project\02_Lua_Source_Code\a\b\c.lua (sumber asli 3.5.52)
      3. bit64/a/b/c.luac di build_manifest.tsv         (bytecode asli / hotpatch 3.5.70)
      4. modul native engine (cjson, pbc, ...)
    require dinamis (gabungan string) dilaporkan sebagai info.
#>
param(
    [string]$PatchesDir = "",
    [string]$OrigDir = "",
    [string]$Manifest = ""
)
$ErrorActionPreference = "Stop"
$mkRoot = Resolve-Path (Join-Path $PSScriptRoot "..\..\..")
if (-not $PatchesDir) { $PatchesDir = Resolve-Path (Join-Path $PSScriptRoot "..\..\02_Offline_Client_Patches") }
if (-not $OrigDir) { $OrigDir = Join-Path $mkRoot "MonkeyKing_Project\02_Lua_Source_Code" }
if (-not $Manifest) { $Manifest = Join-Path $mkRoot "MonkeyKing_Project\build_manifest.tsv" }
$PatchesDir = "$PatchesDir".TrimEnd('\')
$NATIVE = @("cjson", "pbc", "protobuf", "lfs", "socket", "ffi", "bit", "jit", "string", "table", "math", "io", "os", "debug", "coroutine", "package")

$bytecode = New-Object 'System.Collections.Generic.HashSet[string]'
if (Test-Path $Manifest) {
    foreach ($line in [IO.File]::ReadLines($Manifest)) {
        $cols = $line.Split("`t")
        if ($cols.Count -ge 7 -and $cols[6].StartsWith("bit64/") -and $cols[6].EndsWith(".luac")) { [void]$bytecode.Add($cols[6]) }
    }
}

function Resolve-Mod([string]$m) {
    if ($m.EndsWith('.')) {
        # prefiks dinamis: pcall(require, "app.config." .. name) -> foldernya harus ada
        $dir = $m.TrimEnd('.').Replace('.', '\')
        if ((Test-Path (Join-Path $PatchesDir $dir)) -or (Test-Path (Join-Path $OrigDir $dir))) { return "prefiks" }
        return $null
    }
    $rel = $m.Replace('.', '\')
    if (Test-Path (Join-Path $PatchesDir "$rel.lua")) { return "patch" }
    if (Test-Path (Join-Path $OrigDir "$rel.lua")) { return "asli" }
    if ($bytecode.Contains("bit64/" + $m.Replace('.', '/') + ".luac")) { return "bytecode" }
    if ($NATIVE -contains ($m.Split('.')[0])) { return "native" }
    return $null
}

$missing = 0; $total = 0; $dyn = 0; $warn = 0
$seen = @{}
foreach ($f in Get-ChildItem $PatchesDir -Recurse -Filter *.lua) {
    $rel = $f.FullName.Substring($PatchesDir.Length + 1)
    $src = [IO.File]::ReadAllText($f.FullName)
    # buang komentar baris agar require yang dikomentari tidak ikut
    $code = [regex]::Replace($src, '--\[(=*)\[[\s\S]*?\]\1\]', '')
    $code = [regex]::Replace($code, '--[^\r\n]*', '')
    $mods = New-Object System.Collections.Generic.List[string]
    foreach ($m in [regex]::Matches($code, 'require\s*\(?\s*["'']([\w\.]+)["'']')) { $mods.Add($m.Groups[1].Value) }
    foreach ($m in [regex]::Matches($code, 'pcall\s*\(\s*require\s*,\s*["'']([\w\.]+)["'']')) { $mods.Add($m.Groups[1].Value) }
    foreach ($m in [regex]::Matches($code, '["''](app\.offline\.[\w\.]+)["'']')) { $mods.Add($m.Groups[1].Value) }
    foreach ($m in [regex]::Matches($code, 'require\s*\(\s*[^"''\s\)][^\)]*\)')) { $dyn++ }
    $origFile = Join-Path $OrigDir $rel
    $origSrc = $(if (Test-Path $origFile) { [IO.File]::ReadAllText($origFile) } else { "" })
    foreach ($mod in ($mods | Select-Object -Unique)) {
        $total++
        $r = Resolve-Mod $mod
        if ($r) { $seen[$mod] = $r; continue }
        if ($origSrc -and $origSrc.Contains("require(`"$mod`")")) {
            # modul developer yang juga tidak ada di build rilis asli (dibungkus pcall / jalur debug)
            Write-Host "  info    $rel -> require(`"$mod`") tidak ada di rilis, sama persis dengan kode asli" -ForegroundColor DarkYellow
            $warn++
            continue
        }
        Write-Host "  HILANG  $rel -> require(`"$mod`")" -ForegroundColor Red; $missing++
    }
}
$byKind = $seen.Values | Group-Object | ForEach-Object { "$($_.Name)=$($_.Count)" }
Write-Host "  $total referensi modul, $($seen.Count) modul unik ($($byKind -join ', ')), $dyn require dinamis, $warn require developer bawaan asli (info)"
if ($missing -gt 0) { Write-Host "  $missing MODUL HILANG" -ForegroundColor Red; exit 1 }
Write-Host "  OK semua require ter-resolve"
