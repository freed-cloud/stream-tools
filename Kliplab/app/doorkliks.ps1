# Kliplab - welke clips brengen mensen naar je stream? (gebruikt door ClipPoster.ps1 en leren.ps1). Zonder Claude.
#
# Geen enkel platform vertelt dit per clip: een link in de tekst van een Reel, Short of TikTok is niet aanklikbaar, en
# Instagram geeft profielbezoeken en nieuwe volgers niet per Reel. Daarom meet Kliplab wat wel kan en schat het de rest:
#  1. Kliks op je kijklink. Dat is een eigen link per platform voor in je bio, die doorstuurt naar je Twitch-kanaal.
#  2. Nieuwe volgers op Twitch (het totaal; daar is geen extra toestemming voor nodig).
# Ongeveer een keer per dag kijkt Kliplab hoeveel er van beide bij kwam, en hoeveel weergaven elke clip er in die tijd bij
# kreeg (doorkliks.json). Komen er op dagen dat vooral gesprekken bekeken worden meer kliks dan op andere dagen, dan
# brengen gesprekken waarschijnlijk meer mensen naar je stream. Volgers die er tijdens je stream bij komen rekent Kliplab
# zoveel mogelijk aan de stream toe, niet aan de clips.
# Het blijft een schatting. Onder de grens hieronder zegt en doet Kliplab er niets mee.

$DoorKliksNodig = 20     # zoveel kliks en nieuwe volgers samen...
$DoorDagenNodig = 10     # ...over minstens zoveel metingen, voor Kliplab er iets van leert
$DoorBewaar = 120        # zoveel metingen bewaren (ongeveer 4 maanden)
$DoorVooraf = 12.0       # hoe zwaar "elke clip is even goed" meetelt: gewone verschillen zijn ongeveer 30%
$DoorMinUren = 18        # niet vaker meten dan dit
$DoorWacht = 3           # zoveel dagen wachten als Twitch, de server of een platform even geen cijfers geeft

function Door-Leeg { return [pscustomobject]@{ versie = 1; stand = $null; perioden = @() } }
function Door-Tijd($s) { return (Twitch-IsoTijd $s) }

# Hoeveel uur was je live tussen $van en $tot? $uitzendingen = data van GET /helix/videos (type archive).
function Door-LiveUren($uitzendingen, [datetime]$van, [datetime]$tot) {
    $uur = 0.0
    foreach ($v in @($uitzendingen)) {
        if (-not $v) { continue }
        $a = Twitch-IsoTijd $v.created_at; if (-not $a) { continue }
        $b = $a.AddSeconds((Twitch-DuurSec ([string]$v.duration)))
        if ($a -lt $van) { $a = $van }; if ($b -gt $tot) { $b = $tot }
        if ($b -gt $a) { $uur += ($b - $a).TotalHours }
    }
    return [math]::Round($uur, 2)
}

