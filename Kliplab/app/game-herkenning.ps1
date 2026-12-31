# Kliplab - game van een clip bepalen, per stream (draait in de clip-hulp, en via Clips > Aanpassen).
# De Clip-poster herkent de game aan de hashtag in "- tekst.txt" (#gta6, #armareforger ...). Zonder Claude-sleutel
# of handmatige titel zet maak-staand daar geen game in, en dan blijft de clip bij Overgeslagen staan
# ("game onbekend"). Een stream is (bijna altijd) een game. Daarom onthoudt Kliplab de game per stream
# (Hulp\game-per-stream.json) en vult hij die aan bij alle clips van die stream die nog geen game hebben:
#  - vanzelf, als andere clips van dezelfde stream de game al hebben (via Claude of een eigen tekst);
#  - of als jij hem een keer kiest (Clips > Aanpassen > Game kiezen). Kliplab vraagt dat met een telefoonmelding.
# Er wordt niets verwijderd; een tekst wordt alleen aangevuld. Geposte clips blijven zoals ze zijn.
#  - of uit de Twitch-categorie die tijdens het opnemen live stond (via de Kliplab-server, zie Kliplab-VolgTwitch).
# (Herkennen aan het beeld is getest op de echte clips en zat te vaak fout. Daarom niet.)

# Games met hun hashtags uit de instellingen van de Clip-poster (hoofdkanaal). $Pad = alleen voor testen.
function GameHerkenning-Games([string]$Pad = '') {
    $paden = @()
    if ($Pad) { $paden = @($Pad) } else {
        if (-not $env:APPDATA) { return [pscustomobject]@{ Games = @(); Ntfy = ''; Verplicht = $false } }
        $paden = @((Join-Path $env:APPDATA 'Kliplab\Posten\config.json'), (Join-Path $env:APPDATA 'ClipPoster\config.json'))
    }
    foreach ($p in $paden) {
        if (-not (Test-Path -LiteralPath $p)) { continue }
        try { $c = [IO.File]::ReadAllText($p) | ConvertFrom-Json } catch { continue }
        return [pscustomobject]@{ Games = @(GameHerkenning-GamesUit $c.Games); Ntfy = [string]$c.NtfyTopic; Verplicht = [bool]$c.GameVerplicht }
    }
    return [pscustomobject]@{ Games = @(); Ntfy = ''; Verplicht = $false }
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
    $r = [pscustomobject]@{ Games = @{}; Gevraagd = @{}; Gekozen = @{} }     # Gekozen = door jou, gaat voor alles
    $p = Join-Path $Hulp 'game-per-stream.json'
    try {
        if (Test-Path -LiteralPath $p) {
            $j = [IO.File]::ReadAllText($p) | ConvertFrom-Json
            if ($j.games) { foreach ($x in $j.games.PSObject.Properties) { $r.Games[$x.Name] = [string]$x.Value } }
            if ($j.gevraagd) { foreach ($x in $j.gevraagd.PSObject.Properties) { $r.Gevraagd[$x.Name] = [string]$x.Value } }
            if ($j.gekozen) { foreach ($x in $j.gekozen.PSObject.Properties) { $r.Gekozen[$x.Name] = [string]$x.Value } }
        }
    } catch { }
    return $r
}
function Bewaar-StreamGames([string]$Hulp, $sg) {
    New-Item -ItemType Directory -Force -Path $Hulp | Out-Null
    $j = [ordered]@{ games = [pscustomobject]$sg.Games; gevraagd = [pscustomobject]$sg.Gevraagd; gekozen = [pscustomobject]$sg.Gekozen }
    GameHerkenning-Schrijf (Join-Path $Hulp 'game-per-stream.json') (([pscustomobject]$j) | ConvertTo-Json -Depth 4)
}
# De game van een stream ('' = nog niet bekend). Voor maak-staand: dan krijgt een nieuwe clip meteen de game.
# De game van een clip ('' = nog niet bekend). Voor maak-staand: dan krijgt een nieuwe clip meteen de game.
# Koos jij de game voor de hele stream, dan die. Anders de Twitch-categorie op het moment van de clip, en anders de
# game die van de andere clips is afgeleid.
function Kliplab-StreamGame([string]$Hulp, [string]$naam, $Games = $null) {
    $s = GameHerkenning-Stream $naam
    if ($s) { $sg = Lees-StreamGames $Hulp; if ($sg.Gekozen.ContainsKey($s)) { return [string]$sg.Gekozen[$s] } }
    # De Twitch-game is een extra: lukt die niet (geen instellingen, onleesbaar bestand), dan gewoon de game van de stream.
    try {
        if ($null -eq $Games) { $Games = @((GameHerkenning-Games).Games) }
        $t = Kliplab-TwitchGame $Hulp $naam $Games
        if ($t) { return $t }
    } catch { }
    if (-not $s) { return '' }
    if ($sg.Games.ContainsKey($s)) { return [string]$sg.Games[$s] }
    return ''
}

