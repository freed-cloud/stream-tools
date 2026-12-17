# Kliplab - Twitch-clips maken van elk moment.
# Twitch laat apps geen eigen video's uploaden (dat kon tot 2022). Wel kan een app een Twitch-clip maken uit je
# opgeslagen uitzending (VOD): "Create Clip From VOD" (https://dev.twitch.tv/docs/api/reference/clips), 5 tot 60
# seconden, met een titel. Kliplab weet van elke clip wanneer het moment gebeurde, zoekt de uitzending van dat
# moment en maakt daar een Twitch-clip van, met dezelfde titel als op YouTube.
# Dit bestand heeft alleen rekenwerk (tijden, welke uitzending, titel); het inloggen en de aanroepen naar Twitch
# staan in ClipPoster.ps1. Werkt zonder Claude.

$TwitchMinSec = 5.0
$TwitchMaxSec = 60.0

# "2026-12-13 20-01-02" (naam van een OBS-opname of -replay, Nederlandse tijd op de pc) -> UTC. $null = geen tijd.
function Twitch-TijdUitNaam([string]$s) {
    if ($s -notmatch '(\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2})') { return $null }
    $d = [datetime]::MinValue
    if (-not [datetime]::TryParseExact($Matches[1], 'yyyy-MM-dd HH-mm-ss', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeLocal, [ref]$d)) { return $null }
    return $d.ToUniversalTime()
}

# Tijd uit info.json of van Twitch ("2026-12-13T19:05:00Z") -> UTC. $null = onleesbaar.
function Twitch-IsoTijd($s) {
    if ($s -is [datetime]) { return $s.ToUniversalTime() }
    $d = [datetime]::MinValue
    if ([datetime]::TryParse([string]$s, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal, [ref]$d)) { return [datetime]::SpecifyKind($d, 'Utc') }
    return $null
}

# Welk stuk van de bron komt op Twitch? $van/$tot = het stuk dat in de staande clip zit (seconden in de bron),
# $piek = het hoogtepunt (of NaN). Langer dan 60 seconden: het stuk rond het hoogtepunt, met 15 seconden erna.
# Korter dan 5 seconden: aangevuld tot 5. Geeft @(begin, eind) in seconden in de bron.
function Twitch-Stuk([double]$van, [double]$tot, [double]$piek = [double]::NaN, [double]$bronDuur = 0) {
    if ($tot -lt $van) { $x = $van; $van = $tot; $tot = $x }
    $van = [Math]::Max(0.0, $van)
    if ($tot - $van -gt $TwitchMaxSec) {
        $p = $(if (-not [double]::IsNaN($piek) -and $piek -ge $van -and $piek -le $tot) { $piek } else { $van + ($tot - $van) / 2 })
        $e = [Math]::Min($tot, $p + 15.0)
        $s = $e - $TwitchMaxSec
        if ($s -lt $van) { $s = $van; $e = $van + $TwitchMaxSec }
        $van = $s; $tot = $e
    }
    if ($tot - $van -lt $TwitchMinSec) {
        $tot = $van + $TwitchMinSec
        if ($bronDuur -gt 0 -and $tot -gt $bronDuur) { $tot = $bronDuur; $van = [Math]::Max(0.0, $tot - $TwitchMinSec) }
    }
    return @([Math]::Round($van, 1), [Math]::Round($tot, 1))
}

# Het moment in echte tijd (UTC): begin van de bron + het stuk. Voor info.json ("twitch": { van, tot }).
function Twitch-Venster([datetime]$bronStartUtc, [double]$van, [double]$tot, [double]$piek = [double]::NaN, [double]$bronDuur = 0) {
    $st = Twitch-Stuk $van $tot $piek $bronDuur
    return [pscustomobject]@{
        van = $bronStartUtc.AddSeconds($st[0]).ToString('yyyy-MM-ddTHH:mm:ss.fZ', [Globalization.CultureInfo]::InvariantCulture)
        tot = $bronStartUtc.AddSeconds($st[1]).ToString('yyyy-MM-ddTHH:mm:ss.fZ', [Globalization.CultureInfo]::InvariantCulture)
    }
}

