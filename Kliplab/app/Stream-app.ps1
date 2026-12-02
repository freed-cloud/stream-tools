# Kliplab - van stream naar clips, op je eigen pc (versie 1.6)
# Alles van streamen in 1 venster: clip-hulp, clips kiezen, mappen, opslag en logboek.
# Verwijderen gaat altijd via de prullenbak en altijd pas na een vraag.

Add-Type -AssemblyName System.Windows.Forms, System.Drawing, Microsoft.VisualBasic
[System.Windows.Forms.Application]::EnableVisualStyles()

# Onverwachte fout: in een logboek zetten en laten zien, in plaats van stil te stoppen.
$script:foutLog = Join-Path ([Environment]::GetFolderPath('MyVideos')) 'Hele streams\Hulp\kliplab-fout.txt'
trap {
    $t = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + '  ' + $_.Exception.Message + '  (regel ' + $_.InvocationInfo.ScriptLineNumber + ')'
    try { Add-Content -LiteralPath $script:foutLog -Value $t -Encoding UTF8 } catch { }
    try { [System.Windows.Forms.MessageBox]::Show(('Kliplab kwam een fout tegen:' + [Environment]::NewLine + [Environment]::NewLine + $t), 'Kliplab') | Out-Null } catch { }
    break
}
try {
    Add-Type -Namespace Kliplab -Name Venster -ErrorAction Stop -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindowW(string c, string t);
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
'@
} catch { }

# ---------- paden ----------
$KliplabVersie = '1.6.0'
$app     = $PSScriptRoot                                           # programmabestanden

# ---------- instellingen (per gebruiker, in %APPDATA%\Kliplab) ----------
$cfgMap = Join-Path $env:APPDATA 'Kliplab'
$cfgPad = Join-Path $cfgMap 'instellingen.json'
$zoekerLog = Join-Path $cfgMap 'zoeker-installatie.txt'
function Standaard-Instellingen {
    $v = [Environment]::GetFolderPath('MyVideos')
    return [ordered]@{
        Namen      = ''
        Kanaal     = ''
        Omschrijving = ''
        Hashtags   = ''
        Watermerk  = $true
        OpnameMap  = $v
        DataMap    = (Join-Path $v 'Hele streams')
        AiMap      = (Join-Path $v 'AI-clips')
        F9Map      = (Join-Path $v 'F9-clips')
        SocialsMap = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Clips voor socials')
        Games      = @()
        ObsPad     = 'C:\Program Files\obs-studio\bin\64bit\obs64.exe'
        # Viraal (maak-staand.ps1 en de Clip-poster lezen deze ook)
        SterkeStart = $true
        Hooktekst  = $true
        Ondertitels = $true
        MinScore   = 30
        MaxSeconden = 35
        OndertitelModel = 'small'
        OpnieuwGevraagd = ''      # versie waarbij al gevraagd is of de wachtrij opnieuw gemaakt mag worden
    }
}
function Lees-Instellingen {
    $i = Standaard-Instellingen
    if (Test-Path -LiteralPath $cfgPad) {
        try {
            $j = Get-Content -LiteralPath $cfgPad -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($p in $j.PSObject.Properties) { if ($i.Contains($p.Name) -and $null -ne $p.Value) { $i[$p.Name] = $p.Value } }
        } catch { }
    }
    $i.Games = @($i.Games | Where-Object { $_ })
    return $i
}
function Bewaar-Instellingen($i) {
    New-Item -ItemType Directory -Force -Path $cfgMap | Out-Null
    ([pscustomobject]$i) | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $cfgPad -Encoding UTF8
}
$eersteKeer = -not (Test-Path -LiteralPath $cfgPad)
$Inst = Lees-Instellingen

$videos  = [string]$Inst.OpnameMap
$root    = [string]$Inst.DataMap                                      # gegevens
$hulp    = Join-Path $root 'Hulp'
New-Item -ItemType Directory -Force -Path $hulp | Out-Null
$kliplabExe = Join-Path (Split-Path -Parent $app) 'Kliplab.exe'

# Maar 1 Kliplab-venster tegelijk (Kliplab.exe zet een tweede keer het bestaande venster vooraan)
$script:vensterSlot = New-Object System.Threading.Mutex($false, 'Local\Kliplab-venster')
$vrij = $false
try { $vrij = $script:vensterSlot.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $vrij = $true }
if (-not $vrij) {
    # Er is al een Kliplab. Staat zijn venster er, zet dat dan vooraan. Na een herstart even wachten.
    $herstartVlag = Join-Path $env:APPDATA 'Kliplab\herstart.vlag'
    if (Test-Path -LiteralPath $herstartVlag) {
        Remove-Item -LiteralPath $herstartVlag -ErrorAction SilentlyContinue
        for ($w = 0; $w -lt 20 -and -not $vrij; $w++) {
            Start-Sleep -Milliseconds 250
            try { $vrij = $script:vensterSlot.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $vrij = $true }
        }
    }
    if (-not $vrij) {
        $h = [IntPtr]::Zero
        try { $h = [Kliplab.Venster]::FindWindowW($null, 'Kliplab') } catch { }
        if ($h -ne [IntPtr]::Zero) { [void][Kliplab.Venster]::ShowWindow($h, 9); [void][Kliplab.Venster]::SetForegroundWindow($h); exit 0 }
        # Geen venster te zien: toch openen (zonder slot).
    }
}
$geluid  = Join-Path $root 'Geluid'
$knippen = Join-Path $root 'Knippen'
$aiMap   = [string]$Inst.AiMap
$f9Map   = [string]$Inst.F9Map
$socials = [string]$Inst.SocialsMap
$posten  = Join-Path $socials 'Vandaag posten'
$logboek = Join-Path $hulp 'clip-hulp-logboek.txt'
$kortLijst = Join-Path $hulp 'korte-opnames.txt'
$startBat  = Join-Path $root 'Start clip-hulp.bat'
$opstartLnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'Kliplab clip-hulp.lnk'
# Oude naam van de opstart-snelkoppeling (Kliplab 1.2 en eerder): een keer omzetten naar de nieuwe naam.
$oudeOpstartLnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'Clip-hulp PlayingParentsNL.lnk'
if (Test-Path -LiteralPath $oudeOpstartLnk) {
    try { if (Test-Path -LiteralPath $opstartLnk) { Remove-Item -LiteralPath $oudeOpstartLnk } else { Move-Item -LiteralPath $oudeOpstartLnk -Destination $opstartLnk } } catch { }
}
$clipHulpPs = Join-Path $app 'clip-hulp.ps1'
$toolsMap  = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Stream-tools'
$posterApp = Join-Path $env:APPDATA 'ClipPoster'
$checkApp  = Join-Path $env:APPDATA 'StreamCheck'
$opnamePatroon = '^\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}\.(mp4|mkv|mov|flv|ts)$'
$VINK = [string][char]0x2713

# ---------- kleuren en letters (stijl Nachtstudio) ----------
function Kleur([string]$hex) { return [System.Drawing.ColorTranslator]::FromHtml($hex) }
$cAchter  = Kleur '#0B0C0F'
$cZij     = Kleur '#0F1115'
$cKaart   = Kleur '#15171C'
$cKaart2  = Kleur '#1A1D23'
$cRand    = Kleur '#2A2F38'
$cTekst   = Kleur '#F2F4F7'
$cZacht   = Kleur '#A9B1BE'
$cAccent  = Kleur '#C8F560'
$cAccentD = Kleur '#232A14'
$cRood    = Kleur '#FF8A7A'
$cPaars   = Kleur '#A78BFA'
$fBasis   = New-Object System.Drawing.Font('Segoe UI', 10)
$fKlein   = New-Object System.Drawing.Font('Segoe UI', 9)
$fVet     = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
$fKop     = New-Object System.Drawing.Font('Segoe UI Semibold', 13)
$fTitel   = New-Object System.Drawing.Font('Segoe UI Semibold', 22)
$fGroot   = New-Object System.Drawing.Font('Segoe UI Semibold', 16)
$bKop     = New-Object System.Drawing.SolidBrush($cKaart2)

# ---------- hulpfuncties ----------
function Vraag([string]$tekst) {
    return [System.Windows.Forms.MessageBox]::Show($tekst, 'Kliplab', 'YesNo', 'Question') -eq 'Yes'
}
function Meld([string]$tekst) {
    [System.Windows.Forms.MessageBox]::Show($tekst, 'Kliplab', 'OK', 'Information') | Out-Null
}
function Naar-Prullenbak([string]$pad) {
    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($pad, 'OnlyErrorDialogs', 'SendToRecycleBin')
}
function Open-Map([string]$pad) {
    if (-not (Test-Path -LiteralPath $pad)) { New-Item -ItemType Directory -Force -Path $pad | Out-Null }
    Start-Process explorer.exe -ArgumentList ('"' + $pad + '"')
}
function Vrije-Pad([string]$map, [string]$naam) {
    $doel = Join-Path $map $naam
    $basis = [IO.Path]::GetFileNameWithoutExtension($naam); $ext = [IO.Path]::GetExtension($naam); $i = 2
    while (Test-Path -LiteralPath $doel) { $doel = Join-Path $map ($basis + ' (' + $i + ')' + $ext); $i++ }
    return $doel
}
function Vrij-GB {
    try { return [math]::Round((Get-PSDrive -Name $videos.Substring(0, 1)).Free / 1GB) } catch { return $null }
}

