# Kliplab - bij het verwijderen. Je opnames, clips en instellingen blijven staan.
param([string]$Map)
$app = Join-Path $Map 'app'
try {
    foreach ($p in @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like ('*' + $app + '*') })) {
        Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
    }
} catch { }
foreach ($lnk in @((Join-Path ([Environment]::GetFolderPath('Startup')) 'Kliplab clip-hulp.lnk'), (Join-Path ([Environment]::GetFolderPath('Startup')) 'Clip-hulp PlayingParentsNL.lnk'))) {
try {
    if (Test-Path -LiteralPath $lnk) {
        $s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
        if ($s.TargetPath -like ($Map + '*')) { Remove-Item -LiteralPath $lnk }
    }
} catch { }
}
try {
    $taak = Get-ScheduledTask -TaskName 'Clip-poster automatisch' -ErrorAction Stop
    if (($taak.Actions | ForEach-Object { $_.Arguments }) -like ('*' + $app + '*')) {
        Unregister-ScheduledTask -TaskName 'Clip-poster automatisch' -Confirm:$false
    }
} catch { }
