# Test: staat Kliplab in de taakbalk als Kliplab (eigen app-ID, Kliplab-icoon), niet als Windows PowerShell?
# Gebruik:  powershell -NoProfile -STA -ExecutionPolicy Bypass -File tests\Taakbalk-Test.ps1 [-Exe <pad naar Kliplab.exe>] [-Schermafbeelding <png>]
# Zonder -Exe: test met een nep-Kliplab.exe in een tijdelijke map. Met -Exe (na installeren): ook de snelkoppeling in Start.
param([string]$Exe, [string]$Schermafbeelding)
$ErrorActionPreference = 'Stop'
$fouten = 0
function Check($ok, [string]$tekst) { if ($ok) { Write-Host "  OK   $tekst" } else { Write-Host "  FOUT $tekst"; $script:fouten++ } }
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$repo = Split-Path $PSScriptRoot -Parent
$app = if ($Exe) { Join-Path (Split-Path -Parent $Exe) 'app' } else { Join-Path $repo 'Kliplab\app' }
. (Join-Path $app 'kliplab-taakbalk.ps1')

Check (Kliplab-TaakbalkLaden) 'hulpcode voor de taakbalk laadt'
Check (Kliplab-TaakbalkProces) 'app-ID voor het proces gezet'
Check ([KliplabTaakbalk.Shell]::LeesProces() -eq 'FreddyDenHaan.Kliplab') ('proces heeft app-ID FreddyDenHaan.Kliplab (' + [KliplabTaakbalk.Shell]::LeesProces() + ')')

$tmp = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-taakbalktest'
Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force $tmp | Out-Null
$exeTest = $Exe
if (-not $exeTest) { $exeTest = Join-Path $tmp 'Kliplab.exe'; Copy-Item (Join-Path $env:SystemRoot 'System32\notepad.exe') $exeTest }

# Venster: ID, opnieuw starten met Kliplab.exe, naam en icoon; icoon van het venster is het Kliplab-icoon.
$form = New-Object System.Windows.Forms.Form
$form.Text = 'Kliplab'; $form.Size = '640,400'; $form.StartPosition = 'CenterScreen'
Kliplab-TaakbalkVenster $form $exeTest
$gelezen = @{}
$form.Add_Shown({
    $h = $form.Handle
    foreach ($k in @{ Id = 5; Opnieuw = 2; Icoon = 3; Naam = 4 }.GetEnumerator()) {
        try { $gelezen[$k.Key] = [KliplabTaakbalk.Shell]::LeesVenster($h, [uint32]$k.Value) } catch { $gelezen[$k.Key] = 'fout: ' + $_.Exception.Message }
    }
    $t = New-Object System.Windows.Forms.Timer; $t.Interval = 2500
    $t.Add_Tick({
        $t.Stop()
        if ($Schermafbeelding) {
            try {
                $sb = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
                $bmp = New-Object System.Drawing.Bitmap($sb.Width, $sb.Height)
                $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($sb.Location, [System.Drawing.Point]::Empty, $sb.Size); $g.Dispose()
                New-Item -ItemType Directory -Force (Split-Path -Parent $Schermafbeelding) | Out-Null
                $bmp.Save($Schermafbeelding, [System.Drawing.Imaging.ImageFormat]::Png); Write-Host "  schermafbeelding: $Schermafbeelding"
            } catch { Write-Host ('  (geen schermafbeelding: ' + $_.Exception.Message + ')') }
        }
        $form.Close()
    }.GetNewClosure())
    $t.Start()
}.GetNewClosure())
[void]$form.ShowDialog()
Check ($gelezen.Id -eq 'FreddyDenHaan.Kliplab') ('venster heeft app-ID (' + $gelezen.Id + ')')
Check ($gelezen.Opnieuw -eq ('"' + $exeTest + '"')) ('vastzetten start Kliplab.exe (' + $gelezen.Opnieuw + ')')
Check ($gelezen.Naam -eq 'Kliplab') ('naam bij vastzetten is Kliplab (' + $gelezen.Naam + ')')
Check ($gelezen.Icoon -eq ($exeTest + ',0')) ('icoon bij vastzetten komt uit Kliplab.exe (' + $gelezen.Icoon + ')')
Check ($form.Icon -and $form.Icon.Width -gt 0) 'venster heeft het Kliplab-icoon'

