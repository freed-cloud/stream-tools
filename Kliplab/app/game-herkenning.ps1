# Kliplab - game van een clip bepalen, per stream (draait in de clip-hulp, en via Posten > Meer).
# De Clip-poster herkent de game aan de hashtag in "- tekst.txt" (#gta6, #armareforger ...). Zonder Claude-sleutel
# of handmatige titel zet maak-staand daar geen game in, en dan blijft de clip bij Overgeslagen staan
# ("game onbekend"). Een stream is (bijna altijd) een game. Daarom onthoudt Kliplab de game per stream
# (Hulp\game-per-stream.json) en vult hij die aan bij alle clips van die stream die nog geen game hebben:
#  - vanzelf, als andere clips van dezelfde stream de game al hebben (via Claude of een eigen tekst);
#  - of als jij hem een keer kiest (Posten > Meer > Game kiezen). Kliplab vraagt dat met een telefoonmelding.
# Er wordt niets verwijderd; een tekst wordt alleen aangevuld. Geposte clips blijven zoals ze zijn.
# (Herkennen aan het beeld is getest op de echte clips en zat te vaak fout. Daarom niet.)

# Games met hun hashtags uit de instellingen van de Clip-poster (hoofdkanaal). $Pad = alleen voor testen.
function GameHerkenning-Games([string]$Pad = '') {
    $paden = @()
    if ($Pad) { $paden = @($Pad) } else {
        $paden = @((Join-Path $env:APPDATA 'Kliplab\Posten\config.json'), (Join-Path $env:APPDATA 'ClipPoster\config.json'))
    }
    foreach ($p in $paden) {
        if (-not (Test-Path -LiteralPath $p)) { continue }
        try { $c = [IO.File]::ReadAllText($p) | ConvertFrom-Json } catch { continue }
        return [pscustomobject]@{ Games = @(GameHerkenning-GamesUit $c.Games); Ntfy = [string]$c.NtfyTopic }
    }
    return [pscustomobject]@{ Games = @(); Ntfy = '' }
}
# Games (Naam + Tags) in een vaste vorm: tags zonder # en in kleine letters.
function GameHerkenning-GamesUit($lijst) {
    $uit = @()
    foreach ($g in @($lijst)) {
        if (-not $g -or -not [string]$g.Naam) { continue }
        $tags = @(@($g.Tags) | ForEach-Object { ([string]$_).Trim().TrimStart('#').ToLower() } | Where-Object { $_ })
        if ($tags.Count) { $uit += [pscustomobject]@{ Naam = [string]$g.Naam; Tags = $tags } }
    }
    return $uit
}
# Zelfde regel als de Clip-poster: de game staat als hashtag in de tekst.
function GameHerkenning-UitTekst([string]$tekst, $games) {
    foreach ($g in @($games)) {
        foreach ($t in $g.Tags) { if ($tekst -match ('(?i)#' + [regex]::Escape($t) + '\b')) { return $g.Naam } }
    }
    return ''
}
# De stream (datum en tijd van de opname) uit een clipnaam, bijv. "Kliplab 2026-12-07 17-38-02 moment 04".
function GameHerkenning-Stream([string]$naam) {
    if ($naam -match '(?:Kliplab|Replay) (\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2})') { return $Matches[1] }
    return ''
}
# Tekst met de game-hashtag erbij, achter op de regel met hashtags. Woorden op die regel zonder # krijgen er
# een (de vaste hashtags stonden soms zonder # in de instellingen, zoals "gamendeouders").
function GameHerkenning-TekstMetTag([string]$tekst, [string]$tag) {
    $regels = @($tekst -split "`r?`n")
    $i = -1
    for ($j = $regels.Count - 1; $j -ge 0; $j--) { if ($regels[$j].Trim().StartsWith('#')) { $i = $j; break } }
    if ($i -lt 0) {
        $basis = $tekst.TrimEnd()
        return ($basis + "`r`n`r`n" + $tag + "`r`n")
    }
    $woorden = @($regels[$i].Trim() -split '\s+' | Where-Object { $_ } | ForEach-Object { if ($_ -match '^[A-Za-z0-9_]+$') { '#' + $_ } else { $_ } })
    $regels[$i] = (($woorden + @($tag)) -join ' ')
    return ((($regels -join "`r`n").TrimEnd()) + "`r`n")
}
function GameHerkenning-Schrijf([string]$pad, [string]$tekst) {
    $tmp = $pad + '.bezig'
    [IO.File]::WriteAllText($tmp, $tekst, (New-Object System.Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $tmp -Destination $pad -Force
}

# Game per stream (en welke streams al gevraagd zijn), in Hulp\game-per-stream.json.
function Lees-StreamGames([string]$Hulp) {
    $r = [pscustomobject]@{ Games = @{}; Gevraagd = @{} }
    $p = Join-Path $Hulp 'game-per-stream.json'
    try {
        if (Test-Path -LiteralPath $p) {
            $j = [IO.File]::ReadAllText($p) | ConvertFrom-Json
            if ($j.games) { foreach ($x in $j.games.PSObject.Properties) { $r.Games[$x.Name] = [string]$x.Value } }
            if ($j.gevraagd) { foreach ($x in $j.gevraagd.PSObject.Properties) { $r.Gevraagd[$x.Name] = [string]$x.Value } }
        }
    } catch { }
    return $r
}
function Bewaar-StreamGames([string]$Hulp, $sg) {
    New-Item -ItemType Directory -Force -Path $Hulp | Out-Null
    $j = [ordered]@{ games = [pscustomobject]$sg.Games; gevraagd = [pscustomobject]$sg.Gevraagd }
    GameHerkenning-Schrijf (Join-Path $Hulp 'game-per-stream.json') (([pscustomobject]$j) | ConvertTo-Json -Depth 4)
}
# De game van een stream ('' = nog niet bekend). Voor maak-staand: dan krijgt een nieuwe clip meteen de game.
function Kliplab-StreamGame([string]$Hulp, [string]$naam) {
    $s = GameHerkenning-Stream $naam
    if (-not $s) { return '' }
    $sg = Lees-StreamGames $Hulp
    if ($sg.Games.ContainsKey($s)) { return [string]$sg.Games[$s] }
    return ''
}

# Alle staande clips in de clipsmap (niet Gepost: die worden nooit aangepast).
function GameHerkenning-Clips([string]$Socials, $games, $gepost) {
    $uit = New-Object System.Collections.Generic.List[object]
    foreach ($f in @(Get-ChildItem -LiteralPath $Socials -Filter '* - staand.mp4' -File -ErrorAction SilentlyContinue)) {
        $stream = GameHerkenning-Stream $f.Name
        if (-not $stream) { continue }
        $base = $f.BaseName -replace '\s*-\s*staand$', ''
        $txt = Join-Path $Socials ($base + ' - tekst.txt')
        $infoPad = Join-Path $Socials ($base + ' - info.json')
        $tekst = $null; try { if (Test-Path -LiteralPath $txt) { $tekst = [IO.File]::ReadAllText($txt) } } catch { }
        $info = $null; try { if (Test-Path -LiteralPath $infoPad) { $info = [IO.File]::ReadAllText($infoPad) | ConvertFrom-Json } } catch { }
        $game = ''; if ($null -ne $tekst) { $game = GameHerkenning-UitTekst $tekst $games }
        $bron = ''; if ($info -and ($info.PSObject.Properties.Name -contains 'gamebron')) { $bron = [string]$info.gamebron }
        $key = ''
        if ($base -match '(\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}) moment (\d+)') { $key = ('{0} m{1:D2}' -f $Matches[1], [int]$Matches[2]) }
        $uit.Add([pscustomobject]@{
            Naam = $base; Stream = $stream; Txt = $txt; Tekst = $tekst; InfoPad = $infoPad; Info = $info; Game = $game
            # Telt mee om de game van de stream af te leiden: alleen een game die niet door Kliplab zelf is aangevuld.
            Eigen = [bool]($game -and -not $bron)
            Gepost = [bool]($key -and $gepost -and $gepost.ContainsKey($key))
        })
    }
    return $uit.ToArray()
}
# Welke momenten staan al op YouTube (gepost-v4.json van de Clip-poster)? Die worden niet aangepast.
function GameHerkenning-Gepost([string]$StatusPad) {
    $r = @{}
    if (-not $StatusPad) { $StatusPad = Join-Path $env:APPDATA 'Kliplab\Posten\gepost-v4.json' }
    try { $j = [IO.File]::ReadAllText($StatusPad) | ConvertFrom-Json; foreach ($p in $j.PSObject.Properties) { if ([string]$p.Value.youtube) { $r[$p.Name] = $true } } } catch { }
    return $r
}
# Zet de game bij een clip: hashtag in de tekst, game in info.json. $true = aangepast.
function GameHerkenning-Zet($c, $g, [string]$bron) {
    $nu = [IO.File]::ReadAllText($c.Txt)          # opnieuw lezen vlak voor het schrijven
    if ($bron -ne 'gekozen' -and (GameHerkenning-UitTekst $nu @($g))) { return $false }
    GameHerkenning-Schrijf $c.Txt (GameHerkenning-TekstMetTag $nu ('#' + $g.Tags[0]))
    if ($c.Info) {
        $c.Info | Add-Member -NotePropertyName game -NotePropertyValue $g.Naam -Force
        $c.Info | Add-Member -NotePropertyName gamebron -NotePropertyValue $bron -Force
        GameHerkenning-Schrijf $c.InfoPad ($c.Info | ConvertTo-Json -Depth 4)
    }
    return $true
}

# Vult de game aan bij clips zonder game, per stream. Geeft terug: Gezet, PerGame en Vragen (streams waarvan
# de game nog gekozen moet worden, met het aantal clips). $null = niets te doen.
function Kliplab-HerkenGames {
    param([string]$Socials, [string]$Hulp, [string]$ConfigPad = '', [string]$StatusPad = '', [switch]$Proef)
    $cfg = GameHerkenning-Games $ConfigPad
    $games = @($cfg.Games)
    if (-not $games.Count) { return $null }
    $clips = @(GameHerkenning-Clips $Socials $games (GameHerkenning-Gepost $StatusPad))
    $open = @($clips | Where-Object { -not $_.Game -and -not $_.Gepost -and $null -ne $_.Tekst })
    if (-not $open.Count) { return $null }
    $sg = Lees-StreamGames $Hulp
    $gezet = 0; $perGame = @{}; $vragen = @(); $nieuw = $false
    foreach ($grp in @($open | Group-Object Stream)) {
        $s = [string]$grp.Name
        $naam = ''
        if ($sg.Games.ContainsKey($s)) { $naam = [string]$sg.Games[$s] }
        else {
            # Andere clips van deze stream hebben de game al (Claude of eigen tekst)? Dan is het die game.
            $eigen = @($clips | Where-Object { $_.Stream -eq $s -and $_.Eigen } | ForEach-Object { $_.Game })
            if ($eigen.Count -ge 2) {
                $top = @($eigen | Group-Object | Sort-Object Count -Descending)[0]
                if ($top.Count / $eigen.Count -ge 0.8) { $naam = [string]$top.Name; $sg.Games[$s] = $naam; $nieuw = $true }
            }
        }
        $g = @($games | Where-Object { $_.Naam -eq $naam }) | Select-Object -First 1
        if (-not $g) { $vragen += [pscustomobject]@{ Stream = $s; Aantal = $grp.Count; Gevraagd = $sg.Gevraagd.ContainsKey($s) }; continue }
        foreach ($c in $grp.Group) {
            if ($Proef) { $gezet++ } else { try { if (GameHerkenning-Zet $c $g 'stream') { $gezet++ } else { continue } } catch { continue } }
            if (-not $perGame.ContainsKey($g.Naam)) { $perGame[$g.Naam] = 0 }
            $perGame[$g.Naam]++
        }
    }
    if ($nieuw -and -not $Proef) { try { Bewaar-StreamGames $Hulp $sg } catch { } }
    return [pscustomobject]@{ Gezet = $gezet; PerGame = $perGame; Vragen = $vragen; Ntfy = $cfg.Ntfy }
}

# Jij kiest de game: voor een stream (alle clips zonder game) of voor alleen een clip. Geeft het aantal aangepaste clips.
# Een clip die al een game in de tekst heeft, wordt niet veranderd.
function Kliplab-ZetGame {
    param([string]$Socials, [string]$Hulp, $Games, [string]$Game, [string]$Stream = '', [string]$Clip = '', [string]$StatusPad = '')
    $games = @(GameHerkenning-GamesUit $Games)
    $g = @($games | Where-Object { $_.Naam -eq $Game }) | Select-Object -First 1
    if (-not $g) { throw ('Onbekende game: ' + $Game) }
    $clips = @(GameHerkenning-Clips $Socials $games (GameHerkenning-Gepost $StatusPad) | Where-Object { -not $_.Gepost -and $null -ne $_.Tekst })
    $n = 0
    if ($Stream) {
        $sg = Lees-StreamGames $Hulp
        $sg.Games[$Stream] = $g.Naam
        Bewaar-StreamGames $Hulp $sg
        foreach ($c in @($clips | Where-Object { $_.Stream -eq $Stream -and -not $_.Game })) { if (GameHerkenning-Zet $c $g 'gekozen') { $n++ } }
    } elseif ($Clip) {
        foreach ($c in @($clips | Where-Object { $_.Naam -eq $Clip -and -not $_.Game })) { if (GameHerkenning-Zet $c $g 'gekozen') { $n++ } }
    }
    return $n
}