# ---------- Twitch-categorie ----------
# Tijdens het opnemen vraagt de clip-hulp elke 5 minuten aan de Kliplab-server welke game er op Twitch gestreamd
# wordt, en schrijft dat in Hulp\twitch-games.txt ("yyyy-MM-dd HH:mm:ss;Grand Theft Auto VI"). Een clip krijgt
# de game die op dat moment op Twitch stond (dus ook goed als je halverwege de stream van game wisselt).
function GameHerkenning-ZonderAccenten([string]$t) { return ($t.Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', '') }
function GameHerkenning-Normaal([string]$t) { return (((GameHerkenning-ZonderAccenten $t).ToLower() -replace '[^a-z0-9]+', ' ').Trim()) }
# Twitch-naam naar een ingestelde game: op naam, hashtag of beginletters ("Grand Theft Auto VI" -> gtavi).
function GameHerkenning-TwitchNaarGame([string]$tw, $games) {
    $n = GameHerkenning-Normaal $tw
    if (-not $n) { return '' }
    $woorden = @($n -split ' ' | Where-Object { $_ })
    $plat = ($woorden -join '')
    # Beginletters, maar getallen en Romeinse cijfers heel ("grand theft auto vi" -> "gtavi", "fifa 25" -> "f25").
    $letters = (@($woorden | ForEach-Object { if ($_ -match '^(\d+|[ivx]+)$' -and $_ -ne 'i') { $_ } else { $_.Substring(0, 1) } }) -join '')
    foreach ($g in @($games)) {
        $kand = @((GameHerkenning-Normaal $g.Naam) -replace ' ', '') + @($g.Tags | ForEach-Object { (GameHerkenning-Normaal $_) -replace ' ', '' })
        foreach ($k in $kand) { if ($k -and ($k -eq $plat -or ($k.Length -ge 4 -and $k -eq $letters))) { return [string]$g.Naam } }
    }
    return ''
}
# Twitch-categorieen die geen game zijn: die stelt Kliplab niet voor als nieuwe game.
$GameHerkenningGeenGame = @('just chatting', 'irl', 'music', 'art', 'asmr', 'sports', 'politics', 'talk shows podcasts', 'special events',
    'games demos', 'food drink', 'travel outdoors', 'fitness health', 'makers crafting', 'beauty body art', 'science technology',
    'software and game development', 'i m only sleeping', 'always on', 'animals aquariums and zoos', 'pools hot tubs and beaches')
# Een nieuwe game voor de lijst in de instellingen: de naam en de hashtag die daarbij hoort. $null = geen bruikbare naam.
# Een dubbele punt of komma kan niet in de naam: de instellingen gebruiken die om de naam en de hashtags te scheiden.
function GameHerkenning-NieuweGame([string]$naam) {
    $n = ((GameHerkenning-ZonderAccenten $naam) -replace '[:,;#\r\n]+', ' ' -replace '\s+', ' ').Trim()
    $tag = ($n -replace '[^A-Za-z0-9]', '').ToLower()
    if ($tag -notmatch '[a-z]') { return $null }        # alleen cijfers werkt niet als hashtag
    return [pscustomobject]@{ Naam = $n; Tags = @($tag) }
}
# Wanneer is deze clip opgenomen? Stream-start + begin van het moment (uit de kniplijst), of de tijd van een F9-clip.
function GameHerkenning-ClipTijd([string]$Hulp, [string]$naam) {
    if ($naam -notmatch '(?:Kliplab|Replay) (\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2})(?: moment (\d+))?') { return $null }
    $s = $Matches[1]; $nr = $Matches[2]
    $t = [datetime]::ParseExact($s, 'yyyy-MM-dd HH-mm-ss', [Globalization.CultureInfo]::InvariantCulture)
    if (-not $nr) { return $t }
    $knippen = Join-Path (Split-Path -Parent $Hulp) 'Knippen'
    foreach ($l in @((Join-Path $knippen ($s + '.gedaan.txt')), (Join-Path $knippen ($s + '.txt')), (Join-Path (Join-Path $Hulp 'Spraak') 'momenten.txt'))) {
        if (-not (Test-Path -LiteralPath $l)) { continue }
        foreach ($r in [IO.File]::ReadAllLines($l)) {
            $d = $r.Split(';')
            if ($d.Count -ge 3 -and $d[2] -match ([regex]::Escape($s) + ' moment ' + ('{0:D2}' -f [int]$nr) + '\.mp4$')) {
                $sec = 0.0
                if ([double]::TryParse($d[0].Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$sec)) { return $t.AddSeconds($sec) }
            }
        }
    }
    return $t.AddMinutes(30)    # moment onbekend: ergens in de stream
}
function Lees-TwitchGames([string]$Hulp) {
    $uit = @()
    $p = Join-Path $Hulp 'twitch-games.txt'
    if (-not (Test-Path -LiteralPath $p)) { return $uit }
    foreach ($r in [IO.File]::ReadAllLines($p)) {
        $d = $r.Split(';', 2)
        if ($d.Count -lt 2 -or -not $d[1].Trim()) { continue }
        $t = [datetime]::MinValue
        if ([datetime]::TryParseExact($d[0], 'yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$t)) {
            $uit += [pscustomobject]@{ Tijd = $t; Game = $d[1].Trim() }
        }
    }
    return $uit
}
# De Twitch-categorie op het moment van de clip, als ingestelde game ('' = onbekend, of niet ingesteld).
function Kliplab-TwitchGame([string]$Hulp, [string]$naam, $games) { return (GameHerkenning-TwitchNaarGame (Kliplab-TwitchNaam $Hulp $naam) $games) }
# Dezelfde categorie zoals Twitch hem noemt (dichtstbijzijnde meting, hooguit 15 minuten ernaast), ook als die game niet is ingesteld.
function Kliplab-TwitchNaam([string]$Hulp, [string]$naam) {
    $t = GameHerkenning-ClipTijd $Hulp $naam
    if ($null -eq $t) { return '' }
    $beste = $null; $afstand = [double]::MaxValue
    foreach ($m in @(Lees-TwitchGames $Hulp)) {
        $a = [math]::Abs(($m.Tijd - $t).TotalMinutes)
        if ($a -lt $afstand) { $afstand = $a; $beste = $m }
    }
    if ($beste -and $afstand -le 15) { return [string]$beste.Game }
    # Geen meting vlak bij de clip (de clip-hulp was even bezig), maar wel tijdens dezelfde stream en steeds
    # dezelfde game? Dan die.
    $s = GameHerkenning-Stream $naam
    if (-not $s) { return '' }
    $start = [datetime]::ParseExact($s, 'yyyy-MM-dd HH-mm-ss', [Globalization.CultureInfo]::InvariantCulture)
    $tijdens = @(Lees-TwitchGames $Hulp | Where-Object { $_.Tijd -ge $start -and $_.Tijd -le $start.AddHours(8) } | ForEach-Object { $_.Game } | Sort-Object -Unique)
    if ($tijdens.Count -eq 1) { return [string]$tijdens[0] }
    return ''
}
# Speelde je volgens Twitch een game die nog niet is ingesteld? Dan die naam (de vaakste bij deze clips), anders ''.
function Kliplab-TwitchOnbekend([string]$Hulp, [string[]]$namen, $games) {
    $al = @($namen | ForEach-Object { Kliplab-TwitchNaam $Hulp $_ } | Where-Object { $_ -and $GameHerkenningGeenGame -notcontains (GameHerkenning-Normaal $_) -and
        -not (GameHerkenning-TwitchNaarGame $_ $games) -and (GameHerkenning-NieuweGame $_) })
    if (-not $al.Count) { return '' }
    return [string]@($al | Group-Object | Sort-Object Count -Descending)[0].Name
}
# De vraag aan de streamer (melding op de telefoon en in de clip-hulp). $verplicht: clips zonder game worden niet gepost.
function GameHerkenning-Vraag($v, [string]$wanneer, [bool]$verplicht) {
    $gevolg = $(if ($verplicht) { [string]$v.Aantal + ' clip(s) wachten daarop en worden tot dan niet gepost.' } else { [string]$v.Aantal + ' clip(s) gaan tot dan zonder de naam en hashtag van de game online.' })
    $pad = $(if ($verplicht) { 'Clips > lijst Overgeslagen > kies een clip > Aanpassen > Game kiezen' } else { 'Clips > kies een clip van die stream > Aanpassen > Game kiezen' })
    if ($v.Twitch) { return ('Volgens Twitch speelde je ' + $v.Twitch + ' in de stream van ' + $wanneer + '. Die game staat nog niet in Kliplab. ' + $gevolg + ' Voeg hem toe in Kliplab: ' + $pad + ' > ' + $v.Twitch + ' toevoegen.') }
    return ('Welke game speelde je in de stream van ' + $wanneer + '? ' + $gevolg + ' Kies het in Kliplab: ' + $pad + '. Staat hij er niet bij, kies dan Andere game.')
}
# Vraagt de Kliplab-server welke game er nu op Twitch gestreamd wordt en bewaart dat. Geeft de Twitch-naam
# terug ('' = niet live), of $null als het niet lukte (geen internet, Twitch nog niet ingesteld op de server).
function Kliplab-VolgTwitch([string]$Hulp, [string]$Server, [string]$Kanaal) {
    $k = ($Kanaal.Trim().TrimStart('@', '#') -replace '[^A-Za-z0-9_]', '').ToLower()
    if (-not $k -or -not $Server) { return $null }
    try { $r = Invoke-RestMethod -TimeoutSec 15 -Uri ($Server.TrimEnd('/') + '/twitch/game?login=' + $k) } catch { return $null }
    if (-not $r -or -not $r.live -or -not [string]$r.game) { return '' }
    New-Item -ItemType Directory -Force -Path $Hulp | Out-Null
    Add-Content -LiteralPath (Join-Path $Hulp 'twitch-games.txt') -Value ((Get-Date).ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture) + ';' + [string]$r.game) -Encoding UTF8
    return [string]$r.game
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
            Eigen = [bool]($game -and -not $bron); Bron = $bron
            Gepost = [bool]($key -and $gepost -and $gepost.ContainsKey($key))
        })
    }
    return $uit.ToArray()
}
# Welke momenten staan al op YouTube (gepost-v4.json van de Clip-poster)? Die worden niet aangepast.
function GameHerkenning-Gepost([string]$StatusPad) {
    $r = @{}
    if (-not $StatusPad -and $env:APPDATA) { $StatusPad = Join-Path $env:APPDATA 'Kliplab\Posten\gepost-v4.json' }
    try { $j = [IO.File]::ReadAllText($StatusPad) | ConvertFrom-Json; foreach ($p in $j.PSObject.Properties) { if ([string]$p.Value.youtube) { $r[$p.Name] = $true } } } catch { }
    return $r
}
# Zet de game bij een clip: hashtag in de tekst, game in info.json. $true = aangepast.
# $weg: games waarvan de hashtag eruit gaat (jij koos een andere game dan er stond).
function GameHerkenning-Zet($c, $g, [string]$bron, $weg = @()) {
    $nu = [IO.File]::ReadAllText($c.Txt)          # opnieuw lezen vlak voor het schrijven
    if ($bron -ne 'gekozen' -and -not @($weg).Count -and (GameHerkenning-UitTekst $nu @($g))) { return $false }
    foreach ($t in @($weg | Where-Object { $_ -and $_.Naam -ne $g.Naam } | ForEach-Object { $_.Tags } | Where-Object { $g.Tags -notcontains $_ })) { $nu = $nu -replace ('(?i)[ \t]*#' + [regex]::Escape($t) + '\b'), '' }
    if (-not (GameHerkenning-UitTekst $nu @($g))) { $nu = GameHerkenning-TekstMetTag $nu ('#' + $g.Tags[0]) }
    GameHerkenning-Schrijf $c.Txt $nu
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
    # Eerst per clip de Twitch-categorie op het moment van de clip.
    $rest = @()
    foreach ($c in $open) {
        $tg = $(if ($sg.Gekozen.ContainsKey($c.Stream)) { '' } else { Kliplab-TwitchGame $Hulp $c.Naam $games })     # jouw keuze gaat voor
        $g = @($games | Where-Object { $_.Naam -eq $tg }) | Select-Object -First 1
        if (-not $g) { $rest += $c; continue }
        if ($Proef) { $gezet++ } else { try { if (GameHerkenning-Zet $c $g 'twitch') { $gezet++ } else { continue } } catch { continue } }
        if (-not $perGame.ContainsKey($g.Naam)) { $perGame[$g.Naam] = 0 }
        $perGame[$g.Naam]++
    }
    foreach ($grp in @($rest | Group-Object Stream)) {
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
        if (-not $g) { $vragen += [pscustomobject]@{ Stream = $s; Aantal = $grp.Count; Gevraagd = $sg.Gevraagd.ContainsKey($s)
                Twitch = (Kliplab-TwitchOnbekend $Hulp @($grp.Group | ForEach-Object { $_.Naam }) $games) }; continue }
        foreach ($c in $grp.Group) {
            if ($Proef) { $gezet++ } else { try { if (GameHerkenning-Zet $c $g 'stream') { $gezet++ } else { continue } } catch { continue } }
            if (-not $perGame.ContainsKey($g.Naam)) { $perGame[$g.Naam] = 0 }
            $perGame[$g.Naam]++
        }
    }
    if ($nieuw -and -not $Proef) { try { Bewaar-StreamGames $Hulp $sg } catch { } }
    return [pscustomobject]@{ Gezet = $gezet; PerGame = $perGame; Vragen = $vragen; Ntfy = $cfg.Ntfy; Verplicht = $cfg.Verplicht }
}

