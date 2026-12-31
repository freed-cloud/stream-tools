# Kliplab - verhaal op Instagram als je gaat streamen (draait mee met de clip-hulp).
# 1. Op het tijdstip dat je kiest (standaard een uur voor je starttijd) maakt Kliplab een verhaal ("Vanavond live, 21:00")
#    en zet het zelf op Instagram.
#    Instagram laat een app geen linksticker of aftelsticker plaatsen: dit verhaal heeft dus geen link.
# 2. Ga je live, dan maakt Kliplab een tweede verhaal ("Nu live") en stuurt het als plaatje naar je telefoon.
#    Dat deel je zelf, en dan kun je de linksticker naar je kanaal erop plakken.
# De foto: een eigen foto uit de map "Kliplab verhaal\Eigen foto's" (bij je Afbeeldingen), afgewisseld met een
# stilstaand beeld uit de sterkste clip van je laatste stream. Is er geen van beide, dan een effen achtergrond.
# Er wordt niets weggegooid of aangepast: eigen foto's en clips worden alleen gelezen.
# Staat uit tot je het aanzet (Instellingen > Koppelingen > Verhaal op Instagram).

$VerhaalInv = [System.Globalization.CultureInfo]::InvariantCulture
$VerhaalGeenNet = 'geen verbinding met Instagram'      # zo begint de reden als er niets verstuurd is (zie Send-InstaVerhaal)

function Verhaal-CfgPad([string]$CfgMap) { return (Join-Path $CfgMap 'verhaal.json') }
function Verhaal-StandPad([string]$CfgMap) { return (Join-Path $CfgMap 'verhaal-stand.json') }
function Verhaal-StandaardMap {
    $p = [Environment]::GetFolderPath('MyPictures')
    if (-not $p) { $p = [IO.Path]::GetTempPath() }
    return (Join-Path $p 'Kliplab verhaal')
}
function Verhaal-FotoMap($cfg) {
    if ($cfg -and [string]$cfg.FotoMap) { return [string]$cfg.FotoMap }
    return (Join-Path (Verhaal-StandaardMap) "Eigen foto's")
}
function Verhaal-KlaarMap($cfg) {
    if ($cfg -and [string]$cfg.KlaarMap) { return [string]$cfg.KlaarMap }
    return (Join-Path (Verhaal-StandaardMap) 'Gemaakt')
}

# Instellingen lezen. Ontbreekt het bestand of een veld, dan gelden de standaardwaarden (alles uit).
function Verhaal-Lees([string]$CfgMap) {
    $c = [ordered]@{ Aan = $false; Starttijd = '21:00'; Dagen = @(0, 1, 2, 3, 4, 5, 6); Vooraf = $true; Live = $true; MinutenVooraf = 60; FotoMap = ''; KlaarMap = '' }
    $j = $null
    try { $p = Verhaal-CfgPad $CfgMap; if (Test-Path -LiteralPath $p) { $j = [IO.File]::ReadAllText($p, [Text.Encoding]::UTF8) | ConvertFrom-Json } } catch { $j = $null }
    if ($j) {
        foreach ($n in @($c.Keys)) {
            if (-not ($j.PSObject.Properties.Name -contains $n) -or $null -eq $j.$n) { continue }
            if ($n -eq 'Dagen') { $c[$n] = @(@($j.$n) | ForEach-Object { [int]$_ } | Where-Object { $_ -ge 0 -and $_ -le 6 }) }
            elseif ($c[$n] -is [bool]) { $c[$n] = [bool]$j.$n }
            elseif ($c[$n] -is [int]) { $c[$n] = [int]$j.$n }
            else { $c[$n] = [string]$j.$n }
        }
    }
    if ($c.MinutenVooraf -lt 15) { $c.MinutenVooraf = 15 }
    if ($c.MinutenVooraf -gt 1080) { $c.MinutenVooraf = 1080 }
    return [pscustomobject]$c
}
function Verhaal-Bewaar([string]$CfgMap, $cfg) {
    if (-not (Test-Path -LiteralPath $CfgMap)) { New-Item -ItemType Directory -Force -Path $CfgMap | Out-Null }
    [IO.File]::WriteAllText((Verhaal-CfgPad $CfgMap), ($cfg | ConvertTo-Json -Depth 4), (New-Object System.Text.UTF8Encoding($false)))
}

# Wat Kliplab onthoudt: voor welke dag het verhaal vooraf al gedaan is, bij welke stream het live-verhaal gestuurd is,
# en welke foto's en clips al gebruikt zijn (zodat hij afwisselt).
function Verhaal-LeesStand([string]$CfgMap) {
    $s = [ordered]@{ vooraf = ''; voorafGeplaatst = ''; voorafPogingen = 0; voorafWacht = ''; liveStart = ''; liveTijd = ''; laatsteBron = ''; fotos = @(); clips = @(); liveGekeken = ''; liveMis = 0; gemeld = '' }
    $j = $null
    try { $p = Verhaal-StandPad $CfgMap; if (Test-Path -LiteralPath $p) { $j = [IO.File]::ReadAllText($p, [Text.Encoding]::UTF8) | ConvertFrom-Json } } catch { $j = $null }
    if ($j) {
        foreach ($n in @($s.Keys)) {
            if (-not ($j.PSObject.Properties.Name -contains $n) -or $null -eq $j.$n) { continue }
            if ($n -in 'fotos', 'clips') { $s[$n] = @(@($j.$n) | ForEach-Object { [string]$_ } | Where-Object { $_ }) }
            elseif ($n -in 'voorafPogingen', 'liveMis') { $s[$n] = [int]$j.$n }
            else { $s[$n] = [string]$j.$n }
        }
    }
    return [pscustomobject]$s
}
function Verhaal-BewaarStand([string]$CfgMap, $stand) {
    if (-not (Test-Path -LiteralPath $CfgMap)) { New-Item -ItemType Directory -Force -Path $CfgMap | Out-Null }
    [IO.File]::WriteAllText((Verhaal-StandPad $CfgMap), ($stand | ConvertTo-Json -Depth 4), (New-Object System.Text.UTF8Encoding($false)))
}