# Oude snelkoppeling (zonder app-ID) wordt bijgewerkt; die met argumenten (/achtergrond) niet.
$sh = New-Object -ComObject WScript.Shell
$oud = Join-Path $tmp 'Kliplab.lnk'; $s = $sh.CreateShortcut($oud); $s.TargetPath = $exeTest; $s.Save()
$bg = Join-Path $tmp 'Kliplab clip-hulp.lnk'; $s = $sh.CreateShortcut($bg); $s.TargetPath = $exeTest; $s.Arguments = '/achtergrond'; $s.Save()
Check (-not [KliplabTaakbalk.Shell]::LeesSnelkoppeling($oud)) 'oude snelkoppeling heeft nog geen app-ID'
$bewaar = $env:APPDATA
$env:APPDATA = $tmp; $pinMap = Join-Path $tmp 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar'
New-Item -ItemType Directory -Force $pinMap | Out-Null; Move-Item $oud $pinMap; Move-Item $bg $pinMap
$n = Kliplab-TaakbalkSnelkoppelingen $exeTest
$env:APPDATA = $bewaar
Check ([KliplabTaakbalk.Shell]::LeesSnelkoppeling((Join-Path $pinMap 'Kliplab.lnk')) -eq 'FreddyDenHaan.Kliplab') 'vastgezette snelkoppeling kreeg het app-ID'
Check ($sh.CreateShortcut((Join-Path $pinMap 'Kliplab.lnk')).TargetPath -eq $exeTest) 'snelkoppeling wijst nog steeds naar Kliplab.exe'
Check (-not [KliplabTaakbalk.Shell]::LeesSnelkoppeling((Join-Path $pinMap 'Kliplab clip-hulp.lnk'))) 'clip-hulp-snelkoppeling (/achtergrond) niet aangepast'

if ($Exe) {
    # Na installeren: de snelkoppeling in Start moet hetzelfde app-ID hebben (Inno Setup, AppUserModelID).
    $start = Join-Path ([Environment]::GetFolderPath('Programs')) 'Kliplab.lnk'
    $log = Join-Path $env:TEMP 'kliplab-installatie.txt'
    if (Test-Path $log) { Write-Host '  na-installatie:'; Get-Content $log | ForEach-Object { Write-Host ('    ' + $_) } }
    Check ((Test-Path $start) -and [KliplabTaakbalk.Shell]::LeesSnelkoppeling($start) -eq 'FreddyDenHaan.Kliplab') ('Startmenu-snelkoppeling heeft app-ID (' + $(try { [KliplabTaakbalk.Shell]::LeesSnelkoppeling($start) } catch { $_.Exception.Message }) + ')')
}
if ($Exe) {
    # Het echte Kliplab starten (zoals vanuit Start) en het venster in de taakbalk bekijken.
    Add-Type -Namespace TaakTest -Name W -MemberDefinition @'
public delegate bool Cb(IntPtr h, IntPtr l);
[DllImport("user32.dll")] public static extern bool EnumWindows(Cb cb, IntPtr l);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, System.Text.StringBuilder s, int n);
'@
    $voor = @(Get-Process powershell -ErrorAction SilentlyContinue | ForEach-Object Id)
    Start-Process $Exe -WorkingDirectory (Split-Path -Parent $Exe)
    $gevonden = $null; $klaar = (Get-Date).AddSeconds(60)
    while (-not $gevonden -and (Get-Date) -lt $klaar) {
        Start-Sleep -Milliseconds 700
        $nieuw = @(Get-Process powershell -ErrorAction SilentlyContinue | Where-Object { $voor -notcontains $_.Id } | ForEach-Object Id)
        $lijst = New-Object System.Collections.ArrayList
        [void][TaakTest.W]::EnumWindows({ param($h, $l)
            $p = [uint32]0; [void][TaakTest.W]::GetWindowThreadProcessId($h, [ref]$p)
            if ($nieuw -contains [int]$p -and [TaakTest.W]::IsWindowVisible($h)) { [void]$lijst.Add($h) }
            return $true }, [IntPtr]::Zero)
        foreach ($h in $lijst) {
            $sb = New-Object System.Text.StringBuilder 256; [void][TaakTest.W]::GetWindowTextW($h, $sb, 256)
            $id = try { [KliplabTaakbalk.Shell]::LeesVenster($h, 5) } catch { 'fout: ' + $_.Exception.Message }
            Write-Host ('  venster van Kliplab: "' + $sb + '", app-ID: ' + $id)
            if ($id -eq 'FreddyDenHaan.Kliplab') { $gevonden = $h }
        }
    }
    Check ($null -ne $gevonden) 'geinstalleerde Kliplab: venster staat in de taakbalk met het app-ID van Kliplab'
    if ($Schermafbeelding) {
        Start-Sleep -Seconds 2
        try {
            $sb = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
            $bmp = New-Object System.Drawing.Bitmap($sb.Width, $sb.Height)
            $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($sb.Location, [System.Drawing.Point]::Empty, $sb.Size); $g.Dispose()
            $bmp.Save(($Schermafbeelding -replace '\.png$', '-app.png'), [System.Drawing.Imaging.ImageFormat]::Png)
        } catch { }
    }
    Get-Process powershell -ErrorAction SilentlyContinue | Where-Object { $voor -notcontains $_.Id } | Stop-Process -Force -ErrorAction SilentlyContinue
}
Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
if ($fouten) { Write-Host "$fouten fout(en)."; exit 1 } else { Write-Host 'Taakbalk: alles in orde.'; exit 0 }
