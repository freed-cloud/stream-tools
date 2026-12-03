# Kliplab - alles in een map: Video's\Kliplab.
# Nieuwe gebruikers krijgen deze indeling vanzelf (zie onderdelen.ps1). Wie Kliplab al gebruikte, kan de oude
# losse mappen (AI-clips, F9-clips, Hele streams, Clips voor socials op het bureaublad) hiermee verplaatsen.
# De opnames van OBS blijven waar OBS ze zet. Er wordt niets verwijderd: mappen worden alleen verplaatst.

# De vaste indeling binnen de Kliplab-map. Sleutels zijn die uit de Kliplab-instellingen.
function Kliplab-Indeling([string]$KliplabMap) {
    return [ordered]@{
        AiMap      = (Join-Path $KliplabMap 'AI-clips')
        F9Map      = (Join-Path $KliplabMap 'F9-clips')
        SocialsMap = (Join-Path $KliplabMap 'Clips voor socials')
        DataMap    = (Join-Path $KliplabMap 'Werkbestanden')
    }
}
function Zelfde-Pad([string]$a, [string]$b) {
    if (-not $a -or -not $b) { return $false }
    $s = [IO.Path]::DirectorySeparatorChar
    try { $a = [IO.Path]::GetFullPath($a); $b = [IO.Path]::GetFullPath($b) } catch { }
    return ($a.TrimEnd($s, '/') -eq $b.TrimEnd($s, '/'))
}
function Map-Leeg([string]$pad) { return -not (Get-ChildItem -LiteralPath $pad -Force -ErrorAction SilentlyContinue | Select-Object -First 1) }

# Welke mappen staan nog buiten de Kliplab-map? Geeft een lijst met Sleutel, Van en Naar.
function Kliplab-TeVerplaatsen($inst, [string]$KliplabMap) {
    $r = @()
    $doel = Kliplab-Indeling $KliplabMap
    foreach ($k in $doel.Keys) {
        $van = [string]$inst[$k]
        if (-not $van -or (Zelfde-Pad $van $doel[$k])) { continue }
        $r += [pscustomobject]@{ Sleutel = $k; Van = $van; Naar = $doel[$k]; Bestaat = (Test-Path -LiteralPath $van) }
    }
    return $r
}

# Verplaatst een map. Op dezelfde schijf is dat alleen een naamswijziging (snel); naar een andere schijf met robocopy.
function Verplaats-Map([string]$van, [string]$naar) {
    if ((Test-Path -LiteralPath $naar) -and -not (Map-Leeg $naar)) { throw ('Er staat al iets in ' + $naar + '. Die map is niet verplaatst.') }
    if (Test-Path -LiteralPath $naar) { Remove-Item -LiteralPath $naar -Force }
    $ouder = Split-Path -Parent $naar
    if (-not (Test-Path -LiteralPath $ouder)) { New-Item -ItemType Directory -Force -Path $ouder | Out-Null }
    $zelfdeSchijf = ([IO.Path]::GetPathRoot([IO.Path]::GetFullPath($van)) -eq [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($naar)))
    if ($zelfdeSchijf) {
        try { [IO.Directory]::Move($van, $naar) }
        catch { throw ('Kon ' + $van + ' niet verplaatsen. Staat er een bestand open, bijvoorbeeld een clip in een speler of in Verkenner? (' + $_.Exception.Message + ')') }
        return
    }
    $robo = Join-Path $env:SystemRoot 'System32\robocopy.exe'
    & $robo $van $naar /E /MOVE /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { throw ('Verplaatsen van ' + $van + ' naar een andere schijf lukte niet (robocopy ' + $LASTEXITCODE + '). Wat al gekopieerd is, staat in ' + $naar + '.') }
}

# Alles verplaatsen. Geeft per map het resultaat; $inst wordt alleen aangepast voor mappen die echt verplaatst zijn.
function Verplaats-NaarKliplabmap($inst, [string]$KliplabMap) {
    $uit = @()
    New-Item -ItemType Directory -Force -Path $KliplabMap | Out-Null
    foreach ($m in @(Kliplab-TeVerplaatsen $inst $KliplabMap)) {
        if (-not $m.Bestaat) { $inst[$m.Sleutel] = $m.Naar; $uit += [pscustomobject]@{ Sleutel = $m.Sleutel; Van = $m.Van; Naar = $m.Naar; Gelukt = $true; Fout = '' }; continue }
        try {
            Verplaats-Map $m.Van $m.Naar
            $inst[$m.Sleutel] = $m.Naar
            $uit += [pscustomobject]@{ Sleutel = $m.Sleutel; Van = $m.Van; Naar = $m.Naar; Gelukt = $true; Fout = '' }
        } catch {
            $uit += [pscustomobject]@{ Sleutel = $m.Sleutel; Van = $m.Van; Naar = $m.Naar; Gelukt = $false; Fout = $_.Exception.Message }
        }
    }
    return $uit
}

# De Clip-poster kan een eigen clipsmap hebben (ouder dan Kliplab 1.5). Wijst die naar de oude plek, zet hem dan om.
function Zet-PosterClipsmap([string]$oud, [string]$nieuw, [string]$CfgBestand = (Join-Path (Join-Path $env:APPDATA 'ClipPoster') 'config.json')) {
    if (-not (Test-Path -LiteralPath $CfgBestand)) { return $false }
    try { $c = [IO.File]::ReadAllText($CfgBestand, [Text.Encoding]::UTF8) | ConvertFrom-Json } catch { return $false }
    if (-not [string]$c.ClipsMap -or -not (Zelfde-Pad ([string]$c.ClipsMap) $oud)) { return $false }
    $c.ClipsMap = $nieuw
    $c | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $CfgBestand -Encoding UTF8
    return $true
}
