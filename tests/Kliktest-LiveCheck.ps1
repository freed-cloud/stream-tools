# Kliktest voor de Live-check (StreamCheck.ps1) op Windows PowerShell 5.1: het echte venster, de knop Check alles, en de
# regels over titel, categorie en labels op Twitch. De Kliplab-server draait op deze pc met een nep-Twitch erachter
# (server/test/nep-twitch-server.mjs, Node nodig). Maakt een schermafbeelding.
# Gebruik:  powershell -NoProfile -STA -ExecutionPolicy Bypass -File tests\Kliktest-LiveCheck.ps1
$ErrorActionPreference = 'Stop'
$testRepo = Split-Path $PSScriptRoot -Parent
$testScherm = Join-Path $testRepo 'schermafbeeldingen'
New-Item -ItemType Directory -Force $testScherm | Out-Null
$script:testFouten = 0
function Check([bool]$ok, [string]$wat) { if ($ok) { Write-Host "OK    $wat" } else { Write-Host "FOUT  $wat"; $script:testFouten++ } }

$node = Start-Process node -ArgumentList @((Join-Path $testRepo 'server\test\nep-twitch-server.mjs'), 18788) -PassThru -NoNewWindow `
    -RedirectStandardOutput (Join-Path $env:TEMP 'nep-twitch-uit.txt') -RedirectStandardError (Join-Path $env:TEMP 'nep-twitch-fout.txt')
$oudAppData = $env:APPDATA; $oudServer = $env:KLIPLAB_SERVER
try {
    $env:KLIPLAB_SERVER = 'http://127.0.0.1:18788'
    $klaar = $false
    for ($i = 0; $i -lt 60 -and -not $klaar; $i++) {
        Start-Sleep -Milliseconds 250
        try { $klaar = [bool](Invoke-RestMethod -TimeoutSec 2 -Uri ($env:KLIPLAB_SERVER + '/twitch/kanaal?login=testkanaal')).gevonden } catch { }
    }
    if (-not $klaar) { throw ('nep-Twitch-server start niet: ' + (Get-Content (Join-Path $env:TEMP 'nep-twitch-fout.txt') -Raw -ErrorAction SilentlyContinue)) }

    # Eigen, lege gegevensmap: Twitch is een bestemming en de kanaalnaam is ingevuld.
    $env:APPDATA = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-kliktest-livecheck'
    Remove-Item -Recurse -Force $env:APPDATA -ErrorAction SilentlyContinue
    $testMap = Join-Path $env:APPDATA 'Kliplab\Live-check'
    New-Item -ItemType Directory -Force $testMap | Out-Null
    '{"Kanaal":"testkanaal"}' | Set-Content (Join-Path $env:APPDATA 'Kliplab\instellingen.json') -Encoding UTF8
    '{"Platforms":["Twitch"]}' | Set-Content (Join-Path $testMap 'config.json') -Encoding UTF8

    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $script:testKlaar = $false
    $testKlok = New-Object System.Windows.Forms.Timer
    $testKlok.Interval = 1000
    $testKlok.Add_Tick({
        $testKlok.Stop()
        try {
            $btnCheck.PerformClick()
            $een = @($script:Results)
            $een | ForEach-Object { Write-Host ('      ' + $_.Level + '  ' + $_.Name) }
            Check (@($een | Where-Object { $_.Level -eq 'WARN' -and $_.Name -eq 'Twitch: steeds dezelfde titel' }).Count -eq 1) 'zelfde titel: waarschuwing in het venster'
            Check (@($een | Where-Object { $_.Level -eq 'INFO' -and $_.Name -eq 'Twitch-categorie' }).Count -eq 1) 'categorie in het venster'
            Check (@($een | Where-Object { $_.Level -eq 'WARN' -and $_.Name -eq 'Twitch-label: drugs, alcohol of tabak en geweld' }).Count -eq 1) 'labels: waarschuwing in het venster'
            # Geen enkele tekst afgeknipt
            foreach ($rij in $list.Controls) { foreach ($l in $rij.Controls) {
                $nodig = [System.Windows.Forms.TextRenderer]::MeasureText($l.Text, $l.Font, (New-Object System.Drawing.Size($l.Width, 0)), [System.Windows.Forms.TextFormatFlags]::WordBreak)
                if ($nodig.Height -gt $l.Height) { Check $false ('tekst past niet: ' + $l.Text) }
            } }
            $doel = @($list.Controls | Where-Object { $_.Controls[1].Text -like 'Twitch-label*' })[0]
            $list.ScrollControlIntoView($doel); $form.Refresh(); [System.Windows.Forms.Application]::DoEvents()
            $bmp = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
            $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height)))
            $bmp.Save((Join-Path $testScherm 'live-check-twitch.png'), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
            # Nog een keer: de labels zijn nu bekend, de titel is nog steeds hetzelfde.
            $btnCheck.PerformClick()
            Check (@($script:Results | Where-Object { $_.Level -eq 'INFO' -and $_.Name -like 'Twitch-label*' }).Count -eq 1) 'tweede keer: label is een mededeling'
            Check (@($script:Results | Where-Object { $_.Level -eq 'WARN' -and $_.Name -eq 'Twitch: steeds dezelfde titel' }).Count -eq 1) 'tweede keer: titel blijft een waarschuwing'
            # Server zonder antwoord: de Live-check draait gewoon door, zonder Twitch-regels.
            Stop-Process -Id $node.Id -Force; $node.WaitForExit()
            $btnCheck.PerformClick()
            Check (-not @($script:Results | Where-Object { $_.Name -match '^Twitch(-|: (steeds|geen))' }).Count) 'geen antwoord van de server: geen Twitch-regels'
            Check (-not @($script:Results | Where-Object { $_.Name -eq 'Onverwachte fout' }).Count -and @($script:Results).Count -gt 3) 'de rest van de Live-check werkt dan gewoon'
            $script:testKlaar = $true
        } catch { Check $false ('fout in de test: ' + $_.Exception.Message + ' ' + $_.InvocationInfo.PositionMessage) }
        finally { $form.Close() }
    })
    $testKlok.Start()
    . (Join-Path $testRepo 'Kliplab\app\StreamCheck.ps1')
    Check $script:testKlaar 'de test is helemaal doorlopen'
} finally {
    if (-not $node.HasExited) { Stop-Process -Id $node.Id -Force -ErrorAction SilentlyContinue }
    $env:APPDATA = $oudAppData; $env:KLIPLAB_SERVER = $oudServer
}
if ($script:testFouten) { Write-Host "$($script:testFouten) fout(en)."; exit 1 }
Write-Host 'Live-check: titel en labels van Twitch in orde.'; exit 0
