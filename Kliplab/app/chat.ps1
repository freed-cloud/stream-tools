# Kliplab - de chat-hook: het bericht uit je Twitch-chat waar je op reageert komt in beeld.
# Grote clipkanalen doen het zo: bovenin staat het chatbericht (naam in kleur, dan de tekst), daaronder de
# reactie van de streamer. De kijker snapt in een seconde waar het over gaat, en kijkers zien hun eigen
# bericht terug in een clip. Dat is de sterkste hook die er is, want hij is echt gebeurd.
#
# Hoe het werkt:
#  1. Tijdens het streamen leest chat-luisteraar.ps1 de chat van je kanaal mee (alleen lezen, zonder inloggen)
#     en bewaart elk bericht met de tijd in Hulp\Chat. Die berichten blijven op deze pc en gaan na 30 dagen weg.
#  2. Bij het maken van een clip zoekt Kliplab het bericht dat vlak voor je reactie in de chat kwam en waar je
#     het ook echt over hebt (dezelfde woorden als in de ondertitels). Is er geen bericht dat past, dan krijgt
#     de clip de gewone hooktekst. Liever geen chatbericht dan een verkeerd chatbericht.
# Dit bestand heeft alleen rekenwerk; het meelezen zelf staat in chat-luisteraar.ps1. Werkt zonder Claude.
# Uitzetten: het vinkje Chatbericht in beeld bij Viraal > Clip-recept (ChatHook in instellingen.json).

$ChatBewaarDagen = 30
$ChatVoorSec = 45.0      # zo lang voor het begin van de clip kan het bericht gestuurd zijn
$ChatNaSec = 4.0         # het bericht moet minstens zo lang voor het eind van de clip binnen zijn
$ChatMinTekens = 6
$ChatMaxTekens = 110
$ChatRegelTekens = 30    # zoveel tekens passen op een regel van het chatvak
# Bots die in bijna elke chat zitten: hun berichten zijn nooit een hook.
$ChatBots = @('nightbot', 'streamelements', 'streamlabs', 'moobot', 'fossabot', 'wizebot', 'soundalerts', 'sery_bot', 'pokemoncommunitygame', 'kofistreambot', 'own3d', 'botrixoficial', 'creatisbot', 'tangiabot', 'blerp', 'streamstickers')
# Woorden die iedereen de hele tijd zegt: die tellen niet mee bij "gaat het over hetzelfde?".
$ChatStopwoorden = @('maar', 'niet', 'deze', 'hier', 'daar', 'gaat', 'heel', 'weer', 'jullie', 'hebben', 'wordt', 'moet', 'even', 'want', 'naar', 'voor', 'heeft', 'zijn', 'geen', 'echt', 'gewoon', 'eens',
    'alles', 'waar', 'waarom', 'niks', 'iets', 'toch', 'altijd', 'nooit', 'gaan', 'doen', 'doet', 'kunnen', 'moeten', 'willen', 'zeggen', 'zegt', 'komt', 'komen', 'omdat', 'zoals', 'onze', 'mijn', 'jouw', 'haar',
    'hallo', 'haha', 'hahaha', 'this', 'that', 'what', 'with', 'have', 'your', 'just', 'from', 'they', 'when', 'were', 'will', 'like', 'lekker', 'goed', 'beetje', 'allemaal', 'volgens', 'misschien', 'eigenlijk', 'natuurlijk')
# Grove woorden: een bericht met zo'n woord komt niet in beeld.
$ChatGrof = '(?i)(kanker|kkr|tering|tyfus|tyfes|hoer|slet|mongool|fuck|bitch|nigg|flikker|homo\b|kut|lul\b|pik\b|neuk|porn|seks|sex\b|verkracht|zelfmoord)'
# Kleuren van Twitch voor kijkers die zelf geen kleur kozen.
$ChatKleuren = @('FF4A4A', '4A8CFF', '2ECC71', 'E67E22', 'FF7F50', '9ACD32', 'FF69B4', '5F9EA0', '1E90FF', 'DAA520', 'D2691E', 'B388FF', '00E5C3', 'FF8A65', '8BC34A')

