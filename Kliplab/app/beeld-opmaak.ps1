# Kliplab - kijken naar het beeld en de opmaak van een staande clip kiezen (gebruikt door maak-staand.ps1).
#
# Drie opmaken (1080x1920):
#   gesplitst : webcam boven, spel eronder (zoals Kliplab het altijd deed)
#   heel      : het hele streambeeld (16:9) in het midden, met een vervaagde achtergrond
#   webcam    : de webcam groot, een kleiner stuk spel eronder (voor gesprekken en momenten met jullie samen)
#   spel      : alleen het spel, zonder webcamvak. Kiest Kliplab zelf als er niemand achter de webcam zit.
#
# In elke opmaak kan de webcam even het beeld overnemen (een webcam-moment, gevonden door beeld.py): hij groeit
# vloeiend naar 1080 breed, gericht op wie er iets doet, het spel schuift naar beneden, en daarna weer terug.
#
# Welke opmaak past, hangt af van het soort moment (samen, gesprek, actie, reactie, gewoon). Kliplab begint met een
# vaste volgorde per soort moment en leert daarna uit de kijkcijfers (geleerd.json, opmaak.momenten) en uit wat je op
# je telefoon goedkeurt welke opmaak bij welk soort moment het best werkt. 1 op de 3 clips krijgt een andere
# opmaak die ook past: zo blijft er iets te vergelijken en zijn de clips niet allemaal hetzelfde.
# Uitzondering: staat het spel bijna stil en zit er iemand achter de webcam, dan komt altijd de webcam groot in beeld
# (keuze van Freddy, 30 december 2026: kijkers willen iets te zien krijgen). Is het spel bijna zwart (nacht in Arma), dan
# geldt hetzelfde: op 30 december werd dat een clip van 37 s zwart beeld met een kleine webcam in de hoek.

$Opmaken = @('gesplitst', 'heel', 'webcam')
$OpmaakPast = [ordered]@{
    samen   = @('gesplitst', 'heel', 'webcam')   # met de zoom op de webcam op het moment zelf
    gesprek = @('webcam', 'gesplitst', 'heel')
    reactie = @('gesplitst', 'heel', 'webcam')
    actie   = @('heel', 'gesplitst')
    gewoon  = @('heel', 'gesplitst')
    stil    = @('webcam', 'gesplitst', 'heel')   # niets te zien in het spel (stil of donker): jullie zijn het beeld
}
$StilSpelGrens = 0.7         # is er zoveel van de clip niets te zien in het spel, dan komt de webcam groot in beeld
$DonkerGrens = 0.8           # zoveel van de clip bijna zwart, en niemand te zien: Zwak

