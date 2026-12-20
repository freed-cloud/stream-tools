# Kliplab Live-check: waar stuurt OBS je stream naartoe (Twitch, Kick, YouTube...) en komt hij daar ook aan?
# Leest alleen bestanden van OBS en StreamElements (SE.Live Multistream) op deze pc. Streamsleutels worden nooit getoond of verstuurd.
# Werkt zonder Claude en zonder account bij Twitch of Kick.

# Namen van de eigen streamuitvoer van OBS in het OBS-logboek (gewoon, geavanceerd en Enhanced Broadcasting).
$script:ObsEigenUitvoer = @('simple_stream', 'adv_stream', 'rtmp multitrack video', 'multitrack video')

function Bestemming-Platform([string]$naam, [string]$server = '') {
    $t = ($naam + ' ' + $server).ToLowerInvariant()
    if ($t -match 'kick') { return 'Kick' }
    if ($t -match 'twitch') { return 'Twitch' }
    if ($t -match 'youtube') { return 'YouTube' }
    if ($t -match 'facebook') { return 'Facebook' }
    if ($t -match 'tiktok') { return 'TikTok' }
    if ($t -match 'trovo') { return 'Trovo' }
    if ($naam.Trim()) { return $naam.Trim() }
    return 'Eigen server'
}

# rtmp://host/app -> host en poort (rtmp 1935, rtmps 443, srt/rist: geen TCP-test).
function Bestemming-Server([string]$url) {
    $r = [pscustomobject]@{ Host = ''; Poort = 0 }
    if ($url -match '^(?<s>[a-zA-Z]+)://(?<h>[^/:?]+)(:(?<p>\d+))?') {
        $r.Host = $Matches.h
        if ($Matches.p) { $r.Poort = [int]$Matches.p }
        else { switch ($Matches.s.ToLowerInvariant()) { 'rtmp' { $r.Poort = 1935 } 'rtmps' { $r.Poort = 443 } 'https' { $r.Poort = 443 } default { $r.Poort = 0 } } }
    }
    return $r
}

function Lees-JsonBestand([string]$pad) {
    if (-not (Test-Path -LiteralPath $pad)) { return $null }
    try { return ([IO.File]::ReadAllText($pad, [Text.Encoding]::UTF8).TrimStart([char]0xFEFF) | ConvertFrom-Json) } catch { return $null }
}

function Nieuwe-Bestemming([string]$platform, [string]$via, [string]$server, [bool]$sleutel, [bool]$aan, [string]$uitvoer, [string]$account = '') {
    $s = Bestemming-Server $server
    return [pscustomobject]@{ Platform = $platform; Via = $via; Server = $server; Host = $s.Host; Poort = $s.Poort; Sleutel = $sleutel; Aan = $aan; Uitvoer = $uitvoer; Account = $account }
}

# Alle plekken waar je stream heen gaat: de eigen stream van OBS (Instellingen > Stream) en de extra bestemmingen van StreamElements Multistream.
function Lees-StreamBestemmingen([string]$ObsMap = (Join-Path $env:APPDATA 'obs-studio'), [string]$Profielmap = $null) {
    $lijst = @()
    if (-not $Profielmap -and (Get-Command Obs-Profielmap -ErrorAction SilentlyContinue)) { $Profielmap = Obs-Profielmap $ObsMap }
    if ($Profielmap) {
        $svc = Lees-JsonBestand (Join-Path $Profielmap 'service.json')
        if ($svc -and $svc.settings) {
            $s = $svc.settings
            $naam = if ($svc.type -eq 'rtmp_custom') { '' } else { [string]$s.service }
            $lijst += Nieuwe-Bestemming (Bestemming-Platform $naam ([string]$s.server)) 'OBS' ([string]$s.server) ([bool]([string]$s.key).Trim()) $true 'OBS'
        }
    }
    # StreamElements: per SE-account een map met destinations.json; de nieuwste is het account dat nu gekoppeld is.
    $seMap = Join-Path $ObsMap 'plugin_config\obs-streamelements-core\scoped_config_storage\streamelements_multi-streaming'
    $seMap = $seMap -replace '\\', [IO.Path]::DirectorySeparatorChar
    $bestanden = @(Get-ChildItem -LiteralPath $seMap -Recurse -Filter 'destinations.json' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
    if ($bestanden.Count) {
        $dest = Lees-JsonBestand $bestanden[0].FullName
        foreach ($d in @($dest)) {
            if (-not $d) { continue }
            foreach ($o in @($d.outputs)) {
                if (-not $o) { continue }
                if ($o.type -and $o.type -ne 'streaming') { continue }
                $ss = $o.streamingSettings
                $server = if ($ss) { [string]$ss.serverUrl } else { '' }
                $sleutel = if ($ss) { [bool]([string]$ss.streamKey).Trim() } else { $false }
                $aan = if ($null -eq $o.isEnabled) { $true } else { [bool]$o.isEnabled }
                $lijst += Nieuwe-Bestemming (Bestemming-Platform ([string]$d.provider) $server) 'StreamElements' $server $sleutel $aan ([string]$o.id) ([string]$d.displayName)
            }
        }
    }
    return , $lijst
}

# Het nieuwste OBS-logboek (OBS schrijft er nog in terwijl hij draait: lezen zonder hem te blokkeren).
function Lees-ObsLogboek([string]$ObsMap = (Join-Path $env:APPDATA 'obs-studio')) {
    $log = Get-ChildItem -LiteralPath (Join-Path $ObsMap 'logs') -Filter '*.txt' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $log) { return '' }
    try {
        $fs = [IO.File]::Open($log.FullName, 'Open', 'Read', ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
        try { $rd = New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8); return $rd.ReadToEnd() } finally { $fs.Dispose() }
    } catch { return '' }
}

