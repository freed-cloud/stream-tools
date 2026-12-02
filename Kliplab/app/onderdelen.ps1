# Kliplab - gedeelde hulpjes voor Stream-app, clip-hulp, maak-staand en installeer-zoeker.
# Waar staan de mappen standaard, en waar staan ffmpeg en Python op deze pc?

# Standaardmappen. Nieuwe gebruikers: alles bij elkaar in Video's\Kliplab.
# Wie Kliplab al gebruikte (map Video's\Hele streams bestaat), houdt de oude plekken.
function Kliplab-Standaardmappen {
    $v = [Environment]::GetFolderPath('MyVideos')
    if (Test-Path -LiteralPath (Join-Path $v 'Hele streams')) {
        return [ordered]@{
            OpnameMap  = $v
            DataMap    = (Join-Path $v 'Hele streams')
            AiMap      = (Join-Path $v 'AI-clips')
            F9Map      = (Join-Path $v 'F9-clips')
            SocialsMap = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Clips voor socials')
        }
    }
    $k = Join-Path $v 'Kliplab'
    return [ordered]@{
        OpnameMap  = $v
        DataMap    = (Join-Path $k 'Werkbestanden')
        AiMap      = (Join-Path $k 'AI-clips')
        F9Map      = (Join-Path $k 'F9-clips')
        SocialsMap = (Join-Path $k 'Clips voor socials')
    }
}

# Map waar Kliplab zelf ffmpeg neerzet als winget er niet is.
$KliplabFfmpegMap = Join-Path $env:LOCALAPPDATA 'Kliplab\ffmpeg'

# ffmpeg.exe zoeken: naast Kliplab zelf, eigen Kliplab-map, PATH, of de map van winget. Geeft het volledige pad of $null.
$KliplabAppMap = $PSScriptRoot
function Zoek-Ffmpeg {
    $naast = Join-Path $KliplabAppMap 'ffmpeg.exe'
    if (Test-Path -LiteralPath $naast) { return $naast }
    $eigen = @(Get-ChildItem -LiteralPath $KliplabFfmpegMap -Recurse -Filter 'ffmpeg.exe' -File -ErrorAction SilentlyContinue | Select-Object -First 1)
    if ($eigen.Count -gt 0) { return $eigen[0].FullName }
    $cmd = Get-Command ffmpeg.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    foreach ($r in @((Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links'), (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'))) {
        if (Test-Path -LiteralPath $r) {
            $f = Get-ChildItem -LiteralPath $r -Recurse -Filter 'ffmpeg.exe' -File -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($f) { return $f.FullName }
        }
    }
    return $null
}
# ffprobe.exe staat altijd naast ffmpeg.exe. Bij een winget-snelkoppeling (Links) ook ernaast.
function Zoek-Ffprobe([string]$ffmpeg) {
    if (-not $ffmpeg) { return $null }
    $p = Join-Path (Split-Path -Parent $ffmpeg) 'ffprobe.exe'
    if (Test-Path -LiteralPath $p) { return $p }
    return $null
}

# Mogelijke python.exe-bestanden op deze pc (nieuwste eerst).
function Python-Kandidaten {
    $k = @()
    $k += @(Get-ChildItem -LiteralPath (Join-Path $env:LOCALAPPDATA 'Python') -Directory -Filter 'pythoncore-3*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending | ForEach-Object { Join-Path $_.FullName 'python.exe' })
    $k += @(Get-ChildItem -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\Python') -Directory -Filter 'Python3*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending | ForEach-Object { Join-Path $_.FullName 'python.exe' })
    $k += @(Get-Command python.exe -All -ErrorAction SilentlyContinue | ForEach-Object { $_.Source })
    return @($k | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique)
}
