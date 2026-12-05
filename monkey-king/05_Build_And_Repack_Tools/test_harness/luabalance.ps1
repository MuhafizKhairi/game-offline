param([string[]]$Files)
# Pemeriksa kasar keseimbangan blok Lua: (function + if + do) harus == end,
# repeat == until, kurung () {} [] seimbang. String & komentar dibuang dulu.
foreach ($f in $Files) {
    $src = [System.IO.File]::ReadAllText($f)
    # komentar panjang --[[ ]] / --[==[ ]==]
    $src = [regex]::Replace($src, '--\[(=*)\[[\s\S]*?\]\1\]', '')
    # string panjang [[ ]]
    $src = [regex]::Replace($src, '\[(=*)\[[\s\S]*?\]\1\]', '""')
    $out = New-Object System.Text.StringBuilder
    $i = 0; $n = $src.Length
    while ($i -lt $n) {
        $c = $src[$i]
        if ($c -eq '-' -and $i + 1 -lt $n -and $src[$i+1] -eq '-') {
            while ($i -lt $n -and $src[$i] -ne "`n") { $i++ }
            continue
        }
        if ($c -eq '"' -or $c -eq "'") {
            $q = $c; $i++
            while ($i -lt $n -and $src[$i] -ne $q) {
                if ($src[$i] -eq '\') { $i++ }
                if ($i -lt $n -and $src[$i] -eq "`n") { break }
                $i++
            }
            $i++
            [void]$out.Append('""')
            continue
        }
        [void]$out.Append($c); $i++
    }
    $code = $out.ToString()
    $count = { param($p) ([regex]::Matches($code, $p)).Count }
    $fn = & $count '\bfunction\b'
    $if = & $count '(?<![\w.])if\b'
    $do = & $count '\bdo\b'
    $end = & $count '\bend\b'
    $rep = & $count '\brepeat\b'
    $unt = & $count '\buntil\b'
    $po = & $count '\('; $pc = & $count '\)'
    $bo = & $count '\{'; $bc = & $count '\}'
    $so = & $count '\['; $sc = & $count '\]'
    $ok = (($fn + $if + $do) -eq $end) -and ($rep -eq $unt) -and ($po -eq $pc) -and ($bo -eq $bc) -and ($so -eq $sc)
    $tag = if ($ok) { 'OK ' } else { 'ERR' }
    "{0} {1}  fn={2} if={3} do={4} end={5} ()={6}/{7} {{}}={8}/{9} []={10}/{11}" -f $tag, (Split-Path $f -Leaf), $fn, $if, $do, $end, $po, $pc, $bo, $bc, $so, $sc
}
