# Kliplab - game van een clip vanzelf bepalen (draait in de clip-hulp).
# De Clip-poster herkent de game aan de hashtag in "- tekst.txt" (#gta6, #armareforger ...). Zonder Claude-sleutel
# of handmatige titel zet maak-staand daar geen game in, en dan blijft de clip bij Overgeslagen staan
# ("game onbekend"). Deze stap kijkt naar het beeld (game_herkennen.py) en zet bij een zekere herkenning
# de game-hashtag in de tekst en de game in "- info.json". Bij twijfel verandert er niets.
# Er wordt niets verwijderd; een tekst wordt alleen aangevuld.

# Games met hun hashtags uit de instellingen van de Clip-poster (hoofdkanaal). $Pad = alleen voor testen.
function GameHerkenning-Games([string]$Pad = '') {
    $paden = @()
    if ($Pad) { $paden = @($Pad) } else {
        $paden = @((Join-Path $env:APPDATA 'Kliplab\Posten\config.json'), (Join-Path $env:APPDATA 'ClipPoster\config.json'))
    }
    foreach ($p in $paden) {
        if (-not (Test-Path -LiteralPath $p)) { continue }
        try { $c = [IO.File]::ReadAllText($p) | ConvertFrom-Json } catch { continue }
        $uit = @()
        foreach ($g in @($c.Games)) {
            if (-not $g -or -not [string]$g.Naam) { continue }
            $tags = @(@($g.Tags) | ForEach-Object { ([string]$_).Trim().TrimStart('#').ToLower() } | Where-Object { $_ })
            if ($tags.Count) { $uit += [pscustomobject]@{ Naam = [string]$g.Naam; Tags = $tags } }
        }
        return $uit
    }
    return @()
}
# Zelfde regel als de Clip-poster: de game staat als hashtag in de tekst.
function GameHerkenning-UitTekst([string]$tekst, $games) {
    foreach ($g in @($games)) {
        foreach ($t in $g.Tags) { if ($tekst -match ('(?i)#' + [regex]::Escape($t) + '\b')) { return $g.Naam } }
    }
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

# Alle staande clips met wat er van bekend is. Gepost telt mee als voorbeeld, maar wordt nooit aangepast.
function GameHerkenning-Clips([string]$Socials, $games) {
    $uit = New-Object System.Collections.Generic.List[object]
    foreach ($map in @($Socials, (Join-Path $Socials 'Gepost'))) {
        $gepost = ($map -ne $Socials)
        foreach ($f in @(Get-ChildItem -LiteralPath $map -Filter '* - staand.mp4' -File -ErrorAction SilentlyContinue)) {
            if ($f.Name -notmatch '^(?:Kliplab|Replay) (\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2})') { continue }
            $groep = $Matches[1]
            $base = $f.BaseName -replace '\s*-\s*staand$', ''
            $txt = Join-Path $map ($base + ' - tekst.txt')
            $infoPad = Join-Path $map ($base + ' - info.json')
            $tekst = $null; try { if (Test-Path -LiteralPath $txt) { $tekst = [IO.File]::ReadAllText($txt) } } catch { }
            $info = $null; try { if (Test-Path -LiteralPath $infoPad) { $info = [IO.File]::ReadAllText($infoPad) | ConvertFrom-Json } } catch { }
            $game = ''; if ($null -ne $tekst) { $game = GameHerkenning-UitTekst $tekst $games }
            # Zelf herkend telt niet als voorbeeld: dan zou een vergissing zichzelf versterken.
            $bron = ''; if ($info -and ($info.PSObject.Properties.Name -contains 'gamebron')) { $bron = [string]$info.gamebron }
            $uit.Add([pscustomobject]@{
                Id = $f.FullName; Pad = $f.FullName; Groep = $groep; Gepost = $gepost; Txt = $txt; Tekst = $tekst
                InfoPad = $infoPad; Info = $info; Game = $game; Voorbeeld = [bool]($game -and -not $bron)
            })
        }
    }
    return $uit.ToArray()
}

# Herkent de game van clips zonder game en vult tekst en info aan. Geeft een korte samenvatting terug.
# -Test: niets aanpassen, alleen meten hoe goed de bekende clips herkend worden (uitvoer in $Hulp).
function Kliplab-HerkenGames {
    param([string]$Socials, [string]$Hulp, [string]$Python, [string]$Ffmpeg, [string]$Script,
          [string]$ConfigPad = '', [switch]$Test, [switch]$Proef, [switch]$Altijd)
    $games = @(GameHerkenning-Games $ConfigPad)
    if (-not $games.Count -or -not $Python -or -not (Test-Path -LiteralPath $Script)) { return $null }
    $clips = @(GameHerkenning-Clips $Socials $games)
    $staatPad = Join-Path $Hulp 'game-herkenning.json'
    $staat = @{}
    try { if (Test-Path -LiteralPath $staatPad) { $s = [IO.File]::ReadAllText($staatPad) | ConvertFrom-Json; foreach ($p in $s.PSObject.Properties) { $staat[$p.Name] = $p.Value } } } catch { }
    $voorbeelden = @($clips | Where-Object { $_.Voorbeeld }).Count
    # Onbekend: nog niet gepost, geen game in de tekst. Een eerdere twijfel pas opnieuw als er 10 voorbeelden bij zijn.
    $onbekend = @($clips | Where-Object {
        -not $_.Gepost -and -not $_.Game -and $null -ne $_.Tekst -and
        ($Altijd -or -not $staat.ContainsKey($_.Id) -or [int]$staat[$_.Id].voorbeelden + 10 -le $voorbeelden) })
    if (-not $Test -and -not $onbekend.Count) { return $null }

    $opdracht = [ordered]@{ ffmpeg = $Ffmpeg; cache = (Join-Path $Hulp 'game-kenmerken.json'); clips = @() }
    foreach ($c in $clips) {
        if ($c.Voorbeeld) { $opdracht.clips += [ordered]@{ id = $c.Id; pad = $c.Pad; game = $c.Game; groep = $c.Groep } }
    }
    foreach ($c in $onbekend) { $opdracht.clips += [ordered]@{ id = $c.Id; pad = $c.Pad; game = ''; groep = $c.Groep } }
    $opPad = Join-Path $Hulp 'game-herkenning-opdracht.json'
    $uitPad = Join-Path $Hulp $(if ($Test) { 'game-herkenning-test.json' } else { 'game-herkenning-uitvoer.json' })
    [IO.File]::WriteAllText($opPad, (([pscustomobject]$opdracht) | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))
    Remove-Item -LiteralPath $uitPad -ErrorAction SilentlyContinue
    $arg = '-E -P "' + $Script + '" "' + $opPad + '" "' + $uitPad + '"'
    if ($Test) { $arg += ' --test' }
    $verborgen = @{}; if (-not $IsLinux -and -not $IsMacOS) { $verborgen.WindowStyle = 'Hidden' }   # (Linux/Mac: alleen voor de tests)
    $p = Start-Process -FilePath $Python -ArgumentList $arg -Wait -PassThru @verborgen
    $r = $null; try { $r = [IO.File]::ReadAllText($uitPad) | ConvertFrom-Json } catch { }
    if ($p.ExitCode -ne 0 -or -not $r) { return [pscustomobject]@{ Fout = 'game herkennen is mislukt'; Gezet = 0; Twijfel = $onbekend.Count; PerGame = @{} } }
    if ($Test) { return $r }
    if ($r.fout) { return [pscustomobject]@{ Fout = [string]$r.fout; Gezet = 0; Twijfel = $onbekend.Count; PerGame = @{} } }

    $gezet = 0; $twijfel = 0; $perGame = @{}
    foreach ($c in $onbekend) {
        $o = $r.clips.($c.Id)
        $zeker = 0.0; if ($o) { $zeker = [double]$o.zeker }
        $game = $(if ($o) { [string]$o.game } else { '' })
        $staat[$c.Id] = [ordered]@{ game = $game; zeker = $zeker; bron = $(if ($o) { [string]$o.bron } else { '' }); reden = $(if ($o) { [string]$o.reden } else { '' }); voorbeelden = $voorbeelden; datum = (Get-Date).ToString('yyyy-MM-dd HH:mm') }
        if (-not $game -or $zeker -lt 0.75) { $twijfel++; continue }
        $g = @($games | Where-Object { $_.Naam -eq $game }) | Select-Object -First 1
        if (-not $g) { $twijfel++; continue }
        if (-not $Proef) {
            try {
                # Tekst opnieuw lezen vlak voor het schrijven (kan intussen veranderd zijn).
                $nu = [IO.File]::ReadAllText($c.Txt)
                if (GameHerkenning-UitTekst $nu $games) { continue }
                GameHerkenning-Schrijf $c.Txt (GameHerkenning-TekstMetTag $nu ('#' + $g.Tags[0]))
                if ($c.Info) {
                    $c.Info | Add-Member -NotePropertyName game -NotePropertyValue $game -Force
                    $c.Info | Add-Member -NotePropertyName gamebron -NotePropertyValue ([string]$o.bron) -Force
                    $c.Info | Add-Member -NotePropertyName gamezeker -NotePropertyValue $zeker -Force
                    GameHerkenning-Schrijf $c.InfoPad ($c.Info | ConvertTo-Json -Depth 4)
                }
            } catch { $twijfel++; continue }
        }
        $gezet++
        if (-not $perGame.ContainsKey($game)) { $perGame[$game] = 0 }
        $perGame[$game]++
    }
    if (-not $Proef) { try { GameHerkenning-Schrijf $staatPad (([pscustomobject]$staat) | ConvertTo-Json -Depth 4) } catch { } }
    return [pscustomobject]@{ Fout = ''; Gezet = $gezet; Twijfel = $twijfel; PerGame = $perGame }
}
