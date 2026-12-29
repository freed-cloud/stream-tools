# Kliplab Live-check: hoe staat je kanaal er op Twitch voor? Kijkt voor je live gaat naar je titel, je categorie en
# de labels voor gevoelige inhoud. Alleen openbare gegevens, via de Kliplab-server (die vraagt het aan Twitch).
# Werkt zonder Claude en verandert niets op Twitch.

# Labels waarmee Twitch je niet op de voorpagina zet en nieuwe kijkers eerst een waarschuwing toont.
# Bron: help.twitch.tv, Content Classification Labels. De andere labels (game voor volwassenen, grof taalgebruik,
# politiek) doen dat niet; daar zegt de Live-check niets over.
$script:TwitchZwareLabels = [ordered]@{
    DrugsIntoxication = 'drugs, alcohol of tabak'
    ViolentGraphic    = 'geweld'
    SexualThemes      = 'seksuele inhoud'
    Gambling          = 'gokken'
}

function TwitchKanaal-Naam([string]$kanaal) { return (($kanaal.Trim() -replace '^.*twitch\.tv/', '').TrimStart('@', '#') -replace '[^A-Za-z0-9_]', '').ToLower() }

# Vraagt de Kliplab-server hoe het kanaal ervoor staat. $null = niet gelukt (geen internet, oude server, Twitch hapert).
function Haal-TwitchKanaal([string]$Server, [string]$Kanaal) {
    $k = TwitchKanaal-Naam $Kanaal
    if (-not $k -or -not $Server) { return $null }
    try { $r = Invoke-RestMethod -TimeoutSec 10 -Uri ($Server.TrimEnd('/') + '/twitch/kanaal?login=' + $k) } catch { return $null }
    if (-not $r -or ($r.PSObject.Properties.Name -notcontains 'gevonden')) { return $null }
    return $r
}

# Titels vergelijken zonder op hoofdletters, spaties, leestekens of emoji te letten.
function TwitchKanaal-Titelkern([string]$t) { return (($t.ToLowerInvariant() -replace '[^\p{L}\p{N}]+', ' ').Trim()) }

function TwitchKanaal-ZwareLabels($Info) { return @($script:TwitchZwareLabels.Keys | Where-Object { @($Info.labels) -contains $_ }) }

# Het oordeel: regels (Level OK/WARN/INFO, Name, Detail) voor de Live-check. $LabelsGezien: labels waar je al eens een
# waarschuwing voor kreeg; die worden daarna een gewone mededeling, want ze kunnen kloppen. $Live: je bent al live, dan is
# de nieuwste uitzending in de lijst de stream van nu.
function Beoordeel-TwitchKanaal($Info, [string[]]$LabelsGezien = @(), [bool]$Live = $false) {
    if (-not $Info) { return }
    if (-not $Info.gevonden) {
        return [pscustomobject]@{ Level = 'INFO'; Name = 'Twitch-kanaal niet gevonden'; Detail = 'Klopt je kanaalnaam in Kliplab? Nu kan de Live-check je titel en labels niet nakijken.' }
    }
    $titel = ([string]$Info.titel).Trim()
    $kern = TwitchKanaal-Titelkern $titel
    $vorige = @($Info.vorige | Where-Object { $null -ne $_ })
    if ($Live) { $vorige = @($vorige | Select-Object -Skip 1) }
    $gelijk = 0
    foreach ($v in $vorige) { if ($kern -and (TwitchKanaal-Titelkern ([string]$v)) -eq $kern) { $gelijk++ } else { break } }
    if (-not $titel) {
        [pscustomobject]@{ Level = 'WARN'; Name = 'Twitch: geen titel'; Detail = 'Je stream heeft geen titel. Vul er een in op Twitch: Creator Dashboard > Stream Manager > Edit Stream Info.' }
    } elseif ($gelijk -ge 2) {
        [pscustomobject]@{ Level = 'WARN'; Name = 'Twitch: steeds dezelfde titel'; Detail = ('"{0}" stond ook boven je vorige {1} streams. Zeg in de titel wat er vandaag gebeurt.' -f $titel, $gelijk) }
    } else {
        [pscustomobject]@{ Level = 'OK'; Name = 'Twitch-titel'; Detail = $titel }
    }
    $game = ([string]$Info.game).Trim()
    if (-not $game) { [pscustomobject]@{ Level = 'WARN'; Name = 'Twitch: geen categorie'; Detail = 'Kies je game op Twitch, anders vinden kijkers je stream niet bij die game.' } }
    else { [pscustomobject]@{ Level = 'INFO'; Name = 'Twitch-categorie'; Detail = ($game + '. Speel je iets anders, pas het dan aan op Twitch.') } }

    $zwaar = @(TwitchKanaal-ZwareLabels $Info)
    if ($zwaar.Count) {
        $namen = (@($zwaar | ForEach-Object { $script:TwitchZwareLabels[$_] }) -join ' en ')
        $nieuw = @($zwaar | Where-Object { @($LabelsGezien) -notcontains $_ })
        [pscustomobject]@{
            Level = $(if ($nieuw.Count) { 'WARN' } else { 'INFO' }); Name = 'Twitch-label: ' + $namen
            Detail = 'Nieuwe kijkers zien eerst een waarschuwing en Twitch zet je niet op de voorpagina. Klopt het label niet, zet het dan uit bij Edit Stream Info. Klopt het wel, laat het dan staan.'
        }
    }
}