# '21:00' of '9:30' naar een tijd van de dag. $null als het geen tijd is.
function Verhaal-Tijd([string]$t) {
    $m = [regex]::Match(([string]$t).Trim(), '^(\d{1,2})[:.](\d{2})$')
    if (-not $m.Success) { return $null }
    $u = [int]$m.Groups[1].Value; $mi = [int]$m.Groups[2].Value
    if ($u -gt 23 -or $mi -gt 59) { return $null }
    return (New-Object TimeSpan $u, $mi, 0)
}
function Verhaal-TijdTekst([string]$t) {
    $ts = Verhaal-Tijd $t
    if ($null -eq $ts) { return '' }
    return ('{0:00}:{1:00}' -f $ts.Hours, $ts.Minutes)
}

# Hoe laat het verhaal vooraf geplaatst wordt ('20:00'). Bewaard als minuten voor de start.
function Verhaal-PlaatsTijd($cfg) {
    $ts = Verhaal-Tijd ([string]$cfg.Starttijd)
    if ($null -eq $ts) { return '' }
    $m = (([int]$ts.TotalMinutes - [int]$cfg.MinutenVooraf) % 1440 + 1440) % 1440
    return ('{0:00}:{1:00}' -f [Math]::Floor($m / 60), ($m % 60))
}
# Het gekozen tijdstip naar minuten voor de start. $null als het niet kan: het moet een kwartier tot 18 uur voor de start
# zijn, op dezelfde dag. Begin je 's nachts (voor 06:00), dan mag het ook de avond ervoor.
function Verhaal-MinutenVooraf([string]$Plaats, [string]$Start) {
    $p = Verhaal-Tijd $Plaats; $s = Verhaal-Tijd $Start
    if ($null -eq $p -or $null -eq $s) { return $null }
    $m = [int]($s - $p).TotalMinutes
    if ($m -le 0 -and $s.Hours -lt 6) { $m += 1440 }
    if ($m -lt 15 -or $m -gt 1080) { return $null }
    return $m
}

# De start van de stream waar $nu bij hoort: die van vandaag, of die van morgen als die net na middernacht is.
# Geeft de starttijden terug die in aanmerking komen (gisteren, vandaag, morgen) op dagen waarop je streamt.
function Verhaal-Starts($cfg, [datetime]$nu) {
    $ts = Verhaal-Tijd ([string]$cfg.Starttijd)
    if ($null -eq $ts) { return @() }
    $uit = @()
    foreach ($d in -1, 0, 1) {
        $s = $nu.Date.AddDays($d).Add($ts)
        if (@($cfg.Dagen) -contains [int]$s.DayOfWeek) { $uit += $s }
    }
    return $uit
}
# Is het verhaal voor deze stream er al geweest? Ook als je daarna je starttijd hebt veranderd: staat er al een verhaal op
# voor een start binnen 8 uur hiervan, dan is dat dezelfde stream en komt er geen tweede.
function Verhaal-IsGeweest($stand, [datetime]$start) {
    if ([string]$stand.vooraf -eq $start.ToString('yyyy-MM-dd HH:mm', $VerhaalInv)) { return $true }
    if (-not [string]$stand.voorafGeplaatst) { return $false }
    try { $g = [datetime]::ParseExact([string]$stand.voorafGeplaatst, 'yyyy-MM-dd HH:mm', $VerhaalInv) } catch { return $false }
    return ([Math]::Abs(($start - $g).TotalHours) -lt 8)
}
# Wanneer komt het volgende verhaal vooraf? Een zin voor bij de instellingen, '' als er geen komt.
function Verhaal-Volgende($cfg, $stand, [datetime]$nu) {
    if (-not $cfg.Aan -or -not $cfg.Vooraf) { return '' }
    if ($null -ne (Verhaal-MoetVooraf $cfg $stand $nu)) { return 'Het verhaal komt er binnen een paar minuten op.' }
    $ts = Verhaal-Tijd ([string]$cfg.Starttijd)
    if ($null -eq $ts) { return '' }
    for ($d = 0; $d -le 8; $d++) {
        $s = $nu.Date.AddDays($d).Add($ts); $p = $s.AddMinutes(-[int]$cfg.MinutenVooraf)
        if ($p -le $nu -or @($cfg.Dagen) -notcontains [int]$s.DayOfWeek -or (Verhaal-IsGeweest $stand $s)) { continue }
        $dag = $(if ($p.Date -eq $nu.Date) { 'vandaag' } elseif ($p.Date -eq $nu.Date.AddDays(1)) { 'morgen' } else { 'op ' + $p.ToString('dd-MM', $VerhaalInv) })
        return ('Volgende verhaal: {0} om {1}.' -f $dag, $p.ToString('HH:mm', $VerhaalInv))
    }
    return ''
}
# Is het nu tijd voor het verhaal vooraf? Geeft de starttijd van die stream, of $null.
# Van MinutenVooraf voor de start tot 5 minuten ervoor, en maar een keer per stream.
function Verhaal-MoetVooraf($cfg, $stand, [datetime]$nu) {
    if (-not $cfg.Aan -or -not $cfg.Vooraf) { return $null }
    foreach ($s in @(Verhaal-Starts $cfg $nu)) {
        if ($nu -ge $s.AddMinutes(-[int]$cfg.MinutenVooraf) -and $nu -lt $s.AddMinutes(-5)) {
            if (Verhaal-IsGeweest $stand $s) { return $null }
            return $s
        }
    }
    return $null
}
# Moet het verhaal vooraf nog even wachten (geen internet, of je bent nu live)? Kliplab kijkt dan om de 10 minuten.
$VerhaalWachtMinuten = 10
function Verhaal-MoetWachten($stand, [datetime]$nu) {
    if (-not [string]$stand.voorafWacht) { return $false }
    try { $tot = [datetime]::ParseExact([string]$stand.voorafWacht, 'yyyy-MM-dd HH:mm', $VerhaalInv) } catch { return $false }
    return ($nu -lt $tot -and ($tot - $nu).TotalMinutes -le $VerhaalWachtMinuten)      # klok teruggezet: niet blijven wachten
}
# Is het verhaal vooraf gemist? Geeft de starttijd van die stream, of $null. Dat kan als de clip-hulp in het hele tijdvak
# niet toe kwam aan het verhaal: pc uit of in slaapstand, of te lang bezig met clips maken. Tot 3 uur na de start; daarna
# heb je er niets meer aan. $Ingesteld = wanneer de instellingen voor het laatst bewaard zijn: zette je het verhaal pas aan
# (of veranderde je de tijd) toen het tijdvak al bijna voorbij was, dan is er niets gemist.
function Verhaal-Gemist($cfg, $stand, [datetime]$nu, [datetime]$Ingesteld) {
    if (-not $cfg.Aan -or -not $cfg.Vooraf) { return $null }
    foreach ($s in @(Verhaal-Starts $cfg $nu)) {
        if ($nu -lt $s.AddMinutes(-5) -or $nu -gt $s.AddHours(3)) { continue }
        if ((Verhaal-IsGeweest $stand $s) -or $Ingesteld -gt $s.AddMinutes(-7)) { continue }
        return $s
    }
    return $null
}
# Mag Kliplab nu bij Twitch kijken of je live bent? Rond je starttijd (een half uur ervoor tot 6 uur erna), of als
# OBS aan het opnemen is. Zo vraagt hij het niet de hele dag elke minuut.
function Verhaal-LiveVenster($cfg, [datetime]$nu, [bool]$opname = $false) {
    if (-not $cfg.Aan -or -not $cfg.Live) { return $false }
    if ($opname) { return $true }
    foreach ($s in @(Verhaal-Starts $cfg $nu)) { if ($nu -ge $s.AddMinutes(-30) -and $nu -le $s.AddHours(6)) { return $true } }
    return $false
}
# Hoort er bij deze live-melding een nieuw verhaal? Niet als het voor dezelfde uitzending al gestuurd is, en niet
# binnen 6 uur na het vorige (een stream die even wegvalt en opnieuw start is dezelfde avond).
function Verhaal-MoetLive($stand, [string]$gestart, [datetime]$nu) {
    if ($gestart -and [string]$stand.liveStart -eq $gestart) { return $false }
    $vorige = [datetime]::MinValue
    if ([string]$stand.liveTijd) { try { $vorige = [datetime]::ParseExact([string]$stand.liveTijd, 'yyyy-MM-dd HH:mm', $VerhaalInv) } catch { } }
    return (($nu - $vorige).TotalHours -ge 6)
}

