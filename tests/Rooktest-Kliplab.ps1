# Rooktest voor het Kliplab-hoofdvenster (Stream-app.ps1) op Windows: opent elke pagina op
# verschillende venstergroottes, eerst als nieuwe gebruiker en daarna met testclips, en faalt bij elke fout.
# Gebruik:  powershell -NoProfile -STA -ExecutionPolicy Bypass -File tests\Rooktest-Kliplab.ps1
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$stream = Join-Path $repo 'Kliplab\app\Stream-app.ps1'
$basis = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-rooktest'
Remove-Item -Recurse -Force $basis -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $basis | Out-Null
$py = if (Get-Command python3 -ErrorAction SilentlyContinue) { 'python3' } else { 'python' }
$testroot = Join-Path $basis 'mappen'
& $py (Join-Path $PSScriptRoot 'maak_testmappen.py') $testroot | Out-Null

function Draai([string]$naam, [string]$appdata, [string]$testRoot, [switch]$Klik) {
    New-Item -ItemType Directory -Force $appdata | Out-Null
    $uit = Join-Path $basis "$naam.txt"
    $env:APPDATA = $appdata
    # Kliktest: elke knop aanklikken en schermafbeeldingen in de map schermafbeeldingen (komen in de branch schermafbeeldingen-pr).
    $env:KLIPLAB_KLIKTEST = $(if ($Klik) { Join-Path $PSScriptRoot 'Kliktest-Kliplab.ps1' } else { '' })
    $env:KLIPLAB_SCHERMDIR = $(if ($Klik) { Join-Path $repo 'schermafbeeldingen' } else { '' })
    $env:KLIPLAB_ROOKTEST = $uit
    $env:KLIPLAB_GEEN_UPDATECHECK = '1'
    # Sinds de Kliplab-server accounts aanbiedt, vraagt Kliplab eerst om in te loggen. De test slaat dat over.
    $env:KLIPLAB_TESTROOT = $basis; $env:KLIPLAB_GEEN_ACCOUNT = '1'
    $env:CLIPPOSTER_TESTROOT = $testRoot
    $p = Start-Process powershell.exe -ArgumentList @('-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', $stream) -PassThru -NoNewWindow -RedirectStandardError (Join-Path $basis "$naam-stderr.txt")
    $null = $p.Handle
    if (-not $p.WaitForExit(600000)) { $p.Kill(); Write-Host "[$naam] Kliplab bleef hangen (misschien een melding die op een klik wacht)."; return $false }
    $tekst = Get-Content $uit -Raw -ErrorAction SilentlyContinue
    $err = Get-Content (Join-Path $basis "$naam-stderr.txt") -Raw -ErrorAction SilentlyContinue
    Write-Host "[$naam] exitcode $($p.ExitCode)"; Write-Host $tekst
    if ($err) { Write-Host "[$naam] stderr: $err" }
    return ($p.ExitCode -eq 0 -and $tekst -match '(?m)^OK\s*$' -and $tekst -notmatch '(?m)^(KLIK )?FOUT')
}

$ok1 = Draai 'nieuwe-gebruiker' (Join-Path $basis 'appdata1') ''
# Bestaande gebruiker: instellingen met de testmappen en een ingevulde Clip-poster.
$ad2 = Join-Path $basis 'appdata2'
New-Item -ItemType Directory -Force (Join-Path $ad2 'Kliplab'), (Join-Path $ad2 'ClipPoster') | Out-Null
@{ Namen = 'Test'; Kanaal = 'playingparentsnl'; OpnameMap = (Join-Path $testroot 'Videos'); DataMap = (Join-Path $basis 'data')
   AiMap = (Join-Path $testroot 'Videos\AI-clips'); Games = @('Arma Reforger', 'GTA 6', 'Fall Guys')
   SocialsMap = (Join-Path $testroot 'Desktop\Clips voor socials'); OpnieuwGevraagd = '1.6' } | ConvertTo-Json | Set-Content (Join-Path $ad2 'Kliplab\instellingen.json') -Encoding UTF8
'{"Versie":4,"Privacy":"public","KanaalId":"UCtest","KanaalNaam":"playingparentsnl"}' | Set-Content (Join-Path $ad2 'ClipPoster\config.json') -Encoding UTF8
$instPad = Join-Path $ad2 'Kliplab\instellingen.json'
$voorOpslaan = (Get-Item $instPad).LastWriteTimeUtc
$ok2 = Draai 'met-clips' $ad2 $testroot -Klik
# De kliktest klikt als laatste op Opslaan: dan moeten de instellingen opnieuw geschreven zijn, met dezelfde waarden.
$na = Get-Content $instPad -Raw | ConvertFrom-Json
if ((Get-Item $instPad).LastWriteTimeUtc -le $voorOpslaan -or $na.Kanaal -ne 'playingparentsnl' -or $na.AiMap -notlike '*AI-clips') { Write-Host 'FOUT: Opslaan op Instellingen heeft de instellingen niet goed bewaard.'; $ok2 = $false }
else { Write-Host 'Opslaan op Instellingen: instellingen bewaard.' }
$verslag = Get-Content (Join-Path $basis 'met-clips.txt') -ErrorAction SilentlyContinue
if (-not @($verslag | Where-Object { $_ -like 'KLIK *' }).Count) { Write-Host 'FOUT: de kliktest heeft niets aangeklikt.'; $ok2 = $false }
if (@($verslag | Where-Object { $_ -like 'KLIK FOUT*' }).Count) { $ok2 = $false }
if (Test-Path (Join-Path $repo 'schermafbeeldingen')) { Copy-Item (Join-Path $basis 'met-clips.txt') (Join-Path $repo 'schermafbeeldingen\kliktest-verslag.txt') }
# Wat de knoppen hebben gestart (Live-check, clip-hulp) weer stoppen.
Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -match 'StreamCheck\.ps1|clip-hulp\.ps1' } | ForEach-Object {
    Write-Host ('Gestart door een knop en nu gestopt: ' + ($_.CommandLine -replace '.*\\', ''))
    Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
}

if ($ok1 -and $ok2) { Write-Host 'Kliplab: alle pagina''s openen zonder fouten.'; exit 0 } else { Write-Host 'Kliplab-rooktest mislukt.'; exit 1 }
