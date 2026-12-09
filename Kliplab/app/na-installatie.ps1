# Kliplab - na de installatie
# Zet de oude losse onderdelen om naar de geinstalleerde app. Er wordt niets verwijderd behalve
# de oude snelkoppeling "Stream-app" die eerder voor Kliplab is gemaakt.
param([string]$Map)
$log = Join-Path $env:TEMP 'kliplab-installatie.txt'
function Log([string]$t) { try { Add-Content -LiteralPath $log -Value ((Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + '  ' + $t) } catch { } }
$exe = Join-Path $Map 'Kliplab.exe'
$app = Join-Path $Map 'app'
Log ('Installatie in ' + $Map)

# 1. Oude clip-hulp stoppen (de nieuwe start hieronder)
try {
    $oud = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*clip-hulp.ps1*' })
    foreach ($p in $oud) {
        $ouder = Get-CimInstance Win32_Process -Filter ("ProcessId=" + $p.ParentProcessId) -ErrorAction SilentlyContinue
        Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
        if ($ouder -and $ouder.Name -eq 'cmd.exe' -and $ouder.CommandLine -like '*clip-hulp*') { Stop-Process -Id $ouder.ProcessId -Force -ErrorAction SilentlyContinue }
        Log ('Oude clip-hulp gestopt: ' + $p.ProcessId)
    }
    # ook het oude Stream-app-venster sluiten
    foreach ($p in @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*Hele streams\Hulp\Stream-app.ps1*' -or $_.CommandLine -like ('*' + $app + '\Stream-app.ps1*') })) {
        Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue; Log 'Oud Stream-app-venster gesloten.'
    }
} catch { Log ('Stoppen: ' + $_.Exception.Message) }
Start-Sleep -Seconds 1

# 2. Opstarten met de computer: naar Kliplab.exe /achtergrond
try {
    $lnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'Kliplab clip-hulp.lnk'
    $oud = Join-Path ([Environment]::GetFolderPath('Startup')) 'Clip-hulp PlayingParentsNL.lnk'
    if (Test-Path -LiteralPath $oud) { Remove-Item -LiteralPath $oud -ErrorAction SilentlyContinue }
    $s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
    $s.TargetPath = $exe; $s.Arguments = '/achtergrond'; $s.WorkingDirectory = $app
    $s.WindowStyle = 7; $s.IconLocation = $exe + ',0'; $s.Description = 'Kliplab clip-hulp'; $s.Save()
    Log 'Opstarten met de computer ingesteld.'
} catch { Log ('Opstarten: ' + $_.Exception.Message) }

# 3. Automatisch posten laten wijzen naar de geinstalleerde Kliplab (en de taak de naam 'Kliplab automatisch posten' geven)
try {
    . (Join-Path $app 'kliplab-namen.ps1')
    if (Zet-TaakOm) { Log ('Taak hernoemd naar ' + $KliplabTaaknaam + '.') }
    $taak = Get-ScheduledTask -TaskName $KliplabTaaknaam -ErrorAction Stop
    $nieuw = Join-Path $app 'ClipPoster.ps1'
    $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Auto' -f $nieuw) -WorkingDirectory $app
    Set-ScheduledTask -TaskName $KliplabTaaknaam -TaskPath $taak.TaskPath -Action $act | Out-Null
    Log 'Automatisch posten wijst nu naar de geinstalleerde Kliplab.'
} catch { Log ('Automatisch posten: niet aangepast (' + $_.Exception.Message + ')') }

# 4. Oude snelkoppeling "Stream-app" op het bureaublad weghalen (alleen die van Kliplab zelf)
try {
    $oudLnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Stream-app.lnk'
    if (Test-Path -LiteralPath $oudLnk) {
        $o = (New-Object -ComObject WScript.Shell).CreateShortcut($oudLnk)
        if ($o.Arguments -like '*Hele streams\Hulp\Stream-app.ps1*') { Remove-Item -LiteralPath $oudLnk; Log 'Oude snelkoppeling Stream-app weggehaald.' }
    }
} catch { Log ('Snelkoppeling: ' + $_.Exception.Message) }

# 5. Taakbalk: al vastgezette snelkoppelingen naar Kliplab.exe krijgen het app-ID van Kliplab (nieuwe maakt de installer zo)
try {
    . (Join-Path $app 'kliplab-taakbalk.ps1')
    $n = Kliplab-TaakbalkSnelkoppelingen $exe
    Log ('Taakbalk: ' + $n + ' snelkoppeling(en) bijgewerkt.')
} catch { Log ('Taakbalk: ' + $_.Exception.Message) }

# 6. Clip-hulp starten vanuit de app
try { Start-Process -FilePath $exe -ArgumentList '/achtergrond' -WorkingDirectory $app; Log 'Clip-hulp gestart.' } catch { Log ('Starten: ' + $_.Exception.Message) }
Log 'Klaar.'