# Een nieuwe meting erbij. $rows = de cijfers per clip, $volgers = totaal op Twitch en $kliks = totaal per platform
# ($null = niet op te halen). Geeft $door terug, met een periode erbij als er een vorige stand was.
# Ontbreekt er iets dat er de vorige keer wel was, dan wacht Kliplab een paar dagen: anders horen kliks en weergaven niet
# meer bij dezelfde dagen.
function Door-Meet($door, $rows, $volgers, $kliks, $uitzendingen, [datetime]$nu) {
    if (-not $door) { $door = Door-Leeg }
    $nu = $nu.ToUniversalTime(); $s = $door.stand; $vorig = $null; if ($s) { $vorig = Door-Tijd $s.tijd }
    $rows = @(@($rows) | Where-Object { $_ -and [string]$_.Key })
    $som = @{ yt = 0; ig = 0 }; foreach ($r in $rows) { $som.yt += [int]$r.Views; $som.ig += [int]$r.IgViews }
    $oudSom = @{ yt = 0; ig = 0 }; $oud = @{}
    if ($vorig) { foreach ($p in $s.clips.PSObject.Properties) { $w = @([int]@($p.Value)[0], [int]@($p.Value)[1]); $oud[$p.Name] = $w; $oudSom.yt += $w[0]; $oudSom.ig += $w[1] } }
    if ($vorig) {
        $uren = ($nu - $vorig).TotalHours
        if ($uren -ge 0 -and $uren -lt $DoorMinUren) { return $door }
        $mist = ($null -eq $volgers -and $null -ne $s.volgers) -or ($null -eq $kliks -and $null -ne $s.kliks) -or ($som.yt -eq 0 -and $oudSom.yt -gt 0) -or ($som.ig -eq 0 -and $oudSom.ig -gt 0)
        if ($mist -and $uren -ge 0 -and $uren -lt 24 * $DoorWacht) { return $door }
        # De klok van de pc is teruggezet: opnieuw beginnen.
        if ($uren -lt 0) { $vorig = $null }
    }
    $clips = [ordered]@{}; foreach ($k in $oud.Keys) { $clips[$k] = $oud[$k] }
    $gy = [ordered]@{}; $gi = [ordered]@{}
    foreach ($r in $rows) {
        $k = [string]$r.Key; $y = [int]$r.Views; $i = [int]$r.IgViews
        if ($oud.ContainsKey($k)) {
            $w = $oud[$k]
            if ($y -gt $w[0]) { $gy[$k] = $y - $w[0] }; if ($i -gt $w[1]) { $gi[$k] = $i - $w[1] }
            $clips[$k] = @([math]::Max($y, $w[0]), [math]::Max($i, $w[1]))
        } else {
            # Nieuw in de lijst: alle weergaven tellen als hij na de vorige meting gepost is. Anders is dit zijn beginstand.
            if ($vorig -and [double]$r.Oud -ge 0 -and [double]$r.Oud * 24 -le ($nu - $vorig).TotalHours) { if ($y -gt 0) { $gy[$k] = $y }; if ($i -gt 0) { $gi[$k] = $i } }
            $clips[$k] = @($y, $i)
        }
    }
    $nieuw = @($door.perioden)
    if ($vorig) {
        $per = [ordered]@{ van = [string]$s.tijd; tot = $nu.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture); live = (Door-LiveUren $uitzendingen $vorig $nu) }
        if ($null -ne $volgers -and $null -ne $s.volgers) { $per['volgers'] = [math]::Max(0, [int]$volgers - [int]$s.volgers) }
        if ($null -ne $kliks -and $null -ne $s.kliks) {
            $kv = [ordered]@{}
            foreach ($p in $kliks.PSObject.Properties) { $w = 0; if ($s.kliks.PSObject.Properties[$p.Name]) { $w = [int]$s.kliks.($p.Name) }; $kv[$p.Name] = [math]::Max(0, [int]$p.Value - $w) }
            $per['kliks'] = [pscustomobject]$kv
        }
        # Gaf een platform de vorige keer nog niets (net gekoppeld), dan is niet bekend wanneer die weergaven erbij kwamen.
        if ($oudSom.yt -gt 0) { $per['yt'] = [pscustomobject]$gy }; if ($oudSom.ig -gt 0) { $per['ig'] = [pscustomobject]$gi }
        $nieuw = @(@($nieuw) + [pscustomobject]$per | Select-Object -Last $DoorBewaar)
    }
    return [pscustomobject]@{ versie = 1; perioden = $nieuw
        stand = [pscustomobject]@{ tijd = $nu.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
            volgers = $(if ($null -ne $volgers) { [int]$volgers } else { $null }); kliks = $kliks; clips = [pscustomobject]$clips } }
}

