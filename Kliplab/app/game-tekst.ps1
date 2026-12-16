# Kliplab - game van een stream herkennen aan de tekst die de game zelf in beeld zet (draait in de clip-hulp).
# Werkt zonder Claude en zonder internet: ffmpeg haalt een paar beelden uit de opname en de tekstlezer van
# Windows (Windows.Media.Ocr) leest wat er staat. GTA 6 toont bijvoorbeeld "JASON & LUCIA / BRIEF / PROGRESS",
# Arma Reforger "TOGGLE OBJECT OWNERSHIP INFO" en "YOU ARE CAPTURING THIS BASE".
# Is het niet duidelijk, dan zegt dit script niets en vraagt Kliplab het (game-herkenning.ps1).
# De naam van een game telt bewust NIET: het PS5-menu noemt ook games die vrienden spelen.

# Per game (herkend aan een hashtag uit de instellingen): Eigen = komt alleen in deze game voor,
# Extra = telt alleen mee als er ook iets eigens gezien is. Kleine letters, alleen a-z, woorden met een spatie.
$script:GameTekstWoorden = @(
    @{ Tags = @('gta6', 'gtavi')
       Eigen = @('jason lucia', 'lucia brief')
       Extra = @('brief progress', 'photo studio', 'retry checkpoint', 'restart mission') }
    @{ Tags = @('armareforger', 'arma')
       Eigen = @('object ownership', 'vanilla everon', 'capturing this base', 'base under attack')
       Extra = @('toggle object', 'active admins') }
)
$script:GameTekstVersie = 1      # ophogen als de woorden veranderen: dan worden onbekende streams opnieuw bekeken
$script:GameTekstOcr = $null

function GameTekst-Schoon([string]$t) { return ' ' + (($t.ToLower() -replace '[^a-z]+', ' ').Trim()) + ' ' }

# Teksten (een per beeld) -> game. Zeker = minstens 3 beelden, waarvan 2 met iets eigens, en 85% dezelfde game.
function GameTekst-Oordeel([string[]]$Teksten, $Games) {
    $tel = @{}
    foreach ($g in @($Games)) {
        $w = $script:GameTekstWoorden | Where-Object { $x = $_; @($g.Tags | Where-Object { $x.Tags -contains $_ }).Count } | Select-Object -First 1
        if (-not $w) { continue }
        $eigen = 0; $extra = 0
        foreach ($t in $Teksten) {
            $s = GameTekst-Schoon $t
            if (@($w.Eigen | Where-Object { $s.Contains(' ' + $_ + ' ') }).Count) { $eigen++ }
            elseif (@($w.Extra | Where-Object { $s.Contains(' ' + $_ + ' ') }).Count) { $extra++ }
        }
        $tel[$g.Naam] = $(if ($eigen -ge 2) { $eigen + $extra } else { $eigen })
    }
    $game = ''
    if ($tel.Count) {
        $som = ($tel.Values | Measure-Object -Sum).Sum
        $top = $tel.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 1
        if ($top.Value -ge 3 -and $top.Value / $som -ge 0.85) { $game = [string]$top.Key }
    }
    return [pscustomobject]@{ Game = $game; Tel = $tel }
}

