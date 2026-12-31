# Kliplab - menu's en laadschermen herkennen in een clip (gebruikt door maak-staand).
# Een moment kan leuk klinken terwijl het spelbeeld nog in het PS5-menu staat ("Game spelen", "Trofeeen",
# "Vrienden die dit spelen") of in het partyscherm ("Spraakchat in party", "Gedeeld scherm"), of in een
# laadscherm. Dat is geen clip. Werkt zonder Claude en zonder internet: ffmpeg haalt 1 beeld per seconde uit het
# spelbeeld en de tekstlezer van Windows (game-tekst.ps1) leest wat er staat.
#  - Begint de clip in het menu, dan gaat dat stuk eraf (als het hoogtepunt erna komt).
#  - Is daarna nog steeds veel menu in beeld, dan wordt de clip overgeslagen of krijgt hij een lage viraal-score.
# Gevonden op de echte clip "2026-12-10 23-41-45 moment 10" (19 dec gepost als Top-clip, 11 van de 16 s menu).
#  - Ook het wachtrijscherm van een server telt ("You are waiting in the server queue"): op 24 december stonden er
#    5 zulke clips klaar met score 93 tot 100, want er wordt gepraat en gelachen tijdens het wachten.
#  - Ook het pauze- en startscherm van de stream ("Be right back", "Stream starting soon"): op 28 december stond er zo'n
#    clip klaar met score 100, want er klonk muziek en gelach terwijl er niets te zien was.
#    Staat de tekst er in sierletters (kerstscherm "Starting soon", 29 december, score 100), dan leest de tekstlezer hem
#    niet. Daarom kijkt webcam.py ook of het beeld stilstaat terwijl er niemand te zien is (StilGrens).
#  - De landkaart van Arma Reforger is geen menu (even kijken hoort bij het spel). Is er bijna de hele clip alleen
#    de kaart te zien, dan wordt de clip Zwak: hij gaat niet vanzelf online, zelf goedkeuren kan altijd.
#    Niet bij clips die je zelf knipte met F9: dat moment koos je bewust.
#    De tekstlezer mist de kaart als er weinig of heel kleine plaatsnamen op staan (31 december: 3 van 63 echte clips
#    waren bijna alleen kaart en toch Top). Daarom zoekt beeld.py ook naar het raster van de kaart (Menu-KaartBeeld).
#  - Clips die al klaarstonden worden een keer nagekeken (Menu-ControleerKlaar).

# Woorden in kleine letters, alleen a-z (een e met trema valt weg: "Trofeeen" wordt "trofee n").
# Sterk = komt in een game zelf (bijna) niet voor: 1 is genoeg. Zwak = telt alleen samen met een ander woord.
$script:MenuSterk = @(
    'game spelen', 'trofee', 'vrienden die dit spelen', 'spraakchat', 'gedeeld scherm', 'officieel nieuws', 'game base',
    'play game', 'trophies', 'friends who play', 'voice chat', 'share screen', 'official news',
    'loading', 'bezig met laden', 'even geduld', 'please wait', 'connecting to server', 'verbinding maken',
    # Wachtrij van een server (Arma Reforger)
    'waiting in the server queue', 'position in queue', 'maximum queue size', 'leave queue',
    # Pauze- en startscherm van de stream zelf
    'be right back', 'taking short break', 'taking a short break', 'stay tuned', 'starting soon', 'welcome to the stream', 'stream begint zo')
$script:MenuZwak = @('activiteiten', 'activities', 'doelstellingen', 'is online', 'kortingen', 'party')
# Plaatsen op de kaart van Arma Reforger (Everon), zoals ze op echte beelden staan. In het spel zelf staan er hooguit
# een paar tegelijk in beeld ("SEIZE COASTAL BASE CHOTAIN"); op de kaart veel meer.
$script:KaartPlaatsen = @('montignac', 'provins', 'entre deux', 'chotain', 'lamentin', 'villeneuve', 'tyrone', 'meaux', 'gravette',
    'figari', 'durras', 'regina', 'laruns', 'camurac', 'levie', 'morton', 'le moule', 'pinewood lake', 'calvary hill', 'tiller s find',
    'old wood', 'simon s wood', 'fisherman s bay', 'southern gulf', 'halcyon strait', 'morton valley', 'military hospital',
    'hornbeam valley', 'crabapple bay', 'spaniard s bay')