# Vraagt de Kliplab-server of het kanaal nu live is. Geeft Live (bool) en Gestart (tekst van Twitch), of $null als het
# niet lukte (geen internet).
function Verhaal-IsLive([string]$Server, [string]$Kanaal) {
    $k = Verhaal-Kanaalnaam $Kanaal
    if (-not $k -or -not $Server) { return $null }
    try { $r = Invoke-RestMethod -TimeoutSec 15 -Uri ($Server.TrimEnd('/') + '/twitch/game?login=' + $k.ToLower()) } catch { return $null }
    if (-not $r) { return $null }
    return [pscustomobject]@{ Live = [bool]$r.live; Gestart = [string]$r.started_at }
}
function Verhaal-Kanaalnaam([string]$Kanaal) { return (([string]$Kanaal).Trim().TrimStart('@', '#') -replace '[^A-Za-z0-9_]', '') }

# ------------------------------------------------------------------------------------------- de foto kiezen
# Eigen foto's: de eerste (op naam) die nog niet gebruikt is. Zijn ze allemaal geweest, dan begint hij opnieuw.
function Verhaal-KiesFoto([string]$FotoMap, $stand) {
    if (-not $FotoMap -or -not (Test-Path -LiteralPath $FotoMap)) { return $null }
    $alle = @(Get-ChildItem -LiteralPath $FotoMap -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -match '^\.(jpg|jpeg|png)$' } | Sort-Object Name)
    if (-not $alle.Count) { return $null }
    $nieuw = @($alle | Where-Object { @($stand.fotos) -notcontains $_.Name })
    if (-not $nieuw.Count) { $stand.fotos = @(); $nieuw = $alle }
    return $nieuw[0]
}
# De sterkste clip van de laatste stream (hooguit 14 dagen oud) waarvan het origineel er nog is. Alleen clips met label
# Top of Goed, zonder iets om na te kijken, niet vooral menu of landkaart, niet afgekeurd en niets van je privélijst. Een clip die al gebruikt is, komt pas
# weer aan de beurt als de andere geweest zijn.
function Verhaal-ClipStream([string]$naam) {
    $m = [regex]::Match($naam, '(\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2})')
    if (-not $m.Success) { return $null }
    try { return [datetime]::ParseExact($m.Groups[1].Value, 'yyyy-MM-dd HH-mm-ss', $VerhaalInv) } catch { return $null }
}
# Mag een beeld uit deze clip in een verhaal? Niet als je de clip hebt afgekeurd, en niet als er iets van je privélijst
# in zit of hij daarvoor nog niet beluisterd is. (De functies van het keuren en de privélijst zijn er in de clip-hulp;
# ontbreken ze, zoals in een losse test, dan mag het.)
function Verhaal-MagClip([string]$CfgMap, [string]$SocialsMap, [string]$naam) {
    if (-not $CfgMap) { return $true }
    if (Get-Command Telefoon-Lees -ErrorAction SilentlyContinue) {
        try {
            $t = Telefoon-Lees $CfgMap
            $c = $t.Clips.PSObject.Properties[$naam]
            if ($c -and [string]$c.Value.Status -eq 'afgekeurd') { return $false }
        } catch { return $false }
    }
    if ((Get-Command Prive-Lees -ErrorAction SilentlyContinue) -and (Get-Command Prive-Controleer -ErrorAction SilentlyContinue)) {
        try {
            $lijst = Prive-Lees $CfgMap
            if ($lijst -and $lijst.Aan) {
                $tekst = ''; $hook = ''
                try { $tekst = [IO.File]::ReadAllText((Join-Path $SocialsMap ($naam + ' - tekst.txt')), [Text.Encoding]::UTF8) } catch { }
                try { $hook = [string]([IO.File]::ReadAllText((Join-Path $SocialsMap ($naam + ' - info.json')), [Text.Encoding]::UTF8) | ConvertFrom-Json).hook } catch { }
                if ([string](Prive-Controleer $CfgMap $lijst (Join-Path $SocialsMap ($naam + ' - staand.mp4')) '' $tekst $hook).Soort) { return $false }
            }
        } catch { return $false }
    }
    return $true
}
function Verhaal-BesteClip([string]$SocialsMap, [string[]]$ClipMappen, $stand, [datetime]$nu, [string]$CfgMap = '') {
    if (-not $SocialsMap -or -not (Test-Path -LiteralPath $SocialsMap)) { return $null }
    $kand = @()
    foreach ($f in @(Get-ChildItem -LiteralPath $SocialsMap -File -Filter '* - info.json' -ErrorAction SilentlyContinue)) {
        $naam = $f.Name -replace ' - info\.json$', ''
        $stream = Verhaal-ClipStream $naam
        if ($null -eq $stream -or ($nu - $stream).TotalDays -gt 14 -or $stream -gt $nu) { continue }
        $i = $null
        try { $i = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8) | ConvertFrom-Json } catch { continue }
        if ([string]$i.label -notin 'Top', 'Goed') { continue }
        if (@($i.nakijken | Where-Object { $_ }).Count) { continue }
        $menu = 0.0; $kaart = 0.0
        try { $menu = [double]$i.menu } catch { }
        try { $kaart = [double]$i.kaart } catch { }
        if ($menu -gt 0.3 -or $kaart -gt 0.3) { continue }
        $score = 0; try { $score = [int]$i.score } catch { }
        $kand += [pscustomobject]@{ Naam = $naam; Stream = $stream; Score = $score }
    }
    if (-not $kand.Count) { return $null }
    $laatste = ($kand | Sort-Object Stream -Descending | Select-Object -First 1).Stream
    $rij = @($kand | Where-Object { $_.Stream -eq $laatste } | Sort-Object @{ Expression = 'Score'; Descending = $true }, Naam)
    $nieuw = @($rij | Where-Object { @($stand.clips) -notcontains $_.Naam })
    if (-not $nieuw.Count) { $nieuw = $rij }
    foreach ($k in $nieuw) {
        if (-not (Verhaal-MagClip $CfgMap $SocialsMap $k.Naam)) { continue }
        foreach ($map in @($ClipMappen | Where-Object { $_ -and (Test-Path -LiteralPath $_) })) {
            $o = Get-ChildItem -LiteralPath $map -File -Recurse -Filter ($k.Naam + '.mp4') -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($o) { return [pscustomobject]@{ Naam = $k.Naam; Pad = $o.FullName; Score = $k.Score } }
        }
    }
    return $null
}
# Eigen foto en clipbeeld om en om. Is er maar een van de twee, dan die. Geen van beide: Soort 'geen'.
function Verhaal-KiesBron($cfg, $stand, [string]$SocialsMap, [string[]]$ClipMappen, [datetime]$nu, [string]$CfgMap = '') {
    $foto = Verhaal-KiesFoto (Verhaal-FotoMap $cfg) $stand
    $clip = Verhaal-BesteClip $SocialsMap $ClipMappen $stand $nu $CfgMap
    $eigen = { [pscustomobject]@{ Soort = 'eigen'; Pad = $foto.FullName; Naam = $foto.Name } }
    $beeld = { [pscustomobject]@{ Soort = 'clip'; Pad = $clip.Pad; Naam = $clip.Naam } }
    if ($foto -and $clip) { if ([string]$stand.laatsteBron -eq 'eigen') { return (& $beeld) } else { return (& $eigen) } }
    if ($foto) { return (& $eigen) }
    if ($clip) { return (& $beeld) }
    return [pscustomobject]@{ Soort = 'geen'; Pad = ''; Naam = '' }
}
function Verhaal-Onthoud($stand, $bron) {
    if ($bron.Soort -eq 'eigen') { $stand.laatsteBron = 'eigen'; $stand.fotos = @(@($stand.fotos) + $bron.Naam | Select-Object -Unique) }
    elseif ($bron.Soort -eq 'clip') { $stand.laatsteBron = 'clip'; $stand.clips = @(@(@($stand.clips) + $bron.Naam | Select-Object -Unique) | Select-Object -Last 40) }
}