# Uit het logboek: ben je live, en hoe staat elke streamverbinding van de laatste keer Start Streaming?
# Status per uitvoer: verbinden, verbonden, mislukt, onderbroken, gestopt.
function Lees-StreamLog([string]$tekst) {
    $r = [pscustomobject]@{ Live = $false; Uitvoer = @{}; Fout = @{} }
    $naStop = $true
    foreach ($regel in ($tekst -split "`r?`n")) {
        if ($regel -match '==== Streaming Start') { $r.Live = $true; continue }
        if ($regel -match '==== Streaming Stop') { $r.Live = $false; $naStop = $true; continue }
        $naam = $null; $rest = $null
        if ($regel -match "\[rtmp stream: '(?<n>[^']+)'\] (?<r>.*)$") { $naam = $Matches.n; $rest = $Matches.r }
        elseif ($regel -match "Output '(?<n>[^']+)': (?<r>.*)$") { $naam = $Matches.n; $rest = $Matches.r }
        if (-not $naam) { continue }
        if ($rest -match '^Connecting to RTMP URL') {
            if ($naStop) { $r.Uitvoer = @{}; $r.Fout = @{}; $naStop = $false }
            $r.Uitvoer[$naam] = 'verbinden'
        }
        elseif ($rest -match '^Connection to .* successful') { $r.Uitvoer[$naam] = 'verbonden' }
        elseif ($rest -match '^Connection to .* failed: (?<c>-?\d+)') { $r.Uitvoer[$naam] = 'mislukt'; $r.Fout[$naam] = $Matches.c }
        elseif ($rest -match '^Disconnected from') { $r.Uitvoer[$naam] = 'onderbroken' }
        elseif ($rest -match '^Reconnecting in') { $r.Uitvoer[$naam] = 'onderbroken' }
        elseif ($rest -match '^Reconnected') { $r.Uitvoer[$naam] = 'verbonden' }
        elseif ($rest -match '^User stopped the stream') { $r.Uitvoer[$naam] = 'gestopt' }
    }
    # OBS dicht zonder regel 'Streaming Stop': is alles gestopt, dan ben je niet meer live.
    if ($r.Live -and $r.Uitvoer.Count -and -not @($r.Uitvoer.Values | Where-Object { $_ -ne 'gestopt' }).Count) { $r.Live = $false }
    return $r
}

function Status-VanBestemming($b, $log) {
    if (-not $log) { return $null }
    $namen = if ($b.Uitvoer -eq 'OBS') { $script:ObsEigenUitvoer } else { @($b.Uitvoer) }
    $beste = $null; $rang = @{ 'verbonden' = 5; 'onderbroken' = 4; 'verbinden' = 3; 'mislukt' = 2; 'gestopt' = 1 }
    foreach ($n in $namen) {
        if ($log.Uitvoer.ContainsKey($n)) {
            $s = $log.Uitvoer[$n]
            if (-not $beste -or $rang[$s] -gt $rang[$beste.Status]) { $beste = [pscustomobject]@{ Status = $s; Fout = $log.Fout[$n] } }
        }
    }
    return $beste
}

function Test-ServerBereikbaar([string]$h, [int]$poort) {
    if (-not $h -or $poort -le 0) { return $true }   # niets om te testen (bijvoorbeeld SRT): niet afkeuren
    $tcp = New-Object Net.Sockets.TcpClient
    try { return ($tcp.ConnectAsync($h, $poort).Wait(5000) -and $tcp.Connected) } catch { return $false } finally { $tcp.Close() }
}

