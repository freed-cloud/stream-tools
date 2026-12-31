# Kliplab: clips keuren op je telefoon (de webapp op <Kliplab-server>/app).
# Gebruikt door de clip-hulp (Telefoon-Sync, elke minuut), de Clip-poster (Telefoon-Status: wat mag gepost worden)
# en het venster (aanzetten).
#
# Wat Telefoon-Sync doet:
#  1. Haalt je keuzes van de telefoon op (en geeft keuzes die je op de pc maakte door aan de telefoon) (Goed, Afkeuren, Hook wisselen, Effecten minder, Opnieuw maken, duim).
#     Goed en Afkeuren bewaart hij hier; de rest wordt een briefje in Hulp\opnieuw, dan maakt maak-staand.ps1 een
#     nieuwe versie (elke keer een andere: "ronde" telt op, dus onbeperkt opnieuw).
#  2. Stuurt van elke nieuwe of vernieuwde clip in de clipsmap een kleine voorvertoning (540x960) naar de server.
#     Verandert daarna alleen de titel, tekst of game, dan gaat alleen dat naar de server (de video niet nog eens).
#  3. Haalt clips die gepost of weg zijn van de server.
#  4. Schrijft telefoon-geleerd.json: wat Kliplab van je keuzes leert (rustiger, stijl en hook die je goedkeurt) en van
#     wat je erbij typt (wensen, zie opmerking.ps1).
#  Staat keuren uit, dan haalt hij een keer de clips van de server (Telefoon-Opruimen) en doet daarna niets meer.
#
# Bestanden in de Kliplab-gegevensmap (%APPDATA%\Kliplab):
#   telefoon.json          { Aan, VoorPosten, Map, Clips: { naam: { Versie, Status, Nr, Ronde, Sinds, GoedOp, Opmerking, Uitleg } }, Keuzes: [...] }
#   telefoon.json.vorige   de vorige versie, voor als telefoon.json niet te lezen is
#   telefoon-geleerd.json  { rustiger, beste_stijl, beste_hook, beste_opmaak, aantal, wensen, kort_van, mijd_hooks }
#   telefoon-stand.json    { Tijd, Tekst }   hoe de laatste ronde ging (voor het venster)
# Er gaat alleen een kleine voorvertoning met de titel en tekst van de clip naar de server; de originele clips blijven
# op de pc.

. (Join-Path $PSScriptRoot 'prive-controle.ps1')     # je privélijst: wat niet vanzelf online mag
. (Join-Path $PSScriptRoot 'opmerking.ps1')          # begrijpen wat je bij het keuren typt ("te lang, ondertitels groter")
. (Join-Path $PSScriptRoot 'woord-verbeteren.ps1')     # leren van een woord dat je verbetert ("het is Tadek, niet Tarek")

$script:TelefoonTikTok = @()         # gekozen TikTok-clips die nog verstuurd moeten worden
$script:TelefoonMaxUpload = 3        # voorvertoningen per beurt (de clip-hulp draait elke minuut)
$script:TelefoonMaxTeksten = 10      # gewijzigde titels en teksten per beurt
$script:TelefoonMaxKeuzes = 200      # zoveel keuzes onthouden om van te leren
$script:TelefoonMaxOpServer = 80     # zoveel clips bewaart de server per account (MAX_CLIPS in server/src/telefoon.js)