# ---------- kijken ----------
# Vraagt beeld.py wat er op de webcam gebeurt tussen $start en $eind. $null = lukt niet (dan zoals vroeger).
function Vraag-Beeld([string]$pad, [double]$start, [double]$eind, $cam, $vi) {
    $script = Join-Path $PSScriptRoot 'beeld.py'
    if (-not $script:py -or -not (Test-Path -LiteralPath $script)) { return $null }
    $arg = @('-E', '-P', $script, $pad, '--start', (T $start), '--eind', (T $eind), '--ffmpeg', $Ffmpeg)
    if ($cam) { $arg += @('--cam', ('{0},{1},{2},{3}' -f $cam.X, $cam.Y, $cam.W, $cam.H)) }
    if ($vi -and $null -ne $vi.piek -and [string]$vi.piek -ne '') { $arg += @('--piek', (T ([double]$vi.piek))) }
    if ($vi -and $vi.levendig) {
        $lv = @(@($vi.levendig) | Where-Object { @($_).Count -ge 2 } | ForEach-Object { (T ([double]$_[0])) + '-' + (T ([double]$_[1])) }) -join ','
        if ($lv) { $arg += @('--levendig', $lv) }
    }
    $env:PYTHONIOENCODING = 'utf-8'
    $r = Start-Tool $script:py $arg '' 1200
    $j = $null
    try { $m = [regex]::Match([string]$r.Uit, '\{[\s\S]*\}'); if ($m.Success) { $j = $m.Value | ConvertFrom-Json } } catch { $j = $null }
    if (-not $j -or $j.fout -or -not $j.clip) {
        $waarom = $(if ($j -and $j.fout) { [string]$j.fout } else { (([string]$r.Fout).Trim() -split "`n" | Select-Object -Last 1) })
        Zeg ('  Naar het beeld kijken lukte niet (' + $waarom + '). De clip krijgt de gewone opmaak.')
        return $null
    }
    return $j
}
# Een getal over de hele clip uit beeld.py (0 als het er niet is, bijvoorbeeld als kijken niet lukte).
function Beeld-Deel($beeld, [string]$wat) {
    if (-not $beeld -or -not $beeld.clip -or $null -eq $beeld.clip.$wat) { return 0.0 }
    return [double]$beeld.clip.$wat
}
# Wat voor moment is dit? Bepaalt welke opmaak past.
function Moment-Soort($beeld, [bool]$gesprek) {
    if (-not $beeld) { return '' }
    $mo = @(@($beeld.momenten) | Where-Object { $_ })
    $iemand = ([double]$beeld.clip.gezicht -ge 0.3)
    if ($iemand -and [Math]::Max((Beeld-Deel $beeld 'stil'), (Beeld-Deel $beeld 'leeg')) -ge $StilSpelGrens) { return 'stil' }
    # Bijna zwart: ook als er geen gezicht gevonden is (iemand van opzij) blijft de webcam in zijn eigen vak te zien.
    if ((Beeld-Deel $beeld 'donker') -ge $StilSpelGrens) { return 'stil' }
    if (@($mo | Where-Object { $_.soort -eq 'samen' }).Count) { return 'samen' }
    if ($gesprek -and $iemand) { return 'gesprek' }
    if ($mo.Count) { return 'reactie' }
    if ([double]$beeld.clip.spel -ge 8) { return 'actie' }
    return 'gewoon'
}

# Zit er (bijna) niemand achter de webcam? Dan krijgt de webcam geen eigen vak: een lege stoel groot in beeld zegt
# niets. Het spel krijgt die ruimte (opmaak 'spel'). Alleen als Kliplab naar het beeld kon kijken en er ook geen
# webcam-moment is; kies je zelf een vaste opmaak (instellingen.json, Opmaak), dan blijft die.
$LegeWebcamGrens = 0.15      # in minder dan 15% van de clip is er een gezicht te zien
function Is-LegeWebcam($beeld, $cam) {
    if (-not $cam -or -not $beeld -or -not $beeld.clip -or $null -eq $beeld.clip.gezicht) { return $false }
    if ($Opmaken -contains (Uit-Cfg 'Opmaak' 'automatisch').Trim().ToLower()) { return $false }
    if (@(@($beeld.momenten) | Where-Object { $_ }).Count) { return $false }
    if ((Beeld-Deel $beeld 'donker') -ge $StilSpelGrens) { return $false }     # alleen een zwart spel is nog minder
    return ([double]$beeld.clip.gezicht -lt $LegeWebcamGrens)
}

