# Kliplab - bij het verwijderen. Je opnames, clips en instellingen blijven staan.
param([string]$Map)
$app = Join-Path $Map 'app'
try {
    foreach ($p in @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like ('*' + $app + '*') })) {
        Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
    }
} catch { }
# Het spraakcommando: stoppen met luisteren, en de opgehaalde onderdelen weg (spraak.ps1 zet ze in deze map).
try {
    foreach ($p in @(Get-CimInstance Win32_Process -Filter "Name='python.exe' OR Name='pythonw.exe'" | Where-Object { $_.CommandLine -like ('*' + $app + '\spraak.py*') })) {
        Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
    }
    $spraak = Join-Path $env:LOCALAPPDATA 'Kliplab\spraak'
    if (Test-Path -LiteralPath $spraak) { Start-Sleep -Milliseconds 500; Remove-Item -LiteralPath $spraak -Recurse -Force -ErrorAction SilentlyContinue }
} catch { }
foreach ($lnk in @((Join-Path ([Environment]::GetFolderPath('Startup')) 'Kliplab clip-hulp.lnk'), (Join-Path ([Environment]::GetFolderPath('Startup')) 'Clip-hulp PlayingParentsNL.lnk'))) {
try {
    if (Test-Path -LiteralPath $lnk) {
        $s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
        if ($s.TargetPath -like ($Map + '*')) { Remove-Item -LiteralPath $lnk }
    }
} catch { }
}
foreach ($tn in @('Kliplab automatisch posten', 'Clip-poster automatisch')) {   # nieuwe en oude naam
    try {
        $taak = Get-ScheduledTask -TaskName $tn -ErrorAction Stop
        if (($taak.Actions | ForEach-Object { $_.Arguments }) -like ('*' + $app + '*')) {
            Unregister-ScheduledTask -TaskName $tn -Confirm:$false
        }
    } catch { }
}