$script:KaartMinPlaatsen = 4
$script:KaartMinReeks = 3            # zoveel keer twee opvolgende kaartcoordinaten (034 035 036 037)
$script:KaartGrens = 0.6             # zoveel van de clip alleen kaart: Zwak
$script:StilGrens = 0.8              # zoveel van de clip stilstaand beeld zonder iemand erbij: Zwak
$script:MenuCheckVersie = 3          # ophogen als de herkenning verandert: dan worden klaarstaande clips opnieuw nagekeken
$script:MenuMaxBeelden = 60          # hoogstens zoveel seconden bekijken (langere clips: alleen het begin)

function Menu-Schoon([string]$t) { return ' ' + (($t.ToLower() -replace '[^a-z]+', ' ').Trim()) + ' ' }

# Staat er een menu of laadscherm in beeld (tekst van 1 beeld)?
function Menu-IsMenu([string]$Tekst) {
    if (-not $Tekst) { return $false }
    $s = Menu-Schoon $Tekst
    foreach ($w in $script:MenuSterk) { if ($s.Contains(' ' + $w + ' ')) { return $true } }
    $n = @($script:MenuZwak | Where-Object { $s.Contains(' ' + $_ + ' ') }).Count
    return ($n -ge 2)
}

# Staat de landkaart groot in beeld? Veel plaatsnamen tegelijk, of (ingezoomd) de coordinaten langs de rand.
function Menu-IsKaart([string]$Tekst) {
    if (-not $Tekst) { return $false }
    $s = Menu-Schoon ($Tekst -replace '[\u00e9\u00e8\u00c9]', 'e')
    if (@($script:KaartPlaatsen | Where-Object { $s.Contains(' ' + $_ + ' ') }).Count -ge $script:KaartMinPlaatsen) { return $true }
    # Alleen getallen met een 0 ervoor (034, 07); tijden, frequenties en afstanden tellen niet mee (0:34, 38.05, 034 m).
    $nr = @{}
    foreach ($m in [regex]::Matches($Tekst, '(?<![\w.:,])0\d{1,2}(?![\w.:,])')) { $nr[$m.Value] = $true }
    $reeks = @($nr.Keys | Where-Object { $nr.ContainsKey(([int]$_ + 1).ToString('0' * $_.Length)) }).Count
    return ($reeks -ge $script:KaartMinReeks)
}
# Welk deel van de clip is de landkaart te zien (0 tot 1), gemeten aan het raster en de kleur (beeld.py --kaart)?
# $null = niet te meten (geen Python of ffmpeg lukte niet): dan telt alleen wat de tekstlezer vond.
function Menu-KaartBeeld([string]$Ffmpeg, [string]$Pad, [double]$Start, [double]$Eind, [switch]$Staand) {
    $bp = Join-Path $PSScriptRoot 'beeld.py'
    if (-not $script:py -or -not (Test-Path -LiteralPath $bp) -or $Eind - $Start -lt 1) { return $null }
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $tot = [Math]::Min($Eind, $Start + [double]$script:MenuMaxBeelden)
    $arg = @('-E', '-P', $bp, $Pad, '--kaart', '--start', $Start.ToString('0.000', $inv), '--eind', $tot.ToString('0.000', $inv), '--ffmpeg', $Ffmpeg)
    if ($Staand) { $arg += '--staand' }
    try {
        $r = Start-Tool $script:py $arg '' 300
        $m = [regex]::Match([string]$r.Uit, '\{[\s\S]*\}')
        if (-not $m.Success) { return $null }
        $j = $m.Value | ConvertFrom-Json
        if ($null -eq $j.kaart) { return $null }
        return [double]$j.kaart
    } catch { return $null }
}
# Welk deel van de beelden is $true (0 tot 1)?
function Menu-Deel([bool[]]$Beelden) {
    $b = @($Beelden); if (-not $b.Count) { return 0.0 }
    return [Math]::Round(@($b | Where-Object { $_ }).Count / [double]$b.Count, 2)
}

