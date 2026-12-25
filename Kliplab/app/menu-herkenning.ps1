# Kliplab - menu's en laadschermen herkennen in een clip (gebruikt door maak-staand).
# Een moment kan leuk klinken terwijl het spelbeeld nog in het PS5-menu staat ("Game spelen", "Trofeeen",
# "Vrienden die dit spelen") of in het partyscherm ("Spraakchat in party", "Gedeeld scherm"), of in een
# laadscherm. Dat is geen clip. Werkt zonder Claude en zonder internet: ffmpeg haalt 1 beeld per seconde uit het
# spelbeeld en de tekstlezer van Windows (game-tekst.ps1) leest wat er staat.
#  - Begint de clip in het menu, dan gaat dat stuk eraf (als het hoogtepunt erna komt).
#  - Is daarna nog steeds veel menu in beeld, dan wordt de clip overgeslagen of krijgt hij een lage viraal-score.
# Gevonden op de echte clip "2026-12-10 23-41-45 moment 10" (19 dec gepost als Top-clip, 11 van de 16 s menu).

# Woorden in kleine letters, alleen a-z (een e met trema valt weg: "Trofeeen" wordt "trofee n").
# Sterk = komt in een game zelf (bijna) niet voor: 1 is genoeg. Zwak = telt alleen samen met een ander woord.
$script:MenuSterk = @(
    'game spelen', 'trofee', 'vrienden die dit spelen', 'spraakchat', 'gedeeld scherm', 'officieel nieuws', 'game base',
    'play game', 'trophies', 'friends who play', 'voice chat', 'share screen', 'official news',
    'loading', 'bezig met laden', 'even geduld', 'please wait', 'connecting to server', 'verbinding maken')
$script:MenuZwak = @('activiteiten', 'activities', 'doelstellingen', 'is online', 'kortingen', 'party')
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

# 1 beeld per seconde van het spelbeeld tussen $Start en $Eind, en per beeld: menu of niet.
# $null = niet te meten (geen tekstlezer op deze pc, of ffmpeg lukte niet); dan verandert er niets.
function Menu-Meet([string]$Ffmpeg, [string]$Pad, [double]$Start, [double]$Eind, [string]$Werk) {
    if ($Eind - $Start -lt 1) { return $null }
    if (-not (GameTekst-Start)) { return $null }
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $map = Join-Path $Werk 'menu-beelden'
    try {
        if (Test-Path -LiteralPath $map) { Remove-Item -LiteralPath $map -Recurse -Force -ErrorAction SilentlyContinue }
        New-Item -ItemType Directory -Force -Path $map | Out-Null
        $map = (Resolve-Path -LiteralPath $map).ProviderPath
        $duur = [Math]::Min($Eind - $Start, [double]$script:MenuMaxBeelden)
        # Zelfde stuk spelbeeld als de meting in maak-staand (zonder de webcam rechts), begin van elke seconde.
        & $Ffmpeg -y -nostdin -loglevel quiet -ss $Start.ToString('0.000', $inv) -i $Pad -t $duur.ToString('0.000', $inv) -an `
            -vf 'scale=1920:1080,crop=1180:1080:70:0,fps=1:round=down' -q:v 3 (Join-Path $map 'b%03d.jpg') 2>$null | Out-Null
        $beelden = @(Get-ChildItem -LiteralPath $map -Filter 'b*.jpg' -ErrorAction SilentlyContinue | Sort-Object Name)
        if (-not $beelden.Count) { return $null }
        $uit = New-Object System.Collections.Generic.List[bool]
        foreach ($b in $beelden) {
            $t = ''
            try { $t = GameTekst-Lees $b.FullName } catch { }
            $uit.Add((Menu-IsMenu $t))
        }
        return [bool[]]$uit.ToArray()
    } catch { return $null }
    finally { Remove-Item -LiteralPath $map -Recurse -Force -ErrorAction SilentlyContinue }
}
