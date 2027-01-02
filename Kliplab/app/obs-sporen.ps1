# Kliplab - elke microfoon op een eigen geluidsspoor laten opnemen door OBS.
# In een gewone opname zitten spel en stemmen door elkaar. Met een eigen spoor per microfoon verstaat Kliplab de stemmen
# zonder spelgeluid, en weet het wie er praat. Spoor 1 (het geluid van je stream) blijft precies zoals het was.
# Werkt via de OBS WebSocket (OBS 28 of nieuwer), alleen als je erom vraagt en niet tijdens opnemen of streamen.
# Heeft obs-koppeling.ps1 nodig (Lees-ObsWebsocket).

$ObsMicSoorten = @('wasapi_input_capture', 'coreaudio_input_capture', 'pulse_input_capture', 'alsa_input_capture')

# ---------------------------------------------------------------- verbinding
function ObsS-Stuur($ws, $obj) {
    $b = [Text.Encoding]::UTF8.GetBytes(($obj | ConvertTo-Json -Depth 10 -Compress))
    if (-not $ws.SendAsync((New-Object 'System.ArraySegment[byte]' -ArgumentList @(, $b)), [Net.WebSockets.WebSocketMessageType]::Text, $true, [Threading.CancellationToken]::None).Wait(5000)) { throw 'OBS reageert niet.' }
}
function ObsS-Lees($ws, [int]$ms = 5000) {
    $buf = New-Object byte[] 65536; $seg = New-Object 'System.ArraySegment[byte]' -ArgumentList @(, $buf)
    $mem = New-Object IO.MemoryStream
    do {
        $t = $ws.ReceiveAsync($seg, [Threading.CancellationToken]::None)
        if (-not $t.Wait($ms)) { throw 'OBS antwoordt niet.' }
        if ($t.Result.MessageType -eq [Net.WebSockets.WebSocketMessageType]::Close) { throw 'OBS weigert de verbinding. Kies Instellingen > Onderhoud > OBS opnieuw koppelen en probeer het nog een keer.' }
        $mem.Write($buf, 0, $t.Result.Count)
    } while (-not $t.Result.EndOfMessage)
    return ([Text.Encoding]::UTF8.GetString($mem.ToArray()) | ConvertFrom-Json)
}
function ObsS-Hash([string]$t) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($t))) } finally { $sha.Dispose() }
}
function ObsS-Verbind([int]$poort, [string]$wachtwoord) {
    $ws = New-Object Net.WebSockets.ClientWebSocket
    try { $ok = $ws.ConnectAsync([Uri]('ws://127.0.0.1:' + $poort), [Threading.CancellationToken]::None).Wait(4000) } catch { $ok = $false }
    if (-not $ok) { $ws.Dispose(); throw 'Geen verbinding met OBS. Open OBS. Lukt het dan nog niet, sluit OBS en kies Instellingen > Onderhoud > OBS opnieuw koppelen.' }
    try {
        $h = ObsS-Lees $ws; $d = @{ rpcVersion = 1; eventSubscriptions = 0 }
        if ($h.d.authentication) { $d.authentication = ObsS-Hash ((ObsS-Hash ($wachtwoord + $h.d.authentication.salt)) + $h.d.authentication.challenge) }
        ObsS-Stuur $ws @{ op = 1; d = $d }
        if ((ObsS-Lees $ws).op -ne 2) { throw 'OBS weigert de verbinding.' }
    } catch { $ws.Dispose(); throw }
    return $ws
}
function ObsS-Vraag($ws, [string]$soort, $data = $null) {
    $id = [guid]::NewGuid().ToString(); $r = @{ requestType = $soort; requestId = $id }
    if ($null -ne $data) { $r.requestData = $data }
    ObsS-Stuur $ws @{ op = 6; d = $r }
    for ($i = 0; $i -lt 50; $i++) {
        $m = ObsS-Lees $ws
        if ($m.op -eq 7 -and $m.d.requestId -eq $id) {
            if (-not $m.d.requestStatus.result) { throw ('OBS: ' + $soort + ' lukte niet (' + $m.d.requestStatus.comment + ')') }
            return $m.d.responseData
        }
    }
    throw 'OBS antwoordt niet.'
}

