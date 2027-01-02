# Kliplab - slimmer leren (gebruikt door ClipPoster.ps1, maak-staand.ps1 en clip-hulp.ps1). Zonder Claude.
#
# Wat hier gebeurt:
#  1. Begin meten: hoeveel mensen kijken na de eerste 3 seconden nog? Instagram geeft dat per Reel (reels_skip_rate).
#     YouTube geeft een kijklijn door de hele video; anders telt "verder gekeken dan het begin" (engagedViews).
#     TikTok geeft apps geen kijktijd, dus daar leert Kliplab niets van.
#  2. Leren met weinig cijfers: Kliplab rekent uit hoe groot de kans is dat een soort de beste is, en gebruikt die kans
#     om te kiezen. Met weinig clips blijft alles ongeveer even vaak voorkomen; met meer clips schuift het vanzelf op.
#     Een uitschieter kan dus niet in zijn eentje bepalen wat Kliplab maakt.
#  3. Per clip en over alles: waar gaat het mis? Het begin, het verhaal of het bereik.
#  4. Wie kijkt er: leeftijd, geslacht en land, zodra YouTube en Instagram dat geven.
#  5. Lange en korte clips eerlijk vergelijken: een lange clip wordt vanzelf voor een kleiner deel bekeken. Kliplab meet hoeveel
#     dat bij jou scheelt en rekent het eruit, zodat een stijl met vaak lange clips niet vanzelf slechter lijkt.
# Welke clips mensen naar je stream brengen staat in doorkliks.ps1.
# Elke pc (en elk kanaal) leert van de eigen clips. Een nieuwe gebruiker begint neutraal.

# De drie openingen (zie viraal.py --opening en maak-staand.ps1).
$OpeningNamen = [ordered]@{ hoogtepunt = 'eerst een stukje hoogtepunt'; direct = 'direct in de actie'; gezicht = 'je gezicht groot in beeld' }
$LeerSoorten = @('lachen of gillen', 'dood met reactie', 'praten met anderen', 'druk gesprek met elkaar')
$SignaalNamen = [ordered]@{ lach = 'hard gelachen of gegild wordt'; piek = 'een groot hoogtepunt zit'; spraak = 'veel gepraat wordt'; roep = 'iets geroepen wordt ("nee!", "wat?!")' }
$LeerVooraf = 3.0          # zo zwaar (in clips) telt "geen verschil" mee, tot er cijfers zijn
$LeerZeker = 0.9            # zo zeker moet een winnaar zijn voor Kliplab er de meeste clips naar maakt (hooktekst, zoom, stijl, opmaak)
$LeerProef = 0.30          # dit deel van de clips blijft gelijk verdeeld, zodat er altijd iets te vergelijken is
$BeginNodig = 5            # zoveel gemeten clips voor een oordeel over een losse clip