# Wat doen we ermee? $Menu = per seconde (vanaf $Start) $true/$false. $Piek = tijd van het hoogtepunt of $null.
# Geeft Start (misschien later: het menu aan het begin eraf), Deel (welk deel van wat overblijft menu is, 0 tot 1)
# en Weg (seconden die er aan het begin af gaan).
function Menu-Plan([bool[]]$Menu, [double]$Start, [double]$Eind, $Piek = $null, [double]$MinDuur = 5.0) {
    $uit = [pscustomobject]@{ Start = $Start; Deel = 0.0; Weg = 0.0 }
    $m = @($Menu)
    if (-not $m.Count -or $Eind -le $Start) { return $uit }
    $k = 0; while ($k -lt $m.Count -and $m[$k]) { $k++ }
    if ($k -gt 0 -and $k -lt $m.Count) {
        $nieuw = $Start + $k
        $piekOk = ($null -eq $Piek) -or ([double]$Piek -ge $nieuw + 0.5)
        if ($piekOk -and ($Eind - $nieuw) -ge $MinDuur) { $uit.Start = $nieuw; $uit.Weg = [double]$k; $m = @($m[$k..($m.Count - 1)]) }
    }
    $uit.Deel = [Math]::Round(@($m | Where-Object { $_ }).Count / [double]$m.Count, 2)
    return $uit
}

