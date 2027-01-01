# Kliplab: leren van een woord dat jij verbetert bij het keuren ("het is Tadek, niet Tarek").
# Gebruikt door telefoon.ps1 (keuren op de pc en de telefoon) en maak-staand.ps1 (de volgende clips).
#
# Voorzichtig, want een verkeerde les maakt elke clip slechter:
#  - Het foute woord moet echt in deze clip verstaan zijn (map "gesproken", alleen op deze pc).
#  - Een naam (staat met een hoofdletter midden in een zin) geldt voortaan voor alle clips.
#  - Een gewoon woord ("huis, niet thuis") geldt alleen voor deze clip: elders kan het gewoon kloppen.
#  - Twee woorden die niet op elkaar lijken ("grappig, niet leuk") zijn geen verbetering, behalve als je "fout = goed" typt.
# Bewaard in woorden.txt (map met instellingen), per regel: clip (leeg = altijd), tab, fout, tab, goed.
# Vergist? Typ het andersom, dan vergeet Kliplab het weer.

function Woorden-Pad([string]$cfgMap) { return (Join-Path $cfgMap 'woorden.txt') }
function Woorden-Lees([string]$cfgMap) {
    $p = Woorden-Pad $cfgMap
    if (-not (Test-Path -LiteralPath $p)) { return }
    foreach ($r in [IO.File]::ReadAllLines($p, [Text.Encoding]::UTF8)) {
        $d = $r.Trim([char]0xFEFF) -split "`t"
        if ($d.Count -eq 3 -and $d[1].Trim() -and $d[2].Trim()) { [pscustomobject]@{ Clip = $d[0].Trim(); Fout = $d[1].Trim(); Goed = $d[2].Trim() } }
    }
}
function Woorden-Bewaar([string]$cfgMap, $regels) {
    $p = Woorden-Pad $cfgMap
    $r = @(@($regels) | Where-Object { $_ } | Select-Object -Last 500 | ForEach-Object { $_.Clip + "`t" + $_.Fout + "`t" + $_.Goed })
    [IO.File]::WriteAllLines(($p + '.nieuw'), [string[]]$r, (New-Object System.Text.UTF8Encoding($false)))
    Move-Item -LiteralPath ($p + '.nieuw') -Destination $p -Force
}
# Voor Ondertitel-Namen: "fout = goed", met komma's. Eerst wat bij deze clip hoort.
function Woorden-Lijst([string]$cfgMap, [string]$clip) {
    try {
        $a = @(Woorden-Lees $cfgMap)
        return ((@($a | Where-Object { $clip -and $_.Clip -eq $clip }) + @($a | Where-Object { -not $_.Clip }) | ForEach-Object { $_.Fout + ' = ' + $_.Goed }) -join ', ')
    } catch { return '' }
}
# Dezelfde woorden goed zetten in een tekst die blijft staan (de hooktekst bij "alleen aanpassen wat je typte").
function Woorden-InTekst([string]$tekst, $verbeter) {
    foreach ($v in @($verbeter)) {
        $f, $g = ([string]$v) -split '=', 2
        if (-not $f -or -not $g) { continue }
        $g = $g.Trim()
        $tekst = [regex]::Replace($tekst, '(?i)(?<![\p{L}\p{Nd}])' + [regex]::Escape($f.Trim()) + '(?![\p{L}\p{Nd}])', [Text.RegularExpressions.MatchEvaluator] { param($m) if ($m.Value.Length -gt 1 -and $m.Value -ceq $m.Value.ToUpper()) { $g.ToUpper() } else { $g } }.GetNewClosure())
    }
    return $tekst
}