# Duur van Twitch ("3h2m1s", "45m10s", "59s") -> seconden.
function Twitch-DuurSec([string]$d) {
    $n = 0.0
    foreach ($m in [regex]::Matches([string]$d, '(\d+)([hms])')) {
        $v = [double]$m.Groups[1].Value
        switch ($m.Groups[2].Value) { 'h' { $n += 3600 * $v } 'm' { $n += 60 * $v } 's' { $n += $v } }
    }
    return $n
}

# In welke opgeslagen uitzending zit het moment, en waar? $videos = data van GET /helix/videos (type archive).
# Geeft @{ Uitkomst = 'ok'; VodId; Offset (eind van de clip, hele seconden); Duur } of
#   'verlopen' (ouder dan de oudste opgeslagen uitzending: die is al weg), 'later' (nog niet op Twitch, of nog bezig),
#   'geen' (tussen twee uitzendingen in, bijvoorbeeld opgenomen zonder te streamen).
function Twitch-KiesVod($videos, [datetime]$van, [datetime]$tot) {
    $oudste = $null; $nieuwsteEind = $null
    foreach ($v in @($videos)) {
        if (-not $v -or ([string]$v.type -and [string]$v.type -ne 'archive')) { continue }
        $start = Twitch-IsoTijd $v.created_at
        if (-not $start) { continue }
        $eind = $start.AddSeconds((Twitch-DuurSec ([string]$v.duration)))
        if (-not $oudste -or $start -lt $oudste) { $oudste = $start }
        if (-not $nieuwsteEind -or $eind -gt $nieuwsteEind) { $nieuwsteEind = $eind }
        if ($tot -le $start -or $van -ge $eind) { continue }
        # De opname liep soms al voordat de stream begon, of nog even door: dan het deel dat wel in de uitzending zit.
        $s = $(if ($van -lt $start) { $start } else { $van })
        $e = $(if ($tot -gt $eind) { $eind } else { $tot })
        $duur = [Math]::Round(($e - $s).TotalSeconds, 1)
        if ($duur -lt $TwitchMinSec) {
            if ($e -eq $eind -and $tot -gt $eind) { return @{ Uitkomst = 'later' } }   # uitzending nog bezig of nog niet bijgewerkt
            continue
        }
        if ($duur -gt $TwitchMaxSec) { $duur = $TwitchMaxSec }
        $offset = [int][Math]::Ceiling(($e - $start).TotalSeconds)
        if ($offset -lt $duur) { $offset = [int][Math]::Ceiling($duur) }
        return @{ Uitkomst = 'ok'; VodId = [string]$v.id; Offset = $offset; Duur = $duur }
    }
    if ($oudste -and $tot -le $oudste) { return @{ Uitkomst = 'verlopen' } }
    if (-not $nieuwsteEind -or $van -ge $nieuwsteEind.AddMinutes(-1)) { return @{ Uitkomst = 'later' } }
    return @{ Uitkomst = 'geen' }
}

# Titel voor Twitch: de eerste regel van de tekst, zonder hashtags en links, hooguit 100 tekens.
function Twitch-Titel([string]$tekst, [string]$reserve = 'Moment uit de stream') {
    foreach ($r in ([string]$tekst -split "`r?`n")) {
        $t = ($r -replace 'https?://\S+', '' -replace '(^|\s)#[\p{L}\p{N}_]+', '$1' -replace '\s+', ' ').Trim(' ', '-', '|', ':')
        if ($t.Length -lt 3) { continue }
        if ($t.Length -gt 100) {
            $t = $t.Substring(0, 100)
            $sp = $t.LastIndexOf(' '); if ($sp -gt 60) { $t = $t.Substring(0, $sp) }
            # Geen half emoji-teken aan het eind laten staan.
            if ([char]::IsHighSurrogate($t[$t.Length - 1])) { $t = $t.Substring(0, $t.Length - 1) }
            $t = $t.TrimEnd(' ', ',', '-')
        }
        return $t
    }
    return $reserve
}