# ---------- clip-hulp ----------
function Clip-Hulp-Processen {
    try {
        return @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" -ErrorAction Stop |
            Where-Object { $_.CommandLine -like '*clip-hulp.ps1*' })
    } catch { return @() }
}
function Clip-Hulp-Draait {
    $m = $null
    try { if ([System.Threading.Mutex]::TryOpenExisting('Local\Kliplab-ClipHulp', [ref]$m)) { $m.Dispose(); return $true } } catch { }
    return ((Clip-Hulp-Processen).Count -gt 0)
}
function Start-ClipHulp {
    if (Clip-Hulp-Draait) { return }
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    Start-Process -FilePath $ps -WorkingDirectory $app -WindowStyle Hidden `
        -ArgumentList ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $clipHulpPs + '"')
}
function Stop-ClipHulp {
    foreach ($p in (Clip-Hulp-Processen)) {
        $ouder = Get-CimInstance Win32_Process -Filter ("ProcessId=" + $p.ParentProcessId) -ErrorAction SilentlyContinue
        Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
        if ($ouder -and $ouder.Name -eq 'cmd.exe' -and $ouder.CommandLine -like '*clip-hulp*') {
            Stop-Process -Id $ouder.ProcessId -Force -ErrorAction SilentlyContinue
        }
    }
}
function Zet-Opstarten([bool]$aan) {
    if ($aan) {
        $s = (New-Object -ComObject WScript.Shell).CreateShortcut($opstartLnk)
        if (Test-Path -LiteralPath $kliplabExe) {
            $s.TargetPath = $kliplabExe; $s.Arguments = '/achtergrond'; $s.IconLocation = $kliplabExe + ',0'
        } else {
            $s.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            $s.Arguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $clipHulpPs + '"'
        }
        $s.WorkingDirectory = $app; $s.WindowStyle = 7; $s.Description = 'Kliplab clip-hulp'; $s.Save()
    } elseif (Test-Path -LiteralPath $opstartLnk) {
        Remove-Item -LiteralPath $opstartLnk
    }
}
# ---------- Stream-check en Clip-poster ----------
function Zoek-Tool([string]$bestand) {
    foreach ($m in @($app, $toolsMap, $hulp)) {
        $p = Join-Path $m $bestand
        if (Test-Path -LiteralPath $p) { return $p }
    }
    return $null
}
function Start-Tool([string]$bestand) {
    $pad = Zoek-Tool $bestand
    if (-not $pad) { Meld ($bestand + ' niet gevonden. Zet het in de map Stream-tools op je bureaublad.'); return }
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    Start-Process -FilePath $ps -WindowStyle Hidden -WorkingDirectory (Split-Path -Parent $pad) `
        -ArgumentList ('-NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $pad + '"')
}
function Lees-Json([string]$pad) {
    if (-not (Test-Path -LiteralPath $pad)) { return $null }
    try { return (Get-Content -LiteralPath $pad -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
}
function Open-Obs {
    $p = Get-Process -Name obs64 -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($p) { $null = (New-Object -ComObject WScript.Shell).AppActivate($p.Id); return }
    $exe = [string]$Inst.ObsPad
    if (-not (Test-Path -LiteralPath $exe)) { Meld ('OBS niet gevonden op ' + $exe); return }
    Start-Process -FilePath $exe -WorkingDirectory (Split-Path -Parent $exe)
}


# ---------- momenten-zoeker (Python) ----------
function Python-Kandidaten {
    $k = @()
    $k += @(Get-ChildItem -LiteralPath (Join-Path $env:LOCALAPPDATA 'Python') -Directory -Filter 'pythoncore-3*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending | ForEach-Object { Join-Path $_.FullName 'python.exe' })
    $k += @(Get-ChildItem -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\Python') -Directory -Filter 'Python3*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending | ForEach-Object { Join-Path $_.FullName 'python.exe' })
    $k += @(Get-Command python.exe -All -ErrorAction SilentlyContinue | ForEach-Object { $_.Source })
    return @($k | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique)
}
$script:zoekerKlaar = $null
function Zoeker-Klaar([switch]$Opnieuw) {
    if ($script:zoekerKlaar -ne $null -and -not $Opnieuw) { return $script:zoekerKlaar }
    $script:zoekerKlaar = $false; $script:zoekerPython = ''
    foreach ($p in (Python-Kandidaten)) {
        try {
            $pr = Start-Process -FilePath $p -ArgumentList '-E -P -c "import faster_whisper.vad, numpy"' -WindowStyle Hidden -Wait -PassThru -ErrorAction Stop
            if ($pr.ExitCode -eq 0) { $script:zoekerKlaar = $true; $script:zoekerPython = $p; break }
        } catch { }
    }
    return $script:zoekerKlaar
}
function Zoeker-Installatie-Status {
    if (-not (Test-Path -LiteralPath $zoekerLog)) { return '' }
    $r = @(Get-Content -LiteralPath $zoekerLog -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $_ -match '^(STAP|KLAAR|MISLUKT)' })
    if ($r.Count -eq 0) { return '' }
    return [string]$r[-1]
}
function Start-Zoeker-Installatie {
    $sc = Join-Path $app 'installeer-zoeker.ps1'
    if (-not (Test-Path -LiteralPath $sc)) { Meld 'Het installatieprogramma voor de momenten-zoeker ontbreekt. Installeer Kliplab opnieuw.'; return }
    New-Item -ItemType Directory -Force -Path $cfgMap | Out-Null
    Set-Content -LiteralPath $zoekerLog -Value 'STAP: Starten...' -Encoding UTF8
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    Start-Process -FilePath $ps -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $sc + '"')
    $script:zoekerBezig = $true
}
$script:zoekerBezig = $false

function Status-Tekst {
    $regels = @()
    $wacht = @(Get-ChildItem -LiteralPath $geluid -File -Filter '*.m4a' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike '*.bezig.m4a' } |
        Where-Object { -not (Test-Path -LiteralPath (Join-Path $knippen ($_.BaseName + '.txt'))) -and
                       -not (Test-Path -LiteralPath (Join-Path $knippen ($_.BaseName + '.gedaan.txt'))) })
    $teKnippen = @(Get-ChildItem -LiteralPath $knippen -File -Filter '*.txt' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike '*.gedaan.txt' })
    $bezig = @(Get-ChildItem -LiteralPath $geluid -File -Filter '*.bezig.*' -ErrorAction SilentlyContinue)
    if ($bezig.Count -gt 0) { $regels += 'Bezig: geluid en beeld uit een nieuwe opname halen.' }
    if ($wacht.Count -gt 0) { $regels += ('Momenten zoeken voor: ' + (($wacht | ForEach-Object { $_.BaseName }) -join ', ')) }
    if ($teKnippen.Count -gt 0) { $regels += ('Kniplijst klaar, wordt nu geknipt: ' + (($teKnippen | ForEach-Object { $_.BaseName }) -join ', ')) }
    if ($regels.Count -eq 0) { $regels += 'Alles is bij. Kliplab wacht op je volgende stream.' }
    if (-not (Zoeker-Klaar)) { $regels += 'Let op: de momenten-zoeker is nog niet geinstalleerd. Ga naar Instellingen en klik op Installeren.' }
    return ($regels -join "`r`n")
}

# ---------- vormgeving ----------
function Rond($c, [int]$r) {
    $zet = {
        param($s, $e)
        if ($s.Width -lt 2 -or $s.Height -lt 2) { return }
        $p = New-Object System.Drawing.Drawing2D.GraphicsPath
        $d = $r * 2; $w = $s.Width; $h = $s.Height
        $p.AddArc(0, 0, $d, $d, 180, 90); $p.AddArc($w - $d, 0, $d, $d, 270, 90)
        $p.AddArc($w - $d, $h - $d, $d, $d, 0, 90); $p.AddArc(0, $h - $d, $d, $d, 90, 90); $p.CloseFigure()
        $s.Region = New-Object System.Drawing.Region($p)
    }.GetNewClosure()
    $c.Add_Resize($zet)
    & $zet $c $null
}
function Knop([string]$tekst, [string]$soort, [scriptblock]$actie) {
    $k = New-Object System.Windows.Forms.Button
    $k.Text = $tekst; $k.FlatStyle = 'Flat'; $k.Font = $fVet; $k.Height = 40; $k.Cursor = 'Hand'
    $k.AutoSize = $true; $k.AutoSizeMode = 'GrowOnly'; $k.MinimumSize = New-Object System.Drawing.Size(120, 40)
    $k.Padding = '10,0,10,0'; $k.Margin = '0,0,8,8'
    switch ($soort) {
        'hoofd'  { $k.BackColor = $cAccent; $k.ForeColor = $cAchter; $k.FlatAppearance.BorderSize = 0 }
        'gevaar' { $k.BackColor = $cKaart2; $k.ForeColor = $cRood; $k.FlatAppearance.BorderColor = (Kleur '#5A2A26') }
        default  { $k.BackColor = $cKaart2; $k.ForeColor = $cTekst; $k.FlatAppearance.BorderColor = (Kleur '#333944') }
    }
    $k.Add_Click($actie)
    return $k
}
function Label-Maak([string]$tekst, $font, $kleur) {
    $l = New-Object System.Windows.Forms.Label
    $l.UseMnemonic = $false; $l.Text = $tekst; $l.Font = $font; $l.ForeColor = $kleur; $l.AutoSize = $true; $l.BackColor = [System.Drawing.Color]::Transparent
    return $l
}
function Kaart([string]$titel) {
    $p = New-Object System.Windows.Forms.Panel
    $p.BackColor = $cKaart; $p.Dock = 'Fill'; $p.Margin = '8,8,8,8'; $p.Padding = '20,16,20,16'
    if ($titel) { $t = Label-Maak $titel $fKop $cTekst; $t.AutoSize = $false; $t.Dock = 'Top'; $t.Height = 32; $p.Controls.Add($t) }
    Rond $p 16
    return $p
}
function Lijst {
    $lv = New-Object System.Windows.Forms.ListView
    $lv.View = 'Details'; $lv.FullRowSelect = $true; $lv.MultiSelect = $true; $lv.HideSelection = $false
    $lv.BackColor = $cKaart; $lv.ForeColor = $cTekst; $lv.BorderStyle = 'None'; $lv.Font = $fBasis
    $lv.Dock = 'Fill'; $lv.OwnerDraw = $true
    $lv.Add_DrawColumnHeader({
        param($s, $e)
        $e.Graphics.FillRectangle($bKop, $e.Bounds)
        $vak = New-Object System.Drawing.Rectangle(($e.Bounds.X + 8), $e.Bounds.Y, ($e.Bounds.Width - 8), $e.Bounds.Height)
        [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $e.Header.Text, $fVet, $vak, $cZacht, [System.Windows.Forms.TextFormatFlags]'VerticalCenter, Left, EndEllipsis')
    })
    $lv.Add_DrawItem({ param($s, $e) $e.DrawDefault = $true })
    $lv.Add_DrawSubItem({ param($s, $e) $e.DrawDefault = $true })
    return $lv
}

# ---------- venster ----------
$form = New-Object System.Windows.Forms.Form
$form.Text = 'Kliplab'
$form.Size = New-Object System.Drawing.Size(1240, 800)
$form.MinimumSize = New-Object System.Drawing.Size(1000, 640)
$form.StartPosition = 'CenterScreen'
$form.BackColor = $cAchter; $form.ForeColor = $cTekst; $form.Font = $fBasis
$icoon = Join-Path $app 'Kliplab.ico'
if (-not (Test-Path -LiteralPath $icoon)) { $icoon = Join-Path $app 'Stream-app.ico' }
if (Test-Path -LiteralPath $icoon) { try { $form.Icon = New-Object System.Drawing.Icon($icoon) } catch { } }
# Donkere titelbalk (Windows 11)
try {
    Add-Type -Namespace Kliplab -Name Dwm -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);' -ErrorAction Stop
    $form.Add_HandleCreated({ $een = 1; [void][Kliplab.Dwm]::DwmSetWindowAttribute($form.Handle, 20, [ref]$een, 4) })
} catch { }

# ----- zijbalk -----
$zij = New-Object System.Windows.Forms.Panel
$zij.Dock = 'Left'; $zij.Width = 230; $zij.BackColor = $cZij; $zij.Padding = '16,20,16,20'
$logo = New-Object System.Windows.Forms.PictureBox
$logo.Size = '40,40'; $logo.Location = '18,20'; $logo.SizeMode = 'Zoom'
$logoPad = Join-Path $app 'Kliplab-logo.png'
if (-not (Test-Path -LiteralPath $logoPad)) { $logoPad = Join-Path $app 'Stream-app-logo.png' }
if (Test-Path -LiteralPath $logoPad) { $logo.Image = [System.Drawing.Image]::FromFile($logoPad) }
$zij.Controls.Add($logo)
$merk = Label-Maak 'Kliplab' $fGroot $cTekst; $merk.Location = '66,24'; $zij.Controls.Add($merk)
$werk = Label-Maak ($(if ($Inst.Kanaal) { 'Werkruimte: ' + $Inst.Kanaal + '  -  ' } else { '' }) + 'v' + $KliplabVersie) $fKlein $cZacht; $werk.Location = '20,72'; $zij.Controls.Add($werk)

$script:navKnoppen = @{}
$script:paginas = @{}
function Toon-Pagina([string]$naam) {
    foreach ($k in $paginas.Keys) { $paginas[$k].Visible = ($k -eq $naam) }
    foreach ($k in $navKnoppen.Keys) {
        if ($k -eq $naam) { $navKnoppen[$k].BackColor = $cKaart2; $navKnoppen[$k].ForeColor = $cTekst; $navKnoppen[$k].Font = $fVet }
        else { $navKnoppen[$k].BackColor = $cZij; $navKnoppen[$k].ForeColor = $cZacht; $navKnoppen[$k].Font = $fBasis }
    }
    switch ($naam) { 'Aan de slag' { [void](Ververs-AanDeSlag) } 'Overzicht' { Ververs-Start } 'Live-check' { Ververs-Live } 'Clips' { Ververs-Clips } 'Posten' { Ververs-Posten } 'Opslag' { Ververs-Opslag } 'Logboek' { Ververs-Log } 'Instellingen' { Ververs-Instellingen } }
}
$y = 110
foreach ($naam in 'Aan de slag', 'Overzicht', 'Live-check', 'Clips', 'Posten', 'Opslag', 'Logboek', 'Instellingen') {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = '   ' + $naam; $b.TextAlign = 'MiddleLeft'; $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0
    $b.FlatAppearance.MouseOverBackColor = $cKaart2
    $b.Size = '198,42'; $b.Location = New-Object System.Drawing.Point(16, $y); $b.Cursor = 'Hand'
    $b.Tag = $naam
    $b.Add_Click({ param($s, $e) Toon-Pagina ([string]$s.Tag) })
    Rond $b 10
    $zij.Controls.Add($b); $navKnoppen[$naam] = $b; $y += 46
}
$script:zijStatus = New-Object System.Windows.Forms.Panel
$zijStatus.BackColor = $cKaart; $zijStatus.Size = '198,78'; $zijStatus.Anchor = 'Bottom,Left'
$zijStatus.Location = New-Object System.Drawing.Point(16, ($form.ClientSize.Height - 100))
Rond $zijStatus 12
$script:zijPunt = Label-Maak ([string][char]0x25CF) $fVet $cZacht; $zijPunt.Location = '12,12'; $zijStatus.Controls.Add($zijPunt)
$script:zijTitel = Label-Maak 'Clip-hulp' $fVet $cTekst; $zijTitel.Location = '30,12'; $zijStatus.Controls.Add($zijTitel)
$script:zijTekst = Label-Maak '' $fKlein $cZacht; $zijTekst.Location = '14,40'; $zijTekst.AutoSize = $false; $zijTekst.Size = '176,32'; $zijStatus.Controls.Add($zijTekst)
$zij.Controls.Add($zijStatus)

# ----- inhoud -----
$inhoud = New-Object System.Windows.Forms.Panel
$inhoud.Dock = 'Fill'; $inhoud.BackColor = $cAchter; $inhoud.Padding = '24,20,24,20'