# ---------- kiezen ----------
# $cam: is er een webcam, $iemand: zit er iemand achter, $anders: niet deze (bij Opnieuw maken vanaf de telefoon).
function Kies-Opmaak([string]$naam, [string]$momentSoort, [bool]$cam, [bool]$iemand, [string]$anders = '') {
    $vast = (Uit-Cfg 'Opmaak' 'automatisch').Trim().ToLower()
    $kan = @('gesplitst', 'heel'); if ($cam -and $iemand) { $kan += 'webcam' }
    if ($kan -contains $vast -and -not $anders) { return $vast }
    if (-not $momentSoort -or -not $OpmaakPast.Contains($momentSoort)) { return 'gesplitst' }   # niet naar het beeld kunnen kijken
    $past = @($OpmaakPast[$momentSoort] | Where-Object { $kan -contains $_ })
    $beste = $past[0]
    # Geleerd: eerst per soort moment, anders over alle clips (alleen als die opmaak bij dit moment past).
    # Staat het spel stil, dan is het altijd de webcam: daar leert Kliplab niets van af.
    $g = $(if ($momentSoort -eq 'stil') { $null } else { Lees-Geleerd })
    if ($g -and $g.opmaak) {
        $p = $null; if ($g.opmaak.momenten) { $p = $g.opmaak.momenten.PSObject.Properties[$momentSoort] }
        if ($p -and $past -contains [string]$p.Value) { $beste = [string]$p.Value }
        elseif ($past -contains [string]$g.opmaak.beste) { $beste = [string]$g.opmaak.beste }
    }
    # Jouw smaak (telefoon) gaat voor, zolang hij bij het moment past.
    $tg = $(if ($momentSoort -eq 'stil') { $null } else { Lees-TelefoonGeleerd })
    if ($tg -and $past -contains [string]$tg.beste_opmaak) { $beste = [string]$tg.beste_opmaak }
    # Wat je bij het keuren typte ("webcam groter", "hele beeld laten zien") gaat voor alles, zolang het bij het moment past.
    $ww = Wens-Niveau 'webcam'
    if ($ww) {
        foreach ($o in $(if ($ww -gt 0) { @('webcam', 'gesplitst') } else { @('heel', 'gesplitst') })) { if ($past -contains $o) { $beste = $o; break } }
        if ($script:clipWensen -and $script:clipWensen.ContainsKey('webcam')) { return $beste }     # voor deze clip gevraagd
    }
    if ($anders) {
        $rest = @($past | Where-Object { $_ -ne $anders })
        if ($rest -contains $beste) { return $beste }
        return $rest[0]
    }
    if ($momentSoort -eq 'stil') { return $beste }
    $som = Clip-Getal ($naam + ' opmaak')
    $andere = @($past | Where-Object { $_ -ne $beste })
    if (($som % 3) -ne 0 -or -not $andere.Count) { return $beste }
    return $andere[[int][Math]::Floor($som / 3) % $andere.Count]
}