# ---------------------------------------------------------------- rekenen
function Leer-Mediaan($x) {
    $s = @(@($x) | Where-Object { $null -ne $_ } | ForEach-Object { [double]$_ } | Sort-Object)
    if (-not $s.Count) { return 0.0 }
    $h = [int][math]::Floor($s.Count / 2)
    if ($s.Count % 2) { return $s[$h] }
    return ($s[$h - 1] + $s[$h]) / 2
}
# Kans dat een normaal verdeeld getal onder $z blijft (benadering van Abramowitz en Stegun 7.1.26).
function Leer-Phi([double]$z) {
    $x = [math]::Abs($z) / [math]::Sqrt(2); $t = 1 / (1 + 0.3275911 * $x)
    $e = 1 - ((((1.061405429 * $t - 1.453152027) * $t + 1.421413741) * $t - 0.284496736) * $t + 0.254829592) * $t * [math]::Exp(-$x * $x)
    if ($z -ge 0) { return 0.5 * (1 + $e) } else { return 0.5 * (1 - $e) }
}
# Hoe groot is per groep de kans dat die de beste is? $stand: naam -> @{ Gem; Fout }.
function Leer-Kansen($stand) {
    $namen = @($stand.Keys); $uit = [ordered]@{}
    if (-not $namen.Count) { return $uit }
    if ($namen.Count -eq 1) { $uit[$namen[0]] = 1.0; return $uit }
    $lo = (@($namen | ForEach-Object { $stand[$_].Gem - 5 * $stand[$_].Fout }) | Measure-Object -Minimum).Minimum
    $hi = (@($namen | ForEach-Object { $stand[$_].Gem + 5 * $stand[$_].Fout }) | Measure-Object -Maximum).Maximum
    $n = 200; $stap = ($hi - $lo) / $n; $ruw = @{}; $som = 0.0
    foreach ($a in $namen) { $ruw[$a] = 0.0 }
    for ($i = 0; $i -lt $n; $i++) {
        $x = $lo + ($i + 0.5) * $stap; $phi = @{}
        foreach ($a in $namen) { $phi[$a] = Leer-Phi (($x - $stand[$a].Gem) / $stand[$a].Fout) }
        foreach ($a in $namen) {
            $z = ($x - $stand[$a].Gem) / $stand[$a].Fout; $p = [math]::Exp(-0.5 * $z * $z) / $stand[$a].Fout
            foreach ($b in $namen) { if ($b -ne $a) { $p *= $phi[$b] } }
            $ruw[$a] += $p
        }
    }
    foreach ($a in $namen) { $som += $ruw[$a] }
    foreach ($a in $namen) { $uit[$a] = $(if ($som -gt 0) { $ruw[$a] / $som } else { 1.0 / $namen.Count }) }
    return $uit
}
# $metingen: @{ Groep; Bron; Waarde; Views }. Elke waarde telt als verschil met de middelste clip van dezelfde bron, dus
# Instagram en YouTube zijn eerlijk te vergelijken. Een clip met weinig weergaven telt minder zwaar.
# $opties: alle groepen die mogelijk zijn (ook zonder cijfers). $spreiding: gewone spreiding als er nog te weinig is.
# -Lengte: haal eruit wat alleen door de lengte van de clip komt (veld Duur in elke meting, zie Leer-ZonderLengte).
# $door: wat er per groep bekend is over doorkliks (Door-Groepen in doorkliks.ps1): groep -> @{ Gem; Fout }, op dezelfde
# verhoudingsschaal als de weergaven. Weergaven keer doorkliks per weergave = hoeveel mensen een clip naar je stream brengt.
function Leer-Groepen($metingen, [string[]]$opties, [double]$spreiding, [switch]$Lengte, $door = $null) {
    $alle = @(@($metingen) | Where-Object { $_ })
    $lijn = $null; if ($Lengte) { $lijn = Leer-ZonderLengte $alle $spreiding; $alle = @($lijn.Metingen) }
    $mid = @{}
    foreach ($b in @($alle | Group-Object { [string]$_.Bron })) { $mid[[string]$b.Name] = Leer-Mediaan @($b.Group | ForEach-Object { $_.Waarde }) }
    # Hoogstens 3 keer de gewone spreiding: zo weegt een uitschieter mee, maar niet voor alles.
    $rij = @($alle | Where-Object { $opties -contains [string]$_.Groep } | ForEach-Object {
        $v = [double]$_.Waarde - $mid[[string]$_.Bron]
        [pscustomobject]@{ Groep = [string]$_.Groep; V = [math]::Max(-3 * $spreiding, [math]::Min(3 * $spreiding, $v)); W = [double]$_.Views / ([double]$_.Views + 50.0); Clip = [string]$_.Clip; Scheef = $(if ($lijn) { [double]$_.Scheef } else { 0.0 }); Bron = [string]$_.Bron }
    })
    $per = @{}; $som2 = 0.0; $w2 = 0.0; $vrij = 0
    foreach ($o in $opties) {
        $g = @($rij | Where-Object { $_.Groep -eq $o }); $w = 0.0; $wv = 0.0
        foreach ($x in $g) { $w += $x.W; $wv += $x.W * $x.V }
        $ruw = $(if ($w -gt 0) { $wv / $w } else { 0.0 })
        foreach ($x in $g) { $som2 += $x.W * ($x.V - $ruw) * ($x.V - $ruw); $w2 += $x.W }
        if ($g.Count) { $vrij += $g.Count - 1 }
        # Hoe ver ligt deze groep in lengte van de rest af? Hoe verder, hoe meer het oordeel leunt op de correctie.
        $sf = 0.0
        if ($lijn -and $w -gt 0) { foreach ($b in @($g | Group-Object Bron)) { $s = 0.0; foreach ($x in $b.Group) { $s += $x.W * $x.Scheef }; $sf += $s * $s * [double]$lijn.Fout2[[string]$b.Name] }; $sf = $sf / ($w * $w) }
        $per[$o] = @{ Scheef2 = $sf; N = @($g | ForEach-Object { $_.Clip } | Sort-Object -Unique).Count; W = $w; Wv = $wv; Ruw = $ruw }
    }
    # Spreiding binnen de groepen, met de gewone spreiding erbij zolang er weinig clips zijn.
    $var = ($som2 + 6 * $spreiding * $spreiding) / ($w2 + 6)
    $stand = [ordered]@{}; $groepen = [ordered]@{}
    foreach ($o in $opties) {
        $n = $per[$o].W + $LeerVooraf
        # (Keer 2: klopt de lijn niet, dan valt de ene groep te hoog en de andere te laag uit.)
        $krimp = $per[$o].W / $n
        $stand[$o] = @{ Gem = $per[$o].Wv / $n; Fout = [math]::Sqrt($var / $n + 2 * $krimp * $krimp * $per[$o].Scheef2) }
        if ($door -and $door.Contains($o)) { $stand[$o].Gem += [double]$door[$o].Gem; $stand[$o].Fout = [math]::Sqrt($stand[$o].Fout * $stand[$o].Fout + [double]$door[$o].Fout * [double]$door[$o].Fout) }
        $groepen[$o] = [ordered]@{ clips = $per[$o].N; verschil = [math]::Round($stand[$o].Gem, 3); ruw = [math]::Round($per[$o].Ruw, 3) }
    }
    $p = Leer-Kansen $stand; $kansen = [ordered]@{}
    foreach ($o in $opties) { $kansen[$o] = [math]::Round($LeerProef / $opties.Count + (1 - $LeerProef) * $p[$o], 3) }
    $beste = @($opties | Sort-Object { - $p[$_] })[0]; $zeker = 'niets'
    $met = @($opties | Where-Object { $per[$_].N -ge 4 })
    if ($met.Count -ge 2 -and $met -contains $beste) {
        if ($p[$beste] -ge 0.95 -and $per[$beste].N -ge 8) { $zeker = 'duidelijk' } elseif ($p[$beste] -ge 0.75) { $zeker = 'aanwijzing' }
    }
    return [ordered]@{ zeker = $zeker; beste = $(if ($zeker -ne 'niets') { $beste } else { '' }); kans = [math]::Round($p[$beste], 2); kansen = $kansen; groepen = $groepen; metingen = $rij.Count }
}
# Haalt het effect van de lengte uit de metingen. Per bron een lijn door de waarde tegen de lengte (op verhoudingsschaal),
# gemeten BINNEN de groepen: korte en lange clips van dezelfde stijl naast elkaar. Zo blijft een echt verschil tussen de
# stijlen staan, ook als de ene stijl vaak langer is. Maakt een stijl alleen lange en de andere alleen korte clips, dan is
# niet te zeggen waar het aan ligt: Fout2 wordt groot en Kliplab noemt geen winnaar.
# Een clip zonder bekende lengte telt als een gemiddelde. Geeft Metingen (met Scheef = verschil in lengte met de
# middelste clip) en per bron Fout2 (onzekerheid van de lijn) en Helling.
function Leer-ZonderLengte($metingen, [double]$spreiding) {
    $uit = @(); $fout2 = @{}; $hel = @{}; $vrijheid = 0.4 * 0.4
    foreach ($b in @(@($metingen) | Group-Object { [string]$_.Bron })) {
        $lg = @($b.Group | Where-Object { [double]$_.Duur -gt 0 } | ForEach-Object { [math]::Log([double]$_.Duur) })
        $mid = Leer-Mediaan $lg
        $rij = @(foreach ($m in $b.Group) { $k = $m.Clone(); $k['Scheef'] = $(if ([double]$m.Duur -gt 0) { [math]::Log([double]$m.Duur) - $mid } else { 0.0 }); $k })
        $sxx = 0.0; $sxy = 0.0; $delen = @(); $vrij = 0
        foreach ($g in @($rij | Group-Object { [string]$_.Groep })) {
            $n = $g.Count; if ($n -lt 2) { continue }
            # Het midden is de middelste clip, en hoogstens 3 keer de gewone spreiding: een uitschieter bepaalt de lijn niet.
            $mx = ($g.Group | ForEach-Object { $_.Scheef } | Measure-Object -Average).Average; $my = Leer-Mediaan @($g.Group | ForEach-Object { $_.Waarde })
            $punt = @(foreach ($m in $g.Group) { , @(($m.Scheef - $mx), [math]::Max(-3 * $spreiding, [math]::Min(3 * $spreiding, ([double]$m.Waarde - $my)))) })
            foreach ($p in $punt) { $sxx += $p[0] * $p[0]; $sxy += $p[0] * $p[1] }
            $delen += , $punt; $vrij += $n - 1
        }
        # Met weinig verschil in lengte binnen de groepen valt er weinig te meten. Daarom telt mee wat vooraf te verwachten is
        # (Vooraf in de meting, anders "lengte maakt niets uit"), met een ruime marge.
        $h0 = [double]$rij[0].Vooraf; $h = $h0 + ($sxy - $h0 * $sxx) / ($sxx + $spreiding * $spreiding / $vrijheid); $rest = 0.0
        foreach ($punt in $delen) { foreach ($p in $punt) { $e = $p[1] - $h * $p[0]; $rest += $e * $e } }
        $var = ($rest + 6 * $spreiding * $spreiding) / ([math]::Max(0, $vrij - 1) + 6)
        $fout2[[string]$b.Name] = $var / ($sxx + $var / $vrijheid); $hel[[string]$b.Name] = $h
        foreach ($k in $rij) { $k['Waarde'] = [double]$k.Waarde - $h * $k.Scheef; $uit += $k }
    }
    return @{ Metingen = $uit; Fout2 = $fout2; Helling = $hel }
}
# Kies een groep met de geleerde kansen. $getal: vast getal per clip, zodat dezelfde clip steeds hetzelfde krijgt.
# $smaak: wat je bij het keuren het vaakst goedkeurt telt anderhalf keer zo zwaar.
function Leer-Kies($kansen, [string[]]$opties, [int]$getal, [string]$smaak = '') {
    $w = @(foreach ($o in $opties) {
        $k = 1.0 / $opties.Count
        if ($kansen -and $kansen.PSObject.Properties[$o]) { $k = [math]::Max(0.0, [double]$kansen.$o) }
        if ($o -eq $smaak) { $k *= 1.5 }
        $k
    })
    $som = ($w | Measure-Object -Sum).Sum
    if ($som -le 0) { return $opties[$getal % $opties.Count] }
    # Goed verspreid over 0 tot 1, ook als de getallen van opeenvolgende clips dicht bij elkaar liggen.
    $x = (([double]$getal * 0.6180339887498949) % 1.0) * $som; $tot = 0.0
    for ($i = 0; $i -lt $opties.Count; $i++) { $tot += $w[$i]; if ($x -lt $tot) { return $opties[$i] } }
    return $opties[$opties.Count - 1]
}