function Nieuwe-Pagina([string]$naam) {
    $p = New-Object System.Windows.Forms.Panel
    $p.Dock = 'Fill'; $p.BackColor = $cAchter; $p.Visible = $false
    $inhoud.Controls.Add($p); $paginas[$naam] = $p
    return $p
}
function Kopregel($pagina, [string]$klein, [string]$groot) {
    $k = New-Object System.Windows.Forms.Panel
    $k.Dock = 'Top'; $k.Height = 78; $k.BackColor = $cAchter
    $a = Label-Maak $klein $fKlein $cZacht; $a.Location = '8,0'; $k.Controls.Add($a)
    $b = Label-Maak $groot $fTitel $cTekst; $b.Location = '4,18'; $k.Controls.Add($b)
    $pagina.Controls.Add($k)
    return $b
}

# ===== Overzicht =====
$pStart = Nieuwe-Pagina 'Overzicht'
$raster = New-Object System.Windows.Forms.TableLayoutPanel
$raster.Dock = 'Fill'; $raster.ColumnCount = 3; $raster.RowCount = 3; $raster.BackColor = $cAchter
[void]$raster.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 34)))
[void]$raster.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 33)))
[void]$raster.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 33)))
[void]$raster.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Absolute', 230)))
[void]$raster.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Absolute', 150)))
[void]$raster.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100)))
$pStart.Controls.Add($raster)
$uur = (Get-Date).Hour
$groet = if ($uur -lt 12) { 'Goedemorgen' } elseif ($uur -lt 18) { 'Goedemiddag' } else { 'Goedenavond' }
$datum = (Get-Date).ToString('dddd d MMMM', [System.Globalization.CultureInfo]::GetCultureInfo('nl-NL'))
[void](Kopregel $pStart $datum ($groet + $(if ($Inst.Namen) { ', ' + $Inst.Namen } else { '' })))
$raster.BringToFront()

# Kaart: clip-hulp
$kHulp = Kaart 'Clip-hulp'
$script:lblHulp = Label-Maak '' $fGroot $cZacht; $lblHulp.Location = '20,50'; $kHulp.Controls.Add($lblHulp)
$rijHulp = New-Object System.Windows.Forms.FlowLayoutPanel
$rijHulp.Location = '20,96'; $rijHulp.Size = '360,50'; $rijHulp.BackColor = $cKaart; $rijHulp.WrapContents = $false
$rijHulp.Controls.Add((Knop 'Starten' 'hoofd' { Start-ClipHulp; Start-Sleep -Seconds 2; Ververs-Start }))
$rijHulp.Controls.Add((Knop 'Stoppen' 'gewoon' { if (Vraag 'Clip-hulp stoppen? Een clip die nu geknipt wordt, wordt de volgende keer opnieuw gemaakt.') { Stop-ClipHulp; Start-Sleep -Seconds 1; Ververs-Start } }))
$kHulp.Controls.Add($rijHulp)
$script:chkOpstart = New-Object System.Windows.Forms.CheckBox
$chkOpstart.Text = 'Vanzelf starten met de computer'; $chkOpstart.ForeColor = $cZacht; $chkOpstart.Location = '20,156'; $chkOpstart.Size = '320,26'
$chkOpstart.Checked = (Test-Path -LiteralPath $opstartLnk)
$chkOpstart.Add_Click({ try { Zet-Opstarten $chkOpstart.Checked } catch { Meld ('Dat lukte niet: ' + $_.Exception.Message) } })
$kHulp.Controls.Add($chkOpstart)
$raster.Controls.Add($kHulp, 0, 0)

# Kaart: laatste stream
$kStream = Kaart 'Laatste stream'
$script:lblStreamNaam = Label-Maak '' $fBasis $cZacht; $lblStreamNaam.Location = '20,46'; $kStream.Controls.Add($lblStreamNaam)
$script:lblStappen = Label-Maak '' $fBasis $cTekst; $lblStappen.Location = '20,76'; $lblStappen.AutoSize = $false; $lblStappen.Size = '330,140'
$kStream.Controls.Add($lblStappen)
$raster.Controls.Add($kStream, 1, 0)

# Kaart: opslag
$kOpslag = Kaart 'Opslag'
$script:lblOpslagGroot = Label-Maak '' $fGroot $cTekst; $lblOpslagGroot.Location = '20,50'; $kOpslag.Controls.Add($lblOpslagGroot)
$script:lblOpslagKlein = Label-Maak '' $fBasis $cZacht; $lblOpslagKlein.Location = '20,90'; $kOpslag.Controls.Add($lblOpslagKlein)
$kOpslagKnop = Knop 'Opslag bekijken' 'gewoon' { Toon-Pagina 'Opslag' }; $kOpslagKnop.Location = '20,140'
$kOpslag.Controls.Add($kOpslagKnop)
$raster.Controls.Add($kOpslag, 2, 0)

# Kaart: status (breed)
$kStatus = Kaart 'Waar staat het systeem?'
$script:lblStatus = Label-Maak '' $fBasis $cTekst; $lblStatus.AutoSize = $false; $lblStatus.Dock = 'Fill'
$kStatus.Controls.Add($lblStatus); $lblStatus.BringToFront()
$raster.Controls.Add($kStatus, 0, 1); $raster.SetColumnSpan($kStatus, 3)

# Kaart: mappen
$kMappen = Kaart 'Mappen'
$rijMap = New-Object System.Windows.Forms.FlowLayoutPanel
$rijMap.Dock = 'Fill'; $rijMap.BackColor = $cKaart
$rijMap.Controls.Add((Knop 'AI-clips' 'gewoon' { Open-Map $aiMap }))
$rijMap.Controls.Add((Knop 'F9-clips' 'gewoon' { Open-Map $f9Map }))
$rijMap.Controls.Add((Knop 'Clips voor socials' 'gewoon' { Open-Map $socials }))
$rijMap.Controls.Add((Knop 'Vandaag posten' 'gewoon' { Open-Map $posten }))
$rijMap.Controls.Add((Knop 'Hele opnames' 'gewoon' { Open-Map $videos }))
$rijMap.Controls.Add((Knop 'Hele streams' 'gewoon' { Open-Map $root }))
$kMappen.Controls.Add($rijMap); $rijMap.BringToFront()
$raster.Controls.Add($kMappen, 0, 2); $raster.SetColumnSpan($kMappen, 3)

function Laatste-Stream {
    $g = Get-ChildItem -LiteralPath $geluid -File -Filter '*.m4a' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike '*.bezig.m4a' } | Sort-Object Name | Select-Object -Last 1
    return $g
}
function Ververs-Start {
    $draait = Clip-Hulp-Draait
    if ($draait) {
        $lblHulp.Text = 'Draait'; $lblHulp.ForeColor = $cAccent
        $zijPunt.ForeColor = $cAccent; $zijTekst.Text = 'Draait op deze pc'
    } else {
        $lblHulp.Text = 'Staat uit'; $lblHulp.ForeColor = $cRood
        $zijPunt.ForeColor = $cRood; $zijTekst.Text = 'Staat uit'
    }
    $status = Status-Tekst
    $lblStatus.Text = $status
    if ($draait) { $zijTekst.Text = ($status -split "`r`n")[0] }

    $ls = Laatste-Stream
    if ($ls) {
        $n = $ls.BaseName
        $d = [datetime]::MinValue
        if ([datetime]::TryParseExact($n, 'yyyy-MM-dd HH-mm-ss', [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$d)) {
            $lblStreamNaam.Text = $d.ToString('dddd d MMMM, HH:mm', [System.Globalization.CultureInfo]::GetCultureInfo('nl-NL'))
        } else { $lblStreamNaam.Text = $n }
        $gekozen = (Test-Path -LiteralPath (Join-Path $knippen ($n + '.txt'))) -or (Test-Path -LiteralPath (Join-Path $knippen ($n + '.gedaan.txt')))
        $geknipt = Test-Path -LiteralPath (Join-Path $knippen ($n + '.gedaan.txt'))
        $aantal = @(Get-ChildItem -LiteralPath $aiMap -File -Recurse -Filter ('Replay ' + $n + ' moment *.mp4') -ErrorAction SilentlyContinue).Count
        $r = @()
        $r += ($VINK + '  Opgenomen in OBS')
        $r += ($VINK + '  Geluid en beeld gelezen')
        $r += ($(if ($gekozen) { $VINK } else { '-' }) + '  AI heeft momenten gekozen')
        $r += ($(if ($geknipt) { $VINK } else { '-' }) + '  Geknipt' + $(if ($aantal -gt 0) { ' (' + $aantal + ' clips in AI-clips)' } else { '' }))
        $lblStappen.Text = ($r -join "`r`n`r`n")
    } else {
        $lblStreamNaam.Text = 'Nog geen stream verwerkt'; $lblStappen.Text = ''
    }

    $totaal = (Get-ChildItem -LiteralPath $videos -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match $opnamePatroon } | Measure-Object Length -Sum).Sum
    $lblOpslagGroot.Text = [string][math]::Round($totaal / 1GB) + ' GB aan hele opnames'
    $vrij = Vrij-GB
    if ($vrij -ne $null) { $lblOpslagKlein.Text = 'Nog ' + $vrij + ' GB vrij op de schijf' }
    $chkOpstart.Checked = (Test-Path -LiteralPath $opstartLnk)
}

# ===== Live-check =====
$pLive = Nieuwe-Pagina 'Live-check'
$rLive = New-Object System.Windows.Forms.TableLayoutPanel
$rLive.Dock = 'Fill'; $rLive.ColumnCount = 2; $rLive.RowCount = 2; $rLive.BackColor = $cAchter
[void]$rLive.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 60)))
[void]$rLive.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 40)))
[void]$rLive.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Absolute', 250)))
[void]$rLive.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100)))
$pLive.Controls.Add($rLive)
[void](Kopregel $pLive 'Voor je live gaat' 'Klaar om live te gaan?')
$rLive.BringToFront()
$kCheck = Kaart 'Stream-check'
$lCheck = Label-Maak '' $fBasis $cZacht; $lCheck.AutoSize = $false; $lCheck.Location = '20,50'; $lCheck.Size = '520,90'
$lCheck.Text = "Controleert Windows-update, je headset, internet, OBS, de apparaten in OBS, of iets gedempt staat, of er geluid binnenkomt en of de PlayStation beeld geeft.`r`nPraat even tijdens het meten."
$kCheck.Controls.Add($lCheck)
$rijCheck = New-Object System.Windows.Forms.FlowLayoutPanel
$rijCheck.Location = '20,150'; $rijCheck.Size = '520,50'; $rijCheck.BackColor = $cKaart; $rijCheck.WrapContents = $false
$rijCheck.Controls.Add((Knop 'Check alles' 'hoofd' { Start-Tool 'StreamCheck.ps1' }))
$rijCheck.Controls.Add((Knop 'OBS openen' 'gewoon' { Open-Obs; Start-Sleep -Seconds 2; Ververs-Live }))
$kCheck.Controls.Add($rijCheck)
$rLive.Controls.Add($kCheck, 0, 0)
$kObs = Kaart 'OBS'
$script:lObsGroot = Label-Maak '' $fGroot $cZacht; $lObsGroot.Location = '20,50'; $kObs.Controls.Add($lObsGroot)
$script:lObsKlein = Label-Maak '' $fBasis $cZacht; $lObsKlein.AutoSize = $false; $lObsKlein.Location = '20,92'; $lObsKlein.Size = '330,130'; $kObs.Controls.Add($lObsKlein)
$rLive.Controls.Add($kObs, 1, 0)
$kTip = Kaart 'Waarom deze check?'
$lTip = Label-Maak 'Op 20 november had de stream ruim 7 uur geen geluid, omdat een Windows-update de headset een nieuw apparaat-ID gaf. Deze check vangt dat vooraf. Ga pas live als alles groen is.' $fBasis $cZacht
$lTip.AutoSize = $false; $lTip.Dock = 'Fill'; $kTip.Controls.Add($lTip); $lTip.BringToFront()
$rLive.Controls.Add($kTip, 0, 1); $rLive.SetColumnSpan($kTip, 2)
function Ververs-Live {
    if (Get-Process -Name obs64 -ErrorAction SilentlyContinue) { $lObsGroot.Text = 'Draait'; $lObsGroot.ForeColor = $cAccent }
    else { $lObsGroot.Text = 'Staat uit'; $lObsGroot.ForeColor = $cRood }
    $t = @()
    $cfg = Lees-Json (Join-Path $checkApp 'config.json')
    if (-not $cfg -or -not $cfg.PasswordEnc) { $t += 'Eerste keer: open Check alles, klik Instellingen en vul het OBS WebSocket-wachtwoord in.' }
    try {
        $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        $build = '{0}.{1}' -f $cv.CurrentBuild, $cv.UBR
        if ($cfg -and $cfg.LastOkBuild -and [string]$cfg.LastOkBuild -ne $build) { $t += 'Windows is bijgewerkt sinds je laatste goede check. Check extra goed.' }
        elseif ($cfg -and $cfg.LastOkBuild) { $t += 'Windows is niet veranderd sinds je laatste goede check.' }
    } catch { }
    if (-not (Zoek-Tool 'StreamCheck.ps1')) { $t += 'StreamCheck.ps1 niet gevonden in Stream-tools op je bureaublad.' }
    $lObsKlein.Text = ($t -join "`r`n`r`n")
}

