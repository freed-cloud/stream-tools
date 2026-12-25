# Kliplab - OBS automatisch koppelen.
# Zoekt OBS op deze pc, leest waar OBS opneemt en hoe de WebSocket-server staat, en zet die gegevens in Kliplab
# (opnamemap, OBS-programma) en in de Live-check (poort en wachtwoord, versleuteld met Windows).
# Wijzigt alleen iets in OBS als dat gevraagd wordt (-ZetWebsocketAan) en OBS dicht is: OBS schrijft zijn
# instellingen weg bij het afsluiten, dus een wijziging terwijl OBS draait gaat verloren.
# Werkt met Windows PowerShell 5.1 en PowerShell 7. Alle functies nemen de OBS-map als parameter (voor tests).

function Obs-Standaardmap { return (Join-Path $env:APPDATA 'obs-studio') }

# Leest een OBS-ini-bestand (UTF-8, met of zonder BOM) als @{ sectie = @{ sleutel = waarde } }.
function Lees-ObsIni([string]$pad) {
    $r = @{}
    if (-not $pad -or -not (Test-Path -LiteralPath $pad)) { return $r }
    $sectie = ''
    foreach ($regel in [IO.File]::ReadAllLines($pad, [Text.Encoding]::UTF8)) {
        $t = $regel.Trim()
        if (-not $t -or $t.StartsWith(';') -or $t.StartsWith('#')) { continue }
        if ($t -match '^\[(.+)\]$') { $sectie = $Matches[1]; if (-not $r.ContainsKey($sectie)) { $r[$sectie] = @{} }; continue }
        $i = $t.IndexOf('=')
        if ($i -lt 1) { continue }
        if (-not $r.ContainsKey($sectie)) { $r[$sectie] = @{} }
        $r[$sectie][$t.Substring(0, $i).Trim()] = $t.Substring($i + 1).Trim()
    }
    return $r
}
function Ini-Waarde($ini, [string]$sectie, [string]$sleutel, [string]$anders = '') {
    if ($ini.ContainsKey($sectie) -and $ini[$sectie].ContainsKey($sleutel) -and [string]$ini[$sectie][$sleutel] -ne '') { return [string]$ini[$sectie][$sleutel] }
    return $anders
}

# OBS-programma zoeken: draaiende OBS, register (installer), gewone plekken en Steam. Geeft het pad of $null.
function Zoek-ObsExe {
    try {
        $p = Get-Process -Name obs64 -ErrorAction Stop | Select-Object -First 1
        if ($p -and $p.Path -and (Test-Path -LiteralPath $p.Path)) { return $p.Path }
    } catch { }
    $mappen = @()
    foreach ($sleutel in 'HKLM:\SOFTWARE\OBS Studio', 'HKLM:\SOFTWARE\WOW6432Node\OBS Studio', 'HKCU:\SOFTWARE\OBS Studio') {
        try { $w = (Get-ItemProperty -LiteralPath $sleutel -ErrorAction Stop).'(default)'; if ($w) { $mappen += [string]$w } } catch { }
    }
    foreach ($basis in @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramW6432) | Where-Object { $_ }) {
        $mappen += (Join-Path $basis 'obs-studio')
        $mappen += (Join-Path $basis 'Steam\steamapps\common\OBS Studio')
    }
    foreach ($m in $mappen) {
        $exe = Join-Path $m 'bin\64bit\obs64.exe'
        if (Test-Path -LiteralPath $exe) { return $exe }
    }
    return $null
}

