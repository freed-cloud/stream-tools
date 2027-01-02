# Kliplab - van stream naar clips, op je eigen pc (versie 1.6)
# Alles van streamen in 1 venster: clip-hulp, clips kiezen, mappen, opslag en logboek.
# Verwijderen gaat altijd via de prullenbak en altijd pas na een vraag.

Add-Type -AssemblyName System.Windows.Forms, System.Drawing, Microsoft.VisualBasic
[System.Windows.Forms.Application]::EnableVisualStyles()
# In de taakbalk als Kliplab (met het Kliplab-icoon), niet als Windows PowerShell. Moet voor het eerste venster.
. (Join-Path $PSScriptRoot 'kliplab-taakbalk.ps1'); [void](Kliplab-TaakbalkProces)

# Onverwachte fout: in een logboek zetten en laten zien, in plaats van stil te stoppen.
$script:foutLog = Join-Path $env:APPDATA 'Kliplab\kliplab-fout.txt'
trap {
    $t = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + '  ' + $_.Exception.Message + '  (regel ' + $_.InvocationInfo.ScriptLineNumber + ')'
    try { Add-Content -LiteralPath $script:foutLog -Value $t -Encoding UTF8 } catch { }
    if ($env:KLIPLAB_ROOKTEST) { try { Add-Content -LiteralPath $env:KLIPLAB_ROOKTEST -Value ('FOUT ' + $t) -Encoding UTF8 } catch { }; [Environment]::Exit(1) }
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
$KliplabVersie = '1.41.0'
$app     = $PSScriptRoot                                           # programmabestanden
. (Join-Path $app 'onderdelen.ps1')                                # standaardmappen, ffmpeg en Python zoeken
. (Join-Path $app 'kliplab-namen.ps1')                             # alles heet Kliplab (clips, gegevens, taak)
. (Join-Path $app 'bijwerken.ps1')                                 # nieuwe versie zoeken en veilig installeren
. (Join-Path $app 'storingen.ps1')                                 # waar de clip-hulp op vastloopt
. (Join-Path $app 'game-herkenning.ps1')                           # game per stream (clips zonder game)

# ---------- instellingen (per gebruiker, in %APPDATA%\Kliplab) ----------
$cfgMap = Join-Path $env:APPDATA 'Kliplab'
$cfgPad = Join-Path $cfgMap 'instellingen.json'
$zoekerLog = Join-Path $cfgMap 'zoeker-installatie.txt'
function Standaard-Instellingen {
    $m = Kliplab-Standaardmappen
    return [ordered]@{
        Namen      = ''
        OndertitelNamen = ''      # namen en woorden voor de ondertitels, met komma's; "Tarek = Tadek" vervangt altijd
        Kanaal     = ''
        Omschrijving = ''
        Hashtags   = ''
        Doelgroep  = ''           # voor wie de clips zijn (maak-staand.ps1 geeft dit mee aan de AI)
        Zoekwoorden = ''          # woorden waarop die kijkers zoeken, met komma's
        Watermerk  = $true
        OpnameMap  = $m.OpnameMap
        DataMap    = $m.DataMap
        AiMap      = $m.AiMap
        F9Map      = $m.F9Map
        SocialsMap = $m.SocialsMap
        Games      = @()
        ObsPad     = 'C:\Program Files\obs-studio\bin\64bit\obs64.exe'
        MicSporen  = ''           # elke microfoon op een eigen geluidsspoor (obs-sporen.ps1): "3|1=Sam|2=Lisa"; leeg = alles op een spoor
        MomentenLuisteren = $true # bij het kiezen van momenten ook luisteren of er iets geroepen wordt (zoek_momenten.py --luister)
        ObsGekoppeld = $false     # OBS koppelen is gedaan (opnamemap en Live-check komen uit OBS zelf)
        # Viraal (maak-staand.ps1 en de Clip-poster lezen deze ook)
        SterkeStart = $true
        Hooktekst  = $true
        ChatHook   = $true        # reageer je op je Twitch-chat, dan komt dat bericht in beeld (chat.ps1); vinkje bij Viraal > Clip-recept
        Ondertitels = $true
        AutoZoom   = $true        # op het hoogtepunt even inzoomen op het spelbeeld
        HookSoort  = 'wissel'     # soort hooktekst: wissel (om en om, om te leren wat werkt) of vraag/schok/uitspraak/herkenning/eigen
        StiltesKnippen = $true    # dode stukken (lang stil en het beeld staat stil) uit de clip knippen; vinkje bij Viraal > Clip-recept
        ProBewerking = $false     # elke nieuwe clip met de Pro-bewerking (anders alleen via Clips > Aanpassen > Pro-bewerking)
        ClipStijl  = 'automatisch' # stijl van de staande clips: automatisch (per game, leert wat werkt), reactie, chaos, filmisch of klassiek
        Opmaak     = 'automatisch' # beeld van de staande clips: automatisch (kijkt per moment wat past, leert wat werkt), gesplitst, heel of webcam
        BeeldKijken = $true       # naar de webcam kijken (gezichten en beweging, op deze pc) voor de zoom en de opmaak
        MinScore   = 30
        LangsteClip = 60          # de langste staande clip (35, 45 of 60 s); korter als het moment niet meer nodig heeft
        OndertitelModel = ''
        ClaudeModel = ''          # ander model voor je Claude-sleutel (alleen met de hand in instellingen.json); leeg = het gewone model
        OpnieuwGevraagd = ''      # versie waarbij al gevraagd is of de wachtrij opnieuw gemaakt mag worden
        NamenOmgezet = $false     # oude clipnamen "Replay ..." zijn omgezet naar "Kliplab ..." (kliplab-namen.ps1)
        Animaties  = $true        # beweging in het venster (kaarten die oplichten, hover); uit bij Instellingen > Deze pc
        Venster    = ''           # plek en maat van het venster bij het sluiten (x,y,breed,hoog,max); zo opent Kliplab weer
        VanzelfBijwerken = $true  # de clip-hulp werkt Kliplab zelf bij als je niet streamt (vinkje bij Instellingen > Deze pc)
        SpraakClip = $false       # tijdens de stream "Kliplab, clip dat" zeggen maakt een clip van de laatste 30 seconden (spraak.ps1)
        UpdateOvergeslagen = ''   # versie waarvoor de gebruiker 'Nee' zei bij bijwerken (geen vraag meer bij de start; hij blijft wel bovenin staan)
    }
}
# Wat Kliplab uit je cijfers van YouTube en Instagram geleerd heeft (geleerd.json, gemaakt bij het wekelijks ophalen van de cijfers).
function Geleerd-Tekst {
    $g = $null
    try { $p = Join-Path $cfgMap 'geleerd.json'; if (Test-Path -LiteralPath $p) { $g = Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json } } catch { }
    if (-not $g -or -not $g.hooksoort) { return 'Kliplab leert van je views op Instagram en YouTube welke soort hooktekst en zoom kijkers het best vasthouden. Dat begint zodra er cijfers zijn (een keer per week).' }
    $t = 'Geleerd uit ' + [int]$g.clips + ' clips (' + [string]$g.datum + '): '
    # Met cijfers over de eerste 3 seconden kiest Kliplab daarop (leren.ps1); dat staat er dan los bij.
    $slim = $g.PSObject.Properties['slim'] -and $g.slim -and [int]$g.slim.hook.metingen -gt 0
    if ($slim) { $t += $(if ([string]$g.slim.hook.beste) { 'hooktekst "' + [string]$g.slim.hook.beste + '" houdt in de eerste seconden de meeste mensen vast' } else { 'nog geen soort hooktekst die duidelijk beter werkt' }) }
    elseif ([string]$g.hooksoort.beste) { $t += 'hooktekst "' + [string]$g.hooksoort.beste + '" werkt het best' } else { $t += 'nog te weinig clips per soort hooktekst (' + [int]$g.hooksoort.nodig + ' nodig)' }
    if ([string]$g.zoom.beste) { $t += ', ' + [string]$g.zoom.beste + ' werkt beter' }
    if ($g.stijl -and [string]$g.stijl.beste) { $t += ', clipstijl "' + [string]$g.stijl.beste + '" werkt het best' }
    if ($g.opmaak -and [string]$g.opmaak.beste) { $t += ', opmaak "' + @{ gesplitst = 'webcam boven, spel onder'; heel = 'heel streambeeld'; webcam = 'webcam groot' }[[string]$g.opmaak.beste] + '" werkt het best' }
    return $t + '. Meer bij Viraal > Cijfers nu ophalen.'
}
# OBS automatisch koppelen (en Schoon-Pad).
. (Join-Path $app 'obs-koppeling.ps1')
. (Join-Path $app 'obs-sporen.ps1')                               # elke microfoon op een eigen geluidsspoor
function Lees-Instellingen {
    $i = Standaard-Instellingen
    if (Test-Path -LiteralPath $cfgPad) {
        try {
            $j = Get-Content -LiteralPath $cfgPad -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($p in $j.PSObject.Properties) { if ($i.Contains($p.Name) -and $null -ne $p.Value) { $i[$p.Name] = $p.Value } }
        } catch { }
    }
    $i.Games = @($i.Games | Where-Object { $_ })
    # Mappen die eerder met dubbele backslashes uit OBS zijn overgenomen.
    foreach ($k in 'OpnameMap', 'DataMap', 'AiMap', 'F9Map', 'SocialsMap') { $i[$k] = Schoon-Pad ([string]$i[$k]) }
    return $i
}
function Bewaar-Instellingen($i) {
    New-Item -ItemType Directory -Force -Path $cfgMap | Out-Null
    ([pscustomobject]$i) | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $cfgPad -Encoding UTF8
}
$eersteKeer = -not (Test-Path -LiteralPath $cfgPad)
$Inst = Lees-Instellingen
# Bij de eerste start alvast invullen waar OBS staat en waar het opneemt.
. (Join-Path $app 'kliplab-map.ps1')                               # alles in een map: Video's\Kliplab
$kliplabMap = Join-Path ([Environment]::GetFolderPath('MyVideos')) 'Kliplab'
if ($eersteKeer) {
    try {
        $k = Koppel-Obs
        if ($k.ObsExe) { $Inst.ObsPad = [string]$k.ObsExe }
        if ($k.OpnameMap) { $Inst.OpnameMap = [string]$k.OpnameMap }
    } catch { }
}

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

# Kliplab-account met tweestapsverificatie: eerst inloggen, dan pas het venster.
. (Join-Path $app 'account.ps1')
. (Join-Path $app 'kluis.ps1')                                    # geposte clips versleuteld bewaren
try { Kluis-Opruimen } catch { }
if (-not (Kliplab-AccountPoort)) { try { $script:vensterSlot.ReleaseMutex() } catch { }; exit 0 }
$geluid  = Join-Path $root 'Geluid'
$knippen = Join-Path $root 'Knippen'
$aiMap   = [string]$Inst.AiMap
$f9Map   = [string]$Inst.F9Map
$socials = [string]$Inst.SocialsMap
$posten  = Join-Path $socials 'Vandaag posten'
$gepost  = Join-Path $socials 'Gepost'                               # hier staat de kluis (.mp4.kliplab)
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
$posterApp = Kliplab-Gegevensmap 'Posten' 'ClipPoster'          # vroeger %APPDATA%\ClipPoster
$checkApp  = Kliplab-Gegevensmap 'Live-check' 'StreamCheck'     # vroeger %APPDATA%\StreamCheck
# Door Kliplab gemaakte clips met de oude naam ("Replay ...") een keer omzetten naar "Kliplab ...".
# OBS-opnames en F9-clips (replays uit OBS) houden hun OBS-naam. Clips die nu open staan volgen de volgende keer.
if (-not $Inst.NamenOmgezet) {
    try {
        [void](Zet-ClipnamenOm @($aiMap, $socials, $knippen, (Join-Path $hulp 'opnieuw')))
        $Inst.NamenOmgezet = $true
        Bewaar-Instellingen $Inst
    } catch { }
}
$opnamePatroon = '^\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}\.(mp4|mkv|mov|flv|ts)$'
$VINK = [string][char]0x2713

# ---------- kleuren en letters (stijl Aurora Bento) ----------
# Bijna zwart met zachte kleurvlekken (aurora) die langzaam bewegen, daarover grote afgeronde tegels met een glazen rand.
# Koppen en grote getallen in Unbounded (meegeleverd), de rest in Segoe UI.
function Kleur([string]$hex) { return [System.Drawing.ColorTranslator]::FromHtml($hex) }
$cAchter  = Kleur '#05060C'
$cZij     = Kleur '#0B0D16'
$cKaart   = Kleur '#11131E'      # tegel (effen, zodat tekst er netjes op staat)
$cKaart2  = Kleur '#1A1D2B'      # knop, invoerveld
$cRand    = Kleur '#2A2F45'      # glazen rand
$cTekst   = Kleur '#F1F3FA'
$cZacht   = Kleur '#B4BAD4'
$cAccent  = Kleur '#C8F560'
$cAccentD = Kleur '#1C2412'
$cCyaan   = Kleur '#38E1F0'      # tweede accent: eind van het verloop
$cRood    = Kleur '#FF8A7A'
$cPaars   = Kleur '#A78BFA'
$cZweef   = Kleur '#242838'      # knop onder de muis
$cAccentL = Kleur '#D7FA86'      # hoofdknop onder de muis
$cSelectie = Kleur '#1A2A22'     # gekozen regel in een lijst
$cAurora  = @((Kleur '#4C7DFF'), (Kleur '#FF8A3D'))   # vaste kleuren van de aurora (plus de kanaalkleur)
$fBasis   = New-Object System.Drawing.Font('Segoe UI', 10)
$fKlein   = New-Object System.Drawing.Font('Segoe UI', 9)
$fVet     = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
$fKop     = New-Object System.Drawing.Font('Segoe UI Semibold', 13)
# Unbounded: meegeleverd lettertype voor koppen en grote getallen. Voor GDI+ (Font) en voor GDI (TextRenderer, labels)
# allebei geregistreerd, alleen voor dit programma. Lukt dat niet, dan gewoon Segoe UI.
function Lettertype-Unbounded([single]$grootte) {
    if ($script:famUnbounded) { try { return (New-Object System.Drawing.Font($script:famUnbounded, $grootte, [System.Drawing.FontStyle]::Regular)) } catch { } }
    return (New-Object System.Drawing.Font('Segoe UI Semibold', $grootte))
}
$script:famUnbounded = $null
try {
    $ttf = Join-Path $app 'Unbounded-SemiBold.ttf'
    if (Test-Path -LiteralPath $ttf) {
        try { Add-Type -Namespace Kliplab -Name Letters -ErrorAction Stop -MemberDefinition '[DllImport("gdi32.dll", CharSet = CharSet.Unicode)] public static extern int AddFontResourceEx(string pad, uint fl, IntPtr res);' } catch { }
        [void][Kliplab.Letters]::AddFontResourceEx($ttf, 0x10, [IntPtr]::Zero)   # 0x10 = alleen voor Kliplab
        $script:letterVerz = New-Object System.Drawing.Text.PrivateFontCollection
        $script:letterVerz.AddFontFile($ttf)
        if ($script:letterVerz.Families.Count -gt 0) { $script:famUnbounded = $script:letterVerz.Families[0] }
    }
} catch { $script:famUnbounded = $null }
$fTitel   = Lettertype-Unbounded 22
$fGroot   = Lettertype-Unbounded 15
$fReus    = Lettertype-Unbounded 30     # groot getal op een tegel
$fHeld    = Lettertype-Unbounded 24     # begroeting op Overzicht
$bKop     = New-Object System.Drawing.SolidBrush($cKaart2)
# Kleur van het gekozen kanaal. Getekende onderdelen (gloedranden, hoofdknoppen) lezen hem uit deze tabel, zodat een
# ander kanaal zijn eigen kleur krijgt, met een vloeiende overgang (Start-KanaalOvergang).
$script:Thema = @{ A1 = $cAccent; A2 = $cCyaan; L1 = $cAccentL; L2 = (Kleur '#7AF0F8') }
$script:Keuzes = New-Object System.Collections.Generic.List[object]   # alle keuzelijsten (voor hun accentkleur)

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
# -Snel (voor het verversen van Overzicht elke 15 seconden): het zoeken in alle processen (traag, liet het venster
# even haperen) hooguit 1 keer per minuut; het slot van de clip-hulp zelf wordt altijd meteen bekeken.
$script:hulpZoek = @{ Tijd = [datetime]::MinValue; Draait = $false }
function Clip-Hulp-Draait([switch]$Snel) {
    $m = $null
    try { if ([System.Threading.Mutex]::TryOpenExisting('Local\Kliplab-ClipHulp', [ref]$m)) { $m.Dispose(); return $true } } catch { }
    if ($Snel -and ((Get-Date) - $script:hulpZoek.Tijd).TotalSeconds -lt 60) { return $script:hulpZoek.Draait }
    $d = ((Clip-Hulp-Processen).Count -gt 0)
    $script:hulpZoek.Tijd = Get-Date; $script:hulpZoek.Draait = $d
    return $d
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


# ---------- momenten-zoeker (Python) ----------
$script:zoekerKlaar = $null
function Zoeker-Klaar([switch]$Opnieuw) {
    if ($script:zoekerKlaar -ne $null -and -not $Opnieuw) { return $script:zoekerKlaar }
    $script:zoekerKlaar = $false; $script:zoekerPython = ''
    $script:ffmpegPad = Zoek-Ffmpeg
    if (-not $script:ffmpegPad -or -not (Zoek-Ffprobe $script:ffmpegPad)) { return $false }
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
    # Waar de clip-hulp op vastloopt. Ook voor Controle van de wachtrij (Get-Checks in ClipPoster.ps1).
    $st = @(Storing-Nu $hulp); $script:StoringRegels = @($st | ForEach-Object { [string]$_.Tekst })
    if ($script:posterGeladen) { try { $im = Get-InstaMeetTekst; if ($im) { $script:StoringRegels += $im } } catch { } }
    $vast = @($st | ForEach-Object { [string]$_.Sleutel })
    $wacht = @(Get-ChildItem -LiteralPath $geluid -File -Filter '*.m4a' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike '*.bezig.m4a' -and $vast -notcontains ('zoek:' + $_.BaseName) } |
        Where-Object { -not (Test-Path -LiteralPath (Join-Path $knippen ($_.BaseName + '.txt'))) -and
                       -not (Test-Path -LiteralPath (Join-Path $knippen ($_.BaseName + '.gedaan.txt'))) })
    $teKnippen = @(Get-ChildItem -LiteralPath $knippen -File -Filter '*.txt' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike '*.gedaan.txt' -and $vast -notcontains ('knip:' + $_.BaseName) })
    $bezig = @(Get-ChildItem -LiteralPath $geluid -File -Filter '*.bezig.*' -ErrorAction SilentlyContinue)
    if ($bezig.Count -gt 0) { $regels += 'Bezig: geluid en beeld uit een nieuwe opname halen.' }
    if ($wacht.Count -gt 0) { $regels += ('Momenten zoeken voor: ' + (($wacht | ForEach-Object { $_.BaseName }) -join ', ')) }
    if ($teKnippen.Count -gt 0) { $regels += ('Kniplijst klaar, wordt nu geknipt: ' + (($teKnippen | ForEach-Object { $_.BaseName }) -join ', ')) }
    if ($regels.Count -eq 0) { $regels += $(if ($script:StoringRegels.Count) { 'Kliplab wacht op je volgende stream, maar niet alles lukt.' } else { 'Alles is bij. Kliplab wacht op je volgende stream.' }) }
    $regels += @($script:StoringRegels | Select-Object -First 4 | ForEach-Object { 'Let op: ' + $_ })
    if ($script:StoringRegels.Count -gt 4) { $regels += ('En nog {0}. Zie Clips > Hele wachtrij > Controle van de wachtrij.' -f ($script:StoringRegels.Count - 4)) }
    if (-not (Zoeker-Klaar)) { $regels += 'Let op: de onderdelen (ffmpeg en de momenten-zoeker) zijn nog niet geïnstalleerd. Ga naar Aan de slag en klik bij Onderdelen op Installeren.' }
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
# Dunne, gladde rand om een afgeronde kaart, met bovenaan een lichtlijn van limoen naar cyaan (de 'neon'-look).
# De lijn staat stil: geen lichtje dat er vanzelf overheen glijdt (dat vonden gebruikers storend, 1.18.0).
function Gloed-Rand($c, [int]$r, [switch]$Licht) {
    $rand = $cRand; $thema = $script:Thema; $licht = [bool]$Licht; $bw = $script:Bw
    $st = Bw-Staat $c; $st.Licht = $licht
    $teken = {
        param($s, $e)
        if ($s.Width -lt 8 -or $s.Height -lt 8) { return }
        $a1 = $thema.A1; $a2 = $thema.A2
        # Beweging: q = hoe ver de kaart is met oplichten (0 = net op de pagina, 1 = klaar; voor zijn beurt -1).
        $q = 1.0
        if ($bw.Aan -and $bw.T -lt $st.Start + 0.7) { $q = ($bw.T - $st.Start) / 0.6; if ($q -gt 1.0) { $q = 1.0 } }
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
        $d = $r * 2; $w = $s.Width - 1; $h = $s.Height - 1
        # Op halve pixels: dan is de lijn van 1 pixel scherp (niet uitgesmeerd over 2 pixels).
        $p = New-Object System.Drawing.Drawing2D.GraphicsPath
        $hd = [single]($d - 1)
        $p.AddArc([single]0.5, [single]0.5, $hd, $hd, 180, 90); $p.AddArc([single]($w - $d + 0.5), [single]0.5, $hd, $hd, 270, 90)
        $p.AddArc([single]($w - $d + 0.5), [single]($h - $d + 0.5), $hd, $hd, 0, 90); $p.AddArc([single]0.5, [single]($h - $d + 0.5), $hd, $hd, 90, 90); $p.CloseFigure()
        # Tijdens het oplichten gloeit de rand even in de accentkleur en dooft dan uit naar de gewone rand.
        # Muis boven de kaart (h): de rand licht vloeiend op.
        $m = 0.5 * $st.H
        if ($q -ge 0.0 -and $q -lt 1.0) { $m = [Math]::Max($m, 0.8 * (1.0 - $q)) }
        $rk = $rand
        if ($m -gt 0.0) {
            $rk = [System.Drawing.Color]::FromArgb([int]($rand.R + ($a1.R - $rand.R) * $m), [int]($rand.G + ($a1.G - $rand.G) * $m), [int]($rand.B + ($a1.B - $rand.B) * $m))
        }
        $pen = New-Object System.Drawing.Pen($rk, 1); $g.DrawPath($pen, $p); $pen.Dispose(); $p.Dispose()
        if ($licht -and $q -gt 0.0) {
            # Lichtlijn bovenaan: fel in het midden-links, vervaagt naar de randen. Bij het oplichten groeit hij van links naar rechts.
            $u = 1.0 - [Math]::Pow(1.0 - $q, 3)
            $breed = [int](($w - $d) * $u)
            if ($breed -ge 2) {
                $vak = New-Object System.Drawing.Rectangle($r, 0, [Math]::Max(2, $w - $d), 2)
                $vb = New-Object System.Drawing.Drawing2D.LinearGradientBrush($vak, $a1, $a2, 0.0)
                $mix = New-Object System.Drawing.Drawing2D.ColorBlend(4)
                $mix.Colors = @([System.Drawing.Color]::FromArgb(0, $a1), [System.Drawing.Color]::FromArgb(200, $a1), [System.Drawing.Color]::FromArgb(160, $a2), [System.Drawing.Color]::FromArgb(0, $a2))
                $mix.Positions = [single[]]@(0.0, 0.25, 0.7, 1.0)
                $vb.InterpolationColors = $mix
                $g.SmoothingMode = 'None'
                $g.FillRectangle($vb, $r, 0, $breed, 1); $vb.Dispose()
            }
        }
    }.GetNewClosure()
    $c.Add_Paint($teken)
    $c.Add_Resize({ param($s, $e) $s.Invalidate() })
    if ($licht) { $script:Gloeden.Add($c) }   # bij een kanaalwissel opnieuw tekenen (lichtlijn in de kanaalkleur)
    $script:BwRanden.Add($c)
}
# Aurora: zachte kleurvlekken achter alles (kanaalkleur, blauw en oranje). Ze staan stil.
# Een klein plaatje (64 x 40) wordt opgeblazen tot de grootte van het venster: dat geeft vanzelf de zachte randen,
# en het kost weinig. Elk vlak (balk bovenaan, menu, pagina, inhoud) tekent het stuk dat achter hem ligt.
$script:Aurora = @{ Bmp = $null; Sleutel = ''; Attr = $null; Vlakken = (New-Object System.Collections.Generic.List[object]); Inh = (New-Object System.Collections.Generic.HashSet[object]); Kids = (New-Object System.Collections.Generic.HashSet[object]); Laatst = -10.0 }
function Aurora-Beeld {
    $bw = $script:Bw
    $t = 0.0   # de aurora staat stil (bewegen liet 4 keer per seconde het hele venster opnieuw tekenen)
    $a1 = $script:Thema.A1
    $sleutel = [string]$t + '|' + $a1.ToArgb()
    $au = $script:Aurora
    if ($au.Bmp -and $au.Sleutel -eq $sleutel) { return $au.Bmp }
    $w = 64; $h = 40
    if (-not $au.Bmp) { $au.Bmp = New-Object System.Drawing.Bitmap($w, $h) }
    $g = [System.Drawing.Graphics]::FromImage($au.Bmp)
    try {
        $g.Clear($cAchter); $g.SmoothingMode = 'AntiAlias'
        # Drie vlekken, elk met een eigen trage baan (16 tot 20 seconden rond).
        $vlekken = @(
            @{ K = $a1;           X = 0.28; Y = 0.10; R = 0.42; A = 95;  P = 16.0; F = 0.0 },
            @{ K = $cAurora[0];   X = 0.86; Y = 0.55; R = 0.46; A = 125; P = 20.0; F = 1.7 },
            @{ K = $cAurora[1];   X = 0.50; Y = 1.05; R = 0.36; A = 80;  P = 17.0; F = 3.1 })
        foreach ($v in $vlekken) {
            $hoek = 2.0 * [Math]::PI * ($t / $v.P) + $v.F
            $cx = ($v.X + 0.07 * [Math]::Sin($hoek)) * $w
            $cy = ($v.Y + 0.08 * [Math]::Cos($hoek * 0.8)) * $h
            $rx = $v.R * $w * (1.0 + 0.08 * [Math]::Sin($hoek * 1.3)); $ry = $rx * 0.8
            $p = New-Object System.Drawing.Drawing2D.GraphicsPath
            $p.AddEllipse([single]($cx - $rx), [single]($cy - $ry), [single](2 * $rx), [single](2 * $ry))
            $pb = New-Object System.Drawing.Drawing2D.PathGradientBrush($p)
            $pb.CenterColor = [System.Drawing.Color]::FromArgb([int]$v.A, $v.K)
            $pb.SurroundColors = @([System.Drawing.Color]::FromArgb(0, $v.K))
            $g.FillPath($pb, $p); $pb.Dispose(); $p.Dispose()
        }
    } finally { $g.Dispose() }
    if (-not $au.Attr) { $au.Attr = New-Object System.Drawing.Imaging.ImageAttributes; $au.Attr.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY) }
    $au.Sleutel = $sleutel
    return $au.Bmp
}
# Tekent de aurora op vlak $c, zoals hij achter dat vlak in het venster ligt.
# -Inhoud: de inhoud van een scrollvlak; de aurora schuift dan mee met de inhoud (geen vegen bij scrollen).
# Waar ligt onderdeel $c in de aurora? Binnen de inhoud van een scrollvlak schuift de aurora mee met de inhoud
# (geen vegen bij scrollen); daarbuiten ligt hij vast in het venster. Geeft x, y en de hoogte van de aurora.
function Aurora-Oorsprong($c) {
    $leeg = [System.Drawing.Point]::Empty
    $a = $c
    while ($a -and -not $script:Aurora.Inh.Contains($a)) { $a = $a.Parent }
    if ($a -and $a.Parent) {
        $pt = $form.PointToClient($a.Parent.PointToScreen($leeg))
        $x = $pt.X + $a.Left; $y = $pt.Y
        if ($a -ne $c) { $rel = $a.PointToClient($c.PointToScreen($leeg)); $x += $rel.X; $y += $rel.Y }
        return @($x, $y, [Math]::Max($form.ClientSize.Height, $a.Height))
    }
    $pt = $form.PointToClient($c.PointToScreen($leeg))
    return @($pt.X, $pt.Y, $form.ClientSize.Height)
}
# Alleen in de rooktest: hoeveel tijd gaat er per soort tekenwerk in zitten (ms opgeteld).
$script:Meet = $(if ($env:KLIPLAB_ROOKTEST) { @{} } else { $null })
function Meet([string]$naam, $sw, $wie = $null) {
    if ($null -eq $script:Meet) { return }
    $script:Meet[$naam] = [double]$script:Meet[$naam] + $sw.Elapsed.TotalMilliseconds
    $script:Meet[$naam + ' (keer)'] = [int]$script:Meet[$naam + ' (keer)'] + 1
    # Spoor voor de rooktest: elke 3000 tekenbeurten een regel met wat er het meest getekend wordt.
    $script:MeetN++
    if ($wie) { try {
        $tx = [string]$wie.Text
        if (-not $tx -and $wie.Controls.Count -gt 0) { $tx = '(' + [string]$wie.Controls[0].Text + ')' }
        $tx = $tx.Replace("`n", ' '); $tx = $tx.Substring(0, [Math]::Min(30, $tx.Length))
        $k = $wie.GetType().Name + ':' + $tx + '@' + $(if ($wie.Parent) { $wie.Parent.GetType().Name } else { '-' }) + ' ' + $wie.Width + 'x' + $wie.Height
        $script:MeetWie[$k] = [int]$script:MeetWie[$k] + 1 } catch { } }
    if (($script:MeetN % 3000) -eq 0 -and $env:KLIPLAB_ROOKTEST) {
        $top = (@($script:MeetWie.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 6) | ForEach-Object { $_.Key + '=' + $_.Value }) -join ' | '
        $st = ''
        try {
            $bw = $script:Bw; $open = 0; foreach ($c in $script:BwRanden) { $s2 = $bw.Staat[$c]; if ($s2 -and ($s2.H -ne $s2.Doel -or -not $s2.Klaar)) { $open++ } }
            $sv = $raster.Parent
            $st = ('  [venster {0}, schuifbalk {1}, klok {2} interval {3}, kaarten open {4}, kaart-maat {5}, wachtrij-maat {6}, muis {7}]' -f $form.ClientSize, $sv.VerticalScroll.Visible, $bw.T, $script:bwTimer.Interval, $open, $script:Meet['kaart-maat (keer)'], $script:Meet['wachtrij-maat (keer)'], $form.PointToClient([System.Windows.Forms.Cursor]::Position))
        } catch { $st = '  [' + $_.Exception.Message + ']' }
        try { Add-Content -LiteralPath ($env:KLIPLAB_ROOKTEST + '.voortgang') -Value ('{0:HH:mm:ss.fff} tekenbeurten {1}: {2}{3}' -f (Get-Date), $script:MeetN, $top, $st) } catch { }
        $script:MeetWie.Clear()
    }
}
$script:MeetN = 0; $script:MeetWie = @{}
function Teken-Aurora($c, $g, [switch]$Inhoud) {
    if (-not $form -or $form.ClientSize.Width -lt 10) { return }
    $msw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $o = Aurora-Oorsprong $c
        $bmp = Aurora-Beeld
        # Alleen het stuk tekenen dat echt opnieuw moet (het vak dat Windows vraagt, binnen dit onderdeel):
        # het hele venster opblazen voor elk onderdeel kostte seconden per beeldje.
        $vak = [System.Drawing.Rectangle]::Intersect([System.Drawing.Rectangle]::Ceiling($g.VisibleClipBounds), (New-Object System.Drawing.Rectangle(0, 0, $c.Width, $c.Height)))
        if ($vak.Width -lt 1 -or $vak.Height -lt 1) { return }
        $sx = $bmp.Width / [double]$form.ClientSize.Width; $sy = $bmp.Height / [double]$o[2]
        $oudI = $g.InterpolationMode; $oudP = $g.PixelOffsetMode
        $g.InterpolationMode = 'Bilinear'; $g.PixelOffsetMode = 'Half'
        $g.DrawImage($bmp, $vak, [single](($vak.X + $o[0]) * $sx), [single](($vak.Y + $o[1]) * $sy), [single]($vak.Width * $sx), [single]($vak.Height * $sy), [System.Drawing.GraphicsUnit]::Pixel, $script:Aurora.Attr)
        $g.InterpolationMode = $oudI; $g.PixelOffsetMode = $oudP
    } catch { }
    Meet 'aurora' $msw $c
}
# Tekent wat er achter onderdeel $c ligt (aurora of de kleur van de ouder). $true = het was de aurora.
function Teken-Achter($c, $g) {
    $p = $c.Parent
    while ($p -and $p.BackColor.A -lt 255) { $p = $p.Parent }
    if (-not $p) { return $false }
    if ($script:Aurora.Vlakken.Contains($p)) { Teken-Aurora $c $g; return $true }
    $b = New-Object System.Drawing.SolidBrush($p.BackColor); $g.FillRectangle($b, 0, 0, $c.Width, $c.Height); $b.Dispose()
    if ($script:AchterExtra.ContainsKey($p)) {
        $pt = $p.PointToClient($c.PointToScreen([System.Drawing.Point]::Empty))
        $bew = $g.Save(); $g.TranslateTransform(-$pt.X, -$pt.Y)
        try { & $script:AchterExtra[$p] $p $g } catch { }
        $g.Restore($bew)
    }
    return $false
}
$script:AchterExtra = @{}   # vlak -> tekening die het zelf over zijn achtergrond zet (zie Teken-HulpVlek)
# Afgerond vlak met gladde hoeken (geen Region: die geeft kartelranden). De hoeken krijgen wat erachter ligt,
# daarna wordt de vorm met anti-aliasing in de eigen kleur gevuld. Gloed-Rand tekent er daarna de rand op.
$script:GladR = @{}
$script:GladVlakken = New-Object System.Collections.Generic.List[object]
$script:AuroraGlad = New-Object System.Collections.Generic.HashSet[object]   # vlakken met de aurora in hun hoeken
function Glad-Vlak($c, [int]$r) {
    $script:GladR[$c] = $r
    $script:GladVlakken.Add($c)
    $c.Add_Paint({ param($s, $e) $msw = [Diagnostics.Stopwatch]::StartNew(); try { Teken-GladVlak $s $e.Graphics } catch { }; Meet 'hoeken' $msw $s })
    $c.Add_Resize({ param($s, $e) $s.Invalidate(); if ($null -ne $script:Meet) { $script:Meet['kaart-maat (keer)'] = [int]$script:Meet['kaart-maat (keer)'] + 1 } })
}
function Hoek-Regio($w, $h, $r) {
    $reg = New-Object System.Drawing.Region((New-Object System.Drawing.Rectangle(0, 0, ($r + 1), ($r + 1))))
    $reg.Union((New-Object System.Drawing.Rectangle(($w - $r - 1), 0, ($r + 1), ($r + 1))))
    $reg.Union((New-Object System.Drawing.Rectangle(0, ($h - $r - 1), ($r + 1), ($r + 1))))
    $reg.Union((New-Object System.Drawing.Rectangle(($w - $r - 1), ($h - $r - 1), ($r + 1), ($r + 1))))
    return $reg
}
function Teken-GladVlak($s, $g) {
    $w = $s.Width; $h = $s.Height; $r = [int]$script:GladR[$s]
    if ($w -lt 2 * $r + 2 -or $h -lt 2 * $r + 2) { return }
    # Per hoek apart (vier kleine vakjes): de aurora over de hele kaart tekenen voor alleen de hoeken was te traag.
    $q = $r + 1; $oud = $g.Clip
    foreach ($hk in @((New-Object System.Drawing.Rectangle(0, 0, $q, $q)), (New-Object System.Drawing.Rectangle(($w - $q), 0, $q, $q)),
                      (New-Object System.Drawing.Rectangle(0, ($h - $q), $q, $q)), (New-Object System.Drawing.Rectangle(($w - $q), ($h - $q), $q, $q)))) {
        $g.Clip = $oud; $g.SetClip($hk, [System.Drawing.Drawing2D.CombineMode]::Intersect)
        if ($g.IsVisibleClipEmpty) { continue }
        if (Teken-Achter $s $g) { [void]$script:AuroraGlad.Add($s) }
    }
    $reg = Hoek-Regio $w $h $r
    $g.Clip = $oud; $g.SetClip($reg, [System.Drawing.Drawing2D.CombineMode]::Intersect)
    $g.SmoothingMode = 'AntiAlias'
    $pad = Rond-Pad 0 0 $w $h $r
    $b = New-Object System.Drawing.SolidBrush($s.BackColor); $g.FillPath($b, $pad); $b.Dispose(); $pad.Dispose()
    $g.Clip = $oud; $reg.Dispose()
}
# (Geen GetNewClosure: dan zijn de eigen functies van Kliplab niet te zien. Welke vlakken inhoud zijn, staat in Aurora.Inh.)
# -Kinderen: het vlak heeft doorzichtige teksten; die moeten mee opnieuw getekend worden als de aurora beweegt.
function Aurora-Vlak($c, [switch]$Inhoud, [switch]$Kinderen) {
    if ($Inhoud) { [void]$script:Aurora.Inh.Add($c) }
    if ($Kinderen) { [void]$script:Aurora.Kids.Add($c) }
    $c.Add_Paint({ param($s, $e) Teken-Aurora $s $e.Graphics })
    $script:Aurora.Vlakken.Add($c)
}
$script:Gloeden = New-Object System.Collections.Generic.List[object]
$script:Strepen = New-Object System.Collections.Generic.List[object]
$script:Koppen = New-Object System.Collections.Generic.List[object]   # kop (titelbalk) van elke pagina

# ---------- beweging (animaties) ----------
# Een klok voor alle beweging: kaarten die oplichten als je een pagina opent, een lichtje dat over de lichtlijnen glijdt,
# een glans over de hoofdknoppen, zachte hover, een titel die inschuift en een pulserende stip als de clip-hulp draait.
# Alleen als Kliplab het actieve venster is (tijdens het gamen kost het dus niets). Uit te zetten bij Instellingen > Deze pc.
$script:Bw = @{
    Aan = ($Inst.Animaties -ne $false)
    T = 0.0              # tijd in seconden (van de klok, of in de test een vaste tijd)
    TestTijd = $null
    Actief = $true       # Kliplab is het actieve venster
    Stil = [bool]$env:KLIPLAB_ROOKTEST   # test: pagina's openen zonder intro (schermafbeeldingen zoals het eindbeeld)
    Staat = @{}          # per onderdeel: start van het oplichten, hover, klik
    Tik = 0; Opstart = $null; NavStart = -10.0
    TikMs = 0.0; Tikken = 0
}
if ($env:KLIPLAB_ROOKTEST) { $script:Bw.TestTijd = 102.5 }   # vaste tijd: geen glans halverwege een knop op de schermafbeeldingen
$script:BwRanden = New-Object System.Collections.Generic.List[object]   # alle kaarten met een gloedrand
$script:BwKnoppen = New-Object System.Collections.Generic.List[object]  # hoofdknoppen (verloop)
$script:BwBalken = New-Object System.Collections.Generic.List[object]   # voortgangsbalken (Bezig-Balk)
$script:bwKlok = [Diagnostics.Stopwatch]::StartNew()
$script:bwVolgnr = 0
function Bw-Staat($c) {
    $s = $script:Bw.Staat[$c]
    if (-not $s) {
        # Fase: elk onderdeel een eigen moment, zodat niet alles tegelijk beweegt (vast patroon, geen toeval).
        $script:bwVolgnr++
        $s = @{ Start = -10.0; Klaar = $true; H = 0.0; Doel = 0.0; Druk = -10.0; Licht = $false; Fase = (($script:bwVolgnr * 0.381966) % 1.0); Golf = 0.0 }
        $script:Bw.Staat[$c] = $s
    }
    return $s
}
function Bw-Meng($a, $b, [double]$t) {
    if ($t -lt 0.0) { $t = 0.0 } elseif ($t -gt 1.0) { $t = 1.0 }
    return [System.Drawing.Color]::FromArgb([int]($a.R + ($b.R - $a.R) * $t), [int]($a.G + ($b.G - $a.G) * $t), [int]($a.B + ($b.B - $a.B) * $t))
}
function Bw-Uit([double]$t) { if ($t -le 0.0) { return 0.0 }; if ($t -ge 1.0) { return 1.0 }; return (1.0 - [Math]::Pow(1.0 - $t, 3)) }
function Bw-Binnen($c, $ouder) {
    $p = $c.Parent
    while ($p) { if ($p -eq $ouder) { return $true }; $p = $p.Parent }
    return $false
}
# Een pagina gaat open: kaarten lichten een voor een op (van boven naar beneden), de titel schuift in.
function Start-PaginaIntro($pagina) {
    if ($null -eq $script:Bw.TestTijd) { $script:Bw.T = $script:bwKlok.Elapsed.TotalSeconds }
    $t = $script:Bw.T
    $script:Bw.NavStart = $(if ($script:Bw.Stil -or -not $script:Bw.Aan) { -10.0 } else { $t })
    foreach ($k in $script:Koppen) { if ($k.Pagina -eq $pagina -and -not $script:Bw.Stil -and $script:Bw.Aan) { $k.Start = $t; $k.Klaar = $false } }
    $lijst = @()
    foreach ($c in $script:BwRanden) {
        if (-not (Bw-Binnen $c $pagina)) { continue }
        $st = Bw-Staat $c
        $y = 0; $x = 0
        try { $pt = $c.PointToScreen([System.Drawing.Point]::Empty); $y = $pt.Y; $x = $pt.X } catch { }
        $lijst += [pscustomobject]@{ C = $c; Y = $y; X = $x }
    }
    $i = 0
    foreach ($o in @($lijst | Sort-Object Y, X)) {
        $st = Bw-Staat $o.C
        $st.Golf = 0.15 * $i     # volgorde van de golf: van boven naar beneden
        if ($script:Bw.Stil -or -not $script:Bw.Aan) { $st.Start = -10.0; $st.Klaar = $true }
        else { $st.Start = $t + 0.07 * $i; $st.Klaar = $false; $o.C.Invalidate() }
        $i++
    }
    Bw-Wek
}
# De klok: een timer van ongeveer 30 beeldjes per seconde zolang er iets beweegt of Kliplab het actieve venster is,
# anders 4 keer per seconde (en dan wordt er niets getekend). Geminimaliseerd: niets.
$script:bwTimer = New-Object System.Windows.Forms.Timer
$script:bwTimer.Interval = 30   # Windows rondt timers af op 15,6 ms: 30 ms = ongeveer 32 beeldjes per seconde
$script:bwTimer.Add_Tick({
    try { Bw-Tik }
    catch {
        # Gaat er iets mis in de beweging, dan zonder beweging verder (nooit een venster dat onzichtbaar blijft).
        $script:Bw.Aan = $false
        try { $form.Opacity = 1.0 } catch { }
        try { Add-Content -LiteralPath $script:foutLog -Value ((Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + '  Beweging uitgezet: ' + $_.Exception.Message + '  (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') -Encoding UTF8 } catch { }
        if ($env:KLIPLAB_ROOKTEST) { try { Add-Content -LiteralPath $env:KLIPLAB_ROOKTEST -Value ('FOUT beweging: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') -Encoding UTF8 } catch { } }
    }
})
function Bw-Wek { if ($script:bwTimer.Interval -ne 30) { $script:bwTimer.Interval = 30 } }
function Bw-Tik {
    $bw = $script:Bw
    $klok = [Diagnostics.Stopwatch]::StartNew()
    $nu = $script:bwKlok.Elapsed.TotalSeconds
    if ($null -ne $bw.TestTijd) { $nu = [double]$bw.TestTijd }
    $dt = $nu - $bw.T; if ($dt -lt 0.0) { $dt = 0.0 } elseif ($dt -gt 0.1) { $dt = 0.1 }
    $bw.T = $nu; $bw.Tik++
    if ($form.WindowState -eq 'Minimized') { $script:bwTimer.Interval = 500; return }
    $bw.Actief = ([System.Windows.Forms.Form]::ActiveForm -eq $form) -or [bool]$env:KLIPLAB_ROOKTEST
    $druk = Bw-Stap $dt
    # 30 ms als er iets beweegt, 90 ms als Kliplab actief is maar alles stil staat, anders 250 ms (dan wordt er niets getekend).
    $script:bwTimer.Interval = $(if ($druk -or $bw.Wek -or ($bw.Teken -and $bw.Actief)) { 30 } elseif ($bw.Aan -and $bw.Actief) { 90 } else { 250 })
    $bw.Wek = $false
    $bw.TikMs += $klok.Elapsed.TotalMilliseconds; $bw.Tikken++
}
# Een beeldje: wat er nu beweegt opnieuw laten tekenen. Geeft $true zolang er een eenmalige animatie loopt.
function Bw-Stap([double]$dt) {
    $bw = $script:Bw; $t = $bw.T; $aan = $bw.Aan
    # Doorlopende beweging alleen als Kliplab het actieve venster is en de tijd loopt. Bij een stilstaande klok
    # (vaste testtijd) verandert er niets: anders tekent hij een glans of lichtje dat net 'aan' staat eeuwig opnieuw.
    $mooi = $aan -and $bw.Actief -and $dt -gt 0.0
    $vast = $dt -le 0.0                    # klok staat stil: niets dat op tijd loopt opnieuw laten tekenen
    $even = (($bw.Tik % 2) -eq 0)          # rustige dingen 15 keer per seconde
    $druk = $false; $teken = $false
    # Opstarten: het venster komt zacht in beeld.
    if ($null -ne $bw.Opstart) {
        $q = ($t - $bw.Opstart) / 0.45
        if ($q -ge 1.0 -or -not $aan) { $form.Opacity = 1.0; $bw.Opstart = $null }
        elseif (-not $vast) { $form.Opacity = [Math]::Max(0.02, (Bw-Uit $q)); $druk = $true }
    }
    # Titel van de pagina: schuift in en licht op.
    foreach ($k in $script:Koppen) {
        if ($k.Klaar -or $null -eq $k.Start) { continue }
        if ($vast -and $aan -and $k.Pagina.Visible) { continue }
        $q = ($t - $k.Start) / 0.45
        if ($q -ge 1.0 -or -not $aan -or -not $k.Pagina.Visible) {
            $k.Titel.Left = $k.X; $k.Titel.ForeColor = $cTekst; $k.Klein.ForeColor = (Kleur '#8FE3EC'); $k.Streep.Width = 22; $k.Klaar = $true; continue
        }
        $u = Bw-Uit $q
        $k.Titel.Left = [int]($k.X + 28 * (1.0 - $u))
        $k.Titel.ForeColor = Bw-Meng $cZacht $cTekst $u
        $k.Klein.ForeColor = Bw-Meng $cAchter (Kleur '#8FE3EC') $u
        $k.Streep.Width = [int](2 + 20 * $u)
        $druk = $true
    }
    # Kaarten: oplichten bij het openen en de rand licht op onder de muis. Verder staat alles stil.
    $muis = $null
    if ($mooi -and $null -eq $bw.TestTijd) { $muis = [System.Windows.Forms.Cursor]::Position }
    $stap = $dt / 0.16
    foreach ($c in $script:BwRanden) {
        if (-not $c.Visible) { continue }
        $st = $bw.Staat[$c]
        if ($null -ne $muis) { $st.Doel = $(if ($c.RectangleToScreen($c.ClientRectangle).Contains($muis)) { 1.0 } else { 0.0 }) }
        elseif ($null -eq $bw.TestTijd) { $st.Doel = 0.0 }
        if ($st.H -ne $st.Doel) {
            if (-not $aan -or $stap -le 0) { $st.H = $st.Doel }   # geen tijd verstreken (vaste testtijd): meteen klaar, anders blijft hij eeuwig tekenen
            elseif ($st.H -lt $st.Doel) { $st.H = [Math]::Min($st.Doel, $st.H + $stap) }
            else { $st.H = [Math]::Max($st.Doel, $st.H - $stap) }
            Rand-Opnieuw $c; $druk = $true; continue
        }
        if (-not $st.Klaar) {
            if ($t -ge $st.Start + 0.65 -or -not $aan) { $st.Klaar = $true }
            elseif ($vast) { continue }
            $c.Invalidate(); $druk = $true
        }
    }
    # Hoofdknoppen: hover vloeiend en een klikflits.
    foreach ($k in $script:BwKnoppen) {
        if (-not $k.Visible) { continue }
        $st = $bw.Staat[$k]
        if ($st.H -ne $st.Doel) {
            if (-not $aan -or $stap -le 0) { $st.H = $st.Doel }
            elseif ($st.H -lt $st.Doel) { $st.H = [Math]::Min($st.Doel, $st.H + $stap) }
            else { $st.H = [Math]::Max($st.Doel, $st.H - $stap) }
            $k.Invalidate(); $druk = $true; continue
        }
        if (-not $aan) { continue }
        if (-not $vast -and ($t - $st.Druk) -lt 0.4) { $k.Invalidate(); $druk = $true; continue }
    }
    # Menu links: hover vloeiend, en het streepje van de gekozen pagina groeit aan.
    foreach ($b in $navKnoppen.Values) {
        if (-not $b.Visible) { continue }
        $st = Bw-Staat $b
        if ($st.H -ne $st.Doel) {
            if (-not $aan -or $stap -le 0) { $st.H = $st.Doel }
            elseif ($st.H -lt $st.Doel) { $st.H = [Math]::Min($st.Doel, $st.H + $stap) }
            else { $st.H = [Math]::Max($st.Doel, $st.H - $stap) }
            $b.Invalidate(); $druk = $true
        } elseif ($aan -and -not $vast -and ($t - $bw.NavStart) -lt 0.35 -and [string]$b.Tag -eq $script:huidigePagina) { $b.Invalidate(); $druk = $true }
    }
    # (Geen doorlopende beweging meer zonder muis: geen pulserende stip, scanlijn, ademend logo of bewegende aurora.
    #  Dat liet het hele venster steeds opnieuw tekenen en gaf haperen en flikkeren. Sinds 1.18.0.)
    # Wachtrij op Overzicht: tegel onder de muis groeit en speelt zijn voorbeeld af.
    try { if (Wacht-Stap $dt) { $druk = $true } } catch { }
    # Voortgangsbalken die zichtbaar zijn.
    if ($mooi) { foreach ($b in $script:BwBalken) { if ($b.Visible) { $b.Invalidate(); $teken = $true } } }
    $bw.Teken = $teken
    return $druk
}
# Muis boven een kaart: alleen de rand verandert van kleur, dus alleen de rand (en de ronde hoeken) opnieuw tekenen,
# niet de hele kaart met alles erop. Dat scheelt veel tekenwerk en geeft geen flikkering van de inhoud.
function Rand-Opnieuw($c) {
    $w = $c.Width; $h = $c.Height; $r = [int]$script:GladR[$c]
    if ($r -lt 2 -or $w -lt 2 * $r + 6 -or $h -lt 2 * $r + 6) { $c.Invalidate(); return }
    $reg = New-Object System.Drawing.Region((New-Object System.Drawing.Rectangle(0, 0, $w, $h)))
    $reg.Exclude((New-Object System.Drawing.Rectangle(2, 3, ($w - 4), ($h - 5))))
    $reg.Union((Hoek-Regio $w $h $r))
    $c.Invalidate($reg); $reg.Dispose()
}
# Instellingen > Deze pc: beweging aan of uit (meteen, en bewaard voor de volgende keer).
function Zet-Beweging([bool]$aan) {
    $script:Bw.Aan = $aan
    $Inst.Animaties = $aan; Bewaar-Instellingen $Inst
    if (-not $aan) { Bw-AllesKlaar; if ($script:hulpAan) { $zijPunt.ForeColor = $script:Thema.A1 } }
    Bw-Wek
    $form.Invalidate($true)
}
# Alle animaties meteen naar hun eindbeeld.
function Bw-AllesKlaar {
    $script:Bw.Opstart = $null; try { $form.Opacity = 1.0 } catch { }
    foreach ($st in $script:Bw.Staat.Values) { $st.Start = -10.0; $st.Klaar = $true; $st.H = $st.Doel; $st.Druk = -10.0 }
    foreach ($k in $script:Koppen) { $k.Titel.Left = $k.X; $k.Titel.ForeColor = $cTekst; $k.Klein.ForeColor = (Kleur '#8FE3EC'); $k.Streep.Width = 22; $k.Klaar = $true }
    $script:Bw.NavStart = -10.0
}
# Dunne balk die beweegt zolang er iets bezig is (uploaden, installeren). Zet hem aan met .Visible.
function Bezig-Balk {
    $b = New-Object System.Windows.Forms.Panel
    $b.Height = 3; $b.Margin = '0,4,12,8'; $b.Anchor = 'Left,Right'; $b.BackColor = $cKaart2; $b.Visible = $false
    Dubbel $b
    $b.Add_Paint({
        param($s, $e)
        $vak = $s.ClientRectangle
        if ($vak.Width -lt 10) { return }
        $a1 = $script:Thema.A1; $a2 = $script:Thema.A2
        if (-not $script:Bw.Aan) {
            $vb = New-Object System.Drawing.Drawing2D.LinearGradientBrush($vak, $a1, $a2, 0.0); $e.Graphics.FillRectangle($vb, $vak); $vb.Dispose(); return
        }
        $u = ($script:Bw.T % 1.4) / 1.4
        $bl = [int]($vak.Width * 0.35); $x = [int](-$bl + ($vak.Width + $bl) * $u)
        $gv = New-Object System.Drawing.Rectangle($x, 0, $bl, $vak.Height)
        $vb = New-Object System.Drawing.Drawing2D.LinearGradientBrush($gv, $a1, $a2, 0.0)
        $mix = New-Object System.Drawing.Drawing2D.ColorBlend(3)
        $mix.Colors = @([System.Drawing.Color]::FromArgb(0, $a1), [System.Drawing.Color]::FromArgb(255, $a1), [System.Drawing.Color]::FromArgb(0, $a2))
        $mix.Positions = [single[]]@(0.0, 0.6, 1.0); $vb.InterpolationColors = $mix
        $e.Graphics.FillRectangle($vb, $gv); $vb.Dispose()
    })
    $script:BwBalken.Add($b)
    return $b
}
# Hoofdknop: verloop van limoen naar cyaan met donkere tekst. Wisselt een knop van stijl (BackColor), dan tekent hij weer gewoon.
function Verloop-Knop($k) {
    $bw = $script:Bw
    $st = Bw-Staat $k
    $k.Add_Paint({ param($s, $e) $msw = [Diagnostics.Stopwatch]::StartNew(); try { Teken-Knop $s $e.Graphics } catch { }; Meet 'knoppen' $msw $s })
    $k.Add_MouseEnter({ param($s, $e) $st.Doel = 1.0; if (-not $bw.Aan) { $st.H = 1.0 }; $bw.Wek = $true; $s.Invalidate() }.GetNewClosure())
    $k.Add_MouseLeave({ param($s, $e) $st.Doel = 0.0; if (-not $bw.Aan) { $st.H = 0.0 }; $bw.Wek = $true; $s.Invalidate() }.GetNewClosure())
    $k.Add_MouseDown({ param($s, $e) $st.Druk = $bw.T; $bw.Wek = $true; $s.Invalidate() }.GetNewClosure())
    $script:BwKnoppen.Add($k)
}
# Knop helemaal zelf tekenen: een pil met gladde randen (anti-aliasing), hoofdknop met verloop in de kanaalkleur,
# andere knoppen rustig met een dunne rand die onder de muis oplicht. De klikflits blijft binnen de pil.
$script:AuroraKnoppen = New-Object System.Collections.Generic.HashSet[object]
function Teken-Knop($s, $g) {
    $w = $s.Width; $h = $s.Height
    if ($w -lt 6 -or $h -lt 6) { return }
    $st = Bw-Staat $s; $bw = $script:Bw; $th = $script:Thema
    if (Teken-Achter $s $g) { [void]$script:AuroraKnoppen.Add($s) }
    $g.SmoothingMode = 'AntiAlias'
    $r = [single][Math]::Min(($h - 1) / 2.0, 22.0)
    $pad = Rond-Pad 0.5 0.5 ($w - 1) ($h - 1) $r
    $hoofd = $s.BackColor.ToArgb() -eq $th.A1.ToArgb()
    $vak = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
    $tekst = $s.ForeColor
    try {
        if (-not $s.Enabled) {
            $b = New-Object System.Drawing.SolidBrush($cKaart2); $g.FillPath($b, $pad); $b.Dispose()
            $pen = New-Object System.Drawing.Pen($cRand, 1); $g.DrawPath($pen, $pad); $pen.Dispose()
            $tekst = Kleur '#6B7190'
        } elseif ($hoofd) {
            $c1 = Bw-Meng $th.A1 $th.L1 $st.H; $c2 = Bw-Meng $th.A2 $th.L2 $st.H
            $vb = New-Object System.Drawing.Drawing2D.LinearGradientBrush($vak, $c1, $c2, 0.0); $g.FillPath($vb, $pad); $vb.Dispose()
        } else {
            $b = New-Object System.Drawing.SolidBrush((Bw-Meng $s.BackColor $cZweef $st.H)); $g.FillPath($b, $pad); $b.Dispose()
            $rk = $s.FlatAppearance.BorderColor
            if ($rk.A -eq 0 -or $s.FlatAppearance.BorderSize -eq 0) { $rk = $cRand }
            $pen = New-Object System.Drawing.Pen((Bw-Meng $rk $th.A1 (0.55 * $st.H)), 1); $g.DrawPath($pen, $pad); $pen.Dispose()
        }
        if ($s.Enabled -and $bw.Aan) {
            $g.SetClip($pad)
            # Klik: korte lichtflits.
            $f = ($bw.T - $st.Druk) / 0.35
            if ($f -ge 0.0 -and $f -lt 1.0) {
                $fb = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb([int](110 * (1.0 - $f)), [System.Drawing.Color]::White)); $g.FillRectangle($fb, $vak); $fb.Dispose()
            }
            $g.ResetClip()
        }
    } finally { $pad.Dispose() }
    $tv = New-Object System.Drawing.Rectangle(6, 0, ($w - 12), $h)
    [System.Windows.Forms.TextRenderer]::DrawText($g, $s.Text, $s.Font, $tv, $tekst, [System.Windows.Forms.TextFormatFlags]'VerticalCenter, HorizontalCenter, NoPrefix, SingleLine, EndEllipsis')
}
# Menu onderin: gekozen pagina is een witte pil, de rest licht onder de muis zacht op.
function Teken-NavKnop($s, $g) {
    $w = $s.Width; $h = $s.Height
    if ($w -lt 6 -or $h -lt 6) { return }
    $b = New-Object System.Drawing.SolidBrush($cDok); $g.FillRectangle($b, 0, 0, $w, $h); $b.Dispose()
    $actief = ([string]$s.Tag -eq $script:huidigePagina)
    $hv = (Bw-Staat $s).H
    $g.SmoothingMode = 'AntiAlias'
    $kl = $null; $tk = Bw-Meng $cZacht $cTekst $hv
    if ($actief) { $kl = $cTekst; $tk = $cAchter } elseif ($hv -gt 0.01) { $kl = Bw-Meng $cDok (Kleur '#2A2E42') $hv }
    if ($kl) {
        $pad = Rond-Pad 0.5 0.5 ($w - 1) ($h - 1) ([single](($h - 1) / 2.0))
        $b = New-Object System.Drawing.SolidBrush($kl); $g.FillPath($b, $pad); $b.Dispose(); $pad.Dispose()
    }
    [System.Windows.Forms.TextRenderer]::DrawText($g, $s.Text, $s.Font, (New-Object System.Drawing.Rectangle(0, 0, $w, $h)), $tk, [System.Windows.Forms.TextFormatFlags]'VerticalCenter, HorizontalCenter, NoPrefix, SingleLine')
}
function Knop([string]$tekst, [string]$soort, [scriptblock]$actie) {
    $k = New-Object System.Windows.Forms.Button
    $k.Text = $tekst; $k.FlatStyle = 'Flat'; $k.Font = $fVet; $k.Height = 40; $k.Cursor = 'Hand'
    $k.AutoSize = $true; $k.AutoSizeMode = 'GrowOnly'; $k.MinimumSize = New-Object System.Drawing.Size(120, 40)
    $k.Padding = '16,0,16,0'; $k.Margin = '0,0,8,8'
    switch ($soort) {
        'hoofd'  { $k.BackColor = $cAccent; $k.ForeColor = $cAchter; $k.FlatAppearance.BorderSize = 0; $k.FlatAppearance.MouseOverBackColor = $cAccentL; $k.FlatAppearance.MouseDownBackColor = $cAccent }
        'gevaar' { $k.BackColor = $cKaart2; $k.ForeColor = $cRood; $k.FlatAppearance.BorderColor = (Kleur '#5A2A26'); $k.FlatAppearance.MouseOverBackColor = $cZweef }
        default  { $k.BackColor = $cKaart2; $k.ForeColor = $cTekst; $k.FlatAppearance.BorderColor = (Kleur '#343A55'); $k.FlatAppearance.MouseOverBackColor = $cZweef }
    }
    Verloop-Knop $k
    $script:KnopActies[$k] = $actie
    $k.Add_Click({ param($s, $e) Doe-Knop $s $e })
    return $k
}
# Knoppen en menu-items: gaat er in de actie iets mis, dan een duidelijke melding (en in kliplab-fout.txt),
# in plaats van een knop die "niets doet".
$script:KnopActies = @{}
function Doe-Knop($s, $e) {
    $a = $script:KnopActies[$s]
    if (-not $a) { return }
    try { & $a $s $e } catch { Meld-KnopFout $s $_ }
}
function Meld-KnopFout($s, $fout) {
    $naam = ([string]$s.Text -replace '\s*' + [char]0x25BE + '\s*$', '').Trim()
    $t = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + '  Knop "' + $naam + '": ' + $fout.Exception.Message + '  (regel ' + $fout.InvocationInfo.ScriptLineNumber + ')'
    try { Begrens-Log $script:foutLog; Add-Content -LiteralPath $script:foutLog -Value $t -Encoding UTF8 } catch { }
    if ($env:KLIPLAB_ROOKTEST) { try { Add-Content -LiteralPath $env:KLIPLAB_ROOKTEST -Value ('FOUT ' + $t) -Encoding UTF8 } catch { }; return }
    try { [System.Windows.Forms.MessageBox]::Show(('Dat lukte niet: ' + $fout.Exception.Message + [Environment]::NewLine + [Environment]::NewLine + 'Dit staat ook in ' + $script:foutLog), 'Kliplab') | Out-Null } catch { }
}
function Label-Maak([string]$tekst, $font, $kleur) {
    $l = New-Object System.Windows.Forms.Label
    # Geen doorzichtige achtergrond: die gaf vegen en overlappende tekst bij scrollen. De kleur komt van de ouder.
    $l.UseMnemonic = $false; $l.Text = $tekst; $l.Font = $font; $l.ForeColor = $kleur; $l.AutoSize = $true; $l.Margin = '0,0,0,6'
    return $l
}
# Invoerveld zonder de harde vierkante rand van Windows: de ouder tekent er een afgerond vak omheen
# (gladde rand, in de kanaalkleur zolang je erin typt). Het veld heeft daarvoor 12 pixels marge rondom.
$script:Invoeren = New-Object System.Collections.Generic.HashSet[object]
$script:InvoerOuders = New-Object System.Collections.Generic.HashSet[object]
function Mooi-Invoer($t) {
    $t.BorderStyle = 'None'; $t.BackColor = $cKaart2
    [void]$script:Invoeren.Add($t)
    $t.Add_ParentChanged({ param($s, $e) Koppel-InvoerOuder $s })
    $t.Add_GotFocus({ param($s, $e) if ($s.Parent) { $s.Parent.Invalidate() } })
    $t.Add_LostFocus({ param($s, $e) if ($s.Parent) { $s.Parent.Invalidate() } })
    $t.Add_LocationChanged({ param($s, $e) if ($s.Parent) { $s.Parent.Invalidate() } })
    $t.Add_SizeChanged({ param($s, $e) if ($s.Parent) { $s.Parent.Invalidate() } })
    $t.Add_VisibleChanged({ param($s, $e) if ($s.Parent) { $s.Parent.Invalidate() } })
}
function Koppel-InvoerOuder($t) {
    $p = $t.Parent
    if ($p -and $script:InvoerOuders.Add($p)) { $p.Add_Paint({ param($s, $e) $msw = [Diagnostics.Stopwatch]::StartNew(); try { Teken-Invoeren $s $e.Graphics } catch { }; Meet 'invoer' $msw }) }
}
function Teken-Invoeren($p, $g) {
    $oud = $g.SmoothingMode; $g.SmoothingMode = 'AntiAlias'
    foreach ($t in $p.Controls) {
        if (-not $script:Invoeren.Contains($t) -or -not $t.Visible) { continue }
        $x = $t.Left - 10; $y = $t.Top - 8; $w = $t.Width + 20; $h = $t.Height + 16
        $pad = Rond-Pad ($x + 0.5) ($y + 0.5) ($w - 1) ($h - 1) 10
        $b = New-Object System.Drawing.SolidBrush($t.BackColor); $g.FillPath($b, $pad); $b.Dispose()
        $rk = $(if ($t.Focused) { $script:Thema.A1 } else { Kleur '#343A55' })
        $pen = New-Object System.Drawing.Pen($rk, 1); $g.DrawPath($pen, $pad); $pen.Dispose(); $pad.Dispose()
    }
    $g.SmoothingMode = $oud
}
# Minder flikkeren en geen restjes bij scrollen.
function Dubbel($c) {
    try { $c.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'NonPublic,Instance').SetValue($c, $true, $null) } catch { }
}
# Donkere schuifbalken (Windows 10/11), passend bij de rest van het venster.
try { Add-Type -Namespace Kliplab -Name Stijl -ErrorAction Stop -MemberDefinition '[DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);' } catch { }
try { Add-Type -Namespace Kliplab -Name Bericht -ErrorAction Stop -MemberDefinition '[DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);' } catch { }
try { Add-Type -Namespace Kliplab -Name Thema -ErrorAction Stop -MemberDefinition '[DllImport("uxtheme.dll", CharSet = CharSet.Unicode)] public static extern int SetWindowTheme(IntPtr h, string app, string id);' } catch { }
# Windows laat schuifbalken pas donker tekenen als de app (en het venster) donker toestaat. Dat gaat via twee functies
# zonder naam in uxtheme.dll (nummer 135 en 133, sinds Windows 10 1809, build 17763). Ouder of mislukt: dan gewoon licht.
$script:DonkerToegestaan = $false
try {
    if ([Environment]::OSVersion.Version.Build -ge 17763) {
        Add-Type -Namespace Kliplab -Name DonkerApp -ErrorAction Stop -MemberDefinition @'
[DllImport("uxtheme.dll", EntryPoint = "#135")] public static extern int SetPreferredAppMode(int mode);
[DllImport("uxtheme.dll", EntryPoint = "#133")] public static extern bool AllowDarkModeForWindow(IntPtr h, bool allow);
'@
        [void][Kliplab.DonkerApp]::SetPreferredAppMode(1)
        $script:DonkerToegestaan = $true
    }
} catch { }
function Donker($c) {
    $zet = { param($s, $e) try { if ($script:DonkerToegestaan) { [void][Kliplab.DonkerApp]::AllowDarkModeForWindow($s.Handle, $true) }; [void][Kliplab.Thema]::SetWindowTheme($s.Handle, 'DarkMode_Explorer', $null) } catch { } }
    $c.Add_HandleCreated($zet)
    if ($c.IsHandleCreated) { & $zet $c $null }
}
# Vinkje waarvan de tekst doorloopt naar een volgende regel als de kaart smal is.
function Nieuw-Vinkje([string]$tekst, $kleur) {
    $v = $null
    try { $v = New-Object Kliplab.Vinkje } catch { $v = New-Object System.Windows.Forms.CheckBox }
    $v.Text = $tekst; $v.ForeColor = $kleur; $v.Font = $fBasis; $v.AutoSize = $true; $v.Anchor = 'Top,Left,Right'
    $v.Margin = '0,4,0,4'; $v.TextAlign = 'MiddleLeft'; $v.CheckAlign = 'MiddleLeft'
    # Plat vinkje in de huisstijl in plaats van het blauwe Windows-vinkje.
    $v.FlatStyle = 'Flat'; $v.FlatAppearance.BorderColor = (Kleur '#4A5160'); $v.FlatAppearance.CheckedBackColor = $cSelectie
    $v.FlatAppearance.MouseOverBackColor = $cZweef; $v.Cursor = 'Hand'
    return $v
}
# Keuzelijst in de donkere stijl (alleen kiezen, niet typen). Valt terug op een gewone keuzelijst.
function Nieuwe-Keuze {
    $c = $null
    try { $c = New-Object Kliplab.Keuze } catch { $c = New-Object System.Windows.Forms.ComboBox; $c.DropDownStyle = 'DropDownList'; Donkere-Keuze $c }
    $c.BackColor = $cKaart2; $c.ForeColor = $cTekst; $c.Cursor = 'Hand'
    try { $c.Accent = $script:Thema.A1; $c.Kies = $cSelectie; $c.ItemHeight = 28 } catch { }
    try { $c.TekenAchter = [System.Action[System.Windows.Forms.Control, System.Drawing.Graphics]]{ param($s, $g) if (Teken-Achter $s $g) { [void]$script:AuroraKnoppen.Add($s) } } } catch { }
    $script:Keuzes.Add($c)
    return $c
}
# Oude manier (terugval): eigen tekening van de regels.
function Donkere-Keuze($c) {
    $c.FlatStyle = 'Flat'; $c.BackColor = $cKaart2; $c.ForeColor = $cTekst
    $c.DrawMode = 'OwnerDrawFixed'; $c.ItemHeight = 24; $c.Cursor = 'Hand'
    $c.Add_DrawItem({
        param($s, $e)
        $st = [System.Windows.Forms.DrawItemState]
        $kies = (($e.State -band $st::Selected) -ne 0) -and (($e.State -band $st::ComboBoxEdit) -eq 0)
        $b = New-Object System.Drawing.SolidBrush($(if ($kies) { $cSelectie } else { $cKaart2 }))
        $e.Graphics.FillRectangle($b, $e.Bounds); $b.Dispose()
        if ($e.Index -lt 0) { return }
        $vak = New-Object System.Drawing.Rectangle(($e.Bounds.X + 6), $e.Bounds.Y, [Math]::Max(1, $e.Bounds.Width - 8), $e.Bounds.Height)
        [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, [string]$s.GetItemText($s.Items[$e.Index]), $s.Font, $vak,
            $(if ($kies) { $cAccent } else { $cTekst }), [System.Windows.Forms.TextFormatFlags]'VerticalCenter, Left, EndEllipsis, NoPrefix')
    })
    $zet = { param($s, $e) try { [void][Kliplab.Thema]::SetWindowTheme($s.Handle, 'DarkMode_CFD', $null) } catch { } }
    $c.Add_HandleCreated($zet)
}
# Een tabel waarin elke regel zo hoog wordt als nodig. Lange teksten lopen door naar de volgende regel.
function Stapel([int]$kolommen = 1) {
    $t = New-Object System.Windows.Forms.TableLayoutPanel
    $t.ColumnCount = $kolommen; $t.RowCount = 0; $t.Margin = '0,0,0,0'; $t.Padding = '0,0,0,0'
    [void]$t.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 100)))
    for ($i = 1; $i -lt $kolommen; $i++) { [void]$t.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('AutoSize'))) }
    $t.AutoSize = $true; $t.AutoSizeMode = 'GrowAndShrink'; $t.Dock = 'Top'
    Dubbel $t
    return $t
}
# Zet een regel onderdelen in een tabel (Stapel of Kaart). -Vul: deze regel krijgt alle overgebleven hoogte.
# Een los onderdeel beslaat de hele breedte, behalve met -Los.
function Regel($tabel, $items, [switch]$Vul, [switch]$Los) {
    $r = $tabel.RowCount; $tabel.RowCount = $r + 1
    if ($Vul) { [void]$tabel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100))) }
    else { [void]$tabel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('AutoSize'))) }
    $items = @($items); $k = 0
    foreach ($c in $items) {
        if ($c -is [System.Windows.Forms.Label] -and $c.AutoSize -and $c.Dock -eq 'None') { $c.Anchor = 'Top,Left,Right' }
        $tabel.Controls.Add($c, $k, $r); $k++
    }
    if ($items.Count -eq 1 -and $tabel.ColumnCount -gt 1 -and -not $Los) { $tabel.SetColumnSpan($items[0], $tabel.ColumnCount) }
    return $items[0]
}
# Rij knoppen die bij een smal venster netjes naar een volgende regel gaat. Een tabel vraagt de hoogte op;
# deze rij geeft dan zijn echte hoogte (na het omslaan) in plaats van een schatting.
try {
    Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -ErrorAction Stop -TypeDefinition @'
using System;
using System.Drawing;
using System.Windows.Forms;
namespace Kliplab {
    public class Knoppenrij : FlowLayoutPanel {
        public override Size GetPreferredSize(Size voorstel) {
            int w = (voorstel.Width > 1 && voorstel.Width < 100000) ? voorstel.Width : this.Width;
            int x = Padding.Left, y = Padding.Top, rij = 0;
            foreach (Control c in Controls) {
                if (!c.Visible) continue;
                int cw = c.Width + c.Margin.Horizontal, ch = c.Height + c.Margin.Vertical;
                if (x > Padding.Left && x + cw > w - Padding.Right) { x = Padding.Left; y += rij; rij = 0; }
                x += cw; rij = Math.Max(rij, ch);
            }
            return new Size(w, y + rij + Padding.Bottom);
        }
    }
    // Keuzelijst die zichzelf helemaal tekent: Windows tekent een gesloten keuzelijst anders altijd wit.
    public class Keuze : ComboBox {
        public Color Rand = Color.FromArgb(0x34, 0x3A, 0x55), Accent = Color.FromArgb(0xC8, 0xF5, 0x60), Pijl = Color.FromArgb(0x9A, 0xA6, 0xB8), Kies = Color.FromArgb(0x1A, 0x2A, 0x22);
        // Gekleurde stip voor een regel (bijvoorbeeld de kleur van elk kanaal). Leeg (Transparent) = geen stip.
        public System.Collections.Generic.List<Color> Stippen = null;
        // Tekent wat er achter de keuzelijst ligt (de aurora of de kleur van de kaart), voor de ronde hoeken.
        public Action<Control, Graphics> TekenAchter = null;
        Color Stip(int i) { return (Stippen != null && i >= 0 && i < Stippen.Count) ? Stippen[i] : Color.Transparent; }
        void TekenStip(Graphics g, Color c, int x, int midden) {
            if (c.A == 0) return;
            g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
            using (SolidBrush b = new SolidBrush(c)) g.FillEllipse(b, x, midden - 5, 10, 10);
            g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.Default;
        }
        bool boven;
        static System.Drawing.Drawing2D.GraphicsPath RondPad(float x, float y, float w, float h, float r) {
            System.Drawing.Drawing2D.GraphicsPath p = new System.Drawing.Drawing2D.GraphicsPath(); float d = 2 * r;
            p.AddArc(x, y, d, d, 180, 90); p.AddArc(x + w - d, y, d, d, 270, 90);
            p.AddArc(x + w - d, y + h - d, d, d, 0, 90); p.AddArc(x, y + h - d, d, d, 90, 90); p.CloseFigure();
            return p;
        }
        public Keuze() {
            DropDownStyle = ComboBoxStyle.DropDownList; DrawMode = DrawMode.OwnerDrawFixed; ItemHeight = 24; FlatStyle = FlatStyle.Flat;
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        }
        protected override void OnMouseEnter(EventArgs e) { boven = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { boven = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
        protected override void OnSelectedIndexChanged(EventArgs e) { Invalidate(); base.OnSelectedIndexChanged(e); }
        protected override void OnPaint(PaintEventArgs e) {
            Graphics g = e.Graphics;
            // Hoeken: de kleur van wat erachter ligt; daarna een afgerond vak met gladde rand.
            bool klaar = false;
            if (TekenAchter != null) { try { TekenAchter(this, g); klaar = true; } catch { } }
            if (!klaar) {
                Control o = Parent; while (o != null && o.BackColor.A < 255) o = o.Parent;
                using (SolidBrush b = new SolidBrush(o != null ? o.BackColor : BackColor)) g.FillRectangle(b, ClientRectangle);
            }
            g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
            using (System.Drawing.Drawing2D.GraphicsPath pad = RondPad(0.5f, 0.5f, Width - 1f, Height - 1f, 9f)) {
                using (SolidBrush b = new SolidBrush(BackColor)) g.FillPath(b, pad);
                using (Pen p = new Pen((boven || Focused) ? Accent : Rand)) g.DrawPath(p, pad);
            }
            g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.Default;
            string t = SelectedIndex >= 0 ? GetItemText(SelectedItem) : Text;
            Color st = Stip(SelectedIndex);
            int tx = st.A == 0 ? 10 : 28;
            TekenStip(g, st, 11, Height / 2);
            TextRenderer.DrawText(g, t, Font, new Rectangle(tx, 0, Math.Max(1, Width - tx - 26), Height), Enabled ? ForeColor : Pijl,
                TextFormatFlags.VerticalCenter | TextFormatFlags.Left | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);
            int cx = Width - 16, cy = Height / 2;
            g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
            using (SolidBrush b = new SolidBrush(Pijl)) g.FillPolygon(b, new Point[] { new Point(cx - 5, cy - 2), new Point(cx + 5, cy - 2), new Point(cx, cy + 4) });
        }
        protected override void OnDrawItem(DrawItemEventArgs e) {
            if (e.Index < 0) return;
            bool sel = (e.State & DrawItemState.Selected) != 0;
            using (SolidBrush b = new SolidBrush(sel ? Kies : BackColor)) e.Graphics.FillRectangle(b, e.Bounds);
            Color st = Stip(e.Index);
            int tx = st.A == 0 ? 8 : 26;
            TekenStip(e.Graphics, st, e.Bounds.X + 9, e.Bounds.Y + e.Bounds.Height / 2);
            TextRenderer.DrawText(e.Graphics, GetItemText(Items[e.Index]), Font, new Rectangle(e.Bounds.X + tx, e.Bounds.Y, Math.Max(1, e.Bounds.Width - tx - 2), e.Bounds.Height),
                sel ? Accent : ForeColor, TextFormatFlags.VerticalCenter | TextFormatFlags.Left | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);
        }
    }
    public class Vinkje : CheckBox {
        public override Size GetPreferredSize(Size voorstel) {
            int w = (voorstel.Width > 1 && voorstel.Width < 100000) ? voorstel.Width : this.Width;
            Size m = TextRenderer.MeasureText(Text, Font, new Size(Math.Max(40, w - 22), 0), TextFormatFlags.WordBreak);
            return new Size(w, Math.Max(24, m.Height + 6));
        }
    }
}
'@
} catch { }
function Knoppenrij([object[]]$knoppen) {
    $f = $null
    try { $f = New-Object Kliplab.Knoppenrij } catch { $f = New-Object System.Windows.Forms.FlowLayoutPanel }
    $f.WrapContents = $true; $f.AutoSize = $true; $f.AutoSizeMode = 'GrowAndShrink'
    $f.Margin = '0,6,0,0'; $f.Padding = '0,0,0,0'; $f.Anchor = 'Top,Left,Right'
    foreach ($k in $knoppen) { $f.Controls.Add($k) }
    return $f
}
# Kaart: afgeronde tabel met 1 kolom. Zonder -Vast wordt hij zo hoog als zijn inhoud; met -Vast vult hij zijn vak.
function Kaart([string]$titel, [switch]$Vast, [int]$Kolommen = 1) {
    $p = Stapel $Kolommen
    $p.BackColor = $cKaart; $p.Dock = 'Fill'; $p.Margin = '8,8,8,8'; $p.Padding = '22,18,22,18'
    if ($Vast) { $p.AutoSize = $false }
    if ($titel) { $t = Label-Maak $titel $fKop $cTekst; $t.Margin = '0,0,0,8'; [void](Regel $p $t) }
    Glad-Vlak $p 22
    Gloed-Rand $p 22 -Licht:([bool]$titel)
    return $p
}
# Pagina-inhoud die als geheel scrollt als het venster te klein is.
function Scroll-Vlak($pagina, [int]$kolommen = 1) {
    $s = New-Object System.Windows.Forms.Panel
    $s.Dock = 'Fill'; $s.AutoScroll = $true; $s.BackColor = $cAchter
    Dubbel $s; Donker $s
    Aurora-Vlak $s
    $pagina.Controls.Add($s); $s.BringToFront()
    $t = Stapel $kolommen
    $t.BackColor = $cAchter
    Aurora-Vlak $t -Inhoud
    $s.Controls.Add($t)
    return $t
}
# Laat 1 kolom van een lijst de overgebleven breedte vullen (geen horizontale schuifbalk).
function Rek-Kolom($lv) {
    $i = [int]$lv.Tag
    if ($lv.Columns.Count -le $i) { return }
    # Reken vanaf de buitenmaat (zonder rand gelijk aan de lijst met schuifbalk) en houd ruimte voor de
    # schuifbalk zodra er meer regels zijn dan passen. Zo komt er nooit een horizontale schuifbalk bij,
    # ook niet als Windows de verticale balk pas na het vullen toont.
    $ruimte = $lv.Width   # precies vol: anders tekent Windows rechts in de kop een licht streepje
    if ($lv.Items.Count -gt 0) {
        $boven = 32; $hoog = 30
        try { if ($lv.IsHandleCreated) { $r0 = $lv.GetItemRect(0); if ($r0.Height -gt 0) { $boven = $r0.Top; $hoog = $r0.Height } } } catch { }
        if (($boven + $lv.Items.Count * $hoog) -gt $lv.Height) { $ruimte -= [System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth }
    }
    # De andere kolommen houden hun eigen breedte (bewaard in Tag). Is de lijst smal, dan worden ze naar
    # verhouding smaller, zodat de rekkolom leesbaar blijft en alle kolommen in beeld blijven.
    $rest = 0
    for ($n = 0; $n -lt $lv.Columns.Count; $n++) {
        if ($n -eq $i) { continue }
        if ($null -eq $lv.Columns[$n].Tag) { $lv.Columns[$n].Tag = $lv.Columns[$n].Width }
        $rest += [int]$lv.Columns[$n].Tag
    }
    $min = 160
    $factor = 1.0
    if ($rest -gt 0 -and ($ruimte - $rest) -lt $min) { $factor = [Math]::Max(0.45, ($ruimte - $min) / $rest) }
    $gebruikt = 0
    for ($n = 0; $n -lt $lv.Columns.Count; $n++) {
        if ($n -eq $i) { continue }
        $b = [int][Math]::Floor([int]$lv.Columns[$n].Tag * $factor)
        # Nooit smaller dan de kop: die moet leesbaar blijven.
        $kop = [System.Windows.Forms.TextRenderer]::MeasureText([string]$lv.Columns[$n].Text, $fVet).Width + 18
        if ($b -lt $kop) { $b = [Math]::Min($kop, [int]$lv.Columns[$n].Tag) }
        if ($lv.Columns[$n].Width -ne $b) { $lv.Columns[$n].Width = $b }
        $gebruikt += $b
    }
    $w = [Math]::Max(80, $ruimte - $gebruikt)
    if ($lv.Columns[$i].Width -ne $w) { $lv.Columns[$i].Width = $w }
}
function Lijst([int]$rek = 0) {
    $lv = New-Object System.Windows.Forms.ListView
    $lv.Tag = $rek
    $lv.Add_Resize({ param($s, $e) Rek-Kolom $s })
    $lv.Add_VisibleChanged({ param($s, $e) if ($s.Visible) { Rek-Kolom $s } })
    Donker $lv
    $lv.View = 'Details'; $lv.FullRowSelect = $true; $lv.MultiSelect = $true; $lv.HideSelection = $false
    $lv.BackColor = $cKaart; $lv.ForeColor = $cTekst; $lv.BorderStyle = 'None'; $lv.Font = $fBasis
    $lv.Dock = 'Fill'; $lv.OwnerDraw = $true
    $lv.Add_DrawColumnHeader({
        param($s, $e)
        $e.Graphics.FillRectangle($bKop, $e.Bounds)
        $vak = New-Object System.Drawing.Rectangle(($e.Bounds.X + 8), $e.Bounds.Y, ($e.Bounds.Width - 8), $e.Bounds.Height)
        [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $e.Header.Text, $fVet, $vak, $cZacht, [System.Windows.Forms.TextFormatFlags]'VerticalCenter, Left, EndEllipsis')
    })
    # Regels tekenen we zelf: wat hoger, met de accentkleur voor de gekozen regel (geen fel blauw of wit vlak).
    $lv.Add_DrawItem({ param($s, $e) $e.DrawDefault = $false })
    $lv.Add_DrawSubItem({
        param($s, $e)
        $kies = $e.Item.Selected
        $b = New-Object System.Drawing.SolidBrush($(if ($kies) { $cSelectie } else { $s.BackColor }))
        $e.Graphics.FillRectangle($b, $e.Bounds); $b.Dispose()
        $kleur = if ($e.Item.UseItemStyleForSubItems) { $e.Item.ForeColor } else { $e.SubItem.ForeColor }
        if ($kies -and $kleur -eq $cTekst) { $kleur = [System.Drawing.Color]::White }
        $vak = New-Object System.Drawing.Rectangle(($e.Bounds.X + 8), $e.Bounds.Y, [Math]::Max(1, $e.Bounds.Width - 10), $e.Bounds.Height)
        [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $e.SubItem.Text, $s.Font, $vak, $kleur, [System.Windows.Forms.TextFormatFlags]'VerticalCenter, Left, EndEllipsis, NoPrefix')
        if ($kies -and $e.ColumnIndex -eq 0) {
            $a = New-Object System.Drawing.SolidBrush($cAccent); $e.Graphics.FillRectangle($a, $e.Bounds.X, $e.Bounds.Y, 3, $e.Bounds.Height); $a.Dispose()
        }
    })
    $rij = New-Object System.Windows.Forms.ImageList; $rij.ImageSize = New-Object System.Drawing.Size(1, 30); $lv.SmallImageList = $rij
    # Het stukje kop rechts naast de laatste kolom tekent Windows zelf: ook donker maken.
    $lv.Add_HandleCreated({ param($s, $e) try { $h = [Kliplab.Bericht]::SendMessage($s.Handle, 0x101F, [IntPtr]::Zero, [IntPtr]::Zero); [void][Kliplab.Thema]::SetWindowTheme($h, 'DarkMode_ItemsView', $null) } catch { } })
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
Kliplab-TaakbalkVenster $form
# (Donkere titelbalk: dat doet Kliplab-TaakbalkVenster hierboven.)

# ----- balk bovenaan en menu onderin (stijl Aurora Bento) -----
# Bovenaan: logo en naam links, kanaal en versie en de status van de clip-hulp rechts.
# Onderin: het menu als zwevende balk met ronde knoppen, in het midden van het venster.
# (De namen $zij, $zijKop, $zijNav en $zijStatus zijn gebleven van de oude zijbalk; de rest van Kliplab gebruikt ze.)
$zij = New-Object System.Windows.Forms.Panel
$zij.Dock = 'Top'; $zij.Height = 64; $zij.BackColor = $cAchter
Dubbel $zij
Aurora-Vlak $zij -Kinderen
$zijKop = New-Object System.Windows.Forms.Panel
$zijKop.Location = '28,0'; $zijKop.Size = '260,64'; $zijKop.BackColor = $cAchter
Dubbel $zijKop
Aurora-Vlak $zijKop -Kinderen
$logo = New-Object System.Windows.Forms.PictureBox
$logo.Size = '34,34'; $logo.Location = '4,15'; $logo.SizeMode = 'Zoom'
$logoPad = Join-Path $app 'Kliplab-logo.png'
if (-not (Test-Path -LiteralPath $logoPad)) { $logoPad = Join-Path $app 'Stream-app-logo.png' }
if (Test-Path -LiteralPath $logoPad) { $logo.Image = [System.Drawing.Image]::FromFile($logoPad) }
$zijKop.Controls.Add($logo)
# Zachte gloed achter het logo (staat stil).
$logo.BackColor = [System.Drawing.Color]::Transparent
$zijKop.Add_Paint({
    param($s, $e)
    $a1 = $script:Thema.A1
    $m = 0.35
    $rr = 26 + 4 * $m
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddEllipse([single](21 - $rr), [single](32 - $rr), [single](2 * $rr), [single](2 * $rr))
    $pb = New-Object System.Drawing.Drawing2D.PathGradientBrush($p)
    $pb.CenterColor = [System.Drawing.Color]::FromArgb([int](50 + 70 * $m), $a1)
    $pb.SurroundColors = @([System.Drawing.Color]::FromArgb(0, $a1))
    $e.Graphics.SmoothingMode = 'AntiAlias'
    $e.Graphics.FillPath($pb, $p); $pb.Dispose(); $p.Dispose()
})
$merk = Label-Maak 'kliplab' $fGroot $cTekst; $merk.Location = '46,16'; $merk.BackColor = [System.Drawing.Color]::Transparent; $zijKop.Controls.Add($merk)
$zij.Controls.Add($zijKop)
$script:werkTekst = ($(if ($Inst.Kanaal) { '@' + $Inst.Kanaal + '  ' + [char]0x00B7 + '  ' } else { '' })) + 'Kliplab ' + $KliplabVersie
$script:werk = Label-Maak $werkTekst $fKlein $cZacht
$werk.BackColor = [System.Drawing.Color]::Transparent; $werk.AutoSize = $true
$werk.Add_Click({ if ($script:updateNieuw) { Vraag-Update $script:updateNieuw } })   # alleen als er een nieuwe versie klaarstaat (zie Toon-Update)
$zij.Controls.Add($werk)

# Status van de clip-hulp: ronde pil rechtsboven met een gekleurde stip (aan of uit).
$script:zijStatus = New-Object System.Windows.Forms.Panel
$zijStatus.BackColor = $cKaart; $zijStatus.Size = '300,46'
Dubbel $zijStatus
Glad-Vlak $zijStatus 23
Gloed-Rand $zijStatus 23
$script:hulpAan = $false
$script:zijPunt = Label-Maak ([string][char]0x25CF) $fVet $cZacht; $zijPunt.Location = '16,12'; $zijStatus.Controls.Add($zijPunt)
$script:zijTitel = Label-Maak 'Clip-hulp' $fVet $cTekst; $zijTitel.Location = '34,12'; $zijStatus.Controls.Add($zijTitel)
$script:zijTekst = Label-Maak '' $fKlein $cZacht; $zijTekst.Location = '106,14'; $zijTekst.AutoSize = $false; $zijTekst.Size = '178,20'; $zijTekst.AutoEllipsis = $true
$zijStatus.Controls.Add($zijTekst)
$zij.Controls.Add($zijStatus)
# Klik op de pil: clip-hulp starten of stoppen (met een vraag voor het stoppen).
function Wissel-ClipHulp {
    if (Clip-Hulp-Draait) {
        if (-not (Vraag 'Clip-hulp stoppen? Een clip die nu geknipt wordt, wordt de volgende keer opnieuw gemaakt.')) { return }
        Stop-ClipHulp; Start-Sleep -Seconds 1
    } else { Start-ClipHulp; Start-Sleep -Seconds 2 }
    try { Ververs-Start } catch { }
}
foreach ($c in @($zijStatus) + @($zijStatus.Controls)) { $c.Cursor = 'Hand'; $c.Add_Click({ try { Wissel-ClipHulp } catch { Meld ('Dat lukte niet: ' + $_.Exception.Message) } }) }
try { $pilTip = New-Object System.Windows.Forms.ToolTip; foreach ($c in @($zijStatus) + @($zijStatus.Controls)) { $pilTip.SetToolTip($c, 'Klik om de clip-hulp te starten of te stoppen') } } catch { }
$zetBoven = {
    $zijStatus.Left = [Math]::Max(300, $zij.ClientSize.Width - $zijStatus.Width - 28); $zijStatus.Top = 9
    $werk.Left = [Math]::Max(300, $zijStatus.Left - $werk.PreferredWidth - 18); $werk.Top = 23
    $werk.Visible = ($werk.Left -gt 300)
}
$zij.Add_Resize($zetBoven)

# Menu onderin: een zwevende balk in het midden (de knoppen staan in $zijNav, de balk zelf wordt getekend).
$script:dok = New-Object System.Windows.Forms.Panel
$dok.Dock = 'Bottom'; $dok.Height = 74; $dok.BackColor = $cAchter
Dubbel $dok
Aurora-Vlak $dok
$cDok = Kleur '#151827'
$zijNav = New-Object System.Windows.Forms.FlowLayoutPanel
$zijNav.FlowDirection = 'LeftToRight'; $zijNav.WrapContents = $false; $zijNav.AutoSize = $true; $zijNav.AutoSizeMode = 'GrowAndShrink'
$zijNav.BackColor = $cDok; $zijNav.Padding = '0,0,0,0'; $zijNav.Margin = '0,0,0,0'
$dok.Controls.Add($zijNav)
$zetDok = {
    $zijNav.Left = [int](($dok.ClientSize.Width - $zijNav.Width) / 2)
    $zijNav.Top = [int](($dok.ClientSize.Height - $zijNav.Height) / 2) - 4
    $dok.Invalidate()
}
$dok.Add_Resize($zetDok)
$zijNav.Add_Resize($zetDok)
# De balk achter de knoppen: afgerond, iets lichter dan de achtergrond, met een glazen rand.
$dok.Add_Paint({
    param($s, $e)
    $n = $zijNav
    if ($n.Width -lt 10) { return }
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
    $r = New-Object System.Drawing.Rectangle(($n.Left - 8), ($n.Top - 8), ($n.Width + 15), ($n.Height + 15))
    $d = $r.Height
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddArc($r.X, $r.Y, $d, $d, 90, 180); $p.AddArc(($r.Right - $d), $r.Y, $d, $d, 270, 180); $p.CloseFigure()
    $b = New-Object System.Drawing.SolidBrush($cDok); $g.FillPath($b, $p); $b.Dispose()
    $pen = New-Object System.Drawing.Pen($cRand, 1); $g.DrawPath($pen, $p); $pen.Dispose(); $p.Dispose()
})

$script:navKnoppen = @{}
$script:paginas = @{}
$script:huidigePagina = ''
# Een andere pagina: eerst alles klaarzetten zonder te tekenen (WM_SETREDRAW uit), daarna in een keer tekenen.
# Anders tekent Windows de oude en de nieuwe pagina stukje voor stukje door elkaar (flikkeren bij elke klik in het menu).
function Toon-Pagina([string]$naam) {
    $stil = $false
    try {
        if ($inhoud -and $inhoud.IsHandleCreated -and $form.Visible -and $form.WindowState -ne 'Minimized') {
            [void][Kliplab.Bericht]::SendMessage($inhoud.Handle, 0x000B, [IntPtr]::Zero, [IntPtr]::Zero); $stil = $true
        }
    } catch { }
    try { Toon-PaginaZelf $naam }
    finally {
        if ($stil) {
            try { [void][Kliplab.Bericht]::SendMessage($inhoud.Handle, 0x000B, [IntPtr]1, [IntPtr]::Zero) } catch { }
            $inhoud.Invalidate($true); $inhoud.Update()
        }
    }
}
function Toon-PaginaZelf([string]$naam) {
    $script:huidigePagina = $naam
    foreach ($k in $paginas.Keys) { $paginas[$k].Visible = ($k -eq $naam) }
    foreach ($k in $navKnoppen.Keys) {
        if ($k -eq $naam) { $navKnoppen[$k].BackColor = $cTekst; $navKnoppen[$k].ForeColor = $cAchter; $navKnoppen[$k].Font = $fVet }
        else { $navKnoppen[$k].BackColor = $cDok; $navKnoppen[$k].ForeColor = $cZacht; $navKnoppen[$k].Font = $fVet }
        # Geen harde kleurwissel onder de muis: de gloed loopt zelf vloeiend aan (zie de Paint hieronder).
        $navKnoppen[$k].FlatAppearance.MouseOverBackColor = $navKnoppen[$k].BackColor
        $navKnoppen[$k].FlatAppearance.MouseDownBackColor = $navKnoppen[$k].BackColor
        $navKnoppen[$k].Invalidate()
    }
    try { Start-PaginaIntro $paginas[$naam] } catch { }
    switch ($naam) { 'Aan de slag' { [void](Ververs-AanDeSlag) } 'Overzicht' { $script:wachtNu = $true; Ververs-Start } 'Clips' { Ververs-Clips } 'Posten' { Ververs-Posten } 'Viraal' { Ververs-Viraal } 'Opslag' { Ververs-Opslag } 'Logboek' { Ververs-Log } 'Instellingen' { Ververs-Instellingen } }
}
# Opslag en Logboek staan niet in het menu (links bij Instellingen); Aan de slag verdwijnt als alles klaar is.
# De Live-check staat als tegel op Overzicht. Minder knoppen (1.24): de pagina Posten heet in het menu "Clips" (al je
# clips, keuren en posten op een plek); de oude pagina Clips (bestanden, kluis) opent via Clips > Hele wachtrij.
$script:NavTekst = @{ 'Posten' = 'Clips' }
foreach ($naam in 'Aan de slag', 'Overzicht', 'Posten', 'Viraal', 'Instellingen') {
    $b = New-Object System.Windows.Forms.Button
    $tk = $(if ($NavTekst.ContainsKey($naam)) { $NavTekst[$naam] } else { $naam })
    $b.Text = $tk; $b.TextAlign = 'MiddleCenter'; $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0
    $b.FlatAppearance.MouseOverBackColor = $cDok; $b.FlatAppearance.BorderColor = $cDok; $b.TabStop = $false
    $b.BackColor = $cDok; $b.ForeColor = $cZacht; $b.Font = $fVet
    $b.Size = New-Object System.Drawing.Size(([System.Windows.Forms.TextRenderer]::MeasureText($tk, $fVet).Width + 44), 46)
    $b.Margin = '0,0,4,0'; $b.Cursor = 'Hand'
    $b.Tag = $naam
    $b.Add_Click({ param($s, $e) Toon-Pagina ([string]$s.Tag) })
    # Onder de muis licht de knop zacht op (vloeiend); de gekozen pagina is een witte pil.
    $b.Add_Paint({ param($s, $e) $msw = [Diagnostics.Stopwatch]::StartNew(); try { Teken-NavKnop $s $e.Graphics } catch { }; Meet 'menu' $msw $s })
    $b.Add_MouseEnter({ param($s, $e) $st = Bw-Staat $s; $st.Doel = 1.0; if (-not $script:Bw.Aan) { $st.H = 1.0 }; Bw-Wek; $s.Invalidate() })
    $b.Add_MouseLeave({ param($s, $e) $st = Bw-Staat $s; $st.Doel = 0.0; if (-not $script:Bw.Aan) { $st.H = 0.0 }; Bw-Wek; $s.Invalidate() })
    $zijNav.Controls.Add($b); $navKnoppen[$naam] = $b
}

# ----- inhoud -----
$inhoud = New-Object System.Windows.Forms.Panel
$inhoud.Dock = 'Fill'; $inhoud.BackColor = $cAchter; $inhoud.Padding = '20,0,20,0'
Dubbel $inhoud
Aurora-Vlak $inhoud

function Nieuwe-Pagina([string]$naam) {
    $p = New-Object System.Windows.Forms.Panel
    $p.Dock = 'Fill'; $p.BackColor = $cAchter; $p.Visible = $false
    Dubbel $p
    Aurora-Vlak $p
    $inhoud.Controls.Add($p); $paginas[$naam] = $p
    return $p
}
function Kopregel($pagina, [string]$klein, [string]$groot) {
    $k = New-Object System.Windows.Forms.Panel
    $k.Dock = 'Top'; $k.Height = 72; $k.BackColor = $cAchter
    Dubbel $k
    Aurora-Vlak $k -Kinderen
    # Kop altijd op dezelfde plek, ook op pagina's met binnenrand (lijst-pagina's).
    $x = 8 - $pagina.Padding.Left
    $streep = New-Object System.Windows.Forms.Panel; $streep.Location = New-Object System.Drawing.Point($x, 6); $streep.Size = '22,3'
    $streep.Add_Paint({ param($s, $e) $vb = New-Object System.Drawing.Drawing2D.LinearGradientBrush($s.ClientRectangle, $cAccent, $cCyaan, 0.0); $e.Graphics.FillRectangle($vb, $s.ClientRectangle); $vb.Dispose() })
    $k.Controls.Add($streep); $script:Strepen.Add($streep)
    $a = Label-Maak $klein $fKlein (Kleur '#8FE3EC'); $a.Location = New-Object System.Drawing.Point(($x + 28), 0); $a.BackColor = [System.Drawing.Color]::Transparent; $k.Controls.Add($a)
    $b = Label-Maak $groot $fTitel $cTekst; $b.Location = New-Object System.Drawing.Point(($x - 4), 18); $b.BackColor = [System.Drawing.Color]::Transparent; $k.Controls.Add($b)
    # Titel, regel erboven en streepje: bij het openen van de pagina schuift de titel in en lichten ze op (Start-PaginaIntro).
    $script:Koppen.Add([pscustomobject]@{ Pagina = $pagina; Kop = $k; Titel = $b; Klein = $a; Streep = $streep; X = ($x - 4); Start = $null; Klaar = $true })
    $pagina.Controls.Add($k)
    return $b
}

# ----- kleur per kanaal, met een vloeiende overgang -----
# Elk kanaal heeft een eigen kleur (soort kanaal). Bij een wissel loopt de kleur in ongeveer een halve seconde over,
# glijdt er een lichtje over de lichtlijn bovenaan en komt er even een kaartje met de naam en de soort van het kanaal.
function Meng-Kleur($a, $b, [double]$t) {
    $t = [Math]::Max(0.0, [Math]::Min(1.0, $t))
    return [System.Drawing.Color]::FromArgb([int]($a.R + ($b.R - $a.R) * $t), [int]($a.G + ($b.G - $a.G) * $t), [int]($a.B + ($b.B - $a.B) * $t))
}
function Uitloop([double]$t) { $t = [Math]::Max(0.0, [Math]::Min(1.0, $t)); return (1.0 - [Math]::Pow(1.0 - $t, 3)) }
# Zet de accentkleuren van heel Kliplab (A1 = hoofdkleur, A2 = einde van het verloop).
function Zet-ThemaKleuren($a1, $a2) {
    $oud = $script:Thema.A1
    $wit = [System.Drawing.Color]::White
    $l1 = Meng-Kleur $a1 $wit 0.35; $l2 = Meng-Kleur $a2 $wit 0.35
    $script:Thema.A1 = $a1; $script:Thema.A2 = $a2; $script:Thema.L1 = $l1; $script:Thema.L2 = $l2
    $script:cAccent = $a1; $script:cCyaan = $a2; $script:cAccentL = $l1
    # Gekozen regel in lijsten: een donkere tint van de kanaalkleur (bij limoen precies zoals altijd).
    $script:cSelectie = $(if ($a1.ToArgb() -eq (Kleur '#C8F560').ToArgb()) { Kleur '#1A2A22' } else { Meng-Kleur $cKaart $a1 0.10 })
    # Hoofdknoppen (die hebben de accentkleur als achtergrond) krijgen de nieuwe kleur.
    foreach ($k in @($script:KnopActies.Keys)) {
        if ($k -is [System.Windows.Forms.Button] -and $k.BackColor.ToArgb() -eq $oud.ToArgb()) {
            $k.BackColor = $a1; $k.FlatAppearance.MouseOverBackColor = $l1; $k.FlatAppearance.MouseDownBackColor = $a1
        }
    }
    foreach ($c in $script:Keuzes) { try { $c.Accent = $a1; $c.Kies = $script:cSelectie } catch { } }
    try { if ($script:lnkSoort) { $lnkSoort.LinkColor = $a1; $lnkSoort.ActiveLinkColor = $l1 } } catch { }
    # Vensters van posten (TikTok, Instagram, instellingen) openen in dezelfde kleur.
    try { $Kleur.Accent = $a1; $Kleur.Accent2 = (Meng-Kleur $a1 ([System.Drawing.Color]::Black) 0.22) } catch { }
}
# Wat er per beeldje opnieuw getekend moet worden: menu, hoofdknoppen, lichtlijnen en de kanaalkeuze.
function Teken-Accenten {
    foreach ($b in $navKnoppen.Values) { $b.Invalidate() }
    foreach ($k in @($script:KnopActies.Keys)) { if ($k -is [System.Windows.Forms.Button] -and $k.Visible -and $k.BackColor.ToArgb() -eq $script:Thema.A1.ToArgb()) { $k.Invalidate() } }
    foreach ($c in $script:Gloeden) { if ($c.Visible) { $c.Invalidate() } }
    foreach ($c in $script:Strepen) { if ($c.Visible) { $c.Invalidate() } }
    foreach ($c in $script:Keuzes) { if ($c.Visible) { $c.Invalidate() } }
    $lichtLijn.Invalidate()
}
# Lichtlijn bovenaan het venster in de kleur van het kanaal (2 pixels, rustig). Tijdens een wissel glijdt er een lichtje overheen.
$script:lichtLijn = New-Object System.Windows.Forms.Panel
# Boven in de rand van het inhoudsvak (niet gedockt: dan schuift er niets op), rekt mee met het venster.
$lichtLijn.Location = '0,0'; $lichtLijn.Size = New-Object System.Drawing.Size($inhoud.Width, 2); $lichtLijn.Anchor = 'Top,Left,Right'; $lichtLijn.BackColor = $cAchter
Dubbel $lichtLijn
$lichtLijn.Add_Paint({
    param($s, $e)
    $r = $s.ClientRectangle
    if ($r.Width -lt 4) { return }
    $vb = New-Object System.Drawing.Drawing2D.LinearGradientBrush($r, (Meng-Kleur $cAchter $script:Thema.A1 0.55), (Meng-Kleur $cAchter $script:Thema.A2 0.35), 0.0)
    $e.Graphics.FillRectangle($vb, $r); $vb.Dispose()
    $o = $script:Overgang
    if ($o -and $o.Klok.ElapsedMilliseconds -lt 900) {
        $x = [int](-260 + ($r.Width + 520) * (Uitloop ($o.Klok.ElapsedMilliseconds / 900.0)))
        $gl = New-Object System.Drawing.Rectangle($x, 0, 260, $r.Height)
        $lb = New-Object System.Drawing.Drawing2D.LinearGradientBrush($gl, $script:Thema.A1, $script:Thema.A1, 0.0)
        $mix = New-Object System.Drawing.Drawing2D.ColorBlend(3)
        $mix.Colors = @([System.Drawing.Color]::FromArgb(0, $script:Thema.A1), [System.Drawing.Color]::FromArgb(255, (Meng-Kleur $script:Thema.A1 ([System.Drawing.Color]::White) 0.6)), [System.Drawing.Color]::FromArgb(0, $script:Thema.A2))
        $mix.Positions = [single[]]@(0.0, 0.55, 1.0); $lb.InterpolationColors = $mix
        $e.Graphics.FillRectangle($lb, $gl); $lb.Dispose()
    }
})
$inhoud.Controls.Add($lichtLijn)
$lichtLijn.Visible = $false   # Aurora Bento: geen lijn bovenaan (het kaartje bij een kanaalwissel blijft)
# Kaartje met de naam en de soort van het kanaal: schuift bij een wissel even in beeld en weer weg.
$script:kaartje = New-Object System.Windows.Forms.Panel
$kaartje.Size = '340,66'; $kaartje.BackColor = $cAchter; $kaartje.Visible = $false; $kaartje.Anchor = 'Top,Right'
Dubbel $kaartje
$script:kaartA = 0.0
$kaartje.Add_Paint({
    param($s, $e)
    $o = $script:Overgang
    if (-not $o) { return }
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
    $a = $script:kaartA
    $r = New-Object System.Drawing.Rectangle(0, 0, ($s.Width - 1), ($s.Height - 1))
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $dd = 24; $p.AddArc($r.X, $r.Y, $dd, $dd, 180, 90); $p.AddArc($r.Right - $dd, $r.Y, $dd, $dd, 270, 90)
    $p.AddArc($r.Right - $dd, $r.Bottom - $dd, $dd, $dd, 0, 90); $p.AddArc($r.X, $r.Bottom - $dd, $dd, $dd, 90, 90); $p.CloseFigure()
    $bg = New-Object System.Drawing.SolidBrush((Meng-Kleur $cAchter $cKaart2 $a)); $g.FillPath($bg, $p); $bg.Dispose()
    $pen = New-Object System.Drawing.Pen((Meng-Kleur $cAchter $o.Naar1 (0.75 * $a)), 1); $g.DrawPath($pen, $p); $pen.Dispose(); $p.Dispose()
    # Streepje links in het verloop van het kanaal, en een stip in de kanaalkleur.
    $st = New-Object System.Drawing.Rectangle(12, 14, 4, ($s.Height - 28))
    $vb = New-Object System.Drawing.Drawing2D.LinearGradientBrush($st, (Meng-Kleur $cKaart2 $o.Naar1 $a), (Meng-Kleur $cKaart2 $o.Naar2 $a), 90.0)
    $g.FillRectangle($vb, $st); $vb.Dispose()
    $g.SmoothingMode = 'Default'
    [System.Windows.Forms.TextRenderer]::DrawText($g, [string]$o.Naam, $fVet, (New-Object System.Drawing.Rectangle(28, 10, ($s.Width - 40), 24)), (Meng-Kleur $cAchter $cTekst $a), [System.Windows.Forms.TextFormatFlags]'Left, VerticalCenter, EndEllipsis, NoPrefix')
    [System.Windows.Forms.TextRenderer]::DrawText($g, [string]$o.Soort, $fKlein, (New-Object System.Drawing.Rectangle(28, 34, ($s.Width - 40), 20)), (Meng-Kleur $cAchter $cZacht $a), [System.Windows.Forms.TextFormatFlags]'Left, VerticalCenter, EndEllipsis, NoPrefix')
})
$script:Overgang = $null
$script:overgangTimer = New-Object System.Windows.Forms.Timer
$overgangTimer.Interval = 16
$overgangTimer.Add_Tick({
    $o = $script:Overgang
    if (-not $o) { $overgangTimer.Stop(); return }
    $ms = [double]$o.Klok.ElapsedMilliseconds
    $t = Uitloop ($ms / 520.0)
    Zet-ThemaKleuren (Meng-Kleur $o.Van1 $o.Naar1 $t) (Meng-Kleur $o.Van2 $o.Naar2 $t)
    # Kaartje: inschuiven (0,28 s), even blijven staan, en weer wegschuiven.
    if ($ms -lt 280) { $a = Uitloop ($ms / 280.0); $kaartje.Top = [int](-62 + 68 * $a) }
    elseif ($ms -lt 1350) { $a = 1.0; $kaartje.Top = 6 }
    else { $a = [Math]::Max(0.0, 1.0 - ($ms - 1350) / 300.0); $kaartje.Top = [int](6 - 30 * (1.0 - $a)) }
    $script:kaartA = $a
    $kaartje.Invalidate()
    Teken-Accenten
    if ($ms -ge 1650) {
        $overgangTimer.Stop()
        Zet-ThemaKleuren $o.Naar1 $o.Naar2
        $script:Overgang = $null; $kaartje.Visible = $false
        $form.Invalidate($true)
    }
})
# Naar de kleur van een kanaal. -Direct: zonder overgang (bij het opstarten).
function Start-KanaalOvergang([string]$naam, $p, [switch]$Direct) {
    if (-not $p) { return }
    $naar1 = Kleur ([string]$p.A1); $naar2 = Kleur ([string]$p.A2)
    if ($Direct) { Zet-ThemaKleuren $naar1 $naar2; $form.Invalidate($true); return }
    $script:Overgang = @{ Van1 = $script:Thema.A1; Van2 = $script:Thema.A2; Naar1 = $naar1; Naar2 = $naar2
        Klok = [Diagnostics.Stopwatch]::StartNew(); Naam = $naam; Soort = ([string]$p.OnderwerpNaam + '  ' + [char]0x00B7 + '  ' + [string]$p.BronNaam) }
    # Het kaartje komt rechts in de kop van de pagina die open is (daar is plek, en het schuift er van boven in).
    $kop = @($script:Koppen | Where-Object { $_.Pagina.Visible } | Select-Object -First 1)
    $ouder = $(if ($kop.Count) { $kop[0].Kop } else { $inhoud })
    if ($kaartje.Parent -ne $ouder) { $ouder.Controls.Add($kaartje) }
    $kaartje.Left = [Math]::Max(0, $ouder.ClientSize.Width - $kaartje.Width - 8); $kaartje.Top = -62
    $script:kaartA = 0.0; $kaartje.Visible = $true; $kaartje.BringToFront()
    $overgangTimer.Start()
}
# Na het wijzigen van de soort (bijvoorbeeld bij de instellingen): kanaalkeuze en kleur bijwerken, met een overgang als de kleur anders is.
function Ververs-KanaalKleur {
    if (-not $script:posterGeladen) { return }
    try {
        Reload-Cfg; Vul-Kanalen
        $p = Get-KanaalProfiel
        if ((Kleur ([string]$p.A1)).ToArgb() -ne $script:Thema.A1.ToArgb()) { Start-KanaalOvergang (Get-KanaalTekst) $p }
        try { [void](Ververs-AanDeSlag) } catch { }
    } catch { }
}

# ===== Overzicht =====
# Stijl Aurora Bento: links een grote tegel (groet, hoeveel clips klaarstaan, clip-hulp), rechts kleine tegels
# (wachtrij, opslag, live-check), daaronder de volgende clips in de wachtrij. Ga je met de muis op een clip,
# dan wordt hij iets groter en speelt hij klein af.
$pStart = Nieuwe-Pagina 'Overzicht'
$uur = (Get-Date).Hour
$groet = if ($uur -lt 12) { 'Goedemorgen' } elseif ($uur -lt 18) { 'Goedemiddag' } else { 'Goedenavond' }
$script:groetTekst = $groet + $(if ($Inst.Namen) { ', ' + $Inst.Namen } else { '' }) + '.'
$raster = Scroll-Vlak $pStart 4
$raster.Padding = '0,10,0,0'
$raster.ColumnStyles.Clear()
foreach ($pct in 25, 25, 25, 25) { [void]$raster.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', $pct))) }
$raster.RowCount = 5
foreach ($i in 1..5) { [void]$raster.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('AutoSize'))) }
function Doorzichtig($c) { $c.BackColor = [System.Drawing.Color]::Transparent; return $c }
# Kleine tegel: grijs kopje, groot getal, regel eronder.
function Tegel([string]$titel) {
    $k = Kaart ''
    $k.Padding = '20,16,20,14'
    [void](Regel $k (Label-Maak $titel $fBasis $cZacht))
    return $k
}

# Grote tegel: groet, aantal clips, laatste stream en de clip-hulp.
$kHulp = Kaart ''
$kHulp.Padding = '28,22,28,20'
$script:lblHulp = Regel $kHulp (Doorzichtig (Label-Maak '' $fVet $cZacht))
$script:lblGroet = Regel $kHulp (Doorzichtig (Label-Maak $groetTekst $fGroot $cTekst)); $lblGroet.Margin = '0,10,0,2'
$script:lblHeld = Regel $kHulp (Doorzichtig (Label-Maak '' $fReus $cTekst)); $lblHeld.Margin = '0,0,0,8'
$script:lblStreamNaam = Regel $kHulp (Doorzichtig (Label-Maak '' $fBasis $cZacht))
$script:lblStappen = Regel $kHulp (Doorzichtig (Label-Maak '' $fKlein $cZacht)); $lblStappen.Margin = '0,0,0,10'
$script:knopClips = Knop 'Bekijk de clips' 'hoofd' { Toon-Pagina 'Posten' }
$script:knopHulp = Knop 'Clip-hulp starten' 'gewoon' { Wissel-ClipHulp }
$rijHeld = Regel $kHulp (Knoppenrij @($knopClips, $knopHulp))
$rijHeld.BackColor = [System.Drawing.Color]::Transparent
# Grote letters als er ruimte is; in een smal venster iets kleiner (dan past de zin op twee regels).
# Met speling (groot vanaf 640, klein onder 600): anders kan het blijven wisselen als de schuifbalk door de andere
# letter verschijnt en weer verdwijnt (17 pixels breedte), en blijft Kliplab bezig met opnieuw indelen.
$kHulp.Add_Resize({ param($s, $e)
    $f = $lblHeld.Font
    if ($s.Width -ge 640) { $f = $fReus } elseif ($s.Width -lt 600) { $f = $fHeld }
    if ($lblHeld.Font -ne $f) { $lblHeld.Font = $f } })
# Zachte kleurvlek in de grote tegel (kanaalkleur linksboven, blauw rechtsonder), zoals de aurora erachter.
$kHulp.Add_Paint({ param($s, $e) try { Teken-HulpVlek $s $e.Graphics } catch { } })
# Knoppen in deze tegel tekenen dezelfde vlekken achter hun ronde hoeken (anders zie je een donker blok om de knop).
$script:AchterExtra[$kHulp] = { param($s, $g) Teken-HulpVlek $s $g }
function Teken-HulpVlek($s, $g) {
    if ($s.Width -lt 40 -or $s.Height -lt 40) { return }
    $g.SmoothingMode = 'AntiAlias'
    foreach ($v in @(@($script:Thema.A1, 0.18, 0.10, 0.75, 60), @($cAurora[0], 0.95, 1.0, 0.7, 45))) {
        $rx = $s.Width * $v[3]; $ry = $s.Height * $v[3] * 1.1
        $p = New-Object System.Drawing.Drawing2D.GraphicsPath
        $p.AddEllipse([single]($s.Width * $v[1] - $rx), [single]($s.Height * $v[2] - $ry), [single](2 * $rx), [single](2 * $ry))
        $pb = New-Object System.Drawing.Drawing2D.PathGradientBrush($p)
        $pb.CenterColor = [System.Drawing.Color]::FromArgb([int]$v[4], $v[0]); $pb.SurroundColors = @([System.Drawing.Color]::FromArgb(0, $v[0]))
        $g.FillPath($pb, $p); $pb.Dispose(); $p.Dispose()
    }
}
# Starten als hij uit staat; draait hij, dan is de knop weg (stoppen kan met een klik op de pil Clip-hulp rechtsboven).
function Zet-HulpKnop([bool]$draait) {
    $knopHulp.Text = $(if ($draait) { 'Clip-hulp stoppen' } else { 'Clip-hulp starten' })
    $knopHulp.Visible = -not $draait   # (zelfde waarde opnieuw zetten doet niets; .Visible lezen kan niet: onwaar als de pagina dicht is)
    $knopHulp.BackColor = $cKaart2; $knopHulp.ForeColor = $cTekst
    $knopHulp.FlatAppearance.BorderSize = 1; $knopHulp.FlatAppearance.BorderColor = (Kleur '#343A55')
}

# Tegel: wachtrij
$kWachtAantal = Tegel 'Wachtrij'
$script:lblWachtAantal = Regel $kWachtAantal (Label-Maak '-' $fReus $cTekst)
$script:lblWachtKlein = Regel $kWachtAantal (Label-Maak '' $fKlein $cZacht)

# Tegel: opslag
$kOpslag = Tegel 'Opslag vrij'
$script:lblOpslagGroot = Regel $kOpslag (Label-Maak '' $fReus $cTekst)
$script:lblOpslagKlein = Regel $kOpslag (Label-Maak '' $fKlein $cZacht)
# De hele tegel is aan te klikken (opent Opslag); de knop Opslag bekijken staat ook bij Mappen.
foreach ($c in @($kOpslag) + @($kOpslag.Controls)) { $c.Cursor = 'Hand'; $c.Add_Click({ Toon-Pagina 'Opslag' }) }

# OBS koppelen: OBS zoeken, opnamemap overnemen, WebSocket aanzetten (als OBS dicht is) en de Live-check instellen.
function Invoke-ObsKoppelen {
    $form.Cursor = 'WaitCursor'
    $k = $null
    try { $k = Koppel-Obs -ZetWebsocketAan } catch { Meld ('OBS koppelen lukte niet: ' + $_.Exception.Message); return } finally { $form.Cursor = 'Default' }
    if (-not $k.ObsExe -and -not $k.OpnameMap -and -not $k.Websocket.Gevonden) { Meld ($k.LetOp -join "`r`n`r`n"); return }
    try { Bewaar-ObsInLivecheck $k (Join-Path $checkApp 'config.json') } catch { }
    $r = @(); $nieuweMap = $false
    if ($k.ObsExe) { $r += ($VINK + '  OBS gevonden: ' + $k.ObsExe); $Inst.ObsPad = [string]$k.ObsExe }
    if ($k.OpnameMap) {
        if ($k.OpnameMap.TrimEnd('\') -ne ([string]$Inst.OpnameMap).TrimEnd('\')) {
            if (Vraag ("OBS neemt op in:`r`n" + $k.OpnameMap + "`r`n`r`nKliplab kijkt nu in:`r`n" + $Inst.OpnameMap + "`r`n`r`nDe map van OBS overnemen? Dan maakt Kliplab clips van alles wat OBS opneemt.")) {
                $Inst.OpnameMap = [string]$k.OpnameMap; $nieuweMap = $true
                $r += ($VINK + '  Opnamemap overgenomen uit OBS: ' + $k.OpnameMap)
            } else { $r += ('-  Opnamemap niet veranderd: ' + $Inst.OpnameMap) }
        } else { $r += ($VINK + '  Opnamemap klopt: ' + $k.OpnameMap) }
    }
    if ($k.Websocket.Aan) { $r += ($VINK + '  Live-check gekoppeld aan OBS (WebSocket, poort ' + $k.Websocket.Poort + ')') }
    if ($k.ReplayBuffer) { $r += ($VINK + '  Replay-buffer staat aan (F9-clips)') }
    # Pas klaar als de Live-check ook echt bij OBS kan. Anders blijft de stap bij Aan de slag open.
    $Inst.ObsGekoppeld = [bool]$k.Websocket.Aan
    try { Bewaar-Instellingen $Inst } catch { Meld ('Opslaan lukte niet: ' + $_.Exception.Message); return }
    $tekst = ($r -join "`r`n")
    if ($k.LetOp.Count -gt 0) { $tekst += "`r`n`r`nNog doen:`r`n" + (($k.LetOp | ForEach-Object { '-  ' + $_ }) -join "`r`n") }
    if ($nieuweMap) {
        Meld ($tekst + "`r`n`r`nKliplab start opnieuw met de nieuwe opnamemap.")
        if (Clip-Hulp-Draait) { Stop-ClipHulp; Start-Sleep -Seconds 1; $script:hulpHerstart = $true }
        $script:herstart = $true
        $form.Close(); return
    }
    Meld $tekst
    try { Vul-Velden; [void](Ververs-AanDeSlag); Ververs-Live } catch { }
}

# Elke microfoon op een eigen spoor (obs-sporen.ps1): dan verstaat Kliplab jullie zonder spelgeluid en krijgt ieder een
# eigen kleur in de ondertitels. De streamer zegt zelf welke bronnen microfoons zijn: een capture card lijkt er ook op.
function Vraag-Microfoons($bronnen) {
    $d = New-Object System.Windows.Forms.Form
    $d.Text = 'Kliplab: microfoons apart opnemen'; $d.StartPosition = 'CenterParent'; $d.FormBorderStyle = 'FixedDialog'
    $d.MaximizeBox = $false; $d.MinimizeBox = $false; $d.BackColor = $cKaart; $d.ForeColor = $cTekst; $d.Font = $fBasis
    $d.AutoSize = $true; $d.AutoSizeMode = 'GrowAndShrink'; $d.Padding = '20,16,20,16'
    $t = New-Object System.Windows.Forms.TableLayoutPanel
    $t.AutoSize = $true; $t.ColumnCount = 2; $t.BackColor = $cKaart; $d.Controls.Add($t)
    $u = Label-Maak 'Typ bij elke microfoon wie erop praat. Laat andere bronnen, zoals je console, leeg. Je stream klinkt hetzelfde als eerst.' $fBasis $cTekst
    $u.MaximumSize = New-Object System.Drawing.Size(440, 0); $u.Margin = '0,0,0,12'; $t.Controls.Add($u, 0, 0); $t.SetColumnSpan($u, 2)
    $rij = 1; $vakken = @()
    foreach ($b in $bronnen) {
        $l = Label-Maak ([string]$b.Naam) $fBasis $cTekst; $l.Margin = '0,8,16,0'; $t.Controls.Add($l, 0, $rij)
        $v = New-Object System.Windows.Forms.TextBox; $v.Width = 220; $v.MaxLength = 24; $v.Margin = '0,4,0,4'; $v.AccessibleName = 'Wie praat er op ' + $b.Naam
        $t.Controls.Add($v, 1, $rij); $vakken += @{ Bron = [string]$b.Naam; Vak = $v }; $rij++
    }
    $ok = New-Object System.Windows.Forms.Button; $ok.Text = 'Instellen'; $ok.DialogResult = 'OK'; $ok.AutoSize = $true; $ok.Margin = '0,14,8,0'
    $nee = New-Object System.Windows.Forms.Button; $nee.Text = 'Annuleren'; $nee.DialogResult = 'Cancel'; $nee.AutoSize = $true; $nee.Margin = '0,14,0,0'
    $t.Controls.Add($ok, 0, $rij); $t.Controls.Add($nee, 1, $rij); $d.AcceptButton = $ok; $d.CancelButton = $nee
    try {
        if ($d.ShowDialog($form) -ne 'OK') { return $null }
        return , @($vakken | ForEach-Object { $n = ($_.Vak.Text -replace '[|=;"\s]+', ' ').Trim(); if ($n) { @{ Bron = $_.Bron; Naam = $n } } })
    } finally { $d.Dispose() }
}
function Stel-MicrofoonsIn {
    $ws = $null
    try {
        $o = Lees-ObsWebsocket
        if (-not $o.Aan) { Meld 'Kliplab kan OBS nog niet bereiken. Sluit OBS, kies Instellingen > Onderhoud > OBS opnieuw koppelen, open OBS weer en probeer dit nog een keer.'; return }
        $ws = ObsS-Verbind $o.Poort $o.Wachtwoord
        $b = @(ObsS-Bronnen $ws | Where-Object { $_.Mic })
        if (-not $b.Count) { Meld 'Er staat geen microfoon als aparte bron in OBS. Voeg elke microfoon toe bij Bronnen > + > Audio-invoer opnemen.'; return }
        $mics = Vraag-Microfoons $b
        if ($null -eq $mics) { return }
        $mics = @($mics)
        if (-not $mics.Count) {
            if ($Inst.MicSporen -and (Vraag 'Geen namen ingevuld. Wil je dat Kliplab weer alles van een spoor verstaat?')) { $Inst.MicSporen = ''; Bewaar-Instellingen $Inst; Herstart-ClipHulp }
            return
        }
        $r = ObsS-Zet $ws $mics
        if ($r.Fout) { Meld (ObsS-Melding $r); return }
        $Inst.MicSporen = ObsS-Tekst $r
        Bewaar-Instellingen $Inst
        Meld ('Klaar. OBS neemt voortaan apart op: ' + ((@($r.Sporen) | ForEach-Object { $_.Naam }) -join ', ') + '. Dit geldt vanaf je volgende opname; clips uit oudere opnames blijven zoals ze waren.')
        Herstart-ClipHulp
    } catch { Meld ('Microfoons instellen lukte niet: ' + $_.Exception.GetBaseException().Message) }
    finally { if ($ws) { $ws.Dispose() } }
}
function Herstart-ClipHulp { if (Clip-Hulp-Draait) { Stop-ClipHulp; Start-Sleep -Seconds 1; $script:hulpHerstart = $true; $script:herstart = $true; $form.Close() } }

# Tegel: Live-check (twee vakken breed). Het venster van de check heeft zelf ook "Open OBS" en de OBS-instellingen.
$kLive = Kaart '' -Kolommen 2
$kLive.Padding = '20,16,20,10'
[void](Regel $kLive (Label-Maak 'Live-check: klaar om live te gaan?' $fBasis $cZacht))
$liveLinks = Stapel 1; $liveLinks.BackColor = $cKaart; $liveLinks.Dock = 'Fill'
$script:lblLiveGroot = Regel $liveLinks (Label-Maak '' $fHeld $cTekst)
$script:lblLive = Regel $liveLinks (Label-Maak '' $fKlein $cZacht)
$liveKnoppen = New-Object System.Windows.Forms.FlowLayoutPanel
$liveKnoppen.FlowDirection = 'TopDown'; $liveKnoppen.WrapContents = $false; $liveKnoppen.AutoSize = $true; $liveKnoppen.AutoSizeMode = 'GrowAndShrink'
$liveKnoppen.Margin = '12,0,0,0'; $liveKnoppen.Padding = '0,0,0,0'
# OBS koppelen staat er alleen als de Live-check niet bij OBS kan (zie Ververs-Live); verder kan het altijd via Instellingen > Onderhoud.
$script:knopObs = Knop 'OBS koppelen' 'gewoon' { Invoke-ObsKoppelen }
foreach ($k in @((Knop 'Check alles' 'hoofd' { Start-Tool 'StreamCheck.ps1' }), $knopObs)) { $k.AutoSize = $false; $k.Width = 150; $liveKnoppen.Controls.Add($k) }
[void](Regel $kLive @($liveLinks, $liveKnoppen))

# Kaart: de volgende clips in de wachtrij, met een voorbeeld dat afspeelt onder de muis.
$kWacht = Kaart ''
$kWacht.Padding = '22,16,22,12'
$kopWacht = New-Object System.Windows.Forms.TableLayoutPanel
$kopWacht.ColumnCount = 2; $kopWacht.RowCount = 1; $kopWacht.AutoSize = $true; $kopWacht.AutoSizeMode = 'GrowAndShrink'
$kopWacht.Margin = '0,0,0,4'; $kopWacht.Padding = '0,0,0,0'; $kopWacht.Anchor = 'Top,Left,Right'
[void]$kopWacht.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 50)))
[void]$kopWacht.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 50)))
$lWachtKop = Label-Maak 'Volgende in de wachtrij' $fBasis $cZacht; $lWachtKop.Anchor = 'Left'
$script:lWachtHint = Label-Maak 'Klik op een clip om hem af te spelen, rechtsklik om hem te posten' $fKlein $cZacht; $lWachtHint.Anchor = 'Right'
$kopWacht.Controls.Add($lWachtKop, 0, 0); $kopWacht.Controls.Add($lWachtHint, 1, 0)
[void](Regel $kWacht $kopWacht)
# Alleen te zien als er niets gepost wordt: alle clips wachten op je goedkeuring, of het posten staat al een dag stil
# (zie Ververs-Wachtrij). De twee knoppen horen alleen bij het keuren.
$script:lKeurWacht = Regel $kWacht (Label-Maak '' $fBasis (Kleur '#F5B942'))
$script:rijKeurWacht = Regel $kWacht (Knoppenrij @((Knop 'Clips keuren' 'hoofd' { Toon-Pagina 'Posten'; $cmbBeeld.SelectedIndex = 4 }), (Knop 'Posten zonder keuren' 'gewoon' { Vraag-PostenZonderKeuren })))
$lKeurWacht.Visible = $false; $rijKeurWacht.Visible = $false
$script:rijWacht = New-Object System.Windows.Forms.Panel
$rijWacht.BackColor = $cKaart; $rijWacht.Height = 240; $rijWacht.Margin = '0,0,0,0'; $rijWacht.Anchor = 'Top,Left,Right'
Dubbel $rijWacht
[void](Regel $kWacht $rijWacht)
$script:lWachtLeeg = Label-Maak 'Er staan nog geen clips in de wachtrij. Zodra de clip-hulp clips heeft gemaakt, zie je ze hier.' $fBasis $cZacht
$lWachtLeeg.Location = '0,8'; $lWachtLeeg.Visible = $false
$rijWacht.Controls.Add($lWachtLeeg)

# Kaart: de best bekeken clip die nog niet op TikTok staat. Een klik en hij staat in je TikTok-inbox (zie tiktok-beste.ps1).
$script:kTikTok = Kaart '' -Kolommen 2
$kTikTok.Padding = '22,14,22,12'
$ttLinks = Stapel 1; $ttLinks.BackColor = $cKaart; $ttLinks.Dock = 'Fill'
$script:lTtKop = Regel $ttLinks (Label-Maak 'Beste clip voor TikTok' $fBasis $cZacht)
$script:lTtTitel = Regel $ttLinks (Label-Maak '' $fKop $cTekst)
$script:lTtInfo = Regel $ttLinks (Label-Maak '' $fKlein $cZacht)
$script:knopTt = Knop 'Naar TikTok' 'hoofd' { Doe-TikTok }
$script:knopTtKijk = Knop 'Afspelen' 'gewoon' { if ($script:TtClip) { [void](Speel-Clip ([string](Use-TikTokVersie $script:TtClip).Mp4)) } }
$script:knopTtNee = Knop 'Overslaan' 'gewoon' { if ($script:TtClip) { Set-TikTokNee $script:TtClip; $script:TtMelding = ''; Ververs-Wachtrij -Nu } }
$ttKnoppen = New-Object System.Windows.Forms.FlowLayoutPanel
$ttKnoppen.FlowDirection = 'LeftToRight'; $ttKnoppen.WrapContents = $false; $ttKnoppen.AutoSize = $true; $ttKnoppen.AutoSizeMode = 'GrowAndShrink'
$ttKnoppen.Margin = '12,14,0,0'; $ttKnoppen.Padding = '0,0,0,0'; $ttKnoppen.BackColor = $cKaart
foreach ($k in @($knopTt, $knopTtKijk, $knopTtNee)) { $ttKnoppen.Controls.Add($k) }
[void](Regel $kTikTok @($ttLinks, $ttKnoppen))
$kTikTok.Visible = $false
$script:TtClip = $null; $script:TtMelding = ''; $script:TtBezig = $false; $script:TtCijfersStart = [datetime]::MinValue
function Toon-TikTok($beste) {
    if ($script:TtBezig) { return }
    $b = @($beste) | Select-Object -First 1
    $script:TtClip = $(if ($b) { $b.Clip } else { $null })
    $klaar = $(if ($b) { Test-TikTokKlaar } else { $true })
    $knopTt.Text = $(if ($klaar) { 'Naar TikTok' } else { 'TikTok koppelen' })
    foreach ($k in @($knopTt, $knopTtKijk, $knopTtNee)) { $k.Visible = [bool]$b; $k.Enabled = $true }
    if ($b) {
        $lTtTitel.Text = [string](Use-TikTokVersie $b.Clip).Title
        $lTtInfo.Text = $(if ($script:TtMelding) { $script:TtMelding } elseif ($klaar) { Get-TikTokBesteTekst $b } else { (Get-TikTokBesteTekst $b) + ' Eerst een keer koppelen, daarna is het een klik per clip.' })
    } else { $lTtTitel.Text = 'Alles staat op TikTok of in je TikTok-inbox.'; $lTtInfo.Text = $script:TtMelding }
    $kTikTok.Visible = [bool]($b -or $script:TtMelding)
    if ($b) { Start-TikTokCijfers }
}
# Verse weergaven op de achtergrond halen (hooguit elk uur; ClipPoster haalt ze zelf hoogstens een keer per dag op).
function Start-TikTokCijfers {
    if ($env:KLIPLAB_ROOKTEST -or ((Get-Date) - $script:TtCijfersStart).TotalMinutes -lt 60) { return }
    $script:TtCijfersStart = Get-Date
    $a = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Cijfers' -f (Join-Path $app 'ClipPoster.ps1')
    if ($script:KanaalSlug) { $a += ' -Kanaal "' + $script:KanaalSlug + '"' }
    try { Start-Process powershell.exe -ArgumentList $a -WindowStyle Hidden } catch { Schrijf-WachtFout ('Weergaven bijwerken starten lukte niet: ' + $_.Exception.Message) }
}
function Doe-TikTok {
    $c = $script:TtClip
    if (-not $c -or $script:TtBezig) { return }
    $ErrorActionPreference = 'Stop'
    $script:TtMelding = ''
    foreach ($k in @($knopTt, $knopTtKijk, $knopTtNee)) { $k.Enabled = $false }
    $script:TtBezig = $true
    try {
        if (-not (Test-TikTokKlaar)) {
            $script:CentraalCfg = $null   # opnieuw vragen: misschien staat TikTok sinds kort klaar op de server
            if (Test-Centraal 'tiktok_client_key') {
                $lTtInfo.Text = 'Log in bij TikTok in je browser en geef toestemming...'
                [void](Connect-TikTok '' '')
                $script:TtMelding = 'TikTok is gekoppeld. Klik nu op Naar TikTok.'
            } else { Invoke-Socials }
        }
        elseif ((Get-TikTokModus) -eq 'inbox') {
            $lTtInfo.Text = 'Versturen naar je TikTok-inbox...'
            $r = Send-TikTokInboxStil $c { [System.Windows.Forms.Application]::DoEvents() }
            if ($c.TikTok) { try { Move-ToGepost $c } catch { } }   # stond er al op
            $script:TtMelding = $(if ($r.Ok) { '"' + [string]$c.Title + '": ' + $r.Tekst } else { $r.Tekst })
        }
        else {
            if (Show-TikTokPost $c) { if ($c.TikTok) { try { Move-ToGepost $c } catch { } }; $script:TtMelding = '"' + [string]$c.Title + '" staat op TikTok.' }
        }
    } catch { $script:TtMelding = 'Dat lukte niet: ' + $_.Exception.Message }
    finally { $script:TtBezig = $false }
    Ververs-Wachtrij -Nu
}

# Kaart: status (breed)
$kStatus = Kaart 'Waar staat het systeem?'
$script:lblStatus = Regel $kStatus (Label-Maak '' $fBasis $cTekst)

# Kaart: mappen. Alleen te zien als er nog oude losse mappen zijn: alles naar Video's\Kliplab verplaatsen.
# (Kliplab-map openen, opslag en logboek staan bij Instellingen > Deze pc; de tegel Opslag vrij opent ook Opslag.)
$script:kMappen = Kaart 'Mappen'
$script:lSamen = Regel $kMappen (Label-Maak '' $fBasis $cZacht)
$script:rijSamen = Regel $kMappen (Knoppenrij @((Knop 'Alles naar de Kliplab-map' 'hoofd' { Invoke-MappenSamenvoegen })))
$kMappen.Visible = $false; $script:mappenKaartAan = $false

# Alles op zijn plek: grote tegel links (twee rijen hoog), tegels rechts, daaronder de wachtrij, dan status en mappen.
$raster.Controls.Add($kHulp, 0, 0); $raster.SetColumnSpan($kHulp, 2); $raster.SetRowSpan($kHulp, 2)
$raster.Controls.Add($kWachtAantal, 2, 0); $raster.Controls.Add($kOpslag, 3, 0)
$raster.Controls.Add($kLive, 2, 1); $raster.SetColumnSpan($kLive, 2)
$raster.Controls.Add($kTikTok, 0, 2); $raster.SetColumnSpan($kTikTok, 4)
$raster.Controls.Add($kWacht, 0, 3); $raster.SetColumnSpan($kWacht, 4)
$raster.Controls.Add($kStatus, 0, 4); $raster.SetColumnSpan($kStatus, 4)
$raster.Controls.Add($kMappen, 2, 4); $raster.SetColumnSpan($kMappen, 2)

# ----- wachtrij-tegels met clip-voorbeeld -----
# Per clip maakt ffmpeg op de achtergrond een klein bewegend voorbeeld (GIF, 5 seconden, 10 beeldjes per seconde) in
# Hulp\voorbeelden. Het eerste beeldje is de stilstaande tegel; onder de muis groeit de tegel en speelt het voorbeeld.
# De beeldjes worden door de klok van de beweging (Bw-Stap) gewisseld, niet door een eigen draad van Windows.
$script:Wacht = @{
    Tegels = (New-Object System.Collections.Generic.List[object]); Laatst = [datetime]::MinValue; StilLaatst = [datetime]::MinValue; Stil24 = $null; Sleutel = ''
    Banen = (New-Object System.Collections.Generic.List[object]); Bezig = $null; Map = (Join-Path $hulp 'voorbeelden'); Mislukt = @{}
    Ffmpeg = $null; Fps = 10.0; Breed = 200; Stil = 0
}
$script:wachtTimer = New-Object System.Windows.Forms.Timer
$script:wachtTimer.Interval = 700
$script:wachtTimer.Add_Tick({ try { Wacht-Pomp } catch { } })
foreach ($i in 0..5) {
    $p = New-Object System.Windows.Forms.Panel
    $p.BackColor = $cKaart; $p.Cursor = 'Hand'; $p.Visible = $false
    Dubbel $p
    $p.Tag = @{ Clip = $null; Gif = $null; Beeld = $null; Beeldjes = 0; Beeldje = -1; H = 0.0; Doel = 0.0; Start = 0.0; Basis = [System.Drawing.Rectangle]::Empty; Melding = ''; Nr = $i; Label = ''; Druk = '' }
    $p.Add_Paint({ param($s, $e) $msw = [Diagnostics.Stopwatch]::StartNew(); try { Teken-WachtTegel $s $e.Graphics } catch { }; Meet 'wachttegels' $msw })
    $p.Add_MouseEnter({ param($s, $e) Wacht-Muis $s $true })
    $p.Add_MouseLeave({ param($s, $e) Wacht-Muis $s $false })
    # Klik zelf afhandelen bij loslaten (Windows' eigen Click vraagt ook dat het venster onder de muis precies deze tegel is,
    # en dat kan net misgaan terwijl de tegel groeit).
    $p.Add_MouseDown({ param($s, $e) $s.Tag.Druk = [string]$e.Button })
    $p.Add_MouseUp({ param($s, $e)
        $knop = [string]$s.Tag.Druk; $s.Tag.Druk = ''
        if ($knop -ne [string]$e.Button -or -not $s.ClientRectangle.Contains($e.Location)) { return }
        if ($knop -eq 'Right') { Post-WachtClip $s } elseif ($knop -eq 'Left') { Open-WachtClip $s } })
    $rijWacht.Controls.Add($p); $script:Wacht.Tegels.Add($p)
}
# Plaats en maat van de tegels: zes vakken over de hele breedte (9:16), met ruimte om onder de muis te groeien.
$script:zetWacht = {
    if ($null -ne $script:Meet) { $script:Meet['wachtrij-maat (keer)'] = [int]$script:Meet['wachtrij-maat (keer)'] + 1 }
    # (Let op: in PowerShell zijn $breed en $Breed dezelfde variabele; daarom geen $W naast $w.)
    $breed = $rijWacht.ClientSize.Width
    if ($breed -lt 60) { return }
    $gat = 16
    # Zo groot dat de rij nog in beeld past zonder te scrollen (maar nooit kleiner dan 100 en nooit groter dan 150 breed).
    $sv = $raster.Parent
    $vrij = $sv.ClientSize.Height - $kWacht.Top - $rijWacht.Top - 22
    $hMax = [Math]::Max(178, [int](($vrij - 4) / 1.14))
    $w = [int][Math]::Min([Math]::Min(150, [Math]::Floor(($breed - 5 * $gat) / 6)), [Math]::Floor($hMax * 9 / 16))
    $w = [Math]::Max(60, $w)
    # Tegen heen-en-weer: een grotere rij kan een schuifbalk geven, die maakt alles smaller, waardoor de rij weer kleiner
    # wordt, enzovoort (dat kostte veel processortijd). Springt de maat terug naar die van twee keer geleden, dan blijft
    # de kleinste van de twee staan tot het venster een andere maat krijgt.
    $fs = [string]$form.ClientSize
    $wm = $script:WachtMaat
    if ($wm.F -ne $fs) { $wm.F = $fs; $wm.Slot = 0; $wm.Hist.Clear() }
    if ($wm.Slot -gt 0) { $w = [Math]::Min($w, $wm.Slot) }
    elseif ($wm.Hist.Count -ge 2 -and $w -eq $wm.Hist[$wm.Hist.Count - 2] -and $w -ne $wm.Hist[$wm.Hist.Count - 1]) {
        $wm.Slot = [Math]::Min($w, $wm.Hist[$wm.Hist.Count - 1]); $w = $wm.Slot
    }
    if ($wm.Hist.Count -eq 0 -or $wm.Hist[$wm.Hist.Count - 1] -ne $w) { $wm.Hist.Add($w); if ($wm.Hist.Count -gt 6) { $wm.Hist.RemoveAt(0) } }
    $h = [int]($w * 16 / 9)
    $rh = [int][Math]::Ceiling($h * 1.14) + 4
    if ($rijWacht.Height -ne $rh) { $rijWacht.Height = $rh }
    $stap = $(if ($breed -gt $w) { ($breed - $w) / 5.0 } else { 0 })
    foreach ($t in $script:Wacht.Tegels) {
        $st = $t.Tag
        $st.Basis = New-Object System.Drawing.Rectangle([int]($st.Nr * $stap), [int](($rh - $h) / 2), $w, $h)
        Zet-WachtMaat $t
    }
    $mx = [Math]::Max(100, $breed)
    if ($lWachtLeeg.MaximumSize.Width -ne $mx) { $lWachtLeeg.MaximumSize = New-Object System.Drawing.Size($mx, 0) }
}
$script:WachtMaat = @{ F = ''; Slot = 0; Hist = (New-Object System.Collections.Generic.List[int]) }
$rijWacht.Add_Resize($zetWacht)
$kWacht.Add_LocationChanged($zetWacht)
$raster.Parent.Add_Resize($zetWacht)
function Zet-WachtMaat($t) {
    $st = $t.Tag; $b = $st.Basis
    if ($b.Width -lt 1) { return }
    $f = 1.0 + 0.12 * (Bw-Uit $st.H)
    $w = [int]($b.Width * $f); $h = [int]($b.Height * $f)
    $x = [int]($b.X + ($b.Width - $w) / 2); $y = [int]($b.Y + ($b.Height - $h) / 2)
    $x = [Math]::Max(0, [Math]::Min($x, $rijWacht.ClientSize.Width - $w)); $y = [Math]::Max(0, $y)
    if ($t.Left -ne $x -or $t.Top -ne $y -or $t.Width -ne $w -or $t.Height -ne $h) { $t.SetBounds($x, $y, $w, $h) }
}
# Afgeronde rechthoek als pad (voor gladde hoeken).
function Rond-Pad([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = 2 * $r
    $p.AddArc($x, $y, $d, $d, 180, 90); $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90); $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90); $p.CloseFigure()
    return $p
}
# Tekst inkorten tot hij in $regels regels van $breed pixels past (woord voor woord, met ... erachter).
$script:KortCache = @{}
function Kort-Tekst([string]$t, $font, [int]$breed, [int]$regels) {
    $sl = $t + '|' + $breed + '|' + $regels + '|' + $font.Size
    if ($script:KortCache.ContainsKey($sl)) { return $script:KortCache[$sl] }
    $tf = [System.Windows.Forms.TextFormatFlags]'Left, WordBreak, NoPrefix, NoPadding'
    $max = $font.Height * $regels + 2
    $maat = New-Object System.Drawing.Size($breed, 1000)
    # Een woord dat breder is dan de tegel (bijvoorbeeld een bestandsnaam) wordt eerst zelf ingekort.
    $delen = @($t -split ' ' | ForEach-Object {
        $wd = $_
        if ([System.Windows.Forms.TextRenderer]::MeasureText($wd, $font).Width -gt $breed) {
            while ($wd.Length -gt 2 -and [System.Windows.Forms.TextRenderer]::MeasureText($wd + [char]0x2026, $font).Width -gt $breed) { $wd = $wd.Substring(0, $wd.Length - 1) }
            $wd = $wd + [char]0x2026
        }
        $wd })
    $t = $delen -join ' '
    $uit = $t
    if ([System.Windows.Forms.TextRenderer]::MeasureText($t, $font, $maat, $tf).Height -gt $max) {
        $woorden = @($t -split ' ')
        for ($n = $woorden.Count - 1; $n -ge 1; $n--) {
            $uit = (($woorden[0..($n - 1)]) -join ' ').TrimEnd(',', '.', ' ', '-') + [char]0x2026
            if ([System.Windows.Forms.TextRenderer]::MeasureText($uit, $font, $maat, $tf).Height -le $max) { break }
        }
    }
    if ($script:KortCache.Count -gt 500) { $script:KortCache.Clear() }
    $script:KortCache[$sl] = $uit
    return $uit
}
function Teken-WachtTegel($s, $g) {
    $st = $s.Tag; $w = $s.Width; $h = $s.Height
    if ($w -lt 12 -or $h -lt 12) { return }
    $g.Clear($cKaart)
    $g.SmoothingMode = 'AntiAlias'; $g.InterpolationMode = 'HighQualityBilinear'; $g.PixelOffsetMode = 'Half'
    $r = [single]14
    $pad = Rond-Pad 0.5 0.5 ($w - 1) ($h - 1) $r
    try {
        if ($st.Beeld) {
            # Beeld vult de tegel (bijsnijden waar nodig), via een textuur zodat de hoeken glad blijven.
            $bm = $st.Beeld
            $sc = [Math]::Max($w / $bm.Width, $h / $bm.Height)
            $tb = New-Object System.Drawing.TextureBrush($bm)
            $tb.WrapMode = 'Clamp'
            $tb.TranslateTransform([single](($w - $bm.Width * $sc) / 2), [single](($h - $bm.Height * $sc) / 2))
            $tb.ScaleTransform([single]$sc, [single]$sc)
            $g.FillPath($tb, $pad); $tb.Dispose()
        } else {
            $vb = New-Object System.Drawing.Drawing2D.LinearGradientBrush((New-Object System.Drawing.Rectangle(0, 0, $w, $h)), $cKaart2, (Kleur '#0C0E17'), 90.0)
            $g.FillPath($vb, $pad); $vb.Dispose()
            if ($st.Melding) {
                $vak = New-Object System.Drawing.Rectangle(10, [int]($h * 0.32), ($w - 20), 44)
                [System.Windows.Forms.TextRenderer]::DrawText($g, $st.Melding, $fKlein, $vak, $cZacht, [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, WordBreak, NoPrefix')
            }
        }
        # Onderin donker verloop met de titel.
        $hv = [int]($h * 0.42)
        $onder = New-Object System.Drawing.Rectangle(0, ($h - $hv), $w, $hv)
        $vb = New-Object System.Drawing.Drawing2D.LinearGradientBrush($onder, [System.Drawing.Color]::FromArgb(0, 0, 0, 0), [System.Drawing.Color]::FromArgb(215, 0, 0, 0), 90.0)
        $oud = $g.Clip; $g.SetClip($pad); $g.FillRectangle($vb, $onder); $g.Clip = $oud; $vb.Dispose()
        if ($st.Clip) {
            # Titel onderin: hooguit drie regels, anders ingekort met ... (nooit afgesneden tekst).
            $tf = [System.Windows.Forms.TextFormatFlags]'Left, WordBreak, NoPrefix, NoPadding'
            $tt = Kort-Tekst ([string]$st.Clip.Title) $fKlein ($w - 18) 3
            $th = [System.Windows.Forms.TextRenderer]::MeasureText($tt, $fKlein, (New-Object System.Drawing.Size(($w - 18), 1000)), $tf).Height
            $vak = New-Object System.Drawing.Rectangle(9, ($h - 9 - $th), ($w - 18), $th)
            [System.Windows.Forms.TextRenderer]::DrawText($g, $tt, $fKlein, $vak, [System.Drawing.Color]::White, $tf)
            $knopY = 19
            # Linksboven: waarom hij niet in de wachtrij staat, of anders de viraal-score.
            if ($st.Label) {
                $tw = [System.Windows.Forms.TextRenderer]::MeasureText($st.Label, $fKlein, (New-Object System.Drawing.Size(500, 30)), [System.Windows.Forms.TextFormatFlags]'NoPadding, NoPrefix').Width
                $bw2 = [Math]::Min($w - 16, $tw + 16)
                if ((8 + $bw2) -gt ($w - 38)) { $knopY = 46 }   # lang label: het afspeelknopje eronder, niet eroverheen
                $pil = Rond-Pad 8 8 $bw2 22 11
                $pb = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(200, 12, 14, 24)); $g.FillPath($pb, $pil); $pb.Dispose()
                $pp = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(120, 255, 255, 255), 1); $g.DrawPath($pp, $pil); $pp.Dispose(); $pil.Dispose()
                [System.Windows.Forms.TextRenderer]::DrawText($g, $st.Label, $fKlein, (New-Object System.Drawing.Rectangle(8, 8, [int]$bw2, 22)), [System.Drawing.Color]::White,
                    [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, NoPrefix, SingleLine, EndEllipsis')
            } elseif ($st.Clip.Score -ge 0) {
                $sc = [string]$st.Clip.Score
                $tw = [System.Windows.Forms.TextRenderer]::MeasureText($sc, $fVet).Width
                $pil = Rond-Pad 8 8 ([Math]::Max(30, $tw + 6)) 22 11
                $pb = New-Object System.Drawing.SolidBrush($script:Thema.A1); $g.FillPath($pb, $pil); $pb.Dispose(); $pil.Dispose()
                [System.Windows.Forms.TextRenderer]::DrawText($g, $sc, $fVet, (New-Object System.Drawing.Rectangle(8, 8, ([Math]::Max(30, $tw + 6)), 22)), $cAchter,
                    [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, NoPrefix')
            }
            # Afspeelknopje rechtsboven (weg zolang hij speelt).
            if ($st.H -lt 0.5 -or -not $st.Gif) {
                $cx = $w - 22; $cy = $knopY
                $bb = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(150, 0, 0, 0)); $g.FillEllipse($bb, ($cx - 12), ($cy - 12), 24, 24); $bb.Dispose()
                $dr = [System.Drawing.PointF[]]@((New-Object System.Drawing.PointF(($cx - 4), ($cy - 6))), (New-Object System.Drawing.PointF(($cx + 6), $cy)), (New-Object System.Drawing.PointF(($cx - 4), ($cy + 6))))
                $g.FillPolygon([System.Drawing.Brushes]::White, $dr)
            }
        }
        # Rand: rustig, onder de muis in de kanaalkleur.
        $rk = Bw-Meng (Kleur '#3A4060') $script:Thema.A1 $st.H
        $pen = New-Object System.Drawing.Pen($rk, $(if ($st.H -gt 0.05) { 2.0 } else { 1.0 })); $g.DrawPath($pen, $pad); $pen.Dispose()
    } finally { $pad.Dispose() }
}
function Wacht-Muis($t, [bool]$erop) {
    $st = $t.Tag
    if (-not $st.Clip) { return }
    $st.Doel = $(if ($erop) { 1.0 } else { 0.0 })
    if ($erop) { $t.BringToFront(); $st.Start = $script:Bw.T; $st.Beeldje = -1 }
    if (-not $script:Bw.Aan) { $st.H = $st.Doel; Zet-WachtMaat $t }
    if (-not $erop) { Zet-WachtBeeldje $t 0 }
    $script:Bw.Wek = $true; Bw-Wek
    $t.Invalidate()
}
# Klik op een clip op Overzicht: de clip afspelen in je eigen videospeler (elke tegel, ook clips uit de wachtrij).
# Posten met die clip open je met de rechtermuisknop.
function Open-WachtClip($t) {
    $c = $t.Tag.Clip
    if (-not $c) { return }
    [void](Speel-Clip ([string]$c.Mp4))
}
function Post-WachtClip($t) {
    $c = $t.Tag.Clip
    if (-not $c) { return }
    Toon-Pagina 'Posten'
    # Staat de clip niet in de gekozen lijst (bijvoorbeeld: wacht op keuring), dan de lijst waar hij wel in staat.
    if (-not @($script:Shown | Where-Object { [string]$_.Mp4 -eq [string]$c.Mp4 }).Count) {
        $cmbBeeld.SelectedIndex = $(if (Is-TeKeuren $c) { 4 } else { 3 })
    }
    for ($i = 0; $i -lt @($script:Shown).Count; $i++) {
        if ([string]@($script:Shown)[$i].Mp4 -eq [string]$c.Mp4) { $lvPost.Items[$i].Selected = $true; $lvPost.EnsureVisible($i); break }
    }
}
# Een clip afspelen. Lukt het niet (geen videospeler gekoppeld aan .mp4, bestand weg), dan zeg Kliplab waarom
# en opent hij de map met de clip erin gekozen. $script:Afgespeeld onthoudt de laatste (voor de kliktest).
$script:Afgespeeld = ''
function Speel-Clip([string]$pad) {
    $fout = ''; $script:AfspeelFout = ''
    if (-not $pad -or -not (Test-Path -LiteralPath $pad)) { $fout = 'Deze clip staat niet meer op zijn plek: ' + $pad }
    else {
        $script:Afgespeeld = $pad
        if ($env:KLIPLAB_ROOKTEST) { return $true }   # in de test geen videospeler openen
        try {
            if ($pad -like '*.kliplab') { Invoke-Item -LiteralPath (Kluis-Bekijkpad $pad) } else { Invoke-Item -LiteralPath $pad }
            return $true
        } catch {
            $fout = 'Afspelen lukte niet (' + $_.Exception.Message + '). Kliplab opent de map met de clip.'
            try { Start-Process explorer.exe -ArgumentList ('/select,"' + $pad + '"') } catch { }
        }
    }
    $script:AfspeelFout = $fout
    if (-not $env:KLIPLAB_ROOKTEST) { Meld $fout }
    return $false
}
# Zet beeldje $n van het voorbeeld in de tegel (het beeld wordt gekopieerd: dat tekent sneller en veiliger).
function Zet-WachtBeeldje($t, [int]$n) {
    $st = $t.Tag
    if (-not $st.Gif -or $st.Beeldjes -lt 1) { return }
    $n = $n % $st.Beeldjes
    if ($n -eq $st.Beeldje) { return }
    [void]$st.Gif.SelectActiveFrame([System.Drawing.Imaging.FrameDimension]::Time, $n)
    $gg = [System.Drawing.Graphics]::FromImage($st.Beeld)
    try { $gg.DrawImage($st.Gif, 0, 0, $st.Beeld.Width, $st.Beeld.Height) } finally { $gg.Dispose() }
    $st.Beeldje = $n
    $t.Invalidate()
}
# Elke tik (vanuit Bw-Stap): groeien/krimpen en het voorbeeld laten lopen. Geeft $true zolang er iets beweegt.
function Wacht-Stap([double]$dt) {
    $druk = $false
    if (-not $rijWacht.Visible) { return $false }
    $bw = $script:Bw
    foreach ($t in $script:Wacht.Tegels) {
        $st = $t.Tag
        if (-not $t.Visible) { continue }
        if ($st.H -ne $st.Doel) {
            $stap = $dt / 0.18
            if (-not $bw.Aan -or $stap -le 0) { $st.H = $st.Doel }
            elseif ($st.H -lt $st.Doel) { $st.H = [Math]::Min($st.Doel, $st.H + $stap) }
            else { $st.H = [Math]::Max($st.Doel, $st.H - $stap) }
            Zet-WachtMaat $t; $t.Invalidate(); $druk = $true
        }
        if ($st.Doel -gt 0.5 -and $st.Gif) {
            $n = [int][Math]::Floor([Math]::Max(0.0, $bw.T - $st.Start) * $script:Wacht.Fps)
            Zet-WachtBeeldje $t $n
            $druk = $true
        }
    }
    return $druk
}
# Welk voorbeeld hoort bij een clip (naam + grootte + tijd: een nieuwe versie van de clip krijgt een nieuw voorbeeld).
function Wacht-GifPad($c) {
    $f = Get-Item -LiteralPath ([string]$c.Mp4) -ErrorAction SilentlyContinue
    if (-not $f) { return $null }
    $naam = ([IO.Path]::GetFileNameWithoutExtension($f.Name) -replace '[^\w\- ]', '_')
    if ($naam.Length -gt 60) { $naam = $naam.Substring(0, 60) }
    return (Join-Path $script:Wacht.Map ('{0} {1:x} {2:x}.gif' -f $naam, $f.Length, $f.LastWriteTimeUtc.Ticks))
}
function Laad-WachtGif($t, [string]$gif) {
    $st = $t.Tag
    try {
        # Via een kopie in het geheugen: dan blijft het bestand niet op slot.
        $ms = New-Object IO.MemoryStream(, [IO.File]::ReadAllBytes($gif))
        $img = [System.Drawing.Image]::FromStream($ms)
        $n = 1; try { $n = $img.GetFrameCount([System.Drawing.Imaging.FrameDimension]::Time) } catch { }
        if ($st.Gif) { try { $st.Gif.Dispose() } catch { } }
        if ($st.Beeld) { try { $st.Beeld.Dispose() } catch { } }
        $st.Gif = $img; $st.Strm = $ms; $st.Beeldjes = [Math]::Max(1, $n); $st.Beeldje = -1
        $st.Beeld = New-Object System.Drawing.Bitmap($img.Width, $img.Height)
        Zet-WachtBeeldje $t 0
        $st.Melding = ''
    } catch { $st.Melding = 'Geen voorbeeld'; $t.Invalidate() }
}
# Stilstaand beeld in de tegel (tot het bewegende voorbeeld klaar is).
function Laad-WachtStil($t, [string]$jpg) {
    $st = $t.Tag
    try {
        $ms = New-Object IO.MemoryStream(, [IO.File]::ReadAllBytes($jpg))
        $img = [System.Drawing.Image]::FromStream($ms)
        $bm = New-Object System.Drawing.Bitmap($img); $img.Dispose(); $ms.Dispose()
        if ($st.Beeld) { try { $st.Beeld.Dispose() } catch { } }
        $st.Beeld = $bm; $st.Melding = ''
    } catch { Schrijf-WachtFout ('Beeld laden lukte niet: ' + $jpg) }
    $t.Invalidate()
}
function Vraag-PostenZonderKeuren {
    if (-not $script:posterGeladen) { Meld ('Posten werkt nu niet: ' + $script:posterFout); return }
    if (-not (Vraag ("Clips gaan dan weer vanzelf online op je posttijden, zonder dat je ze eerst goedkeurt. Clips met label Zwak en clips die je afkeurt gaan niet vanzelf online.`r`n`r`nPosten zonder keuren aanzetten?"))) { return }
    Set-PostenZonderKeuren
    Ververs-Wachtrij -Nu
}
# Tegels vullen met de eerste zes clips van de wachtrij (hooguit elke 45 seconden opnieuw, of met -Nu).
function Ververs-Wachtrij([switch]$Nu) {
    $w = $script:Wacht
    if (-not $Nu -and ((Get-Date) - $w.Laatst).TotalSeconds -lt 45) { return }
    $w.Laatst = Get-Date
    $q = @()
    if ($script:posterGeladen) {
        $oud = $ErrorActionPreference; $ErrorActionPreference = 'Stop'
        try { $script:All = @(Get-AllClips); $script:Queue = @(Get-Queue $script:All); $q = @($script:Queue) }
        catch { $q = @(); Schrijf-WachtFout ('Wachtrij lezen lukte niet: ' + $_.Exception.Message) }
        finally { $ErrorActionPreference = $oud }
    }
    $ttBeste = @(); if ($script:posterGeladen) { try { $ttBeste = @(Get-TikTokBeste $script:All) } catch { Schrijf-WachtFout ('Beste clips voor TikTok: ' + $_.Exception.Message) } }
    $tiktok = $ttBeste.Count
    try { Toon-TikTok $ttBeste } catch { Schrijf-WachtFout ('Kaart TikTok: ' + $_.Exception.Message) }
    $lblWachtAantal.Text = [string]$q.Count
    $lblWachtKlein.Text = $(if ($q.Count) { $(if ($tiktok) { [string]$tiktok + ' nog naar TikTok' } else { 'klaar om te posten' }) } else { 'nog leeg' })
    $lblHeld.Text = $(if ($q.Count -eq 1) { '1 clip staat klaar.' } elseif ($q.Count) { [string]$q.Count + ' clips staan klaar.' } else { 'Nog geen clips klaar.' })
    # Niets in de wachtrij omdat alles op goedkeuring wacht: dat moet je meteen zien, anders lijkt Kliplab stil te staan.
    $kw = $(if ($script:posterGeladen -and -not $q.Count) { Get-KeurWacht $script:All } else { 0 })
    if ($kw) {
        $lblHeld.Text = 'Er wordt niets gepost.'; $lblWachtKlein.Text = [string]$kw + $(if ($kw -eq 1) { ' wacht' } else { ' wachten' }) + ' op jou'
        $lKeurWacht.Text = $(if ($kw -eq 1) { '1 clip wacht' } else { [string]$kw + ' clips wachten' }) + ' op je goedkeuring. Tot die tijd gaat er niets online.'
    }
    # Of alles wacht op nakijken of beluisteren (je privélijst, of een uitspraak die je eerst zelf moet horen).
    $nk = $(if ($script:posterGeladen -and -not $q.Count -and -not $kw) { (Get-NakijkTekst $script:All).Trim() } else { '' })
    if ($nk) { $lblHeld.Text = 'Er wordt niets gepost.'; $lblWachtKlein.Text = 'eerst nakijken'; $lKeurWacht.Text = $nk }
    # Er ligt wel iets klaar, maar er is al een dag niets gepost (bijvoorbeeld posten op pauze of de Windows-taak die niet
    # start): ook dat staat hier, met de reden. Hooguit elke 5 minuten nakijken, want de Windows-taak opvragen kost tijd.
    if ($script:posterGeladen -and ($Nu -or ((Get-Date) - $w.StilLaatst).TotalMinutes -ge 5)) {
        $w.StilLaatst = Get-Date
        try {
            Reload-State; $w.Stil24 = Get-Stilstand $script:All $q
            # Op pauze: dat hoor je meteen, niet pas na een dag.
            $pz = Get-PauzeTekst; if ($pz -and -not ($w.Stil24 -and $w.Stil24.Soort -eq 'pauze')) { $w.Stil24 = [pscustomobject]@{ Soort = 'pauze'; Tekst = $pz } }
        } catch { $w.Stil24 = $null; Schrijf-WachtFout ('Kijken of het posten stilstaat lukte niet: ' + $_.Exception.Message) }
    }
    # Wacht alles op je goedkeuring, dan is dat al gezegd. Alleen een pauze komt erbij: na het keuren gaat er dan nog niets online.
    $stil = $(if ($kw -and -not ($w.Stil24 -and $w.Stil24.Soort -eq 'pauze')) { $null } else { $w.Stil24 })
    if ($stil) { $lblHeld.Text = 'Er wordt niets gepost.'; $lKeurWacht.Text = $(if ($kw) { $lKeurWacht.Text + ' ' + $stil.Tekst } else { $stil.Tekst }) }
    $lKeurWacht.Visible = [bool]($kw -or $nk -or $stil); $rijKeurWacht.Visible = [bool]$kw
    # Minder dan zes in de wachtrij: aanvullen met je nieuwste andere clips (met een label waarom ze niet in de wachtrij staan),
    # zodat je hier altijd je clips ziet zolang er clips zijn.
    $tegels = New-Object System.Collections.Generic.List[object]
    $gezien = @{}
    foreach ($c in @($q | Select-Object -First 6)) { $tegels.Add(@{ Clip = $c; Label = '' }); $gezien[[string]$c.Mp4] = $true }
    if ($tegels.Count -lt 6) {
        foreach ($c in @($(if ($script:posterGeladen) { $script:All } else { @() }) | Where-Object { $_.Mp4 -and -not $gezien.ContainsKey([string]$_.Mp4) } | Sort-Object @{ Expression = { [datetime]$_.Toegevoegd }; Descending = $true })) {
            if ($tegels.Count -ge 6) { break }
            if (-not (Test-Path -LiteralPath ([string]$c.Mp4))) { continue }
            $l = $(if ($c.Gepost) { 'Gepost' } elseif ($c.Afgekeurd) { 'Afgekeurd' } elseif ($c.Nakijken) { 'Eerst nakijken' } elseif ($c.Test -eq 'loopt') { 'Wordt getest' } elseif ($c.Test -eq 'af') { 'Test: te weinig views' } elseif ($c.Zwak) { 'Te lage score' } elseif ($c.MuziekNodig) { 'Muziek nodig' } elseif ([string]$c.Probleem -match '^wacht op je goedkeuring|bij het keuren') { 'Te keuren' } elseif ([string]$c.Probleem -like 'zelfde moment als*') { 'Zelfde moment' } elseif ($c.Prive) { 'Wordt beluisterd' } elseif ($c.Probleem) { 'Mist iets' } else { 'Niet in wachtrij' })
            $tegels.Add(@{ Clip = $c; Label = $l }); $gezien[[string]$c.Mp4] = $true
        }
    }
    if ($tegels.Count -lt 6) {
        # Nog niets bij de Clip-poster (of hij laadt niet): dan de nieuwste clips uit de mappen zelf.
        $los = @()
        foreach ($m in @($aiMap, $socials)) { if ($m -and (Test-Path -LiteralPath $m)) { $los += @(Get-ChildItem -LiteralPath $m -File -Filter '*.mp4' -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notlike '*\_Originelen\*' }) } }
        foreach ($f in @($los | Sort-Object LastWriteTime -Descending)) {
            if ($tegels.Count -ge 6) { break }
            if ($gezien.ContainsKey($f.FullName)) { continue }
            $c = [pscustomobject]@{ Key = $f.FullName; Mp4 = $f.FullName; Title = $f.BaseName; Score = -1; Toegevoegd = $f.LastWriteTime }
            $tegels.Add(@{ Clip = $c; Label = 'Nieuw' }); $gezien[$f.FullName] = $true
        }
    }
    $lWachtKop.Text = $(if ($q.Count -ge 6 -or $tegels.Count -eq 0) { 'Volgende in de wachtrij' } elseif ($q.Count) { 'Volgende in de wachtrij en je nieuwste clips' } else { 'Je nieuwste clips' })
    Vul-WachtTegels $tegels.ToArray()
}
function Schrijf-WachtFout([string]$t) {
    try { Begrens-Log $script:foutLog; Add-Content -LiteralPath $script:foutLog -Value ((Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + '  ' + $t) -Encoding UTF8 } catch { }
}
function Vul-WachtTegels($clips) {
    $w = $script:Wacht
    $sleutel = (@($clips | ForEach-Object { [string]$_.Clip.Mp4 + '|' + [string]$_.Clip.Score + '|' + $_.Label }) -join ';')
    $lWachtLeeg.Visible = (@($clips).Count -eq 0)
    $lWachtHint.Visible = (@($clips).Count -gt 0)
    if ($sleutel -eq $w.Sleutel) { return }
    $w.Sleutel = $sleutel
    if (-not $w.Ffmpeg) { try { $w.Ffmpeg = Zoek-Ffmpeg } catch { } }
    $w.Banen.Clear()
    $i = 0
    foreach ($t in $w.Tegels) {
        $st = $t.Tag
        $e = $(if ($i -lt @($clips).Count) { @($clips)[$i] } else { $null }); $i++
        $c = $(if ($e) { $e.Clip } else { $null })
        $zelfde = $st.Clip -and $c -and ([string]$st.Clip.Mp4 -eq [string]$c.Mp4) -and $st.Gif
        $st.Clip = $c; $st.H = 0.0; $st.Doel = 0.0; $st.Label = $(if ($e) { [string]$e.Label } else { '' })
        $t.Visible = [bool]$c
        if (-not $c) { continue }
        if ($zelfde) { Zet-WachtMaat $t; $t.Invalidate(); continue }
        if ($st.Gif) { try { $st.Gif.Dispose() } catch { }; $st.Gif = $null }
        if ($st.Beeld) { try { $st.Beeld.Dispose() } catch { }; $st.Beeld = $null }
        $st.Melding = ''
        $gif = Wacht-GifPad $c
        $jpg = $(if ($gif) { [IO.Path]::ChangeExtension($gif, '.jpg') } else { $null })
        if ($gif -and (Test-Path -LiteralPath $gif)) { Laad-WachtGif $t $gif }
        elseif (-not $gif) { $st.Melding = 'Clip niet gevonden' }
        elseif ($w.Mislukt.ContainsKey($gif)) { $st.Melding = 'Geen voorbeeld' }
        elseif (-not $w.Ffmpeg) { $st.Melding = 'Geen voorbeeld (ffmpeg ontbreekt)' }
        else {
            # Eerst snel een stilstaand beeld (een fractie van een seconde), daarna het bewegende voorbeeld.
            if (Test-Path -LiteralPath $jpg) { Laad-WachtStil $t $jpg }
            else { $st.Melding = 'Beeld laden...'; $w.Banen.Insert([Math]::Min($w.Stil, $w.Banen.Count), @{ Tegel = $t; Mp4 = [string]$c.Mp4; Gif = $jpg; Key = [string]$c.Mp4; Stil = $true }); $w.Stil++ }
            $w.Banen.Add(@{ Tegel = $t; Mp4 = [string]$c.Mp4; Gif = $gif; Key = [string]$c.Mp4; Stil = $false })
        }
        Zet-WachtMaat $t; $t.Invalidate()
    }
    $w.Stil = 0
    if ($w.Banen.Count -and -not $script:wachtTimer.Enabled) { $script:wachtTimer.Start(); try { Wacht-Pomp } catch { } }
}
# Maakt de voorbeelden een voor een (ffmpeg op de achtergrond, onzichtbaar); het venster blijft gewoon werken.
function Wacht-Pomp {
    $w = $script:Wacht
    if ($w.Bezig) {
        $b = $w.Bezig
        if (-not $b.Proces.HasExited) {
            if (((Get-Date) - $b.Begin).TotalSeconds -lt 60) { return }
            try { $b.Proces.Kill() } catch { }
        }
        $w.Bezig = $null
        $tijdelijk = $b.Tijdelijk   # .bezig.jpg (stilstaand beeld) of .bezig.gif (voorbeeld)
        $goed = $false
        $code = $null; try { $code = $b.Proces.ExitCode } catch { }
        try { $goed = ($code -eq 0) -and (Test-Path -LiteralPath $tijdelijk) -and ((Get-Item -LiteralPath $tijdelijk).Length -gt 500) } catch { }
        $st = $b.Tegel.Tag
        $hier = $st.Clip -and [string]$st.Clip.Mp4 -eq $b.Key
        if ($goed) {
            Move-Item -LiteralPath $tijdelijk -Destination $b.Gif -Force
            if ($hier) { if ($b.Stil) { if (-not $st.Gif) { Laad-WachtStil $b.Tegel $b.Gif } } else { Laad-WachtGif $b.Tegel $b.Gif } }
        } else {
            Remove-Item -LiteralPath $tijdelijk -Force -ErrorAction SilentlyContinue
            $w.Mislukt[$b.Gif] = $true
            Schrijf-WachtFout ('Voorbeeld maken lukte niet (ffmpeg code ' + [string]$code + '): ' + $b.Mp4)
            if ($hier -and -not $st.Beeld) { $st.Melding = 'Geen voorbeeld'; $b.Tegel.Invalidate() }
        }
    }
    if ($w.Banen.Count -eq 0) { $script:wachtTimer.Stop(); Ruim-Voorbeelden; return }
    $b = $w.Banen[0]; $w.Banen.RemoveAt(0)
    New-Item -ItemType Directory -Force -Path $w.Map | Out-Null
    if (-not (Test-Path -LiteralPath $b.Mp4)) { $w.Mislukt[$b.Gif] = $true; Schrijf-WachtFout ('Clip voor voorbeeld niet gevonden: ' + $b.Mp4); return }
    if ($b.Stil) {
        # Stilstaand beeld: 1 beeldje na een seconde (bij een heel korte clip het eerste), 2x zo scherp als de tegel.
        $tijdelijk = $b.Gif + '.bezig.jpg'
        $arg = '-hide_banner -loglevel error -y -ss 1 -i "{0}" -frames:v 1 -an -vf "scale={1}:-2:flags=lanczos" -q:v 3 "{2}"' -f $b.Mp4, ([int]$w.Breed * 2), $tijdelijk
    } else {
        $tijdelijk = $b.Gif + '.bezig.gif'
        # 5 seconden vanaf 1 seconde in de clip, 10 beeldjes per seconde, met een eigen kleurenpalet.
        $vf = 'fps={0},scale={1}:-2:flags=lanczos,split[a][b];[a]palettegen=max_colors=160:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4' -f [int]$w.Fps, [int]$w.Breed
        $arg = '-hide_banner -loglevel error -y -ss 1 -t 5 -i "{0}" -an -vf "{1}" -loop 0 "{2}"' -f $b.Mp4, $vf, $tijdelijk
    }
    $b.Tijdelijk = $tijdelijk
    try {
        $b.Proces = Start-Process -FilePath $w.Ffmpeg -ArgumentList $arg -WindowStyle Hidden -PassThru -ErrorAction Stop
        $null = $b.Proces.Handle   # anders geeft ExitCode later soms niets terug
        try { $b.Proces.PriorityClass = 'BelowNormal' } catch { }
        $b.Begin = Get-Date; $w.Bezig = $b
    } catch { $w.Mislukt[$b.Gif] = $true }
}
# Oude voorbeelden opruimen: alleen die van de huidige wachtrij blijven (plus de 30 nieuwste).
function Ruim-Voorbeelden {
    try {
        $houden = @{}
        foreach ($t in $script:Wacht.Tegels) { if ($t.Tag.Clip) { $p = Wacht-GifPad $t.Tag.Clip; if ($p) { $houden[$p] = $true } } }
        $alle = @(Get-ChildItem -LiteralPath $script:Wacht.Map -File -Filter '*.gif' -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending)
        $n = 0
        foreach ($f in $alle) { $n++; if ($n -le 30) { $houden[$f.FullName] = $true } elseif (-not $houden.ContainsKey($f.FullName)) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue } }
        # Het stilstaande beeld gaat samen met zijn voorbeeld weg. Halve bestanden (.bezig) ook: er loopt nu niets meer.
        foreach ($f in @(Get-ChildItem -LiteralPath $script:Wacht.Map -File -Filter '*.jpg' -ErrorAction SilentlyContinue)) {
            if ($f.Name -like '*.bezig.*' -or -not $houden.ContainsKey([IO.Path]::ChangeExtension($f.FullName, '.gif'))) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue }
        }
    } catch { }
}
function Ververs-Samenvoegen {
    $los = @(Kliplab-TeVerplaatsen $Inst $kliplabMap | Where-Object { $_.Bestaat })
    $lSamen.Visible = ($los.Count -gt 0); $rijSamen.Visible = ($los.Count -gt 0)
    # Zonder losse mappen geen kaart Mappen: dan krijgt de status de hele breedte.
    # (Niet naar .Visible kijken: dat is onwaar zolang de pagina zelf niet in beeld is.)
    if ($script:mappenKaartAan -ne ($los.Count -gt 0)) {
        $script:mappenKaartAan = ($los.Count -gt 0)
        $raster.SetColumnSpan($kStatus, $(if ($script:mappenKaartAan) { 2 } else { 4 })); $kMappen.Visible = $script:mappenKaartAan
    }
    if ($los.Count -gt 0) { $lSamen.Text = ([string]$los.Count + ' map(pen) staan nog los op je pc. Zet alles bij elkaar in ' + $kliplabMap + '. Je OBS-opnames blijven waar ze zijn.') }
}
# Verplaatst AI-clips, F9-clips, werkbestanden en de clipsmap (Socials) naar Video's\Kliplab. Niets wordt verwijderd.
function Invoke-MappenSamenvoegen {
    $lijst = @(Kliplab-TeVerplaatsen $Inst $kliplabMap | Where-Object { $_.Bestaat })
    if ($lijst.Count -eq 0) { Meld ('Alles staat al in ' + $kliplabMap + '.'); return }
    $regels = @($lijst | ForEach-Object { '-  ' + $_.Van + "`r`n     wordt  " + $_.Naar })
    if (-not (Vraag ("Deze mappen gaan naar " + $kliplabMap + ":`r`n`r`n" + ($regels -join "`r`n") + "`r`n`r`nEr wordt niets verwijderd en je OBS-opnames blijven waar ze zijn. Kliplab stopt even de clip-hulp en start daarna opnieuw.`r`nSluit eerst clips die open staan in een speler of in Verkenner.`r`n`r`nNu verplaatsen?"))) { return }
    if ($script:posterGeladen -and -not (Enter-UploadLock)) { Meld 'Er wordt nu een clip gepost. Probeer het over een paar minuten opnieuw.'; return }
    $hulpDraaide = Clip-Hulp-Draait
    if ($hulpDraaide) { Stop-ClipHulp; Start-Sleep -Seconds 2 }
    $oudSocials = [string]$Inst.SocialsMap
    $form.Cursor = 'WaitCursor'
    try { $res = @(Verplaats-NaarKliplabmap $Inst $kliplabMap) }
    finally { $form.Cursor = 'Default'; if ($script:posterGeladen) { Exit-UploadLock } }
    if (@($res | Where-Object { $_.Sleutel -eq 'SocialsMap' -and $_.Gelukt }).Count -gt 0) {
        try { [void](Zet-PosterClipsmap $oudSocials ([string]$Inst.SocialsMap)) } catch { }
        # De clips stonden op het bureaublad: zet daar een snelkoppeling naar de nieuwe Kliplab-map.
        if ($oudSocials -like ([Environment]::GetFolderPath('Desktop') + '*')) {
            try {
                $s = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Kliplab-map.lnk'))
                $s.TargetPath = $kliplabMap; $s.Description = 'Al je Kliplab-clips'; $s.Save()
            } catch { }
        }
    }
    try { Bewaar-Instellingen $Inst } catch { Meld ('Opslaan lukte niet: ' + $_.Exception.Message); return }
    $r = @($res | ForEach-Object { if ($_.Gelukt) { $VINK + '  ' + (Split-Path -Leaf $_.Naar) } else { '!  ' + $_.Fout } })
    Meld (($r -join "`r`n") + "`r`n`r`nKliplab start opnieuw met de nieuwe mappen.")
    if ($hulpDraaide) { $script:hulpHerstart = $true }
    $script:herstart = $true
    $form.Close()
}

# De map waar de Kliplab-mappen samen in staan (normaal Video's\Kliplab). Staan ze verspreid, dan de clipsmap.
function Kliplab-Hoofdmap {
    $ouders = @(@($aiMap, $f9Map, $socials, $root) | Where-Object { $_ } | ForEach-Object { Split-Path -Parent $_ } | Select-Object -Unique)
    if ($ouders.Count -eq 1 -and (Test-Path -LiteralPath $ouders[0])) { return $ouders[0] }
    return $socials
}

function Laatste-Stream {
    $g = Get-ChildItem -LiteralPath $geluid -File -Filter '*.m4a' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike '*.bezig.m4a' } | Sort-Object Name | Select-Object -Last 1
    return $g
}
$script:clipTelling = @{}   # stream -> aantal clips (alleen als de stream klaar is met knippen: dan verandert het niet meer)
function Ververs-Start {
    $draait = Clip-Hulp-Draait -Snel
    Zet-HulpKnop $draait
    $script:hulpAan = [bool]$draait; $zijStatus.Invalidate()
    if ($draait) {
        $lblHulp.Text = [string][char]0x25CF + '  Clip-hulp staat aan'; $lblHulp.ForeColor = $cAccent
        $zijPunt.ForeColor = $cAccent; $zijTekst.Text = 'Draait op deze pc'
    } else {
        $lblHulp.Text = [string][char]0x25CF + '  Clip-hulp staat uit'; $lblHulp.ForeColor = $cRood
        $zijPunt.ForeColor = $cRood; $zijTekst.Text = 'Staat uit'
    }
    $status = Status-Tekst
    $lblStatus.Text = $status
    $lblStatus.ForeColor = $(if (@($script:StoringRegels).Count) { Kleur '#F5B942' } else { $cTekst })
    # De status staat onderaan (pas na scrollen in beeld): daarom ook bovenaan zeggen dat er iets is.
    if (@($script:StoringRegels).Count) { $lblHulp.Text += '. Let op, zie onderaan'; $lblHulp.ForeColor = (Kleur '#F5B942') }
    if ($draait) { $zijTekst.Text = ($status -split "`r`n")[0] }

    $ls = Laatste-Stream
    if ($ls) {
        $n = $ls.BaseName
        $d = [datetime]::MinValue
        if ([datetime]::TryParseExact($n, 'yyyy-MM-dd HH-mm-ss', [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$d)) {
            $lblStreamNaam.Text = 'Laatste stream: ' + $d.ToString('dddd d MMMM, HH:mm', [System.Globalization.CultureInfo]::GetCultureInfo('nl-NL'))
        } else { $lblStreamNaam.Text = 'Laatste stream: ' + $n }
        $gekozen = (Test-Path -LiteralPath (Join-Path $knippen ($n + '.txt'))) -or (Test-Path -LiteralPath (Join-Path $knippen ($n + '.gedaan.txt')))
        $geknipt = Test-Path -LiteralPath (Join-Path $knippen ($n + '.gedaan.txt'))
        if ($geknipt -and $script:clipTelling.ContainsKey($n)) { $aantal = $script:clipTelling[$n] }
        else {
            $aantal = @(Get-ChildItem -LiteralPath $aiMap -File -Recurse -Filter ('* ' + $n + ' moment *.mp4') -ErrorAction SilentlyContinue).Count
            if ($geknipt) { $script:clipTelling[$n] = $aantal }
        }
        $r = @()
        $r += ($VINK + ' Opgenomen')
        $r += ($VINK + ' Gelezen')
        $r += ($(if ($gekozen) { $VINK } else { '-' }) + ' Momenten gekozen')
        $r += ($(if ($geknipt) { $VINK } else { '-' }) + ' Geknipt' + $(if ($aantal -gt 0) { ' (' + $aantal + ' clips)' } else { '' }))
        $lblStappen.Text = ($r -join '    ')
    } else {
        $lblStreamNaam.Text = 'Nog geen stream verwerkt'; $lblStappen.Text = ''
    }

    $totaal = (Get-ChildItem -LiteralPath $videos -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match $opnamePatroon } | Measure-Object Length -Sum).Sum
    $vrij = Vrij-GB
    $lblOpslagGroot.Text = $(if ($vrij -ne $null) { [string]$vrij + ' GB' } else { '-' })
    $lblOpslagKlein.Text = 'op de schijf, ' + [string][math]::Round($totaal / 1GB) + ' GB aan hele opnames'
    try { $chkOpstart.Checked = (Test-Path -LiteralPath $opstartLnk) } catch { }
    try { Ververs-Samenvoegen } catch { }
    Ververs-Live
    try { Ververs-Wachtrij -Nu:([bool]$script:wachtNu); $script:wachtNu = $false } catch { Schrijf-WachtFout ('Wachtrij op Overzicht: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
}

# ===== Live-check (kaart op Overzicht) =====
function Ververs-Live {
    $t = @()
    $obs = [bool](Get-Process -Name obs64 -ErrorAction SilentlyContinue)
    $lblLiveGroot.Text = $(if ($obs) { 'OBS aan' } else { 'OBS uit' })
    $lblLiveGroot.ForeColor = $(if ($obs) { $script:Thema.A1 } else { $cTekst })
    $cfg = Lees-Json (Join-Path $checkApp 'config.json')
    $obsReden = ''
    try { $obsReden = Obs-KoppelReden (Lees-ObsWebsocket) $cfg (Lees-LivecheckWachtwoord $cfg) } catch { }
    $knopObs.Visible = [bool]$obsReden
    if ($obsReden) { $t += $obsReden }
    elseif (-not $obs) { $t += 'In de Live-check zit een knop Open OBS.' }
    try {
        $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        $build = '{0}.{1}' -f $cv.CurrentBuild, $cv.UBR
        if ($cfg -and $cfg.LastOkBuild -and [string]$cfg.LastOkBuild -ne $build) { $t += 'Windows is bijgewerkt sinds je laatste goede check. Check extra goed.' }
        elseif ($cfg -and $cfg.LastOkBuild) { $t += 'Windows is niet veranderd sinds je laatste goede check.' }
    } catch { }
    if (-not (Zoek-Tool 'StreamCheck.ps1')) { $t += 'StreamCheck.ps1 niet gevonden. Installeer Kliplab opnieuw.' }
    $lblLive.Text = ($t -join "`r`n")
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
function Opnieuw-Aantal { return @(Get-ChildItem -LiteralPath $opnieuwMap -File -Filter '*.txt' -ErrorAction SilentlyContinue | Where-Object { Is-Clipnaam $_.Name }).Count }
# $pro: met de Pro-bewerking (regel "pro" in het briefje, zie maak-staand.ps1).
function Zet-Opnieuw($clips, [bool]$pro = $false) {
    New-Item -ItemType Directory -Force -Path $opnieuwMap | Out-Null
    $n = 0
    foreach ($c in @($clips)) {
        $base = Get-OriginalName $c.Key
        if (-not (Is-Clipnaam $base)) { continue }
        $regels = @(Get-Date -Format 'yyyy-MM-dd HH:mm'); if ($pro) { $regels = @('pro') + $regels }
        Set-Content -LiteralPath (Join-Path $opnieuwMap ($base + '.txt')) -Value $regels -Encoding ASCII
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
    Meld ('{0} clips worden opnieuw gemaakt. Bij Clips zie je de nieuwe viraal-score verschijnen zodra een clip klaar is.' -f $n)
}
# Game kiezen voor een clip zonder game ("game onbekend"): voor de hele stream (alle clips zonder game, ook
# clips die nog gemaakt worden) of alleen voor deze clip. Staat er al een verkeerde game bij, dan vervangt dit hem.
# Zie game-herkenning.ps1.
function Toon-GameMenu {
    $c = Get-Selected
    if (-not $c) { return }
    if ($c.Gepost) { Meld 'Deze clip staat al op YouTube.'; return }
    $games = @(@($script:Cfg.Games) | Where-Object { $_ -and [string]$_.Naam })
    $m = Nieuw-Menu
    foreach ($g in $games) {
        $i = Menu-Item $m ([string]$g.Naam) { param($s, $e) Poster-Doe { Zet-GameKeuze ([string]$s.Tag) } }
        $i.Tag = [string]$g.Naam
    }
    if ($games.Count) { Menu-Item $m '-' $null }
    # Een game die je nog niet hebt ingesteld: wat er op Twitch stond, of zelf typen.
    $tw = ''
    try { $tw = Kliplab-TwitchOnbekend $hulp @(Clip-Basisnaam $c) @(GameHerkenning-GamesUit $games) } catch { }
    if ($tw) {
        $i = Menu-Item $m ($tw + ' toevoegen') { param($s, $e) Poster-Doe { Voeg-GameToe ([string]$s.Tag) } }
        $i.Tag = $tw
    }
    [void](Menu-Item $m 'Andere game...' { Poster-Doe { Voeg-GameToe ([Microsoft.VisualBasic.Interaction]::InputBox('Hoe heet de game? Kliplab onthoudt hem en zet de hashtag bij je clips.', 'Andere game', '')) } })
    $m.Show([System.Windows.Forms.Cursor]::Position)
}
function Clip-Basisnaam($c) { return ([IO.Path]::GetFileNameWithoutExtension($c.Mp4) -replace '\s*-\s*staand$', '') }
# Nieuwe game in de lijst van Posttijden en regels zetten (als hij er nog niet in staat) en meteen kiezen.
function Voeg-GameToe([string]$naam) {
    if (-not $naam.Trim()) { return }
    $nieuw = GameHerkenning-NieuweGame $naam
    if (-not $nieuw) { Meld 'Typ de naam van de game met gewone letters, bijvoorbeeld Minecraft.'; return }
    Reload-Cfg
    $bestaat = GameHerkenning-TwitchNaarGame $nieuw.Naam @(GameHerkenning-GamesUit $script:Cfg.Games)
    if (-not $bestaat) {
        $script:Cfg.Games = @(@($script:Cfg.Games | Where-Object { $_ }) + $nieuw)
        Save-Cfg; $bestaat = $nieuw.Naam
    }
    Zet-GameKeuze $bestaat
}
function Zet-GameKeuze([string]$game) {
    $c = Get-Selected
    if (-not $c) { return }
    $naam = Clip-Basisnaam $c
    $stream = GameHerkenning-Stream $naam
    $statusPad = $script:StatusFile
    $n = 0; $hele = $false
    if ($stream -and (Vraag ('Speelde je ' + $game + ' in de hele stream van ' + $stream + '?' + "`r`n`r`n" + 'Ja = deze clip en alle clips van die stream zonder game of waar Kliplab de game zelf invulde (ook clips die nog gemaakt worden).' + "`r`n" + 'Nee = alleen deze clip.'))) {
        $hele = $true
        $n = Kliplab-ZetGame -Socials $SocialsDir -Hulp $hulp -Games $script:Cfg.Games -Game $game -Stream $stream -Clip $naam -StatusPad $statusPad
    } else {
        $n = Kliplab-ZetGame -Socials $SocialsDir -Hulp $hulp -Games $script:Cfg.Games -Game $game -Clip $naam -StatusPad $statusPad
    }
    Set-Status ([string]$n + ' clip(s) hebben nu de game ' + $game + '.')
    # De naam van de verkeerde game kan ook in de video staan (hooktekst): dat verandert alleen door hem opnieuw te maken.
    $mis = @(Kliplab-VerkeerdeHook -Socials $SocialsDir -Games @(GameHerkenning-GamesUit $script:Cfg.Games) -Stream $(if ($hele) { $stream } else { '' }) -Clip $naam -StatusPad $statusPad)
    if ($n -and $mis.Count -and (Vraag ('In ' + $mis.Count + ' clip(s) staat nog een andere game in de hooktekst of de titel. Zal Kliplab die opnieuw maken?' + "`r`n`r`n" +
            'De oude versie gaat naar "_Oude versies" zodra de nieuwe klaar is.'))) {
        [void](Kliplab-VraagOpnieuw $hulp $mis)
        if (-not (Clip-Hulp-Draait)) { Start-ClipHulp }
        Set-Status ([string]$n + ' clip(s) hebben nu de game ' + $game + '. ' + $mis.Count + ' worden opnieuw gemaakt.')
    }
    Refresh-List
}
function Invoke-OpnieuwKnop($c = $null) {
    if (-not $c) { $c = Get-Selected }
    if (-not $c) { return }
    if ($c.Gepost) { Meld 'Deze clip staat al op YouTube. Opnieuw maken heeft dan geen zin meer.'; return }
    $base = Get-OriginalName $c.Key
    if (-not (Is-Clipnaam $base) -or -not (Find-Origineel $base (Opnieuw-Bronnen))) {
        Meld 'Het origineel van deze clip staat niet meer in de map met AI-clips, F9-clips of opnames. Opnieuw maken kan dan niet.'; return
    }
    $vraag = '"' + [string]$c.Title + '" opnieuw maken met de instellingen van nu (sterke start, hooktekst, ondertitels)?' + "`r`n`r`n" +
        'De oude versie gaat naar "_Oude versies" zodra de nieuwe klaar is (meestal binnen een paar minuten).'
    if (-not (Vraag $vraag)) { return }
    [void](Zet-Opnieuw @($c))
    Set-Status 'Wordt opnieuw gemaakt. De nieuwe versie verschijnt vanzelf in de lijst.'
    Refresh-List
}

# Pro-bewerking: de gekozen clip opnieuw maken zoals een professionele clipper hem zou bewerken.
$script:ProUitleg = 'bij een reactie zoomt je webcam glijdend in, bij een echte clou in het spel een freeze of vloeiende slow motion, een zoom-wissel bij elke knip en een korte zoom op de belangrijkste woorden, ' +
    'een plop als die woorden in beeld springen, de hooktekst blijft klein in beeld staan en een voortgangsbalk loopt mee. ' +
    'Ook alles van Viraal staat dan aan (sterke start, hooktekst, ondertitels, zoom, dode stukken eruit, clipstijl).'
function Invoke-ProKnop($c = $null) {
    if (-not $c) { $c = Get-Selected }
    if (-not $c) { return }
    if ($c.Gepost) { Meld 'Deze clip staat al op YouTube. Opnieuw bewerken heeft dan geen zin meer.'; return }
    $base = Get-OriginalName $c.Key
    if (-not (Is-Clipnaam $base) -or -not (Find-Origineel $base (Opnieuw-Bronnen))) {
        Meld 'Het origineel van deze clip staat niet meer in de map met AI-clips, F9-clips of opnames. Pro-bewerking kan dan niet.'; return
    }
    $vraag = '"' + [string]$c.Title + '" opnieuw maken met de Pro-bewerking?' + "`r`n`r`n" + 'Dat is: ' + $script:ProUitleg + "`r`n`r`n" +
        'Dat gebeurt op de achtergrond (ongeveer 1 minuut). De oude versie gaat naar "_Oude versies" zodra de nieuwe klaar is.'
    if (-not (Vraag $vraag)) { return }
    [void](Zet-Opnieuw @($c) $true)
    Set-Status 'Pro-bewerking gestart. De nieuwe versie verschijnt vanzelf in de lijst.'
    Refresh-List
}
# Wat de gekozen clip met de Pro-bewerking te maken heeft (voor de regel onder de knoppen), of leeg.
function Pro-Stand($c) {
    try {
        $base = Get-OriginalName $c.Key
        $briefje = Join-Path $opnieuwMap ($base + '.txt')
        if ((Test-Path -LiteralPath $briefje) -and ([IO.File]::ReadAllText($briefje) -match '(?m)^\s*pro\s*$')) { return 'Pro-bewerking: wordt nu gemaakt' }
        $info = Load-Json (Join-Path $SocialsDir ($base + ' - info.json')) $null
        if ($info -and $info.PSObject.Properties.Name -contains 'pro' -and $info.pro -eq $true) { return 'Pro-bewerking: ja' }
    } catch { }
    return ''
}
# Alle clips die nog in de wachtrij staan (niet gepost, origineel nog aanwezig) met de Pro-bewerking.
function Invoke-ProAlles {
    if (-not $script:posterGeladen) { Meld ('Posten werkt nu niet: ' + $script:posterFout); return }
    # (Clips die de Pro-bewerking al hebben, slaat hij over.)
    $k = @(Get-OpnieuwKandidaten (Opnieuw-Bronnen) -OokNieuwe | Where-Object {
        $info = Load-Json (Join-Path $SocialsDir ((Get-OriginalName $_.Key) + ' - info.json')) $null
        -not ($info -and $info.PSObject.Properties.Name -contains 'pro' -and $info.pro -eq $true) })
    if (-not $k.Count) { Meld 'Er staan geen clips in de wachtrij die nog een Pro-bewerking kunnen krijgen (al gepost, al pro, of het origineel is weg).'; return }
    $vraag = ('{0} clips in de wachtrij opnieuw maken met de Pro-bewerking?' -f $k.Count) + "`r`n`r`n" + 'Dat is: ' + $script:ProUitleg + "`r`n`r`n" +
        'Dat gebeurt op de achtergrond (ongeveer 1 minuut per clip, niet tijdens het streamen). Een clip wordt pas gewisseld als de nieuwe versie klaar is; de oude gaat naar "_Oude versies".'
    if (-not (Vraag $vraag)) { return }
    $n = Zet-Opnieuw $k $true
    Meld ('{0} clips krijgen de Pro-bewerking.' -f $n)
}

# ---------- clips keuren op de pc (dezelfde keuzes als op de telefoon, zie telefoon.ps1)
function Keur-Naam($c) { return ((Split-Path ([string]$c.Mp4) -Leaf) -replace '\s*-\s*staand\.mp4$', '') }
function Keuren-Aan { try { return [bool](Telefoon-Lees $script:TelefoonMap).Aan } catch { return $false } }
# Nog niet goed- of afgekeurd (ook als posten gewoon doorgaat). $script:KeurT: telefoon.json, 1 keer gelezen per Refresh-List.
function Is-TeKeuren($c, $t = $null) {
    if ($c.Gepost -or $c.Bron -ne 'Socials') { return $false }
    if (-not $t) { $t = $script:KeurT }
    if (-not $t) { try { $t = Telefoon-Lees $script:TelefoonMap } catch { return $false } }
    # Eerst zelf nakijken (privélijst of een uitspraak): altijd bij Te keuren, ook als keuren op de telefoon uit staat.
    if ($c.Nakijken) { $pn = $t.Clips.PSObject.Properties[(Keur-Naam $c)]; return -not ($pn -and [string]$pn.Value.Status -eq 'afgekeurd') }
    if (-not $t.Aan -or -not [string]$t.Map) { return $false }
    try { if ([IO.Path]::GetFullPath([string]$t.Map).TrimEnd('\', '/') -ne [IO.Path]::GetFullPath([string]$SocialsDir).TrimEnd('\', '/')) { return $false } } catch { return $false }
    $p = $t.Clips.PSObject.Properties[(Keur-Naam $c)]
    $st = $(if ($p) { [string]$p.Value.Status } else { 'nieuw' })
    return ($st -ne 'goed' -and $st -ne 'afgekeurd')
}
# Knoppen Goedkeuren, Afkeuren en Aanpassen bij de gekozen clip, en de keurstand in de regel eronder.
function Toon-Keuren($c) {
    $toon = [bool]($c -and -not $c.Gepost -and $c.Bron -eq 'Socials' -and ((Keuren-Aan) -or $c.Nakijken -or $c.Afgekeurd))
    $script:KeurStand = ''
    if ($toon) {
        $t = Telefoon-Lees $script:TelefoonMap
        $script:KeurStand = Telefoon-StandTekst $t (Keur-Naam $c)
        $st = [string]$(if ($t.Clips.PSObject.Properties[(Keur-Naam $c)]) { $t.Clips.PSObject.Properties[(Keur-Naam $c)].Value.Status } else { 'nieuw' })
        $knopGoed.Enabled = ($st -ne 'goed' -or [bool]$c.Nakijken); $knopAf.Enabled = ($st -ne 'afgekeurd')
        $miTerug.Enabled = ($st -eq 'goed' -or $st -eq 'afgekeurd')
    }
        $script:KeurAan = $toon
    # Het opmerkingveld hoort bij een clip: een andere clip gekozen, dan is het weer leeg.
    $on = $(if ($toon) { Keur-Naam $c } else { '' })
    if ($on -ne $script:OpmVan) { $script:OpmVan = $on; $tbOpm.Text = '' }
    $lOpm.Visible = $toon; $tbOpm.Visible = $toon
    foreach ($k in @($knopGoed, $knopAf)) { $k.Visible = $toon }
    foreach ($mi in @($miHook, $miRustig, $miTerug)) { $mi.Available = $toon }
}
function Invoke-Keuren([string]$keuze) {
    $c = Get-Selected
    if (-not $c) { return }
    if ($c.Gepost) { Meld 'Deze clip staat al op YouTube.'; return }
    if ($c.Bron -ne 'Socials') { Meld 'Alleen clips uit je clipsmap worden gekeurd.'; return }
    $naam = Keur-Naam $c
    if ('hook', 'rustig', 'opnieuw' -contains $keuze) {
        $base = Get-OriginalName $c.Key
        if (-not (Is-Clipnaam $base) -or -not (Find-Origineel $base (Opnieuw-Bronnen))) {
            Meld 'Het origineel van deze clip staat niet meer in de map met AI-clips, F9-clips of opnames. Een nieuwe versie maken kan dan niet.'; return
        }
    }
    $opm = $(if ($tbOpm.Visible) { $tbOpm.Text.Trim() } else { '' })
    $st = Telefoon-PcKeuze $script:TelefoonMap $SocialsDir $hulp $naam $keuze $opm
    $tbOpm.Text = ''
    # Wat begreep Kliplab van je opmerking? Dat staat meteen onder de knoppen.
    $uitleg = ''; if ($opm -and $keuze -ne 'terug') { try { $uitleg = [string](Telefoon-Lees $script:TelefoonMap).Clips.PSObject.Properties[$naam].Value.Uitleg } catch { } }
    if ($st -eq 'bezig' -and -not (Clip-Hulp-Draait)) { Start-ClipHulp }
    $tekst = @{
        goed = 'Goedgekeurd: deze clip mag nu gepost worden.'
        afkeuren = 'Afgekeurd: deze clip gaat niet vanzelf online. Terugdraaien kan bij Aanpassen > Toch weer keuren.'
        hook = 'Andere hook: de nieuwe versie staat binnen een paar minuten weer bij Te keuren.'
        rustig = 'Effecten minder: de nieuwe versie staat binnen een paar minuten weer bij Te keuren.'
        opnieuw = 'Opnieuw maken: de nieuwe versie (andere stijl en hook) staat binnen een paar minuten weer bij Te keuren.'
        terug = 'Deze clip staat weer bij Te keuren.'
    }[$keuze]
    if ($uitleg) { $tekst += "`r`n" + $uitleg }
    if ($keuze -eq 'opnieuw' -and $st -ne 'bezig') { $tekst = $uitleg }   # je lijkt tevreden: er komt geen nieuwe versie
    Refresh-List
    Set-Status $tekst
    $script:Wacht.Laatst = [datetime]::MinValue   # Overzicht: de tegels bij de volgende keer opnieuw lezen
}

$pPost = Nieuwe-Pagina 'Posten'
$rPost = New-Object System.Windows.Forms.TableLayoutPanel
$rPost.Dock = 'Fill'; $rPost.ColumnCount = 2; $rPost.RowCount = 3; $rPost.BackColor = $cAchter
[void]$rPost.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 62)))
[void]$rPost.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 38)))
[void]$rPost.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('AutoSize')))
[void]$rPost.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100)))
[void]$rPost.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Absolute', 140)))
Dubbel $rPost
Aurora-Vlak $rPost
$pPost.Controls.Add($rPost)
$script:titelPost = Kopregel $pPost 'Al je clips: bekijken, keuren en posten' 'Clips'
$rPost.BringToFront()

# --- knoppenbalk
$rijPost = New-Object System.Windows.Forms.FlowLayoutPanel
$rijPost.Dock = 'Fill'; $rijPost.BackColor = $cAchter; $rijPost.Padding = '8,8,8,0'
$rijPost.AutoSize = $true; $rijPost.AutoSizeMode = 'GrowAndShrink'; $rijPost.Margin = '0,0,0,0'
Aurora-Vlak $rijPost
# Kanaal kiezen: Kliplab kan voor meerdere kanalen posten. Elk kanaal heeft eigen koppelingen (YouTube,
# Instagram, TikTok), een eigen map met clips, een eigen wachtrij en eigen posttijden.
$script:cmbKanaal = Nieuwe-Keuze
$cmbKanaal.Width = 240; $cmbKanaal.Font = $fBasis; $cmbKanaal.Margin = '0,8,8,8'
$script:kanaalSlugs = @(); $script:kanaalVullen = $false
function Vul-Kanalen {
    if (-not $script:posterGeladen) { $cmbKanaal.Visible = $false; try { $lnkSoort.Visible = $false } catch { }; return }
    $script:kanaalVullen = $true
    $cmbKanaal.BeginUpdate()
    try {
        $lijst = @(Get-Kanalen)
        $cmbKanaal.Items.Clear()
        $script:kanaalSlugs = @($lijst | ForEach-Object { [string]$_.Slug })
        foreach ($k in $lijst) { [void]$cmbKanaal.Items.Add('Kanaal: ' + [string]$k.Naam) }
        [void]$cmbKanaal.Items.Add('+ Kanaal toevoegen...')
        # Voor elk kanaal een stip in zijn eigen kleur.
        try {
            $st = New-Object 'System.Collections.Generic.List[System.Drawing.Color]'
            foreach ($k in $lijst) { $st.Add((Kleur ([string]$k.Profiel.A1))) }
            $st.Add([System.Drawing.Color]::Transparent)
            $cmbKanaal.Stippen = $st
        } catch { }
        $cmbKanaal.SelectedIndex = [math]::Max(0, [array]::IndexOf($script:kanaalSlugs, [string]$script:KanaalSlug))
    } catch { } finally { $cmbKanaal.EndUpdate(); $script:kanaalVullen = $false }
    Ververs-Soort
}
# Wat er op dit kanaal gepost wordt, naast de kanaalkeuze. Klik op "wijzigen" om het aan te passen.
function Ververs-Soort {
    if (-not $script:posterGeladen) { $lnkSoort.Visible = $false; return }
    try {
        $p = Get-KanaalProfiel
        $t = [string]$p.OnderwerpNaam + '  ' + [char]0x00B7 + '  ' + [string]$p.BronNaam + '     wijzigen'
        $lnkSoort.Text = $t
        $lnkSoort.LinkArea = New-Object System.Windows.Forms.LinkArea(($t.Length - 8), 8)
    } catch { }
}
function Kies-Soort {
    if (-not $script:posterGeladen) { return }
    $ErrorActionPreference = 'Stop'
    $k = Show-KanaalSoort $script:Cfg
    if (-not $k) { return }
    Reload-Cfg; Set-KanaalSoort $script:Cfg $k; Save-Cfg
    Write-Log ('Soort kanaal: ' + (Get-KanaalSoortTekst))
    Vul-Kanalen; Ververs-Posten
    Start-KanaalOvergang (Get-KanaalTekst) (Get-KanaalProfiel)
    try { [void](Ververs-AanDeSlag) } catch { }
}
function Wissel-Kanaal([string]$slug) {
    $ErrorActionPreference = 'Stop'
    # Tijdens het versturen niet wisselen: de clip zou dan bij het verkeerde kanaal worden afgevinkt.
    if ($script:TtBezig) { Vul-Kanalen; Meld 'Er gaat nu een clip naar TikTok. Wissel van kanaal als die klaar is.'; return }
    $script:TtMelding = ''; $script:TtCijfersStart = [datetime]::MinValue
    try { Use-Kanaal $slug } catch { Meld ('Wisselen van kanaal lukte niet: ' + $_.Exception.Message) }
    Vul-Kanalen
    $cmbPriv.SelectedIndex = [math]::Max(0, [array]::IndexOf(@('public', 'unlisted', 'private'), [string]$script:Cfg.Privacy))
    $lPStatus.Text = ''
    Ververs-Posten
    try { Ververs-Koppelingen } catch { }
    # Het nieuwe kanaal in zijn eigen kleur, met een korte overgang.
    try { Start-KanaalOvergang (Get-KanaalTekst) (Get-KanaalProfiel) } catch { }
}
function Kies-Kanaal {
    if ($script:kanaalVullen -or -not $script:posterGeladen) { return }
    $i = $cmbKanaal.SelectedIndex
    if ($i -lt 0) { return }
    if ($i -lt $script:kanaalSlugs.Count) { if ($script:kanaalSlugs[$i] -ne [string]$script:KanaalSlug) { Wissel-Kanaal $script:kanaalSlugs[$i] }; return }
    # Laatste regel: een kanaal toevoegen, met de vraag wat je erop gaat posten.
    $ErrorActionPreference = 'Stop'
    $k = Show-KanaalSoort $null -MetNaam -titel 'Kanaal toevoegen'
    if (-not $k) { Vul-Kanalen; return }
    try { $slug = New-Kanaal $k.Naam $k } catch { Meld ('Kanaal toevoegen lukte niet: ' + $_.Exception.Message); Vul-Kanalen; return }
    Wissel-Kanaal $slug
    $p = Get-KanaalProfiel
    $regels = @()
    if ($p.BronVerplicht) { $regels += 'Zet in elke .txt een regel "Bron: ..." (zonder bron gaat een video niet online).' }
    if ($p.DatumBelangrijk) { $regels += 'Zet in de .txt een regel "DATUM: 20-12-2026". Na die dag post Kliplab de video niet meer.' }
    if ($p.Sponsors) { $regels += 'Is een video reclame? Zet er een regel "RECLAME: merknaam" in.' }
    Meld ('Het kanaal "' + [string]$k.Naam + '" is gemaakt.' + "`r`n`r`n" +
        'Zet de video''s voor dit kanaal (mp4 + .txt met dezelfde naam) in:' + "`r`n" + $VandaagDir + "`r`n`r`n" +
        $(if ($regels.Count) { ($regels -join "`r`n") + "`r`n`r`n" } else { '' }) +
        'Koppel daarna bij Instellingen > Koppelingen YouTube, Instagram en TikTok voor dit kanaal, en zet Automatisch posten aan.')
}
$cmbKanaal.Add_SelectionChangeCommitted({ try { Kies-Kanaal } catch { Meld ('Dat lukte niet: ' + $_.Exception.Message) } })
$rijPost.Controls.Add($cmbKanaal)
$script:lnkSoort = New-Object System.Windows.Forms.LinkLabel
$lnkSoort.AutoSize = $true; $lnkSoort.Font = $fKlein; $lnkSoort.ForeColor = $cZacht; $lnkSoort.LinkColor = $cAccent; $lnkSoort.ActiveLinkColor = $cAccentL
$lnkSoort.LinkBehavior = 'HoverUnderline'; $lnkSoort.BackColor = [System.Drawing.Color]::Transparent; $lnkSoort.UseMnemonic = $false
$lnkSoort.Add_LinkClicked({ try { Kies-Soort } catch { Meld ('Dat lukte niet: ' + $_.Exception.Message) } })
# Naast de titel "Posten" (zo blijven de knoppen op een rij).
$titelPost.Parent.Controls.Add($lnkSoort)
$lnkSoort.Location = New-Object System.Drawing.Point(($titelPost.Left + [System.Windows.Forms.TextRenderer]::MeasureText('Clips', $fTitel).Width + 12), 40)
# Bovenaan alleen: automatisch posten (aan/uit) en het menu Hele wachtrij. Alles voor een clip staat rechts bij die clip.
$script:knopAuto = Knop 'Automatisch posten' 'gewoon' { Toon-AutoMenu }
$rijPost.Controls.Add($knopAuto)
# De minder vaak gebruikte knoppen staan onder "Meer", zodat de lijst met clips de ruimte houdt.
try {
    Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -ErrorAction Stop -TypeDefinition @'
namespace Kliplab {
    public class MenuKleuren : System.Windows.Forms.ProfessionalColorTable {
        System.Drawing.Color a, r, s;
        public MenuKleuren(System.Drawing.Color achter, System.Drawing.Color rand, System.Drawing.Color keuze) { a = achter; r = rand; s = keuze; }
        public override System.Drawing.Color ToolStripDropDownBackground { get { return a; } }
        public override System.Drawing.Color ImageMarginGradientBegin { get { return a; } }
        public override System.Drawing.Color ImageMarginGradientMiddle { get { return a; } }
        public override System.Drawing.Color ImageMarginGradientEnd { get { return a; } }
        public override System.Drawing.Color MenuBorder { get { return r; } }
        public override System.Drawing.Color MenuItemBorder { get { return s; } }
        public override System.Drawing.Color MenuItemSelected { get { return s; } }
        public override System.Drawing.Color MenuItemSelectedGradientBegin { get { return s; } }
        public override System.Drawing.Color MenuItemSelectedGradientEnd { get { return s; } }
        public override System.Drawing.Color SeparatorDark { get { return r; } }
        public override System.Drawing.Color SeparatorLight { get { return a; } }
    }
}
'@
} catch { }
# Een donker uitklapmenu onder een knop (Meer, Alleen op, Koppelingen).
function Nieuw-Menu {
    $m = New-Object System.Windows.Forms.ContextMenuStrip
    $m.BackColor = $cKaart2; $m.ForeColor = $cTekst; $m.Font = $fBasis; $m.ShowImageMargin = $false
    try { $m.Renderer = New-Object System.Windows.Forms.ToolStripProfessionalRenderer((New-Object Kliplab.MenuKleuren($cKaart2, $cRand, (Kleur '#2C3340')))) } catch { }
    return $m
}
function Menu-Item($menu, [string]$tekst, [scriptblock]$actie) {
    if ($tekst -eq '-') { [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator)); return }
    $i = New-Object System.Windows.Forms.ToolStripMenuItem($tekst)
    $i.ForeColor = $cTekst; $i.Padding = '8,4,8,4'
    $script:KnopActies[$i] = $actie
    $i.Add_Click({ param($s, $e) Doe-Knop $s $e })
    [void]$menu.Items.Add($i)
    return $i
}
function Menu-Knop([string]$tekst, $menu) {
    $k = Knop ($tekst + '  ' + [char]0x25BE) 'gewoon' { param($s, $e) $s.Tag.Show($s, (New-Object System.Drawing.Point(0, $s.Height))) }
    $k.Tag = $menu
    return $k
}
# Hele wachtrij: wat voor alle clips tegelijk geldt, en wat je zelden nodig hebt. Koppelen, telefoon en posttijden
# staan bij Instellingen > Koppelingen; de cijfers en het leren bij Viraal.
$script:menuMeer = Nieuw-Menu
[void](Menu-Item $menuMeer 'Volgende clip nu posten' { Post-Volgende })
[void](Menu-Item $menuMeer 'TikTok-ronde (alle clips die nog naar TikTok moeten)' { Poster-Doe { Invoke-TikTokRonde } })
[void](Menu-Item $menuMeer '-' $null)
[void](Menu-Item $menuMeer 'Pro-bewerking voor de hele wachtrij' { Poster-Doe { Invoke-ProAlles }; try { Ververs-Posten } catch { } })
[void](Menu-Item $menuMeer 'Alle oude clips opnieuw maken (sterke start, hooktekst, ondertitels)' { Poster-Doe { Vraag-WachtrijOpnieuw $false }; try { Ververs-Posten } catch { } })
[void](Menu-Item $menuMeer 'Muziek onder clips zetten' { Poster-Doe { Invoke-MuziekKnop } })
[void](Menu-Item $menuMeer '-' $null)
[void](Menu-Item $menuMeer 'Controle van de wachtrij' { Poster-Doe { Show-Controle } })
[void](Menu-Item $menuMeer 'Opruimen (geposte clips naar Gepost)' { Poster-Doe { Invoke-Opruimen } })
[void](Menu-Item $menuMeer 'Alle clipbestanden (mappen, kluis, prullenbak)' { Toon-Pagina 'Clips' })
$rijPost.Controls.Add((Menu-Knop 'Hele wachtrij' $menuMeer))
$rPost.Controls.Add($rijPost, 0, 0); $rPost.SetColumnSpan($rijPost, 2)

# --- wachtrij (links)
$kLijst = Kaart '' -Vast
$lijstBoven = Knoppenrij @()
$lijstBoven.Margin = '0,0,0,8'
$script:cmbBeeld = Nieuwe-Keuze
$cmbBeeld.Width = 220; $cmbBeeld.Font = $fBasis; $cmbBeeld.Margin = '0,4,12,4'
[void]$cmbBeeld.Items.AddRange(@('Wachtrij', 'Nog naar TikTok', 'Overgeslagen', 'Alles', 'Te keuren'))
$lijstBoven.Controls.Add($cmbBeeld)
$script:lTellers = Label-Maak '' $fKlein $cZacht; $lTellers.Margin = '0,8,0,0'; $lijstBoven.Controls.Add($lTellers)
$script:lvPost = Lijst 2
$lvPost.MultiSelect = $false
foreach ($kol in @(@('Nr', 44), @('Game', 120), @('Titel', 330), @('Score', 56), @('YT', 40), @('TT', 40), @('IG', 40))) { [void]$lvPost.Columns.Add($kol[0], $kol[1]) }
[void](Regel $kLijst $lijstBoven)
[void](Regel $kLijst $lvPost -Vul)
$rPost.Controls.Add($kLijst, 0, 1)

# --- gekozen clip (rechts): scrolt als geheel als de ruimte te klein is
$kClip = Kaart '' -Vast
$kClip.Padding = '20,16,8,16'
$script:pClip = New-Object System.Windows.Forms.Panel
$pClip.Dock = 'Fill'; $pClip.BackColor = $cKaart; $pClip.AutoScroll = $true; $pClip.Margin = '0,0,0,0'
Dubbel $pClip   # gewone (lichte) schuifbalk: die is op de donkere kaart beter te zien
# Nooit breder dan het vak: dan lopen invoervakken niet buiten beeld en komt er geen schuifbalk opzij.
$pClip.Add_Resize({ param($s, $e) if ($clipStapel) { $clipStapel.MaximumSize = New-Object System.Drawing.Size([Math]::Max(200, $s.ClientSize.Width), 0) } })
[void](Regel $kClip $pClip -Vul)
$script:clipStapel = Stapel
$clipStapel.Padding = '0,0,12,0'
$clipStapel.MaximumSize = New-Object System.Drawing.Size([Math]::Max(200, $pClip.ClientSize.Width), 0)
$pClip.Controls.Add($clipStapel)
function Post-Invoer([int]$h) {
    $t = New-Object System.Windows.Forms.TextBox
    $t.ForeColor = $cTekst; $t.Font = $fBasis; Mooi-Invoer $t
    $t.Anchor = 'Left,Right'; $t.Margin = '12,10,12,22'
    if ($h) { $t.Multiline = $true; $t.ScrollBars = 'Vertical'; $t.Height = $h; Donker $t }
    return (Regel $clipStapel $t)
}
[void](Regel $clipStapel (Label-Maak 'Titel (YouTube, max. 100 tekens)' $fKlein $cZacht))
$script:tbPTitel = Post-Invoer 0; $tbPTitel.MaxLength = 100
[void](Regel $clipStapel (Label-Maak 'Tekst met hashtags (beschrijving, TikTok en Instagram)' $fKlein $cZacht))
$script:tbPTekst = Post-Invoer 110
[void](Regel $clipStapel (Label-Maak 'Zichtbaarheid op YouTube' $fKlein $cZacht))
$script:cmbPriv = Nieuwe-Keuze
$cmbPriv.Font = $fBasis; $cmbPriv.Width = 220; $cmbPriv.Margin = '0,0,0,10'
[void]$cmbPriv.Items.AddRange(@('openbaar', 'verborgen (unlisted)', 'prive'))
[void](Regel $clipStapel $cmbPriv)
# Per platform: staat deze clip er al op?
$script:lPlatform = Regel $clipStapel (Label-Maak '' $fBasis $cTekst)
$lPlatform.Margin = '0,4,0,8'
# Per clip hooguit vier knoppen: Goedkeuren en Afkeuren (alleen als Clips keuren aan staat en de clip nog niet gepost
# is, zie Toon-Keuren), Aanpassen (alles om de clip te verbeteren) en Posten (nu posten, of op een platform).
$script:menuAlleen = Nieuw-Menu
$script:miAlles = Menu-Item $menuAlleen 'Nu posten op alle socials' { $c = Get-Selected; if ($c) { Post-Alles $c } }
[void](Menu-Item $menuAlleen '-' $null)
$script:miYt = Menu-Item $menuAlleen 'Alleen YouTube' { $c = Get-Selected; if ($c) { Post-YouTube $c $false } }
$script:miIg = Menu-Item $menuAlleen 'Instagram' { Poster-Doe { Invoke-PostInsta } }
$script:miTt = Menu-Item $menuAlleen 'TikTok' { Poster-Doe { Invoke-PostTikTok } }
$script:miTtKlaar = Menu-Item $menuAlleen 'Staat al op TikTok (zelf geplaatst)' { Poster-Doe { Invoke-TikTokKlaar } }
$script:knopAlleen = Menu-Knop 'Posten' $menuAlleen
$script:knopGoed = Knop 'Goedkeuren' 'hoofd' { Poster-Doe { Invoke-Keuren 'goed' } }
$script:knopAf = Knop 'Afkeuren' 'gewoon' { Poster-Doe { Invoke-Keuren 'afkeuren' } }
$script:menuAanpassen = Nieuw-Menu
[void](Menu-Item $menuAanpassen 'Afspelen' { $c = Get-Selected; if ($c) { [void](Speel-Clip ([string]$c.Mp4)) } })
$script:miPro = Menu-Item $menuAanpassen 'Pro-bewerking (webcam-zoom, glijdende zooms, geluidseffecten)' { Poster-Doe { Invoke-ProKnop } }
$script:miHook = Menu-Item $menuAanpassen 'Hook wisselen (zelfde stijl, andere hooktekst)' { Poster-Doe { Invoke-Keuren 'hook' } }
$script:miRustig = Menu-Item $menuAanpassen 'Effecten minder (geen zoom, slow motion en geluidseffecten)' { Poster-Doe { Invoke-Keuren 'rustig' } }
# Opnieuw maken: met Clips keuren aan via het keuren (nieuwe versie komt weer bij Te keuren), anders direct.
$script:miOpnieuwK = Menu-Item $menuAanpassen 'Opnieuw maken (andere stijl en hook)' { Poster-Doe { if ($script:KeurAan) { Invoke-Keuren 'opnieuw' } else { Invoke-OpnieuwKnop } } }
[void](Menu-Item $menuAanpassen 'Game kiezen (deze clip of zijn hele stream)' { Poster-Doe { Toon-GameMenu } })
$script:miTerug = Menu-Item $menuAanpassen 'Toch weer keuren' { Poster-Doe { Invoke-Keuren 'terug' } }
[void](Menu-Item $menuAanpassen '-' $null)
[void](Menu-Item $menuAanpassen 'Laat zien in map' { $c = Get-Selected; if ($c -and (Test-Path -LiteralPath ([string]$c.Mp4))) { Start-Process explorer.exe -ArgumentList ('/select,"' + [string]$c.Mp4 + '"') } })
$script:knopAanpassen = Menu-Knop 'Aanpassen' $menuAanpassen
$script:KeurAan = $false
foreach ($k in @($knopGoed, $knopAf)) { $k.Visible = $false }
foreach ($mi in @($miHook, $miRustig, $miTerug)) { $mi.Available = $false }
$rijClip = Knoppenrij @($knopGoed, $knopAf, $knopAanpassen, $knopAlleen)
# Wat kan er beter? Gaat mee met de knop die je daarna kiest (Goedkeuren, Afkeuren of iets bij Aanpassen).
$script:OpmVan = ''
$script:lOpm = Regel $kClip (Label-Maak 'Wat kan beter? Bijv. stopt te vroeg, ondertitels groter' $fKlein $cZacht)
$lOpm.Margin = '0,4,0,0'; $lOpm.Visible = $false
$script:tbOpm = New-Object System.Windows.Forms.TextBox
$tbOpm.ForeColor = $cTekst; $tbOpm.Font = $fBasis; Mooi-Invoer $tbOpm
$tbOpm.Anchor = 'Left,Right'; $tbOpm.Margin = '12,10,24,8'; $tbOpm.MaxLength = $OpmerkingMax; $tbOpm.Visible = $false
$tbOpm.AccessibleName = 'Wat kan beter aan deze clip?'
[void](Regel $kClip $tbOpm)
# Knoppen en status staan vast onder het scrollvak, zodat ze altijd in beeld en binnen het vak blijven.
$rijClip.Margin = '0,6,12,0'
[void](Regel $kClip $rijClip)
$script:lPStatus = Regel $kClip (Label-Maak '' $fBasis $cTekst)
$lPStatus.Margin = '0,4,12,0'
$script:balkPost = Regel $kClip (Bezig-Balk)   # beweegt tijdens het uploaden
$rPost.Controls.Add($kClip, 1, 1)

# --- logboek (onder)
$kPLog = Kaart 'Laatst gedaan bij posten' -Vast
$script:txtPLog = New-Object System.Windows.Forms.TextBox
$txtPLog.Multiline = $true; $txtPLog.ReadOnly = $true; $txtPLog.ScrollBars = 'Vertical'; $txtPLog.BorderStyle = 'None'
$txtPLog.BackColor = $cKaart; $txtPLog.ForeColor = $cZacht; $txtPLog.Font = New-Object System.Drawing.Font('Consolas', 9); $txtPLog.Dock = 'Fill'
$txtPLog.Margin = '0,0,0,0'; Donker $txtPLog
[void](Regel $kPLog $txtPLog -Vul)
$rPost.Controls.Add($kPLog, 0, 2); $rPost.SetColumnSpan($kPLog, 2)

# Zorgt dat automatisch posten de Clip-poster van Kliplab gebruikt (en niet een oude losse kopie).
# De taak heette vroeger 'Clip-poster automatisch' en heet nu 'Kliplab automatisch posten'.
function Controleer-PostTaak {
    $taak = $null
    [void](Zet-TaakOm)
    $doel = Join-Path $app 'ClipPoster.ps1'
    # Extra kanalen hebben elk een eigen taak ("Kliplab automatisch posten (naam)"): ook die naar deze ClipPoster.ps1.
    if ($script:posterGeladen -and (Test-Path -LiteralPath $doel)) {
        foreach ($k in @(Get-Kanalen | Where-Object { $_.Slug })) {
            try {
                $tk = Get-ScheduledTask -TaskName ($KliplabTaaknaam + ' (' + $k.Slug + ')') -ErrorAction Stop
                $ak = (@($tk.Actions | ForEach-Object { [string]$_.Arguments }) -join ' ')
                if ($ak -notlike ('*' + $doel + '*')) {
                    $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument (Get-TaakArgumenten $doel $k.Slug) -WorkingDirectory $app
                    Set-ScheduledTask -TaskName $tk.TaskName -TaskPath $tk.TaskPath -Action $act -ErrorAction Stop | Out-Null
                }
            } catch { }
        }
    }
    try { $taak = Get-ScheduledTask -TaskName $KliplabTaaknaam -ErrorAction Stop } catch { return $null }
    $arg = (@($taak.Actions | ForEach-Object { [string]$_.Arguments }) -join ' ')
    if ((Test-Path -LiteralPath $doel) -and $arg -notlike ('*' + $doel + '*')) {
        try {
            $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Auto' -f $doel) -WorkingDirectory $app
            Set-ScheduledTask -TaskName $KliplabTaaknaam -TaskPath $taak.TaskPath -Action $act -ErrorAction Stop | Out-Null
            $taak = Get-ScheduledTask -TaskName $KliplabTaaknaam -ErrorAction Stop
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
        $script:KeurT = $null; try { $script:KeurT = Telefoon-Lees $script:TelefoonMap } catch { }
        $sleutel = ''
        if ($lvPost.SelectedIndices.Count -and $lvPost.SelectedIndices[0] -lt @($script:Shown).Count) { $sleutel = [string]@($script:Shown)[$lvPost.SelectedIndices[0]].Key }
        switch ($cmbBeeld.SelectedIndex) {
            1 { $script:Shown = @(Get-TikTokBeste $script:All | ForEach-Object { $_.Clip }) }
            2 { $script:Shown = @($script:All | Where-Object { -not $_.Gepost -and ($_.MuziekNodig -or $_.Probleem -or $_.Zwak) } | Sort-Object { Get-SortKey $_ }) }
            3 { $script:Shown = @($script:All | Sort-Object { Get-SortKey $_ }) }
            4 { $script:Shown = @($script:All | Where-Object { Is-TeKeuren $_ } | Sort-Object { Get-SortKey $_ }) }
            default { $script:Shown = $script:Queue }
        }
        $lvPost.BeginUpdate(); $lvPost.Items.Clear()
        # Kanaal zonder games (nieuws, eten, een bedrijf): in plaats van de game de datum (klaargezet, of tot wanneer).
        $metGames = (Get-KanaalProfiel).Games
        $lvPost.Columns[1].Text = $(if ($metGames) { 'Game' } else { 'Datum' })
        $nl = [Globalization.CultureInfo]::GetCultureInfo('nl-NL')
        $nr = 0; $kies = -1
        foreach ($c in $script:Shown) {
            $nr++
            $it = New-Object System.Windows.Forms.ListViewItem([string]$nr)
            if ($metGames) { [void]$it.SubItems.Add($(if ($c.Game) { [string]$c.Game } else { 'Overig' })) }
            elseif ($c.Tot) { [void]$it.SubItems.Add('tot ' + ([datetime]$c.Tot).ToString('d MMM', $nl)) }
            elseif ([datetime]$c.Toegevoegd -gt [datetime]::MinValue) { [void]$it.SubItems.Add(([datetime]$c.Toegevoegd).ToString('d MMM HH:mm', $nl)) }
            else { [void]$it.SubItems.Add('') }
            $t = [string]$c.Title
            if ($c.MuziekNodig) { $t = '(muziek nodig) ' + $t } elseif ($c.Probleem -and -not $c.Gepost -and -not ($cmbBeeld.SelectedIndex -eq 4 -and [string]$c.Probleem -match 'goedkeuring|gevraagd bij het keuren')) { $t = '(' + $c.Probleem + ') ' + $t } elseif ($c.Test -eq 'loopt') { $t = '(wordt getest) ' + $t } elseif ($c.Test -eq 'goed') { $t = '(test geslaagd) ' + $t } elseif ($c.Test -eq 'af') { $t = '(test: te weinig views) ' + $t } elseif ($c.Zwak -and -not $c.Gepost) { $t = '(zwak) ' + $t }
            [void]$it.SubItems.Add($t)
            [void]$it.SubItems.Add($(if ($c.Score -ge 0) { [string]$c.Score } else { '-' }))
            foreach ($v in @($c.Gepost, $c.TikTok, $c.Instagram)) { [void]$it.SubItems.Add($(if ($v) { $VINK } else { '-' })) }
            if ($c.MuziekNodig -or (($c.Probleem -or $c.Zwak) -and -not $c.Gepost)) { $it.ForeColor = $cZacht }
            [void]$lvPost.Items.Add($it)
            if ($sleutel -and [string]$c.Key -eq $sleutel) { $kies = $nr - 1 }
        }
        $lvPost.EndUpdate(); Rek-Kolom $lvPost
        if ($kies -lt 0 -and $lvPost.Items.Count) { $kies = 0 }
        if ($kies -ge 0) { $lvPost.Items[$kies].Selected = $true; $lvPost.EnsureVisible($kies) }
        else { $tbPTitel.Text = ''; $tbPTekst.Text = '' }
        $tiktok = @(Get-TikTokBeste $script:All).Count
        $skip = @($script:All | Where-Object { -not $_.Gepost -and ($_.MuziekNodig -or $_.Probleem -or $_.Zwak) }).Count
        $lTellers.Text = ('{0} in de wachtrij   {1} nog naar TikTok   {2} overgeslagen' -f $script:Queue.Count, $tiktok, $skip)
        $opn = Opnieuw-Aantal; if ($opn) { $lTellers.Text += ('   {0} worden opnieuw gemaakt' -f $opn) }
        $tk = @($script:All | Where-Object { Is-TeKeuren $_ }).Count; if ($tk) { $lTellers.Text += ('   {0} te keuren' -f $tk) }
        $taak = Get-AutoTask
        if ($taak -and $script:Cfg.AutoGepauzeerd) { $knopAuto.Text = 'Automatisch: op pauze' }
        elseif ($taak) { $knopAuto.Text = 'Automatisch: aan (' + $(if (Test-EerstTesten) { 'eerst testen' } elseif (Test-InstaAuto) { 'YouTube + Instagram' } else { 'YouTube' }) + ')' }
        else { $knopAuto.Text = 'Automatisch posten: uit' }
        $miTt.Text = $(if (Test-TikTokGekoppeld) { 'TikTok' } else { 'TikTok klaarzetten (zelf uploaden)' })
        $miIg.Enabled = (Test-InstaGekoppeld)
        $miIg.Text = $(if (Test-InstaGekoppeld) { 'Instagram' } else { 'Instagram (eerst koppelen bij Instellingen)' })
        Toon-Platforms
        if ($script:Cfg.AutoGepauzeerd) { Set-Status ('LET OP: ' + $script:Cfg.AutoReden) }
        if (Test-Path -LiteralPath $LogFile) {
            $r = @(Get-Content -LiteralPath $LogFile -Tail 40 -Encoding UTF8); [array]::Reverse($r); $txtPLog.Text = ($r -join "`r`n")
        } else { $txtPLog.Text = 'Nog niets gepost.' }
    } catch { Set-Status ('Lijst bijwerken mislukt: ' + $_.Exception.Message) }
}
# De Windows-taak voor automatisch posten nakijken (en zo nodig herstellen) kost een paar honderd ms per taak;
# dat hoeft niet bij elke klik op Posten: hooguit 1 keer per 10 minuten (ook bij het opstarten).
$script:postTaakLaatst = [datetime]::MinValue
function Ververs-Posten {
    if (((Get-Date) - $script:postTaakLaatst).TotalMinutes -ge 10) {
        $script:postTaakLaatst = Get-Date
        try { [void](Controleer-PostTaak) } catch { }
    }
    if (-not $script:ytJob) { Refresh-List }
}
# Dubbelklik = afspelen (net als bij de andere lijsten).
$lvPost.Add_DoubleClick({ $c = Get-Selected; if ($c) { [void](Speel-Clip ([string]$c.Mp4)) } })
$lvPost.Add_SelectedIndexChanged({
    if ($lvPost.SelectedIndices.Count -eq 0) { return }
    $i = $lvPost.SelectedIndices[0]
    if ($i -ge @($script:Shown).Count) { return }
    $c = @($script:Shown)[$i]
    $tbPTitel.Text = [string]$c.Title; $tbPTekst.Text = [string]$c.Text
    Toon-Platforms
    $vi = ''
    if ($c.Score -ge 0) {
        $vi = 'Viraal-score ' + $c.Score + ' (' + $c.Label + ')'
        if ($c.Zwak -and -not $c.Gepost) { $vi += ', gaat niet vanzelf online' + $(if ($c.ZwakReden) { ': ' + $c.ZwakReden } else { '' }) }
        if ($c.Soort) { $vi += '  -  ' + $c.Soort }
        if ($c.Hook) { $vi += "`r`nHooktekst: " + $c.Hook }
        if ($c.Conclusie) { $vi += "`r`n" + $c.Conclusie }
        $vi += "`r`n"
    }
    $ps = Pro-Stand $c; if ($ps) { $vi += $ps + "`r`n" }
    if ($c.Prive -and -not $c.Gepost) { $vi += 'Privélijst: ' + $(if ($c.Nakijken) { $c.Nakijken } else { [string]$c.Probleem }) + "`r`n" }
    if ($script:KeurStand) { $vi += $script:KeurStand + "`r`n" }
    $of = ''; if (-not $c.Gepost) { try { $of = OpnieuwFout-Tekst $hulp (Get-OriginalName $c.Key) } catch { } }; if ($of) { $vi += $of + "`r`n" }
    if ($c.Gepost -and $c.YouTubeId -ne 'al eerder gepost') { Set-Status ($vi + 'Al op YouTube: https://youtube.com/shorts/' + $c.YouTubeId) }
    elseif (-not ($script:posterGeladen -and $script:Cfg.AutoGepauzeerd)) { Set-Status ($vi + 'Bestand: ' + (Split-Path -Leaf ([string]$c.Mp4))) }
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
            $waarom = if ($c.MuziekNodig) { 'er moet nog muziek onder' } elseif ($c.Probleem) { [string]$c.Probleem } else { 'zwakke clip, viraal-score ' + $c.Score + $(if ($c.ZwakReden) { ': ' + $c.ZwakReden } else { '' }) }
            if (-not (Vraag ('Deze clip wordt normaal overgeslagen (' + $waarom + '). Toch uploaden?'))) { return }
        }
        if (-not $tbPTitel.Text.Trim()) { Meld 'Vul een titel in.'; return }
        if (-not $c.Prive -and -not (Vraag-Prive $c ($tbPTitel.Text + "`n" + $tbPTekst.Text))) { return }
        try { $token = Get-AccessToken } catch { Set-Status ('Inloggen bij YouTube mislukt: ' + $_.Exception.Message); return }
        $priv = @('public', 'unlisted', 'private')[[math]::Max(0, $cmbPriv.SelectedIndex)]
        $script:Cfg.Privacy = $priv; Save-Cfg
        $meta = New-UploadMeta $tbPTitel.Text $tbPTekst.Text $priv $c
        $c.Title = $tbPTitel.Text.Trim(); $c.Text = $tbPTekst.Text
        if (-not (Enter-UploadLock)) { Set-Status 'Er loopt al een upload (misschien automatisch posten). Probeer het over een paar minuten opnieuw.'; return }
        $miYt.Enabled = $false; $miAlles.Enabled = $false; $knopAlleen.Text = 'Bezig met posten...'
        $script:ytClip = $c; $script:ytDaarna = $daarna
        $script:ytJob = Start-Job -ScriptBlock $UploadJob -ArgumentList (Get-UploadArgs $c $token $meta)
        $script:ytTimer.Start()
        $balkPost.Visible = $true; Bw-Wek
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
            $rest = Post-Rest $c
            if ($rest) { $msg += "`r`n" + $rest }
            Set-Status $msg
        }
    } catch { Set-Status ('Er ging iets mis na het uploaden: ' + $_.Exception.Message) }
    finally {
        $script:ytJob = $null
        $miYt.Enabled = $true; $miAlles.Enabled = $true; $knopAlleen.Text = 'Posten  ' + [char]0x25BE
        $balkPost.Visible = $false
        Refresh-List
    }
})
# Na YouTube: Instagram en TikTok voor deze clip (alleen waar hij nog niet op staat).
function Post-Rest($c) {
    $ErrorActionPreference = 'Stop'
    $msg = @()
    try {
        Reload-State; $st = Get-State $c.Key
        if ((Test-InstaGekoppeld) -and -not [string]$st.instagram) { if (Show-InstaPost $c) { $msg += 'Ook op Instagram gezet.' } }
        Reload-State; $st = Get-State $c.Key
        if (-not $st.tiktok) {
            if (Test-TikTokGekoppeld) { if (Show-TikTokPost $c) { $msg += $(if ($c.TikTok) { 'Ook op TikTok gezet.' } else { 'Staat in je TikTok-inbox: maak hem af in de TikTok-app.' }) } }
            else { $waar = Prepare-TikTok $c; $msg += 'TikTok staat klaar: sleep de video naar de uploadpagina. ' + $waar + ' Daarna: Clips > Posten > Staat al op TikTok.' }
        }
        Reload-State; $st = Get-State $c.Key
        $c.Gepost = [bool]([string]$st.youtube); $c.TikTok = [bool]$st.tiktok
        if ($c.Gepost -and $c.TikTok -and (Test-Path -LiteralPath $c.Mp4)) { try { Move-ToGepost $c } catch { } }
    } catch { $msg += ('Er ging iets mis: ' + $_.Exception.Message) }
    return ($msg -join "`r`n")
}
# Een clip op alle socials: eerst YouTube (als hij daar nog niet op staat), daarna Instagram en TikTok.
function Post-Alles($c) {
    if (-not $script:posterGeladen) { Meld ('Posten werkt nu niet: ' + $script:posterFout); return }
    $ErrorActionPreference = 'Stop'
    try { Reload-State; $c.Gepost = [bool]([string](Get-State $c.Key).youtube) } catch { }
    if (-not $c.Gepost) { Post-YouTube $c $true; return }
    if (-not (Vraag-Prive $c)) { return }
    $rest = Post-Rest $c
    Set-Status $(if ($rest) { $rest } else { 'Deze clip staat al overal.' })
    Refresh-List
}
# Laat per platform zien of de gekozen clip er al op staat.
function Toon-Platforms {
    if (-not $script:posterGeladen) { $lPlatform.Text = ''; return }
    $c = $null
    if ($lvPost.SelectedIndices.Count -and $lvPost.SelectedIndices[0] -lt @($script:Shown).Count) { $c = @($script:Shown)[$lvPost.SelectedIndices[0]] }
    try { Toon-Keuren $c } catch { }
    if (-not $c) { $lPlatform.Text = ''; return }
    try {
        $st = Get-State $c.Key
        $yt = $(if ([string]$st.youtube) { $VINK + ' staat erop' } else { 'nog niet' })
        $ig = $(if ([string]$st.instagram) { $VINK + ' staat erop' + $(if ($c.Test) { ', ' + (Get-TestTekst $c) } else { '' }) } elseif (Test-InstaGekoppeld) { 'nog niet' } else { 'niet gekoppeld' })
        $tt = $(if ($st.tiktok) { $VINK + ' staat erop' } elseif ([string]$st.ttId) { 'in je TikTok-inbox, nog af te maken in de TikTok-app' } elseif (Test-TikTokGekoppeld) { $(if (Test-TikTokKlaar) { 'nog niet' } else { 'nog niet (app nog niet goedgekeurd: alleen "Alleen ik")' }) } else { 'nog niet (zelf uploaden)' })
        $lPlatform.Text = ('YouTube:  {0}' -f $yt) + "`r`n" + ('Instagram:  {0}' -f $ig) + "`r`n" + ('TikTok:  {0}' -f $tt)
        $miTtKlaar.Available = -not $st.tiktok
    } catch { $lPlatform.Text = '' }
}
# Menu onder de knop Automatisch posten: aan/uit, Instagram mee, tijden.
$script:menuAuto = New-Object System.Windows.Forms.ContextMenuStrip
$menuAuto.BackColor = $cKaart2; $menuAuto.ForeColor = $cTekst; $menuAuto.Font = $fBasis; $menuAuto.ShowImageMargin = $false
try { $menuAuto.Renderer = New-Object System.Windows.Forms.ToolStripProfessionalRenderer((New-Object Kliplab.MenuKleuren($cKaart2, $cRand, (Kleur '#2C3340')))) } catch { }
# Alleen te zien als posten op pauze staat (Toon-AutoMenu).
$script:miAutoVerder = $menuAuto.Items.Add('Verder posten')
$miAutoVerder.Add_Click({ Poster-Doe { $t = Resume-AutoPost; Refresh-List; Set-Status $t; $script:Wacht.Laatst = [datetime]::MinValue; $script:Wacht.StilLaatst = [datetime]::MinValue } })
$script:miAutoAan = $menuAuto.Items.Add('Aanzetten')
$miAutoAan.Add_Click({ Poster-Doe { Invoke-AutoKnop } })
$script:miAutoIg = New-Object System.Windows.Forms.ToolStripMenuItem('Ook op Instagram')
$miAutoIg.CheckOnClick = $true; $miAutoIg.ForeColor = $cTekst
$miAutoIg.Add_Click({ Poster-Doe { Set-InstaAuto ([bool]$miAutoIg.Checked); Refresh-List } })
[void]$menuAuto.Items.Add($miAutoIg)
# Nieuwe clips eerst alleen op Instagram; de beste gaan na 3 dagen naar YouTube.
$script:miAutoTest = $menuAuto.Items.Add('Eerst testen op Instagram')
$miAutoTest.Add_Click({ Poster-Doe { Set-EerstTesten (-not [bool]$script:Cfg.EerstTesten); Refresh-List } })
$script:miAutoTt = $menuAuto.Items.Add('TikTok: kan niet automatisch (regel van TikTok)')
$miAutoTt.Enabled = $false
[void]$menuAuto.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$miAutoTijd = $menuAuto.Items.Add('Tijden wijzigen...')
$miAutoTijd.Add_Click({ Poster-Doe { Invoke-InstellingenKnop }; Ververs-KanaalKleur })
function Toon-AutoMenu {
    if (-not $script:posterGeladen) { Meld ('Posten werkt nu niet: ' + $script:posterFout); return }
    $ErrorActionPreference = 'Stop'
    try {
        $taak = Get-AutoTask
        $pauze = [bool](Get-PauzeTekst); $miAutoVerder.Visible = $pauze
        $miAutoAan.Text = $(if ($pauze) { 'Uitzetten  (nu op pauze)' } elseif ($taak) { 'Uitzetten  (nu aan: ' + (@($script:Cfg.Tijden) -join ', ') + ')' } else { 'Aanzetten  (' + (@($script:Cfg.Tijden) -join ', ') + ')' })
        $miAutoIg.Enabled = (Test-InstaGekoppeld)
        $miAutoIg.Checked = (Test-InstaAuto)
        $miAutoIg.Text = $(if (Test-InstaGekoppeld) { 'Ook op Instagram' } else { 'Ook op Instagram (eerst koppelen)' })
        $miAutoTest.Enabled = (Test-InstaAuto)
        $miAutoTest.Text = ('Eerst testen op Instagram: ' + $(if (Test-EerstTesten) { 'aan' } else { 'uit' }))
    } catch { }
    $menuAuto.Show($knopAuto, 0, $knopAuto.Height)
}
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
Vul-Kanalen
# Kliplab opent in de kleur van het kanaal waar je mee begint (zonder overgang).
if ($script:posterGeladen) { try { Start-KanaalOvergang (Get-KanaalTekst) (Get-KanaalProfiel) -Direct } catch { } }

# ===== Aan de slag =====
# Stap voor stap instellen. Verschijnt bij de eerste start en blijft in het menu tot alles klaar is.
$pStap = Nieuwe-Pagina 'Aan de slag'
$script:lStapKop = Kopregel $pStap 'Welkom bij Kliplab. Loop deze stappen een keer door.' 'Aan de slag'
# Elke stap is een kaart: bolletje, titel met uitleg (loopt door bij een smal venster) en een knop rechts.
$stapRol = Scroll-Vlak $pStap 1
$script:stappen = @()
function Nieuwe-Stap([string]$titel, [string]$uitleg, [string]$knopTekst, [bool]$optioneel, [scriptblock]$klaar, [scriptblock]$actie, [scriptblock]$wanneer = $null) {
    $r = Kaart '' -Kolommen 3
    $r.Padding = '18,14,18,14'
    $r.ColumnStyles.Clear()
    [void]$r.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('AutoSize')))
    [void]$r.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 100)))
    [void]$r.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('AutoSize')))
    $punt = Label-Maak ([string][char]0x25CB) $fKop $cZacht; $punt.Margin = '0,2,14,0'
    $tekst = Stapel; $tekst.Dock = 'None'; $tekst.Anchor = 'Left,Right'; $tekst.Margin = '0,0,16,0'
    [void](Regel $tekst (Label-Maak ($titel + $(if ($optioneel) { '   (mag je overslaan)' } else { '' })) $fVet $cTekst))
    $u = Label-Maak $uitleg $fKlein $cZacht; $u.Margin = '0,0,0,0'; [void](Regel $tekst $u)
    $k = Knop $knopTekst 'gewoon' $actie; $k.Anchor = 'Right'; $k.Margin = '0,0,0,0'
    [void](Regel $r @($punt, $tekst, $k))
    [void](Regel $stapRol $r)
    # $wanneer: alleen tonen als deze stap bij jouw soort kanaal hoort (bijvoorbeeld OBS alleen als je streamt).
    $script:stappen += [pscustomobject]@{ Punt = $punt; Knop = $k; Klaar = $klaar; Optioneel = $optioneel; Tekst = $knopTekst; Wanneer = $wanneer; Kaart = $r }
}
# Welke bronnen gebruiken de kanalen in Kliplab? (Stream, lange video, telefoon, AI, video's van anderen.)
$script:bronCache = $null
function Kanaal-Bronnen {
    if ($null -ne $script:bronCache) { return $script:bronCache }
    if (-not $script:posterGeladen) { return @('stream') }
    try { return @(Get-Kanalen | ForEach-Object { [string]$_.Profiel.Bron }) } catch { return @('stream') }
}
function Heeft-Bron([string[]]$soorten) { foreach ($b in @(Kanaal-Bronnen)) { if ($soorten -contains $b) { return $true } }; return $false }
# Instellingen van het hoofdkanaal (het eerste kanaal, waar Aan de slag over gaat).
function Hoofd-Cfg { if (-not $script:posterGeladen) { return $null }; return (Load-Json (Join-Path $BasisAppDir 'config.json') $null) }
# Stap "Wat ga je posten?": de drie vragen voor het hoofdkanaal.
function Kies-HoofdSoort {
    if (-not $script:posterGeladen) { Meld ('Posten werkt nu niet: ' + $script:posterFout); return }
    $ErrorActionPreference = 'Stop'
    if (-not $script:KanaalSlug) { Kies-Soort; Ververs-AanDeSlag; return }
    $bc = Hoofd-Cfg
    if (-not $bc) { return }
    $k = Show-KanaalSoort $bc
    if (-not $k) { return }
    Set-KanaalSoort $bc $k; Save-Json (Join-Path $BasisAppDir 'config.json') $bc
    Vul-Kanalen; Ververs-AanDeSlag
}
# Een lange video of podcast in de opnamemap zetten, met een naam van datum en tijd (zoals OBS), zodat de
# clip-hulp er clips uit knipt. Kopieert op de achtergrond; eerst onder een tijdelijke naam, zodat de clip-hulp
# nooit een half gekopieerd bestand pakt. Het origineel blijft waar het was.
$script:kopieJob = $null
$script:kopieTimer = New-Object System.Windows.Forms.Timer
$kopieTimer.Interval = 1000
$kopieTimer.Add_Tick({
    if (-not $script:kopieJob) { $kopieTimer.Stop(); return }
    if ($script:kopieJob.State -in 'Running', 'NotStarted') { return }
    $kopieTimer.Stop()
    $uit = [string](Receive-Job $script:kopieJob -ErrorAction SilentlyContinue | Select-Object -Last 1)
    Remove-Job $script:kopieJob -Force -ErrorAction SilentlyContinue; $script:kopieJob = $null
    if ($uit -like 'OK|*') { Meld ('De video staat klaar in je opnamemap als ' + ($uit -replace '^OK\|', '') + '.' + "`r`n`r`n" + 'Kliplab knipt er clips uit zodra de clip-hulp draait. Video''s korter dan 10 minuten slaat de clip-hulp over.') }
    else { Meld ('Kopiëren lukte niet: ' + ($uit -replace '^FOUT\|', '')) }
    try { [void](Ververs-AanDeSlag) } catch { }
})
function Voeg-LangeVideoToe {
    if ($script:kopieJob) { Meld 'Er wordt al een video gekopieerd. Wacht even tot die klaar is.'; return }
    $f = New-Object System.Windows.Forms.OpenFileDialog
    $f.Title = 'Kies een lange video of podcast'
    $f.Filter = 'Video (*.mp4;*.mkv;*.mov;*.flv;*.ts)|*.mp4;*.mkv;*.mov;*.flv;*.ts'
    if ($f.ShowDialog($form) -ne 'OK') { return }
    $doelMap = [string]$Inst.OpnameMap
    if (-not $doelMap) { Meld 'Kies eerst bij Instellingen de map met hele opnames.'; return }
    New-Item -ItemType Directory -Force -Path $doelMap | Out-Null
    $ext = [IO.Path]::GetExtension($f.FileName).ToLowerInvariant()
    $tijd = (Get-Item -LiteralPath $f.FileName).LastWriteTime
    do { $naam = $tijd.ToString('yyyy-MM-dd HH-mm-ss', [Globalization.CultureInfo]::InvariantCulture) + $ext; $doel = Join-Path $doelMap $naam; $tijd = $tijd.AddSeconds(1) } while (Test-Path -LiteralPath $doel)
    $script:kopieJob = Start-Job -ArgumentList $f.FileName, $doel -ScriptBlock {
        param($van, $naar)
        try { Copy-Item -LiteralPath $van -Destination ($naar + '.kopie') -ErrorAction Stop; Move-Item -LiteralPath ($naar + '.kopie') -Destination $naar -ErrorAction Stop; 'OK|' + (Split-Path $naar -Leaf) }
        catch { Remove-Item -LiteralPath ($naar + '.kopie') -ErrorAction SilentlyContinue; 'FOUT|' + $_.Exception.Message }
    }
    $kopieTimer.Start()
    Meld 'Kliplab kopieert de video naar je opnamemap. Je krijgt een seintje als hij klaar is. Je kunt Kliplab gewoon blijven gebruiken.'
}
function Heeft-LangeVideo {
    $m = [string]$Inst.OpnameMap
    if (-not $m -or -not (Test-Path -LiteralPath $m)) { return $false }
    return [bool](@(Get-ChildItem -LiteralPath $m -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match $opnamePatroon }).Count)
}
# Staan er al video's klaar (of is er al iets gepost)? Voor de stap "Je video's klaarzetten".
function Heeft-Videos {
    if (-not $script:posterGeladen) { return $false }
    if (@(Get-ChildItem -LiteralPath $VandaagDir -Filter *.mp4 -File -ErrorAction SilentlyContinue).Count) { return $true }
    try { Reload-State; foreach ($v in $script:Done.Values) { if ([string]$v.youtube) { return $true } } } catch { }
    return $false
}
Nieuwe-Stap 'Wat ga je posten?' 'Drie korte vragen. Kliplab past zich aan: de stappen hieronder, de regels en de kleur van je kanaal.' 'Kiezen' $false `
    { $c = Hoofd-Cfg; [bool]($c -and [string]$c.Onderwerp) } { Kies-HoofdSoort }
Nieuwe-Stap 'Jullie kanaal en mappen' 'Kanaalnaam, waar OBS opneemt en waar Kliplab de clips zet.' 'Instellingen' $false `
    { [bool]$Inst.Kanaal -and (Test-Path -LiteralPath ([string]$Inst.OpnameMap)) } { Toon-Pagina 'Instellingen' } { Heeft-Bron @('stream', 'lang') }
Nieuwe-Stap 'Je video''s klaarzetten' 'Zet je video''s (mp4, met een .txt met dezelfde naam voor de tekst) in de map Vandaag posten. Kliplab post ze daarna op je posttijden.' 'Map openen' $false `
    { Heeft-Videos } { if ($script:posterGeladen) { New-Item -ItemType Directory -Force -Path $VandaagDir | Out-Null; Open-Map $VandaagDir }; Ververs-AanDeSlag } { Heeft-Bron @('telefoon', 'ai', 'anderen') }
Nieuwe-Stap 'OBS koppelen' 'Kliplab zoekt OBS, neemt de opnamemap over en stelt de verbinding voor de Live-check in.' 'Koppelen' $false `
    { [bool]$Inst.ObsGekoppeld } { Invoke-ObsKoppelen } { Heeft-Bron @('stream') }
Nieuwe-Stap 'Onderdelen installeren' 'ffmpeg (knippen) en de momenten-zoeker. Gaat vanzelf, eenmalig ongeveer 300 MB.' 'Installeren' $false `
    { [bool](Zoeker-Klaar) } { if (-not $script:zoekerBezig -and -not (Zoeker-Klaar -Opnieuw)) { Start-Zoeker-Installatie }; Toon-Pagina 'Instellingen'; Ververs-Instellingen } { Heeft-Bron @('stream', 'lang') }
Nieuwe-Stap 'Clip-hulp met Windows laten starten' 'Dan maakt Kliplab na elke stream vanzelf clips.' 'Aanzetten' $false `
    { Test-Path -LiteralPath $opstartLnk } { Zet-Opstarten $true; Start-ClipHulp; Ververs-AanDeSlag } { Heeft-Bron @('stream', 'lang') }
Nieuwe-Stap 'Lange video of podcast toevoegen' 'Kies een video van minstens 10 minuten. Kliplab zet hem in je opnamemap en knipt er korte clips uit.' 'Video kiezen' $true `
    { Heeft-LangeVideo } { Voeg-LangeVideoToe } { Heeft-Bron @('lang') }
Nieuwe-Stap 'YouTube koppelen' 'Alleen inloggen bij Google, je browser opent vanzelf.' 'Koppelen' $false `
    { $script:posterGeladen -and (Test-Path -LiteralPath $TokenFile) } { Poster-Doe { Connect-YouTube }; Ververs-AanDeSlag }
Nieuwe-Stap 'Instagram en TikTok koppelen' 'Video''s als Reel op Instagram (ook automatisch) en met een klik naar TikTok.' 'Koppelen' $true `
    { $script:posterGeladen -and (Test-InstaGekoppeld) -and (Test-TikTokGekoppeld) } { Poster-Doe { Invoke-Socials }; Ververs-AanDeSlag }
Nieuwe-Stap 'Automatisch posten' 'Kliplab zet op vaste tijden de volgende video online, ook als het venster dicht is.' 'Aanzetten' $false `
    { $script:posterGeladen -and [bool](Get-AutoTask) } { Poster-Doe { Invoke-AutoKnop }; Ververs-AanDeSlag }
Nieuwe-Stap 'Meldingen op je telefoon' 'Een seintje bij elke post en als er iets misgaat.' 'Instellen' $true `
    { $script:posterGeladen -and [bool]$script:Cfg.TelefoonIngesteld } { Poster-Doe { Show-Telefoon }; Ververs-AanDeSlag }
function Ververs-AanDeSlag {
    $klaar = 0; $nodig = 0; $nodigKlaar = 0; $volgende = $null; $getoond = 0
    # De bronnen van alle kanalen een keer ophalen (niet per stap opnieuw).
    $script:bronCache = $null; $script:bronCache = @(Kanaal-Bronnen)
    foreach ($s in $script:stappen) {
        # Hoort deze stap bij de soort kanalen? Zo niet, dan verdwijnt hij (en telt hij niet mee).
        $zicht = $true
        if ($s.Wanneer) { try { $zicht = [bool](& $s.Wanneer) } catch { $zicht = $true } }
        $s.Kaart.Visible = $zicht
        if (-not $zicht) { continue }
        $getoond++
        $ok = $false
        try { $ok = [bool](& $s.Klaar) } catch { }
        if ($ok) { $klaar++; $s.Punt.Text = [string][char]0x2714; $s.Punt.ForeColor = $cAccent; $s.Knop.Text = 'Opnieuw' }
        else { $s.Punt.Text = [string][char]0x25CB; $s.Punt.ForeColor = $cZacht; $s.Knop.Text = $s.Tekst }
        # De eerstvolgende stap die nog moet, krijgt de opvallende knop: dan zie je meteen waar je verder gaat.
        if (-not $ok -and -not $s.Optioneel -and -not $volgende) { $volgende = $s }
        if (-not $s.Optioneel) { $nodig++; if ($ok) { $nodigKlaar++ } }
    }
    foreach ($s in $script:stappen) {
        if ($s -eq $volgende) { $s.Knop.BackColor = $cAccent; $s.Knop.ForeColor = $cAchter; $s.Knop.FlatAppearance.BorderSize = 0; $s.Punt.ForeColor = $cCyaan }
        else { $s.Knop.BackColor = $cKaart2; $s.Knop.ForeColor = $cTekst; $s.Knop.FlatAppearance.BorderSize = 1 }
    }
    $klaarTekst = $(if (Heeft-Bron @('stream')) { 'Klaar om te streamen' } else { 'Klaar om te posten' })
    $lStapKop.Text = $(if ($nodigKlaar -eq $nodig) { $klaarTekst } else { 'Aan de slag  (' + $klaar + ' van ' + $getoond + ')' })
    $navKnoppen['Aan de slag'].Visible = ($nodigKlaar -ne $nodig)
    $script:bronCache = $null
    return ($nodigKlaar -eq $nodig)
}

# ===== Instellingen =====
$pInst = Nieuwe-Pagina 'Instellingen'
[void](Kopregel $pInst $(if ($eersteKeer) { 'Welkom bij Kliplab! Vul dit een keer in.' } else { 'Jullie gegevens, mappen en onderdelen' }) 'Instellingen')
# Drie kaarten onder elkaar in een vlak dat als geheel scrolt. Invoervakken rekken mee met het venster.
$instRol = Scroll-Vlak $pInst 1
$instRol.Padding = '0,0,8,16'
$kInstKanaal = Kaart 'Jullie kanaal' -Kolommen 2
$kInstMappen = Kaart 'Mappen en programma''s' -Kolommen 2
$kInstViraal = Kaart 'Clip-recept: zo maakt Kliplab elke nieuwe clip' -Kolommen 2   # staat op de pagina Viraal
$kInstZoeker = Kaart 'Onderdelen (ffmpeg en momenten-zoeker)'
$script:velden = @{}
$script:veldTip = New-Object System.Windows.Forms.ToolTip
function Kies-Map([string]$sleutel) {
    $d = New-Object System.Windows.Forms.FolderBrowserDialog
    $d.SelectedPath = $velden[$sleutel].Text
    if ($d.ShowDialog() -eq 'OK') { $velden[$sleutel].Text = $d.SelectedPath }
}
$script:veldDelen = @{}   # label, uitleg, invoervak en knop per veld (om velden te kunnen verbergen)
function Veld($kaart, [string]$sleutel, [string]$label, [string]$uitleg, [bool]$map) {
    $delen = @()
    $l = Label-Maak $label $fVet $cTekst; $l.Margin = '0,6,0,2'; [void](Regel $kaart $l); $delen += $l
    if ($uitleg) { $u = Label-Maak $uitleg $fKlein $cZacht; $u.Margin = '0,0,0,4'; [void](Regel $kaart $u); $delen += $u }
    $t = New-Object System.Windows.Forms.TextBox
    $t.ForeColor = $cTekst; $t.Font = $fBasis; Mooi-Invoer $t
    $t.Anchor = 'Left,Right'; $t.Margin = '12,12,24,20'
    $velden[$sleutel] = $t
    if ($map) {
        # Geen knop Bladeren meer: dubbelklik in het vak kiest een map (typen of plakken kan ook).
        $t.Tag = $sleutel
        $t.Add_DoubleClick({ param($s, $e) try { Kies-Map ([string]$s.Tag) } catch { Meld ('Map kiezen lukte niet: ' + $_.Exception.Message) } })
        try { $veldTip.SetToolTip($t, 'Dubbelklik om een map te kiezen') } catch { }
    }
    [void](Regel $kaart $t); $delen += $t   # over de hele breedte (met -Los bleef het vak 100 pixels smal)
    $veldDelen[$sleutel] = $delen
}
Veld $kInstKanaal 'Namen' 'Jullie namen' 'Voor de begroeting, bijvoorbeeld "Sam & Lisa".' $false
Veld $kInstKanaal 'OndertitelNamen' 'Namen in ondertitels' 'Medespelers, kijkers en bijnamen, met een komma ertussen. Verstaat Kliplab iets steeds verkeerd? Zet er dan "fout = goed" bij, zoals "Tarek = Tadek". Bij het keuren typen kan ook: "het is Tadek, niet Tarek".' $false
Veld $kInstKanaal 'Kanaal' 'Kanaalnaam' 'Je Twitch-naam, zonder @. Komt als @naam en #naam bij je clips.' $false
Veld $kInstKanaal 'Omschrijving' 'Over jullie stream' 'Een zin voor de AI die de teksten schrijft, bijvoorbeeld "een gezellige gamestream met vrienden".' $false
Veld $kInstKanaal 'Hashtags' 'Vaste hashtags' 'Komen onder elke clip als de AI geen tekst maakt, bijvoorbeeld #gaming #twitch.' $false
Veld $kInstKanaal 'Doelgroep' 'Voor wie zijn je clips?' 'Wie moet stoppen met scrollen? Bijvoorbeeld "Nederlandse gamers die Arma Reforger spelen". De AI schrijft de tekst dan zo dat die kijker ziet dat de clip voor hem is.' $false
Veld $kInstKanaal 'Zoekwoorden' 'Woorden waarop je kijkers zoeken' 'Met een komma ertussen, bijvoorbeeld "arma reforger nederlands, grappige game momenten". De AI gebruikt ze alleen als ze bij de clip passen.' $false
Veld $kInstKanaal 'Games' 'Games die je speelt' 'Gescheiden door komma. Hiermee sorteer je clips per game.' $false
$script:chkWatermerk = Nieuw-Vinkje 'Kanaalnaam in beeld zetten (@kanaal onderin elke staande clip)' $cTekst
[void](Regel $kInstKanaal $chkWatermerk)
Veld $kInstMappen 'OpnameMap' 'Map met hele opnames' 'Waar OBS je streams opslaat. Dubbelklik in een mapvak om een map te kiezen.' $true
Veld $kInstMappen 'SocialsMap' 'Map Clips voor socials' 'Staande clips, Vandaag posten en de kluis met geposte clips.' $true
# De andere mappen staan goed in de Kliplab-map; alleen tonen als je ze zelf wilt kiezen.
$script:chkMappen = Nieuw-Vinkje 'Andere mappen zelf kiezen (AI-clips, F9-clips, werkbestanden, OBS-programma)' $cZacht
[void](Regel $kInstMappen $chkMappen)
Veld $kInstMappen 'AiMap' 'Map voor AI-clips' 'Hier komen de geknipte momenten.' $true
Veld $kInstMappen 'F9Map' 'Map voor eigen clips (F9)' '' $true
Veld $kInstMappen 'DataMap' 'Map voor Kliplab-gegevens' 'Geluid, kniplijsten en het logboek.' $true
Veld $kInstMappen 'ObsPad' 'OBS-programma' 'Meestal C:\Program Files\obs-studio\bin\64bit\obs64.exe' $false
function Toon-AndereMappen([bool]$aan) {
    foreach ($k in 'AiMap', 'F9Map', 'DataMap', 'ObsPad') { foreach ($c in $veldDelen[$k]) { $c.Visible = $aan } }
}
$chkMappen.Add_CheckedChanged({ Toon-AndereMappen $chkMappen.Checked })
Toon-AndereMappen $false
$script:lRecept = Label-Maak '' $fVet $cAccent; $lRecept.Margin = '0,0,0,6'
[void](Regel $kInstViraal $lRecept)
$lVU = Label-Maak 'TikTok, Shorts en Reels laten een clip vooral zien als kijkers in de eerste seconden blijven en hem afkijken.' $fKlein $cZacht
[void](Regel $kInstViraal $lVU)
$script:chkSterk = Nieuw-Vinkje 'Sterke start: de clip begint bij de actie (bij een laat hoogtepunt eerst 2 seconden daarvan) en duurt zo lang als het moment nodig heeft' $cTekst
[void](Regel $kInstViraal $chkSterk)
[void](Regel $kInstViraal (Label-Maak 'Langste clip' $fKlein $cZacht))
$script:LengteKeuzes = [ordered]@{
    '35' = 'Hoogstens 35 seconden'
    '45' = 'Hoogstens 45 seconden'
    '60' = 'Hoogstens 60 seconden (standaard): alleen zo lang als het gesprek rond het moment doorloopt'
}
$script:cmbLengte = Nieuwe-Keuze
$cmbLengte.Font = $fBasis; $cmbLengte.Width = 640; $cmbLengte.Margin = '0,0,0,8'
[void]$cmbLengte.Items.AddRange(@($LengteKeuzes.Values))
[void](Regel $kInstViraal $cmbLengte)
function Gekozen-Lengte { if ($cmbLengte.SelectedIndex -ge 0) { return [int](@($LengteKeuzes.Keys)[$cmbLengte.SelectedIndex]) } else { return 60 } }
$script:chkHook = Nieuw-Vinkje 'Hooktekst groot in beeld in de eerste 3 seconden (met een Claude-sleutel bedacht door Claude, anders de titel)' $cTekst
[void](Regel $kInstViraal $chkHook)
$script:chkChat = Nieuw-Vinkje 'Chatbericht in beeld: reageer je op je Twitch-chat, dan staat dat bericht met de naam van de kijker in de clip (Kliplab leest de chat mee als je live bent)' $cTekst
[void](Regel $kInstViraal $chkChat)
$script:chkOnder = Nieuw-Vinkje 'Ondertitels in beeld, woord voor woord (op deze pc, eenmalig ongeveer 3 GB download)' $cTekst
[void](Regel $kInstViraal $chkOnder)
$script:chkZoom = Nieuw-Vinkje 'Auto-zoom: op het hoogtepunt zoomt het spelbeeld even in (1 van de 5 clips zonder, om te vergelijken)' $cTekst
[void](Regel $kInstViraal $chkZoom)
$script:chkStiltes = Nieuw-Vinkje 'Dode stukken eruit: een lange stilte waarin ook het beeld stilstaat wordt uit de clip geknipt' $cTekst
[void](Regel $kInstViraal $chkStiltes)
$script:chkPro = Nieuw-Vinkje 'Pro-bewerking bij elke nieuwe clip: webcam-zoom op je reactie, glijdende zooms, geluidseffecten, voortgangsbalk (anders alleen via Clips > Aanpassen)' $cTekst
[void](Regel $kInstViraal $chkPro)
# Echte reacties van kijkers: Claude gebruikt hun woorden in de hooktekst (Lees-KijkersReacties in maak-staand.ps1).
function Open-KijkersReacties {
    $p = Join-Path $cfgMap 'kijkersreacties.txt'
    try {
        if (-not (Test-Path -LiteralPath $p)) {
            New-Item -ItemType Directory -Force -Path $cfgMap | Out-Null
            [IO.File]::WriteAllLines($p, [string[]]@(
                '# Plak hieronder echte reacties van je kijkers, een per regel (10 is genoeg, de laatste 20 tellen mee).',
                '# Kliplab gebruikt hun woorden in de hooktekst. Dit werkt alleen met een Claude-sleutel: de reacties gaan dan mee naar Claude.',
                '# Namen (@iemand) en links haalt Kliplab er zelf uit. Regels die met # beginnen tellen niet mee.', ''), (New-Object System.Text.UTF8Encoding($true)))
        }
        Start-Process notepad.exe -ArgumentList ('"' + $p + '"')
    } catch { Meld ('Het bestand met reacties openen lukte niet: ' + $_.Exception.Message) }
}
# Clipstijl: hoe de staande clips eruitzien (technieken van grote gaming-clipaccounts, maak-staand.ps1).
[void](Regel $kInstViraal (Label-Maak 'Clipstijl' $fKlein $cZacht))
$script:StijlKeuzes = [ordered]@{
    automatisch = 'Automatisch: per game de passende stijl, en leren wat werkt'
    reactie     = 'Reactie: grote ondertitels, webcam zoomt in op het hoogtepunt'
    chaos       = 'Chaos: neon-ondertitels, glijdende zoom, webcam-zoom of slow motion, bas'
    filmisch    = 'Filmisch: rustig, zwarte balken, kleine ondertitels'
    klassiek    = 'Klassiek: zoals Kliplab clips maakte voor versie 1.15'
}
$script:cmbStijl = Nieuwe-Keuze
$cmbStijl.Font = $fBasis; $cmbStijl.Width = 520; $cmbStijl.Margin = '0,0,0,8'
[void]$cmbStijl.Items.AddRange(@($StijlKeuzes.Values))
[void](Regel $kInstViraal $cmbStijl)
Veld $kInstViraal 'MinScore' 'Minimale viraal-score' 'Elke clip krijgt een score van 0 tot 100. Lager dan dit, of label Zwak (onder 45), gaat niet vanzelf online (wel met de hand of na goedkeuren op je telefoon). 0 = alles posten.' $false

$script:lZoeker = Regel $kInstZoeker (Label-Maak '' $fBasis $cZacht)
$script:balkZoeker = Regel $kInstZoeker (Bezig-Balk)   # beweegt tijdens het installeren
$script:kZoeker = Knop 'Installeren' 'gewoon' { Start-Zoeker-Installatie; Ververs-Instellingen }   # alleen te zien als er iets ontbreekt
[void](Regel $kInstZoeker (Knoppenrij @($kZoeker)))
$kInstAccount = Kaart 'Kliplab-account'
$script:lAccount = Regel $kInstAccount (Label-Maak '' $fBasis $cZacht)
$kUitloggen = Knop 'Uitloggen' 'gewoon' {
    if (-not (Vraag 'Uitloggen? De volgende keer dat je Kliplab opent, log je opnieuw in met je wachtwoord en de code uit je authenticator-app.')) { return }
    Kliplab-Uitloggen
    $script:herstart = $true; $form.Close()
}
[void](Regel $kInstAccount (Knoppenrij @($kUitloggen)))
function Ververs-Account {
    $e = Kliplab-AccountEmail
    if ($e) { $lAccount.Text = 'Ingelogd als ' + $e + '. Beveiligd met tweestapsverificatie (authenticator-app).'; $kUitloggen.Visible = $true }
    else { $lAccount.Text = 'Nog geen account op deze pc. Zodra de Kliplab-server accounts aanbiedt, vraagt Kliplab je er een te maken.'; $kUitloggen.Visible = $false }
}
Ververs-Account
# Koppelingen: alles wat met je accounts bij YouTube, Instagram, TikTok en je telefoon te maken heeft.
$kInstKoppel = Kaart 'Koppelingen'
$script:lKoppel = Regel $kInstKoppel (Label-Maak '' $fBasis $cZacht)
$script:menuKoppel = Nieuw-Menu
[void](Menu-Item $menuKoppel 'YouTube koppelen' { Poster-Doe { Connect-YouTube; Refresh-List }; Ververs-Koppelingen })
[void](Menu-Item $menuKoppel 'Instagram en TikTok koppelen' { Poster-Doe { Invoke-Socials }; Ververs-Koppelingen })
[void](Menu-Item $menuKoppel 'Twitch-clips' { Poster-Doe { Show-Twitch }; Ververs-Koppelingen })
[void](Menu-Item $menuKoppel 'Meldingen op je telefoon' { Poster-Doe { Show-Telefoon }; Ververs-Koppelingen })
[void](Menu-Item $menuKoppel 'Clips keuren op je telefoon' { Poster-Doe { Show-TelefoonKeuren }; Ververs-Koppelingen })
[void](Menu-Item $menuKoppel 'Verhaal op Instagram' { Poster-Doe { Show-Verhaal }; Ververs-Koppelingen })
[void](Menu-Item $menuKoppel 'Posttijden en regels' { Poster-Doe { Invoke-InstellingenKnop }; Ververs-KanaalKleur })
[void](Regel $kInstKoppel (Knoppenrij @((Menu-Knop 'Koppelingen' $menuKoppel))))
function Ververs-Koppelingen {
    if (-not $script:posterGeladen) { $lKoppel.Text = 'Posten werkt nu niet: ' + $script:posterFout; return }
    try {
        $yt = $(if (Test-Path -LiteralPath $TokenFile) { 'gekoppeld' } else { 'nog niet gekoppeld' })
        $ig = $(if (Test-InstaGekoppeld) { 'gekoppeld' } else { 'nog niet gekoppeld' })
        $tt = $(if (Test-TikTokGekoppeld) { 'gekoppeld' } else { 'nog niet gekoppeld (clips zelf uploaden)' })
        $tel = $(if ($script:Cfg.TelefoonIngesteld) { 'aan' } else { 'nog niet ingesteld' })
        $tw = $(if (Test-TwitchAuto) { 'gekoppeld, clips gaan vanzelf' } elseif (Test-TwitchGekoppeld) { 'gekoppeld, vanzelf staat uit' } else { 'nog niet gekoppeld' })
        $tijden = (@($script:Cfg.Tijden) -join ', ')
        # Meerdere kanalen: laten zien voor welk kanaal deze koppelingen zijn (wisselen kan bij Clips).
        $kop = ''
        if (@(Get-Kanalen).Count -gt 1) { $kop = ('Kanaal: {0}  (ander kanaal kiezen kan bij Clips)' -f (Get-KanaalTekst)) + "`r`n" }
        $lKoppel.Text = $kop + ('YouTube: {0}' -f $yt) + "`r`n" + ('Instagram: {0}' -f $ig) + "`r`n" + ('TikTok: {0}' -f $tt) + "`r`n" + ('Twitch-clips: {0}' -f $tw) + "`r`n" +
            ('Meldingen op je telefoon: {0}' -f $tel) + "`r`n" + ('Clips keuren op je telefoon: {0}' -f (Get-TelefoonTekst)) + "`r`n" + ('Verhaal op Instagram: {0}' -f (Get-VerhaalTekst)) + "`r`n" + ('Posttijden: {0}' -f $tijden)
    } catch { $lKoppel.Text = '' }
}
# Privélijst: wat niet vanzelf online mag. De woorden zelf staan hier niet (dit scherm kan in je stream te zien zijn).
$kInstPrive = Kaart 'Privélijst'
$script:lPrive = Regel $kInstPrive (Label-Maak '' $fBasis $cZacht)
[void](Regel $kInstPrive (Knoppenrij @((Knop 'Privélijst aanpassen' 'gewoon' { Poster-Doe { Show-Privelijst; Refresh-List }; Ververs-Prive }))))
function Ververs-Prive {
    if (-not $script:posterGeladen) { $lPrive.Text = ''; return }
    try { $lPrive.Text = 'Namen, woorden en onderwerpen die niet vanzelf online mogen. Kliplab controleert wat er gezegd wordt, de titel en de hooktekst.' + "`r`n" + 'Nu: ' + (Get-PriveTekst) + '.' } catch { $lPrive.Text = [string]$_.Exception.Message }
}
# Deze pc: clip-hulp met Windows starten, en opslag en logboek bekijken.
$kInstPc = Kaart 'Deze pc'
$script:chkOpstart = Nieuw-Vinkje 'Clip-hulp vanzelf starten met de computer (dan maakt Kliplab na elke stream clips)' $cTekst
$chkOpstart.Checked = (Test-Path -LiteralPath $opstartLnk)
$chkOpstart.Add_Click({ try { Zet-Opstarten $chkOpstart.Checked } catch { Meld ('Dat lukte niet: ' + $_.Exception.Message) } })
[void](Regel $kInstPc $chkOpstart)
$script:chkBeweging = Nieuw-Vinkje 'Beweging en animaties (zet dit uit als Kliplab op deze pc traag aanvoelt)' $cTekst
$chkBeweging.Checked = [bool]$script:Bw.Aan
$chkBeweging.Add_Click({ try { Zet-Beweging $chkBeweging.Checked } catch { Meld ('Dat lukte niet: ' + $_.Exception.Message) } })
[void](Regel $kInstPc $chkBeweging)
# Vanzelf bijwerken: de clip-hulp doet het, nooit tijdens een stream, opname of terwijl er gepost wordt (bijwerken.ps1).
function Zet-VanzelfBijwerken([bool]$aan) { $Inst.VanzelfBijwerken = $aan; Bewaar-Instellingen $Inst }
$script:chkVanzelf = Nieuw-Vinkje 'Kliplab vanzelf bijwerken (nooit tijdens een stream of opname, of terwijl er gepost wordt)' $cTekst
$chkVanzelf.Checked = ($Inst.VanzelfBijwerken -ne $false)
$chkVanzelf.Add_Click({ try { Zet-VanzelfBijwerken $chkVanzelf.Checked } catch { Meld ('Dat lukte niet: ' + $_.Exception.Message) } })
[void](Regel $kInstPc $chkVanzelf)
# Spraakcommando: het vinkje wordt meteen bewaard; de clip-hulp doet de rest.
. (Join-Path $app 'spraak.ps1')
function Zet-SpraakClip([bool]$aan) { $Inst.SpraakClip = $aan; $n = Lees-Instellingen; $n.SpraakClip = $aan; Bewaar-Instellingen $n; Ververs-Spraak }
function Ververs-Spraak { $lSpraak.Text = Spraak-Tekst $hulp ([bool]$chkSpraak.Checked) }
$script:chkSpraak = Nieuw-Vinkje 'Spraakcommando: zeg tijdens je stream "Kliplab, clip dat" en de laatste 30 seconden worden een clip' $cTekst
$chkSpraak.Checked = [bool]$Inst.SpraakClip
[void](Regel $kInstPc $chkSpraak)
$script:lSpraak = Regel $kInstPc (Label-Maak '' $fKlein $cZacht)
$chkSpraak.Add_Click({ try { Zet-SpraakClip $chkSpraak.Checked } catch { Meld ('Dat lukte niet: ' + $_.Exception.Message) } })
Ververs-Spraak
# Onderhoud: wat je zelden nodig hebt, in een menu.
$script:menuOnderhoud = Nieuw-Menu
[void](Menu-Item $menuOnderhoud 'Opslag bekijken (opnames die weg kunnen)' { Toon-Pagina 'Opslag' })
[void](Menu-Item $menuOnderhoud 'Logboek' { Toon-Pagina 'Logboek' })
[void](Menu-Item $menuOnderhoud 'Reacties van kijkers (voor je hookteksten)' { Open-KijkersReacties })
[void](Menu-Item $menuOnderhoud 'Kliplab-map openen' { Open-Map (Kliplab-Hoofdmap) })
[void](Menu-Item $menuOnderhoud 'Alle clipbestanden (mappen, kluis, prullenbak)' { Toon-Pagina 'Clips' })
[void](Menu-Item $menuOnderhoud '-' $null)
[void](Menu-Item $menuOnderhoud 'Nieuwe versie zoeken' { Zoek-UpdateNu })
[void](Menu-Item $menuOnderhoud 'OBS opnieuw koppelen' { Invoke-ObsKoppelen })
[void](Menu-Item $menuOnderhoud 'Microfoons apart opnemen (wie praat er)' { Stel-MicrofoonsIn })
[void](Menu-Item $menuOnderhoud 'Onderdelen opnieuw installeren (ongeveer 300 MB)' { Start-Zoeker-Installatie; Ververs-Instellingen })
[void](Regel $kInstPc (Knoppenrij @((Menu-Knop 'Onderhoud' $menuOnderhoud))))
foreach ($k in $kInstKanaal, $kInstPrive, $kInstKoppel, $kInstMappen, $kInstPc, $kInstZoeker, $kInstAccount) { [void](Regel $instRol $k) }

$kOpslaan = Knop 'Opslaan' 'hoofd' {
    $n = Standaard-Instellingen
    foreach ($k in @($velden.Keys)) { $n[$k] = $velden[$k].Text.Trim() }
    $n.Games = @($velden['Games'].Text.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $n.Kanaal = $n.Kanaal.TrimStart('@', '#')
    $n.Watermerk = [bool]$chkWatermerk.Checked
    $n.SterkeStart = [bool]$chkSterk.Checked; $n.Hooktekst = [bool]$chkHook.Checked; $n.Ondertitels = [bool]$chkOnder.Checked; $n.AutoZoom = [bool]$chkZoom.Checked
    $n.ClipStijl = $(if ($cmbStijl.SelectedIndex -ge 0) { @($StijlKeuzes.Keys)[$cmbStijl.SelectedIndex] } else { 'automatisch' })
    $n.StiltesKnippen = [bool]$chkStiltes.Checked; $n.ChatHook = [bool]$chkChat.Checked
    $n.LangsteClip = Gekozen-Lengte
    $n.ProBewerking = [bool]$chkPro.Checked
    $ms = 0
    if (-not [int]::TryParse(([string]$n.MinScore).Trim(), [ref]$ms) -or $ms -lt 0 -or $ms -gt 100) { Meld 'Vul bij Minimale viraal-score een getal van 0 tot 100 in.'; return }
    $n.MinScore = $ms
    # Instellingen die niet op deze pagina staan, blijven zoals ze waren.
    # (Ook NamenOmgezet, Venster en UpdateOvergeslagen: die gingen voor 1.18.0 bij elke keer Opslaan verloren.)
    foreach ($k in 'OndertitelModel', 'MicSporen', 'MomentenLuisteren', 'ClaudeModel', 'OpnieuwGevraagd', 'ObsGekoppeld', 'HookSoort', 'Opmaak', 'BeeldKijken', 'Animaties', 'NamenOmgezet', 'Venster', 'UpdateOvergeslagen', 'VanzelfBijwerken', 'SpraakClip') { $n[$k] = $Inst[$k] }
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
$kOpslaan.Margin = '8,8,0,0'
[void](Regel $instRol $kOpslaan -Los)

function Vul-Velden {
    foreach ($k in @($velden.Keys)) {
        if ($k -eq 'Games') { $velden[$k].Text = (@($Inst.Games) -join ', ') } else { $velden[$k].Text = [string]$Inst[$k] }
    }
    $chkWatermerk.Checked = [bool]$Inst.Watermerk
    $chkSterk.Checked = [bool]$Inst.SterkeStart; $chkHook.Checked = [bool]$Inst.Hooktekst; $chkOnder.Checked = [bool]$Inst.Ondertitels; $chkZoom.Checked = [bool]$Inst.AutoZoom
    $si = [array]::IndexOf(@($StijlKeuzes.Keys), ([string]$Inst.ClipStijl).ToLower()); if ($si -lt 0) { $si = 0 }
    $cmbStijl.SelectedIndex = $si
    $li = [array]::IndexOf(@($LengteKeuzes.Keys), [string]$Inst.LangsteClip); if ($li -lt 0) { $li = $LengteKeuzes.Count - 1 }
    $cmbLengte.SelectedIndex = $li
    $chkStiltes.Checked = [bool]$Inst.StiltesKnippen; $chkChat.Checked = [bool]$Inst.ChatHook
    $chkPro.Checked = [bool]$Inst.ProBewerking
    # Wijkt een van de andere mappen af van de standaard, laat ze dan meteen zien.
    $std = Standaard-Instellingen
    $chkMappen.Checked = [bool](@('AiMap', 'F9Map', 'DataMap', 'ObsPad') | Where-Object { [string]$Inst[$_] -and [string]$Inst[$_] -ne [string]$std[$_] })
}
Vul-Velden
function Ververs-Instellingen {
    Ververs-Koppelingen; Ververs-Prive; Ververs-Spraak
    try { $chkOpstart.Checked = (Test-Path -LiteralPath $opstartLnk) } catch { }
    $st = Zoeker-Installatie-Status
    $balkZoeker.Visible = ($st -like 'STAP*')
    if ($script:zoekerBezig -or $st -like 'STAP*') {
        if ($st -like 'KLAAR*' -or $st -like 'MISLUKT*') { $script:zoekerBezig = $false; [void](Zoeker-Klaar -Opnieuw) }
    }
    if ($st -like 'STAP*') {
        $lZoeker.Text = 'Bezig met installeren: ' + $st.Substring(5).Trim() + "`r`nJe kunt Kliplab gewoon blijven gebruiken."
        $lZoeker.ForeColor = $cTekst; $kZoeker.Enabled = $false; return
    }
    $kZoeker.Enabled = $true
    if (Zoeker-Klaar) {
        $lZoeker.Text = 'Geinstalleerd en klaar. Kliplab zoekt zelf de leukste momenten na elke stream.' + "`r`nffmpeg: " + $script:ffmpegPad + $(if ($script:zoekerPython) { "`r`nPython: " + $script:zoekerPython } else { '' })
        $lZoeker.ForeColor = $cAccent; $kZoeker.Text = 'Opnieuw installeren'; $kZoeker.Visible = $false   # opnieuw: Instellingen > Onderhoud
        if ($st -like 'KLAAR*' -and $script:hulpNaZoeker -ne $true) {
            $script:hulpNaZoeker = $true
            if (Clip-Hulp-Draait) { Stop-ClipHulp; Start-Sleep -Seconds 1 }
            Start-ClipHulp
        }
    } else {
        $tekst = 'Nog niet geïnstalleerd. Nodig om clips te maken. Kliplab installeert ffmpeg, Python en de momenten-zoeker (internet nodig, ongeveer 300 MB).'
        if ($st -like 'MISLUKT*') { $tekst = $st + "`r`nProbeer het opnieuw. Details: " + $zoekerLog }
        $lZoeker.Text = $tekst; $lZoeker.ForeColor = $cRood; $kZoeker.Text = 'Installeren'; $kZoeker.Visible = $true
    }
}

# ===== Viraal =====
# Alles om clips viraal te laten gaan op een plek (1.20.0): het clip-recept (hoe Kliplab elke nieuwe clip maakt),
# wat Kliplab uit je cijfers geleerd heeft, de populaire Shorts van je games en je clips op viraal-score.
# Werkt zonder Claude: alles hier komt uit Kliplab zelf (viraal.py, geleerd.json, de wachtrij).
$pViraal = Nieuwe-Pagina 'Viraal'
[void](Kopregel $pViraal 'Alles om je clips viraal te laten gaan, op een plek' 'Viraal')
$script:viraalRol = Scroll-Vlak $pViraal 1
$viraalRol.Padding = '0,0,8,16'
# 1. Clip-recept: de kaart met de viraal-instellingen (gemaakt bij Instellingen hierboven) staat hier.
$script:ViraalVinkjes = @($chkSterk, $chkHook, $chkChat, $chkOnder, $chkZoom, $chkStiltes, $chkPro)
function Ververs-Recept {
    $aan = @($ViraalVinkjes | Where-Object { $_.Checked }).Count
    $si = [Math]::Max(0, $cmbStijl.SelectedIndex)
    $stijl = (([string]@($StijlKeuzes.Values)[$si]) -split ':')[0]
    $lRecept.Text = ('{0} van de {1} viraal-functies staan aan. Clipstijl: {2}. Minimale viraal-score: {3}.' -f $aan, $ViraalVinkjes.Count, $stijl, $velden['MinScore'].Text.Trim())
}
# Het recept wordt meteen bewaard (geen Opslaan-knop): na een wijziging wacht Kliplab even (je kunt nog doortypen
# bij de minimale score) en bewaart dan. Alleen als de pagina Viraal open is: Opslaan bij Instellingen bewaart ook het recept.
$script:receptKlok = New-Object System.Windows.Forms.Timer
$receptKlok.Interval = 700
$receptKlok.Add_Tick({ $receptKlok.Stop(); try { if (Bewaar-Recept -Stil) { $lReceptKlaar.Text = 'Bewaard om ' + (Get-Date -Format 'HH:mm') + '. Elke nieuwe clip krijgt dit recept.' } } catch { } })
function Recept-Gewijzigd {
    Ververs-Recept
    if ($script:receptVullen -or $script:huidigePagina -ne 'Viraal') { return }
    $receptKlok.Stop(); $receptKlok.Start()
}
$script:receptVullen = $false
foreach ($v in $ViraalVinkjes) { $v.Add_CheckedChanged({ Recept-Gewijzigd }) }
$cmbStijl.Add_SelectedIndexChanged({ Recept-Gewijzigd })
$cmbLengte.Add_SelectedIndexChanged({ Recept-Gewijzigd })
$velden['MinScore'].Add_TextChanged({ Recept-Gewijzigd })
# Alleen het recept bewaren (de rest van Instellingen blijft zoals hij in het bestand staat). Kliplab hoeft
# niet opnieuw te starten: de clip-hulp leest de instellingen bij elke nieuwe clip, de wachtrij via Zet-MinScore.
$script:ReceptSleutels = @('SterkeStart', 'Hooktekst', 'ChatHook', 'Ondertitels', 'AutoZoom', 'ClipStijl', 'StiltesKnippen', 'ProBewerking', 'MinScore', 'LangsteClip')
function Bewaar-Recept([switch]$Stil) {
    $ms = 0
    if (-not [int]::TryParse(([string]$velden['MinScore'].Text).Trim(), [ref]$ms) -or $ms -lt 0 -or $ms -gt 100) {
        if ($Stil) { $lReceptKlaar.Text = 'Niet bewaard: vul bij Minimale viraal-score een getal van 0 tot 100 in.'; return $false }
        Meld 'Vul bij Minimale viraal-score een getal van 0 tot 100 in.'; return $false
    }
    $n = Lees-Instellingen
    $n.SterkeStart = [bool]$chkSterk.Checked; $n.Hooktekst = [bool]$chkHook.Checked; $n.Ondertitels = [bool]$chkOnder.Checked; $n.AutoZoom = [bool]$chkZoom.Checked
    $n.ClipStijl = $(if ($cmbStijl.SelectedIndex -ge 0) { @($StijlKeuzes.Keys)[$cmbStijl.SelectedIndex] } else { 'automatisch' })
    $n.StiltesKnippen = [bool]$chkStiltes.Checked; $n.ChatHook = [bool]$chkChat.Checked; $n.ProBewerking = [bool]$chkPro.Checked; $n.MinScore = $ms; $n.LangsteClip = Gekozen-Lengte
    try { Bewaar-Instellingen $n } catch { Meld ('Opslaan lukte niet: ' + $_.Exception.Message); return $false }
    foreach ($k in $ReceptSleutels) { $Inst[$k] = $n[$k] }
    Zet-MinScore $ms
    Ververs-Recept
    return $true
}
$script:lReceptKlaar = Regel $kInstViraal (Label-Maak 'Wijzigingen worden meteen bewaard en gelden voor nieuwe clips. Clips die al klaarstaan krijgen het recept via Clips > Hele wachtrij > Alle oude clips opnieuw maken.' $fKlein $cZacht)

# 1. Wat werkt bij jouw kijkers: Kliplab leert van de views op Instagram en YouTube (een keer per week vanzelf).
$kViraalLeer = Kaart 'Wat werkt bij jouw kijkers'
$script:lViraalLeer = Regel $kViraalLeer (Label-Maak '' $fBasis $cTekst)
$script:lViraalTijd = Regel $kViraalLeer (Label-Maak '' $fBasis $cZacht)
[void](Regel $kViraalLeer (Knoppenrij @(
    (Knop 'Cijfers nu ophalen' 'gewoon' { Poster-Doe { Show-Cijfers }; try { Ververs-Viraal } catch { } })
)))
# 3. Populaire Shorts van jouw games (titels en lengte; Kliplab gebruikt ze als voorbeeld voor de hooktekst).
$kViraalTrend = Kaart 'Populaire Shorts van jouw games'
$script:lViraalTrend = Regel $kViraalTrend (Label-Maak '' $fBasis $cTekst)

# (De lijst "Je clips op viraal-score" is weg: de score staat als kolom bij Clips, met dezelfde knoppen.)
foreach ($k in $kViraalLeer, $kInstViraal, $kViraalTrend) { [void](Regel $viraalRol $k) }

function Ververs-Viraal {
    Ververs-Recept
    $lt = (Geleerd-Tekst) -replace '\s*Meer bij Viraal > Cijfers nu ophalen\.$', ''
    # De conclusie over Instagram: pak je views, en met gesprekken of met actie?
    # Haalt de nieuwe bewerking (1.22 en later) meer views dan de oude? En de conclusie over Instagram.
    if ($script:posterGeladen) { try { $gi = Lees-GeleerdBestand; if ($gi -and $gi.bewerking) { $lt = 'Oude tegen nieuwe bewerking (' + [string]$gi.bewerking.datum + '): ' + (@($gi.bewerking.conclusie) -join ' ') + "`r`n`r`n" + $lt } } catch { } }
    if ($script:posterGeladen) { try { $gi = Lees-GeleerdBestand; if ($gi -and $gi.instagram) { $lt = 'Instagram (' + [string]$gi.instagram.datum + '): ' + (@($gi.instagram.conclusie) -join ' ') + "`r`n`r`n" + $lt } } catch { } }
    # Hoe lang kijken ze, waar gaat het mis, wie kijkt er en welke opening werkt (leren.ps1).
    if ($script:posterGeladen) {
        try {
            $gi = Lees-GeleerdBestand; $deel = @()
            # Welke clips brengen mensen naar je stream? (doorkliks.ps1)
            if ($gi -and $gi.stream -and @($gi.stream.regels).Count) { $deel += (@($gi.stream.regels) -join "`r`n") }
            if ($gi -and $gi.kijkgedrag -and @($gi.kijkgedrag.regels).Count) {
                $deel += 'Hoe lang kijken ze? ' + (@($gi.kijkgedrag.regels) -join ' ')
                $lc = @(@($gi.kijkgedrag.clips) | Where-Object { $_ } | Select-Object -First 4 | ForEach-Object { '- ' + [string]$_.titel + ' (' + [string]$_.platform + '): ' + [string]$_.tekst })
                if ($lc.Count) { $deel += 'Je laatste clips:' + "`r`n" + ($lc -join "`r`n") }
            }
            if ($gi -and $gi.publiek -and @($gi.publiek.regels).Count) { $deel += 'Wie kijkt er? ' + (@($gi.publiek.regels) -join ' ') }
            if ($gi -and $gi.slim) { $deel += (@(Leer-Tekst $gi.slim) -join "`r`n") }
            if ($deel.Count) { $lt = ($deel -join "`r`n`r`n") + "`r`n`r`n" + $lt }
        } catch { }
    }
    # Wat je bij het keuren typte (telefoon-geleerd.json).
    if ($script:posterGeladen) { try { $wr = Wens-Regel (Get-Content -LiteralPath (Join-Path $script:TelefoonMap 'telefoon-geleerd.json') -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json); if ($wr) { $lt += "`r`n`r`n" + $wr } } catch { } }
    $lViraalLeer.Text = $lt
    $tijd = ''
    if ($script:posterGeladen) {
        try {
            $bt = Get-BesteTijd
            if ($bt -and [string]$script:Cfg.BesteTijd -eq $bt) { $tijd = 'Beste posttijd uit je cijfers: ' + $bt + '. De clip met de hoogste viraal-score gaat dan online.' }
            elseif ($bt) { $tijd = 'Beste posttijd: nog geen cijfers, dus ' + $bt + ' (je posttijd het dichtst bij 19:00). De clip met de hoogste viraal-score gaat dan online.' }
            else { $tijd = 'Nog geen posttijden ingesteld (Instellingen > Koppelingen > Posttijden en regels).' }
        } catch { }
    }
    $lViraalTijd.Text = $tijd; $lViraalTijd.Visible = [bool]$tijd
    $tr = ''
    if ($script:posterGeladen) { try { $g = Lees-GeleerdBestand; if ($g -and $g.trends) { $tr = (@(Format-Trends $g.trends) -join "`r`n") } } catch { } }
    if (-not $tr) { $tr = 'Nog niets bekeken. Kliplab kijkt een keer per week (of met Cijfers nu ophalen) naar de best bekeken Shorts van de games waar je het meest van post: hoe lang ze zijn en welke titels werken. Daarvoor moet YouTube gekoppeld zijn.' }
    $lViraalTrend.Text = $tr
}
Ververs-Recept

# ===== Clips =====
$pClips = Nieuwe-Pagina 'Clips'
$pClips.Padding = '8,0,8,8'
$clipsMidden = New-Object System.Windows.Forms.Panel
$clipsMidden.Dock = 'Fill'; $clipsMidden.BackColor = $cKaart; $clipsMidden.Padding = '12,12,12,12'
Glad-Vlak $clipsMidden 16
Gloed-Rand $clipsMidden 16
$script:lvClips = Lijst 0
[void]$lvClips.Columns.Add('Naam', 400); [void]$lvClips.Columns.Add('Map', 150); [void]$lvClips.Columns.Add('MB', 60); [void]$lvClips.Columns.Add('Datum', 110)
$lvClips.Add_DoubleClick({ Clip-Afspelen })
$clipsMidden.Controls.Add($lvClips)

$clipsBoven = New-Object System.Windows.Forms.FlowLayoutPanel
$clipsBoven.Dock = 'Top'; $clipsBoven.Height = 56; $clipsBoven.BackColor = $cAchter; $clipsBoven.Padding = '0,6,0,0'
Aurora-Vlak $clipsBoven
$script:cmbBron = Nieuwe-Keuze
$cmbBron.Width = 320; $cmbBron.Font = $fBasis; $cmbBron.Margin = '0,8,8,0'
'Nieuwe AI-clips (nog niet gesorteerd)', 'Alle AI-clips', 'F9-clips', 'Clips voor socials', 'Vandaag posten', 'Kluis (geposte clips, versleuteld)' | ForEach-Object { [void]$cmbBron.Items.Add($_) }
$cmbBron.SelectedIndex = 0
$cmbBron.Add_SelectedIndexChanged({ Ververs-Clips })
$clipsBoven.Controls.Add($cmbBron)

$clipsRechts = New-Object System.Windows.Forms.FlowLayoutPanel
$clipsRechts.Dock = 'Right'; $clipsRechts.Width = 260; $clipsRechts.FlowDirection = 'TopDown'; $clipsRechts.WrapContents = $false
$clipsRechts.BackColor = $cAchter; $clipsRechts.Padding = '16,0,0,0'; $clipsRechts.AutoScroll = $true; Donker $clipsRechts
Dubbel $clipsRechts; Aurora-Vlak $clipsRechts -Kinderen
function Breed($k) { $k.AutoSize = $false; $k.Width = 236; $k.Margin = '0,0,0,8'; return $k }
function Clip-Afspelen {
    Gekozen-ClipsMeld | Select-Object -First 1 | ForEach-Object {
        if ($_ -like '*.kliplab') {
            # Uit de kluis: tijdelijk ontsleutelen; Kliplab ruimt die kopie op bij afsluiten en bij de volgende start.
            try { Invoke-Item -LiteralPath (Kluis-Bekijkpad $_) } catch { Meld ('Openen uit de kluis lukt niet: ' + $_.Exception.Message) }
        } else { Invoke-Item -LiteralPath $_ }
    }
}
$clipsRechts.Controls.Add((Breed (Knop 'Afspelen' 'hoofd' { Clip-Afspelen })))
$clipsRechts.Controls.Add((Breed (Knop 'Klaarzetten om te posten' 'gewoon' {
    $g = @(Gekozen-ClipsMeld); if ($g.Count -eq 0) { return }
    New-Item -ItemType Directory -Force -Path $posten | Out-Null
    foreach ($p in $g) {
        if ($p -like '*.kliplab') {
            $naam = (Split-Path -Leaf $p) -replace '(\.\d{8}-\d{6})?\.kliplab$', ''
            try { Kluis-Ontsleutel $p (Vrije-Pad $posten $naam) } catch { Meld ('Uit de kluis halen lukt niet: ' + $_.Exception.Message); return }
        } else {
            try { Copy-Item -LiteralPath $p -Destination (Vrije-Pad $posten (Split-Path -Leaf $p)) -ErrorAction Stop }
            catch { Meld ('Kopiëren lukt niet: ' + $_.Exception.Message); return }
        }
    }
    Meld ($g.Count.ToString() + ' clip(s) als kopie in Vandaag posten gezet. Ze komen vanzelf in de wachtrij bij Clips.')
})))
$clipsRechts.Controls.Add((Breed (Knop 'Naar prullenbak' 'gevaar' {
    $g = @(Gekozen-ClipsMeld); if ($g.Count -eq 0) { return }
    if (-not (Vraag ($g.Count.ToString() + ' clip(s) naar de prullenbak? Je kunt ze daar nog terughalen.'))) { return }
    $mis = @()
    foreach ($p in $g) { try { Naar-Prullenbak $p } catch { $mis += (Split-Path -Leaf $p) } }
    if ($mis.Count) { Meld ('Niet naar de prullenbak (misschien in gebruik): ' + ($mis -join ', ')) }
    Ververs-Clips
})))

# Minder vaak nodig: onder Meer.
function Clip-Verplaatsen([string]$spel) {
    $g = @(Gekozen-ClipsMeld); if ($g.Count -eq 0) { return }
    if (Kluis-Gekozen) { return }
    $spel = ([string]$spel).Trim()
    if ($spel -eq '') { return }
    if ($spel -match '[\\/:*?"<>|]') { Meld 'Die mapnaam kan niet.'; return }
    $doelMap = Join-Path $aiMap $spel
    New-Item -ItemType Directory -Force -Path $doelMap | Out-Null
    $mis = @()
    foreach ($p in $g) { try { Move-Item -LiteralPath $p -Destination (Vrije-Pad $doelMap (Split-Path -Leaf $p)) -ErrorAction Stop } catch { $mis += (Split-Path -Leaf $p) } }
    if ($mis.Count) { Meld ('Niet verplaatst (misschien in gebruik): ' + ($mis -join ', ')) }
    Ververs-Clips
}
# Spellen uit Instellingen plus de spelmappen die al bestaan; "GTA 6", "gta6" en "Gta 6" tellen als één.
function Spel-Namen {
    $spellen = [ordered]@{}
    foreach ($sp in @(@($Inst.Games) + @(Get-ChildItem -LiteralPath $aiMap -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike '_*' } | ForEach-Object { $_.Name }))) {
        $sp = ([string]$sp).Trim(); if (-not $sp) { continue }
        $sleutel = ($sp.ToLowerInvariant() -replace '[^a-z0-9]', '')
        if (-not $spellen.Contains($sleutel)) { $spellen[$sleutel] = $sp }
    }
    return @($spellen.Values | Sort-Object)
}
$script:menuClips = Nieuw-Menu
$script:miVerplaats = New-Object System.Windows.Forms.ToolStripMenuItem('Verplaatsen naar spelmap')
$miVerplaats.ForeColor = $cTekst; $miVerplaats.Padding = '8,4,8,4'
$miVerplaats.DropDown.BackColor = $cKaart2
try { $miVerplaats.DropDown.Renderer = $menuClips.Renderer } catch { }
[void]$menuClips.Items.Add($miVerplaats)
# Bij het openen de spellen opnieuw invullen, zodat een nieuwe spelmap er meteen bij staat.
function Vul-SpelMenu {
    $miVerplaats.DropDownItems.Clear()
    foreach ($sp in (Spel-Namen)) {
        $i = New-Object System.Windows.Forms.ToolStripMenuItem($sp)
        $i.ForeColor = $cTekst; $i.Tag = $sp
        $i.Add_Click({ param($s, $e) Clip-Verplaatsen ([string]$s.Tag) })
        [void]$miVerplaats.DropDownItems.Add($i)
    }
    $n = New-Object System.Windows.Forms.ToolStripMenuItem('Nieuwe spelmap...')
    $n.ForeColor = $cTekst
    $n.Add_Click({
        if (-not @(Gekozen-ClipsMeld).Count) { return }
        $spel = [Microsoft.VisualBasic.Interaction]::InputBox('Naam van het spel (wordt een map in AI-clips):', 'Nieuwe spelmap', '')
        Clip-Verplaatsen $spel
    })
    [void]$miVerplaats.DropDownItems.Add($n)
}
$menuClips.Add_Opening({ Vul-SpelMenu })
[void](Menu-Item $menuClips 'Andere naam geven' {
    $g = @(Gekozen-ClipsMeld); if ($g.Count -eq 0) { return }
    if ($g.Count -ne 1) { Meld 'Kies 1 clip.'; return }
    if (Kluis-Gekozen) { return }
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
})
[void](Menu-Item $menuClips 'Markeren: muziek eronder' {
    $g = @(Gekozen-ClipsMeld); if ($g.Count -eq 0) { return }
    if (Kluis-Gekozen) { return }
    foreach ($p in $g) {
        try {
            $f = Get-Item -LiteralPath $p -ErrorAction Stop
            if ($f.BaseName -match ' - MUZIEK$') { continue }
            Rename-Item -LiteralPath $p -NewName (Split-Path -Leaf (Vrije-Pad $f.DirectoryName ($f.BaseName + ' - MUZIEK' + $f.Extension))) -ErrorAction Stop
        } catch { Meld ('Markeren lukt niet voor ' + (Split-Path -Leaf $p) + ': ' + $_.Exception.Message) }
    }
    Ververs-Clips
})
[void](Menu-Item $menuClips 'Laat zien in map' { Gekozen-ClipsMeld | Select-Object -First 1 | ForEach-Object { Start-Process explorer.exe -ArgumentList ('/select,"' + $_ + '"') } })
[void](Menu-Item $menuClips '-' $null)
[void](Menu-Item $menuClips 'Terugzetten uit kluis' {
    $g = @(Gekozen-Clips | Where-Object { $_ -like '*.kliplab' }); if ($g.Count -eq 0) { Meld 'Kies eerst een clip uit de kluis (keuzelijst bovenaan: Kluis).'; return }
    if (-not (Vraag ($g.Count.ToString() + ' clip(s) weer als gewone video in de map Gepost zetten? Dan zijn ze niet meer versleuteld.'))) { return }
    foreach ($p in $g) { try { [void](Kluis-Terugzetten $p) } catch { Meld $_.Exception.Message } }
    Ververs-Clips
})
$clipsRechts.Controls.Add((Breed (Menu-Knop 'Meer' $menuClips)))
$lKluisUitleg = Label-Maak 'Geposte clips gaan vanzelf versleuteld in de kluis. Alleen Kliplab kan ze openen.' $fKlein $cZacht
$lKluisUitleg.BackColor = [System.Drawing.Color]::Transparent
$lKluisUitleg.MaximumSize = New-Object System.Drawing.Size(236, 0); $lKluisUitleg.Margin = '0,12,0,0'
$clipsRechts.Controls.Add($lKluisUitleg)

$pClips.Controls.Add($clipsMidden)
$pClips.Controls.Add($clipsRechts)
$pClips.Controls.Add($clipsBoven)
[void](Kopregel $pClips 'Alle clips als bestand: mappen, kluis en prullenbak. Terug naar je wachtrij: Clips onderin.' 'Clipbestanden')
$clipsMidden.BringToFront()

function Gekozen-Clips { return @($lvClips.SelectedItems | ForEach-Object { [string]$_.Tag }) }
# Zelfde, maar met een melding als er niets gekozen is (anders lijkt de knop niets te doen).
function Gekozen-ClipsMeld { $g = @(Gekozen-Clips); if (-not $g.Count) { Meld 'Kies eerst een clip in de lijst.' }; return $g }
function Kluis-Gekozen { if (@(Gekozen-Clips | Where-Object { $_ -like '*.kliplab' }).Count) { Meld 'Dit kan niet met clips in de kluis. Zet ze eerst terug of maak een kopie naar Vandaag posten.'; return $true }; return $false }
function Ververs-Clips {
    $gekozen = @(Gekozen-Clips)   # na het verversen dezelfde clips weer kiezen
    $lvClips.BeginUpdate(); $lvClips.Items.Clear()
    $lijst = @()
    switch ($cmbBron.SelectedIndex) {
        0 { $lijst = Get-ChildItem -LiteralPath $aiMap -File -Filter '*.mp4' -ErrorAction SilentlyContinue }
        1 { $lijst = Get-ChildItem -LiteralPath $aiMap -File -Filter '*.mp4' -Recurse -ErrorAction SilentlyContinue }
        2 { $lijst = Get-ChildItem -LiteralPath $f9Map -File -Filter '*.mp4' -Recurse -ErrorAction SilentlyContinue }
        3 { $lijst = Get-ChildItem -LiteralPath $socials -File -Filter '*.mp4' -Recurse -ErrorAction SilentlyContinue }
        4 { $lijst = Get-ChildItem -LiteralPath $posten -File -Filter '*.mp4' -ErrorAction SilentlyContinue }
        5 { $lijst = Get-ChildItem -LiteralPath $gepost -File -Filter '*.kliplab' -ErrorAction SilentlyContinue }
    }
    foreach ($f in ($lijst | Sort-Object LastWriteTime -Descending)) {
        $it = New-Object System.Windows.Forms.ListViewItem($f.Name)
        [void]$it.SubItems.Add($f.Directory.Name)
        [void]$it.SubItems.Add([string][math]::Round($f.Length / 1MB))
        [void]$it.SubItems.Add($f.LastWriteTime.ToString('dd-MM HH:mm'))
        $it.Tag = $f.FullName
        [void]$lvClips.Items.Add($it)
        if ($gekozen -contains $f.FullName) { $it.Selected = $true }
    }
    $lvClips.EndUpdate(); Rek-Kolom $lvClips
}

# ===== Opslag =====
$pOpslag = Nieuwe-Pagina 'Opslag'
$pOpslag.Padding = '8,0,8,8'
$opsMidden = New-Object System.Windows.Forms.Panel
$opsMidden.Dock = 'Fill'; $opsMidden.BackColor = $cKaart; $opsMidden.Padding = '12,12,12,12'
Glad-Vlak $opsMidden 16
$script:lvOpn = Lijst 2
[void]$lvOpn.Columns.Add('Hele opname', 230); [void]$lvOpn.Columns.Add('GB', 70); [void]$lvOpn.Columns.Add('Status', 360)
$opsMidden.Controls.Add($lvOpn)
$opsRechts = New-Object System.Windows.Forms.FlowLayoutPanel
$opsRechts.Dock = 'Right'; $opsRechts.Width = 260; $opsRechts.FlowDirection = 'TopDown'; $opsRechts.WrapContents = $false
$opsRechts.BackColor = $cAchter; $opsRechts.Padding = '16,0,0,0'
Dubbel $opsRechts; Aurora-Vlak $opsRechts -Kinderen
$script:lblRuimte = Label-Maak '' $fBasis $cZacht; $lblRuimte.BackColor = [System.Drawing.Color]::Transparent; $lblRuimte.AutoSize = $false; $lblRuimte.Size = '236,60'; $lblRuimte.Margin = '0,0,0,8'
$opsRechts.Controls.Add($lblRuimte)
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
    $gekozen = @($lvOpn.SelectedItems | ForEach-Object { [string]$_.Tag })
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
        if ($gekozen -contains $f.FullName) { $it.Selected = $true }
    }
    $lvOpn.EndUpdate(); Rek-Kolom $lvOpn
    $tekst = 'Samen ' + [math]::Round($totaal / 1GB) + ' GB'
    $vrij = Vrij-GB
    if ($vrij -ne $null) { $tekst += "`r`nNog " + $vrij + ' GB vrij op de schijf' }
    $lblRuimte.Text = $tekst
}

# ===== Logboek =====
$pLog = Nieuwe-Pagina 'Logboek'
$pLog.Padding = '8,0,8,8'
$logMidden = New-Object System.Windows.Forms.Panel
$logMidden.Dock = 'Fill'; $logMidden.BackColor = $cKaart; $logMidden.Padding = '16,16,16,16'
Glad-Vlak $logMidden 16
$script:txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Multiline = $true; $txtLog.ReadOnly = $true; $txtLog.ScrollBars = 'Vertical'; $txtLog.WordWrap = $true
$txtLog.Font = New-Object System.Drawing.Font('Consolas', 10); $txtLog.BackColor = $cKaart; $txtLog.ForeColor = $cTekst
$txtLog.BorderStyle = 'None'; $txtLog.Dock = 'Fill'; Donker $txtLog
$logMidden.Controls.Add($txtLog)
$logBoven = New-Object System.Windows.Forms.FlowLayoutPanel
$logBoven.Dock = 'Top'; $logBoven.Height = 56; $logBoven.BackColor = $cAchter
Aurora-Vlak $logBoven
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
$form.Controls.Add($dok)
$inhoud.BringToFront()
& $zetBoven; & $zetDok


# ---------- bijwerken: bij de start en daarna elke 6 uur op de achtergrond kijken of er een nieuwere Kliplab is ----------
# Bij de start komt er een vraag. Blijft Kliplab open (of zei je Nee), dan staat de nieuwe versie bovenin, naast de
# clip-hulp, en bij Controle van de wachtrij. Er komt dan geen melding in beeld: je kunt aan het streamen zijn.
$script:updateJob = $null; $script:updateNieuw = $null; $script:updateSoort = 'start'
$script:updateLaatst = [datetime]::MinValue; $script:updateMislukt = $false
$script:updateTimer = New-Object System.Windows.Forms.Timer
$script:updateTimer.Interval = 1000
function Schrijf-UpdateFout($fout) {
    $t = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + '  Bijwerken: ' + [string]$fout
    try { Add-Content -LiteralPath $script:foutLog -Value $t -Encoding UTF8 } catch { }
}
# $soort: 'start' (vraag tonen), 'stil' (alleen bovenin) of 'knop' (altijd antwoord geven).
function Start-UpdateCheck([string]$soort = 'start') {
    if ($env:KLIPLAB_GEEN_UPDATECHECK) { return }
    if ($script:updateJob) { if ($soort -eq 'knop') { $script:updateSoort = 'knop' }; return }
    $script:updateSoort = $soort; $script:updateLaatst = Get-Date; $script:updateMislukt = $false
    try {
        $script:updateJob = Start-Job -ArgumentList (Join-Path $app 'bijwerken.ps1'), $KliplabVersie -ScriptBlock {
            param($bestand, $versie)
            . $bestand
            Zoek-KliplabUpdate $versie
        }
        $script:updateTimer.Start()
    } catch { $script:updateMislukt = $true; Schrijf-UpdateFout $_; if ($soort -eq 'knop') { Meld ('Zoeken naar een nieuwe versie lukte niet: ' + $_.Exception.Message) } }
}
# Instellingen > Onderhoud > Nieuwe versie zoeken.
function Zoek-UpdateNu {
    if ($env:KLIPLAB_GEEN_UPDATECHECK) { Meld 'Zoeken naar een nieuwe versie staat uit op deze pc.'; return }
    if ($script:updateNieuw) { Vraag-Update $script:updateNieuw; return }
    Start-UpdateCheck 'knop'
}
# De nieuwe versie bovenin zetten (aan te klikken) en doorgeven aan Controle van de wachtrij.
function Toon-Update($u) {
    $script:updateNieuw = $u
    $script:UpdateRegel = Get-UpdateRegel $u $KliplabVersie
    $werk.Text = $(if ($u) { 'Kliplab ' + $KliplabVersie + '  ' + [char]0x00B7 + '  Bijwerken naar ' + $u.Versie } else { $script:werkTekst })
    $werk.ForeColor = $(if ($u) { $cAccent } else { $cZacht })
    $werk.Cursor = $(if ($u) { 'Hand' } else { 'Default' })
    & $zetBoven
}
function Vraag-Update($u) {
    $vraag = "Er is een nieuwe versie van Kliplab: $($u.Versie) (je hebt nu $KliplabVersie).`n`nNu bijwerken? Kliplab downloadt de installatie, controleert of die echt van Kliplab is en sluit daarna af. Je opnames, clips en instellingen blijven staan.`n`nNee = later. Bovenin blijft staan dat er een nieuwe versie is; klik daarop om bij te werken."
    $a = [System.Windows.Forms.MessageBox]::Show($vraag, 'Kliplab bijwerken', 'YesNo', 'Information')
    if ($a -ne 'Yes') { $Inst.UpdateOvergeslagen = [string]$u.Versie; Bewaar-Instellingen $Inst; return }
    $form.Cursor = 'WaitCursor'
    try {
        $setup = Download-KliplabUpdate $u
        Start-Process -FilePath $setup -ArgumentList '/SP-'
        $form.Close()
    } catch {
        Schrijf-UpdateFout $_
        [void][System.Windows.Forms.MessageBox]::Show(('Bijwerken lukte niet:' + [Environment]::NewLine + $_.Exception.Message + [Environment]::NewLine + [Environment]::NewLine + 'Je kunt de nieuwe versie ook zelf downloaden:' + [Environment]::NewLine + $u.Pagina), 'Kliplab bijwerken', 'OK', 'Warning')
    } finally { $form.Cursor = 'Default' }
}
$script:updateTimer.Add_Tick({
    if (-not $script:updateJob) { $script:updateTimer.Stop(); return }
    if ($script:updateJob.State -eq 'Running' -or $script:updateJob.State -eq 'NotStarted') { return }
    $script:updateTimer.Stop()
    $u = $null; $fout = ''
    try { $u = Receive-Job $script:updateJob -ErrorAction Stop | Select-Object -Last 1 } catch { $fout = $_.Exception.Message; Schrijf-UpdateFout $_ }
    try { Remove-Job $script:updateJob -Force } catch { }
    $script:updateJob = $null; $script:updateMislukt = [bool]$fout
    $knop = ($script:updateSoort -eq 'knop')
    # Mislukt (geen internet): laten staan wat we al wisten.
    if ($fout) { if ($knop) { Meld ('Zoeken naar een nieuwe versie lukte niet. Is er internet?' + "`r`n`r`n" + $fout) }; return }
    if ($u -and -not $u.Versie) { $u = $null }
    Toon-Update $u
    if (-not $u) { if ($knop) { Meld ('Je hebt de nieuwste versie: Kliplab ' + $KliplabVersie + '.') }; return }
    if ($knop -or (Moet-UpdateVragen $u ([string]$Inst.UpdateOvergeslagen) ($script:updateSoort -eq 'start'))) { Vraag-Update $u }
})

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 15000
$timer.Add_Tick({
    if ($paginas['Overzicht'].Visible) { try { Ververs-Start } catch { } }
    if ($paginas['Instellingen'].Visible -or $script:zoekerBezig) { try { Ververs-Instellingen } catch { } }
    if ($paginas['Logboek'].Visible) { try { Ververs-Log } catch { } }
    if (-not $script:updateJob -and (Is-UpdateTijd $script:updateLaatst $script:updateMislukt)) { Start-UpdateCheck 'stil' }
})
# Geen Vernieuwen-knoppen meer: terug in het venster = lijsten bijwerken (de gekozen clips blijven gekozen).
$form.Add_Activated({
    if ($env:KLIPLAB_ROOKTEST) { return }
    if ($paginas['Clips'].Visible) { try { Ververs-Clips } catch { } }
    elseif ($paginas['Opslag'].Visible) { try { Ververs-Opslag } catch { } }
    elseif ($paginas['Logboek'].Visible) { try { Ververs-Log } catch { } }
})
# Rooktest (GitHub Actions): elke pagina openen op verschillende venstergroottes en dan sluiten.
# Fouten (ook uit Resize- en Layout-events) komen in het bestand uit KLIPLAB_ROOKTEST; dan exitcode 1.
if ($env:KLIPLAB_ROOKTEST) {
    $script:rookTimer = New-Object System.Windows.Forms.Timer
    $script:rookTimer.Interval = 1500
    $script:rookTimer.Add_Tick({
        $script:rookTimer.Stop()
        $fouten = @()
        # Eerst een schermafbeelding van Instellingen zoals hij opent, voor het testen van venstergroottes.
        if ($env:KLIPLAB_SCHERMDIR) {
            try {
                New-Item -ItemType Directory -Force -Path $env:KLIPLAB_SCHERMDIR | Out-Null
                $form.Size = '1240,800'; Toon-Pagina 'Instellingen'; [System.Windows.Forms.Application]::DoEvents()
                $bmp = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
                $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height)))
                $bmp.Save((Join-Path $env:KLIPLAB_SCHERMDIR 'kliplab-instellingen-bij-openen.png'), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
            } catch { }
        }
        foreach ($maat in @('760,560', '1024,700', '1440,900', '1920,1050', '900,1000')) {
            foreach ($naam in @($paginas.Keys)) {
                try {
                    $form.WindowState = 'Normal'; $form.Size = $maat; Toon-Pagina $naam
                    [System.Windows.Forms.Application]::DoEvents()
                } catch { $fouten += ('{0} op {1}: {2} (regel {3})' -f $naam, $maat, $_.Exception.Message, $_.InvocationInfo.ScriptLineNumber) }
            }
        }
        try { $form.WindowState = 'Maximized'; [System.Windows.Forms.Application]::DoEvents() } catch { $fouten += ('maximaal: ' + $_.Exception.Message) }
        # Hoe lang staat het venster stil als Overzicht ververst (dat gebeurt elke 15 seconden) en bij een wissel van pagina?
        $tijdVerslag = @()
        try {
            Toon-Pagina 'Overzicht'; [System.Windows.Forms.Application]::DoEvents()
            $ms = @(); foreach ($i in 1..3) { $sw = [Diagnostics.Stopwatch]::StartNew(); Ververs-Start; $ms += $sw.Elapsed.TotalMilliseconds }
            $tijdVerslag += ('TIJD Overzicht verversen: {0:N0} ms (3 keer: {1})' -f (($ms | Measure-Object -Average).Average), (($ms | ForEach-Object { '{0:N0}' -f $_ }) -join ', '))
            $ms = @(); foreach ($p in @('Clips', 'Posten', 'Viraal', 'Instellingen', 'Overzicht')) { $sw = [Diagnostics.Stopwatch]::StartNew(); Toon-Pagina $p; [System.Windows.Forms.Application]::DoEvents(); $ms += ('{0} {1:N0} ms' -f $p, $sw.Elapsed.TotalMilliseconds) }
            $tijdVerslag += ('TIJD pagina openen: ' + ($ms -join ', '))
            $sw = [Diagnostics.Stopwatch]::StartNew(); try { [void](Controleer-PostTaak) } catch { }; $a = $sw.Elapsed.TotalMilliseconds
            $sw = [Diagnostics.Stopwatch]::StartNew(); try { Refresh-List } catch { }; $b = $sw.Elapsed.TotalMilliseconds
            $sw = [Diagnostics.Stopwatch]::StartNew(); try { Ververs-Koppelingen } catch { }; $c = $sw.Elapsed.TotalMilliseconds
            $sw = [Diagnostics.Stopwatch]::StartNew(); try { [void](Zoeker-Installatie-Status) } catch { }; $d = $sw.Elapsed.TotalMilliseconds
            $sw = [Diagnostics.Stopwatch]::StartNew(); try { [void](Zoeker-Klaar) } catch { }; $e2 = $sw.Elapsed.TotalMilliseconds
            $tijdVerslag += ('TIJD onderdelen: posttaak nakijken {0:N0} ms, lijst posten {1:N0} ms, koppelingen {2:N0} ms, zoeker-status {3:N0} ms, zoeker-klaar {4:N0} ms' -f $a, $b, $c, $d, $e2)
        } catch { $fouten += ('tijd meten: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
        # Beweging: beeldjes voor een filmpje en meten hoeveel rekenkracht het kost (alleen in de test met schermafbeeldingen).
        $bwVerslag = @()
        if ($env:KLIPLAB_SCHERMDIR -and $env:KLIPLAB_KLIKTEST) {
            try { $bwVerslag = @(Leg-BewegingVast $env:KLIPLAB_SCHERMDIR) }
            catch { $fouten += ('beweging: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
        }
        # Kliktest (alleen in de test): elke knop aanklikken en schermafbeeldingen maken. Daarna Opslaan, dat het venster sluit.
        $kliktest = $env:KLIPLAB_KLIKTEST -and $env:KLIPLAB_SCHERMDIR -and (Test-Path -LiteralPath $env:KLIPLAB_KLIKTEST)
        $verslag = @()
        if ($kliktest) {
            try { . $env:KLIPLAB_KLIKTEST; $verslag = @($script:klikRegels); $fouten += @($script:klikFouten) }
            catch { $fouten += ('kliktest: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
        }
        $regels = @('Paginas: ' + (@($paginas.Keys) -join ', ')) + $tijdVerslag + $bwVerslag + $verslag + @($fouten | ForEach-Object { 'FOUT ' + $_ })
        if (-not $fouten) { $regels += 'OK' }
        Set-Content -LiteralPath $env:KLIPLAB_ROOKTEST -Value $regels -Encoding UTF8
        if ($kliktest) {
            Toon-Pagina 'Instellingen'
            $script:klikSluiter.Start()   # de melding "Opgeslagen" sluiten
            $kOpslaan.PerformClick()
        }
        if ($form.Visible) { $form.Close() }
    })
    $form.Add_Shown({ $script:rookTimer.Start() })
    # Beeldjes van de beweging (beweging-000.jpg ...): Overzicht gaat open, glans en hover op de hoofdknop, daarna draait
    # de clip-hulp (in de test nagebootst). Daarna 3 seconden echt laten lopen en de rekentijd meten, met en zonder beweging.
    function Leg-BewegingVast([string]$map) {
        $bw = $script:Bw
        $form.WindowState = 'Normal'; $form.Size = '1240,800'
        $bw.Stil = $false; $bw.Aan = $true
        $t0 = 202.5; $bw.TestTijd = $t0; Bw-Tik   # golf over de kaarten op 4,5 s, glans op de knoppen op 5,7 s
        $jpg = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' } | Select-Object -First 1
        $par = New-Object System.Drawing.Imaging.EncoderParameters(1)
        $par.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]90)
        Toon-Pagina 'Clips'; [System.Windows.Forms.Application]::DoEvents()
        Toon-Pagina 'Overzicht'; [System.Windows.Forms.Application]::DoEvents()
        $sh = Bw-Staat $knopHulp
        $tijden = @(0..29 | ForEach-Object { $_ * 0.05 }) + @(1..65 | ForEach-Object { 1.5 + $_ * 0.1 })
        $n = 0; $ms = 0.0
        if ($script:Meet) { $script:Meet.Clear() }
        foreach ($d in $tijden) {
            if ([Math]::Abs($d - 2.0) -lt 0.001) { $sh.Doel = 1.0 }
            if ([Math]::Abs($d - 3.2) -lt 0.001) { $sh.Doel = 0.0; (Bw-Staat $kHulp).Doel = 1.0 }
            if ([Math]::Abs($d - 4.6) -lt 0.001) { (Bw-Staat $kHulp).Doel = 0.0 }
            if ([Math]::Abs($d - 4.0) -lt 0.001) { Zet-HulpKnop $true; $lblHulp.Text = 'Draait'; $zijTekst.Text = 'Draait op deze pc'; $script:hulpAan = $true }
            $bw.TestTijd = $t0 + $d
            # Voortgang (bij hangen laat de rooktest zien waar het bleef).
            $vg = $env:KLIPLAB_ROOKTEST + '.voortgang'
            $mt = $(if ($script:Meet) { (@($script:Meet.Keys | Sort-Object) | ForEach-Object { '{0}={1:N0}' -f $_, $script:Meet[$_] }) -join ' ' } else { '' })
            Add-Content -LiteralPath $vg -Value ('{0:HH:mm:ss.fff} beeldje {1} (d={2}) voor tik  {3}' -f (Get-Date), $n, $d, $mt)
            $sw = [Diagnostics.Stopwatch]::StartNew(); Bw-Tik
            Add-Content -LiteralPath $vg -Value ('{0:HH:mm:ss.fff}   na tik, voor DoEvents' -f (Get-Date))
            [System.Windows.Forms.Application]::DoEvents(); $ms += $sw.Elapsed.TotalMilliseconds
            Add-Content -LiteralPath $vg -Value ('{0:HH:mm:ss.fff}   na DoEvents ({1:N0} ms), voor DrawToBitmap' -f (Get-Date), $sw.Elapsed.TotalMilliseconds)
            $bmp = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
            $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height)))
            $bmp.Save((Join-Path $map ('beweging-{0:D3}.jpg' -f $n)), $jpg, $par); $bmp.Dispose(); $n++
        }
        $uit = @(('BEWEGING {0} beeldjes vastgelegd, gemiddeld {1:N1} ms rekenen en tekenen per beeldje (budget 33 ms)' -f $n, ($ms / $n)))
        if ($script:Meet) { $uit += ('BEWEGING tekenwerk per beeldje: ' + ((@($script:Meet.Keys | Sort-Object) | ForEach-Object { '{0} {1:N1}' -f $_, ($script:Meet[$_] / $n) }) -join ', ')); $script:Meet.Clear() }
        # Echt laten lopen: hoeveel procent van een processorkern kost het, met en zonder beweging?
        # Eerst de eerste seconde na het openen van een pagina (kaarten lichten op), dan 9 seconden rustig (een hele golf).
        $script:hulpAan = $false
        foreach ($stand in @($true, $false)) {
            $bw.Aan = $stand; $bw.TestTijd = $null
            Toon-Pagina 'Overzicht'
            foreach ($deel in @(@('opstart', 1.0), @('rustig', 9.0))) {
                $bw.TikMs = 0.0; $bw.Tikken = 0
                if ($script:Meet) { $script:Meet.Clear() }
                $proc = Get-Process -Id $PID; $cpu0 = $proc.TotalProcessorTime
                $sw = [Diagnostics.Stopwatch]::StartNew()
                while ($sw.Elapsed.TotalSeconds -lt $deel[1]) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 5 }
                $proc.Refresh(); $cpu = ($proc.TotalProcessorTime - $cpu0).TotalMilliseconds / $sw.Elapsed.TotalMilliseconds * 100.0
                $uit += ('BEWEGING {0}, {1}: {2:N1}% van een processorkern, {3:N0} beeldjes per seconde, gemiddeld {4:N2} ms per tik' -f $(if ($stand) { 'aan' } else { 'uit' }), $deel[0], $cpu, ($bw.Tikken / $deel[1]), $(if ($bw.Tikken) { $bw.TikMs / $bw.Tikken } else { 0 }))
                # Tekenbeurten: als alles stil staat (geen muis, geen intro) hoort er bijna niets opnieuw getekend te worden.
                # Voor 1.18.0 tekende de aurora 4 keer per seconde het hele venster (honderden beurten in 9 seconden).
                $beurten = 0; if ($script:Meet) { foreach ($mk in @($script:Meet.Keys)) { if ($mk -like '* (keer)' -and $mk -notlike '*maat*') { $beurten += [int]$script:Meet[$mk] } } }
                $uit += ('BEWEGING {0}, {1}: {2} tekenbeurten in {3} s' -f $(if ($stand) { 'aan' } else { 'uit' }), $deel[0], $beurten, $deel[1])
                if ($deel[0] -eq 'rustig' -and $beurten -gt 150) { $uit += ('FOUT beweging: in rust toch {0} tekenbeurten in 9 s (venster tekent zichzelf steeds opnieuw)' -f $beurten) }
            }
        }
        # Het vinkje bij Instellingen: uit en weer aan (moet meteen werken en bewaard worden).
        $chkBeweging.Checked = $false; Zet-Beweging $false
        $uitOk = (-not $bw.Aan) -and ((Get-Content -Raw -LiteralPath $cfgPad | ConvertFrom-Json).Animaties -eq $false) -and $form.Opacity -eq 1.0
        $chkBeweging.Checked = $true; Zet-Beweging $true
        $aanOk = $bw.Aan -and ((Get-Content -Raw -LiteralPath $cfgPad | ConvertFrom-Json).Animaties -eq $true)
        if ($uitOk -and $aanOk) { $uit += 'BEWEGING vinkje uit en weer aan: werkt meteen en wordt bewaard' } else { $uit += ('FOUT beweging: vinkje uit/aan werkt niet goed (uit {0}, aan {1})' -f $uitOk, $aanOk) }
        # Het vinkje Kliplab vanzelf bijwerken: staat standaard aan, uit en weer aan wordt bewaard (de clip-hulp leest het daar).
        $vStart = [bool]$chkVanzelf.Checked
        $chkVanzelf.Checked = $false; Zet-VanzelfBijwerken $false
        $vUit = ((Get-Content -Raw -LiteralPath $cfgPad | ConvertFrom-Json).VanzelfBijwerken -eq $false)
        $chkVanzelf.Checked = $true; Zet-VanzelfBijwerken $true
        $vAan = ((Get-Content -Raw -LiteralPath $cfgPad | ConvertFrom-Json).VanzelfBijwerken -eq $true)
        if ($vStart -and $vUit -and $vAan -and $chkVanzelf.Visible -ne $null) { $uit += 'BIJWERKEN vinkje vanzelf bijwerken: staat aan, uit en weer aan wordt bewaard' } else { $uit += ('FOUT bijwerken: vinkje vanzelf bijwerken werkt niet goed (start {0}, uit {1}, aan {2})' -f $vStart, $vUit, $vAan) }
        # Terug naar de toestand van de test: vaste tijd, alles in het eindbeeld.
        $bw.Aan = $true; $bw.Stil = $true; $bw.TestTijd = 102.5; $script:hulpAan = $false
        Bw-AllesKlaar; Bw-Tik
        return $uit
    }
}
# (Geen zacht invloeien bij het opstarten meer: een doorzichtig venster gaf op sommige pc's een zwarte flits. Sinds 1.18.0.)
$form.Add_Shown({
    # Oude opstart-snelkoppeling (via Start clip-hulp.bat) omzetten naar de nieuwe, zonder zwart venster
    try {
        if (Test-Path -LiteralPath $opstartLnk) {
            $oud = (New-Object -ComObject WScript.Shell).CreateShortcut($opstartLnk)
            if ((Test-Path -LiteralPath $kliplabExe) -and $oud.TargetPath -ne $kliplabExe) { Zet-Opstarten $true }
            elseif ($oud.TargetPath -like '*.bat') { Zet-Opstarten $true }
        }
    } catch { }
    try { [void](Controleer-PostTaak); $script:postTaakLaatst = Get-Date } catch { }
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
    $script:bwTimer.Start()
    Start-UpdateCheck
})
# ----- venster onthouden en sneltoetsen -----
# Kliplab opent weer op dezelfde plek en in dezelfde maat (ook gemaximaliseerd), maar alleen als die plek nog
# op een scherm ligt (een tweede scherm kan weg zijn).
function Lees-VensterPlek([string]$tekst) {
    $d = @($tekst -split ',' | ForEach-Object { $_.Trim() })
    if ($d.Count -lt 5) { return $null }
    $g = @(); foreach ($x in $d[0..3]) { $v = 0; if (-not [int]::TryParse($x, [ref]$v)) { return $null }; $g += $v }
    $r = New-Object System.Drawing.Rectangle($g[0], $g[1], $g[2], $g[3])
    if ($r.Width -lt $form.MinimumSize.Width -or $r.Height -lt $form.MinimumSize.Height) { return $null }
    # Minstens 200 x 100 pixels van de titelbalk moet op een scherm liggen, anders kun je het venster niet meer pakken.
    $kop = New-Object System.Drawing.Rectangle($r.X, $r.Y, $r.Width, 40)
    $zichtbaar = $false
    foreach ($sch in [System.Windows.Forms.Screen]::AllScreens) {
        $o = [System.Drawing.Rectangle]::Intersect($sch.WorkingArea, $kop)
        if ($o.Width -ge 200 -and $o.Height -ge 20) { $zichtbaar = $true }
    }
    if (-not $zichtbaar) { return $null }
    return @{ Vak = $r; Max = ($d[4] -eq '1') }
}
if (-not $env:KLIPLAB_ROOKTEST) {
    try {
        $vp = Lees-VensterPlek ([string]$Inst.Venster)
        if ($vp) { $form.StartPosition = 'Manual'; $form.Bounds = $vp.Vak; if ($vp.Max) { $form.WindowState = 'Maximized' } }
    } catch { }
    $form.Add_FormClosing({
        try {
            $max = ($form.WindowState -eq 'Maximized')
            $r = $(if ($form.WindowState -eq 'Normal') { $form.Bounds } else { $form.RestoreBounds })
            $i = Lees-Instellingen   # vers van schijf: niets anders overschrijven dan de plek van het venster
            $i.Venster = ('{0},{1},{2},{3},{4}' -f $r.X, $r.Y, $r.Width, $r.Height, $(if ($max) { 1 } else { 0 }))
            Bewaar-Instellingen $i
        } catch { }
    })
}
# Sneltoetsen: Ctrl+1 t/m Ctrl+4 voor Overzicht, Clips (de pagina Posten), Viraal en Instellingen; F5 ververst de pagina die open is.
$script:Sneltoetsen = @{ 'D1' = 'Overzicht'; 'D2' = 'Posten'; 'D3' = 'Viraal'; 'D4' = 'Instellingen'; 'NumPad1' = 'Overzicht'; 'NumPad2' = 'Posten'; 'NumPad3' = 'Viraal'; 'NumPad4' = 'Instellingen' }
$form.KeyPreview = $true
$form.Add_KeyDown({
    param($s, $e)
    try {
        if ($e.Control -and -not $e.Alt -and $script:Sneltoetsen.ContainsKey([string]$e.KeyCode)) {
            Toon-Pagina $script:Sneltoetsen[[string]$e.KeyCode]; $e.Handled = $true; $e.SuppressKeyPress = $true
        } elseif ($e.KeyCode -eq 'F5' -and -not $e.Control -and -not $e.Alt -and $script:huidigePagina) {
            $script:Wacht.Laatst = [datetime]::MinValue
            Toon-Pagina $script:huidigePagina; $e.Handled = $true
        }
    } catch { }
})
$navTip = New-Object System.Windows.Forms.ToolTip
foreach ($k in $script:Sneltoetsen.Keys) { if ($k -like 'D*' -and $navKnoppen.ContainsKey($script:Sneltoetsen[$k])) { $navTip.SetToolTip($navKnoppen[$script:Sneltoetsen[$k]], ('Ctrl+' + $k.Substring(1))) } }

$script:herstart = $false
$form.Add_FormClosed({
    $timer.Stop()
    try { $script:bwTimer.Stop() } catch { }
    try { $script:overgangTimer.Stop(); $script:kopieTimer.Stop() } catch { }
    try { Kluis-Opruimen } catch { }
    try { $script:updateTimer.Stop(); if ($script:updateJob) { Remove-Job $script:updateJob -Force -ErrorAction SilentlyContinue } } catch { }
    try { $script:ytTimer.Stop(); if ($script:ytJob) { Stop-Job $script:ytJob -ErrorAction SilentlyContinue; Exit-UploadLock } } catch { }
    if ($script:herstart) {
        try { New-Item -ItemType Directory -Force -Path (Join-Path $env:APPDATA 'Kliplab') | Out-Null; Set-Content -LiteralPath (Join-Path $env:APPDATA 'Kliplab\herstart.vlag') -Value '1' } catch { }
        try { $script:vensterSlot.ReleaseMutex() } catch { }
        if ($script:hulpHerstart) { Start-ClipHulp }
        if (Test-Path -LiteralPath $kliplabExe) { Start-Process -FilePath $kliplabExe }
    }
})
[void]$form.ShowDialog()