# ===== Posten =====
# De Clip-poster zit nu in Kliplab zelf: dezelfde code (ClipPoster.ps1) wordt hier als onderdeel geladen,
# en deze pagina is het venster. Automatisch posten blijft via ClipPoster.ps1 -Auto lopen (Windows-taak).
$script:posterGeladen = $false; $script:posterFout = ''
$posterPad = Join-Path $app 'ClipPoster.ps1'
$oudeEAP = $ErrorActionPreference
try {
    if (-not (Test-Path -LiteralPath $posterPad)) { throw 'ClipPoster.ps1 ontbreekt in de Kliplab-map. Installeer Kliplab opnieuw.' }
    . $posterPad -AlsModule
    $script:posterGeladen = $true
} catch { $script:posterFout = $_.Exception.Message } finally { $ErrorActionPreference = $oudeEAP }

# De minimale viraal-score staat bij de Kliplab-instellingen; de Clip-poster gebruikt hem bij de wachtrij.
function Zet-MinScore([int]$ms) {
    if (-not $script:posterGeladen) { return }
    $oud = $ErrorActionPreference; $ErrorActionPreference = 'Stop'
    try { Reload-Cfg; if ([int]$script:Cfg.MinScore -ne $ms) { $script:Cfg.MinScore = $ms; Save-Cfg } } catch { } finally { $ErrorActionPreference = $oud }
}
try { Zet-MinScore ([int]$Inst.MinScore) } catch { }

# ---------- clips opnieuw maken (met de viraal-functies) ----------
# Per clip een briefje in Hulp\opnieuw. maak-staand (in de clip-hulp) maakt de clip dan opnieuw en zet de
# oude versie pas weg als de nieuwe klaar is, zodat de wachtrij en het automatisch posten gewoon doorgaan.
$opnieuwMap = Join-Path $hulp 'opnieuw'
function Opnieuw-Bronnen { return @($f9Map, $aiMap, (Join-Path $aiMap '_Originelen'), $videos) }
function Opnieuw-Aantal { return @(Get-ChildItem -LiteralPath $opnieuwMap -File -Filter 'Replay *.txt' -ErrorAction SilentlyContinue).Count }
function Zet-Opnieuw($clips) {
    New-Item -ItemType Directory -Force -Path $opnieuwMap | Out-Null
    $n = 0
    foreach ($c in @($clips)) {
        $base = Get-OriginalName $c.Key
        if ($base -notlike 'Replay *') { continue }
        Set-Content -LiteralPath (Join-Path $opnieuwMap ($base + '.txt')) -Value (Get-Date -Format 'yyyy-MM-dd HH:mm') -Encoding ASCII
        $n++
    }
    if ($n -and -not (Clip-Hulp-Draait)) { Start-ClipHulp }
    return $n
}
# Alle clips die nog zonder sterke start, hooktekst en ondertitels zijn gemaakt opnieuw laten maken (na een vraag).
function Vraag-WachtrijOpnieuw([bool]$bijStart) {
    if (-not $script:posterGeladen) { if (-not $bijStart) { Meld ('Posten werkt nu niet: ' + $script:posterFout) }; return }
    $k = @(Get-OpnieuwKandidaten (Opnieuw-Bronnen))
    if (-not $k.Count) { if (-not $bijStart) { Meld 'Er staan geen clips klaar die nog zonder sterke start, hooktekst en ondertitels zijn gemaakt.' }; return }
    $tekst = ('Er staan {0} clips klaar die nog zonder sterke start, hooktekst en ondertitels zijn gemaakt.' -f $k.Count) + "`r`n`r`n" +
        'Zal Kliplab ze opnieuw maken? Dat gebeurt op de achtergrond (ongeveer 1 minuut per clip, niet tijdens het streamen). ' +
        'De wachtrij en het automatisch posten gaan gewoon door: een clip wordt pas gewisseld als de nieuwe versie klaar is.' + "`r`n`r`n" +
        'De oude versies (met hun tekst en eventuele muziekversie) gaan naar:' + "`r`n" + (Join-Path $socials '_Oude versies') + "`r`n" +
        'Daar kun je ze later zelf weggooien. Clips van een stream met slecht geluid krijgen daarna vanzelf weer muziek.'
    if (-not (Vraag $tekst)) { return }
    $n = Zet-Opnieuw $k
    Meld ('{0} clips worden opnieuw gemaakt. Bij Posten zie je de nieuwe viraal-score verschijnen zodra een clip klaar is.' -f $n)
}
function Invoke-OpnieuwKnop {
    $c = Get-Selected
    if (-not $c) { return }
    if ($c.Gepost) { Meld 'Deze clip staat al op YouTube. Opnieuw maken heeft dan geen zin meer.'; return }
    $base = Get-OriginalName $c.Key
    if ($base -notlike 'Replay *' -or -not (Find-Origineel $base (Opnieuw-Bronnen))) {
        Meld 'Het origineel van deze clip staat niet meer in de map met AI-clips, F9-clips of opnames. Opnieuw maken kan dan niet.'; return
    }
    $vraag = '"' + [string]$c.Title + '" opnieuw maken met de instellingen van nu (sterke start, hooktekst, ondertitels)?' + "`r`n`r`n" +
        'De oude versie gaat naar "_Oude versies" zodra de nieuwe klaar is (meestal binnen een paar minuten).'
    if (-not (Vraag $vraag)) { return }
    [void](Zet-Opnieuw @($c))
    Set-Status 'Wordt opnieuw gemaakt. De nieuwe versie verschijnt vanzelf in de lijst.'
    Refresh-List
}

$pPost = Nieuwe-Pagina 'Posten'
$rPost = New-Object System.Windows.Forms.TableLayoutPanel
$rPost.Dock = 'Fill'; $rPost.ColumnCount = 2; $rPost.RowCount = 3; $rPost.BackColor = $cAchter
[void]$rPost.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 56)))
[void]$rPost.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 44)))
[void]$rPost.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Absolute', 112)))
[void]$rPost.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100)))
[void]$rPost.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Absolute', 150)))
$pPost.Controls.Add($rPost)
[void](Kopregel $pPost 'YouTube en Instagram automatisch, TikTok met een klik' 'Posten')
$rPost.BringToFront()

# --- knoppenbalk
$rijPost = New-Object System.Windows.Forms.FlowLayoutPanel
$rijPost.Dock = 'Fill'; $rijPost.BackColor = $cAchter; $rijPost.Padding = '8,8,8,0'
$script:knopPostNu = Knop 'Post volgende clip' 'hoofd' { Post-Volgende }
$script:knopAuto = Knop 'Automatisch posten' 'gewoon' { Poster-Doe { Invoke-AutoKnop } }
$rijPost.Controls.Add($knopPostNu); $rijPost.Controls.Add($knopAuto)
$rijPost.Controls.Add((Knop 'YouTube koppelen' 'gewoon' { Poster-Doe { Connect-YouTube; Refresh-List } }))
$rijPost.Controls.Add((Knop 'Socials koppelen' 'gewoon' { Poster-Doe { Invoke-Socials } }))
$rijPost.Controls.Add((Knop 'Instellingen posten' 'gewoon' { Poster-Doe { Invoke-InstellingenKnop } }))
$rijPost.Controls.Add((Knop 'Muziek' 'gewoon' { Poster-Doe { Invoke-MuziekKnop } }))
$rijPost.Controls.Add((Knop 'Controle' 'gewoon' { Poster-Doe { Show-Controle } }))
$rijPost.Controls.Add((Knop 'Cijfers' 'gewoon' { Poster-Doe { Show-Cijfers } }))
$rijPost.Controls.Add((Knop 'Telefoon' 'gewoon' { Poster-Doe { Show-Telefoon } }))
$rijPost.Controls.Add((Knop 'Opruimen' 'gewoon' { Poster-Doe { Invoke-Opruimen } }))
$rijPost.Controls.Add((Knop 'Clipsmap' 'gewoon' { Poster-Doe { Open-Clipsmap } }))
$rPost.Controls.Add($rijPost, 0, 0); $rPost.SetColumnSpan($rijPost, 2)

# --- wachtrij (links)
$kLijst = Kaart ''
$lijstBoven = New-Object System.Windows.Forms.FlowLayoutPanel
$lijstBoven.Dock = 'Top'; $lijstBoven.Height = 44; $lijstBoven.BackColor = $cKaart
$script:cmbBeeld = New-Object System.Windows.Forms.ComboBox
$cmbBeeld.DropDownStyle = 'DropDownList'; $cmbBeeld.FlatStyle = 'Flat'; $cmbBeeld.BackColor = $cKaart2; $cmbBeeld.ForeColor = $cTekst
$cmbBeeld.Width = 240; $cmbBeeld.Font = $fBasis; $cmbBeeld.Margin = '0,6,12,0'
[void]$cmbBeeld.Items.AddRange(@('Wachtrij', 'Nog naar TikTok', 'Overgeslagen', 'Alles'))
$lijstBoven.Controls.Add($cmbBeeld)
$script:lTellers = Label-Maak '' $fKlein $cZacht; $lTellers.Margin = '0,12,0,0'; $lijstBoven.Controls.Add($lTellers)
$script:lvPost = Lijst
$lvPost.MultiSelect = $false
foreach ($kol in @(@('Nr', 44), @('Game', 120), @('Titel', 330), @('Score', 56), @('YT', 40), @('TT', 40), @('IG', 40))) { [void]$lvPost.Columns.Add($kol[0], $kol[1]) }
$kLijst.Controls.Add($lvPost); $kLijst.Controls.Add($lijstBoven); $lvPost.BringToFront()
$rPost.Controls.Add($kLijst, 0, 1)

# --- gekozen clip (rechts)
$kClip = Kaart ''
$script:pClip = New-Object System.Windows.Forms.Panel
$pClip.Dock = 'Fill'; $pClip.BackColor = $cKaart; $pClip.AutoScroll = $true
$kClip.Controls.Add($pClip)
function Post-Invoer([int]$y, [int]$h) {
    $t = New-Object System.Windows.Forms.TextBox
    $t.BackColor = $cKaart2; $t.ForeColor = $cTekst; $t.BorderStyle = 'FixedSingle'; $t.Font = $fBasis
    $t.Location = New-Object System.Drawing.Point(0, $y); $t.Width = 440; $t.Anchor = 'Top,Left,Right'
    if ($h) { $t.Multiline = $true; $t.ScrollBars = 'Vertical'; $t.Height = $h }
    $pClip.Controls.Add($t); return $t
}
$l1 = Label-Maak 'Titel (YouTube, max. 100 tekens)' $fKlein $cZacht; $l1.Location = '0,0'; $pClip.Controls.Add($l1)
$script:tbPTitel = Post-Invoer 20 0; $tbPTitel.MaxLength = 100
$l2 = Label-Maak 'Tekst met hashtags (beschrijving, TikTok en Instagram)' $fKlein $cZacht; $l2.Location = '0,58'; $pClip.Controls.Add($l2)
$script:tbPTekst = Post-Invoer 78 110
$l3 = Label-Maak 'Zichtbaarheid op YouTube' $fKlein $cZacht; $l3.Location = '0,200'; $pClip.Controls.Add($l3)
$script:cmbPriv = New-Object System.Windows.Forms.ComboBox
$cmbPriv.DropDownStyle = 'DropDownList'; $cmbPriv.FlatStyle = 'Flat'; $cmbPriv.BackColor = $cKaart2; $cmbPriv.ForeColor = $cTekst
$cmbPriv.Font = $fBasis; $cmbPriv.Width = 220; $cmbPriv.Location = '0,220'
[void]$cmbPriv.Items.AddRange(@('openbaar', 'verborgen (unlisted)', 'prive'))
$pClip.Controls.Add($cmbPriv)
$rijClip = New-Object System.Windows.Forms.FlowLayoutPanel
$rijClip.Location = '0,262'; $rijClip.Size = '450,150'; $rijClip.Anchor = 'Top,Left,Right'; $rijClip.BackColor = $cKaart
$script:knopYt = Knop 'Alleen YouTube' 'gewoon' { $c = Get-Selected; if ($c) { Post-YouTube $c $false } }
$script:knopTt = Knop 'Post op TikTok' 'gewoon' { Poster-Doe { Invoke-PostTikTok } }
$script:knopIg = Knop 'Post op Instagram' 'gewoon' { Poster-Doe { Invoke-PostInsta } }
$rijClip.Controls.Add($knopYt); $rijClip.Controls.Add($knopTt); $rijClip.Controls.Add($knopIg)
$rijClip.Controls.Add((Knop 'Staat op TikTok' 'gewoon' { Poster-Doe { Invoke-TikTokKlaar } }))
$rijClip.Controls.Add((Knop 'TikTok-ronde' 'gewoon' { Poster-Doe { Invoke-TikTokRonde } }))
$rijClip.Controls.Add((Knop 'Opnieuw maken' 'gewoon' { Poster-Doe { Invoke-OpnieuwKnop } }))
$pClip.Controls.Add($rijClip)
$script:lPStatus = Label-Maak '' $fBasis $cTekst; $lPStatus.AutoSize = $false; $lPStatus.Location = '0,420'; $lPStatus.Size = '450,110'; $lPStatus.Anchor = 'Top,Left,Right'
$pClip.Controls.Add($lPStatus)
$rPost.Controls.Add($kClip, 1, 1)