# Jij kiest de game: voor een stream (alle clips zonder game) of voor alleen een clip. Geeft het aantal aangepaste clips.
# Heeft een clip al een andere game, dan wordt die vervangen: altijd bij de clip die je koos ($Clip), en bij de rest van
# de stream alleen als Kliplab de game zelf had ingevuld (Twitch stond bijvoorbeeld nog op je vorige game).
# Een clip waarvoor je los een game koos (bron 'gekozen') blijft dan zoals hij is.
function Kliplab-ZetGame {
    param([string]$Socials, [string]$Hulp, $Games, [string]$Game, [string]$Stream = '', [string]$Clip = '', [string]$StatusPad = '')
    $games = @(GameHerkenning-GamesUit $Games)
    $g = @($games | Where-Object { $_.Naam -eq $Game }) | Select-Object -First 1
    if (-not $g) { throw ('Onbekende game: ' + $Game) }
    $clips = @(GameHerkenning-Clips $Socials $games (GameHerkenning-Gepost $StatusPad) | Where-Object { -not $_.Gepost -and $null -ne $_.Tekst })
    $n = 0
    if ($Stream) {
        $sg = Lees-StreamGames $Hulp
        $sg.Games[$Stream] = $g.Naam; $sg.Gekozen[$Stream] = $g.Naam
        Bewaar-StreamGames $Hulp $sg
    }
    foreach ($c in $clips) {
        $deze = ($Clip -and $c.Naam -eq $Clip); $mee = ($Stream -and $c.Stream -eq $Stream)
        if (-not $deze -and -not ($mee -and (-not $c.Game -or ($c.Bron -and $c.Bron -ne 'gekozen')))) { continue }
        if ($c.Game -eq $g.Naam) { continue }
        if (GameHerkenning-Zet $c $g $(if ($Stream) { 'stream' } else { 'gekozen' }) $games) { $n++ }
    }
    return $n
}