# ---------------------------------------------------------------- schatten
# De drie dingen die Kliplab telt, en welke weergaven daarbij horen.
$DoorSignalen = @(@{ Naam = 'instagram'; Ig = $true; Yt = $false }, @{ Naam = 'youtube'; Ig = $false; Yt = $true }, @{ Naam = 'volgers'; Ig = $true; Yt = $true })
function Door-Aantal($p, [string]$signaal) {
    if ($signaal -eq 'volgers') { if ($p.PSObject.Properties['volgers'] -and $null -ne $p.volgers) { return [int]$p.volgers } else { return -1 } }
    if ($p.PSObject.Properties['kliks'] -and $p.kliks) { if ($p.kliks.PSObject.Properties[$signaal]) { return [int]$p.kliks.$signaal } else { return 0 } }
    return -1
}
# Alle metingen als regels: wat telden we, hoeveel dagen, hoeveel uur live, en de weergaven per groep.
# $wie: sleutel van de clip -> groep. Wat nergens bij hoort komt in de laatste kolom.
function Door-Regels($door, $wie, [string[]]$groepen) {
    $nr = @{}; for ($i = 0; $i -lt $groepen.Count; $i++) { $nr[$groepen[$i]] = $i }
    $uit = New-Object System.Collections.Generic.List[object]
    foreach ($p in @($door.perioden)) {
        $van = Door-Tijd $p.van; $tot = Door-Tijd $p.tot; if (-not $van -or -not $tot) { continue }
        $kol = @{}
        foreach ($pl in 'ig', 'yt') {
            $x = New-Object double[] ($groepen.Count + 1)
            if ($p.PSObject.Properties[$pl] -and $p.$pl) { foreach ($c in $p.$pl.PSObject.Properties) { $g = [string]$wie[$c.Name]; $x[$(if ($g -and $nr.ContainsKey($g)) { $nr[$g] } else { $groepen.Count })] += [double]$c.Value } }
            $kol[$pl] = $x
        }
        foreach ($s in $DoorSignalen) {
            $n = Door-Aantal $p $s.Naam; if ($n -lt 0) { continue }
            if (($s.Ig -and -not $s.Yt -and -not $p.PSObject.Properties['ig']) -or ($s.Yt -and -not $s.Ig -and -not $p.PSObject.Properties['yt'])) { continue }
            $x = New-Object double[] ($groepen.Count + 1); for ($i = 0; $i -le $groepen.Count; $i++) { $x[$i] = $(if ($s.Ig) { $kol.ig[$i] } else { 0.0 }) + $(if ($s.Yt) { $kol.yt[$i] } else { 0.0 }) }
            $uit.Add([pscustomobject]@{ Signaal = $s.Naam; N = [double]$n; Dagen = [math]::Max(0.1, ($tot - $van).TotalDays); Live = $(if ($s.Naam -eq 'volgers') { [double]$p.live } else { 0.0 }); X = $x })
        }
    }
    return , $uit.ToArray()
}
# (Windows PowerShell 5.1 leest $m[$i, $k] in een aanroep als twee argumenten; daarom staan er extra haakjes omheen.)
# Inverse van een kleine matrix (Gauss-Jordan). $null = niet op te lossen.
function Door-Inverse($a, [int]$n) {
    $m = New-Object 'double[,]' $n, (2 * $n)
    for ($i = 0; $i -lt $n; $i++) { for ($j = 0; $j -lt $n; $j++) { $m[$i, $j] = $a[$i, $j] }; $m[$i, ($n + $i)] = 1.0 }
    for ($k = 0; $k -lt $n; $k++) {
        $b = $k; for ($i = $k + 1; $i -lt $n; $i++) { if ([math]::Abs(($m[$i, $k])) -gt [math]::Abs(($m[$b, $k]))) { $b = $i } }
        if ([math]::Abs(($m[$b, $k])) -lt 1e-12) { return $null }
        if ($b -ne $k) { for ($j = 0; $j -lt 2 * $n; $j++) { $t = $m[$k, $j]; $m[$k, $j] = $m[$b, $j]; $m[$b, $j] = $t } }
        $d = $m[$k, $k]; for ($j = 0; $j -lt 2 * $n; $j++) { $m[$k, $j] /= $d }
        for ($i = 0; $i -lt $n; $i++) { if ($i -eq $k) { continue }; $f = $m[$i, $k]; if ($f -ne 0) { for ($j = 0; $j -lt 2 * $n; $j++) { $m[$i, $j] -= $f * $m[$k, $j] } } }
    }
    $uit = New-Object 'double[,]' $n, $n
    for ($i = 0; $i -lt $n; $i++) { for ($j = 0; $j -lt $n; $j++) { $uit[$i, $j] = $m[$i, ($n + $j)] } }
    return , $uit
}
# Het model: verwacht aantal = per signaal (kans per weergave x som van weergaven x hoe goed die groep is) + gewoon per dag
# + per uur live. In stappen bijgesteld tot het past (EM voor Poisson-telling), met $DoorVooraf als rem.
# Geeft Goed (per groep, 1 = gemiddeld), Basis (per signaal: Kans, Dag, Live) en Cov (onzekerheid, op verhoudingsschaal).
function Door-Model($regels, [int]$aantal) {
    $sig = @($regels | ForEach-Object { $_.Signaal } | Sort-Object -Unique); $nS = $sig.Count; $nG = $aantal
    $nrS = @{}; for ($i = 0; $i -lt $nS; $i++) { $nrS[$sig[$i]] = $i }
    $nR = $regels.Count; $n = New-Object double[] $nR; $dag = New-Object double[] $nR; $live = New-Object double[] $nR; $si = New-Object int[] $nR; $xs = New-Object 'double[][]' $nR
    for ($i = 0; $i -lt $nR; $i++) { $n[$i] = $regels[$i].N; $dag[$i] = $regels[$i].Dagen; $live[$i] = $regels[$i].Live; $si[$i] = $nrS[$regels[$i].Signaal]; $xs[$i] = $regels[$i].X }
    $tn = New-Object double[] $nS; $tx = New-Object double[] $nS; $td = New-Object double[] $nS; $tl = New-Object double[] $nS
    for ($i = 0; $i -lt $nR; $i++) { $k = $si[$i]; $tn[$k] += $n[$i]; $td[$k] += $dag[$i]; $tl[$k] += $live[$i]; foreach ($v in $xs[$i]) { $tx[$k] += $v } }
    $goed = New-Object double[] $nG; for ($g = 0; $g -lt $nG; $g++) { $goed[$g] = 1.0 }
    $kans = New-Object double[] $nS; $bd = New-Object double[] $nS; $bl = New-Object double[] $nS
    for ($k = 0; $k -lt $nS; $k++) { $deel = $(if ($tl[$k] -gt 0) { 3.0 } else { 2.0 }); $t0 = $tn[$k] + 0.1
        $kans[$k] = $(if ($tx[$k] -gt 0) { $t0 / $deel / $tx[$k] } else { 0.0 }); $bd[$k] = $t0 / $deel / $td[$k]; $bl[$k] = $(if ($tl[$k] -gt 0) { $t0 / $deel / $tl[$k] } else { 0.0 }) }
    $mu = New-Object double[] $nR
    for ($ronde = 0; $ronde -lt 60; $ronde++) {
        $ag = New-Object double[] $nG; $eg = New-Object double[] $nG; $ak = New-Object double[] $nS; $ek = New-Object double[] $nS; $ad = New-Object double[] $nS; $al = New-Object double[] $nS
        for ($i = 0; $i -lt $nR; $i++) {
            $k = $si[$i]; $x = $xs[$i]; $q = $kans[$k]; $som = 0.0
            for ($g = 0; $g -lt $nG; $g++) { if ($x[$g] -gt 0) { $v = $x[$g]; $som += $goed[$g] * $v; $eg[$g] += $q * $v } }
            $ek[$k] += $som; $m = $q * $som + $bd[$k] * $dag[$i] + $bl[$k] * $live[$i]; if ($m -lt 1e-9) { $m = 1e-9 }; $mu[$i] = $m
            if ($n[$i] -gt 0) {
                $f = $n[$i] / $m
                for ($g = 0; $g -lt $nG; $g++) { if ($x[$g] -gt 0) { $ag[$g] += $f * $q * $goed[$g] * $x[$g] } }
                $ak[$k] += $f * $q * $som; $ad[$k] += $f * $bd[$k] * $dag[$i]; $al[$k] += $f * $bl[$k] * $live[$i]
            }
        }
        $ver = 0.0
        for ($g = 0; $g -lt $nG; $g++) { $nw = ($DoorVooraf + $ag[$g]) / ($DoorVooraf + $eg[$g]); $ver = [math]::Max($ver, [math]::Abs($nw - $goed[$g])); $goed[$g] = $nw }
        for ($k = 0; $k -lt $nS; $k++) { if ($ek[$k] -gt 0) { $kans[$k] = $ak[$k] / $ek[$k] }; $bd[$k] = $ad[$k] / $td[$k]; if ($tl[$k] -gt 0) { $bl[$k] = $al[$k] / $tl[$k] } }
        if ($ronde -gt 10 -and $ver -lt 0.002) { break }
    }
    # Hoeveel grilliger is het dan puur toeval? (Een raid, een link die gedeeld wordt.) Dan is alles onzekerder.
    $chi = 0.0; for ($i = 0; $i -lt $nR; $i++) { $chi += [math]::Min(25.0, ($n[$i] - $mu[$i]) * ($n[$i] - $mu[$i]) / [math]::Max(0.2, $mu[$i])) }
    $grillig = [math]::Max(1.0, $chi / [math]::Max(1, $nR - $nG - 2 * $nS))
    $dim = $nG + 3 * $nS; $inf = New-Object 'double[,]' $dim, $dim
    for ($g = 0; $g -lt $nG; $g++) { $inf[$g, $g] = $DoorVooraf }; for ($j = $nG; $j -lt $dim; $j++) { $inf[$j, $j] = 0.05 }
    for ($i = 0; $i -lt $nR; $i++) {
        $k = $si[$i]; $c = @(); $w = @(); $som = 0.0
        for ($g = 0; $g -lt $nG; $g++) { $v = $kans[$k] * $goed[$g] * $xs[$i][$g]; if ($v -gt 0) { $c += $v; $w += $g; $som += $v } }
        $c += $som; $w += $nG + $k; $c += $bd[$k] * $dag[$i]; $w += $nG + $nS + $k; $c += $bl[$k] * $live[$i]; $w += $nG + 2 * $nS + $k
        $f = 1.0 / ($grillig * $mu[$i])
        for ($a = 0; $a -lt $c.Count; $a++) { if ($c[$a] -le 0) { continue }; for ($b = 0; $b -lt $c.Count; $b++) { $inf[$w[$a], $w[$b]] += $f * $c[$a] * $c[$b] } }
    }
    $basis = @{}; for ($k = 0; $k -lt $nS; $k++) { $basis[$sig[$k]] = @{ Kans = $kans[$k]; Dag = $bd[$k]; Live = $bl[$k] } }
    return @{ Goed = $goed; Basis = $basis; Cov = (Door-Inverse $inf $dim) }
}
# Is er al genoeg geteld?
function Door-Genoeg($door) {
    if (-not $door) { return $false }
    $t = Door-Telling $door
    return ($t.metingen -ge $DoorDagenNodig -and ($t.kliks + $t.volgers) -ge $DoorKliksNodig)
}
function Door-Telling($door) {
    $t = [ordered]@{ metingen = 0; kliks = 0; volgers = 0; instagram = 0; youtube = 0; tiktok = 0; metLink = $false; metVolgers = $false }
    foreach ($p in @($door.perioden | Where-Object { $_ })) {
        $v = Door-Aantal $p 'volgers'; $k = [bool]($p.PSObject.Properties['kliks'] -and $p.kliks)
        if ($v -ge 0) { $t.volgers += $v; $t.metVolgers = $true }
        if ($k) { $t.metLink = $true; foreach ($x in $p.kliks.PSObject.Properties) { $t.kliks += [int]$x.Value; if ($t.Contains($x.Name)) { $t[$x.Name] += [int]$x.Value } } }
        if ($v -ge 0 -or $k) { $t.metingen++ }
    }
    return $t
}
# Hoeveel beter of slechter brengt elke groep mensen naar je stream, per weergave? groep -> @{ Gem; Fout } op
# verhoudingsschaal (0 = gemiddeld). $null = nog te weinig geteld.
function Door-Groepen($door, $wie, [string[]]$groepen) {
    if (-not (Door-Genoeg $door) -or @($groepen).Count -lt 2) { return $null }
    $regels = Door-Regels $door $wie $groepen; if (-not $regels.Count) { return $null }
    $m = Door-Model $regels ($groepen.Count + 1); if ($null -eq $m.Cov) { return $null }
    $nG = $groepen.Count; $gem = 0.0; for ($g = 0; $g -lt $nG; $g++) { $gem += [math]::Log($m.Goed[$g]) / $nG }
    $uit = [ordered]@{}; $cov = $m.Cov
    $alles = 0.0; for ($i = 0; $i -lt $nG; $i++) { for ($j = 0; $j -lt $nG; $j++) { $alles += $cov[$i, $j] / ($nG * $nG) } }
    for ($g = 0; $g -lt $nG; $g++) {
        $rij = 0.0; for ($j = 0; $j -lt $nG; $j++) { $rij += $cov[$g, $j] / $nG }
        $uit[$groepen[$g]] = @{ Gem = ([math]::Log($m.Goed[$g]) - $gem); Fout = [math]::Sqrt([math]::Max(1e-6, ($cov[$g, $g] - 2 * $rij + $alles))) }
    }
    return $uit
}
# Per clip: hoeveel kliks en volgers kwamen er naar schatting door deze clip? Verdeeld naar hoeveel weergaven elke clip er
# in die dagen bij kreeg; wat ook zonder clips komt (per dag, en tijdens je stream) gaat er eerst af.
function Door-PerClip($door) {
    $uit = @{}; if (-not (Door-Genoeg $door)) { return $uit }
    $regels = Door-Regels $door @{} @('x'); $basis = (Door-Model $regels 2).Basis
    foreach ($p in @($door.perioden)) {
        $van = Door-Tijd $p.van; $tot = Door-Tijd $p.tot; if (-not $van -or -not $tot) { continue }; $dagen = [math]::Max(0.1, ($tot - $van).TotalDays)
        foreach ($s in $DoorSignalen) {
            $n = Door-Aantal $p $s.Naam; if ($n -le 0 -or -not $basis.ContainsKey($s.Naam)) { continue }
            $b = $basis[$s.Naam]; $x = @{}; $som = 0.0
            foreach ($pl in $(if ($s.Ig -and $s.Yt) { @('ig', 'yt') } elseif ($s.Ig) { @('ig') } else { @('yt') })) { if ($p.PSObject.Properties[$pl] -and $p.$pl) { foreach ($c in $p.$pl.PSObject.Properties) { $x[$c.Name] = [double]$x[$c.Name] + [double]$c.Value; $som += [double]$c.Value } } }
            $mu = $b.Kans * $som + $b.Dag * $dagen + $(if ($s.Naam -eq 'volgers') { $b.Live * [double]$p.live } else { 0.0 }); if ($mu -le 0) { continue }
            foreach ($k in @($x.Keys)) { $uit[$k] = [double]$uit[$k] + $n * $b.Kans * $x[$k] / $mu }
        }
    }
    return $uit
}
# Wat er in geleerd.json komt en wat je te lezen krijgt.
function Door-Verslag($door, $rows) {
    $t = Door-Telling $(if ($door) { $door } else { Door-Leeg }); $r = @(); $beste = @()
    if (-not $t.metVolgers -and -not $t.metLink) {
        $r += 'Mensen naar je stream: Kliplab kan dit nog niet meten. Koppel Twitch (Instellingen > Koppelingen > Twitch-clips) en zet de kijklink die daar staat in je bio.'
    } else {
        $wat = @(); if ($t.metLink) { $wat += ('{0} kliks op je kijklink' -f $t.kliks) }; if ($t.metVolgers) { $wat += ('{0} nieuwe volgers op Twitch' -f $t.volgers) }
        $r += ('Mensen naar je stream: {0} in {1} {2}.' -f ($wat -join ' en '), $t.metingen, $(if ($t.metingen -eq 1) { 'meting' } else { 'metingen' }))
        if ($t.metLink -and $t.kliks) { $r += ('Kliks per platform: Instagram {0}, YouTube {1}, TikTok {2}.' -f $t.instagram, $t.youtube, $t.tiktok) }
        if (-not $t.kliks) { $r += 'Nog geen kliks op je kijklink. Staat hij in je bio? Je vindt hem bij Instellingen > Koppelingen > Twitch-clips.' }
        if (-not (Door-Genoeg $door)) { $r += ('Nog te weinig om er clips op te kiezen: nodig zijn {0} kliks en volgers samen, over minstens {1} metingen (een per dag).' -f $DoorKliksNodig, $DoorDagenNodig) }
        else {
            $naam = @{}; foreach ($x in @($rows)) { if ($x -and [string]$x.Key) { $naam[[string]$x.Key] = [string]$x.Titel } }
            $pc = Door-PerClip $door
            $beste = @($pc.GetEnumerator() | Where-Object { $naam[$_.Key] -and $_.Value -ge 0.5 } | Sort-Object Value -Descending | Select-Object -First 3 | ForEach-Object { [ordered]@{ titel = $naam[$_.Key]; mensen = [math]::Round($_.Value, 1) } })
            if ($beste.Count) { $r += ('Deze clips brachten naar schatting de meeste mensen: ' + (@($beste | ForEach-Object { '"' + $_.titel + '" (ongeveer ' + [math]::Max(1, [int][math]::Round($_.mensen)) + ')' }) -join ', ') + '.') }
            $r += 'Kliplab weegt dit nu mee bij het kiezen van momenten.'
        }
    }
    return [ordered]@{ metingen = $t.metingen; kliks = $t.kliks; volgers = $t.volgers; genoeg = [bool](Door-Genoeg $door); clips = $beste; regels = $r }
}