# --- logboek (onder)
$kPLog = Kaart 'Laatst gedaan bij posten'
$script:txtPLog = New-Object System.Windows.Forms.TextBox
$txtPLog.Multiline = $true; $txtPLog.ReadOnly = $true; $txtPLog.ScrollBars = 'Vertical'; $txtPLog.BorderStyle = 'None'
$txtPLog.BackColor = $cKaart; $txtPLog.ForeColor = $cZacht; $txtPLog.Font = New-Object System.Drawing.Font('Consolas', 9); $txtPLog.Dock = 'Fill'
$kPLog.Controls.Add($txtPLog); $txtPLog.BringToFront()
$rPost.Controls.Add($kPLog, 0, 2); $rPost.SetColumnSpan($kPLog, 2)

# Zorgt dat automatisch posten de Clip-poster van Kliplab gebruikt (en niet een oude losse kopie).
function Controleer-PostTaak {
    $taak = $null
    try { $taak = Get-ScheduledTask -TaskName 'Clip-poster automatisch' -ErrorAction Stop } catch { return $null }
    $doel = Join-Path $app 'ClipPoster.ps1'
    $arg = (@($taak.Actions | ForEach-Object { [string]$_.Arguments }) -join ' ')
    if ((Test-Path -LiteralPath $doel) -and $arg -notlike ('*' + $doel + '*')) {
        try {
            $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Auto' -f $doel) -WorkingDirectory $app
            Set-ScheduledTask -TaskName 'Clip-poster automatisch' -TaskPath $taak.TaskPath -Action $act -ErrorAction Stop | Out-Null
            $taak = Get-ScheduledTask -TaskName 'Clip-poster automatisch' -ErrorAction Stop
        } catch { }
    }
    return $taak
}

# --- koppeling met de Clip-poster-functies
# De Clip-poster-functies verwachten "Stop" bij fouten; Kliplab zelf niet. Daarom gaat elke aanroep hierdoor.
function Poster-Doe([scriptblock]$wat) {
    if (-not $script:posterGeladen) { Meld ('Posten werkt nu niet: ' + $script:posterFout); return }
    $ErrorActionPreference = 'Stop'
    try { & $wat } catch { Set-Status ('Er ging iets mis: ' + $_.Exception.Message) }
}
# Deze drie namen gebruikt de Clip-poster-code om het venster bij te werken.
function Set-Status([string]$t) {
    $lPStatus.Text = $t
    $lPStatus.ForeColor = $(if ($t -match '^LET OP|mislukt|Fout|lukt niet|ging iets mis') { Kleur '#F5B942' } else { $cTekst })
    [System.Windows.Forms.Application]::DoEvents()
}
function Get-Selected {
    if ($lvPost.SelectedIndices.Count -eq 0) { Meld 'Kies eerst een clip in de lijst.'; return $null }
    $i = $lvPost.SelectedIndices[0]
    if ($i -ge @($script:Shown).Count) { return $null }
    return @($script:Shown)[$i]
}
$script:Shown = @(); $script:All = @(); $script:Queue = @()
function Refresh-List {
    if (-not $script:posterGeladen) {
        $lPStatus.Text = 'Posten werkt nu niet: ' + $script:posterFout; return
    }
    $ErrorActionPreference = 'Stop'
    try {
        $script:All = @(Get-AllClips)
        $script:Queue = @(Get-Queue $script:All)
        $sleutel = ''
        if ($lvPost.SelectedIndices.Count -and $lvPost.SelectedIndices[0] -lt @($script:Shown).Count) { $sleutel = [string]@($script:Shown)[$lvPost.SelectedIndices[0]].Key }
        switch ($cmbBeeld.SelectedIndex) {
            1 { $script:Shown = @($script:All | Where-Object { $_.Gepost -and -not $_.TikTok -and $_.YouTubeId -ne 'al eerder gepost' } | Sort-Object { Get-SortKey $_ }) }
            2 { $script:Shown = @($script:All | Where-Object { -not $_.Gepost -and ($_.MuziekNodig -or $_.Probleem -or $_.Zwak) } | Sort-Object { Get-SortKey $_ }) }
            3 { $script:Shown = @($script:All | Sort-Object { Get-SortKey $_ }) }
            default { $script:Shown = $script:Queue }
        }
        $lvPost.BeginUpdate(); $lvPost.Items.Clear()
        $nr = 0; $kies = -1
        foreach ($c in $script:Shown) {
            $nr++
            $it = New-Object System.Windows.Forms.ListViewItem([string]$nr)
            [void]$it.SubItems.Add($(if ($c.Game) { [string]$c.Game } else { 'Overig' }))
            $t = [string]$c.Title
            if ($c.MuziekNodig) { $t = '(muziek nodig) ' + $t } elseif ($c.Probleem -and -not $c.Gepost) { $t = '(' + $c.Probleem + ') ' + $t } elseif ($c.Zwak -and -not $c.Gepost) { $t = '(zwak) ' + $t }
            [void]$it.SubItems.Add($t)
            [void]$it.SubItems.Add($(if ($c.Score -ge 0) { [string]$c.Score } else { '-' }))
            foreach ($v in @($c.Gepost, $c.TikTok, $c.Instagram)) { [void]$it.SubItems.Add($(if ($v) { $VINK } else { '-' })) }
            if ($c.MuziekNodig -or (($c.Probleem -or $c.Zwak) -and -not $c.Gepost)) { $it.ForeColor = $cZacht }
            [void]$lvPost.Items.Add($it)
            if ($sleutel -and [string]$c.Key -eq $sleutel) { $kies = $nr - 1 }
        }
        $lvPost.EndUpdate()
        if ($kies -lt 0 -and $lvPost.Items.Count) { $kies = 0 }
        if ($kies -ge 0) { $lvPost.Items[$kies].Selected = $true; $lvPost.EnsureVisible($kies) }
        else { $tbPTitel.Text = ''; $tbPTekst.Text = '' }
        $tiktok = @($script:All | Where-Object { $_.Gepost -and -not $_.TikTok -and $_.YouTubeId -ne 'al eerder gepost' }).Count
        $skip = @($script:All | Where-Object { -not $_.Gepost -and ($_.MuziekNodig -or $_.Probleem -or $_.Zwak) }).Count
        $lTellers.Text = ('{0} in de wachtrij   {1} nog naar TikTok   {2} overgeslagen' -f $script:Queue.Count, $tiktok, $skip)
        $opn = Opnieuw-Aantal; if ($opn) { $lTellers.Text += ('   {0} worden opnieuw gemaakt' -f $opn) }
        $taak = Get-AutoTask
        if ($taak -and $script:Cfg.AutoGepauzeerd) { $knopAuto.Text = 'Automatisch: op pauze (klik = uit)' }
        elseif ($taak) { $knopAuto.Text = 'Automatisch: aan (' + (@($script:Cfg.Tijden) -join ', ') + ')' }
        else { $knopAuto.Text = 'Automatisch posten aanzetten' }
        $knopTt.Text = $(if (Test-TikTokGekoppeld) { 'Post op TikTok' } else { 'TikTok klaarzetten' })
        $knopIg.Enabled = (Test-InstaGekoppeld)
        if ($script:Cfg.AutoGepauzeerd) { Set-Status ('LET OP: ' + $script:Cfg.AutoReden) }
        if (Test-Path -LiteralPath $LogFile) {
            $r = @(Get-Content -LiteralPath $LogFile -Tail 40 -Encoding UTF8); [array]::Reverse($r); $txtPLog.Text = ($r -join "`r`n")
        } else { $txtPLog.Text = 'Nog niets gepost.' }
    } catch { Set-Status ('Lijst bijwerken mislukt: ' + $_.Exception.Message) }
}
function Ververs-Posten {
    try { [void](Controleer-PostTaak) } catch { }
    if (-not $script:ytJob) { Refresh-List }
}
$lvPost.Add_SelectedIndexChanged({
    if ($lvPost.SelectedIndices.Count -eq 0) { return }
    $i = $lvPost.SelectedIndices[0]
    if ($i -ge @($script:Shown).Count) { return }
    $c = @($script:Shown)[$i]
    $tbPTitel.Text = [string]$c.Title; $tbPTekst.Text = [string]$c.Text
    $vi = ''
    if ($c.Score -ge 0) {
        $vi = 'Viraal-score ' + $c.Score + ' (' + $c.Label + ')'
        if ($c.Soort) { $vi += '  -  ' + $c.Soort }
        if ($c.Hook) { $vi += "`r`nHooktekst: " + $c.Hook }
        $vi += "`r`n"
    }
    if ($c.Gepost -and $c.YouTubeId -ne 'al eerder gepost') { Set-Status ($vi + 'Al op YouTube: https://youtube.com/shorts/' + $c.YouTubeId) }
    elseif (-not ($script:posterGeladen -and $script:Cfg.AutoGepauzeerd)) { Set-Status ($vi + 'Bestand: ' + $c.Mp4) }
})

# --- uploaden naar YouTube (daarna eventueel TikTok en Instagram)
$script:ytJob = $null; $script:ytClip = $null; $script:ytDaarna = $false
$script:ytTimer = New-Object System.Windows.Forms.Timer
$script:ytTimer.Interval = 1000
function Post-YouTube($c, [bool]$daarna) {
    if (-not $script:posterGeladen) { Meld ('Posten werkt nu niet: ' + $script:posterFout); return }
    if ($script:ytJob) { Set-Status 'Er loopt al een upload.'; return }
    $ErrorActionPreference = 'Stop'
    try {
        Reload-State; Reload-Cfg
        $c.Gepost = [bool]([string](Get-State $c.Key).youtube)
        if ($script:Cfg.AutoGepauzeerd -and -not (Vraag ('Posten staat op pauze:' + "`r`n`r`n" + [string]$script:Cfg.AutoReden + "`r`n`r`nToch uploaden?"))) { return }
        if ($c.Gepost -and -not (Vraag 'Deze clip staat al op YouTube. Nog een keer uploaden?')) { return }
        if ($c.MuziekNodig -or $c.Probleem -or $c.Zwak) {
            $waarom = if ($c.MuziekNodig) { 'er moet nog muziek onder' } elseif ($c.Probleem) { [string]$c.Probleem } else { 'zwakke clip, viraal-score ' + $c.Score }
            if (-not (Vraag ('Deze clip wordt normaal overgeslagen (' + $waarom + '). Toch uploaden?'))) { return }
        }
        if (-not $tbPTitel.Text.Trim()) { Meld 'Vul een titel in.'; return }
        try { $token = Get-AccessToken } catch { Set-Status ('Inloggen bij YouTube mislukt: ' + $_.Exception.Message); return }
        $priv = @('public', 'unlisted', 'private')[[math]::Max(0, $cmbPriv.SelectedIndex)]
        $script:Cfg.Privacy = $priv; Save-Cfg
        $meta = New-UploadMeta $tbPTitel.Text $tbPTekst.Text $priv
        $c.Title = $tbPTitel.Text.Trim(); $c.Text = $tbPTekst.Text
        if (-not (Enter-UploadLock)) { Set-Status 'Er loopt al een upload (misschien automatisch posten). Probeer het over een paar minuten opnieuw.'; return }
        $knopYt.Enabled = $false; $knopPostNu.Enabled = $false; $knopPostNu.Text = 'Bezig met posten...'
        $script:ytClip = $c; $script:ytDaarna = $daarna
        $script:ytJob = Start-Job -ScriptBlock $UploadJob -ArgumentList $token, $c.Mp4, $meta
        $script:ytTimer.Start()
    } catch { Set-Status ('Uploaden mislukt: ' + $_.Exception.Message) }
}
$script:ytTimer.Add_Tick({
    if (-not $script:ytJob) { $script:ytTimer.Stop(); return }
    if ($script:ytJob.State -eq 'Running' -or $script:ytJob.State -eq 'NotStarted') { Set-Status ('Uploaden naar YouTube... (' + [int]((Get-Date) - $script:ytJob.PSBeginTime).TotalSeconds + ' sec)'); return }
    $script:ytTimer.Stop()
    $ErrorActionPreference = 'Stop'
    try {
        $out = [string](Receive-Job $script:ytJob | Select-Object -Last 1)
        Remove-Job $script:ytJob -Force; $script:ytJob = $null
        Exit-UploadLock
        $c = $script:ytClip
        $msg = Complete-Upload $c.Key $c.Game $out ([string]$script:Cfg.Privacy)
        Set-Status $msg
        if ($out -like 'OK|*' -and $msg -notlike 'LET OP*' -and $script:ytDaarna) {
            $c.Gepost = $true
            if (Test-TikTokGekoppeld) { if (Show-TikTokPost $c) { $msg += "`r`nOok op TikTok gezet." } }
            else { Prepare-TikTok $c; $msg += "`r`nTikTok staat klaar: sleep de video naar de uploadpagina en plak de tekst (Ctrl+V). Daarna: Staat op TikTok." }
            Reload-State
            if ((Test-InstaGekoppeld) -and -not [string](Get-State $c.Key).instagram) { if (Show-InstaPost $c) { $msg += "`r`nOok op Instagram gezet." } }
            if ($c.TikTok -and (Test-Path -LiteralPath $c.Mp4)) { try { Move-ToGepost $c } catch { } }
            Set-Status $msg
        }
    } catch { Set-Status ('Er ging iets mis na het uploaden: ' + $_.Exception.Message) }
    finally {
        $script:ytJob = $null
        $knopYt.Enabled = $true; $knopPostNu.Enabled = $true; $knopPostNu.Text = 'Post volgende clip'
        Refresh-List
    }
})
function Post-Volgende {
    if (-not $script:posterGeladen) { Meld ('Posten werkt nu niet: ' + $script:posterFout); return }
    if ($cmbBeeld.SelectedIndex -ne 0) { $cmbBeeld.SelectedIndex = 0 } else { Refresh-List }
    if (-not $script:Queue.Count) { Set-Status 'De wachtrij is leeg.'; return }
    $lvPost.Items[0].Selected = $true
    Post-YouTube $script:Queue[0] $true
}
$cmbBeeld.SelectedIndex = 0
$cmbBeeld.Add_SelectedIndexChanged({ Refresh-List })
if ($script:posterGeladen) {
    $cmbPriv.SelectedIndex = [math]::Max(0, [array]::IndexOf(@('public', 'unlisted', 'private'), [string]$script:Cfg.Privacy))
} else { $cmbPriv.SelectedIndex = 0 }