# ---------------------------------------------------------------- kijklijn van YouTube
# $lijn: @(deel van de video 0-1, hoeveel er toen nog keken), oplopend. Geeft hoeveel procent er na 3 seconden nog is,
# hoeveel er aan het eind nog is, en waar na het begin de meeste kijkers weggaan. $null = niet te zeggen.
function Leer-Kijklijn($lijn, [double]$duur) {
    $p = @(@($lijn) | Where-Object { @($_).Count -ge 2 } | Sort-Object { [double]$_[0] })
    if ($p.Count -lt 10 -or $duur -lt 5) { return $null }
    $begin = [double]$p[0][1]; if ($begin -le 0) { return $null }
    $op = { param([double]$sec) $doel = $sec / $duur; $w = $p[0]; foreach ($x in $p) { if ([math]::Abs([double]$x[0] - $doel) -lt [math]::Abs([double]$w[0] - $doel)) { $w = $x } }; [math]::Max(0.0, [math]::Min(1.0, [double]$w[1] / $begin)) }
    $stap = [math]::Max(1.0, $duur / 20); $weg = 0.0; $sec = -1.0
    for ($s = 3.0; $s + $stap -le $duur - 1.5; $s += $stap) {
        $d = (& $op $s) - (& $op ($s + $stap)); if ($d -gt $weg) { $weg = $d; $sec = $s }
    }
    return [pscustomobject]@{ Na3 = [math]::Round(100 * (& $op 3.0), 1); Eind = [math]::Round(100 * (& $op ($duur - 1)), 1); AfhaakSec = $(if ($weg -ge 0.03) { [math]::Round($sec) } else { -1 }); AfhaakDeel = [math]::Round(100 * $weg, 1) }
}