# Wat wil de streamer verbeteren? Geeft Fout, Goed en Stellig ("fout = goed" laat geen twijfel).
function Woord-Paren([string]$tekst) {
    $w = '["\u201c\u2018'']?(?<{0}>[\p{{L}}\p{{Nd}}][\p{{L}}\p{{Nd}}''\u2019-]*(?: [\p{{L}}\p{{Nd}}][\p{{L}}\p{{Nd}}''\u2019-]*){{0,2}}?)["\u201d\u2019'']?'
    $f = $w -f 'f'; $g = $w -f 'g'
    $is = '(?:(?:het|dat|dit|er|hij|zij|ze|die|naam) (?:is|was|heet|moet|hoort)(?: (?:zijn|staan|te zijn|te staan))? )'
    $tekst = ($tekst -replace '\s+', ' ')
    foreach ($deel in ($tekst -split '[.;!?\r\n]+|, (?!(?:en |dus )?(?:niet|geen|maar|in plaats|ipv|i\.?p) ?)')) {
        $d = $deel.Trim(' ', ',')
        foreach ($p in @(
                @("^$f ?= ?$g$", $true),
                @("^(?:en |maar )?$is$g,? (?:en |dus )?(?:niet|geen) $f$", $false),
                @("^$g,? (?:en |dus )?niet $f$", $false),
                @("^(?:en |maar )?$is?(?:niet|geen) $f,? maar $g$", $false),
                @("^(?:en |maar )?$is?$g,? (?:in plaats van|ipv|i\.?p\.?v) $f$", $false),
                @("^(?:het woord |de naam )?$f (?:moet|hoort) (?:zijn $g|$g (?:zijn|worden|te zijn))$", $false))) {
            $m = [regex]::Match($d, $p[0], 'IgnoreCase')
            if ($m.Success -and $m.Groups['f'].Value -ne $m.Groups['g'].Value) {
                [pscustomobject]@{ Fout = $m.Groups['f'].Value; Goed = $m.Groups['g'].Value; Stellig = $p[1]; Deel = $deel }
                break
            }
        }
    }
}
# Staat het woord zo in de clip? $null = nee, anders of het een naam is (hoofdletter midden in een zin).
function Woord-InClip([string]$gesproken, [string]$fout) {
    $al = @([regex]::Matches($gesproken, '(?i)(?<![\p{L}\p{Nd}])' + [regex]::Escape($fout) + '(?![\p{L}\p{Nd}])'))
    if (-not $al.Count) { return $null }
    foreach ($m in $al) {
        $voor = $gesproken.Substring(0, $m.Index).TrimEnd()
        if (-not [char]::IsUpper($m.Value[0]) -or -not $voor -or '.!?'.Contains($voor.Substring($voor.Length - 1))) { continue }
        return $true
    }
    return $false
}
# Leert van een opmerking. Geeft Tekst (wat Kliplab ermee doet, '' = geen verbetering) en Rest (de opmerking zonder de verbetering).
function Woorden-Leer([string]$cfgMap, [string]$clip, $gesproken, [string]$opmerking) {
    $uit = [pscustomobject]@{ Tekst = ''; Rest = $opmerking }
    $paren = @(Woord-Paren $opmerking); if (-not $paren.Count) { return $uit }
    $regels = @(Woorden-Lees $cfgMap); $zeg = @(); $anders = $false
    foreach ($p in $paren) {
        $lijkt = (Woord-Verschil $p.Fout.ToLower() $p.Goed.ToLower() 20) -le [Math]::Max(1, [Math]::Floor([Math]::Max($p.Fout.Length, $p.Goed.Length) / 2))
        if (-not $p.Stellig -and (-not $lijkt -or @(Deel-Wensen $p.Goed).Count -or @(Deel-Wensen $p.Fout).Count)) { continue }
        # Andersom van wat hij eerder leerde: vergeten. Een geleerd woord nog beter schrijven: de les aanpassen.
        $eerder = @($regels | Where-Object { $_.Goed -eq $p.Fout -and (-not $_.Clip -or $_.Clip -eq $clip) })
        if ($eerder.Count) {
            $regels = @($regels | Where-Object { -not ($eerder -contains $_ -and $_.Fout -eq $p.Goed) })
            foreach ($e in @($eerder | Where-Object { $_.Fout -ne $p.Goed })) { $e.Goed = $p.Goed }
            $anders = $true; $zeg += ('"' + $p.Goed + '" in plaats van "' + $p.Fout + '"'); $uit.Rest = $uit.Rest.Replace($p.Deel, ' '); continue
        }
        $naam = $null; if ($gesproken) { $naam = Woord-InClip ([string]$gesproken) $p.Fout }
        if ($null -eq $naam) { continue }
        $goed = $p.Goed; if ($naam -and $goed -ceq $goed.ToLower()) { $goed = $goed.Substring(0, 1).ToUpper() + $goed.Substring(1) }
        $voor = $(if ($naam) { '' } else { $clip })
        $regels = @($regels | Where-Object { -not ($_.Fout -eq $p.Fout -and ($_.Clip -eq $voor -or $_.Clip -eq $clip)) }) + @([pscustomobject]@{ Clip = $voor; Fout = $p.Fout; Goed = $goed })
        $anders = $true; $uit.Rest = $uit.Rest.Replace($p.Deel, ' ')
        $zeg += ('"' + $goed + '" in plaats van "' + $p.Fout + '"' + $(if ($naam) { ', voortaan in alle clips' } else { ', alleen in deze clip' }))
    }
    if (-not $anders) { return $uit }
    Woorden-Bewaar $cfgMap $regels
    $uit.Rest = ($uit.Rest -replace '\s+', ' ').Trim(' ', ',', '.', ';', '!', '?')
    $uit.Tekst = $zeg -join '; '
    return $uit
}