# OBS zet in zijn ini-bestanden soms dubbele backslashes (C:\\Users\\...). Voor Windows is dat dezelfde map, maar in
# Kliplab stond het dan zo bij Instellingen. Een netwerkmap (\\server\map) houdt zijn twee backslashes vooraan.
function Schoon-Pad([string]$pad) {
    if (-not $pad) { return $pad }
    $voor = $(if ($pad.StartsWith('\\')) { '\' } else { '' })
    return ($voor + ($pad -replace '\\{2,}', '\'))
}

# Map van het OBS-profiel dat nu gekozen is. OBS 31 en nieuwer: user.ini; ouder: global.ini.
function Obs-Profielmap([string]$ObsMap = (Obs-Standaardmap)) {
    $profielen = Join-Path (Join-Path $ObsMap 'basic') 'profiles'
    foreach ($bestand in 'user.ini', 'global.ini') {
        $ini = Lees-ObsIni (Join-Path $ObsMap $bestand)
        foreach ($sleutel in 'ProfileDir', 'Profile') {
            $naam = Ini-Waarde $ini 'Basic' $sleutel
            if ($naam -and (Test-Path -LiteralPath (Join-Path $profielen $naam))) { return (Join-Path $profielen $naam) }
        }
    }
    # Geen keuze gevonden: het enige profiel, als er maar een is.
    $alle = @(Get-ChildItem -LiteralPath $profielen -Directory -ErrorAction SilentlyContinue)
    if ($alle.Count -eq 1) { return $alle[0].FullName }
    return $null
}

# Opname-instellingen van het profiel: map, bestandsnaam, replay-buffer.
function Lees-ObsOpname([string]$ObsMap = (Obs-Standaardmap)) {
    $r = [ordered]@{ Profiel = ''; Map = ''; Bestandsnaam = '%CCYY-%MM-%DD %hh-%mm-%ss'; ReplayBuffer = $false; ReplayVoorvoegsel = 'Replay'; Modus = 'Simple' }
    $pm = Obs-Profielmap $ObsMap
    if (-not $pm) { return [pscustomobject]$r }
    $r.Profiel = Split-Path -Leaf $pm
    $ini = Lees-ObsIni (Join-Path $pm 'basic.ini')
    $r.Modus = Ini-Waarde $ini 'Output' 'Mode' 'Simple'
    $r.Bestandsnaam = Ini-Waarde $ini 'Output' 'FilenameFormatting' $r.Bestandsnaam
    if ($r.Modus -eq 'Advanced') {
        $soort = Ini-Waarde $ini 'AdvOut' 'RecType' 'Standard'
        $r.Map = if ($soort -eq 'FFmpeg') { Ini-Waarde $ini 'AdvOut' 'FFFilePath' } else { Ini-Waarde $ini 'AdvOut' 'RecFilePath' }
        $r.ReplayBuffer = (Ini-Waarde $ini 'AdvOut' 'RecRB' 'false') -eq 'true'
        $r.ReplayVoorvoegsel = Ini-Waarde $ini 'AdvOut' 'RecRBPrefix' (Ini-Waarde $ini 'SimpleOutput' 'RecRBPrefix' 'Replay')
    } else {
        $r.Map = Ini-Waarde $ini 'SimpleOutput' 'FilePath'
        $r.ReplayBuffer = (Ini-Waarde $ini 'SimpleOutput' 'RecRB' 'false') -eq 'true'
        $r.ReplayVoorvoegsel = Ini-Waarde $ini 'SimpleOutput' 'RecRBPrefix' 'Replay'
    }
    # OBS schrijft paden met / ; Windows-stijl is netter in Kliplab.
    if ($r.Map) { $r.Map = (Schoon-Pad $r.Map).Replace('/', [IO.Path]::DirectorySeparatorChar).TrimEnd([IO.Path]::DirectorySeparatorChar) }
    return [pscustomobject]$r
}

function Obs-WebsocketBestand([string]$ObsMap = (Obs-Standaardmap)) { return (Join-Path (Join-Path (Join-Path $ObsMap 'plugin_config') 'obs-websocket') 'config.json') }

# WebSocket-instellingen (OBS 28 en nieuwer). Ontbreekt het bestand, dan heeft OBS de WebSocket nog nooit gestart.
function Lees-ObsWebsocket([string]$ObsMap = (Obs-Standaardmap)) {
    $r = [ordered]@{ Gevonden = $false; Aan = $false; Poort = 4455; WachtwoordNodig = $true; Wachtwoord = '' }
    $pad = Obs-WebsocketBestand $ObsMap
    if (-not (Test-Path -LiteralPath $pad)) { return [pscustomobject]$r }
    try { $j = [IO.File]::ReadAllText($pad, [Text.Encoding]::UTF8) | ConvertFrom-Json } catch { return [pscustomobject]$r }
    $r.Gevonden = $true
    if ($null -ne $j.server_enabled) { $r.Aan = [bool]$j.server_enabled }
    if ($j.server_port) { $r.Poort = [int]$j.server_port }
    if ($null -ne $j.auth_required) { $r.WachtwoordNodig = [bool]$j.auth_required }
    if ($j.server_password) { $r.Wachtwoord = [string]$j.server_password }
    return [pscustomobject]$r
}

function Nieuw-ObsWachtwoord {
    $tekens = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'
    $b = New-Object byte[] 20
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($b) } finally { $rng.Dispose() }
    return (-join ($b | ForEach-Object { $tekens[$_ % $tekens.Length] }))
}

# Zet de WebSocket-server van OBS aan, met wachtwoord. Alleen als OBS dicht is. Bestaande instellingen blijven staan.
function Zet-ObsWebsocketAan([string]$ObsMap = (Obs-Standaardmap)) {
    $pad = Obs-WebsocketBestand $ObsMap
    $j = $null
    if (Test-Path -LiteralPath $pad) { try { $j = [IO.File]::ReadAllText($pad, [Text.Encoding]::UTF8) | ConvertFrom-Json } catch { $j = $null } }
    if (-not $j) { $j = New-Object psobject }
    $nieuw = [ordered]@{}
    foreach ($p in $j.PSObject.Properties) { $nieuw[$p.Name] = $p.Value }
    $nieuw['server_enabled'] = $true
    $nieuw['auth_required'] = $true
    if (-not $nieuw.Contains('server_port') -or -not $nieuw['server_port']) { $nieuw['server_port'] = 4455 }
    if (-not $nieuw.Contains('server_password') -or -not [string]$nieuw['server_password']) { $nieuw['server_password'] = Nieuw-ObsWachtwoord }
    if (-not $nieuw.Contains('first_load')) { $nieuw['first_load'] = $false }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $pad) | Out-Null
    [IO.File]::WriteAllText($pad, (([pscustomobject]$nieuw) | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding($false)))
    return (Lees-ObsWebsocket $ObsMap)
}

function Obs-Draait { try { return [bool](Get-Process -Name obs64 -ErrorAction Stop) } catch { return $false } }

# Alles bij elkaar: wat weet Kliplab over OBS op deze pc, en wat moet de gebruiker nog doen?
# -ZetWebsocketAan: staat de WebSocket uit en is OBS dicht, zet hem dan aan (met wachtwoord).
function Koppel-Obs([string]$ObsMap = (Obs-Standaardmap), [switch]$ZetWebsocketAan, [string]$ObsExe = $null) {
    if (-not $PSBoundParameters.ContainsKey('ObsExe')) { $ObsExe = Zoek-ObsExe }
    $draait = Obs-Draait
    $opname = Lees-ObsOpname $ObsMap
    $ws = Lees-ObsWebsocket $ObsMap
    $gewijzigd = $false
    if ($ZetWebsocketAan -and (-not $ws.Aan -or ($ws.WachtwoordNodig -and -not $ws.Wachtwoord)) -and -not $draait -and (Test-Path -LiteralPath $ObsMap)) {
        $ws = Zet-ObsWebsocketAan $ObsMap; $gewijzigd = $true
    }
    $let = @()
    if (-not $ObsExe -and -not (Test-Path -LiteralPath $ObsMap)) { $let += 'OBS staat niet op deze pc. Installeer OBS Studio (gratis, obsproject.com) en klik daarna opnieuw op OBS koppelen.' }
    elseif (-not (Test-Path -LiteralPath $ObsMap)) { $let += 'OBS is nog nooit gestart. Open OBS een keer, sluit het en klik dan opnieuw op OBS koppelen.' }
    if (-not $opname.Map -and (Test-Path -LiteralPath $ObsMap)) { $let += 'Kliplab kon de opnamemap van OBS niet lezen. Kies hem zelf bij Instellingen > Mappen en programma''s.' }
    if (-not $ws.Aan) {
        if ($draait) { $let += 'De WebSocket-server van OBS staat uit. Sluit OBS en klik opnieuw op OBS koppelen, dan zet Kliplab hem aan.' }
        elseif (Test-Path -LiteralPath $ObsMap) { $let += 'De WebSocket-server van OBS staat uit (nodig voor de Live-check).' }
    } elseif ($gewijzigd -and $draait -eq $false) { $let += 'De WebSocket-server van OBS staat nu aan. Hij werkt zodra je OBS opent.' }
    if ((Test-Path -LiteralPath $ObsMap) -and -not $opname.ReplayBuffer) { $let += 'De replay-buffer staat uit in OBS. Zet hem aan bij Instellingen > Uitvoer > Replay-buffer als je zelf clips wilt maken met een sneltoets (F9-clips).' }
    if ($opname.Bestandsnaam -ne '%CCYY-%MM-%DD %hh-%mm-%ss') { $let += ('OBS geeft opnames een andere naam (' + $opname.Bestandsnaam + '). Kliplab herkent alleen de standaardnaam. Zet in OBS bij Instellingen > Geavanceerd > Opnemen de bestandsnaam terug naar %CCYY-%MM-%DD %hh-%mm-%ss.') }
    if ($opname.ReplayBuffer -and $opname.ReplayVoorvoegsel -ne 'Replay') { $let += ('Replay-clips heten in OBS "' + $opname.ReplayVoorvoegsel + '". Kliplab herkent alleen "Replay". Pas het voorvoegsel aan in OBS bij Instellingen > Uitvoer.') }
    return [pscustomobject]@{
        ObsExe = $ObsExe; ObsDraait = $draait; Profiel = $opname.Profiel; OpnameMap = $opname.Map
        ReplayBuffer = $opname.ReplayBuffer; Websocket = $ws; WebsocketGewijzigd = $gewijzigd; LetOp = $let
    }
}

# Het wachtwoord dat de Live-check bewaart ('' als het er niet is, of als Windows het op dit account niet kan lezen).
function Lees-LivecheckWachtwoord($cfg) {
    if (-not $cfg -or -not $cfg.PasswordEnc) { return '' }
    try { return [Net.NetworkCredential]::new('', (ConvertTo-SecureString ([string]$cfg.PasswordEnc) -ErrorAction Stop)).Password } catch { return '' }
}
# Moet OBS (opnieuw) gekoppeld worden? Geeft de reden in gewone taal, of '' als de Live-check bij OBS kan.
# $ws = Lees-ObsWebsocket, $cfg = instellingen van de Live-check, $wachtwoord = Lees-LivecheckWachtwoord.
# Alleen een bewaard wachtwoord is niet genoeg: OBS maakt dat zelf al aan, ook als de WebSocket-server nog uit staat.
function Obs-KoppelReden($ws, $cfg, [string]$wachtwoord = '') {
    $eerste = 'Eerste keer: klik op OBS koppelen, dan stelt Kliplab alles zelf in.'
    if (-not $cfg) { return $eerste }
    if ($ws -and $ws.Gevonden) {
        if (-not $ws.Aan) { return 'De WebSocket-server van OBS staat uit, dus de Live-check kan OBS niet lezen. Sluit OBS en klik op OBS koppelen.' }
        $poort = $(if ($cfg.ObsPort) { [int]$cfg.ObsPort } else { 4455 })
        if ($poort -ne [int]$ws.Poort) { return ('OBS gebruikt poort {0}, de Live-check zoekt op poort {1}. Klik op OBS koppelen.' -f $ws.Poort, $poort) }
        if (-not $ws.WachtwoordNodig) { return '' }
        if ($wachtwoord -and $ws.Wachtwoord -and $wachtwoord -cne $ws.Wachtwoord) { return 'Het WebSocket-wachtwoord in OBS is veranderd. Klik op OBS koppelen.' }
    }
    if (-not $cfg.PasswordEnc) { return $eerste }
    return ''
}

# Poort en wachtwoord in de Live-check zetten. Het wachtwoord wordt versleuteld met Windows (DPAPI, alleen dit account).
function Bewaar-ObsInLivecheck($koppeling, [string]$CfgBestand = (Join-Path $env:APPDATA 'Kliplab\Live-check\config.json')) {
    $cfg = $null
    if (Test-Path -LiteralPath $CfgBestand) { try { $cfg = [IO.File]::ReadAllText($CfgBestand, [Text.Encoding]::UTF8) | ConvertFrom-Json } catch { $cfg = $null } }
    if (-not $cfg) { $cfg = New-Object psobject }
    $zet = { param($n, $w) $cfg | Add-Member -NotePropertyName $n -NotePropertyValue $w -Force }
    & $zet 'ObsPort' ([int]$koppeling.Websocket.Poort)
    if ($koppeling.Websocket.Wachtwoord) {
        & $zet 'PasswordEnc' (ConvertTo-SecureString $koppeling.Websocket.Wachtwoord -AsPlainText -Force | ConvertFrom-SecureString)
    }
    if ($koppeling.ObsExe) { & $zet 'ObsPath' ([string]$koppeling.ObsExe) }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $CfgBestand) | Out-Null
    $cfg | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $CfgBestand -Encoding UTF8
}