# ===== Aan de slag =====
# Stap voor stap instellen. Verschijnt bij de eerste start en blijft in het menu tot alles klaar is.
$pStap = Nieuwe-Pagina 'Aan de slag'
$script:lStapKop = Kopregel $pStap 'Welkom bij Kliplab. Loop deze stappen een keer door.' 'Aan de slag'
$stapRol = New-Object System.Windows.Forms.FlowLayoutPanel
$stapRol.Dock = 'Fill'; $stapRol.FlowDirection = 'TopDown'; $stapRol.WrapContents = $false; $stapRol.AutoScroll = $true
$stapRol.BackColor = $cAchter; $stapRol.Padding = '4,0,0,0'
$pStap.Controls.Add($stapRol); $stapRol.BringToFront()
$script:stappen = @()
function Nieuwe-Stap([string]$titel, [string]$uitleg, [string]$knopTekst, [bool]$optioneel, [scriptblock]$klaar, [scriptblock]$actie) {
    $r = New-Object System.Windows.Forms.Panel
    $r.BackColor = $cKaart; $r.Size = '760,78'; $r.Margin = '0,0,0,10'
    Rond $r 14
    $punt = Label-Maak ([string][char]0x25CB) $fKop $cZacht; $punt.Location = '18,22'; $r.Controls.Add($punt)
    $t = Label-Maak ($titel + $(if ($optioneel) { '   (mag je overslaan)' } else { '' })) $fVet $cTekst; $t.Location = '56,14'; $r.Controls.Add($t)
    $u = Label-Maak $uitleg $fKlein $cZacht; $u.Location = '56,42'; $u.AutoSize = $false; $u.Size = '500,32'; $r.Controls.Add($u)
    $k = Knop $knopTekst 'gewoon' $actie; $k.Location = '590,18'; $k.Anchor = 'Top,Right'; $r.Controls.Add($k)
    $stapRol.Controls.Add($r)
    $script:stappen += [pscustomobject]@{ Punt = $punt; Knop = $k; Klaar = $klaar; Optioneel = $optioneel; Tekst = $knopTekst }
}
Nieuwe-Stap 'Jullie kanaal en mappen' 'Kanaalnaam, waar OBS opneemt en waar Kliplab de clips zet.' 'Instellingen' $false `
    { [bool]$Inst.Kanaal -and (Test-Path -LiteralPath ([string]$Inst.OpnameMap)) } { Toon-Pagina 'Instellingen' }
Nieuwe-Stap 'Momenten-zoeker' 'Vindt automatisch de leukste momenten in je stream (eenmalig ongeveer 200 MB).' 'Installeren' $false `
    { [bool](Zoeker-Klaar) } { Toon-Pagina 'Instellingen' }
Nieuwe-Stap 'Clip-hulp met Windows laten starten' 'Dan maakt Kliplab na elke stream vanzelf clips.' 'Aanzetten' $false `
    { Test-Path -LiteralPath $opstartLnk } { Zet-Opstarten $true; Start-ClipHulp; Ververs-AanDeSlag }
Nieuwe-Stap 'YouTube koppelen' 'Met een eigen gratis Google-project; de uitleg opent vanzelf.' 'Koppelen' $false `
    { $script:posterGeladen -and (Test-Path -LiteralPath $TokenFile) } { Poster-Doe { Connect-YouTube }; Ververs-AanDeSlag }
Nieuwe-Stap 'Instagram koppelen' 'Clips als Reel op Instagram, ook automatisch.' 'Koppelen' $true `
    { $script:posterGeladen -and (Test-InstaGekoppeld) } { Poster-Doe { Invoke-Socials }; Ververs-AanDeSlag }
Nieuwe-Stap 'TikTok koppelen' 'Post clips met een klik naar TikTok.' 'Koppelen' $true `
    { $script:posterGeladen -and (Test-TikTokGekoppeld) } { Poster-Doe { Invoke-Socials }; Ververs-AanDeSlag }
Nieuwe-Stap 'Automatisch posten' 'Kliplab zet op vaste tijden de volgende clip online, ook als het venster dicht is.' 'Aanzetten' $false `
    { $script:posterGeladen -and [bool](Get-AutoTask) } { Poster-Doe { Invoke-AutoKnop }; Ververs-AanDeSlag }
Nieuwe-Stap 'Meldingen op je telefoon' 'Een seintje bij elke post en als er iets misgaat.' 'Instellen' $true `
    { $script:posterGeladen -and [bool]$script:Cfg.TelefoonIngesteld } { Poster-Doe { Show-Telefoon }; Ververs-AanDeSlag }
function Ververs-AanDeSlag {
    $klaar = 0; $nodig = 0; $nodigKlaar = 0
    foreach ($s in $script:stappen) {
        $ok = $false
        try { $ok = [bool](& $s.Klaar) } catch { }
        if ($ok) { $klaar++; $s.Punt.Text = [string][char]0x2714; $s.Punt.ForeColor = $cAccent; $s.Knop.Text = 'Opnieuw' }
        else { $s.Punt.Text = [string][char]0x25CB; $s.Punt.ForeColor = $cZacht; $s.Knop.Text = $s.Tekst }
        if (-not $s.Optioneel) { $nodig++; if ($ok) { $nodigKlaar++ } }
    }
    $lStapKop.Text = $(if ($nodigKlaar -eq $nodig) { 'Klaar om te streamen' } else { 'Aan de slag  (' + $klaar + ' van ' + $script:stappen.Count + ')' })
    return ($nodigKlaar -eq $nodig)
}

# ===== Instellingen =====
$pInst = Nieuwe-Pagina 'Instellingen'
$instRol = New-Object System.Windows.Forms.Panel
$instRol.Dock = 'Fill'; $instRol.AutoScroll = $true; $instRol.BackColor = $cAchter
$pInst.Controls.Add($instRol)
[void](Kopregel $pInst $(if ($eersteKeer) { 'Welkom bij Kliplab! Vul dit een keer in.' } else { 'Jullie gegevens, mappen en de momenten-zoeker' }) 'Instellingen')
$instRol.BringToFront()
$script:velden = @{}
function Veld([string]$sleutel, [string]$label, [string]$uitleg, [int]$y, [bool]$map) {
    $l = Label-Maak $label $fVet $cTekst; $l.Location = New-Object System.Drawing.Point(8, $y); $instRol.Controls.Add($l)
    if ($uitleg) { $u = Label-Maak $uitleg $fKlein $cZacht; $u.Location = New-Object System.Drawing.Point(8, ($y + 22)); $instRol.Controls.Add($u) }
    $t = New-Object System.Windows.Forms.TextBox
    $t.BackColor = $cKaart2; $t.ForeColor = $cTekst; $t.BorderStyle = 'FixedSingle'; $t.Font = $fBasis
    $t.Location = New-Object System.Drawing.Point(8, ($y + 46)); $t.Width = 560
    $instRol.Controls.Add($t); $velden[$sleutel] = $t
    if ($map) {
        $b = Knop 'Bladeren' 'gewoon' {
            param($s, $e)
            $d = New-Object System.Windows.Forms.FolderBrowserDialog
            $d.SelectedPath = $velden[[string]$s.Tag].Text
            if ($d.ShowDialog() -eq 'OK') { $velden[[string]$s.Tag].Text = $d.SelectedPath }
        }
        $b.Tag = $sleutel; $b.Location = New-Object System.Drawing.Point(580, ($y + 40)); $instRol.Controls.Add($b)
    }
}
$yy = 4
Veld 'Namen' 'Jullie namen' 'Voor de begroeting, bijvoorbeeld "Freddy & Anne".' $yy $false; $yy += 86
Veld 'Kanaal' 'Kanaalnaam' 'Je Twitch-naam, zonder @. Komt als @naam en #naam bij je clips.' $yy $false; $yy += 86
Veld 'Omschrijving' 'Over jullie stream' 'Een zin voor de AI die de teksten schrijft, bijvoorbeeld "een gezinsvriendelijke gamestream van een papa en mama".' $yy $false; $yy += 86
Veld 'Hashtags' 'Vaste hashtags' 'Komen onder elke clip als de AI geen tekst maakt, bijvoorbeeld #gaming #twitchnl.' $yy $false; $yy += 86
$script:chkWatermerk = New-Object System.Windows.Forms.CheckBox
$chkWatermerk.Text = 'Kanaalnaam in beeld zetten (@kanaal onderin elke staande clip)'; $chkWatermerk.AutoSize = $true
$chkWatermerk.ForeColor = $cTekst; $chkWatermerk.Font = $fBasis; $chkWatermerk.Location = New-Object System.Drawing.Point(8, $yy)
$instRol.Controls.Add($chkWatermerk); $yy += 44
$lVT = Label-Maak 'Viraal' $fKop $cTekst; $lVT.Location = New-Object System.Drawing.Point(8, ($yy + 6)); $instRol.Controls.Add($lVT); $yy += 40
$lVU = Label-Maak 'TikTok, Shorts en Reels laten een clip vooral zien als kijkers in de eerste seconden blijven en hem afkijken.' $fKlein $cZacht
$lVU.Location = New-Object System.Drawing.Point(8, $yy); $instRol.Controls.Add($lVU); $yy += 28
function Vinkje([string]$tekst, [int]$y) {
    $c = New-Object System.Windows.Forms.CheckBox
    $c.Text = $tekst; $c.AutoSize = $true; $c.ForeColor = $cTekst; $c.Font = $fBasis
    $c.Location = New-Object System.Drawing.Point(8, $y); $instRol.Controls.Add($c); return $c
}
$script:chkSterk = Vinkje 'Sterke start: de clip begint bij de actie (bij een laat hoogtepunt eerst 2 seconden daarvan), maximaal 35 seconden' $yy; $yy += 34
$script:chkHook = Vinkje 'Hooktekst groot in beeld in de eerste 3 seconden (met een Claude-sleutel bedacht door Claude, anders de titel)' $yy; $yy += 34
$script:chkOnder = Vinkje 'Ondertitels in beeld, woord voor woord (op deze pc, eenmalig ongeveer 0,5 GB download)' $yy; $yy += 44
Veld 'MinScore' 'Minimale viraal-score' 'Elke clip krijgt een score van 0 tot 100. Lager dan dit gaat niet vanzelf online (wel met de hand). 0 = alles posten.' $yy $false; $yy += 86
$kOpnieuw = Knop 'Wachtrij opnieuw maken' 'gewoon' { Poster-Doe { Vraag-WachtrijOpnieuw $false }; try { Ververs-Posten } catch { } }
$kOpnieuw.Location = New-Object System.Drawing.Point(8, $yy); $instRol.Controls.Add($kOpnieuw)
$lOpnieuw = Label-Maak 'Clips die al klaarstaan, maar nog zonder sterke start, hooktekst en ondertitels, opnieuw laten maken.' $fKlein $cZacht
$lOpnieuw.Location = New-Object System.Drawing.Point(8, ($yy + 50)); $instRol.Controls.Add($lOpnieuw); $yy += 90
Veld 'Games' 'Games die je speelt' 'Gescheiden door komma. Hiermee sorteer je clips per game.' $yy $false; $yy += 86
Veld 'OpnameMap' 'Map met hele opnames' 'Waar OBS je streams opslaat.' $yy $true; $yy += 86
Veld 'DataMap' 'Map voor Kliplab-gegevens' 'Geluid, kniplijsten en het logboek.' $yy $true; $yy += 86
Veld 'AiMap' 'Map voor AI-clips' 'Hier komen de geknipte momenten.' $yy $true; $yy += 86
Veld 'F9Map' 'Map voor eigen clips (F9)' '' $yy $true; $yy += 86
Veld 'SocialsMap' 'Map Clips voor socials' 'Staande clips en Vandaag posten.' $yy $true; $yy += 86
Veld 'ObsPad' 'OBS-programma' 'Meestal C:\Program Files\obs-studio\bin\64bit\obs64.exe' $yy $false; $yy += 96