# ---------------------------------------------------------------- cijfers van de clips omzetten in metingen
function Leer-Veld($r, [string]$naam, $anders) {
    if ($r -and $r.PSObject.Properties[$naam] -and $null -ne $r.$naam) { return $r.$naam }
    return $anders
}
# Begin: hoeveel procent keek verder dan het begin? Pas na 2 dagen (de cijfers lopen tot 48 uur achter) en 20 weergaven.
function Leer-Begin($r) {
    $uit = @(); $oud = [double](Leer-Veld $r 'Oud' -1)
    if ($oud -lt 2) { return , $uit }
    $weg = [double](Leer-Veld $r 'IgWeg' -1); $ig = [int](Leer-Veld $r 'IgViews' 0)
    if ($weg -ge 0 -and $ig -ge 20) { $uit += @{ Bron = 'Instagram'; Waarde = 100 - $weg; Views = $ig; Clip = [string](Leer-Veld $r 'Key' ''); Duur = [double](Leer-Veld $r 'Duur' 0) } }
    $yt = [int](Leer-Veld $r 'YtGezien' 0); $na3 = [double](Leer-Veld $r 'YtNa3' -1)
    if ($yt -ge 20) {
        if ($na3 -ge 0) { $uit += @{ Bron = 'YouTube'; Waarde = $na3; Views = $yt; Clip = [string](Leer-Veld $r 'Key' ''); Duur = [double](Leer-Veld $r 'Duur' 0) } }
        else { $uit += @{ Bron = 'YouTube-begin'; Waarde = [math]::Min(100.0, 100.0 * [int](Leer-Veld $r 'YtBleef' 0) / $yt); Views = $yt; Clip = [string](Leer-Veld $r 'Key' ''); Duur = [double](Leer-Veld $r 'Duur' 0) } }
    }
    return , $uit
}
# Bereik: weergaven op een verhoudingsschaal (0,69 = twee keer zoveel). Pas na 3 dagen.
function Leer-Bereik($r) {
    $uit = @()
    if ([double](Leer-Veld $r 'Oud' -1) -lt 3) { return , $uit }
    foreach ($p in @(@('Instagram', 'IgViews'), @('YouTube', 'Views'))) {
        $v = [int](Leer-Veld $r $p[1] 0)
        if ($v -gt 0) { $uit += @{ Bron = $p[0]; Waarde = [math]::Log($v); Views = 200; Clip = [string](Leer-Veld $r 'Key' ''); Duur = [double](Leer-Veld $r 'Duur' 0) } }
    }
    return , $uit
}
# Hoeveel bleef er hangen? Per platform apart, op een verhoudingsschaal: Instagram geeft het bekeken deel van de clip
# (kijktijd gedeeld door lengte), YouTube hoeveel mensen verder keken dan het begin. Alleen samen met -Lengte eerlijk.
function Leer-Vast($r) {
    $uit = @(); $key = [string](Leer-Veld $r 'Key' ''); if (-not $key) { $key = [guid]::NewGuid().ToString() }; $duur = [double](Leer-Veld $r 'Duur' 0)
    $ig = [int](Leer-Veld $r 'IgViews' 0); $kijk = [double](Leer-Veld $r 'IgKijk' 0); $yt = [int](Leer-Veld $r 'YtGezien' 0); $an = [int](Leer-Veld $r 'AnViews' 0)
    $ln = { param([double]$deel) [math]::Log([math]::Max(0.02, [math]::Min(3.0, $deel))) }     # boven 1: nog een keer gekeken
    # Vooraf: twee keer zo lang geeft iets tussen "evenveel procent" (0) en "evenveel seconden" (-1) in.
    if ($ig -gt 0 -and $kijk -gt 0 -and $duur -gt 0) { $uit += @{ Bron = 'Instagram'; Waarde = (& $ln ($kijk / $duur)); Views = $ig; Clip = $key; Duur = $duur; Vooraf = -0.5 } }
    if ($yt -gt 0) { $uit += @{ Bron = 'YouTube'; Waarde = (& $ln ([int](Leer-Veld $r 'YtBleef' 0) / $yt)); Views = $yt; Clip = $key; Duur = $duur } }
    if (-not $uit.Count -and $an -gt 0) { $uit += @{ Bron = 'samen'; Waarde = (& $ln ([int](Leer-Veld $r 'Engaged' 0) / $an)); Views = $an; Clip = $key; Duur = $duur } }
    return , $uit
}
function Leer-Metingen($rows, [string]$veld, [scriptblock]$maat) {
    $uit = @()
    foreach ($r in @($rows)) {
        if (-not $r) { continue }
        foreach ($m in (& $maat $r)) { $m['Groep'] = [string](Leer-Veld $r $veld ''); $uit += $m }
    }
    return , $uit
}
# Doorkliks per groep van $veld, of $null als er nog te weinig gemeten is.
function Leer-Door($door, $rows, [string]$veld, [string[]]$opties) {
    if (-not $door) { return $null }
    $wie = @{}; foreach ($r in @($rows)) { $k = [string](Leer-Veld $r 'Key' ''); if ($k) { $wie[$k] = [string](Leer-Veld $r $veld '') } }
    return (Door-Groepen $door $wie $opties)
}
# Welke groep brengt de meeste mensen naar je stream (weergaven keer doorkliks per weergave, zonder het effect van de
# lengte)? $null zolang dat geen winnaar aanwijst.
function Leer-Doel($rows, [string]$veld, [string[]]$opties, $door) {
    if (-not $door) { return $null }
    # Alleen wat al te vergelijken is. Wat nog nooit gemaakt is houdt zijn vaste deel van de proefclips.
    $m = Leer-Metingen $rows $veld { param($r) Leer-Bereik $r }
    $met = @($opties | Where-Object { $o = $_; @($m | Where-Object { $_.Groep -eq $o }).Count }); if ($met.Count -lt 2) { return $null }
    $d = Leer-Door $door $rows $veld $met; if (-not $d) { return $null }
    $l = Leer-Groepen $m $met 0.7 -Lengte -door $d
    if ($l.zeker -eq 'niets' -or $l.kans -lt $LeerZeker) { return $null }
    $vast = $LeerProef / $opties.Count; $over = 1 - $vast * ($opties.Count - $met.Count); $kansen = [ordered]@{}; $groepen = [ordered]@{}
    foreach ($o in $opties) {
        if ($met -contains $o) { $kansen[$o] = [math]::Round($over * $l.kansen[$o], 3); $groepen[$o] = $l.groepen[$o] }
        else { $kansen[$o] = [math]::Round($vast, 3); $groepen[$o] = [ordered]@{ clips = 0; verschil = 0.0; ruw = 0.0 } }
    }
    $l['kansen'] = $kansen; $l['groepen'] = $groepen
    return $l
}
# Alles wat het maken van clips gebruikt: opening en hooktekst (op het begin), soort moment en signalen (op bereik).
# $door = de metingen uit doorkliks.json (doorkliks.ps1). Zijn er genoeg doorkliks gemeten, dan telt bij momenten en signalen niet
# alleen hoe vaak een clip bekeken is, maar hoeveel mensen hij naar je stream brengt. Opening en hooktekst volgen de
# doorkliks pas als die zelf een winnaar aanwijzen; tot dan telt wie er na 3 seconden nog kijkt.
function Leer-Alles($rows, $door = $null) {
    $rows = @(@($rows) | Where-Object { $_ })
    $begin = { param($r) Leer-Begin $r }; $bereik = { param($r) Leer-Bereik $r }
    $doorMoment = Leer-Door $door $rows 'Soort' $LeerSoorten
    $uit = [ordered]@{
        versie = 1
        opening = (Leer-Groepen (Leer-Metingen $rows 'Opening' $begin) @($OpeningNamen.Keys) 12.0)
        hook = (Leer-Groepen (Leer-Metingen $rows 'Hooksoort' $begin) @('vraag', 'schok', 'uitspraak', 'herkenning', 'eigen') 12.0)
        moment = (Leer-Groepen (Leer-Metingen $rows 'Soort' $bereik) $LeerSoorten 0.7 -door $doorMoment)
    }
    if ($doorMoment) { $uit.moment['op'] = 'stream' }
    foreach ($x in @(@('opening', 'Opening', @($OpeningNamen.Keys)), @('hook', 'Hooksoort', @('vraag', 'schok', 'uitspraak', 'herkenning', 'eigen')))) {
        $d = Leer-Doel $rows $x[1] $x[2] $door
        if ($d) { $d['op'] = 'stream'; $uit[$x[0]] = $d }
    }
    # Per soort moment: hoeveel keer zoveel weergaven als je middelste clip (0,7 tot 1,4). Met weinig clips blijft dat bij 1.
    $f = [ordered]@{}
    foreach ($s in $LeerSoorten) { $f[$s] = [math]::Round([math]::Max(0.7, [math]::Min(1.4, [math]::Exp([double]$uit.moment.groepen[$s].verschil))), 2) }
    $uit.moment['keer'] = $f
    # Signalen in het geluid: lopen clips met veel ervan beter dan clips met weinig?
    $sig = [ordered]@{}
    foreach ($naam in @($SignaalNamen.Keys)) {
        $met = @($rows | Where-Object { $x = Leer-Veld $_ 'Signalen' $null; $x -and $null -ne (Leer-Veld $x $naam $null) })
        if ($met.Count -lt 8) { continue }
        $grens = Leer-Mediaan @($met | ForEach-Object { [double]$_.Signalen.$naam })
        $m = @(); foreach ($r in $met) { foreach ($x in (Leer-Bereik $r)) { $x['Groep'] = $(if ([double]$r.Signalen.$naam -gt $grens) { 'veel' } else { 'weinig' }); $m += $x } }
        $dr = $null
        if ($door) { $wie = @{}; foreach ($r in $met) { $wie[[string]$r.Key] = $(if ([double]$r.Signalen.$naam -gt $grens) { 'veel' } else { 'weinig' }) }; $dr = Door-Groepen $door $wie @('veel', 'weinig') }
        $l = Leer-Groepen $m @('veel', 'weinig') 0.7 -door $dr
        $sig[$naam] = [ordered]@{ grens = [math]::Round($grens, 3); zeker = $l.zeker; beste = $l.beste; clips = $met.Count
            verschil = [math]::Round([double]$l.groepen['veel'].verschil - [double]$l.groepen['weinig'].verschil, 3) }
    }
    $uit['signalen'] = $sig
    return $uit
}
# Hoeveel punten erbij of eraf bij de viraal-score, door wat bij jouw kijkers werkt? Hoogstens 12.
function Leer-ScorePunten($slim, [string]$soort, $kenmerken) {
    if (-not $slim) { return 0 }
    $p = 0.0
    $m = Leer-Veld $slim 'moment' $null
    if ($m -and (Leer-Veld $m 'keer' $null) -and $m.keer.PSObject.Properties[$soort]) { $p += 14 * [math]::Log([math]::Max(0.5, [double]$m.keer.$soort)) }
    $s = Leer-Veld $slim 'signalen' $null
    if ($s -and $kenmerken) {
        foreach ($naam in @($SignaalNamen.Keys)) {
            $x = Leer-Veld $s $naam $null; $w = Leer-Veld $kenmerken $naam $null
            if (-not $x -or $null -eq $w -or [string]$x.zeker -eq 'niets') { continue }
            $t = [math]::Max(-4.0, [math]::Min(4.0, 7 * [double]$x.verschil))
            $p += $(if ([double]$w -gt [double]$x.grens) { $t } else { - $t })
        }
    }
    return [int][math]::Round([math]::Max(-12.0, [math]::Min(12.0, $p)))
}
# Voor de momenten-zoeker (zoek_momenten.py --voorkeur). '' = nog niets geleerd.
function Leer-Voorkeur($slim) {
    $m = Leer-Veld $slim 'moment' $null; if (-not $m) { return '' }
    $k = Leer-Veld $m 'keer' $null; if (-not $k) { return '' }
    $d = @(foreach ($s in $LeerSoorten) { if ($k.PSObject.Properties[$s]) { $s + '=' + ([double]$k.$s).ToString('0.00', [Globalization.CultureInfo]::InvariantCulture) } })
    if (-not @($LeerSoorten | Where-Object { $k.PSObject.Properties[$_] -and [math]::Abs([double]$k.$_ - 1) -ge 0.05 }).Count) { return '' }
    return ($d -join ',')
}