# De tekst in beeld, 1 beeld per seconde tussen $Start en $Eind. $null = niet te meten (geen tekstlezer op deze pc, of
# ffmpeg lukte niet). -Staand: een klare staande clip in plaats van de opname.
function Menu-Teksten([string]$Ffmpeg, [string]$Pad, [double]$Start, [double]$Eind, [string]$Werk, [switch]$Staand) {
    if ($Eind - $Start -lt 1) { return $null }
    if (-not (GameTekst-Start)) { return $null }
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $map = Join-Path $Werk 'menu-beelden'
    try {
        if (Test-Path -LiteralPath $map) { Remove-Item -LiteralPath $map -Recurse -Force -ErrorAction SilentlyContinue }
        New-Item -ItemType Directory -Force -Path $map | Out-Null
        $map = (Resolve-Path -LiteralPath $map).ProviderPath
        $duur = [Math]::Min($Eind - $Start, [double]$script:MenuMaxBeelden)
        # Opname: zelfde stuk spelbeeld als de meting in maak-staand (zonder de webcam rechts), begin van elke seconde.
        # Staande clip: het midden (het spelbeeld), vergroot, want de letters zijn daar kleiner.
        $filter = 'scale=1920:1080,crop=1180:1080:70:0,fps=1:round=down'
        if ($Staand) { $filter = 'scale=1080:1920,crop=1080:1260:0:400,scale=1620:-2,fps=1:round=down' }
        & $Ffmpeg -y -nostdin -loglevel quiet -ss $Start.ToString('0.000', $inv) -i $Pad -t $duur.ToString('0.000', $inv) -an `
            -vf $filter -q:v 3 (Join-Path $map 'b%03d.jpg') 2>$null | Out-Null
        $beelden = @(Get-ChildItem -LiteralPath $map -Filter 'b*.jpg' -ErrorAction SilentlyContinue | Sort-Object Name)
        if (-not $beelden.Count) { return $null }
        $uit = New-Object System.Collections.Generic.List[string]
        foreach ($b in $beelden) {
            $t = ''
            try { $t = GameTekst-Lees $b.FullName } catch { }
            $uit.Add([string]$t)
        }
        return , $uit.ToArray()
    } catch { return $null }
    finally { Remove-Item -LiteralPath $map -Recurse -Force -ErrorAction SilentlyContinue }
}

# Clips die al klaarstaan en gemaakt zijn voor deze herkenning: een keer nakijken, de nieuwste eerst, hooguit $Max per
# ronde. Is er vooral menu, wachtrij of kaart te zien, dan wordt de clip Zwak (score 40) en zegt Kliplab waarom. De
# video en de tekst blijven zoals ze zijn, en een clip die je zelf goedkeurt gaat gewoon door.
# Geeft per aangepaste clip: Naam, Score (oud) en Wat. $Gepost = momenten die al online staan (die blijven zoals ze zijn).
function Menu-ControleerKlaar {
    param([string]$Socials, [string]$Ffmpeg, [string]$Werk, [string]$KlaarPad, $Gepost = @{}, [int]$Max = 3)
    if (-not $Socials -or -not (Test-Path -LiteralPath $Socials)) { return }
    # Alles al nagekeken met deze versie: niet elke minuut alle clips openen (nieuwe clips zijn bij het maken nagekeken).
    try { if ((Test-Path -LiteralPath $KlaarPad) -and [IO.File]::ReadAllText($KlaarPad).Trim() -eq [string]$script:MenuCheckVersie) { return } } catch { }
    if (-not (GameTekst-Start)) { return }
    $gedaan = 0
    foreach ($f in @(Get-ChildItem -LiteralPath $Socials -Filter '* - staand.mp4' -File -ErrorAction SilentlyContinue | Sort-Object Name -Descending)) {
        if ($f.Length -eq 0) { continue }
        $naam = $f.BaseName -replace '\s*-\s*staand$', ''
        # Alleen gevonden momenten hebben een sleutel; zelf geknipte F9-clips niet.
        $sleutel = ''; if ($naam -match '(\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}) moment (\d+)') { $sleutel = ('{0} m{1:D2}' -f $Matches[1], [int]$Matches[2]) }
        if ($sleutel -and $Gepost -and $Gepost.ContainsKey($sleutel)) { continue }
        $ip = Join-Path $Socials ($naam + ' - info.json')
        $info = $null; try { if (Test-Path -LiteralPath $ip) { $info = [IO.File]::ReadAllText($ip) | ConvertFrom-Json } } catch { }
        if (-not $info) { continue }
        # Zonder score of al Zwak: nakijken verandert niets.
        if ($null -eq $info.score -or [string]$info.score -eq '' -or [int]$info.score -lt 45) { continue }
        if (($info.PSObject.Properties.Name -contains 'menuCheck') -and [int]$info.menuCheck -ge $script:MenuCheckVersie) { continue }
        if ($gedaan -ge $Max) { return }        # de volgende ronde verder
        $gedaan++
        $t = Menu-Teksten $Ffmpeg $f.FullName 0 ([double]$script:MenuMaxBeelden) $Werk -Staand
        $menu = 0.0; $kaart = 0.0
        if ($t) {
            $menu = Menu-Deel ([bool[]]@($t | ForEach-Object { Menu-IsMenu $_ }))
            $kaart = Menu-Deel ([bool[]]@($t | ForEach-Object { Menu-IsKaart $_ }))
        }
        if ($sleutel -and $menu -lt 0.6 -and $kaart -lt $script:KaartGrens) {
            $kb = Menu-KaartBeeld $Ffmpeg $f.FullName 0 ([double]$script:MenuMaxBeelden) -Staand
            if ($null -ne $kb) { $kaart = [Math]::Max($kaart, $kb) }
        }
        $oud = [int]$info.score; $wat = ''
        # Strenger dan bij het maken (0,6 in plaats van 0,25): in een klare clip staan ook ondertitels in beeld.
        if ($menu -ge 0.6) { $wat = 'vooral menu, laadscherm, wachtrij of pauzescherm in beeld' }
        elseif ($kaart -ge $script:KaartGrens -and $sleutel) { $wat = 'vooral de landkaart in beeld' }
        if ($wat) {
            $info | Add-Member -NotePropertyName score -NotePropertyValue 40 -Force
            $info | Add-Member -NotePropertyName label -NotePropertyValue 'Zwak' -Force
            $info | Add-Member -NotePropertyName scoreVoorCheck -NotePropertyValue $oud -Force
            if ($menu -ge 0.6) { $info | Add-Member -NotePropertyName menu -NotePropertyValue $menu -Force }
            $info | Add-Member -NotePropertyName kaart -NotePropertyValue $kaart -Force
        }
        $info | Add-Member -NotePropertyName menuCheck -NotePropertyValue $script:MenuCheckVersie -Force
        try { [IO.File]::WriteAllText($ip, ($info | ConvertTo-Json -Depth 4), (New-Object System.Text.UTF8Encoding($false))) } catch { continue }
        if ($wat) { [pscustomobject]@{ Naam = $naam; Score = $oud; Wat = $wat } }
    }
    if ($gedaan -eq 0) { try { [IO.File]::WriteAllText($KlaarPad, [string]$script:MenuCheckVersie) } catch { } }
}