# Tekstlezer van Windows klaarzetten. $false = deze pc heeft hem niet (geen taal met tekstherkenning).
function GameTekst-Start {
    if ($script:GameTekstOcr) { return $true }
    try {
        Add-Type -AssemblyName System.Runtime.WindowsRuntime
        [void][Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
        [void][Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
        [void][Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics, ContentType = WindowsRuntime]
        $script:GameTekstTask = @([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
            $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
        $script:GameTekstOcr = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
    } catch { $script:GameTekstOcr = $null }
    return [bool]$script:GameTekstOcr
}
function GameTekst-Wacht($op, [type]$soort) {
    $t = $script:GameTekstTask.MakeGenericMethod($soort).Invoke($null, @($op))
    if (-not $t.Wait(20000)) { throw 'tekst lezen duurt te lang' }
    return $t.Result
}
function GameTekst-Lees([string]$plaatje) {
    $st = $null; $b = $null
    try {
        $f = GameTekst-Wacht ([Windows.Storage.StorageFile]::GetFileFromPathAsync($plaatje)) ([Windows.Storage.StorageFile])
        $st = GameTekst-Wacht ($f.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
        $d = GameTekst-Wacht ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($st)) ([Windows.Graphics.Imaging.BitmapDecoder])
        $b = GameTekst-Wacht ($d.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
        return [string](GameTekst-Wacht ($script:GameTekstOcr.RecognizeAsync($b)) ([Windows.Media.Ocr.OcrResult])).Text
    } finally { if ($b) { $b.Dispose() }; if ($st) { $st.Dispose() } }
}
function GameTekst-Duur([string]$Ffprobe, [string]$pad) {
    $d = 0.0
    foreach ($r in @(& $Ffprobe -v error -show_entries format=duration -of csv=p=0 $pad 2>$null)) {
        if ([double]::TryParse(([string]$r).Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) { return $d }
    }
    return 0.0
}

# Waar kijken we naar? De hele opname van de stream; voor een F9-clip het stuk opname rond dat moment;
# is de opname weg, dan de losse clips van die stream. Geeft een lijst van (Pad, Tijd).
function GameTekst-Momenten([string]$Stream, [string]$OpnameMap, [string[]]$ClipMappen, [string]$Ffprobe) {
    $uit = New-Object System.Collections.Generic.List[object]
    $vorm = 'yyyy-MM-dd HH-mm-ss'; $inv = [Globalization.CultureInfo]::InvariantCulture
    $t = [datetime]::ParseExact($Stream, $vorm, $inv)
    $opnames = @(Get-ChildItem -LiteralPath $OpnameMap -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -match '^\.(mp4|mkv|mov|flv|ts)$' -and $_.BaseName -match '^\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}$' -and $_.BaseName -le $Stream } |
        Sort-Object BaseName -Descending)
    if ($opnames.Count) {
        $o = $opnames[0]
        $duur = GameTekst-Duur $Ffprobe $o.FullName
        $sinds = ($t - [datetime]::ParseExact($o.BaseName, $vorm, $inv)).TotalSeconds
        if ($sinds -eq 0 -and $duur -gt 0) {
            for ($i = 0; $i -lt 60; $i++) { $uit.Add([pscustomobject]@{ Pad = $o.FullName; Tijd = $duur * ($i + 0.5) / 60 }) }
        } elseif ($sinds -gt 0 -and $sinds -le $duur + 60) {
            $van = [math]::Max(0.0, $sinds - 600); $tot = [math]::Min($duur - 1, $sinds + 300)
            for ($i = 0; $i -lt 30 -and $tot -gt $van; $i++) { $uit.Add([pscustomobject]@{ Pad = $o.FullName; Tijd = $van + ($tot - $van) * ($i + 0.5) / 30 }) }
        }
    }
    if (-not $uit.Count) {
        foreach ($map in $ClipMappen) {
            $clips = @(Get-ChildItem -LiteralPath $map -File -Filter ('*' + $Stream + '*.mp4') -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -First 15)
            foreach ($c in $clips) {
                $duur = GameTekst-Duur $Ffprobe $c.FullName
                if ($duur -gt 0) { foreach ($p in 0.15, 0.4, 0.65, 0.9) { $uit.Add([pscustomobject]@{ Pad = $c.FullName; Tijd = $duur * $p }) } }
            }
            if ($uit.Count) { break }
        }
    }
    return $uit.ToArray()
}

# Herkent een stream. Geeft Game ('' = niet duidelijk), Tel (beelden per game) en Beelden (gelezen).
function Kliplab-LeesGame {
    param([string]$Stream, $Games, [string]$OpnameMap, [string[]]$ClipMappen, [string]$Hulp, [string]$Ffmpeg, [string]$Ffprobe)
    $leeg = [pscustomobject]@{ Game = ''; Tel = @{}; Beelden = 0 }
    if (-not (GameTekst-Start)) { return $leeg }
    $inv = [Globalization.CultureInfo]::InvariantCulture
    New-Item -ItemType Directory -Force -Path $Hulp | Out-Null
    $beeld = Join-Path (Resolve-Path -LiteralPath $Hulp).ProviderPath 'game-beeld.jpg'
    $teksten = @()
    $ik = [Diagnostics.Process]::GetCurrentProcess(); $was = $ik.PriorityClass
    try {
        try { $ik.PriorityClass = 'BelowNormal' } catch { }      # ffmpeg neemt dit over: de pc blijft vlot
        foreach ($m in @(GameTekst-Momenten $Stream $OpnameMap $ClipMappen $Ffprobe)) {
            try {
                Remove-Item -LiteralPath $beeld -Force -ErrorAction SilentlyContinue
                & $Ffmpeg -y -nostdin -loglevel quiet -ss $m.Tijd.ToString('0.0', $inv) -i $m.Pad -frames:v 1 -vf 'scale=1920:-2' -q:v 3 $beeld 2>$null | Out-Null
                if (Test-Path -LiteralPath $beeld) { $teksten += (GameTekst-Lees $beeld) }
            } catch { }
        }
    } finally {
        try { $ik.PriorityClass = $was } catch { }
        Remove-Item -LiteralPath $beeld -Force -ErrorAction SilentlyContinue
    }
    if (-not $teksten.Count) { return $leeg }
    $o = GameTekst-Oordeel $teksten $Games
    return [pscustomobject]@{ Game = $o.Game; Tel = $o.Tel; Beelden = $teksten.Count }
}

# Voor de clip-hulp: bekijkt de eerste stream met clips zonder game die nog niet bekeken is, en onthoudt de game in
# game-per-stream.json. Een stream per keer, en elke stream maar een keer (game-tekst.json).
# $null = niets te doen. Een game die al bekend of gekozen is, wordt nooit veranderd.
function Kliplab-LeesVolgendeGame {
    param([string]$Socials, [string]$Hulp, [string]$OpnameMap, [string[]]$ClipMappen, [string]$Ffmpeg, [string]$Ffprobe,
          [string]$ConfigPad = '', [string]$StatusPad = '')
    $open = Kliplab-HerkenGames -Socials $Socials -Hulp $Hulp -ConfigPad $ConfigPad -StatusPad $StatusPad -Proef
    if (-not $open -or -not @($open.Vragen).Count -or -not (GameTekst-Start)) { return $null }
    $games = @((GameHerkenning-Games $ConfigPad).Games)
    $pad = Join-Path $Hulp 'game-tekst.json'
    $gezien = @{}
    try { if (Test-Path -LiteralPath $pad) { foreach ($p in ([IO.File]::ReadAllText($pad) | ConvertFrom-Json).PSObject.Properties) { $gezien[$p.Name] = $p.Value } } } catch { }
    # Opnieuw kijken als de woorden of de ingestelde games veranderd zijn.
    $merk = [string]$script:GameTekstVersie + '|' + ((@($games | ForEach-Object { $_.Naam }) | Sort-Object) -join ',')
    $s = @($open.Vragen | ForEach-Object { [string]$_.Stream } | Where-Object { -not $gezien.ContainsKey($_) -or [string]$gezien[$_].merk -ne $merk } | Sort-Object -Descending) | Select-Object -First 1
    if (-not $s) { return $null }
    $r = Kliplab-LeesGame -Stream $s -Games $games -OpnameMap $OpnameMap -ClipMappen $ClipMappen -Hulp $Hulp -Ffmpeg $Ffmpeg -Ffprobe $Ffprobe
    if ($r.Game) {
        $sg = Lees-StreamGames $Hulp
        if (-not $sg.Games.ContainsKey($s)) { $sg.Games[$s] = $r.Game; Bewaar-StreamGames $Hulp $sg }
    }
    $gezien[$s] = [pscustomobject]@{ game = $r.Game; beelden = $r.Beelden; tel = [pscustomobject]$r.Tel; merk = $merk; datum = (Get-Date).ToString('yyyy-MM-dd HH:mm') }
    GameHerkenning-Schrijf $pad (([pscustomobject]$gezien) | ConvertTo-Json -Depth 5)
    return [pscustomobject]@{ Stream = $s; Game = $r.Game; Tel = $r.Tel; Beelden = $r.Beelden }
}
