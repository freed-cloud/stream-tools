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

function Draai([string]$naam, [string]$appdata, [string]$testRoot) {
    New-Item -ItemType Directory -Force $appdata | Out-Null
    $uit = Join-Path $basis "$naam.txt"
    $env:APPDATA = $appdata
    $env:KLIPLAB_ROOKTEST = $uit
    $env:KLIPLAB_GEEN_UPDATECHECK = '1'
    $env:CLIPPOSTER_TESTROOT = $testRoot
    $p = Start-Process powershell.exe -ArgumentList @('-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', $stream) -PassThru -NoNewWindow -RedirectStandardError (Join-Path $basis "$naam-stderr.txt")
    $null = $p.Handle
    if (-not $p.WaitForExit(180000)) { $p.Kill(); Write-Host "[$naam] Kliplab bleef hangen (misschien een melding die op een klik wacht)."; return $false }
    $tekst = Get-Content $uit -Raw -ErrorAction SilentlyContinue
    $err = Get-Content (Join-Path $basis "$naam-stderr.txt") -Raw -ErrorAction SilentlyContinue
    Write-Host "[$naam] exitcode $($p.ExitCode)"; Write-Host $tekst
    if ($err) { Write-Host "[$naam] stderr: $err" }
    return ($p.ExitCode -eq 0 -and $tekst -match '(?m)^OK\s*$' -and $tekst -notmatch 'FOUT')
}

$ok1 = Draai 'nieuwe-gebruiker' (Join-Path $basis 'appdata1') ''
# Bestaande gebruiker: instellingen met de testmappen en een ingevulde Clip-poster.
$ad2 = Join-Path $basis 'appdata2'
New-Item -ItemType Directory -Force (Join-Path $ad2 'Kliplab'), (Join-Path $ad2 'ClipPoster') | Out-Null
@{ Namen = 'Test'; Kanaal = 'playingparentsnl'; OpnameMap = (Join-Path $testroot 'Videos'); DataMap = (Join-Path $basis 'data')
   SocialsMap = (Join-Path $testroot 'Desktop\Clips voor socials'); OpnieuwGevraagd = '1.6' } | ConvertTo-Json | Set-Content (Join-Path $ad2 'Kliplab\instellingen.json') -Encoding UTF8
'{"Versie":4,"Privacy":"public","KanaalId":"UCtest","KanaalNaam":"playingparentsnl"}' | Set-Content (Join-Path $ad2 'ClipPoster\config.json') -Encoding UTF8
$ok2 = Draai 'met-clips' $ad2 $testroot

if ($ok1 -and $ok2) { Write-Host 'Kliplab: alle pagina''s openen zonder fouten.'; exit 0 } else { Write-Host 'Kliplab-rooktest mislukt.'; exit 1 }
