# Opent Kliplab met testmappen en een nagebootste OBS op een Windows-pc, maakt van elke pagina een
# schermafbeelding en sluit weer. Gebruikt door GitHub Actions. Uitvoer: map "schermafbeeldingen".
# Gebruik:  powershell -NoProfile -STA -ExecutionPolicy Bypass -File tests\Maak-Kliplab-Schermafbeeldingen.ps1
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$uit = Join-Path $repo 'schermafbeeldingen'
New-Item -ItemType Directory -Force $uit | Out-Null
$root = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-scherm'
Remove-Item -Recurse -Force $root -ErrorAction SilentlyContinue
$py = if (Get-Command python3 -ErrorAction SilentlyContinue) { 'python3' } else { 'python' }
& $py (Join-Path $PSScriptRoot 'maak_testmappen.py') $root | Out-Null
$poster = Join-Path $root 'AppData\ClipPoster'
New-Item -ItemType Directory -Force $poster | Out-Null
'{"Versie":5,"Privacy":"public","Ingesteld":true,"KanaalNaam":"playingparentsnl","Rotatie":["GTA 6","Arma Reforger"]}' | Set-Content -LiteralPath (Join-Path $poster 'config.json') -Encoding UTF8

# Eigen APPDATA voor Kliplab, met ingevulde instellingen en een OBS-installatie zoals op de stream-pc.
$appdata = Join-Path $root 'Roaming'
$kcfg = Join-Path $appdata 'Kliplab'
New-Item -ItemType Directory -Force $kcfg | Out-Null
$videos = Join-Path $root 'Videos'
[ordered]@{
    Namen = 'Sam & Lisa'; Kanaal = 'playingparentsnl'; Games = @('GTA 6', 'Arma Reforger')
    OpnameMap = $videos; DataMap = (Join-Path $videos 'Hele streams'); AiMap = (Join-Path $videos 'AI-clips')
    F9Map = (Join-Path $videos 'F9-clips'); SocialsMap = (Join-Path $root 'Desktop\Clips voor socials')
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $kcfg 'instellingen.json') -Encoding UTF8
$obs = Join-Path $appdata 'obs-studio'
New-Item -ItemType Directory -Force (Join-Path $obs 'basic\profiles\Stream'), (Join-Path $obs 'plugin_config\obs-websocket') | Out-Null
"[Basic]`r`nProfile=Stream`r`nProfileDir=Stream`r`n" | Set-Content -LiteralPath (Join-Path $obs 'user.ini') -Encoding UTF8
"[Output]`r`nMode=Simple`r`n`r`n[SimpleOutput]`r`nFilePath=$($videos.Replace('\', '/'))`r`nRecRB=true`r`n" | Set-Content -LiteralPath (Join-Path $obs 'basic\profiles\Stream\basic.ini') -Encoding UTF8
'{"server_enabled":true,"server_port":4455,"auth_required":true,"server_password":"testwachtwoord","first_load":false}' | Set-Content -LiteralPath (Join-Path $obs 'plugin_config\obs-websocket\config.json') -Encoding UTF8

$env:APPDATA = $appdata
$env:CLIPPOSTER_TESTROOT = $root
$env:KLIPLAB_SCHERMAFBEELDINGEN = $uit
$env:KLIPLAB_GEEN_UPDATECHECK = '1'
$fout = Join-Path $uit 'kliplab-fout.txt'
$p = Start-Process powershell.exe -ArgumentList @('-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $repo 'Kliplab\app\Stream-app.ps1')) -PassThru -NoNewWindow -RedirectStandardError $fout
$null = $p.Handle
if (-not $p.WaitForExit(120000)) {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $sb = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap($sb.Width, $sb.Height)
    $gr = [System.Drawing.Graphics]::FromImage($bmp); $gr.CopyFromScreen($sb.Location, [System.Drawing.Point]::Empty, $sb.Size); $gr.Dispose()
    $bmp.Save((Join-Path $uit 'kliplab-hangen.png'), [System.Drawing.Imaging.ImageFormat]::Png)
    $p.Kill(); Write-Host 'Kliplab bleef hangen.'
    Get-Content $fout -ErrorAction SilentlyContinue | Write-Host
    exit 1
}
Get-Content $fout -ErrorAction SilentlyContinue | Write-Host
$shots = @(Get-ChildItem $uit -Filter 'kliplab-*.png')
$shots | ForEach-Object { Write-Host ('{0}  {1:N0} bytes' -f $_.Name, $_.Length) }
$fouten = @(Get-Content $fout -ErrorAction SilentlyContinue | Where-Object { $_ -like 'Fout:*' })
if ($shots.Count -ge 6 -and $p.ExitCode -eq 0 -and $fouten.Count -eq 0) { Write-Host 'Kliplab opent alle pagina''s zonder fouten.'; exit 0 }
Write-Host ('Mislukt (exitcode {0}, {1} schermafbeeldingen, {2} fouten).' -f $p.ExitCode, $shots.Count, $fouten.Count); exit 1