# ---------------------------------------------------------------- lezen
function ObsS-Param($ws, [string]$cat, [string]$naam) {
    $r = ObsS-Vraag $ws 'GetProfileParameter' @{ parameterCategory = $cat; parameterName = $naam }
    if ([string]$r.parameterValue) { return [string]$r.parameterValue }
    return [string]$r.defaultParameterValue
}
# Alle bronnen met geluid, met of het een microfoon-ingang is. (Een capture card kan ook zo'n ingang zijn: daarom kiest
# de streamer zelf welke van hem of haar is.)
function ObsS-Bronnen($ws, [string[]]$micSoorten = $ObsMicSoorten) {
    foreach ($i in @((ObsS-Vraag $ws 'GetInputList').inputs)) {
        try { $s = (ObsS-Vraag $ws 'GetInputAudioTracks' @{ inputName = $i.inputName }).inputAudioTracks } catch { continue }   # geen geluid
        [pscustomobject]@{ Naam = [string]$i.inputName; Mic = ($micSoorten -contains [string]$i.unversionedInputKind); Sporen = $s }
    }
}

# ---------------------------------------------------------------- instellen
# $mics: @{ Bron; Naam } per microfoon, in volgorde. Geeft @{ Fout } of @{ Sporen; Aantal }: Sporen = per microfoon de naam en
# het hoeveelste geluidsspoor in de opname (0 = het geluid van de stream), Aantal = hoeveel sporen de opname krijgt.
# Neemt OBS op in streamkwaliteit, dan past er maar een spoor in. Kliplab verandert dat bewust niet zelf: in een test met
# OBS 30 nam OBS daarna niets meer op. In OBS zelf omzetten gaat wel goed.
function ObsS-Zet($ws, $mics) {
    $mics = @($mics)
    if ((ObsS-Vraag $ws 'GetRecordStatus').outputActive -or (ObsS-Vraag $ws 'GetStreamStatus').outputActive) { return @{ Fout = 'bezig' } }
    try { if ((ObsS-Vraag $ws 'GetReplayBufferStatus').outputActive) { return @{ Fout = 'bezig' } } } catch { }     # replay-buffer staat uit in OBS
    $cat = 'SimpleOutput'; if ((ObsS-Param $ws 'Output' 'Mode') -eq 'Advanced') { $cat = 'AdvOut' }
    if ($cat -eq 'AdvOut' -and (ObsS-Param $ws $cat 'RecType') -eq 'FFmpeg') { return @{ Fout = 'ffmpeg' } }
    $formaat = ''; foreach ($n in 'RecFormat2', 'RecFormat') { if (-not $formaat) { try { $formaat = ObsS-Param $ws $cat $n } catch { } } }
    if ($formaat -eq 'flv') { return @{ Fout = 'flv' } }
    if ($cat -eq 'SimpleOutput' -and (ObsS-Param $ws $cat 'RecQuality') -eq 'Stream') { return @{ Fout = 'streamkwaliteit' } }
    $masker = 0; [void][int]::TryParse((ObsS-Param $ws $cat 'RecTracks'), [ref]$masker); $masker = $masker -band 63; if (-not $masker) { $masker = 1 }
    $laagste = 1; while (-not ($masker -band (1 -shl ($laagste - 1)))) { $laagste++ }
    $bronnen = @(ObsS-Bronnen $ws)
    # Vrije sporen van achteren af (6, 5, ...): spoor 2 is bij veel streamers het geluid voor de Twitch-video. Een spoor
    # waar nu alleen deze microfoon op staat, is van een vorige keer en mag opnieuw.
    $namen = @($mics | ForEach-Object { [string]$_.Bron }); $vrij = @()
    foreach ($s in 6..($laagste + 1)) {
        if ($s -le $laagste) { continue }
        $in = [bool]($masker -band (1 -shl ($s - 1)))
        $vanAnder = @($bronnen | Where-Object { $_.Sporen.([string]$s) -and $namen -notcontains $_.Naam }).Count
        if (-not $in -or -not $vanAnder) { $vrij += $s }
    }
    if ($vrij.Count -lt $mics.Count) { return @{ Fout = 'vol' } }
    foreach ($m in $mics) { if (-not @($bronnen | Where-Object { $_.Naam -eq [string]$m.Bron }).Count) { return @{ Fout = 'weg'; Bron = [string]$m.Bron } } }
    $kies = @($vrij | Select-Object -First $mics.Count | Sort-Object)
    foreach ($b in $bronnen) {
        $zet = @{}
        for ($k = 0; $k -lt $kies.Count; $k++) { $zet[[string]$kies[$k]] = ($b.Naam -eq [string]$mics[$k].Bron) }
        if ($zet.Count) { [void](ObsS-Vraag $ws 'SetInputAudioTracks' @{ inputName = $b.Naam; inputAudioTracks = $zet }) }
    }
    foreach ($s in $kies) { $masker = $masker -bor (1 -shl ($s - 1)) }
    [void](ObsS-Vraag $ws 'SetProfileParameter' @{ parameterCategory = $cat; parameterName = 'RecTracks'; parameterValue = [string]$masker })
    if ((ObsS-Param $ws $cat 'RecTracks') -ne [string]$masker) { return @{ Fout = 'niet bewaard' } }
    $plek = 0; $aantal = 0; $waar = @{}
    for ($s = 1; $s -le 6; $s++) { if ($masker -band (1 -shl ($s - 1))) { $waar[$s] = $aantal; $aantal++ } }
    $uit = @(for ($k = 0; $k -lt $kies.Count; $k++) { [pscustomobject]@{ Naam = [string]$mics[$k].Naam; Bron = [string]$mics[$k].Bron; Spoor = $waar[$kies[$k]] } })
    return @{ Sporen = $uit; Aantal = $aantal }
}
# Zoals het in instellingen.json komt en naar viraal.py gaat: "3|1=Sam|2=Lisa".
function ObsS-Tekst($r) { return ([string]$r.Aantal + '|' + ((@($r.Sporen) | ForEach-Object { [string]$_.Spoor + '=' + $_.Naam }) -join '|')) }
# Wat er mis is, in gewone taal.
function ObsS-Melding($r) {
    switch ([string]$r.Fout) {
        'bezig'           { return 'OBS is aan het opnemen of streamen, of de replay-buffer loopt. Stop dat even en probeer het opnieuw.' }
        'ffmpeg'          { return 'OBS neemt op met "Aangepaste uitvoer (FFmpeg)". Zet in OBS bij Instellingen > Uitvoer > Opnemen het type op Standaard.' }
        'flv'             { return 'OBS neemt op als flv, en daar past maar een geluidsspoor in. Kies in OBS bij Instellingen > Uitvoer het formaat mkv of mp4.' }
        'streamkwaliteit' { return 'OBS neemt op in dezelfde kwaliteit als je stream, en dan past er maar een geluidsspoor in. Kies in OBS bij Instellingen > Uitvoer > Opnemen de kwaliteit "Hoge kwaliteit, gemiddelde bestandsgrootte" en klik daarna hier opnieuw. Je pc krijgt het daar iets drukker van.' }
        'vol'             { return 'Alle geluidssporen van OBS zijn al in gebruik.' }
        'weg'             { return ('De bron "' + $r.Bron + '" staat niet meer in OBS.') }
        'niet bewaard'    { return 'OBS nam de instelling niet over.' }
        default           { return [string]$r.Fout }
    }
}