# ---------------------------------------------------------------- waar gaat het mis?
# Per clip, vergeleken met je eigen middelste clip op hetzelfde platform. Er is geen norm van Instagram of YouTube.
#  begin   : er gaan duidelijk meer mensen meteen weg dan bij je andere clips
#  verhaal : het begin is goed, maar men kijkt korter dan bij je andere clips van ongeveer die lengte
#  bereik  : wie hem zag bleef kijken, maar het platform liet hem aan weinig mensen zien
#  goed    : duidelijk meer weergaven dan je middelste clip
function Leer-Diagnose($rows) {
    $uit = @()
    foreach ($p in @(@('Instagram', 'IgViews', 'IgKijk'), @('YouTube', 'Views', 'YtKijk'))) {
        $m = @(foreach ($r in @($rows)) {
            if (-not $r -or [double](Leer-Veld $r 'Oud' -1) -lt 3) { continue }
            $b = @((Leer-Begin $r) | Where-Object { [string]$_.Bron -like ($p[0] + '*') })
            $v = [int](Leer-Veld $r $p[1] 0); if (-not $b.Count -or $v -le 0) { continue }
            $k = [double](Leer-Veld $r $p[2] 0); $d = [double](Leer-Veld $r 'Duur' 0)
            [pscustomobject]@{ Rij = $r; Bron = [string]$b[0].Bron; Begin = [double]$b[0].Waarde; Deel = $(if ($k -gt 0 -and $d -gt 0) { $k / $d } else { -1.0 }); Duur = $d; Views = $v }
        })
        foreach ($g in @($m | Group-Object Bron)) {
            if ($g.Count -lt $BeginNodig) { continue }
            $midB = Leer-Mediaan @($g.Group | ForEach-Object { $_.Begin }); $midV = Leer-Mediaan @($g.Group | ForEach-Object { $_.Views })
            foreach ($x in $g.Group) {
                # Een korte clip wordt vanzelf voor een groter deel bekeken: vergelijken met de 5 clips die het meest op deze lijken in lengte.
                $lijkt = @($g.Group | Where-Object { $_.Deel -ge 0 -and $_ -ne $x } | Sort-Object { [math]::Abs($_.Duur - $x.Duur) } | Select-Object -First 5)
                $midD = $(if ($x.Deel -ge 0 -and $lijkt.Count -ge 3) { Leer-Mediaan @($lijkt | ForEach-Object { $_.Deel }) } else { -1.0 })
                $wat = 'gewoon'
                if ($x.Views -ge 1.5 * $midV) { $wat = 'goed' }
                elseif ($x.Begin -le $midB - 8) { $wat = 'begin' }
                elseif ($midD -gt 0 -and $x.Deel -le 0.8 * $midD) { $wat = 'verhaal' }
                elseif ($x.Views -le 0.7 * $midV) { $wat = 'bereik' }
                $uit += [pscustomobject]@{ Key = [string](Leer-Veld $x.Rij 'Key' ''); Titel = [string](Leer-Veld $x.Rij 'Titel' ''); Oud = [double]$x.Rij.Oud; Platform = $p[0]; Wat = $wat; Begin = $x.Begin; MidBegin = $midB; Deel = $x.Deel; MidDeel = $midD; Views = $x.Views; MidViews = $midV }
            }
        }
    }
    return , @($uit | Sort-Object Oud)
}
function Leer-DiagnoseTekst($d) {
    $r = { param([double]$x) [int][math]::Round($x) }
    switch ($d.Wat) {
        'goed'    { return ('ging goed: {0} weergaven, je middelste clip haalt er {1}' -f $d.Views, (& $r $d.MidViews)) }
        'begin'   { return ('het begin pakte niet: na het begin keek nog {0}%, bij je andere clips {1}%' -f (& $r $d.Begin), (& $r $d.MidBegin)) }
        'verhaal' { return ('het begin was goed, maar daarna haakte men af: gemiddeld {0}% bekeken, bij even lange clips {1}%' -f (& $r (100 * $d.Deel)), (& $r (100 * $d.MidDeel))) }
        'bereik'  { return ('wie hem zag bleef kijken, maar {0} liet hem aan weinig mensen zien ({1} weergaven, middelste {2})' -f $d.Platform, $d.Views, (& $r $d.MidViews)) }
    }
    return ('ongeveer zoals je andere clips ({0} weergaven)' -f $d.Views)
}
# Hangen twee rijen getallen samen? Op volgorde (Spearman), dus een uitschieter telt niet extra.
function Leer-Samenhang($a, $b) {
    $n = @($a).Count; if ($n -lt 10 -or $n -ne @($b).Count) { return 0.0 }
    $rang = { param($x) $x = @($x | ForEach-Object { [double]$_ }); foreach ($v in $x) { $k = 0; $g = 0; foreach ($y in $x) { if ($y -lt $v) { $k++ } elseif ($y -eq $v) { $g++ } }; $k + ($g + 1) / 2.0 } }
    $ra = @(& $rang $a); $rb = @(& $rang $b); $m = ($n + 1) / 2.0; $ab = 0.0; $aa = 0.0; $bb = 0.0
    for ($i = 0; $i -lt $n; $i++) { $ab += ($ra[$i] - $m) * ($rb[$i] - $m); $aa += ($ra[$i] - $m) * ($ra[$i] - $m); $bb += ($rb[$i] - $m) * ($rb[$i] - $m) }
    if ($aa -le 0 -or $bb -le 0) { return 0.0 }
    return $ab / [math]::Sqrt($aa * $bb)
}
# Hoe lang kijken ze, en waar haken ze af? In gewone taal.
function Leer-Kijkgedrag($rows) {
    $nl = [Globalization.CultureInfo]'nl-NL'; $t = @(); $rows = @(@($rows) | Where-Object { $_ })
    $ig = @($rows | Where-Object { [double](Leer-Veld $_ 'IgWeg' -1) -ge 0 -and [int](Leer-Veld $_ 'IgViews' 0) -ge 20 -and [double](Leer-Veld $_ 'Oud' -1) -ge 2 })
    $weg = -1
    if ($ig.Count) {
        $weg = [int][math]::Round((Leer-Mediaan @($ig | ForEach-Object { $_.IgWeg })))
        $k = @($ig | Where-Object { [double]$_.IgKijk -gt 0 })
        $t += ('Instagram: bij je middelste Reel swipet {0}% binnen 3 seconden weg{1} ({2} Reels gemeten).' -f $weg, $(if ($k.Count) { ' en kijkt men gemiddeld ' + (Leer-Mediaan @($k | ForEach-Object { $_.IgKijk })).ToString('0.#', $nl) + ' seconden' } else { '' }), $ig.Count)
        if ($ig.Count -ge 10) {
            $c = Leer-Samenhang @($ig | ForEach-Object { 100 - [double]$_.IgWeg }) @($ig | ForEach-Object { $_.IgViews })
            if ($c -ge 2 / [math]::Sqrt($ig.Count - 1)) { $t += 'Reels waarbij minder mensen meteen wegswipen, halen bij jou ook meer weergaven. Het begin is dus de moeite waard.' }
            else { $t += 'Reels met een beter begin halen bij jou nog niet duidelijk meer weergaven.' }
        }
    }
    $yt = @($rows | Where-Object { [double](Leer-Veld $_ 'YtNa3' -1) -ge 0 })
    if ($yt.Count) {
        $t += ('YouTube: na 3 seconden kijkt bij je middelste clip nog {0}%, aan het eind {1}% ({2} clips gemeten).' -f [int][math]::Round((Leer-Mediaan @($yt | ForEach-Object { $_.YtNa3 }))), [int][math]::Round((Leer-Mediaan @($yt | ForEach-Object { $_.YtEind }))), $yt.Count)
        $af = @($yt | Where-Object { [double](Leer-Veld $_ 'YtAfhaak' -1) -ge 0 })
        if ($af.Count -ge 3) { $t += ('Na het begin gaan de meeste kijkers weg rond seconde {0}.' -f [int][math]::Round((Leer-Mediaan @($af | ForEach-Object { $_.YtAfhaak })))) }
    }
    $dia = Leer-Diagnose $rows; $tel = [ordered]@{ goed = 0; begin = 0; verhaal = 0; bereik = 0; gewoon = 0 }
    foreach ($d in $dia) { $tel[$d.Wat]++ }
    $mis = $tel.begin + $tel.verhaal + $tel.bereik
    if ($mis -ge 3) {
        $w = @('begin', 'verhaal', 'bereik' | Sort-Object { - $tel[$_] })[0]
        $t += ('Van de {0} clips die minder liepen ging het {1} keer mis bij het begin, {2} keer bij het verhaal en {3} keer bij het bereik.' -f $mis, $tel.begin, $tel.verhaal, $tel.bereik)
        if ($tel[$w] -gt $mis / 2) { $t += @{ begin = 'Daar valt voor jou dus het meest te winnen: de eerste 3 seconden.'; verhaal = 'Daar valt voor jou dus het meest te winnen: wat er na het begin gebeurt.'; bereik = 'De clips zelf houden kijkers vast; het platform laat ze nog aan weinig mensen zien.' }[$w] }
    }
    return [ordered]@{ weg3 = $weg; reels = $ig.Count; youtube = $yt.Count; mis = $tel; regels = @($t)
        clips = @($dia | Select-Object -First 8 | ForEach-Object { [ordered]@{ titel = $_.Titel; platform = $_.Platform; wat = $_.Wat; tekst = (Leer-DiagnoseTekst $_) } }) }
}