# Staat de chat-hook aan? Elke keer opnieuw uit instellingen.json gelezen: het vinkje bij Viraal werkt dan meteen, zonder
# dat de clip-hulp opnieuw hoeft te starten. Niet te lezen of nog nooit gekozen: aan.
function Chat-Aan([string]$cfgPad) {
    try { $j = [IO.File]::ReadAllText($cfgPad, [Text.Encoding]::UTF8) | ConvertFrom-Json; if ($j.PSObject.Properties.Name -contains 'ChatHook' -and $null -ne $j.ChatHook -and -not [bool]$j.ChatHook) { return $false } } catch { }
    return $true
}
function Chat-Map([string]$hulp) { return (Join-Path $hulp 'Chat') }
function Chat-HartslagPad([string]$map) { return (Join-Path $map 'live.txt') }
function Chat-DagPad([string]$map, [datetime]$utc) { return (Join-Path $map ('chat ' + $utc.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) + '.txt')) }

# Naam van het kanaal zoals Twitch hem kent (kleine letters, cijfers, _). '' = geen geldige naam.
function Chat-Kanaal([string]$kanaal) {
    $k = ([string]$kanaal).Trim().TrimStart('@', '#').ToLower()
    if ($k -match '^[a-z0-9_]{2,25}$') { return $k }
    return ''
}