# ---------- webcam-momenten in de nieuwe clip ----------
# Zo breed is het stuk webcam dat in beeld moet, en dus zo hoog wordt het webcamvak (tot een vierkant van 1080).
function Webcam-Uitsnede($cam, [double]$x, [double]$breedte) {
    $rand = [int][Math]::Max(8, [Math]::Round($cam.H * 0.06))        # hetzelfde getal als in beeld.py
    $bw = $cam.W - 2.0 * $rand; $bh = $cam.H - 2.0 * $rand
    $nodig = [Math]::Max($bh, [Math]::Min($bw, $breedte * $bw))      # nooit smaller dan een vierkant
    $hoog = [int](2 * [Math]::Round(1080.0 * $bh / $nodig / 2))
    $schaal = $hoog / $bh
    $links = [Math]::Max(0.0, [Math]::Min($bw - 1080.0 / $schaal, $x * $bw - 540.0 / $schaal))
    return [pscustomobject]@{ Rand = $rand; Hoog = $hoog; Schaal = $schaal; Links = $links; Breed = 1080.0 / $schaal; Bw = $bw; Bh = $bh }
}
# De momenten van beeld.py in de tijd van de nieuwe clip (na teaser en knips), met hoe ver de webcam groeit.
function Webcam-Momenten($beeld, $plan, [double]$teaserLen, [double]$duur, $cam, [bool]$alleenSamen = $false) {
    $uit = @()
    if (-not $beeld -or -not $cam) { return , $uit }
    foreach ($m in @(@($beeld.momenten) | Where-Object { $_ })) {
        if ($alleenSamen -and $m.soort -ne 'samen') { continue }
        $u = Webcam-Uitsnede $cam ([double]$m.x) ([double]$m.breedte)
        $stuk = @()
        if ($plan.Teaser) { $stuk += , @([double]$plan.Teaser[0], [double]$plan.Teaser[1], 0.0) }
        $stuk += , @([double]$plan.Start, [double]$plan.Eind, $teaserLen)
        foreach ($s in $stuk) {
            $a = [Math]::Max([double]$s[0], [double]$m.van); $b = [Math]::Min([double]$s[1], [double]$m.tot)
            if ($b - $a -lt 1.2) { continue }
            $ta = $s[2] + $a - $s[0]; $tb = $s[2] + $b - $s[0]
            if ($s[2] -eq $teaserLen) { $ta = Na-Knip $plan.Knip $teaserLen $ta; $tb = Na-Knip $plan.Knip $teaserLen $tb }
            if ($tb - $ta -lt 1.2) { continue }
            $uit += [pscustomobject]@{ Van = [Math]::Round($ta, 2); Tot = [Math]::Round([Math]::Min($duur, $tb), 2); Soort = [string]$m.soort; U = $u
                Hard = [bool]($ta -le 0.05 -or ($teaserLen -gt 0 -and [Math]::Abs($ta - $teaserLen) -lt 0.05)); HardUit = [bool](($teaserLen -gt 0 -and [Math]::Abs($tb - $teaserLen) -lt 0.05) -or $tb -ge $duur - 0.05) }
        }
    }
    $uit = @($uit | Sort-Object Van)
    return , $uit
}
# Zoom-stukken die in een webcam-moment vallen, gaan eruit: een beweging tegelijk.
function Zonder-Overlap($stukken, $momenten) {
    $uit = @()
    foreach ($z in @($stukken)) {
        if ($null -eq $z -or @($z).Count -lt 2) { continue }
        if (@(@($momenten) | Where-Object { [double]$z[0] -lt $_.Tot + 0.3 -and [double]$z[1] -gt $_.Van - 0.3 }).Count) { continue }
        $uit += , $z
    }
    return , $uit
}
# Zoom-stukken op het hoogtepunt (van, tot) als webcam-moment, voor het hele streambeeld. Minstens 1,8 s, en niet
# binnen 1,5 s van een moment dat er al is.
function Hoogtepunt-Momenten($stukken, $momenten, $u, [double]$teaserLen, [double]$duur) {
    $uit = @()
    foreach ($z in @($stukken)) {
        if ($null -eq $z -or @($z).Count -lt 2) { continue }
        $a = [double]$z[0]; $inTeaser = ($teaserLen -gt 0 -and $a -lt $teaserLen)
        $grens = $(if ($inTeaser) { $teaserLen } else { $duur })
        $b = [Math]::Min($grens, [Math]::Max([double]$z[1], $a + 1.8))
        if ($b - $a -lt 1.2) { continue }
        if (@(@($momenten) + $uit | Where-Object { $_ -and $a -lt $_.Tot + 1.5 -and $b -gt $_.Van - 1.5 }).Count) { continue }
        $uit += [pscustomobject]@{ Van = [Math]::Round($a, 2); Tot = [Math]::Round($b, 2); Soort = 'hoogtepunt'; U = $u
            Hard = [bool]($a -le 0.05 -or ($teaserLen -gt 0 -and [Math]::Abs($a - $teaserLen) -lt 0.05)); HardUit = [bool](($inTeaser -and [Math]::Abs($b - $teaserLen) -lt 0.05) -or $b -ge $duur - 0.05) }
    }
    return , $uit
}
# Van 0 (gewone opmaak) naar 1 (webcam groot) en terug, als ffmpeg-formule in t. Zacht in en uit; op een knip hard.
function Moment-Expr($m) {
    if ($m.Hard) { $in = 'gte(t,' + (T $m.Van) + ')' } else { $c = "clip((t-$(T $m.Van))/0.4,0,1)"; $in = "$c*$c*(3-2*$c)" }
    if ($m.HardUit) { $uit = 'lt(t,' + (T $m.Tot) + ')' } else { $c = "clip(($(T $m.Tot)-t)/0.45,0,1)"; $uit = "$c*$c*(3-2*$c)" }
    return "$in*$uit"
}
# Een waarde die per moment van $basis naar een eigen doel gaat (momenten overlappen nooit).
function Moment-Waarde([double]$basis, $momenten, $doelen) {
    $s = T $basis
    for ($i = 0; $i -lt @($momenten).Count; $i++) { $s += '+(' + (T ([double]@($doelen)[$i] - $basis)) + ')*' + (Moment-Expr @($momenten)[$i]) }
    return $s
}

