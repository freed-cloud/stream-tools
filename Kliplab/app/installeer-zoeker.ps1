# Kliplab - onderdelen installeren: ffmpeg (clips maken) en de momenten-zoeker (Python + faster-whisper + numpy)
# Schrijft de voortgang naar %APPDATA%\Kliplab\zoeker-installatie.txt (regels STAP / KLAAR / MISLUKT).
$map = Join-Path $env:APPDATA 'Kliplab'
New-Item -ItemType Directory -Force -Path $map | Out-Null
$log = Join-Path $map 'zoeker-installatie.txt'
Set-Content -LiteralPath $log -Value 'STAP: ffmpeg zoeken' -Encoding UTF8
. (Join-Path $PSScriptRoot 'onderdelen.ps1')
function L([string]$t) { Add-Content -LiteralPath $log -Value $t -Encoding UTF8 }
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Werkt([string]$p) {
    # Python 3.11 of nieuwer (nodig voor -P)
    try {
        $pr = Start-Process -FilePath $p -ArgumentList '-E -P -c "import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)"' -WindowStyle Hidden -Wait -PassThru -ErrorAction Stop
        return ($pr.ExitCode -eq 0)
    } catch { return $false }
}
function Zoek-Python { foreach ($p in (Python-Kandidaten)) { if (Werkt $p) { return $p } }; return $null }
function Voer-Uit([string]$exe, [string]$argumenten) {
    $uit = Join-Path $env:TEMP 'kliplab-uit.txt'; $fout = Join-Path $env:TEMP 'kliplab-fout.txt'
    $pr = Start-Process -FilePath $exe -ArgumentList $argumenten -WindowStyle Hidden -Wait -PassThru -RedirectStandardOutput $uit -RedirectStandardError $fout
    foreach ($f in $uit, $fout) { if (Test-Path -LiteralPath $f) { Get-Content -LiteralPath $f | ForEach-Object { L ('  ' + $_) } } }
    return $pr.ExitCode
}

try {
    # 1. ffmpeg (nodig om clips te knippen en staand te maken)
    $ff = Zoek-Ffmpeg
    if (-not $ff -and (Get-Command winget -ErrorAction SilentlyContinue)) {
        L 'STAP: ffmpeg installeren (een paar minuten)'
        [void](Voer-Uit 'winget' 'install -e --id Gyan.FFmpeg --silent --accept-package-agreements --accept-source-agreements')
        $ff = Zoek-Ffmpeg
    }
    if (-not $ff) {
        L 'STAP: ffmpeg downloaden (ongeveer 100 MB)'
        $zip = Join-Path $env:TEMP 'kliplab-ffmpeg.zip'
        Invoke-WebRequest -Uri 'https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip' -OutFile $zip -UseBasicParsing
        L 'STAP: ffmpeg uitpakken'
        if (Test-Path -LiteralPath $KliplabFfmpegMap) { Remove-Item -LiteralPath $KliplabFfmpegMap -Recurse -Force }
        Expand-Archive -LiteralPath $zip -DestinationPath $KliplabFfmpegMap -Force
        Remove-Item -LiteralPath $zip -ErrorAction SilentlyContinue
        $ff = Zoek-Ffmpeg
    }
    if (-not $ff -or -not (Zoek-Ffprobe $ff)) { L 'MISLUKT: ffmpeg kon niet worden geinstalleerd. Controleer je internet en probeer het opnieuw.'; exit 1 }
    L ('ffmpeg: ' + $ff)

    # 2. Python en de momenten-zoeker
    L 'STAP: Python zoeken'
    $py = Zoek-Python
    if (-not $py) {
        L 'STAP: Python installeren (een paar minuten)'
        if (Get-Command winget -ErrorAction SilentlyContinue) {
            [void](Voer-Uit 'winget' 'install -e --id Python.Python.3.12 --scope user --silent --accept-package-agreements --accept-source-agreements')
            $py = Zoek-Python
        }
        if (-not $py) {
            L 'STAP: Python downloaden van python.org'
            $inst = Join-Path $env:TEMP 'python-3.12.10-amd64.exe'
            Invoke-WebRequest -Uri 'https://www.python.org/ftp/python/3.12.10/python-3.12.10-amd64.exe' -OutFile $inst -UseBasicParsing
            L 'STAP: Python installeren'
            [void](Voer-Uit $inst '/quiet InstallAllUsers=0 PrependPath=0 Include_launcher=0 Include_test=0')
            $py = Zoek-Python
        }
        if (-not $py) { L 'MISLUKT: Python kon niet worden geinstalleerd.'; exit 1 }
    }
    L ('Python: ' + $py)
    L 'STAP: Onderdelen downloaden en installeren (ongeveer 200 MB)'
    [void](Voer-Uit $py '-m ensurepip --upgrade')
    $code = Voer-Uit $py '-m pip install --upgrade --disable-pip-version-check faster-whisper numpy'
    L 'STAP: Controleren'
    $ok = Start-Process -FilePath $py -ArgumentList '-E -P -c "import faster_whisper.vad, numpy"' -WindowStyle Hidden -Wait -PassThru
    if ($ok.ExitCode -eq 0) { L 'KLAAR: alle onderdelen zijn geinstalleerd.' }
    else { L ('MISLUKT: de onderdelen werken nog niet (pip gaf code ' + $code + ').') }
} catch {
    L ('MISLUKT: ' + $_.Exception.Message)
}