# ---------------------------------------------------------------- wie kijkt er?
# $yt / $ig: @{ leeftijd = @{ '18-24' = 40.0 }; geslacht = @{ man = 60 }; land = @{ NL = 80 }; abonnee = 12 } (procenten).
function Leer-Publiek($yt, $ig, [string]$igWaarom = '') {
    $t = @(); $landen = @{ NL = 'Nederland'; BE = 'België'; DE = 'Duitsland'; US = 'de Verenigde Staten'; GB = 'het Verenigd Koninkrijk'; FR = 'Frankrijk'; SR = 'Suriname' }
    foreach ($p in @(@('YouTube', $yt), @('Instagram', $ig))) {
        $x = $p[1]; if (-not $x) { continue }
        $d = @()
        if ($x.leeftijd -and $x.leeftijd.Count) { $a = @($x.leeftijd.GetEnumerator() | Sort-Object Value -Descending); $d += ('vooral {0} jaar ({1}%)' -f $a[0].Key, [int][math]::Round($a[0].Value)) }
        if ($x.geslacht -and $x.geslacht.Count) { $a = @($x.geslacht.GetEnumerator() | Sort-Object Value -Descending); $d += ('{0}% {1}' -f [int][math]::Round($a[0].Value), $a[0].Key) }
        if ($x.land -and $x.land.Count) { $d += ((@($x.land.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 3 | ForEach-Object { ('{0}% uit {1}' -f [int][math]::Round($_.Value), $(if ($landen.ContainsKey([string]$_.Key)) { $landen[[string]$_.Key] } else { [string]$_.Key })) })) -join ', ') }
        if ($null -ne $x.abonnee) { $d += ('{0}% is al abonnee' -f [int][math]::Round($x.abonnee)) }
        if ($d.Count) { $t += ($p[0] + ': ' + ($d -join '; ') + '.') }
        if ($x.land -and $x.land.Count) {
            $hier = 0.0; foreach ($l in 'NL', 'BE') { if ($x.land.ContainsKey($l)) { $hier += [double]$x.land[$l] } }
            if ($hier -lt 50) { $t += ('Meer dan de helft van je kijkers op {0} komt van buiten Nederland en België. Een Engelse hooktekst kan daar beter werken.' -f $p[0]) }
        }
    }
    if ($igWaarom) { $t += ('Instagram: ' + $igWaarom) }
    return @($t)
}
# Wat er geleerd is over opening, hooktekst en momenten, in gewone taal.
function Leer-Tekst($slim) {
    $t = @(); if (-not $slim) { return $t }
    $o = $slim.opening
    $tel = @(foreach ($k in @($OpeningNamen.Keys)) { $OpeningNamen[$k] + ' ' + [int]$o.groepen.$k.clips }) -join ', '
    $naarStream = { param($x) [string](Leer-Veld ([pscustomobject]$x) 'op' '') -eq 'stream' }
    if ([string]$o.beste -and (& $naarStream $o)) { $t += ('Opening: "{0}" brengt {1} de meeste mensen naar je stream (schatting). Kliplab gebruikt die nu vaker ({2}% van de clips).' -f $OpeningNamen[[string]$o.beste], $(if ($o.zeker -eq 'duidelijk') { 'duidelijk' } else { 'waarschijnlijk' }), [int][math]::Round(100 * [double]$o.kansen.([string]$o.beste))) }
    elseif ([string]$o.beste) { $t += ('Opening: "{0}" houdt {1} de meeste mensen vast in de eerste seconden. Kliplab gebruikt die nu vaker ({2}% van de clips).' -f $OpeningNamen[[string]$o.beste], $(if ($o.zeker -eq 'duidelijk') { 'duidelijk' } else { 'waarschijnlijk' }), [int][math]::Round(100 * [double]$o.kansen.([string]$o.beste))) }
    else { $t += ('Opening: Kliplab wisselt nog af tussen drie openingen en meet welke werkt (gemeten: ' + $tel + ').') }
    $h = $slim.hook
    if ([string]$h.beste -and (& $naarStream $h)) { $t += ('Soort hooktekst: "{0}" brengt {1} de meeste mensen naar je stream (schatting).' -f [string]$h.beste, $(if ($h.zeker -eq 'duidelijk') { 'duidelijk' } else { 'waarschijnlijk' })) }
    elseif ([string]$h.beste) { $t += ('Soort hooktekst in de eerste 3 seconden: "{0}" werkt {1} het best.' -f [string]$h.beste, $(if ($h.zeker -eq 'duidelijk') { 'duidelijk' } else { 'waarschijnlijk' })) }
    elseif ([int]$h.metingen -gt 0) { $t += 'Soort hooktekst: nog geen duidelijk verschil. Kliplab wisselt af en kiest iets vaker wat het beter doet.' }
    $m = $slim.moment
    if ([string]$m.beste -and (& $naarStream $m)) { $t += ('Momenten: "{0}" brengt {1} de meeste mensen naar je stream (schatting). Kliplab zoekt daar nu meer van en geeft ze een hogere score.' -f [string]$m.beste, $(if ($m.zeker -eq 'duidelijk') { 'duidelijk' } else { 'waarschijnlijk' })) }
    elseif ([string]$m.beste) { $t += ('Momenten: "{0}" haalt {1} de meeste weergaven. Kliplab zoekt daar nu meer van en geeft ze een hogere score.' -f [string]$m.beste, $(if ($m.zeker -eq 'duidelijk') { 'duidelijk' } else { 'waarschijnlijk' })) }
    foreach ($n in @($SignaalNamen.Keys)) {
        $x = Leer-Veld ([pscustomobject]$slim.signalen) $n $null
        if ($x -and [string]$x.zeker -ne 'niets') { $t += ('Clips waarin {0} lopen bij jou {1}.' -f $SignaalNamen[$n], $(if ([string]$x.beste -eq 'veel') { 'beter' } else { 'minder goed' })) }
    }
    return $t
}