# ---------- het filter ----------
# Webcam en spel op de achtergrond [bg], uitvoer [t2]. $lay komt van Bepaal-Layout, $spel = het spelfilter ([c] naar
# [game]), $camZoom = zoomfilter voor de webcam ('' = geen), $momenten = Webcam-Momenten.
function Opmaak-Filter($lay, $cam, [string]$spel, [string]$camZoom, $momenten) {
    $mo = @(@($momenten) | Where-Object { $_ })
    if ($camZoom) { $camZoom = ',' + $camZoom }
    if ($lay.Opmaak -eq 'webcam') {
        $u = $lay.U
        $w = [int](2 * [Math]::Floor($u.Breed / 2)); $h = [int](2 * [Math]::Floor($u.Bh / 2))
        $cx = [int]($cam.X + $u.Rand + [Math]::Round($u.Links)); $cy = [int]($cam.Y + $u.Rand)
        return "[b]crop=$($w):$($h):$($cx):$($cy),scale=1080:$($lay.CamH):flags=lanczos,setsar=1$($camZoom)[cam];$($spel);[bg][game]overlay=0:$($lay.GameY)[t1];[t1][cam]overlay=0:0[t2]"
    }
    if (-not $mo.Count) {
        if ($lay.Opmaak -eq 'heel') { return "$($spel);[bg][game]overlay=0:$($lay.GameY)[t2]" }
        return "[b]crop=$($cam.W):$($cam.H):$($cam.X):$($cam.Y),scale=1000:-2$($camZoom)[cam];$($spel);[bg][cam]overlay=(W-w)/2:$($lay.CamY)[t1];[t1][game]overlay=0:$($lay.GameY)[t2]"
    }
    # Waar de webcam begint: op zijn plek in de opmaak. Bij 'heel' is dat zijn plek in het streambeeld zelf (zonder het
    # kader): zo groeit hij uit de stream naar voren.
    if ($lay.Opmaak -eq 'heel') {
        $r = $mo[0].U.Rand; $sc = 1080.0 / 1920
        $bx = $cam.X + $r; $by = $cam.Y + $r; $bw = [int](2 * [Math]::Floor($mo[0].U.Bw / 2)); $bh = [int](2 * [Math]::Floor($mo[0].U.Bh / 2)); $rand = 0
        $w0 = $bw * $sc; $h0 = $bh * $sc; $x0 = $bx * $sc; $y0 = $lay.GameY + $by * $sc
    } else {
        $bx = $cam.X; $by = $cam.Y; $bw = $cam.W; $bh = $cam.H; $rand = $mo[0].U.Rand
        $w0 = 1000.0; $h0 = [double]$lay.CamH; $x0 = 40.0; $y0 = [double]$lay.CamY
    }
    $dw = @(); $dh = @(); $dx = @(); $dy = @(); $dg = @()
    foreach ($m in $mo) {
        $s = $m.U.Schaal
        $dw += $bw * $s; $dh += $bh * $s; $dx += - ($rand + $m.U.Links) * $s; $dy += - $rand * $s
        $dg += $m.U.Hoog                             # het spel schuift onder de webcam
    }
    $w = Moment-Waarde $w0 $mo $dw; $h = Moment-Waarde $h0 $mo $dh; $x = Moment-Waarde $x0 $mo $dx; $y = Moment-Waarde $y0 $mo $dy; $g = Moment-Waarde $(if ($lay.Opmaak -eq 'heel') { 1920 } else { $lay.GameY }) $mo $dg
    $camDeel = "[b]crop=$($bw):$($bh):$($bx):$($by)$($camZoom),scale=w='2*trunc(($w)/2+0.5)':h='2*trunc(($h)/2+0.5)':eval=frame:flags=bicubic,setsar=1[cam]"
    if ($lay.Opmaak -eq 'heel') {
        # De webcam groeit over het streambeeld heen en het spel (zonder webcam erin) schuift van onderen omhoog.
        $aan = (@($mo | ForEach-Object { 'between(t,' + (T $_.Van) + ',' + (T $_.Tot) + ')' }) -join '+')
        $los = Bepaal-Layout $cam
        $camDeel = $camDeel.Replace('[b]crop', '[b1]crop')
        $spelLos = "[b2]crop=$($los.Gw):1080:$($los.Gx):0,scale=1080:$($los.GameH),setsar=1[los]"
        return "[b]split=2[b1][b2];$($camDeel);$($spelLos);$($spel);[bg][game]overlay=x=0:y=$($lay.GameY)[t0];[t0][los]overlay=x=0:y='$g':enable='$aan'[t1];[t1][cam]overlay=x='$x':y='$y':enable='$aan'[t2]"
    }
    return "$($camDeel);$($spel);[bg][cam]overlay=x='$x':y='$y'[t1];[t1][game]overlay=x=0:y='$g'[t2]"
}