# ------------------------------------------------------------------------------------------- het plaatje maken
function Verhaal-Q([string]$a) {
    if ($a -eq '') { return '""' }
    if ($a -notmatch '[\s"]') { return $a }
    return '"' + (($a -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"'
}
# ffmpeg of ffprobe starten in $map (de teksten en het lettertype staan daar, zodat er geen schijfletter in het filter komt).
function Verhaal-Start([string]$exe, [string[]]$argumenten, [string]$map, [int]$maxSec = 180) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exe
    $psi.Arguments = (($argumenten | ForEach-Object { Verhaal-Q $_ }) -join ' ')
    $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.CreateNoWindow = $true
    if ($map) { $psi.WorkingDirectory = $map }
    $pr = [System.Diagnostics.Process]::Start($psi)
    try { $pr.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch { }
    $fout = $pr.StandardError.ReadToEndAsync(); $uit = $pr.StandardOutput.ReadToEndAsync()
    if (-not $pr.WaitForExit($maxSec * 1000)) { try { $pr.Kill() } catch { }; return [pscustomobject]@{ Code = -1; Uit = ''; Fout = ('duurde langer dan ' + $maxSec + ' seconden') } }
    $pr.WaitForExit()
    return [pscustomobject]@{ Code = $pr.ExitCode; Uit = $uit.Result; Fout = $fout.Result }
}
function Verhaal-LaatsteRegel([string]$t) { return ((@(([string]$t) -split "`r?`n" | Where-Object { $_.Trim() }) | Select-Object -Last 1) -join '') }

# De teksten op het plaatje. Vooraf: "VANAVOND LIVE" (voor 18:00 "VANDAAG LIVE", voor 06:00 "VANNACHT LIVE") met de tijd. Live: "NU LIVE".
function Verhaal-Teksten([string]$Soort, [string]$Starttijd, [string]$Kanaal) {
    $k = Verhaal-Kanaalnaam $Kanaal
    $adres = $(if ($k) { 'twitch.tv/' + $k.ToLower() } else { '' })
    if ($Soort -eq 'live') {
        return [pscustomobject]@{ Kop = 'NU LIVE'; Groot = ''; Regel = 'Kom gezellig meekijken'; Onder = 'Tik hieronder op de link'; Adres = '' }
    }
    $ts = Verhaal-Tijd $Starttijd
    $kop = $(if ($null -ne $ts -and $ts.Hours -lt 6) { 'VANNACHT LIVE' } elseif ($null -ne $ts -and $ts.Hours -lt 18) { 'VANDAAG LIVE' } else { 'VANAVOND LIVE' })
    return [pscustomobject]@{ Kop = $kop; Groot = (Verhaal-TijdTekst $Starttijd); Regel = ''; Onder = $(if ($adres) { 'Link in bio' } else { '' }); Adres = $adres }
}
# Het filter voor ffmpeg. Invoer 0 is de foto (of een effen vlak), alles 1080x1920.
# Achtergrond: de foto beeldvullend en wazig; daaroverheen de hele foto passend in beeld; boven en onder een donkere
# waas zodat de tekst altijd leesbaar is. Teksten staan binnen de veilige zone van Instagram (niet in de bovenste 250
# en onderste 340 beeldpunten). Bij "live" blijft onder "Tik hieronder op de link" ruimte vrij voor de linksticker.
function Verhaal-Filter($t, [bool]$metFoto, [string]$Soort) {
    $f = @()
    if ($metFoto) {
        $f += '[0:v]split=2[a][b]'
        $f += '[a]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,gblur=sigma=28,eq=brightness=-0.12:saturation=1.15[bg]'
        $f += '[b]scale=1080:1920:force_original_aspect_ratio=decrease[fg]'
        $f += '[bg][fg]overlay=(W-w)/2:(H-h)/2[foto]'
    } else {
        $f += '[0:v]null[foto]'
    }
    $f += "color=c=black:s=1080x1920,format=rgba,geq=r=0:g=0:b=0:a='if(lt(Y,760),215*(1-Y/760),if(gt(Y,1100),235*min(1,(Y-1100)/560),0))'[waas]"
    $f += '[foto][waas]overlay=0:0:format=auto[v0]'
    $d = 'fontfile=letter.ttf:expansion=none:fontcolor=white'
    $delen = @()
    $accent = $(if ($Soort -eq 'live') { '0xE5202B' } else { '0xE8551C' })
    # Kop in een gekleurd vlak, gecentreerd.
    $delen += ("drawtext={0}:textfile=kop.txt:fontsize=64:x=(w-tw)/2:y=292:box=1:boxcolor={1}:boxborderw=26" -f $d, $accent)
    if ($t.Groot) { $delen += ("drawtext={0}:textfile=groot.txt:fontsize=230:x=(w-tw)/2:y=410:shadowcolor=black@0.55:shadowx=0:shadowy=6" -f $d) }
    if ($t.Regel) { $delen += ("drawtext={0}:textfile=regel.txt:fontsize=58:x=(w-tw)/2:y=440:shadowcolor=black@0.55:shadowx=0:shadowy=4" -f $d) }
    if ($Soort -eq 'live') {
        if ($t.Onder) { $delen += ("drawtext={0}:textfile=onder.txt:fontsize=50:x=(w-tw)/2:y=1290:shadowcolor=black@0.55:shadowx=0:shadowy=4" -f $d) }
    } else {
        if ($t.Adres) { $delen += ("drawtext={0}:textfile=adres.txt:fontsize=50:x=(w-tw)/2:y=1380:shadowcolor=black@0.55:shadowx=0:shadowy=4" -f $d) }
        if ($t.Onder) { $delen += 'drawtext=fontfile=letter.ttf:expansion=none:fontcolor=white@0.8:textfile=onder.txt:fontsize=40:x=(w-tw)/2:y=1466' }
    }
    $f += ('[v0]' + ($delen -join ',') + '[uit]')
    return ($f -join ';')
}
# Maakt het verhaal: een plaatje (jpg) en, als $MetVideo, een filmpje van 6 seconden om op Instagram te zetten.
# $Bron: Soort eigen (foto), clip (video, er wordt een beeld uit gehaald) of geen. Geeft Jpg en Mp4 terug.
function Verhaal-Maak {
    param([string]$Soort, $Bron, [string]$Starttijd, [string]$Kanaal, [string]$Ffmpeg, [string]$Ffprobe = '', [string]$UitMap, [string]$Naam, [switch]$MetVideo, [string]$AppMap = $PSScriptRoot)
    if (-not $Ffmpeg) { throw 'ffmpeg ontbreekt' }
    $letter = Join-Path $AppMap 'Unbounded-SemiBold.ttf'
    if (-not (Test-Path -LiteralPath $letter)) { throw 'het lettertype van Kliplab ontbreekt' }
    New-Item -ItemType Directory -Force -Path $UitMap | Out-Null
    $werk = Join-Path ([IO.Path]::GetTempPath()) ('kliplab-verhaal-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $werk | Out-Null
    try {
        Copy-Item -LiteralPath $letter -Destination (Join-Path $werk 'letter.ttf')
        $t = Verhaal-Teksten $Soort $Starttijd $Kanaal
        $utf = New-Object System.Text.UTF8Encoding($false)
        foreach ($p in @(@('kop', $t.Kop), @('groot', $t.Groot), @('regel', $t.Regel), @('onder', $t.Onder), @('adres', $t.Adres))) {
            if ($p[1]) { [IO.File]::WriteAllText((Join-Path $werk ($p[0] + '.txt')), [string]$p[1], $utf) }
        }
        # De foto klaarzetten als bron.png (rechtop gedraaid, niet groter dan nodig). Uit een clip: een beeld rond het midden.
        $metFoto = $false
        if ($Bron -and $Bron.Soort -in 'eigen', 'clip' -and (Test-Path -LiteralPath ([string]$Bron.Pad))) {
            $a = @('-hide_banner', '-loglevel', 'error', '-y')
            if ($Bron.Soort -eq 'clip') {
                $duur = 0.0
                if ($Ffprobe) {
                    $r = Verhaal-Start $Ffprobe @('-v', 'error', '-show_entries', 'format=duration', '-of', 'default=noprint_wrappers=1:nokey=1', [string]$Bron.Pad) $werk 30
                    [void][double]::TryParse(([string]$r.Uit).Trim(), [Globalization.NumberStyles]::Float, $VerhaalInv, [ref]$duur)
                }
                $van = $(if ($duur -gt 8) { $duur * 0.4 } else { 0.0 })
                $a += @('-ss', $van.ToString('0.00', $VerhaalInv), '-t', '4', '-i', [string]$Bron.Pad, '-vf', 'thumbnail=60,scale=1920:-2', '-frames:v', '1', 'bron.png')
            } else {
                $a += @('-i', [string]$Bron.Pad, '-vf', "scale='min(2160,iw)':-2", '-frames:v', '1', 'bron.png')
            }
            $r = Verhaal-Start $Ffmpeg $a $werk 120
            $metFoto = ($r.Code -eq 0 -and (Test-Path -LiteralPath (Join-Path $werk 'bron.png')))
        }
        $jpg = Join-Path $UitMap ($Naam + '.jpg')
        $a = @('-hide_banner', '-loglevel', 'error', '-y')
        if ($metFoto) { $a += @('-i', 'bron.png') } else { $a += @('-f', 'lavfi', '-i', 'color=c=0x15131F:s=1080x1920') }
        $a += @('-filter_complex', (Verhaal-Filter $t $metFoto $Soort), '-map', '[uit]', '-frames:v', '1', '-q:v', '3', 'verhaal.jpg')
        $r = Verhaal-Start $Ffmpeg $a $werk 120
        if ($r.Code -ne 0 -or -not (Test-Path -LiteralPath (Join-Path $werk 'verhaal.jpg'))) { throw ('het plaatje maken lukte niet: ' + (Verhaal-LaatsteRegel $r.Fout)) }
        Copy-Item -LiteralPath (Join-Path $werk 'verhaal.jpg') -Destination $jpg -Force
        $mp4 = ''
        if ($MetVideo) {
            $r = Verhaal-Start $Ffmpeg @('-hide_banner', '-loglevel', 'error', '-y', '-loop', '1', '-framerate', '30', '-i', 'verhaal.jpg', '-f', 'lavfi', '-i', 'anullsrc=r=44100:cl=stereo',
                '-t', '6', '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '20', '-pix_fmt', 'yuv420p', '-r', '30', '-c:a', 'aac', '-b:a', '96k', '-shortest', '-movflags', '+faststart', 'verhaal.mp4') $werk 180
            if ($r.Code -ne 0 -or -not (Test-Path -LiteralPath (Join-Path $werk 'verhaal.mp4'))) { throw ('het filmpje voor Instagram maken lukte niet: ' + (Verhaal-LaatsteRegel $r.Fout)) }
            $mp4 = Join-Path $UitMap ($Naam + '.mp4')
            Copy-Item -LiteralPath (Join-Path $werk 'verhaal.mp4') -Destination $mp4 -Force
        }
        return [pscustomobject]@{ Jpg = $jpg; Mp4 = $mp4; MetFoto = $metFoto }
    } finally { Remove-Item -LiteralPath $werk -Recurse -Force -ErrorAction SilentlyContinue }
}
# Een bron kiezen en het verhaal maken. Een foto die niet te lezen is (kapot, of een HEIC van een iPhone die .jpg heet)
# telt als gebruikt en Kliplab neemt de volgende. Anders koos hij elke keer dezelfde en bleef de achtergrond voorgoed effen.
# Geeft Jpg, Mp4, MetFoto en Overgeslagen (de namen die niet te lezen waren) terug.
function Verhaal-KiesEnMaak {
    param($Cfg, $Stand, [string]$SocialsMap, [string[]]$ClipMappen, [datetime]$Nu, [string]$CfgMap, [hashtable]$Maak)
    $over = @(); $v = $null
    for ($n = 0; $n -lt 5; $n++) {
        $bron = Verhaal-KiesBron $Cfg $Stand $SocialsMap $ClipMappen $Nu $CfgMap
        if ($over -contains $bron.Naam) { break }                       # alles is geweest: dan maar zonder foto
        $v = Verhaal-Maak -Bron $bron @Maak
        Verhaal-Onthoud $Stand $bron
        if ($v.MetFoto -or $bron.Soort -eq 'geen') { break }
        $over += $bron.Naam
    }
    return [pscustomobject]@{ Jpg = $v.Jpg; Mp4 = $v.Mp4; MetFoto = $v.MetFoto; Overgeslagen = @($over) }
}
# Oude gemaakte verhalen opruimen: alleen bestanden die Kliplab zelf maakte (verhaal-*.jpg en .mp4), ouder dan 7 dagen.
function Verhaal-Opruimen([string]$KlaarMap, [datetime]$nu) {
    foreach ($f in @(Get-ChildItem -LiteralPath $KlaarMap -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^verhaal-(vooraf|live)-\d{8}-\d{4}\.(jpg|mp4)$' -and $_.LastWriteTime -lt $nu.AddDays(-7) })) {
        Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue
    }
}

function Verhaal-OverTekst($namen) {
    $n = @($namen | Where-Object { $_ })
    if (-not $n.Count) { return '' }
    return (' Niet te lezen en overgeslagen: ' + ($n -join ', ') + '.')
}

# ------------------------------------------------------------------------------------------- naar de telefoon
# Het plaatje als melding met bijlage naar de telefoon (ntfy). $false als meldingen niet zijn ingesteld of het mislukt.
function Verhaal-StuurTelefoon([string]$Topic, [string]$Jpg, [string]$Titel, [string]$Tekst) {
    if (-not $Topic -or -not (Test-Path -LiteralPath $Jpg)) { return $false }
    $schoon = { param([string]$s) return (($s -replace '[^\x20-\x7E]', '') -replace '\s+', ' ').Trim() }   # kopteksten: alleen gewone tekens
    try {
        Invoke-RestMethod -TimeoutSec 60 -Method Put -Uri ('https://ntfy.sh/' + $Topic) -InFile $Jpg -ContentType 'image/jpeg' `
            -Headers @{ Filename = [IO.Path]::GetFileName($Jpg); Title = (& $schoon $Titel); Message = (& $schoon $Tekst); Tags = 'red_circle' } | Out-Null
        return $true
    } catch { return $false }
}

# ------------------------------------------------------------------------------------------- een ronde
# Wordt elke minuut aangeroepen door de clip-hulp. Doet hooguit een ding per ronde en geeft een regel voor het logboek
# terug ('' = niets te melden).
#   $Plaats  : { param($mp4) } zet het filmpje als verhaal op Instagram; geeft 'OK|...' of 'FOUT|reden'.
#   $Stuur   : { param($jpg, $titel, $tekst) } stuurt het plaatje naar de telefoon; geeft $true of $false.
#   $IsLive  : { } geeft Live en Gestart, of $null.
#   $Storing : { param($sleutel, $tekst) } laat in Kliplab zien dat er iets niet lukt ('' = opgelost). Zie storingen.ps1.
function Verhaal-Ronde {
    param([string]$CfgMap, [string]$SocialsMap, [string[]]$ClipMappen, [string]$Kanaal, [string]$Ffmpeg, [string]$Ffprobe = '',
        [scriptblock]$Plaats, [scriptblock]$Stuur, [scriptblock]$IsLive, [scriptblock]$Storing, [bool]$Opname = $false, [datetime]$Nu = (Get-Date), [string]$AppMap = $PSScriptRoot)
    $cfg = Verhaal-Lees $CfgMap
    $meld = { param([string]$sleutel, [string]$tekst) if ($Storing) { try { [void](& $Storing $sleutel $tekst) } catch { } } }
    # Staat het (deels) uit, dan hoort er ook geen melding over te blijven staan.
    if (-not $cfg.Aan -or -not $cfg.Vooraf) { & $meld 'verhaal:vooraf' '' }
    if (-not $cfg.Aan -or -not $cfg.Live) { & $meld 'verhaal:live' '' }
    # Kan er helemaal geen verhaal komen, dan staat dat in Kliplab en niet elke minuut in het logboek.
    $basis = ''
    if ($cfg.Aan -and $null -eq (Verhaal-Tijd ([string]$cfg.Starttijd))) { $basis = 'Verhaal op Instagram: de starttijd klopt niet, dus er komt geen verhaal. Vul hem opnieuw in bij Instellingen > Koppelingen > Verhaal op Instagram.' }
    elseif ($cfg.Aan -and -not $Ffmpeg) { $basis = 'Verhaal op Instagram: ffmpeg ontbreekt, dus er kan geen verhaal gemaakt worden.' }
    & $meld 'verhaal:basis' $basis
    if (-not $cfg.Aan -or $basis) { return '' }
    $stand = Verhaal-LeesStand $CfgMap
    $klaar = Verhaal-KlaarMap $cfg
    $adres = 'twitch.tv/' + (Verhaal-Kanaalnaam $Kanaal).ToLower()

    # 1. Het verhaal vooraf: maken en zelf op Instagram zetten.
    $start = Verhaal-MoetVooraf $cfg $stand $Nu
    if ($null -ne $start -and (Verhaal-MoetWachten $stand $Nu)) { $start = $null }
    $volgende = $Nu.AddMinutes($VerhaalWachtMinuten).ToString('yyyy-MM-dd HH:mm', $VerhaalInv)
    if ($null -ne $start) {
        $sleutel = $start.ToString('yyyy-MM-dd HH:mm', $VerhaalInv)
        # Ben je al live, dan klopt "Vanavond live, 21:00" niet meer. Tot 3 uur voor de start is dat deze stream (je begon
        # eerder) en komt er geen verhaal vooraf. Is het vroeger op de dag, dan wacht Kliplab tot je klaar bent.
        $l = $null; if ($IsLive) { try { $l = & $IsLive } catch { $l = $null } }
        if ($l -and $l.Live) {
            if (($start - $Nu).TotalHours -gt 3) { $stand.voorafWacht = $volgende; Verhaal-BewaarStand $CfgMap $stand; $start = $null }
            else {
                $stand.vooraf = $sleutel; $stand.voorafPogingen = 0; $stand.voorafWacht = ''
                Verhaal-BewaarStand $CfgMap $stand
                & $meld 'verhaal:vooraf' ''
                return ('Verhaal vooraf: je bent al live, dus er komt geen verhaal meer dat je om {0} begint.' -f (Verhaal-TijdTekst ([string]$cfg.Starttijd)))
            }
        }
    }
    if ($null -ne $start) {
        $oud = Verhaal-LeesStand $CfgMap
        $maak = @{ Soort = 'vooraf'; Starttijd = [string]$cfg.Starttijd; Kanaal = $Kanaal; Ffmpeg = $Ffmpeg; Ffprobe = $Ffprobe; UitMap = $klaar; Naam = ('verhaal-vooraf-' + $start.ToString('yyyyMMdd-HHmm', $VerhaalInv)); MetVideo = $true; AppMap = $AppMap }
        try { $v = Verhaal-KiesEnMaak -Cfg $cfg -Stand $stand -SocialsMap $SocialsMap -ClipMappen $ClipMappen -Nu $Nu -CfgMap $CfgMap -Maak $maak }
        catch {
            $stand.vooraf = $sleutel; Verhaal-BewaarStand $CfgMap $stand
            & $meld 'verhaal:vooraf' ('Verhaal op Instagram: er kwam geen verhaal vooraf, ' + $_.Exception.Message)
            return ('Verhaal vooraf: ' + $_.Exception.Message)
        }
        # Eerst onthouden, dan pas plaatsen (dat duurt soms minuten). Valt de pc uit of start de clip-hulp opnieuw, dan
        # komt hetzelfde verhaal niet twee keer online.
        $stand.vooraf = $sleutel; $stand.voorafGeplaatst = $sleutel; $stand.voorafWacht = ''
        $pogingen = [int]$stand.voorafPogingen; $stand.voorafPogingen = 0
        Verhaal-BewaarStand $CfgMap $stand
        $uit = 'FOUT|Instagram is niet ingesteld'
        if ($Plaats) { try { $uit = [string](& $Plaats $v.Mp4 | Select-Object -Last 1) } catch { $uit = 'FOUT|' + $_.Exception.Message } }
        Verhaal-Opruimen $klaar $Nu
        $foto = Verhaal-OverTekst $v.Overgeslagen
        if ($uit -like 'OK|*') {
            & $meld 'verhaal:vooraf' ''
            return ('Verhaal vooraf staat op Instagram (live om {0}, zonder link: die kan Instagram via een app niet plaatsen).{1}' -f (Verhaal-TijdTekst ([string]$cfg.Starttijd)), $foto)
        }
        # Geen verbinding (vaak: de pc is net aan): er staat zeker niets op Instagram, dus over 10 minuten opnieuw, zolang
        # dat voor de start kan. De foto telt dan niet als gebruikt.
        if ($uit -like ('FOUT|' + $VerhaalGeenNet + '*') -and $Nu.AddMinutes($VerhaalWachtMinuten) -lt $start.AddMinutes(-5)) {
            $oud.voorafWacht = $volgende; $oud.voorafPogingen = $pogingen + 1
            Verhaal-BewaarStand $CfgMap $oud
            if ($oud.voorafPogingen -ge 3) { & $meld 'verhaal:vooraf' ('Verhaal op Instagram: Kliplab krijgt geen verbinding met Instagram. Hij probeert het elke {0} minuten opnieuw, tot vlak voor je start.' -f $VerhaalWachtMinuten) }
            return $(if ($oud.voorafPogingen -eq 1) { 'Verhaal vooraf: geen verbinding met Instagram. Kliplab probeert het elke {0} minuten opnieuw.' -f $VerhaalWachtMinuten } else { '' })
        }
        # Lukt plaatsen niet, dan gaat het plaatje naar de telefoon, zodat je het zelf kunt delen.
        $stand.voorafGeplaatst = ''; Verhaal-BewaarStand $CfgMap $stand
        $reden = ($uit -replace '^FOUT\|', '')
        $gestuurd = $false
        if ($Stuur) { try { $gestuurd = [bool](& $Stuur $v.Jpg 'Kliplab: deel dit verhaal zelf' ('Vanzelf op Instagram zetten lukte niet. Deel dit plaatje als verhaal: live om ' + (Verhaal-TijdTekst ([string]$cfg.Starttijd)) + '.')) } catch { } }
        $waar = $(if ($gestuurd) { 'Het plaatje is naar je telefoon gestuurd.' } else { 'Het plaatje staat in ' + $klaar + '.' })
        & $meld 'verhaal:vooraf' ('Verhaal op Instagram zetten lukte niet: {0}. {1}' -f $reden, $waar)
        return ('Verhaal vooraf op Instagram zetten lukte niet: {0}. {1}{2}' -f $reden, $waar, $foto)
    }

    # Het tijdvak is voorbij en er is niets geprobeerd: een keer zeggen, met de datum erbij (de melding blijft staan).
    $ingesteld = [datetime]::MinValue
    try { $ingesteld = (Get-Item -LiteralPath (Verhaal-CfgPad $CfgMap) -ErrorAction Stop).LastWriteTime } catch { }
    $gemist = Verhaal-Gemist $cfg $stand $Nu $ingesteld
    if ($null -ne $gemist) {
        $stand.vooraf = $gemist.ToString('yyyy-MM-dd HH:mm', $VerhaalInv)
        Verhaal-BewaarStand $CfgMap $stand
        $tekst = 'Verhaal op Instagram: voor de stream van {0} kwam er geen verhaal vooraf. Kliplab kwam er tussen {1} en {2} niet aan toe: de pc stond uit of in slaapstand, of Kliplab was nog bezig met clips maken. Deel zelf een verhaal als je dat wilt.' -f `
            $gemist.ToString('dd-MM HH:mm', $VerhaalInv), $gemist.AddMinutes(-[int]$cfg.MinutenVooraf).ToString('HH:mm', $VerhaalInv), $gemist.AddMinutes(-5).ToString('HH:mm', $VerhaalInv)
        & $meld 'verhaal:vooraf' $tekst
        return $tekst
    }

    # 2. Ga je live: het live-verhaal naar je telefoon. Hooguit om de 2 minuten kijken.
    if (-not (Verhaal-LiveVenster $cfg $Nu $Opname) -or -not $IsLive) { return '' }
    $gekeken = [datetime]::MinValue
    if ([string]$stand.liveGekeken) { try { $gekeken = [datetime]::ParseExact([string]$stand.liveGekeken, 'yyyy-MM-dd HH:mm:ss', $VerhaalInv) } catch { } }
    if (($Nu - $gekeken).TotalSeconds -lt 110 -and $gekeken -le $Nu) { return '' }
    $stand.liveGekeken = $Nu.ToString('yyyy-MM-dd HH:mm:ss', $VerhaalInv)
    if (-not (Verhaal-Kanaalnaam $Kanaal)) {
        $stand.liveMis = 15        # zodat de melding weggaat zodra het wel lukt
        Verhaal-BewaarStand $CfgMap $stand
        & $meld 'verhaal:live' 'Verhaal bij live gaan: Kliplab weet je Twitch-kanaal niet. Vul je kanaalnaam in bij Instellingen.'
        return ''
    }
    $l = $null; try { $l = & $IsLive } catch { $l = $null }
    # Geen antwoord (geen internet, of Twitch doet het niet): na een half uur staat het in Kliplab.
    if ($l) {
        if ($stand.liveMis -ge 15) { & $meld 'verhaal:live' '' }
        $stand.liveMis = 0
    } else {
        $stand.liveMis++
        if ($stand.liveMis -eq 15) { & $meld 'verhaal:live' 'Verhaal bij live gaan: Kliplab kan al een half uur niet zien of je live bent (geen antwoord van Twitch of de Kliplab-server). Ben je live, deel dan zelf een verhaal.' }
    }
    if (-not $l -or -not $l.Live -or -not (Verhaal-MoetLive $stand ([string]$l.Gestart) $Nu)) { Verhaal-BewaarStand $CfgMap $stand; return '' }
    $stand.liveStart = [string]$l.Gestart; $stand.liveTijd = $Nu.ToString('yyyy-MM-dd HH:mm', $VerhaalInv)
    $maak = @{ Soort = 'live'; Starttijd = [string]$cfg.Starttijd; Kanaal = $Kanaal; Ffmpeg = $Ffmpeg; Ffprobe = $Ffprobe; UitMap = $klaar; Naam = ('verhaal-live-' + $Nu.ToString('yyyyMMdd-HHmm', $VerhaalInv)); AppMap = $AppMap }
    try { $v = Verhaal-KiesEnMaak -Cfg $cfg -Stand $stand -SocialsMap $SocialsMap -ClipMappen $ClipMappen -Nu $Nu -CfgMap $CfgMap -Maak $maak }
    catch {
        Verhaal-BewaarStand $CfgMap $stand
        & $meld 'verhaal:live' ('Verhaal bij live gaan: er kwam geen verhaal, ' + $_.Exception.Message)
        return ('Verhaal bij live gaan: ' + $_.Exception.Message)
    }
    $foto = Verhaal-OverTekst $v.Overgeslagen
    $gestuurd = $false
    if ($Stuur) { try { $gestuurd = [bool](& $Stuur $v.Jpg 'Kliplab: je bent live, deel dit verhaal' ('Deel dit plaatje als verhaal op Instagram en plak er de linksticker op: ' + $adres)) } catch { } }
    Verhaal-BewaarStand $CfgMap $stand
    if ($gestuurd) { & $meld 'verhaal:live' ''; return ('Je bent live: het verhaal is naar je telefoon gestuurd. Deel het op Instagram met de linksticker naar ' + $adres + '.' + $foto) }
    & $meld 'verhaal:live' ('Verhaal bij live gaan: naar je telefoon sturen lukte niet. Het staat klaar in ' + $klaar + '. Staan meldingen aan (Instellingen > Koppelingen > Meldingen op je telefoon) en is er internet?')
    return ('Je bent live: het verhaal staat klaar in ' + $klaar + '. Naar je telefoon sturen lukte niet: staan meldingen aan (Instellingen > Koppelingen > Meldingen op je telefoon) en is er internet?')
}