# Een regel van de chatserver van Twitch (IRC, met tags) -> het bericht. $null = geen chatbericht.
# "@color=#FF0000;display-name=Piet;tmi-sent-ts=1766000000000 :piet!piet@piet.tmi.twitch.tv PRIVMSG #kanaal :hoi"
function Chat-Regel([string]$regel, [datetime]$nuUtc = [datetime]::UtcNow) {
    if (-not $regel) { return $null }
    $m = [regex]::Match($regel, '^(?:@(\S*) )?:([^!\s]+)!\S* PRIVMSG #\S+ :(.*)$')
    if (-not $m.Success) { return $null }
    $naam = $m.Groups[2].Value; $kleur = ''; $tijd = $nuUtc
    foreach ($t in $m.Groups[1].Value.Split(';')) {
        $i = $t.IndexOf('='); if ($i -lt 1) { continue }
        $k = $t.Substring(0, $i); $v = $t.Substring($i + 1)
        if ($k -eq 'display-name' -and $v) { $naam = ($v -replace '\\s', ' ' -replace '\\:', ';' -replace '\\\\', '\') }
        elseif ($k -eq 'color' -and $v -match '^#([0-9A-Fa-f]{6})$') { $kleur = $Matches[1].ToUpper() }
        elseif ($k -eq 'tmi-sent-ts') { $ms = [long]0; if ([long]::TryParse($v, [ref]$ms) -and $ms -gt 0) { $tijd = ([datetime]'1970-01-01T00:00:00Z').ToUniversalTime().AddMilliseconds($ms) } }
    }
    $tekst = $m.Groups[3].Value
    # "/me doet iets" komt binnen als ACTION tussen stuurtekens.
    $tekst = ($tekst -replace ('^' + [char]1 + 'ACTION '), '' -replace [string][char]1, '')
    $tekst = (($tekst -replace '[\t\r\n]', ' ') -replace '\s+', ' ').Trim()
    $naam = (($naam -replace '[\t\r\n]', ' ').Trim())
    if (-not $tekst -or -not $naam) { return $null }
    return [pscustomobject]@{ Tijd = $tijd; Naam = $naam; Kleur = $kleur; Tekst = $tekst }
}

# Een bericht bewaren: een regel per bericht (tijd in ms, kleur, naam, tekst; met tabs ertussen), per dag een bestand.
function Chat-Schrijf([string]$map, $bericht) {
    if (-not $bericht) { return }
    New-Item -ItemType Directory -Force -Path $map | Out-Null
    $ms = [long][Math]::Round(($bericht.Tijd.ToUniversalTime() - ([datetime]'1970-01-01T00:00:00Z').ToUniversalTime()).TotalMilliseconds)
    $r = ([string]$ms + "`t" + [string]$bericht.Kleur + "`t" + [string]$bericht.Naam + "`t" + [string]$bericht.Tekst)
    [IO.File]::AppendAllText((Chat-DagPad $map $bericht.Tijd.ToUniversalTime()), $r + "`r`n", (New-Object System.Text.UTF8Encoding($false)))
}

# Alle bewaarde berichten tussen twee tijden (UTC), oudste eerst.
function Chat-Lees([string]$map, [datetime]$van, [datetime]$tot) {
    $uit = New-Object System.Collections.Generic.List[object]
    if (-not $map -or -not (Test-Path -LiteralPath $map)) { return , @() }
    $van = $van.ToUniversalTime(); $tot = $tot.ToUniversalTime()
    $nul = ([datetime]'1970-01-01T00:00:00Z').ToUniversalTime()
    for ($d = $van.Date; $d -le $tot.Date; $d = $d.AddDays(1)) {
        $p = Chat-DagPad $map $d
        if (-not (Test-Path -LiteralPath $p)) { continue }
        try { $regels = [IO.File]::ReadAllLines($p, [Text.Encoding]::UTF8) } catch { continue }
        foreach ($r in $regels) {
            $x = $r.Split("`t", 4)
            if ($x.Count -lt 4) { continue }
            $ms = [long]0; if (-not [long]::TryParse($x[0], [ref]$ms)) { continue }
            $t = $nul.AddMilliseconds($ms)
            if ($t -lt $van -or $t -gt $tot) { continue }
            $uit.Add([pscustomobject]@{ Tijd = $t; Naam = $x[2]; Kleur = $x[1]; Tekst = $x[3] })
        }
    }
    return , @($uit | Sort-Object Tijd)
}

# Het meelezen stoppen: zonder het teken dat je live bent stopt chat-luisteraar.ps1 binnen een halve minuut.
function Chat-Stop([string]$map) {
    if ($map) { Remove-Item -LiteralPath (Chat-HartslagPad $map) -Force -ErrorAction SilentlyContinue }
}

# Neemt OBS nu op? Een opname heet "2026-12-30 19-05-11.mkv" en is de laatste 3 minuten nog gegroeid.
function Chat-Opname([string]$opnames, [datetime]$nu = (Get-Date)) {
    if (-not $opnames) { return $false }
    return [bool]@(Get-ChildItem -LiteralPath $opnames -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}\.(mp4|mkv|mov|flv|ts)$' -and $_.LastWriteTime -gt $nu.AddMinutes(-3) }).Count
}

# De clip-hulp zet elke 5 minuten een teken dat je live bent. Is hij lang bezig (geluid uit een grote opname halen, een
# clip maken), dan blijft dat teken uit terwijl je gewoon streamt. Dan kijkt het meelezen zelf of je nog live bent.
# Alleen als het vinkje aan staat, de clip-hulp nog draait en OBS opneemt. $isLive = scriptblock die kijkt of je live bent.
# Geeft $true als het teken vernieuwd is.
function Chat-Verleng([string]$map, [string]$cfgPad, [int]$hulpPid, [string]$opnames, [scriptblock]$isLive) {
    $teken = Chat-HartslagPad $map
    if (-not (Test-Path -LiteralPath $teken) -or -not (Chat-Aan $cfgPad)) { return $false }
    if ($hulpPid -le 0 -or -not (Get-Process -Id $hulpPid -ErrorAction SilentlyContinue)) { return $false }
    if (-not (Chat-Opname $opnames)) { return $false }
    try { if (-not (& $isLive)) { return $false } } catch { return $false }
    # Alleen de tijd bijwerken: is het teken intussen weggehaald (vinkje uit), dan komt het niet terug.
    try { [IO.File]::SetLastWriteTime($teken, (Get-Date)) } catch { return $false }
    return $true
}

# Oude chatbestanden weggooien (ouder dan 30 dagen).
function Chat-Opruimen([string]$map, [datetime]$nu = (Get-Date)) {
    if (-not $map -or -not (Test-Path -LiteralPath $map)) { return }
    foreach ($f in @(Get-ChildItem -LiteralPath $map -File -Filter 'chat *.txt' -ErrorAction SilentlyContinue)) {
        if ($f.LastWriteTime -lt $nu.AddDays(-$ChatBewaarDagen)) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue }
    }
}

# Woorden om te vergelijken: kleine letters, zonder leestekens en accenten, minstens 4 letters, geen stopwoorden.
function Chat-Woorden([string]$tekst) {
    $uit = New-Object System.Collections.Generic.List[string]
    $n = ([string]$tekst).ToLower().Normalize([Text.NormalizationForm]::FormD)
    $n = ($n -replace '\p{Mn}', '')
    foreach ($w in ($n -split '[^\p{L}\p{Nd}]+')) {
        if ($w.Length -lt 4 -or $ChatStopwoorden -contains $w -or $uit.Contains($w)) { continue }
        $uit.Add($w)
    }
    return @($uit)      # (aanroepen met @(...): een lijst van 1 woord komt anders als los woord terug)
}

# Kan dit bericht in beeld? Geen opdracht voor een bot (!...), geen link, geen bot, niet grof, niet te kort of te lang,
# en niet van de streamer zelf.
function Chat-Geschikt($bericht, [string]$kanaal = '') {
    if (-not $bericht) { return $false }
    $t = [string]$bericht.Tekst; $n = ([string]$bericht.Naam).ToLower()
    if ($t.Length -lt $ChatMinTekens -or $t.Length -gt $ChatMaxTekens) { return $false }
    if ($t.StartsWith('!') -or $t.StartsWith('/')) { return $false }
    if ($t -match '(?i)(https?://|www\.|\.(com|nl|tv|gg|be|net|org|io)\b)') { return $false }
    if ($ChatBots -contains $n -or $n -match 'bot$') { return $false }
    if ($kanaal -and $n -eq (Chat-Kanaal $kanaal)) { return $false }
    if ($t -match $ChatGrof -or [string]$bericht.Naam -match $ChatGrof) { return $false }
    if (@(Chat-Woorden $t).Count -lt 1) { return $false }
    return $true
}

# Het bericht waar de clip over gaat. $gezegd = wat er in de clip gezegd wordt (de ondertitels),
# $van/$tot = wanneer het stuk van de clip gebeurde (UTC). $prive = je privélijst (prive-controle.ps1), mag leeg zijn.
# Een bericht telt als het gestuurd is van 45 seconden voor de clip tot 4 seconden voor het eind, en als je het er
# in de clip ook over hebt: minstens 2 dezelfde woorden, of 1 als het bericht een vraag is. Bij meer dan een
# bericht wint het bericht met de meeste dezelfde woorden; bij gelijke stand het laatste.
# Geeft @{ Naam; Kleur; Tekst; Tijd; Raak } of $null.
function Chat-Kies($berichten, [string]$gezegd, [datetime]$van, [datetime]$tot, [string]$kanaal = '', $prive = $null) {
    $gz = @(Chat-Woorden $gezegd)
    if (-not $gz.Count) { return $null }
    $vroegst = $van.ToUniversalTime().AddSeconds(-$ChatVoorSec); $laatst = $tot.ToUniversalTime().AddSeconds(-$ChatNaSec)
    $beste = $null; $besteScore = 0
    foreach ($b in @($berichten)) {
        if (-not $b -or $b.Tijd -lt $vroegst -or $b.Tijd -gt $laatst) { continue }
        if (-not (Chat-Geschikt $b $kanaal)) { continue }
        if ($prive -and (Get-Command Prive-Zoek -ErrorAction SilentlyContinue) -and @(Prive-Zoek $prive (([string]$b.Naam) + ' ' + ([string]$b.Tekst))).Count) { continue }
        $raak = 0
        foreach ($w in @(Chat-Woorden ([string]$b.Tekst))) {
            # Hetzelfde woord, of het ene begint met het andere ("auto" en "autos", "rijden" en "rijdende").
            foreach ($g in $gz) { if ($g -eq $w -or ($w.Length -ge 5 -and $g.StartsWith($w)) -or ($g.Length -ge 5 -and $w.StartsWith($g))) { $raak++; break } }
        }
        $vraag = ([string]$b.Tekst).Contains('?')
        if ($raak -lt 1 -or ($raak -lt 2 -and -not $vraag)) { continue }
        $score = $raak * 2 + $(if ($vraag) { 1 } else { 0 })
        if ($score -ge $besteScore) { $besteScore = $score; $beste = [pscustomobject]@{ Naam = [string]$b.Naam; Kleur = [string]$b.Kleur; Tekst = [string]$b.Tekst; Tijd = $b.Tijd; Raak = $raak } }
    }
    return $beste
}

# De kleur van de naam, goed leesbaar op het donkere vak. Geen eigen kleur: een vaste kleur per naam.
# Geeft de kleur zoals ASS hem wil (BBGGRR).
function Chat-AssKleur([string]$kleur, [string]$naam) {
    if ($kleur -notmatch '^[0-9A-Fa-f]{6}$') {
        $som = 0; foreach ($ch in ([string]$naam).ToLower().ToCharArray()) { $som = ($som * 31 + [int]$ch) % 100003 }
        $kleur = $ChatKleuren[$som % $ChatKleuren.Count]
    }
    $r = [Convert]::ToInt32($kleur.Substring(0, 2), 16); $g = [Convert]::ToInt32($kleur.Substring(2, 2), 16); $b = [Convert]::ToInt32($kleur.Substring(4, 2), 16)
    # Donkere kleuren (zwart, donkerblauw) zijn op het donkere vak niet te lezen: lichter maken, zoals Twitch zelf doet.
    for ($i = 0; $i -lt 6 -and (0.299 * $r + 0.587 * $g + 0.114 * $b) -lt 140; $i++) {
        $r = [int][Math]::Round($r + (255 - $r) * 0.35); $g = [int][Math]::Round($g + (255 - $g) * 0.35); $b = [int][Math]::Round($b + (255 - $b) * 0.35)
    }
    return ('{0:X2}{1:X2}{2:X2}' -f $b, $g, $r)
}

# "Naam: tekst" in regels van hoogstens 30 tekens (hoogstens 4 regels; daarna "...").
function Chat-Regels([string]$naam, [string]$tekst, [int]$maxTekens = $ChatRegelTekens, [int]$maxRegels = 4) {
    $regels = New-Object System.Collections.Generic.List[string]
    $nu = $naam + ':'
    foreach ($w in @(([string]$tekst) -split ' ' | Where-Object { $_ })) {
        $woord = $w
        if ($woord.Length -gt $maxTekens) { $woord = $woord.Substring(0, $maxTekens - 1) + '-' }
        if (($nu.Length + 1 + $woord.Length) -le $maxTekens -or $nu -eq '') { $nu = $(if ($nu) { $nu + ' ' + $woord } else { $woord }) }
        else { $regels.Add($nu); $nu = $woord }
    }
    if ($nu) { $regels.Add($nu) }
    if ($regels.Count -gt $maxRegels) {
        $kort = @($regels | Select-Object -First $maxRegels)
        $l = $kort[$maxRegels - 1]; if ($l.Length -gt $maxTekens - 3) { $l = $l.Substring(0, $maxTekens - 3) }
        $kort[$maxRegels - 1] = $l.TrimEnd(' ', ',', '.') + '...'
        return @($kort)
    }
    return @($regels)
}

# ---------- een clip opnieuw maken: blijft het chatbericht weg?
# Haalde je het bericht eruit (andere hook, of "chatbericht weg"), dan mag het bij een volgende aanpassing niet terugkomen:
# er staat een naam van een kijker in. $info = info.json van de vorige versie, $keuze = wat je bij het keuren koos ('' = geen).
function Chat-InClip($info) { return [bool]($info -and $info.PSObject.Properties['chat'] -and $info.chat -and [string]$info.chat.tekst) }
function Chat-Weggehaald($info, [bool]$nieuweHook) {
    if (-not $info) { return $false }
    return [bool](($info.PSObject.Properties['chatWeg'] -and $info.chatWeg) -or ($nieuweHook -and (Chat-InClip $info)))
}
# Bij een aanpassing ("iets korter") blijft de hook zoals hij was: stond er geen chatbericht in, dan komt het er ook niet bij.
function Chat-MagErin($info, [string]$keuze) {
    if (Chat-Weggehaald $info $false) { return $false }
    return (-not $info -or -not $keuze -or (Chat-InClip $info))
}