$lZT = Label-Maak 'Momenten-zoeker' $fKop $cTekst; $lZT.Location = New-Object System.Drawing.Point(8, $yy); $instRol.Controls.Add($lZT); $yy += 34
$script:lZoeker = Label-Maak '' $fBasis $cZacht; $lZoeker.AutoSize = $false; $lZoeker.Size = '700,48'
$lZoeker.Location = New-Object System.Drawing.Point(8, $yy); $instRol.Controls.Add($lZoeker); $yy += 52
$script:kZoeker = Knop 'Installeren' 'gewoon' { Start-Zoeker-Installatie; Ververs-Instellingen }
$kZoeker.Location = New-Object System.Drawing.Point(8, $yy); $instRol.Controls.Add($kZoeker); $yy += 70

$kOpslaan = Knop 'Opslaan' 'hoofd' {
    $n = Standaard-Instellingen
    foreach ($k in @($velden.Keys)) { $n[$k] = $velden[$k].Text.Trim() }
    $n.Games = @($velden['Games'].Text.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $n.Kanaal = $n.Kanaal.TrimStart('@', '#')
    $n.Watermerk = [bool]$chkWatermerk.Checked
    $n.SterkeStart = [bool]$chkSterk.Checked; $n.Hooktekst = [bool]$chkHook.Checked; $n.Ondertitels = [bool]$chkOnder.Checked
    $ms = 0
    if (-not [int]::TryParse(([string]$n.MinScore).Trim(), [ref]$ms) -or $ms -lt 0 -or $ms -gt 100) { Meld 'Vul bij Minimale viraal-score een getal van 0 tot 100 in.'; return }
    $n.MinScore = $ms
    # Instellingen die niet op deze pagina staan, blijven zoals ze waren.
    foreach ($k in 'MaxSeconden', 'OndertitelModel', 'OpnieuwGevraagd') { $n[$k] = $Inst[$k] }
    foreach ($k in 'OpnameMap', 'DataMap', 'AiMap', 'F9Map', 'SocialsMap') {
        if (-not $n[$k]) { Meld ('Vul een map in bij ' + $k + '.'); return }
        if ($n[$k] -match '[*?"<>|]') { Meld ('Deze map kan niet: ' + $n[$k]); return }
    }
    try { Bewaar-Instellingen $n } catch { Meld ('Opslaan lukte niet: ' + $_.Exception.Message); return }
    Zet-MinScore $ms
    foreach ($k in 'DataMap', 'AiMap', 'F9Map') { New-Item -ItemType Directory -Force -Path $n[$k] -ErrorAction SilentlyContinue | Out-Null }
    if (Clip-Hulp-Draait) { Stop-ClipHulp; Start-Sleep -Seconds 1; $script:hulpHerstart = $true }
    Meld 'Opgeslagen. Kliplab start opnieuw met je nieuwe instellingen.'
    $script:herstart = $true
    $form.Close()
}
$kOpslaan.Location = New-Object System.Drawing.Point(8, $yy); $instRol.Controls.Add($kOpslaan)
$spacer = New-Object System.Windows.Forms.Label; $spacer.Location = New-Object System.Drawing.Point(8, ($yy + 60)); $spacer.Size = '10,20'; $instRol.Controls.Add($spacer)

function Vul-Velden {
    foreach ($k in @($velden.Keys)) {
        if ($k -eq 'Games') { $velden[$k].Text = (@($Inst.Games) -join ', ') } else { $velden[$k].Text = [string]$Inst[$k] }
    }
    $chkWatermerk.Checked = [bool]$Inst.Watermerk
    $chkSterk.Checked = [bool]$Inst.SterkeStart; $chkHook.Checked = [bool]$Inst.Hooktekst; $chkOnder.Checked = [bool]$Inst.Ondertitels
}
Vul-Velden
function Ververs-Instellingen {
    $st = Zoeker-Installatie-Status
    if ($script:zoekerBezig -or $st -like 'STAP*') {
        if ($st -like 'KLAAR*' -or $st -like 'MISLUKT*') { $script:zoekerBezig = $false; [void](Zoeker-Klaar -Opnieuw) }
    }
    if ($st -like 'STAP*') {
        $lZoeker.Text = 'Bezig met installeren: ' + $st.Substring(5).Trim() + "`r`nJe kunt Kliplab gewoon blijven gebruiken."
        $lZoeker.ForeColor = $cTekst; $kZoeker.Enabled = $false; return
    }
    $kZoeker.Enabled = $true
    if (Zoeker-Klaar) {
        $lZoeker.Text = 'Geinstalleerd en klaar. Kliplab zoekt zelf de leukste momenten na elke stream.' + $(if ($script:zoekerPython) { "`r`nPython: " + $script:zoekerPython } else { '' })
        $lZoeker.ForeColor = $cAccent; $kZoeker.Text = 'Opnieuw installeren'
        if ($st -like 'KLAAR*' -and $script:hulpNaZoeker -ne $true) {
            $script:hulpNaZoeker = $true
            if (Clip-Hulp-Draait) { Stop-ClipHulp; Start-Sleep -Seconds 1 }
            Start-ClipHulp
        }
    } else {
        $tekst = 'Nog niet geinstalleerd. Nodig om zelf momenten te zoeken. Kliplab installeert Python en de onderdelen (internet nodig, ongeveer 200 MB).'
        if ($st -like 'MISLUKT*') { $tekst = $st + "`r`nProbeer het opnieuw. Details: " + $zoekerLog }
        $lZoeker.Text = $tekst; $lZoeker.ForeColor = $cRood; $kZoeker.Text = 'Installeren'
    }
}

# ===== Clips =====
$pClips = Nieuwe-Pagina 'Clips'
$clipsMidden = New-Object System.Windows.Forms.Panel
$clipsMidden.Dock = 'Fill'; $clipsMidden.BackColor = $cKaart; $clipsMidden.Padding = '12,12,12,12'
Rond $clipsMidden 16
$script:lvClips = Lijst
[void]$lvClips.Columns.Add('Naam', 400); [void]$lvClips.Columns.Add('Map', 150); [void]$lvClips.Columns.Add('MB', 60); [void]$lvClips.Columns.Add('Datum', 110)
$lvClips.Add_DoubleClick({ Gekozen-Clips | Select-Object -First 1 | ForEach-Object { Invoke-Item -LiteralPath $_ } })
$clipsMidden.Controls.Add($lvClips)

$clipsBoven = New-Object System.Windows.Forms.FlowLayoutPanel
$clipsBoven.Dock = 'Top'; $clipsBoven.Height = 56; $clipsBoven.BackColor = $cAchter; $clipsBoven.Padding = '0,6,0,0'
$script:cmbBron = New-Object System.Windows.Forms.ComboBox
$cmbBron.DropDownStyle = 'DropDownList'; $cmbBron.FlatStyle = 'Flat'; $cmbBron.BackColor = $cKaart2; $cmbBron.ForeColor = $cTekst
$cmbBron.Width = 320; $cmbBron.Font = $fBasis; $cmbBron.Margin = '0,8,8,0'
'Nieuwe AI-clips (nog niet gesorteerd)', 'Alle AI-clips', 'F9-clips', 'Clips voor socials', 'Vandaag posten' | ForEach-Object { [void]$cmbBron.Items.Add($_) }
$cmbBron.SelectedIndex = 0
$cmbBron.Add_SelectedIndexChanged({ Ververs-Clips })
$clipsBoven.Controls.Add($cmbBron)
$clipsBoven.Controls.Add((Knop 'Vernieuwen' 'gewoon' { Ververs-Clips }))

$clipsRechts = New-Object System.Windows.Forms.FlowLayoutPanel
$clipsRechts.Dock = 'Right'; $clipsRechts.Width = 260; $clipsRechts.FlowDirection = 'TopDown'; $clipsRechts.WrapContents = $false
$clipsRechts.BackColor = $cAchter; $clipsRechts.Padding = '16,0,0,0'; $clipsRechts.AutoScroll = $true
function Breed($k) { $k.AutoSize = $false; $k.Width = 236; $k.Margin = '0,0,0,8'; return $k }
$clipsRechts.Controls.Add((Breed (Knop 'Afspelen' 'hoofd' { Gekozen-Clips | Select-Object -First 1 | ForEach-Object { Invoke-Item -LiteralPath $_ } })))
$clipsRechts.Controls.Add((Breed (Knop 'Laat zien in map' 'gewoon' { Gekozen-Clips | Select-Object -First 1 | ForEach-Object { Start-Process explorer.exe -ArgumentList ('/select,"' + $_ + '"') } })))
$clipsRechts.Controls.Add((Breed (Knop 'Kopie naar Vandaag posten' 'gewoon' {
    $g = Gekozen-Clips; if ($g.Count -eq 0) { return }
    New-Item -ItemType Directory -Force -Path $posten | Out-Null
    foreach ($p in $g) { Copy-Item -LiteralPath $p -Destination (Vrije-Pad $posten (Split-Path -Leaf $p)) }
    Meld ($g.Count.ToString() + ' clip(s) gekopieerd naar Vandaag posten.')
})))
$lSpel = Label-Maak 'Verplaats naar spelmap' $fKlein $cZacht; $lSpel.Margin = '0,12,0,4'; $clipsRechts.Controls.Add($lSpel)
$script:cmbSpel = New-Object System.Windows.Forms.ComboBox
$cmbSpel.FlatStyle = 'Flat'; $cmbSpel.BackColor = $cKaart2; $cmbSpel.ForeColor = $cTekst; $cmbSpel.Width = 236; $cmbSpel.Margin = '0,0,0,8'
$clipsRechts.Controls.Add($cmbSpel)
$clipsRechts.Controls.Add((Breed (Knop 'Verplaatsen' 'gewoon' {
    $g = Gekozen-Clips; $spel = $cmbSpel.Text.Trim()
    if ($g.Count -eq 0 -or $spel -eq '') { return }
    if ($spel -match '[\\/:*?"<>|]') { Meld 'Die mapnaam kan niet.'; return }
    $doelMap = Join-Path $aiMap $spel
    New-Item -ItemType Directory -Force -Path $doelMap | Out-Null
    foreach ($p in $g) { Move-Item -LiteralPath $p -Destination (Vrije-Pad $doelMap (Split-Path -Leaf $p)) }
    Ververs-Clips
})))
$lExtra = Label-Maak 'Naam' $fKlein $cZacht; $lExtra.Margin = '0,12,0,4'; $clipsRechts.Controls.Add($lExtra)
$clipsRechts.Controls.Add((Breed (Knop 'Markeer: muziek eronder' 'gewoon' {
    foreach ($p in (Gekozen-Clips)) {
        $f = Get-Item -LiteralPath $p
        if ($f.BaseName -match ' - MUZIEK$') { continue }
        Rename-Item -LiteralPath $p -NewName (Split-Path -Leaf (Vrije-Pad $f.DirectoryName ($f.BaseName + ' - MUZIEK' + $f.Extension)))
    }
    Ververs-Clips
})))
$clipsRechts.Controls.Add((Breed (Knop 'Andere naam geven' 'gewoon' {
    $g = Gekozen-Clips; if ($g.Count -ne 1) { Meld 'Kies 1 clip.'; return }
    $f = Get-Item -LiteralPath $g[0]
    $nieuw = [Microsoft.VisualBasic.Interaction]::InputBox('Nieuwe naam (zonder .mp4):', 'Andere naam', $f.BaseName)
    $nieuw = $nieuw.Trim()
    if ($nieuw -eq '' -or $nieuw -eq $f.BaseName) { return }
    if ($nieuw -match '[\\/:*?"<>|]') { Meld 'Deze tekens mogen niet in een naam: \ / : * ? " < > |'; return }
    $doel = Join-Path $f.DirectoryName ($nieuw + $f.Extension)
    if (Test-Path -LiteralPath $doel) { Meld 'Die naam bestaat al.'; return }
    Rename-Item -LiteralPath $f.FullName -NewName ($nieuw + $f.Extension)
    $tekst = Join-Path $f.DirectoryName ($f.BaseName + '.txt')
    if (Test-Path -LiteralPath $tekst) { Rename-Item -LiteralPath $tekst -NewName ($nieuw + '.txt') -ErrorAction SilentlyContinue }
    Ververs-Clips
})))
$lWeg = Label-Maak ' ' $fKlein $cZacht; $lWeg.Margin = '0,12,0,4'; $clipsRechts.Controls.Add($lWeg)
$clipsRechts.Controls.Add((Breed (Knop 'Naar prullenbak' 'gevaar' {
    $g = Gekozen-Clips; if ($g.Count -eq 0) { return }
    if (-not (Vraag ($g.Count.ToString() + ' clip(s) naar de prullenbak? Je kunt ze daar nog terughalen.'))) { return }
    foreach ($p in $g) { try { Naar-Prullenbak $p } catch { } }
    Ververs-Clips
})))

$pClips.Controls.Add($clipsMidden)
$pClips.Controls.Add($clipsRechts)
$pClips.Controls.Add($clipsBoven)
[void](Kopregel $pClips 'Kies wat je houdt, wegdoet of gaat posten' 'Clips')
$clipsMidden.BringToFront()

function Gekozen-Clips { return @($lvClips.SelectedItems | ForEach-Object { [string]$_.Tag }) }
function Ververs-Clips {
    $lvClips.BeginUpdate(); $lvClips.Items.Clear()
    $lijst = @()
    switch ($cmbBron.SelectedIndex) {
        0 { $lijst = Get-ChildItem -LiteralPath $aiMap -File -Filter '*.mp4' -ErrorAction SilentlyContinue }
        1 { $lijst = Get-ChildItem -LiteralPath $aiMap -File -Filter '*.mp4' -Recurse -ErrorAction SilentlyContinue }
        2 { $lijst = Get-ChildItem -LiteralPath $f9Map -File -Filter '*.mp4' -Recurse -ErrorAction SilentlyContinue }
        3 { $lijst = Get-ChildItem -LiteralPath $socials -File -Filter '*.mp4' -Recurse -ErrorAction SilentlyContinue }
        4 { $lijst = Get-ChildItem -LiteralPath $posten -File -Filter '*.mp4' -ErrorAction SilentlyContinue }
    }
    foreach ($f in ($lijst | Sort-Object LastWriteTime -Descending)) {
        $it = New-Object System.Windows.Forms.ListViewItem($f.Name)
        [void]$it.SubItems.Add($f.Directory.Name)
        [void]$it.SubItems.Add([string][math]::Round($f.Length / 1MB))
        [void]$it.SubItems.Add($f.LastWriteTime.ToString('dd-MM HH:mm'))
        $it.Tag = $f.FullName
        [void]$lvClips.Items.Add($it)
    }
    $lvClips.EndUpdate()
    $cmbSpel.Items.Clear()
    $spellen = @(@($Inst.Games) + @(Get-ChildItem -LiteralPath $aiMap -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike '_*' } | ForEach-Object { $_.Name })) | Where-Object { $_ } | Sort-Object -Unique
    foreach ($sp in $spellen) { [void]$cmbSpel.Items.Add($sp) }
    if ($cmbSpel.Items.Count -gt 0) { $cmbSpel.SelectedIndex = 0 }
}