function Telefoon-Pad([string]$cfgMap) { return (Join-Path $cfgMap 'telefoon.json') }
function Telefoon-Lees([string]$cfgMap) {
    $p = Telefoon-Pad $cfgMap
    $t = $null
    # Onleesbaar of net even weg (het venster en de clip-hulp schrijven allebei): nog een keer, en anders de vorige
    # versie. Een leeg antwoord zou keuren uitzetten en al je keuringen wissen bij de volgende keer bewaren.
    for ($i = 0; $i -lt 3 -and -not $t; $i++) {
        $er = $false
        foreach ($b in $p, ($p + '.vorige')) {
            if ($t -or -not (Test-Path -LiteralPath $b)) { continue }
            $er = $true
            try { $t = Get-Content -LiteralPath $b -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { $t = $null }
        }
        if (-not $er) { break }
        if (-not $t) { Start-Sleep -Milliseconds 100 }
    }
    if (-not $t) { $t = [pscustomobject]@{} }
    foreach ($k in @(@('Aan', $false), @('VoorPosten', $false), @('Map', ''), @('Clips', [pscustomobject]@{}), @('Keuzes', @()), @('Gemeld', ''))) {
        if (-not ($t.PSObject.Properties.Name -contains $k[0]) -or $null -eq $t.($k[0])) { $t | Add-Member -NotePropertyName $k[0] -NotePropertyValue $k[1] -Force }
    }
    return $t
}
function Telefoon-Bewaar([string]$cfgMap, $t) {
    New-Item -ItemType Directory -Force -Path $cfgMap | Out-Null
    $p = Telefoon-Pad $cfgMap
    $tmp = $p + '.tmp'
    [IO.File]::WriteAllText($tmp, ($t | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
    # In een keer vervangen, met de vorige versie ernaast. Lukt dat niet (iemand leest net): gewoon verplaatsen.
    if (Test-Path -LiteralPath $p) { try { [IO.File]::Replace($tmp, $p, ($p + '.vorige')); return } catch { } }
    Move-Item -LiteralPath $tmp -Destination $p -Force
}
# Lezen, wijzigen en bewaren mag er maar een tegelijk (venster en clip-hulp zijn twee programma's). Het slot duurt
# hooguit een paar tellen; lukt het niet, dan gaat het zonder slot door ($null).
function Telefoon-SlotOp {
    try {
        $m = New-Object System.Threading.Mutex($false, 'Local\Kliplab-Telefoon')
        $ok = $false
        try { $ok = $m.WaitOne(5000) } catch [System.Threading.AbandonedMutexException] { $ok = $true }
        if ($ok) { return $m }
        $m.Dispose()
    } catch { }
    return $null
}
function Telefoon-SlotAf($m) { if ($m) { try { $m.ReleaseMutex() } catch { }; $m.Dispose() } }

# Een ronde van de clip-hulp duurt soms minuten (voorvertoningen maken). Wat je intussen op de pc kiest staat dan al in
# telefoon.json. Telefoon-Merk onthoudt hoe het was, Telefoon-BewaarRonde neemt over wat er daarna op de pc veranderd is.
function Telefoon-Merk($t) {
    $m = @{ Aan = [bool]$t.Aan; VoorPosten = [bool]$t.VoorPosten; Pc = @{}; Versie = @{}; Ids = @{} }
    foreach ($p in $t.Clips.PSObject.Properties) { $m.Pc[$p.Name] = [string]$p.Value.PcKeuze; $m.Versie[$p.Name] = [string]$p.Value.Versie }
    foreach ($k in @($t.Keuzes)) { if ($k -and [string]$k.Id) { $m.Ids[[string]$k.Id] = $true } }
    return $m
}
function Telefoon-BewaarRonde([string]$cfgMap, $t, $merk) {
    $slot = Telefoon-SlotOp
    try {
        $s = Telefoon-Lees $cfgMap
        foreach ($k in 'Aan', 'VoorPosten') { if ([bool]$s.$k -ne $merk[$k]) { $t.$k = [bool]$s.$k } }
        foreach ($p in $s.Clips.PSObject.Properties) {
            $id = [string]$p.Value.PcKeuze
            if (-not $id -or $id -eq [string]$merk.Pc[$p.Name]) { continue }
            if ($merk.Pc.ContainsKey($p.Name) -and -not $t.Clips.PSObject.Properties[$p.Name]) { continue }   # intussen gepost of weg
            $c = Telefoon-Clip $t $p.Name
            foreach ($k in 'Status', 'Ronde', 'Sinds', 'Doorgeven', 'PcKeuze', 'GoedOp', 'Gekeurd', 'Opmerking', 'Uitleg') { $c | Add-Member -NotePropertyName $k -NotePropertyValue $p.Value.$k -Force }
            # Toch weer keuren, maar van de telefoon gehaald (Telefoon-PcKeuze): opnieuw sturen.
            if ([string]$merk.Versie[$p.Name] -and -not [string]$p.Value.Versie) { $c.Versie = ''; $c.PSObject.Properties.Remove('VanTelefoon') }
        }
        $ids = @{}; foreach ($k in @($t.Keuzes)) { if ($k -and [string]$k.Id) { $ids[[string]$k.Id] = $true } }
        $erbij = @(@($s.Keuzes) | Where-Object { $_ -and [string]$_.Id -and -not $merk.Ids.ContainsKey([string]$_.Id) -and -not $ids.ContainsKey([string]$_.Id) })
        if ($erbij.Count) { $t.Keuzes = @(@($t.Keuzes) + $erbij | Select-Object -Last $script:TelefoonMaxKeuzes) }
        Telefoon-Bewaar $cfgMap $t
    } finally { Telefoon-SlotAf $slot }
    return (Telefoon-Merk $t)
}
# Hoe ging de laatste ronde van de clip-hulp? Tekst '' = goed (of niets te doen). Het venster laat dit zien, want
# het logboek van de clip-hulp leest niemand.
function Telefoon-BewaarStand([string]$cfgMap, [string]$tekst) {
    try { [IO.File]::WriteAllText((Join-Path $cfgMap 'telefoon-stand.json'), (([pscustomobject]@{ Tijd = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'); Tekst = $tekst }) | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false))) } catch { }
}
# Waarom staan er geen (nieuwe) clips op de telefoon? '' = alles loopt.
function Telefoon-Waarom([string]$cfgMap, $t, [bool]$ingelogd) {
    if (-not $t -or -not $t.Aan) { return 'Clips keuren op je telefoon staat uit: er gaan geen clips naar je telefoon. Aanzetten: Instellingen > Koppelingen > Clips keuren op je telefoon.' }
    if (-not $ingelogd) { return 'Je bent in Kliplab niet ingelogd met je Kliplab-account: er gaan geen clips naar je telefoon.' }
    $s = $null
    try { $s = Get-Content -LiteralPath (Join-Path $cfgMap 'telefoon-stand.json') -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { }
    if (-not $s) { return 'De clip-hulp heeft nog geen clips naar je telefoon gestuurd. Staat de clip-hulp aan?' }
    $tijd = [datetime]::MinValue
    # ConvertFrom-Json maakt in sommige PowerShell-versies zelf al een datum van de tekst.
    if ($s.Tijd -is [datetime]) { $tijd = $s.Tijd }
    else { [void][datetime]::TryParseExact([string]$s.Tijd, 'yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$tijd) }
    # Clips maken kan lang duren; pas na een uur zonder ronde is er iets mis.
    if ($tijd -lt (Get-Date).AddMinutes(-60)) { return ('De clip-hulp keek voor het laatst op ' + $tijd.ToString('dd-MM-yyyy HH:mm') + ' of er clips naar je telefoon moeten. Staat de clip-hulp aan?') }
    return [string]$s.Tekst
}
function Telefoon-Clip($t, [string]$naam) {
    $c = $t.Clips.PSObject.Properties[$naam]
    if ($c) { return $c.Value }
    $n = [pscustomobject]@{ Versie = ''; Status = 'nieuw'; Nr = 0; Ronde = 0; Sinds = '' }
    $t.Clips | Add-Member -NotePropertyName $naam -NotePropertyValue $n -Force
    return $n
}

# Mag deze clip gepost worden? Voor de Clip-poster. Geeft '' (ja), of de reden waarom niet.
#  - De clip staat niet in de clipsmap die gekeurd wordt: ''.
#  - Afgekeurd (op de telefoon of op de pc): nooit vanzelf. Ook niet als je keuren daarna uitzet: dan zou alles wat je
#    afkeurde alsnog online gaan.
#  - Keuren staat uit: verder ''.
#  - "Pas posten na goedkeuring" aan: alleen goedgekeurde clips. Standaard uit (1.23.2): wat je niet keurt, gaat gewoon door.
function Telefoon-Reden($t, [string]$map, [string]$naam) {
    if (-not $t -or -not $t.Map) { return '' }
    if (-not $map -or ([IO.Path]::GetFullPath($map).TrimEnd('\', '/') -ne [IO.Path]::GetFullPath([string]$t.Map).TrimEnd('\', '/'))) { return '' }
    $c = $t.Clips.PSObject.Properties[$naam]
    $st = $(if ($c) { [string]$c.Value.Status } else { 'nieuw' })
    if ($st -eq 'afgekeurd') { return 'afgekeurd bij het keuren' }
    if (-not $t.Aan) { return '' }
    if ($t.VoorPosten -and $st -ne 'goed') {
        if ($st -eq 'bezig') { return 'wordt opnieuw gemaakt (gevraagd bij het keuren)' }
        return 'wacht op je goedkeuring'
    }
    return ''
}
function Telefoon-IsGoed($t, [string]$naam) {
    if (-not $t -or -not $t.Aan) { return $false }
    $c = $t.Clips.PSObject.Properties[$naam]
    return [bool]($c -and [string]$c.Value.Status -eq 'goed')
}

# ---------------------------------------------------------------- server
function Telefoon-Sessie([string]$cfgMap) {
    if ($env:KLIPLAB_TELEFOON_SESSIE) { return $env:KLIPLAB_TELEFOON_SESSIE }   # alleen voor de tests
    $p = Join-Path $cfgMap 'account.json'
    try {
        if (-not (Test-Path -LiteralPath $p)) { return '' }
        $a = Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json
        if (-not $a -or -not [string]$a.Sessie) { return '' }
        $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR((ConvertTo-SecureString ([string]$a.Sessie)))
        try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
    } catch { return '' }
}
# Geeft @{ Ok; Status; Data }. Status 0 = server niet bereikbaar.
function Telefoon-Api([string]$server, [string]$methode, [string]$pad, $body, [string]$sessie, [string]$bestand = '', $kop = $null) {
    $p = @{ Method = $methode; Uri = ($server + $pad); TimeoutSec = 60; UseBasicParsing = $true; Headers = @{ Authorization = ('Bearer ' + $sessie) } }
    if ($kop) { foreach ($k in $kop.Keys) { $p.Headers[$k] = $kop[$k] } }
    if ($bestand) { $p.InFile = $bestand; $p.ContentType = 'video/mp4'; $p.TimeoutSec = 180 }
    elseif ($null -ne $body) { $p.ContentType = 'application/json; charset=utf-8'; $p.Body = [Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json -Compress -Depth 4)) }
    try {
        $r = Invoke-WebRequest @p
        $d = $null; try { $d = $r.Content | ConvertFrom-Json } catch { }
        return @{ Ok = $true; Status = [int]$r.StatusCode; Data = $d }
    } catch {
        $status = 0; try { $status = [int]$_.Exception.Response.StatusCode } catch { }
        $d = $null
        try { if ($_.ErrorDetails -and $_.ErrorDetails.Message) { $d = $_.ErrorDetails.Message | ConvertFrom-Json } } catch { }
        if (-not $d) { try { $rs = $_.Exception.Response.GetResponseStream(); if ($rs.CanSeek) { $rs.Position = 0 }; $d = (New-Object IO.StreamReader($rs, [Text.Encoding]::UTF8)).ReadToEnd() | ConvertFrom-Json } catch { } }
        return @{ Ok = $false; Status = $status; Data = $d; Fout = $_.Exception.Message }
    }
}
function Telefoon-Fouttekst($r) {
    if ($r.Data -and $r.Data.error_description) { return [string]$r.Data.error_description }
    if ($r.Status -eq 0) { return 'de Kliplab-server is niet bereikbaar' }
    return ('code ' + $r.Status)
}

# ---------------------------------------------------------------- clips
# Versie van een clip op de pc: verandert als maak-staand een nieuwe versie maakt.
function Telefoon-Versie([IO.FileInfo]$f) { return ('{0}-{1}' -f $f.Length, $f.LastWriteTimeUtc.Ticks) }
function Telefoon-ClipsOpPc([string]$map) {
    if (-not $map -or -not (Test-Path -LiteralPath $map)) { return @() }
    return @(Get-ChildItem -LiteralPath $map -File -Filter '* - staand.mp4' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^(Kliplab|Replay) ' -and $_.Length -gt 0 } | Sort-Object LastWriteTime -Descending)   # 0 bytes = mislukt of nog bezig
}
function Telefoon-Info([string]$map, [string]$naam) {
    $i = [ordered]@{}
    $ip = Join-Path $map ($naam + ' - info.json')
    try {
        if (Test-Path -LiteralPath $ip) {
            $j = Get-Content -LiteralPath $ip -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($k in 'stijl', 'hooksoort', 'hook', 'score', 'label', 'duur', 'pro', 'edits', 'game', 'rustig', 'ronde', 'opmaak', 'opening') { if ($j.PSObject.Properties.Name -contains $k) { $i[$k] = $j.$k } }
        }
    } catch { }
    $tp = Join-Path $map ($naam + ' - tekst.txt')
    try {
        if (Test-Path -LiteralPath $tp) {
            $tekst = [IO.File]::ReadAllText($tp, [Text.Encoding]::UTF8).Trim()
            $i['tekst'] = $tekst
            $i['titel'] = (@($tekst -split "`r?`n" | Where-Object { $_.Trim() }) | Select-Object -First 1)
        }
    } catch { }
    if (-not $i['titel']) { $i['titel'] = $naam }
    return $i
}
# Moet je deze clip eerst zelf nakijken (iets van je privélijst, of een uitspraak)? Dan staat dat op de telefoon bij de clip.
# Het woord, het onderwerp en de soort uitspraak gaan niet mee naar de server. Een uitspraak die je al hebt goedgekeurd
# telt niet meer (net als in Get-AllClips).
function Telefoon-Nakijken($t, [string]$cfgMap, $lijst, [string]$map, [string]$naam, [string]$mp4) {
    if ($lijst -and $lijst.Aan -and -not (Prive-IsGoed $t $naam $lijst)) {
        $i = Telefoon-Info $map $naam
        if ((Prive-Controleer $cfgMap $lijst $mp4 ([string]$i['titel']) ([string]$i['tekst']) ([string]$i['hook'])).Soort -eq 'gevonden') { return 'Eerst goed luisteren: hier zit iets van je privélijst in.' }
    }
    if (-not (Telefoon-IsGoed $t $naam) -and (Telefoon-HeeftUitspraak $map $naam)) { return 'Eerst goed luisteren: er wordt misschien iets gezegd dat niet online mag.' }
    return ''
}
# Staat er in info.json dat je iets eerst zelf moet horen (discriminatie, bedreiging, misbruik, privégegevens)?
# Onthouden zolang het bestand niet verandert: dit gebeurt elke minuut voor alle clips.
$script:TelefoonUitspraak = @{}
function Telefoon-HeeftUitspraak([string]$map, [string]$naam) {
    $f = New-Object IO.FileInfo (Join-Path $map ($naam + ' - info.json'))
    if (-not $f.Exists) { return $false }
    $merk = '{0}-{1}' -f $f.Length, $f.LastWriteTimeUtc.Ticks
    $oud = $script:TelefoonUitspraak[$f.FullName]
    if ($oud -and $oud.Merk -eq $merk) { return $oud.Ja }
    try { $j = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8) | ConvertFrom-Json } catch { return $false }   # wordt net geschreven: volgende ronde weer
    $ja = [bool]($j -and ($j.PSObject.Properties.Name -contains 'nakijken') -and @(@($j.nakijken) | Where-Object { [string]$_ }).Count)
    $script:TelefoonUitspraak[$f.FullName] = @{ Merk = $merk; Ja = $ja }
    return $ja
}
# De tekst gaat mee in een kopregel van het verzoek, en die mag niet te lang zijn (anders weigert de server de clip,
# elke minuut opnieuw). Inkorten tot wat de server toch maar bewaart (schoonInfo in server/src/telefoon.js).
function Telefoon-Kort([string]$s, [int]$max) {
    if ($s.Length -le $max) { return $s }
    if ([char]::IsHighSurrogate($s[$max - 1])) { $max-- }   # geen halve emoji
    return $s.Substring(0, $max)
}
function Telefoon-KorteInfo($info) {
    foreach ($k in @(@('tekst', 2200), @('titel', 200), @('hook', 200), @('game', 80), @('stijl', 30), @('hooksoort', 30), @('opmaak', 30), @('label', 40))) {
        if ($null -ne $info[$k[0]]) { $info[$k[0]] = Telefoon-Kort ([string]$info[$k[0]]) $k[1] }
    }
    if ($null -ne $info['edits']) { $info['edits'] = @(@($info['edits']) | Select-Object -First 30 | ForEach-Object { Telefoon-Kort ([string]$_) 40 }) }
    return $info
}
# Verandert als de titel, tekst, game of score van een clip op de pc verandert. Staat als InfoVersie bij de clip in telefoon.json.
function Telefoon-InfoVersie([string]$map, [string]$naam) {
    $d = foreach ($x in ' - tekst.txt', ' - info.json') {
        $f = New-Object IO.FileInfo (Join-Path $map ($naam + $x))
        if ($f.Exists) { '{0}-{1}' -f $f.Length, $f.LastWriteTimeUtc.Ticks } else { '-' }
    }
    return ($d -join '|')
}
# De titel en tekst op de telefoon bijwerken; de video, je keuze en de status blijven zoals ze zijn. Geeft:
#  'ok', 'weg' (de clip staat niet meer op de server), 'oud' (de server kent dit nog niet), of de foutmelding.
function Telefoon-StuurInfo([string]$map, [string]$naam, $c, [string]$server, [string]$sessie) {
    $info = Telefoon-KorteInfo (Telefoon-Info $map $naam)
    $info['ronde'] = [int]$c.Ronde
    $r = Telefoon-Api $server 'POST' '/telefoon/info' @{ naam = $naam; info = [pscustomobject]$info } $sessie
    if ($r.Ok) { return 'ok' }
    if ($r.Status -eq 404) { if ($r.Data -and [string]$r.Data.error -eq 'niet_gevonden') { return 'weg' }; return 'oud' }
    return (Telefoon-Fouttekst $r)
}
function ConvertTo-Base64UrlTekst([string]$s) { return [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($s)).TrimEnd('=').Replace('+', '-').Replace('/', '_') }

# Kleine voorvertoning maken (540 breed, laag bitrate, snel te starten op de telefoon).
function Telefoon-Voorvertoning([string]$ffmpeg, [string]$bron, [string]$doel) {
    $argumenten = @('-hide_banner', '-loglevel', 'error', '-y', '-i', $bron, '-t', '90', '-vf', 'scale=540:-2', '-c:v', 'libx264', '-preset', 'veryfast',
        '-crf', '28', '-maxrate', '1800k', '-bufsize', '3600k', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '96k', '-ac', '2', '-movflags', '+faststart', $doel)
    & $ffmpeg @argumenten 2>&1 | Out-Null
    return ((Test-Path -LiteralPath $doel) -and (Get-Item -LiteralPath $doel).Length -gt 1000)
}

# ---------------------------------------------------------------- leren van je keuzes
# rustiger: je kiest vaak Effecten minder (minstens 3 keer en 30% van je laatste 30 keuzes).
# beste_stijl / beste_hook / beste_opmaak / beste_opening: per stijl, hooksoort, opmaak en opening van de clip punten (Goed en duim omhoog +1, Afkeuren, duim omlaag, Opnieuw +
# Hook wisselen -1). Pas na 6 keuzes, en alleen als er een duidelijke winnaar is (2 punten voor op de volgende).
# wensen: wat je bij het keuren typte. Die tellen meteen, want dat is geen gok (Leer-Wensen in opmerking.ps1).
function Telefoon-Leer([string]$cfgMap, $t) {
    $laatste = @(@($t.Keuzes) | Select-Object -Last 30)
    $echte = @($laatste | Where-Object { $_.Keuze -notin 'terug', 'tevreden' })
    $rustig = @($echte | Where-Object { $_.Keuze -eq 'rustig' }).Count
    $stijl = @{}; $hook = @{}; $opmaak = @{}; $opening = @{}
    foreach ($k in $echte) {
        $p = 0
        switch ([string]$k.Keuze) { 'goed' { $p = 1 } 'afkeuren' { $p = -1 } 'opnieuw' { $p = -1 } 'hook' { $p = 0 } }
        # "Opnieuw maken: ondertitels groter" zegt niets over de stijl, de hook of de opmaak.
        if ($k.Keuze -eq 'opnieuw' -and @($k.Wensen | Where-Object { $_ }).Count) { $p = 0 }
        if ([string]$k.Duim -eq 'op') { $p++ } elseif ([string]$k.Duim -eq 'neer') { $p-- }
        if ([string]$k.Stijl -and $k.Stijl -ne 'klassiek') { $stijl[[string]$k.Stijl] = [int]$stijl[[string]$k.Stijl] + $p }
        if ([string]$k.Opmaak) { $opmaak[[string]$k.Opmaak] = [int]$opmaak[[string]$k.Opmaak] + $p }
        if ([string]$k.Opening) { $opening[[string]$k.Opening] = [int]$opening[[string]$k.Opening] + $p }
        $hp = $p; if ([string]$k.Keuze -eq 'hook') { $hp = -1 }
        if ([string]$k.Hooksoort -and $k.Hooksoort -ne 'titel') { $hook[[string]$k.Hooksoort] = [int]$hook[[string]$k.Hooksoort] + $hp }
    }
    function Winnaar($tabel, [int]$aantal) {
        if ($aantal -lt 6 -or $tabel.Count -eq 0) { return '' }
        $rij = @($tabel.GetEnumerator() | Sort-Object Value -Descending)
        $tweede = $(if ($rij.Count -gt 1) { [int]$rij[1].Value } else { 0 })
        if ([int]$rij[0].Value -ge 2 -and ([int]$rij[0].Value - $tweede) -ge 2) { return [string]$rij[0].Key }
        return ''
    }
    $wl = Leer-Wensen $t.Keuzes
    $g = [ordered]@{
        rustiger = [bool]($rustig -ge 3 -and $echte.Count -gt 0 -and ($rustig / $echte.Count) -ge 0.3)
        beste_stijl = (Winnaar $stijl $echte.Count); beste_hook = (Winnaar $hook $echte.Count); beste_opmaak = (Winnaar $opmaak $echte.Count); beste_opening = (Winnaar $opening $echte.Count)
        aantal = $echte.Count; bijgewerkt = (Get-Date).ToString('yyyy-MM-dd HH:mm')
        wensen = $wl.Wensen; kort_van = $wl.KortVan; mijd_hooks = @($wl.MijdHooks)
    }
    try { [IO.File]::WriteAllText((Join-Path $cfgMap 'telefoon-geleerd.json'), (([pscustomobject]$g) | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false))) } catch { }
    return [pscustomobject]$g
}

# ---------------------------------------------------------------- een keuze uitvoeren
# Voor een keuze van de telefoon (Telefoon-Sync) en voor een keuze op de pc (Telefoon-PcKeuze).
# goed, afkeuren en terug: status hier bewaren. hook, rustig en opnieuw: briefje voor maak-staand (die maakt een
# nieuwe versie; "ronde" telt op, dus onbeperkt). Geeft @{ Status; Log }.
# $opmerking: wat je erbij typte. Typ je bij Opnieuw maken iets wat Kliplab begrijpt, dan verandert alleen dat
# (keuze=wens): de stijl, de hook en de opmaak blijven.
function Telefoon-VoerUit($t, [string]$naam, [string]$k, [string]$duim, [string]$SocialsMap, [string]$HulpMap, [string]$opmerking = '') {
    $opmerking = Telefoon-Kort (($opmerking -replace '\s+', ' ').Trim()) $script:OpmerkingMax
    if ($k -eq 'terug') { $opmerking = '' }
    $blijft = $false
    # Verbeter je een woord ("het is Tadek, niet Tarek"), dan leert Kliplab dat. De rest van de opmerking telt als gewone wens.
    $woord = [pscustomobject]@{ Tekst = ''; Rest = $opmerking }
    if ($opmerking -and $script:TelefoonCfgNu) {
        try {
            $gp = Prive-GesprokenPad $script:TelefoonCfgNu (Join-Path $SocialsMap ($naam + ' - staand.mp4'))
            $woord = Woorden-Leer $script:TelefoonCfgNu $naam $(if (Test-Path -LiteralPath $gp) { [IO.File]::ReadAllText($gp) } else { '' }) $opmerking
        } catch { }
    }
    $wensen = @(Lees-Opmerking $woord.Rest)
    $c = Telefoon-Clip $t $naam
    $info = Telefoon-Info $SocialsMap $naam
    $status = ''; $logRegel = ''
    switch ($k) {
        # (GoedOp: is je privélijst daarna veranderd, dan telt deze goedkeuring niet meer voor een clip waar iets in zit. Gekeurd: volgorde in de telefoonapp.)
        'goed'     { $c.Status = 'goed'; $c | Add-Member -NotePropertyName GoedOp -NotePropertyValue ([string][datetime]::UtcNow.Ticks) -Force; $c | Add-Member -NotePropertyName Gekeurd -NotePropertyValue (Get-Date).ToString('o') -Force; $status = 'goed'; $logRegel = 'goedgekeurd: ' + $naam }
        'afkeuren' { $c.Status = 'afgekeurd'; $c | Add-Member -NotePropertyName Gekeurd -NotePropertyValue (Get-Date).ToString('o') -Force; $status = 'afgekeurd'; $logRegel = 'afgekeurd: ' + $naam }
        # (Alleen een duim bij een clip die nog gekeurd wordt: laten staan wat Kliplab met je opmerking deed.)
        'terug'    { $blijft = ([string]$c.Status -eq 'keuren'); $c.Status = 'keuren'; $status = 'keuren' }
        # "Opnieuw maken" met alleen "top" of "ziet er goed uit": niets maken, de clip blijft zoals hij was, met uitleg erbij.
        { $_ -eq 'opnieuw' -and $opmerking -and (-not $woord.Tekst) -and (Opmerking-Tevreden $opmerking) } {
            $k = 'tevreden'; if ('goed', 'afgekeurd' -notcontains [string]$c.Status) { $c.Status = 'keuren' }
            $status = [string]$c.Status; $logRegel = 'niet opnieuw gemaakt, je lijkt tevreden: ' + $naam
        }
        default {
            $opnieuwMap = Join-Path $HulpMap 'opnieuw'
            $c.Ronde = [int]$c.Ronde + 1
            New-Item -ItemType Directory -Force -Path $opnieuwMap | Out-Null
            # Zeg je niet wat er anders moet, of begrijpt Kliplab het niet: dan denkt hij er zelf over na, met een andere stijl en hook.
            $nuW = @($wensen); if ($k -eq 'opnieuw' -and $opmerking -and -not $woord.Tekst -and -not $nuW.Count -and -not (Opmerking-KanNiet $opmerking)) { $nuW = @('denkna:1') }
            $denk = $nuW -contains 'denkna:1'; if ($k -ne 'opnieuw') { $nuW = @($nuW | Where-Object { $_ -ne 'denkna:1' }) }
            $regels = @('telefoon', ('keuze=' + $(if ($k -eq 'opnieuw' -and ($nuW.Count -or $woord.Tekst) -and -not $denk) { 'wens' } else { $k })), ('ronde=' + $c.Ronde))
            $bw = Briefje-Wensen $t.Keuzes $naam $nuW; if ($bw) { $regels += ('wens=' + $bw) }
            $bt = Briefje-Tijden $opmerking; if ($bt) { $regels += ('tijd=' + $bt) }
            [IO.File]::WriteAllLines((Join-Path $opnieuwMap ($naam + '.txt')), [string[]]$regels, (New-Object System.Text.UTF8Encoding($false)))
            $c.Status = 'bezig'; $c.Sinds = (Get-Date).ToString('o'); $status = 'bezig'
            $logRegel = @{ hook = 'andere hook'; rustig = 'minder effecten'; opnieuw = 'opnieuw maken' }[$k] + ': ' + $naam
        }
    }
    # Altijd zetten, ook leeg: anders blijft de opmerking bij een vorige versie van de clip staan.
    if (-not $blijft) {
        $c | Add-Member -NotePropertyName Opmerking -NotePropertyValue $opmerking -Force
        $c | Add-Member -NotePropertyName Uitleg -NotePropertyValue $(if ($opmerking) { [string](Opmerking-Uitleg $opmerking $wensen $(if ($k -eq 'tevreden') { 'opnieuw' } else { $k })) } else { '' }) -Force
    }
    if ($woord.Tekst -and -not $blijft) {
        $mak = 'hook', 'rustig', 'opnieuw' -contains $k
        $c.Uitleg = 'Begrepen: in de ondertitels ' + $woord.Tekst + '.' + $(if ($wensen.Count) { ' Ook: ' + (Wens-Tekst $wensen) + '.' } else { '' }) + $(if ($mak) { ' In de nieuwe versie zie je het.' } else { ' Deze clip zelf aanpassen? Kies Opnieuw maken.' })
    }
    if ($logRegel -and $opmerking) { $logRegel += ' (opmerking: ' + $(if ($wensen.Count) { Wens-Tekst $wensen } elseif ($woord.Tekst) { 'woord verbeterd' } elseif ($k -eq 'tevreden') { $opmerking } else { 'niet herkend, wel bewaard' }) + ')' }
    $id = [guid]::NewGuid().ToString('N')
    $t.Keuzes = @(@($t.Keuzes) + @([pscustomobject]@{ Id = $id; Tijd = (Get-Date).ToString('yyyy-MM-dd HH:mm'); Naam = $naam; Keuze = $k; Duim = $duim
                Stijl = [string]$info['stijl']; Hooksoort = [string]$info['hooksoort']; Opmaak = [string]$info['opmaak']; Rustig = [bool]$info['rustig']
                Opening = [string]$info['opening']; Hook = [string]$info['hook']; Duur = $info['duur']; Opmerking = $opmerking; Wensen = @($wensen) }) | Select-Object -Last $script:TelefoonMaxKeuzes)
    return @{ Status = $status; Log = $logRegel; Id = $id }
}

# Een clip keuren op de pc (Clips > Te keuren). Zonder internet: de clip-hulp laat de keuze binnen een minuut ook op
# je telefoon zien (Doorgeven). Keuze: goed, afkeuren, hook, rustig, opnieuw, terug. Geeft de nieuwe status.
# Wat Kliplab van de opmerking begreep staat daarna als Uitleg bij de clip.
$script:TelefoonKeuzes = @('goed', 'afkeuren', 'hook', 'rustig', 'opnieuw', 'terug')
function Telefoon-PcKeuze([string]$CfgMap, [string]$SocialsMap, [string]$HulpMap, [string]$Naam, [string]$Keuze, [string]$Opmerking = '') {
    $script:TelefoonCfgNu = $CfgMap
    if ($script:TelefoonKeuzes -notcontains $Keuze) { throw ('Onbekende keuze: ' + $Keuze) }
    $slot = Telefoon-SlotOp
    try {
        $t = Telefoon-Lees $CfgMap
        if (-not [string]$t.Map) { $t.Map = $SocialsMap }
        $u = Telefoon-VoerUit $t $Naam $Keuze '' $SocialsMap $HulpMap $Opmerking
        $c = Telefoon-Clip $t $Naam
        # Toch weer keuren, maar van de telefoon gehaald om plaats te maken: opnieuw sturen.
        if ($Keuze -eq 'terug' -and -not (Telefoon-OpServer $c)) { $c.Versie = ''; $c.PSObject.Properties.Remove('VanTelefoon') }
        $c | Add-Member -NotePropertyName Doorgeven -NotePropertyValue ([string]$u.Status) -Force
        $c | Add-Member -NotePropertyName PcKeuze -NotePropertyValue ([string]$u.Id) -Force   # hieraan ziet een lopende ronde dat dit nieuw is
        [void](Telefoon-Leer $CfgMap $t)
        Telefoon-Bewaar $CfgMap $t
    } finally { Telefoon-SlotAf $slot }
    return [string]$u.Status
}
# Hoe staat deze clip bij het keuren? Voor de regel bij Posten. Staat keuren uit, dan alleen iets bij een afgekeurde clip.
function Telefoon-StandTekst($t, [string]$naam) {
    if (-not $t) { return '' }
    $c = $t.Clips.PSObject.Properties[$naam]
    $st = $(if ($c) { [string]$c.Value.Status } else { 'nieuw' })
    if (-not $t.Aan -and $st -ne 'afgekeurd') { return '' }
    switch ($st) {
        'goed' { return 'Keuring: goedgekeurd' }
        'afgekeurd' { return 'Keuring: afgekeurd (gaat niet vanzelf online)' }
        'bezig' { return 'Keuring: nieuwe versie wordt gemaakt' }
    }
    $tekst = 'Keuring: wacht op je keuze (hier of op je telefoon)'
    # Een nieuwe versie na je opmerking: wat vroeg je, en wat deed Kliplab ermee?
    if ($c -and [string]$c.Value.Opmerking) { $tekst += "`r`n" + 'Je vroeg: "' + [string]$c.Value.Opmerking + '". ' + [string]$c.Value.Uitleg }
    return $tekst
}

# Sleutel van een moment, zoals in gepost-v4.json (zelfde vorm als Get-MomentKey in de Clip-poster).
function Telefoon-Sleutel([string]$naam) {
    if ($naam -match '^(?:Kliplab|Replay) (\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2})(?: moment (\d+))?') {
        if ($Matches[2]) { return ('{0} m{1:D2}' -f $Matches[1], [int]$Matches[2]) }
        return $Matches[1]
    }
    return ''
}
# Staat deze clip nu op de server? (Versie = ooit gestuurd, VanTelefoon = daarna weggehaald om plaats te maken.)
function Telefoon-OpServer($c) { return [bool]([string]$c.Versie -and -not ($c.PSObject.Properties.Name -contains 'VanTelefoon' -and $c.VanTelefoon)) }
# De server bewaart hooguit 80 clips. Is het vol, dan een clip van de server halen voor $nieuw, in deze volgorde:
#  1. een clip die al langer dan een dag gekeurd is;
#  2. de oudste die nog wacht (alleen als die ouder is dan $nieuw);
#  3. toch een gekeurde clip.
# Zo blijft een clip die je net goed- of afkeurt op je telefoon bij Goed of Afgekeurd staan, ook als er meer dan 80
# clips wachten (eerst haalde de volgende nieuwe clip hem binnen een minuut weg). Een clip die nog opnieuw gemaakt
# wordt blijft staan. De keuze blijft op de pc bewaard: afgekeurd blijft afgekeurd. $volgorde: namen, nieuwste eerst.
function Telefoon-NetGekeurd($c) {
    if (-not ($c.PSObject.Properties.Name -contains 'Gekeurd') -or -not [string]$c.Gekeurd) { return $false }
    $d = [datetime]::MinValue
    if (-not [datetime]::TryParse([string]$c.Gekeurd, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$d)) { return $false }
    return ($d -gt (Get-Date).AddDays(-1))
}
function Telefoon-MaakPlaats($t, [string[]]$volgorde, [string]$nieuw, [string]$server, [string]$sessie) {
    $plek = [Array]::IndexOf($volgorde, $nieuw)
    $weg = ''
    foreach ($soort in 'oudgekeurd', 'wacht', 'gekeurd') {
        for ($i = $volgorde.Count - 1; $i -ge 0 -and -not $weg; $i--) {
            if ($soort -eq 'wacht' -and $i -le $plek) { break }
            $p = $t.Clips.PSObject.Properties[$volgorde[$i]]
            if (-not $p -or $volgorde[$i] -eq $nieuw -or -not (Telefoon-OpServer $p.Value)) { continue }
            $st = [string]$p.Value.Status
            $gekeurd = ($st -eq 'goed' -or $st -eq 'afgekeurd')
            if (($soort -eq 'oudgekeurd' -and $gekeurd -and -not (Telefoon-NetGekeurd $p.Value)) -or ($soort -eq 'gekeurd' -and $gekeurd) -or ($soort -eq 'wacht' -and $st -eq 'keuren')) { $weg = $volgorde[$i] }
        }
        if ($weg) { break }
    }
    if (-not $weg) { return $false }
    $r = Telefoon-Api $server 'POST' '/telefoon/weg' @{ namen = @($weg) } $sessie
    if (-not $r.Ok) { return $false }
    $t.Clips.PSObject.Properties[$weg].Value | Add-Member -NotePropertyName VanTelefoon -NotePropertyValue $true -Force
    return $true
}

# Het bericht aan de server dat een keuze is uitgevoerd, met je opmerking en wat Kliplab ervan begreep.
function Telefoon-KlaarTekst([string]$naam, [int]$nr, [string]$status, $c) {
    return @{ naam = $naam; nr = $nr; status = $status; opmerking = [string]$c.Opmerking; uitleg = [string]$c.Uitleg }
}
# Wat er in de nieuwe versie veranderd is (maak-staand schrijft dat in info.json). Niets bekend: wat er al stond.
function Telefoon-Gedaan([string]$map, [string]$naam, [string]$anders) {
    try {
        $j = Get-Content -LiteralPath (Join-Path $map ($naam + ' - info.json')) -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([string]$j.gedaan) { return [string]$j.gedaan }
    } catch { }
    return $anders
}
# Keuzes die op de server wachten ophalen en uitvoeren. Elke keuze eerst hier bewaren, dan pas afmelden: valt de pc
# daarna uit, dan is een afkeuring niet kwijt. Geeft @{ Ok; Status; Fout; Merk }.
function Telefoon-HaalKeuzes([string]$CfgMap, $t, $merk, [string]$SocialsMap, [string]$HulpMap, [string]$Server, [string]$sessie, $log) {
    $script:TelefoonCfgNu = $CfgMap
    $r = Telefoon-Api $Server 'GET' '/telefoon/opdrachten' $null $sessie
    if (-not $r.Ok) { return @{ Ok = $false; Status = $r.Status; Fout = (Telefoon-Fouttekst $r); Merk = $merk } }
    $script:TelefoonTikTok = @()
    foreach ($o in @($r.Data.opdrachten)) {
        if (-not $o -or -not [string]$o.naam) { continue }
        $naam = [string]$o.naam
        # Een clip die je voor TikTok koos: dat doet ClipPoster.ps1 -TikTokTelefoon (zie Volg-TikTok in clip-hulp.ps1).
        if ($naam -like 'TikTok *') { $script:TelefoonTikTok += ($naam + '|' + [int]$o.nr); continue }
        $u = Telefoon-VoerUit $t $naam ([string]$o.opdracht) ([string]$o.duim) $SocialsMap $HulpMap ([string]$o.opmerking)
        $c = Telefoon-Clip $t $naam
        $c.Nr = [int]$o.nr
        if ($c.PSObject.Properties.Name -contains 'Doorgeven') { $c.PSObject.Properties.Remove('Doorgeven') }   # de keuze op de telefoon is nieuwer
        if ($u.Log) { $log.Add($u.Log) }
        $merk = Telefoon-BewaarRonde $CfgMap $t $merk
        [void](Telefoon-Api $Server 'POST' '/telefoon/klaar' (Telefoon-KlaarTekst $naam ([int]$o.nr) $u.Status $c) $sessie)
    }
    return @{ Ok = $true; Status = $r.Status; Fout = ''; Merk = $merk }
}

# Keuren uitgezet: de clips van de telefoon halen. Anders blijven ze daar staan (tot 80) en doen de knoppen niets meer.
# Eerst de keuzes ophalen die nog op de server wachten, dan is een afkeuring van vlak voor het uitzetten niet kwijt.
# De keuringen blijven op de pc bewaard. Versie wordt leeg: zet je keuren weer aan, dan gaan de clips opnieuw naar je
# telefoon, met hun keuze. Lukt het niet (geen internet), dan over een minuut weer. Daarna doet het niets meer.
function Telefoon-Opruimen([string]$CfgMap, $t, [string]$SocialsMap, [string]$HulpMap, [string]$Server) {
    $namen = @($t.Clips.PSObject.Properties | Where-Object { Telefoon-OpServer $_.Value } | ForEach-Object { $_.Name })
    if (-not $namen.Count) { return '' }
    if (-not $SocialsMap -or -not (Test-Path -LiteralPath $SocialsMap)) { return '' }   # eerst de map terug, anders kunnen keuzes niet goed uitgevoerd worden
    $sessie = Telefoon-Sessie $CfgMap
    if (-not $sessie) { return '' }
    $merk = Telefoon-Merk $t
    $log = New-Object System.Collections.Generic.List[string]
    $nog = 'Clips keuren op je telefoon staat uit, maar de clips op je telefoon weghalen lukte nog niet: '
    $k = Telefoon-HaalKeuzes $CfgMap $t $merk $SocialsMap $HulpMap $Server $sessie $log
    if (-not $k.Ok) { return ($nog + $k.Fout + '. Kliplab probeert het over een minuut weer.') }
    $merk = $k.Merk
    $fout = ''; $weg = 0
    for ($i = 0; $i -lt $namen.Count; $i += 100) {
        $deel = @($namen | Select-Object -Skip $i -First 100)
        $w = Telefoon-Api $Server 'POST' '/telefoon/weg' @{ namen = $deel } $sessie
        if (-not $w.Ok) { $fout = Telefoon-Fouttekst $w; break }
        foreach ($n in $deel) {
            $p = $t.Clips.PSObject.Properties[$n]
            if (-not $p) { continue }
            $p.Value.Versie = ''
            foreach ($x in 'VanTelefoon', 'Doorgeven') { if ($p.Value.PSObject.Properties.Name -contains $x) { $p.Value.PSObject.Properties.Remove($x) } }
            $weg++
        }
    }
    [void](Telefoon-BewaarRonde $CfgMap $t $merk)
    [void](Telefoon-Leer $CfgMap $t)
    if ($weg) { $log.Add($(if ($weg -eq 1) { '1 clip van je telefoon gehaald' } else { [string]$weg + ' clips van je telefoon gehaald' })) }
    if ($fout) { $log.Add('de rest lukte nog niet (' + $fout + '), over een minuut weer') }
    return ('Clips keuren op je telefoon staat uit: ' + ($log -join '; ') + '.')
}

# ---------------------------------------------------------------- de ronde (elke minuut vanuit de clip-hulp)
# Geeft een korte tekst voor het logboek ('' = niets gebeurd). Gooit niet.
# $Gepost: sleutels van momenten die al op YouTube staan (die hoeven niet meer gekeurd te worden).
# De stand voor het venster (Telefoon-BewaarStand) krijgt alleen wat er mis is.
function Telefoon-Sync {
    param([string]$CfgMap, [string]$SocialsMap, [string]$HulpMap, [string]$Server, [string]$Ffmpeg, [scriptblock]$Melding = $null, [int]$Max = $script:TelefoonMaxUpload, [hashtable]$Gepost = @{})
    $script:TelefoonMis = ''
    try { $uit = Telefoon-DoeRonde @PSBoundParameters }
    catch { Telefoon-BewaarStand $CfgMap ('Clips keuren op je telefoon: ' + $_.Exception.Message); throw }
    if ((Telefoon-Lees $CfgMap).Aan) { Telefoon-BewaarStand $CfgMap $script:TelefoonMis }
    return $uit
}
function Telefoon-Fout([string]$tekst) { $script:TelefoonMis = $tekst; return $tekst }
function Telefoon-DoeRonde {
    param([string]$CfgMap, [string]$SocialsMap, [string]$HulpMap, [string]$Server, [string]$Ffmpeg, [scriptblock]$Melding = $null, [int]$Max = $script:TelefoonMaxUpload, [hashtable]$Gepost = @{})
    $t = Telefoon-Lees $CfgMap
    if (-not $t.Aan) { return (Telefoon-Opruimen $CfgMap $t $SocialsMap $HulpMap $Server) }
    # Map weg (schijf los, map hernoemd): niets doen. Anders lijkt elke clip weg en raken al je keuringen kwijt.
    if (-not $SocialsMap -or -not (Test-Path -LiteralPath $SocialsMap)) { return (Telefoon-Fout ('Clips keuren op je telefoon: de map met clips bestaat niet: ' + $SocialsMap)) }
    $sessie = Telefoon-Sessie $CfgMap
    if (-not $sessie) { return (Telefoon-Fout 'Clips keuren op je telefoon: log in Kliplab in met je account (open Kliplab op de pc).') }
    $merk = Telefoon-Merk $t
    if ([string]$t.Map -ne $SocialsMap) { $t.Map = $SocialsMap }
    $log = New-Object System.Collections.Generic.List[string]
    $opnieuwMap = Join-Path $HulpMap 'opnieuw'

    # 1. Keuzes van de telefoon
    $k = Telefoon-HaalKeuzes $CfgMap $t $merk $SocialsMap $HulpMap $Server $sessie $log
    if ($k.Status -eq 401) { return (Telefoon-Fout 'Clips keuren op je telefoon: je Kliplab-login op deze pc is verlopen. Open Kliplab en log opnieuw in.') }
    if (-not $k.Ok) { return (Telefoon-Fout ('Clips keuren op je telefoon: ' + $k.Fout + '.')) }
    $merk = $k.Merk

    # 1b. Keuzes die je op de pc maakte (Clips > Te keuren): ook op de telefoon laten zien.
    foreach ($pr in @($t.Clips.PSObject.Properties)) {
        $c = $pr.Value
        if (-not ($c.PSObject.Properties.Name -contains 'Doorgeven') -or -not [string]$c.Doorgeven) { continue }
        $d = Telefoon-Api $Server 'POST' '/telefoon/klaar' (Telefoon-KlaarTekst $pr.Name ([int]$c.Nr) ([string]$c.Doorgeven) $c) $sessie
        if ($d.Ok -or $d.Status -eq 404) { $c.PSObject.Properties.Remove('Doorgeven') }
    }

    # 2. Gepost of weg: van de server halen (eerst, dan is er plaats voor nieuwe clips). Per 100: de server
    # neemt er hooguit 200 per keer aan.
    $opPc = @(Telefoon-ClipsOpPc $SocialsMap | Where-Object { -not $Gepost.ContainsKey((Telefoon-Sleutel $_.BaseName)) })
    $volgorde = [string[]]@($opPc | ForEach-Object { $_.BaseName -replace '\s*-\s*staand$', '' })
    $namenOpPc = @{}; foreach ($n in $volgorde) { $namenOpPc[$n] = $true }
    $weg = @($t.Clips.PSObject.Properties | Where-Object { -not $namenOpPc.ContainsKey($_.Name) } | ForEach-Object { $_.Name })
    for ($i = 0; $i -lt $weg.Count; $i += 100) {
        $deel = @($weg | Select-Object -Skip $i -First 100)
        $w = Telefoon-Api $Server 'POST' '/telefoon/weg' @{ namen = $deel } $sessie
        if ($w.Ok) { foreach ($n in $deel) { $t.Clips.PSObject.Properties.Remove($n) } }
    }

    # 3. Nieuwe of vernieuwde clips naar de telefoon (nieuwste eerst)
    $gestuurd = 0; $nieuwGestuurd = 0
    $tekstNog = $script:TelefoonMaxTeksten; $tekstGedaan = 0
    $opServer = @($t.Clips.PSObject.Properties | Where-Object { Telefoon-OpServer $_.Value }).Count
    $lijst = $null; try { $lijst = Prive-Lees $CfgMap } catch { [void](Telefoon-Fout $_.Exception.Message) }
    foreach ($f in $opPc) {
        $naam = ($f.BaseName -replace '\s*-\s*staand$', '')
        $c = Telefoon-Clip $t $naam
        $v = Telefoon-Versie $f
        # Iets van je privélijst gevonden, of een uitspraak die je eerst zelf moet horen: dan opnieuw sturen, met de melding erbij, en weer laten keuren.
        $nakijken = ''
        if ([string]$c.Status -ne 'afgekeurd') { $nakijken = Telefoon-Nakijken $t $CfgMap $lijst $SocialsMap $naam $f.FullName }
        if ($nakijken -or [string]$c.Versie -eq ($v + '-prive')) { $v += '-prive' }
        # Een opnieuw-maken-opdracht die maak-staand niet kon uitvoeren (origineel weg): het briefje is weg, de clip
        # niet veranderd. Dan weer gewoon te keuren.
        if ($c.Status -eq 'bezig' -and $c.Versie -eq $v -and -not (Test-Path -LiteralPath (Join-Path $opnieuwMap ($naam + '.txt')))) {
            $c.Status = 'keuren'
            # Waarom het niet lukte staat er op je telefoon bij (zie storingen.ps1).
            $waarom = $(if ([string]$c.Opmerking) { 'Een nieuwe versie maken lukte niet. De clip is gebleven zoals hij was.' } else { '' }); if (Get-Command OpnieuwFout-Tekst -ErrorAction SilentlyContinue) { $ft = OpnieuwFout-Tekst $HulpMap $naam; if ($ft) { $waarom = $ft } }
            $c | Add-Member -NotePropertyName Uitleg -NotePropertyValue $waarom -Force
            $d = Telefoon-Api $Server 'POST' '/telefoon/klaar' (Telefoon-KlaarTekst $naam ([int]$c.Nr) 'keuren' $c) $sessie
            # Geen internet: de volgende ronde weer (anders blijft de clip op je telefoon voor altijd in de maak).
            if (-not $d.Ok -and $d.Status -ne 404) { $c | Add-Member -NotePropertyName Doorgeven -NotePropertyValue 'keuren' -Force }
            $log.Add('kon niet opnieuw gemaakt worden (staat weer bij Keuren): ' + $naam)
            continue
        }
        if ($c.Versie -eq $v) {
            # Zelfde video. Titel of tekst op de pc veranderd (of nog nooit vergeleken)? Dan alleen die bijwerken.
            if ($tekstNog -le 0 -or [string]$c.Status -eq 'bezig' -or -not (Telefoon-OpServer $c)) { continue }
            $iv = Telefoon-InfoVersie $SocialsMap $naam
            if ([string]$c.InfoVersie -eq $iv) { continue }
            $tekstNog--
            $s = Telefoon-StuurInfo $SocialsMap $naam $c $Server $sessie
            if ($s -eq 'ok') { $c | Add-Member -NotePropertyName InfoVersie -NotePropertyValue $iv -Force; $tekstGedaan++; continue }
            if ($s -eq 'oud') { $tekstNog = 0; continue }   # de server is nog niet bijgewerkt: later weer
            if ($s -ne 'weg') { $tekstNog = 0; [void](Telefoon-Fout ('Titel of tekst op je telefoon bijwerken lukte niet: ' + $s)); continue }
            # De pc dacht dat de clip op de telefoon stond, maar de server heeft hem niet meer: opnieuw sturen.
            $c.Versie = ''; $opServer--
        }
        if ($gestuurd -ge $Max) { continue }
        if ($f.LastWriteTime -gt (Get-Date).AddSeconds(-60) -and $f.CreationTime -gt (Get-Date).AddSeconds(-60)) { continue }   # wordt misschien nog geschreven
        if (-not $Ffmpeg) { [void](Telefoon-Fout 'Clips keuren op je telefoon: ffmpeg ontbreekt.'); $log.Add('ffmpeg ontbreekt'); break }
        # Vol? Eerst plaats maken, voordat er een voorvertoning gemaakt wordt. Lukt dat niet (alles op de telefoon is
        # nieuwer en nog niet gekeurd), dan is het klaar voor nu: oudere clips komen als je er een paar gekeurd hebt.
        $stondEr = Telefoon-OpServer $c
        if (-not $stondEr -and $opServer -ge $script:TelefoonMaxOpServer) {
            if (-not (Telefoon-MaakPlaats $t $volgorde $naam $Server $sessie)) { break }
            $opServer--
        }
        $iv = Telefoon-InfoVersie $SocialsMap $naam
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ('kliplab-telefoon-' + [guid]::NewGuid().ToString('N') + '.mp4')
        try {
            if (-not (Telefoon-Voorvertoning $Ffmpeg $f.FullName $tmp)) { $log.Add('voorvertoning maken lukte niet: ' + $naam); [void](Telefoon-Fout ('Voorvertoning voor je telefoon maken lukte niet: ' + $naam)); continue }
            $info = Telefoon-KorteInfo (Telefoon-Info $SocialsMap $naam)
            $info['ronde'] = [int]$c.Ronde
            if ($nakijken) { $info['nakijken'] = $nakijken }
            $kop = @{ 'x-kliplab-info' = (ConvertTo-Base64UrlTekst (([pscustomobject]$info) | ConvertTo-Json -Compress -Depth 4)) }
            $u = Telefoon-Api $Server 'PUT' ('/telefoon/clip?naam=' + [Uri]::EscapeDataString($naam)) $null $sessie $tmp $kop
            if ($u.Status -eq 409 -and (Telefoon-MaakPlaats $t $volgorde $naam $Server $sessie)) {
                # De server is voller dan de pc dacht: plaats gemaakt, nog een keer.
                $opServer--
                $u = Telefoon-Api $Server 'PUT' ('/telefoon/clip?naam=' + [Uri]::EscapeDataString($naam)) $null $sessie $tmp $kop
            }
            if (-not $u.Ok) {
                [void](Telefoon-Fout ('Clips naar je telefoon sturen lukte niet: ' + (Telefoon-Fouttekst $u)))
                # Vol, login verlopen, of server weg of in storing: dat geldt voor elke clip. Stoppen; over een minuut weer.
                if ($u.Status -in 0, 401, 409 -or $u.Status -ge 500) { $log.Add('naar de telefoon sturen: ' + (Telefoon-Fouttekst $u)); break }
                $log.Add('naar de telefoon sturen lukte niet (' + (Telefoon-Fouttekst $u) + '): ' + $naam); continue
            }
            # Al gekeurd op de pc voordat hij op de telefoon stond: die keuze blijft (ook op de telefoon).
            $alGekeurd = ((-not $c.Versie) -and ([string]$c.Status -eq 'goed' -or [string]$c.Status -eq 'afgekeurd'))
            if (-not $alGekeurd -and ($c.Status -eq 'nieuw' -or -not $c.Versie)) {
                # Alleen melden bij echt nieuwe clips, niet bij oudere die nu pas aan de beurt zijn.
                if ($f.LastWriteTime -gt (Get-Date).AddDays(-2)) { $nieuwGestuurd++ }
            }
            $c.Versie = $v; $gestuurd++
            # Versie 1 = de clip is nieuw voor de server, die telt de keuzes dan weer vanaf 0. Met het oude nummer zou de
            # server je keuze negeren (goedgekeurd stond dan op de telefoon weer bij Keuren).
            if ($u.Data -and [int]$u.Data.versie -eq 1) { $c.Nr = 0 }
            $c | Add-Member -NotePropertyName InfoVersie -NotePropertyValue $iv -Force
            if ($c.PSObject.Properties.Name -contains 'VanTelefoon') { $c.PSObject.Properties.Remove('VanTelefoon') }
            if (-not $stondEr) { $opServer++ }
            if ($alGekeurd) { [void](Telefoon-Api $Server 'POST' '/telefoon/klaar' (Telefoon-KlaarTekst $naam ([int]$c.Nr) ([string]$c.Status) $c) $sessie) }
            elseif ([string]$c.Status -eq 'bezig' -and [string]$c.Opmerking) {
                # De nieuwe versie na je opmerking: laat erbij zien wat je vroeg en wat er veranderd is.
                $c.Status = 'keuren'
                $c.Uitleg = Telefoon-Gedaan $SocialsMap $naam ([string]$c.Uitleg)
                [void](Telefoon-Api $Server 'POST' '/telefoon/klaar' (Telefoon-KlaarTekst $naam ([int]$c.Nr) 'keuren' $c) $sessie)
            }
            else { $c.Status = 'keuren'; foreach ($x in 'Opmerking', 'Uitleg') { if ($c.PSObject.Properties.Name -contains $x) { $c.PSObject.Properties.Remove($x) } } }
            $log.Add('naar de telefoon gestuurd: ' + $naam)
        } finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    }

    if ($tekstGedaan) { $log.Add('titel of tekst bijgewerkt op je telefoon: ' + $(if ($tekstGedaan -eq 1) { '1 clip' } else { [string]$tekstGedaan + ' clips' })) }
    [void](Telefoon-BewaarRonde $CfgMap $t $merk)
    [void](Telefoon-Leer $CfgMap $t)
    if ($nieuwGestuurd -and $Melding) { try { & $Melding $nieuwGestuurd } catch { } }
    if ($log.Count) { return ('Clips keuren op je telefoon: ' + ($log -join '; ') + '.') }
    return ''
}