# Het oordeel per platform. Geeft regels terug (Level OK/WARN/FAIL/INFO, Name, Detail) voor de Live-check.
# $Verwacht: platforms waar je altijd naartoe streamt (uit de instellingen); die moeten er zijn.
# $Bereikbaar: scriptblock (host, poort) -> $true/$false. $Log: uitkomst van Lees-StreamLog of $null.
function Beoordeel-Bestemmingen($Bestemmingen, [string[]]$Verwacht = @(), [scriptblock]$Bereikbaar = { param($h, $p) Test-ServerBereikbaar $h $p }, $Log = $null, [bool]$Live = $false) {
    $uit = @()
    $platforms = @()
    foreach ($p in @($Verwacht) + @($Bestemmingen | ForEach-Object { $_.Platform })) { if ($p -and ($platforms -notcontains $p)) { $platforms += $p } }
    if (-not $platforms.Count) {
        return @([pscustomobject]@{ Level = 'WARN'; Name = 'Streamplatforms'; Detail = 'Kliplab vindt in OBS geen streambestemming. Vul in OBS bij Instellingen > Stream je platform en streamsleutel in.' })
    }
    foreach ($p in $platforms) {
        $alle = @($Bestemmingen | Where-Object { $_.Platform -eq $p })
        $aan = @($alle | Where-Object { $_.Aan })
        if (-not $alle.Count) {
            $uit += [pscustomobject]@{ Level = 'FAIL'; Name = "${p}: niet ingesteld"; Detail = "OBS stuurt je stream niet naar $p. Zet $p aan in OBS (Instellingen > Stream) of in StreamElements Multistream." }
            continue
        }
        if (-not $aan.Count) {
            $uit += [pscustomobject]@{ Level = 'FAIL'; Name = "${p} staat uit"; Detail = "$p staat uit in StreamElements Multistream. Zet het schuifje bij $p aan." }
            continue
        }
        $metSleutel = @($aan | Where-Object { $_.Sleutel })
        if (-not $metSleutel.Count) {
            $uit += [pscustomobject]@{ Level = 'FAIL'; Name = "${p}: geen streamsleutel"; Detail = "Bij $p staat geen streamsleutel. Koppel $p opnieuw in OBS of StreamElements." }
            continue
        }
        $via = (@($metSleutel | ForEach-Object { $_.Via }) | Select-Object -Unique) -join ' en '
        if ($metSleutel.Count -gt 1) {
            $uit += [pscustomobject]@{ Level = 'WARN'; Name = "${p} staat dubbel aan"; Detail = "OBS stuurt al naar $p en StreamElements Multistream ook. $p weigert die tweede verbinding. Zet $p uit in StreamElements Multistream." }
        }
        if ($Live) {
            $best = $null
            foreach ($b in $metSleutel) {
                $st = Status-VanBestemming $b $Log
                if ($st -and (-not $best -or $st.Status -eq 'verbonden')) { $best = $st; $bVia = $b.Via }
            }
            if ($best -and $best.Status -eq 'verbonden') {
                $uit += [pscustomobject]@{ Level = 'OK'; Name = "${p}: live"; Detail = "Je stream komt aan bij $p (via $bVia)." }
            } elseif ($best -and ($best.Status -eq 'onderbroken' -or $best.Status -eq 'verbinden')) {
                $uit += [pscustomobject]@{ Level = 'WARN'; Name = "${p}: verbinding hapert"; Detail = "OBS probeert opnieuw verbinding te maken met $p. Blijft dit, check dan je internet." }
            } elseif ($best -and $best.Status -eq 'mislukt') {
                $code = if ($best.Fout) { " (foutcode $($best.Fout))" } else { '' }
                $uit += [pscustomobject]@{ Level = 'FAIL'; Name = "${p}: verbinding mislukt"; Detail = "$p nam de stream niet aan$code. Klopt de streamsleutel nog? Stop de stream en start hem opnieuw." }
            } else {
                $hoe = if (@($metSleutel | Where-Object { $_.Via -eq 'StreamElements' }).Count -and -not @($metSleutel | Where-Object { $_.Via -eq 'OBS' }).Count) {
                    "StreamElements heeft $p niet meegestart. Stop de stream, klik in OBS op Start Streaming en zet $p aan in het venster van StreamElements dat dan opent."
                } else { "Stop de stream en start hem opnieuw." }
                $uit += [pscustomobject]@{ Level = 'FAIL'; Name = "${p}: niet live"; Detail = "Je bent live, maar je stream gaat niet naar $p. $hoe" }
            }
            continue
        }
        $b = $metSleutel[0]
        if (-not (& $Bereikbaar $b.Host $b.Poort)) {
            $uit += [pscustomobject]@{ Level = 'FAIL'; Name = "${p}: server niet bereikbaar"; Detail = "Kliplab kan de server van $p ($($b.Host)) niet bereiken. Check je internet. Ligt het niet aan jou, dan heeft $p een storing." }
            continue
        }
        $extra = if ($b.Via -eq 'StreamElements') { ' Gaat mee via StreamElements: start met Start Streaming in OBS en laat ' + $p + ' aan staan in het venster dat dan opent.' } else { '' }
        $uit += [pscustomobject]@{ Level = 'OK'; Name = "${p}: klaar"; Detail = "Ingesteld (via $via) en de server is bereikbaar.$extra" }
    }
    return $uit   # geen komma: zo komt elke regel los door de pijplijn
}