# ===== Opslag =====
$pOpslag = Nieuwe-Pagina 'Opslag'
$opsMidden = New-Object System.Windows.Forms.Panel
$opsMidden.Dock = 'Fill'; $opsMidden.BackColor = $cKaart; $opsMidden.Padding = '12,12,12,12'
Rond $opsMidden 16
$script:lvOpn = Lijst
[void]$lvOpn.Columns.Add('Hele opname', 230); [void]$lvOpn.Columns.Add('GB', 70); [void]$lvOpn.Columns.Add('Status', 360)
$opsMidden.Controls.Add($lvOpn)
$opsRechts = New-Object System.Windows.Forms.FlowLayoutPanel
$opsRechts.Dock = 'Right'; $opsRechts.Width = 260; $opsRechts.FlowDirection = 'TopDown'; $opsRechts.WrapContents = $false
$opsRechts.BackColor = $cAchter; $opsRechts.Padding = '16,0,0,0'
$script:lblRuimte = Label-Maak '' $fBasis $cZacht; $lblRuimte.AutoSize = $false; $lblRuimte.Size = '236,60'; $lblRuimte.Margin = '0,0,0,8'
$opsRechts.Controls.Add($lblRuimte)
$opsRechts.Controls.Add((Breed (Knop 'Vernieuwen' 'gewoon' { Ververs-Opslag })))
$opsRechts.Controls.Add((Breed (Knop 'Kies alle geknipte' 'gewoon' { foreach ($it in $lvOpn.Items) { $it.Selected = ($it.SubItems[2].Text -like 'geknipt*') }; [void]$lvOpn.Focus() })))
$opsRechts.Controls.Add((Breed (Knop 'Gekozen naar prullenbak' 'gevaar' {
    $g = @($lvOpn.SelectedItems); if ($g.Count -eq 0) { return }
    $nietKlaar = @($g | Where-Object { $_.SubItems[2].Text -notlike 'geknipt*' -and $_.SubItems[2].Text -notlike 'korte*' })
    $tekst = $g.Count.ToString() + ' hele opname(s) naar de prullenbak?'
    if ($nietKlaar.Count -gt 0) { $tekst += "`r`n`r`nLET OP: " + $nietKlaar.Count + ' daarvan zijn nog NIET geknipt. Daar komen dan geen clips meer van.' }
    $tekst += "`r`n`r`nHeel grote bestanden passen soms niet in de prullenbak. Windows vraagt dan of ze echt weg mogen."
    if (-not (Vraag $tekst)) { return }
    foreach ($it in $g) { try { Naar-Prullenbak ([string]$it.Tag) } catch { } }
    Ververs-Opslag
})))
$pOpslag.Controls.Add($opsMidden)
$pOpslag.Controls.Add($opsRechts)
[void](Kopregel $pOpslag 'Hele opnames die al geknipt zijn, mogen weg' 'Opslag')
$opsMidden.BringToFront()

function Opname-Status($f) {
    $n = $f.BaseName
    if (Test-Path -LiteralPath (Join-Path $knippen ($n + '.gedaan.txt'))) { return 'geknipt, mag weg' }
    if (Test-Path -LiteralPath (Join-Path $knippen ($n + '.txt'))) { return 'wordt geknipt' }
    if (Test-Path -LiteralPath (Join-Path $geluid ($n + '.m4a'))) { return 'momenten zoeken' }
    if ((Test-Path -LiteralPath $kortLijst) -and (Select-String -LiteralPath $kortLijst -SimpleMatch -Pattern ($f.Name + ';') -Quiet)) { return 'korte opname (onder 10 min)' }
    return 'nog niet verwerkt'
}
function Ververs-Opslag {
    $lvOpn.BeginUpdate(); $lvOpn.Items.Clear(); $totaal = 0
    $opn = Get-ChildItem -LiteralPath $videos -File | Where-Object { $_.Name -match $opnamePatroon } | Sort-Object Name -Descending
    foreach ($f in $opn) {
        $it = New-Object System.Windows.Forms.ListViewItem($f.Name)
        [void]$it.SubItems.Add(([math]::Round($f.Length / 1GB, 1)).ToString())
        $st = Opname-Status $f
        [void]$it.SubItems.Add($st)
        if ($st -like 'geknipt*') { $it.ForeColor = $cAccent }
        $it.Tag = $f.FullName; $totaal += $f.Length
        [void]$lvOpn.Items.Add($it)
    }
    $lvOpn.EndUpdate()
    $tekst = 'Samen ' + [math]::Round($totaal / 1GB) + ' GB'
    $vrij = Vrij-GB
    if ($vrij -ne $null) { $tekst += "`r`nNog " + $vrij + ' GB vrij op de schijf' }
    $lblRuimte.Text = $tekst
}

# ===== Logboek =====
$pLog = Nieuwe-Pagina 'Logboek'
$logMidden = New-Object System.Windows.Forms.Panel
$logMidden.Dock = 'Fill'; $logMidden.BackColor = $cKaart; $logMidden.Padding = '16,16,16,16'
Rond $logMidden 16
$script:txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Multiline = $true; $txtLog.ReadOnly = $true; $txtLog.ScrollBars = 'Vertical'; $txtLog.WordWrap = $true
$txtLog.Font = New-Object System.Drawing.Font('Consolas', 10); $txtLog.BackColor = $cKaart; $txtLog.ForeColor = $cTekst
$txtLog.BorderStyle = 'None'; $txtLog.Dock = 'Fill'
$logMidden.Controls.Add($txtLog)
$logBoven = New-Object System.Windows.Forms.FlowLayoutPanel
$logBoven.Dock = 'Top'; $logBoven.Height = 56; $logBoven.BackColor = $cAchter
$logBoven.Controls.Add((Knop 'Vernieuwen' 'gewoon' { Ververs-Log }))
$logBoven.Controls.Add((Knop 'Hele logboek openen' 'gewoon' { if (Test-Path -LiteralPath $logboek) { Invoke-Item -LiteralPath $logboek } }))
$pLog.Controls.Add($logMidden)
$pLog.Controls.Add($logBoven)
[void](Kopregel $pLog 'Wat de clip-hulp gedaan heeft, nieuwste bovenaan' 'Logboek')
$logMidden.BringToFront()
function Ververs-Log {
    if (Test-Path -LiteralPath $logboek) {
        $r = @(Get-Content -LiteralPath $logboek -Tail 300 -Encoding UTF8 | Where-Object { $_ -notlike '*Overgeslagen (korter dan*' })
        [array]::Reverse($r)
        $txtLog.Text = ($r -join "`r`n")
    } else { $txtLog.Text = 'Nog geen logboek.' }
}

# ---------- in elkaar zetten ----------
$form.Controls.Add($inhoud)
$form.Controls.Add($zij)
$inhoud.BringToFront()

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 15000
$timer.Add_Tick({
    if ($paginas['Overzicht'].Visible) { try { Ververs-Start } catch { } }
    if ($paginas['Instellingen'].Visible -or $script:zoekerBezig) { try { Ververs-Instellingen } catch { } }
})
$form.Add_Shown({
    $zijStatus.Location = New-Object System.Drawing.Point(16, ($zij.ClientSize.Height - 100))
    # Oude opstart-snelkoppeling (via Start clip-hulp.bat) omzetten naar de nieuwe, zonder zwart venster
    try {
        if (Test-Path -LiteralPath $opstartLnk) {
            $oud = (New-Object -ComObject WScript.Shell).CreateShortcut($opstartLnk)
            if ((Test-Path -LiteralPath $kliplabExe) -and $oud.TargetPath -ne $kliplabExe) { Zet-Opstarten $true }
            elseif ($oud.TargetPath -like '*.bat') { Zet-Opstarten $true }
        }
    } catch { }
    try { [void](Controleer-PostTaak) } catch { }
    $klaarVoorStart = $false; try { $klaarVoorStart = Ververs-AanDeSlag } catch { }
    if ($eersteKeer -or -not $klaarVoorStart) { Toon-Pagina 'Aan de slag' } else { Toon-Pagina 'Overzicht' }
    # Een keer na de update naar 1.6: aanbieden om de clips in de wachtrij opnieuw te maken
    # (alleen als de momenten-zoeker er is, want die maakt de sterke start en de ondertitels).
    if (-not $eersteKeer -and $klaarVoorStart -and [string]$Inst.OpnieuwGevraagd -ne '1.6') {
        try {
            if (Zoeker-Klaar) {
                $Inst.OpnieuwGevraagd = '1.6'; Bewaar-Instellingen $Inst
                Vraag-WachtrijOpnieuw $true
            }
        } catch { }
    }
    $timer.Start()
})
$script:herstart = $false
$form.Add_FormClosed({
    $timer.Stop()
    try { $script:ytTimer.Stop(); if ($script:ytJob) { Stop-Job $script:ytJob -ErrorAction SilentlyContinue; Exit-UploadLock } } catch { }
    if ($script:herstart) {
        try { New-Item -ItemType Directory -Force -Path (Join-Path $env:APPDATA 'Kliplab') | Out-Null; Set-Content -LiteralPath (Join-Path $env:APPDATA 'Kliplab\herstart.vlag') -Value '1' } catch { }
        try { $script:vensterSlot.ReleaseMutex() } catch { }
        if ($script:hulpHerstart) { Start-ClipHulp }
        if (Test-Path -LiteralPath $kliplabExe) { Start-Process -FilePath $kliplabExe }
    }
})
[void]$form.ShowDialog()
