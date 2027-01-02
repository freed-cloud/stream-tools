# Kliplab - posten (wachtrij en automatisch posten). Door Freddy den Haan, alle rechten voorbehouden.
# https://github.com/freed-cloud/stream-tools
#
# Wat hij doet:
# - Maakt zelf een wachtrij van alle clips die klaar zijn om te posten:
#     * <clipsmap>\Vandaag posten   (video + .txt met dezelfde naam: gewone tekst, of YOUTUBE-TITEL / TEKST)
#     * <clipsmap>\Kliplab ... - staand.mp4  (met "- tekst.txt"; oudere clips heten nog "Replay ...")
#   De titel komt uit de .txt, anders uit de naam in Videos\AI-clips\<game>, anders uit de tekst.
# - Herkent de game aan de hashtags (instelbaar) en post games om en om, oud naar nieuw.
# - Controleert de volgorde, dubbele clips, ontbrekende teksten en clips die nog muziek nodig hebben.
# - Eén knop "Post volgende": uploadt naar YouTube en daarna naar TikTok en Instagram.
# - Automatisch posten: een Windows-taak die op vaste tijden de volgende clip op YouTube zet,
#   ook als dit venster dicht is, en als je dat aanzet ook op Instagram.
# - TikTok (met een eigen TikTok-app): posten vanuit een eigen venster, volgens de regels van TikTok.
#   TikTok staat geen posten zonder dat jij het ziet toe, dus TikTok gaat nooit vanzelf. Zonder koppeling:
#   video klaarzetten en zelf uploaden. De clips die nog naar TikTok moeten staan in een eigen lijst.
# - Instagram (met een eigen Meta-app, via de officiële Instagram Graph API): posten als Reel.
# - Klaar op YouTube en TikTok: video en tekst gaan naar de map "Gepost". Er wordt niets verwijderd.
# - Meerdere kanalen: naast het hoofdkanaal kunnen extra kanalen, elk met eigen koppelingen, map en wachtrij.
# Werkt met Windows PowerShell 5.1 (standaard in Windows 10 en 11).
#
# Opstarten zonder venster (voor de Windows-taak):  ClipPoster.ps1 -Auto
# Alleen kijken wat er gepost zou worden:              ClipPoster.ps1 -Auto -Proef
# Voor een extra kanaal:                              ClipPoster.ps1 -Auto -Kanaal <naam>
# Alleen kijken of het posten stilstaat (clip-hulp):  ClipPoster.ps1 -Bewaak
# Weergaven bijwerken en de TikTok-inbox nakijken:   ClipPoster.ps1 -Cijfers
# TikTok-clips kiezen in de telefoonapp:              ClipPoster.ps1 -TikTokTelefoon
# Een filmpje als verhaal op Instagram zetten:        ClipPoster.ps1 -Verhaal <bestand.mp4>

param([switch]$Auto, [switch]$Bewaak, [switch]$Cijfers, [switch]$TikTokTelefoon, [switch]$Proef, [switch]$GeenVenster, [switch]$AlsModule, [string]$Kanaal = '', [string]$Verhaal = '')

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }
$script:HasGui = -not ($Auto -or $Bewaak -or $Cijfers -or $TikTokTelefoon -or $GeenVenster -or $Verhaal)
# Los geopend (Kliplab.exe /poster of een oude snelkoppeling): het gewone Kliplab-venster openen, daar zit posten in.
# Het oude losse venster is er alleen nog als Kliplab.exe ontbreekt en voor de tests.
if ($script:HasGui -and -not $AlsModule -and -not $env:CLIPPOSTER_SCREENSHOT -and -not $env:CLIPPOSTER_TESTROOT) {
    $kliplabProg = Join-Path (Split-Path -Parent $PSScriptRoot) 'Kliplab.exe'
    if (Test-Path -LiteralPath $kliplabProg) { Start-Process -FilePath $kliplabProg; exit 0 }
}
if ($script:HasGui) {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()
    # In de taakbalk als Kliplab (met het Kliplab-icoon), niet als Windows PowerShell. Moet voor het eerste venster.
    . (Join-Path $PSScriptRoot 'kliplab-taakbalk.ps1'); if (-not $AlsModule) { [void](Kliplab-TaakbalkProces) }
    # Fouten in knoppen en tekenwerk: duidelijke melding en in het logboek, in plaats van de .NET-foutmelding.
    if (-not $AlsModule) { [System.Windows.Forms.Application]::SetUnhandledExceptionMode([System.Windows.Forms.UnhandledExceptionMode]::CatchException) }
    if (-not $AlsModule) { [System.Windows.Forms.Application]::add_ThreadException({
        param($s, $e)
        $m = 'Er ging iets mis: ' + $e.Exception.Message
        if ($e.Exception.InnerException) { $m += ' (' + $e.Exception.InnerException.Message + ')' }
        try { Write-Log $m } catch { }
        if ($env:CLIPPOSTER_SCREENSHOT) { [Console]::Error.WriteLine($m + "`n" + $e.Exception.ToString()); [Environment]::Exit(1) }
        # Dezelfde fout maar één keer tonen (anders kan een tekenfout een eindeloze reeks meldingen geven).
        if (-not $script:GetoondeFouten) { $script:GetoondeFouten = @{} }
        if ($script:GetoondeFouten.ContainsKey($m)) { return }
        $script:GetoondeFouten[$m] = $true
        [System.Windows.Forms.MessageBox]::Show($m + "`n`n(Staat ook in het logboek.)", $Merk) | Out-Null
    }) }
}
# Onverwachte fout? Laat hem zien (venster) of schrijf hem in het logboek (automatisch), in plaats van stil te stoppen.
trap {
    $m = "Er ging iets mis: $($_.Exception.Message) (regel $($_.InvocationInfo.ScriptLineNumber))"
    if ($env:CLIPPOSTER_SCREENSHOT) { [Console]::Error.WriteLine($m); exit 1 }   # test zonder iemand achter het scherm
    if ($script:HasGui) { [System.Windows.Forms.MessageBox]::Show($m, 'Fout') | Out-Null }
    else { try { Write-Log $m } catch { Write-Output $m } }
    break
}
Add-Type -AssemblyName System.Web
. (Join-Path $PSScriptRoot 'kliplab-namen.ps1')                     # alles heet Kliplab (clips, mappen, taak)

# ---------------------------------------------------------------- mappen
# (CLIPPOSTER_TESTROOT is alleen voor testen: dan worden alle mappen daaronder gezocht.)
if ($env:CLIPPOSTER_TESTROOT) {
    $Desktop  = Join-Path $env:CLIPPOSTER_TESTROOT 'Desktop'
    $VideosDir = Join-Path $env:CLIPPOSTER_TESTROOT 'Videos'
    $BasisAppDir = Kliplab-Gegevensmap 'Posten' 'ClipPoster' (Join-Path $env:CLIPPOSTER_TESTROOT 'AppData')
} else {
    $Desktop  = [Environment]::GetFolderPath('Desktop')
    $VideosDir = [Environment]::GetFolderPath('MyVideos')
    $BasisAppDir = Kliplab-Gegevensmap 'Posten' 'ClipPoster'   # vroeger %APPDATA%\ClipPoster
}

# ---------------------------------------------------------------- kanalen (meerdere accounts)
# Kliplab kan voor meerdere kanalen posten, elk met een eigen YouTube-, Instagram- en TikTok-koppeling.
# - Het hoofdkanaal (zoals het altijd was) houdt zijn instellingen in de Posten-map zelf.
# - Elk extra kanaal heeft een eigen map Posten\Kanalen\<naam>: eigen instellingen, koppelingen, wachtrij-status,
#   logboek en Windows-taak, en een eigen clipsmap (standaard Video's\Kliplab\Kanalen\<naam>).
# Zo kan een kanaal nooit de clips of de inlog van een ander kanaal gebruiken.

# Veilige mapnaam voor een kanaal: kleine letters, cijfers, - en _. Leeg als er niets bruikbaars overblijft.
function Get-KanaalSlug([string]$naam) {
    $s = ([string]$naam).Trim().ToLowerInvariant().Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', ''
    $s = ($s -replace '[^a-z0-9_-]+', '-').Trim('-', '_')
    if ($s.Length -gt 40) { $s = $s.Substring(0, 40).Trim('-', '_') }
    if ($s -match '^(con|prn|aux|nul|com\d|lpt\d)$') { $s += '-kanaal' }   # namen die Windows niet toestaat
    return $s
}
function Get-KanalenMap { return (Join-Path $BasisAppDir 'Kanalen') }
function Test-KanaalBestaat([string]$slug) { return [bool]($slug -and (Test-Path -LiteralPath (Join-Path (Join-Path (Get-KanalenMap) $slug) 'config.json'))) }
# Alle bestanden en de taaknaam voor het gekozen kanaal ('' = hoofdkanaal).
function Set-KanaalPaden([string]$slug) {
    $script:KanaalSlug = $slug
    $script:AppDir = $(if ($slug) { Join-Path (Get-KanalenMap) $slug } else { $BasisAppDir })
    if (-not (Test-Path -LiteralPath $script:AppDir)) { New-Item -ItemType Directory -Path $script:AppDir -Force | Out-Null }
    $script:ConfigFile = Join-Path $script:AppDir 'config.json'
    $script:SecretFile = Join-Path $script:AppDir 'client_secret.json'
    $script:TokenFile  = Join-Path $script:AppDir 'token.dat'
    $script:StatusFile = Join-Path $script:AppDir 'gepost-v4.json'
    $script:LogFile    = Join-Path $script:AppDir 'log.txt'
    # Slot: er kan per kanaal maar één upload tegelijk lopen (venster of automatische taak).
    $script:LockFile   = Join-Path $script:AppDir 'upload.lock'
    $script:MusicLockFile = Join-Path $script:AppDir 'muziek.lock'
    $script:TikTokFile = Join-Path $script:AppDir 'tiktok.json'
    $script:InstaFile  = Join-Path $script:AppDir 'instagram.json'
    $script:TwitchFile = Join-Path $script:AppDir 'twitch.json'
    # Wat Kliplab uit de cijfers geleerd heeft. Bij het hoofdkanaal staat dat bij de Kliplab-instellingen, want
    # het maken van clips leest het. Een extra kanaal leert apart, zodat het de clips van de stream niet beïnvloedt.
    if ($slug) { $script:GeleerdFile = Join-Path $script:AppDir 'geleerd.json' }
    elseif ($env:CLIPPOSTER_TESTROOT) { $script:GeleerdFile = Join-Path (Join-Path (Join-Path $env:CLIPPOSTER_TESTROOT 'AppData') 'Kliplab') 'geleerd.json' }
    else { $script:GeleerdFile = Join-Path (Join-Path $env:APPDATA 'Kliplab') 'geleerd.json' }
    # Elk kanaal heeft een eigen Windows-taak. (Het hoofdkanaal heette vroeger 'Clip-poster automatisch'.)
    $script:TaskName = $(if ($slug) { $KliplabTaaknaam + ' (' + $slug + ')' } else { $KliplabTaaknaam })
}
Set-KanaalPaden ''
# Naam in vensters en meldingen: in de Kliplab-map (of als onderdeel van Kliplab) heet het Kliplab.
$Merk = 'Clip-poster'; $MerkDe = 'de Clip-poster'; $MerkDeH = 'De Clip-poster'
if ($AlsModule -or (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'Stream-app.ps1'))) { $Merk = 'Kliplab'; $MerkDe = 'Kliplab'; $MerkDeH = 'Kliplab' }
# Kluis: geposte clips worden versleuteld bewaard (alleen via Kliplab te openen).
if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'kluis.ps1')) { . (Join-Path $PSScriptRoot 'kluis.ps1') }
# Twitch-clips: wanneer gebeurde een moment, en in welke opgeslagen uitzending zit het.
. (Join-Path $PSScriptRoot 'twitch-clips.ps1')
# Clips keuren op je telefoon: welke clips zijn goedgekeurd of afgekeurd (telefoon.json in de Kliplab-gegevensmap).
. (Join-Path $PSScriptRoot 'telefoon.ps1')   # laadt ook prive-controle.ps1 (je privélijst)
. (Join-Path $PSScriptRoot 'verhaal.ps1')    # verhaal op Instagram als je gaat streamen
. (Join-Path $PSScriptRoot 'tiktok-beste.ps1')   # de best bekeken clips met een klik naar TikTok
. (Join-Path $PSScriptRoot 'leren.ps1')      # leren uit wegswipers, kijktijd en weergaven; wie kijkt er
. (Join-Path $PSScriptRoot 'doorkliks.ps1')  # welke clips brengen mensen naar je stream
$script:TelefoonMap = $(if ($env:CLIPPOSTER_TESTROOT) { Join-Path (Join-Path $env:CLIPPOSTER_TESTROOT 'AppData') 'Kliplab' } else { Join-Path $env:APPDATA 'Kliplab' })

function Write-Log([string]$t) {
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $t
    Begrens-Log $LogFile
    try { Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8 } catch { }
    if (-not $script:HasGui) { Write-Host $line }
}

# Tekst op het klembord. Windows laat maar een programma tegelijk toe: houdt een ander het net vast, dan een paar keer
# opnieuw. Geeft $true als de tekst er echt op staat, zodat Kliplab nooit zegt dat iets gekopieerd is terwijl dat niet zo is.
function Zet-Klembord([string]$tekst) {
    if (-not $tekst) { return $false }
    $kaal = { param($x) ([string]$x -replace '\s+', ' ').Trim() }
    $fout = ''
    for ($i = 0; $i -lt 10; $i++) {
        if ($i) { Start-Sleep -Milliseconds 100 }
        try {
            Set-Clipboard -Value $tekst -ErrorAction Stop
            if ((& $kaal (Get-Clipboard -Raw -ErrorAction Stop)) -eq (& $kaal $tekst)) { return $true }
        } catch { $fout = $_.Exception.Message }
    }
    Write-Log ('Kopiëren naar het klembord lukte niet' + $(if ($fout) { ': ' + $fout } else { '.' }))
    return $false
}

function Load-Json($path, $default) {
    if (Test-Path -LiteralPath $path) { try { return (Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { } }
    return $default
}
# Veilig opslaan: eerst naar een tijdelijk bestand, dan in één keer vervangen (met reservekopie .bak).
# Valt de stroom uit tijdens het opslaan, dan blijft het oude bestand heel.
function Save-Json($path, $obj) {
    $tmp = $path + '.tmp'
    $obj | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $tmp -Encoding UTF8
    if (Test-Path -LiteralPath $path) { [IO.File]::Replace($tmp, $path, $path + '.bak') }
    else { Move-Item -LiteralPath $tmp -Destination $path }
}
function Set-Prop($obj, [string]$name, $value) {
    if ($obj.PSObject.Properties.Name -contains $name) { $obj.$name = $value }
    else { $obj | Add-Member -NotePropertyName $name -NotePropertyValue $value }
}

# Gestart voor een extra kanaal (-Kanaal <naam>)? Alleen een kanaal dat al bestaat: een tikfout in een
# Windows-taak mag nooit stilletjes een nieuw, leeg kanaal maken.
if ($Kanaal) {
    $startSlug = Get-KanaalSlug $Kanaal
    if (-not (Test-KanaalBestaat $startSlug)) {
        $m = ('Het kanaal "{0}" bestaat niet (meer) in {1}. Er wordt niets gepost.' -f $Kanaal, $MerkDe)
        Write-Log $m   # in het logboek van het hoofdkanaal
        if ($script:HasGui -and -not $AlsModule) { [System.Windows.Forms.MessageBox]::Show($m, $Merk) | Out-Null }
        if ($AlsModule) { throw $m }
        exit 1
    }
    Set-KanaalPaden $startSlug
}

# ---------------------------------------------------------------- instellingen
$DefaultCfg = [pscustomobject]@{
    Versie        = 5
    # Is het instelscherm al een keer opgeslagen? (Anders opent het vanzelf bij de eerste start.)
    Ingesteld     = $false
    # Naam van het YouTube-kanaal (alleen voor meldingen en het venster).
    KanaalNaam    = ''
    # Map met de clips. Leeg = Video's\Kliplab\Socials (oudere installaties: Bureaublad\Clips voor socials).
    ClipsMap      = ''
    Privacy       = 'public'
    # Vaste posttijden voor automatisch posten (4 per dag). Niet precies op het hele uur: minder druk bij YouTube.
    Tijden        = @('12:07', '16:04', '19:06', '21:03')
    # Games, herkend aan de hashtags in de tekst (zonder #, kleine letters).
    Games         = @()
    # Om en om posten in deze volgorde. Andere games schuiven er af en toe tussen.
    Rotatie       = @()
    # Moet elke clip een herkende game hebben? (Nee = onbekende games gaan als "Overig" mee.)
    GameVerplicht = $false
    # Moet een clip in "Vandaag posten" een regel "Origineel: Kliplab ..." hebben? (Voorkomt dubbel posten
    # als dezelfde clip ook als OBS-replay in de clipsmap staat.)
    OrigineelVerplicht = $false
    # Streams waarvan clips van de muziek-game alleen met muziek eronder gepost worden (bijv. geluid met echo).
    EchoDatums    = @()
    MuziekGame    = ''
    # Het YouTube-kanaal-ID. Gaat een upload naar een ander kanaal, dan stopt automatisch posten.
    # Leeg = wordt bij de eerste geslaagde upload vanzelf ingevuld.
    KanaalId      = ''
    LaatsteGame   = ''
    # Aantal posts uit de hoofdrotatie sinds de laatste "andere" game.
    SindsExtra    = 0
    # Regel die onder elke YouTube-beschrijving komt (bijv. je Twitch-link). Leeg = geen regel.
    TwitchRegel   = ''
    # Pushmeldingen op de telefoon via de gratis app ntfy (onderwerp wordt bij de eerste start gemaakt).
    NtfyTopic     = ''
    # Muziek onder clips: volume van het spelgeluid en van de muziek.
    GameVolume    = 0.35
    MuziekVolume  = 0.85
    MuziekIndex   = 0
    # Zoveel clips met muziek wil de taak minstens klaar hebben staan; anders maakt hij er zelf bij.
    MinGtaKlaar   = 3
    # Laatst voorgestelde TikTok-inplantijd.
    TikTokLaatsteSlot = ''
    AutoGepauzeerd = $false
    AutoReden     = ''
    # Datum van de laatste melding 'bijna geen clips meer' (een keer per dag).
    LaagGemeld    = ''
    # Viraal-score (Kliplab zet die bij het maken van een staande clip): clips onder deze score gaan niet
    # vanzelf online, maar staan bij Overgeslagen en kunnen met de hand. 0 = alles posten.
    MinScore      = 30
    # Eerst testen: een nieuwe clip gaat eerst alleen naar Instagram, en pas naar YouTube als hij het daar goed doet
    # (zie "eerst testen op Instagram"). Werkt alleen als automatisch posten ook naar Instagram gaat.
    EerstTesten   = $true
    # Volgorde per game: false = de nieuwste stream eerst (sinds 1.24), true = de oudste clip eerst.
    OudsteEerst   = $false
    # Laten twee clips (bijna) hetzelfde moment zien, dan gaat alleen de sterkste vanzelf online. false = allebei.
    OverlapOverslaan = $true
    # Op deze posttijd gaat de beste clip van de game die aan de beurt is. Leeg = vanzelf: uit de cijfers
    # (knop Cijfers, en een keer per week vanzelf), en zolang die er niet zijn de tijd het dichtst bij 19:00.
    BesteTijd     = ''
    CijfersDatum  = ''
    # Soort kanaal: waar gaat het over, waar komen de video's vandaan, wat is het doel, en de kleur in Kliplab.
    # Leeg = zoals Kliplab altijd werkte (gamen en streamen). Zie Get-KanaalProfiel.
    Onderwerp     = ''
    Bron          = ''
    Doel          = ''
    Kleur         = ''
    # Familievlog: zijn de video's gemaakt voor kinderen? (Een kinderkanaal staat altijd op ja.)
    VoorKinderen  = $false
    # AI of animatie: lijkt het beeld of de stem echt (bijvoorbeeld een nagemaakte stem)? Dan het AI-label aan.
    AiEcht        = $false
}
function Complete-Cfg { foreach ($p in $DefaultCfg.PSObject.Properties) { if (-not ($script:Cfg.PSObject.Properties.Name -contains $p.Name)) { Set-Prop $script:Cfg $p.Name $p.Value } } }
function Save-Cfg { Save-Json $ConfigFile $script:Cfg }
# Instellingen van het gekozen kanaal inlezen (bij het starten, en als je in Kliplab van kanaal wisselt).
function Initialize-Cfg {
    $script:Cfg = Load-Json $ConfigFile $null
    if (-not $script:Cfg -and (Test-Path -LiteralPath $ConfigFile)) {
        # config.json bestaat maar is onleesbaar: eerst de reservekopie, en anders stoppen (nooit overschrijven:
        # dan zou de kanaalcontrole wegvallen en kunnen clips dubbel gepost worden).
        $script:Cfg = Load-Json ($ConfigFile + '.bak') $null
        if ($script:Cfg) { Write-Log 'config.json was onleesbaar; de reservekopie (config.json.bak) is gebruikt.'; Save-Json $ConfigFile $script:Cfg }
        else {
            $m = 'De instellingen (config.json in ' + $AppDir + ') zijn onleesbaar en er is geen bruikbare reservekopie. Uit veiligheid wordt er niets gepost. Herstel of verwijder het bestand.'
            Write-Log $m
            if ($script:HasGui) { [System.Windows.Forms.MessageBox]::Show($m, $Merk) | Out-Null }
            if ($AlsModule) { throw $m }
            exit 1
        }
    }
    $cfgVersie = 0
    if ($script:Cfg -and ($script:Cfg.PSObject.Properties.Name -contains 'Versie')) { $cfgVersie = [int]$script:Cfg.Versie }
    if (-not $script:Cfg -or $cfgVersie -lt 4) {
        # Nieuwe installatie (of heel oude versie): beginnen met de standaardinstellingen.
        $old = $script:Cfg
        $script:Cfg = $DefaultCfg.PSObject.Copy()
        if ($old -and ($old.PSObject.Properties.Name -contains 'Privacy') -and $old.Privacy) { $script:Cfg.Privacy = [string]$old.Privacy }
        Save-Json $ConfigFile $script:Cfg
    } elseif ($cfgVersie -eq 4) {
        # Overstap van versie 4: wat al in config.json stond blijft staan, de rest krijgt de standaardwaarde.
        $script:Cfg.Versie = 5
        Save-Json $ConfigFile $script:Cfg
    }
    Complete-Cfg
    if (-not $script:Cfg.NtfyTopic) {
        $chars = 'abcdefghijkmnpqrstuvwxyz23456789'.ToCharArray()
        $rnd = New-Object byte[] 12; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($rnd)
        $pre = ([string]$script:Cfg.KanaalNaam).ToLower() -replace '[^a-z0-9]', ''
        if (-not $pre) { $pre = 'clipposter' }
        $script:Cfg.NtfyTopic = $pre + '-' + (-join ($rnd | ForEach-Object { $chars[$_ % $chars.Length] }))
        Save-Cfg
    }
}
Initialize-Cfg
# Naam voor in meldingen: de kanaalnaam, of "je kanaal".
function Get-KanaalTekst { if ([string]$script:Cfg.KanaalNaam) { return [string]$script:Cfg.KanaalNaam } else { return 'je eigen kanaal' } }
# "het kanaal X" of "je eigen kanaal" (anders staat er "kies het kanaal je eigen kanaal").
function Get-KanaalKeuze { if ([string]$script:Cfg.KanaalNaam) { return ('het kanaal ' + [string]$script:Cfg.KanaalNaam) } else { return 'je eigen kanaal' } }

# Mappen (de clipsmap is instelbaar).
# Als onderdeel van Kliplab: dezelfde mappen als in Kliplab > Instellingen (SocialsMap en AiMap).
function Get-KliplabMap([string]$naam) {
    if ($env:CLIPPOSTER_TESTROOT -or $Merk -ne 'Kliplab') { return '' }
    try { return [string](Get-Content -LiteralPath (Join-Path $env:APPDATA 'Kliplab\instellingen.json') -Raw -Encoding UTF8 | ConvertFrom-Json).$naam } catch { return '' }
}
# Standaard clipsmap: Video's\Kliplab\Socials. Staat de oude map Bureaublad\Clips voor socials er nog, dan die.
function Get-StandaardClipsmap {
    $oud = Join-Path $Desktop 'Clips voor socials'
    if ($env:CLIPPOSTER_TESTROOT -or (Test-Path -LiteralPath $oud)) { return $oud }
    return (Join-Path $VideosDir 'Kliplab\Socials')
}
# Standaard clipsmap van een extra kanaal: Video's\Kliplab\Kanalen\<naam>.
function Get-StandaardKanaalmap([string]$slug) { return (Join-Path (Join-Path (Join-Path $VideosDir 'Kliplab') 'Kanalen') $slug) }
# De clipsmap die een kanaal echt gebruikt. Een extra kanaal valt nooit terug op de map van de stream
# (Kliplab > Instellingen > SocialsMap): dan zou het de clips van het hoofdkanaal kunnen posten.
function Get-EffectieveClipsmap($cfg, [string]$slug) {
    $m = $(if ($cfg -and ($cfg.PSObject.Properties.Name -contains 'ClipsMap')) { [string]$cfg.ClipsMap } else { '' })
    if ($slug) { if (-not $m) { $m = Get-StandaardKanaalmap $slug }; return $m }
    if (-not $m) { $m = Get-KliplabMap 'SocialsMap' }
    if (-not $m -or $env:CLIPPOSTER_TESTROOT) { $m = Get-StandaardClipsmap }
    return $m
}
function Set-Folders {
    $m = Get-EffectieveClipsmap $script:Cfg $script:KanaalSlug
    $script:SocialsDir = $m
    $script:VandaagDir = Join-Path $m 'Vandaag posten'
    $script:GepostDir  = Join-Path $m 'Gepost'
    $script:MuziekDir  = Join-Path $m 'Muziek'
    $script:InstaDir   = Join-Path $m 'Instagram posten'
    if ($script:KanaalSlug) { $script:AiDir = Join-Path $m 'AI-clips'; return }   # AI-clips horen bij de stream
    $ai = Get-KliplabMap 'AiMap'
    if (-not $ai -and -not $env:CLIPPOSTER_TESTROOT -and $Merk -eq 'Kliplab' -and -not (Test-Path -LiteralPath (Join-Path $VideosDir 'AI-clips'))) { $ai = Join-Path $VideosDir 'Kliplab\AI-clips' }
    $script:AiDir      = $(if ($ai) { $ai } else { Join-Path $VideosDir 'AI-clips' })
}
Set-Folders

# ---------------------------------------------------------------- kanalen beheren
# Alle kanalen: eerst het hoofdkanaal (Slug ''), dan de extra kanalen op naam.
function Get-Kanalen {
    $lijst = New-Object System.Collections.Generic.List[object]
    $bc = Load-Json (Join-Path $BasisAppDir 'config.json') $null
    $lijst.Add([pscustomobject]@{
        Slug = ''; Naam = $(if ($bc -and [string]$bc.KanaalNaam) { [string]$bc.KanaalNaam } else { 'Hoofdkanaal' })
        KanaalId = $(if ($bc) { [string]$bc.KanaalId } else { '' }); Map = (Get-EffectieveClipsmap $bc '')
        Profiel = (Get-KanaalProfiel $bc)
    })
    foreach ($d in @(Get-ChildItem -LiteralPath (Get-KanalenMap) -Directory -ErrorAction SilentlyContinue | Sort-Object Name)) {
        $c = Load-Json (Join-Path $d.FullName 'config.json') $null
        if (-not $c) { continue }
        $lijst.Add([pscustomobject]@{
            Slug = $d.Name; Naam = $(if ([string]$c.KanaalNaam) { [string]$c.KanaalNaam } else { $d.Name })
            KanaalId = [string]$c.KanaalId; Map = (Get-EffectieveClipsmap $c $d.Name)
            Profiel = (Get-KanaalProfiel $c)
        })
    }
    return $lijst.ToArray()
}
function Format-Pad([string]$p) {
    try { return ([IO.Path]::GetFullPath($p)).TrimEnd('\', '/') } catch { return ([string]$p).TrimEnd('\', '/') }
}
# Gebruikt een ander kanaal deze clipsmap al? Dan de naam van dat kanaal, anders ''.
function Get-AnderKanaalMetMap([string]$map) {
    if (-not $map) { return '' }
    $mijn = Format-Pad $map
    foreach ($k in Get-Kanalen) { if ($k.Slug -ne $script:KanaalSlug -and (Format-Pad $k.Map) -ieq $mijn) { return [string]$k.Naam } }
    return ''
}
# Hoort dit YouTube-kanaal (ID) al bij een ander kanaal in Kliplab? Dan de naam daarvan, anders ''.
function Get-AnderKanaalMetYouTube([string]$id) {
    if (-not $id) { return '' }
    foreach ($k in Get-Kanalen) { if ($k.Slug -ne $script:KanaalSlug -and [string]$k.KanaalId -eq $id) { return [string]$k.Naam } }
    return ''
}
# ---------------------------------------------------------------- soort kanaal (wat post je?)
# Per kanaal drie vragen: waar gaat het over (onderwerp), waar komen je video's vandaan (bron) en wat is je doel.
# Daaruit volgen de YouTube-categorie, de labels (kinderen, AI, reclame), de regels, de volgorde van de wachtrij
# en de kleur van het kanaal in Kliplab. Nog niets gekozen = zoals Kliplab altijd werkte (gamen en streamen),
# zodat een bestaand kanaal niets merkt tot je zelf een soort kiest.
$KanaalGroepen = [ordered]@{ vermaak = 'Vermaak'; kennis = 'Kennis'; leven = 'Hobby en leven'; familie = 'Familie'; organisatie = 'Organisatie'; anders = 'Iets anders' }
function New-Onderwerp([string]$code, [string]$naam, [string]$groep, [string]$cat) { return [pscustomobject]@{ Code = $code; Naam = $naam; Groep = $groep; Categorie = $cat } }
# Categorie = YouTube-categorie (snippet.categoryId): 2 auto's, 10 muziek, 15 dieren, 17 sport, 19 reizen en evenementen,
# 20 gaming, 22 mensen en blogs, 23 comedy, 24 entertainment, 25 nieuws en politiek, 26 tips en stijl,
# 27 onderwijs, 28 wetenschap en techniek, 29 goede doelen en activisme.
$KanaalOnderwerpen = @(
    (New-Onderwerp 'gamen' 'Gamen en streamen' 'vermaak' '20'), (New-Onderwerp 'humor' 'Humor' 'vermaak' '23'),
    (New-Onderwerp 'muziek' 'Muziek en dj' 'vermaak' '10'), (New-Onderwerp 'podcast' 'Podcast' 'vermaak' '24'),
    (New-Onderwerp 'nieuws' 'Nieuws en uitleg' 'kennis' '25'), (New-Onderwerp 'les' 'Les en tutorial' 'kennis' '27'),
    (New-Onderwerp 'tech' 'Tech en reviews' 'kennis' '28'), (New-Onderwerp 'geld' 'Geld en beleggen' 'kennis' '27'),
    (New-Onderwerp 'gezondheid' 'Gezondheid en sport' 'kennis' '17'),
    (New-Onderwerp 'vlog' 'Vlog' 'leven' '22'), (New-Onderwerp 'eten' 'Eten' 'leven' '26'), (New-Onderwerp 'reizen' 'Reizen' 'leven' '19'),
    (New-Onderwerp 'autos' "Auto's" 'leven' '2'), (New-Onderwerp 'dieren' 'Dieren' 'leven' '15'),
    (New-Onderwerp 'mode' 'Mode en beauty' 'leven' '26'), (New-Onderwerp 'diy' 'Kunst en DIY' 'leven' '26'),
    (New-Onderwerp 'familievlog' 'Familievlog' 'familie' '22'), (New-Onderwerp 'kinderen' 'Kinderkanaal' 'familie' '24'),
    (New-Onderwerp 'bedrijf' 'Bedrijf of webshop' 'organisatie' '22'), (New-Onderwerp 'lokaal' 'Lokale zaak' 'organisatie' '22'),
    (New-Onderwerp 'vacatures' 'Vacatures' 'organisatie' '22'), (New-Onderwerp 'evenementen' 'Evenementen' 'organisatie' '19'),
    (New-Onderwerp 'vereniging' 'Vereniging, school of goed doel' 'organisatie' '29'),
    (New-Onderwerp 'anders' 'Iets anders' 'anders' '22')
)
$KanaalBronnen = [ordered]@{ stream = 'Stream of game-opname'; lang = 'Lange video of podcast'; telefoon = 'Telefoon of camera'; ai = 'AI of animatie'; anderen = "Video's van anderen" }
$KanaalDoelen = [ordered]@{ geld = 'Geld via het platform'; klanten = 'Klanten'; sponsors = 'Sponsors'; familie = 'Alleen familie en vrienden' }
# Kleuren voor een kanaal: hoofdkleur (A1) en de kleur waar het verloop naartoe loopt (A2). Allemaal licht genoeg
# voor donkere tekst op de hoofdknoppen.
$KanaalKleuren = [ordered]@{
    limoen   = @{ Naam = 'Limoen';   A1 = '#C8F560'; A2 = '#38E1F0' }
    oranje   = @{ Naam = 'Oranje';   A1 = '#FFA24C'; A2 = '#FF6B6B' }
    roze     = @{ Naam = 'Roze';     A1 = '#FF6FB5'; A2 = '#B48CFF' }
    geel     = @{ Naam = 'Geel';     A1 = '#FFE066'; A2 = '#C8F560' }
    blauw    = @{ Naam = 'Blauw';    A1 = '#5AA9FF'; A2 = '#5CF0E6' }
    turkoois = @{ Naam = 'Turkoois'; A1 = '#38E1F0'; A2 = '#8B7CFF' }
    paars    = @{ Naam = 'Paars';    A1 = '#A78BFA'; A2 = '#F472B6' }
}
$GroepKleur = @{ vermaak = 'limoen'; kennis = 'oranje'; leven = 'roze'; familie = 'geel'; organisatie = 'blauw'; anders = 'turkoois' }
$CvdmCheck = 'https://www.cvdm.nl/voor-mediamakers/video-uploaders/video-uploader-registreren/doe-de-registratiecheck/'

# Wat de soort van een kanaal betekent voor posten. $cfg = instellingen van een kanaal (standaard het gekozen kanaal).
function Get-KanaalProfiel($cfg = $script:Cfg) {
    $o = ''; $b = ''; $d = ''; $kleur = ''
    if ($cfg) { $o = [string]$cfg.Onderwerp; $b = [string]$cfg.Bron; $d = [string]$cfg.Doel; $kleur = [string]$cfg.Kleur }
    $ingesteld = [bool]$o
    $ow = @($KanaalOnderwerpen | Where-Object { $_.Code -eq $o }) | Select-Object -First 1
    if (-not $ow) { $ow = @($KanaalOnderwerpen | Where-Object { $_.Code -eq $(if ($ingesteld) { 'anders' } else { 'gamen' }) })[0] }
    if (-not $KanaalBronnen.Contains($b)) { $b = $(if ($ow.Code -eq 'gamen') { 'stream' } else { 'telefoon' }) }
    if (-not $KanaalDoelen.Contains($d)) { $d = 'geld' }
    if (-not $KanaalKleuren.Contains($kleur)) { $kleur = $GroepKleur[$ow.Groep] }
    $aiEcht = [bool]($cfg -and $cfg.AiEcht); $kids = [bool]($cfg -and $cfg.VoorKinderen)
    return [pscustomobject]@{
        Ingesteld = $ingesteld; Onderwerp = $ow.Code; OnderwerpNaam = $ow.Naam; Groep = $ow.Groep; GroepNaam = $KanaalGroepen[$ow.Groep]
        Bron = $b; BronNaam = $KanaalBronnen[$b]; Doel = $d; DoelNaam = $KanaalDoelen[$d]
        Categorie = $ow.Categorie
        # Gemaakt voor kinderen (YouTube): een kinderkanaal altijd, een familievlog als je dat aangeeft.
        VoorKinderen = (($ow.Code -eq 'kinderen') -or ($ow.Code -eq 'familievlog' -and $kids))
        # AI-label: alleen bij echt ogende AI-beelden of een nagemaakte stem (een tekenfilm hoeft het niet).
        AiLabel = ($b -eq 'ai' -and $aiEcht)
        NieuwsteEerst = ($ow.Code -eq 'nieuws'); BronVerplicht = ($ow.Code -eq 'nieuws')
        DatumBelangrijk = ($ow.Code -eq 'evenementen' -or $ow.Code -eq 'vacatures')
        EigenMerk = ($d -eq 'klanten'); Sponsors = ($d -eq 'sponsors'); NietOpenbaar = ($d -eq 'familie')
        Games = ($ow.Code -eq 'gamen')
        # Clips die Kliplab zelf uit opnames knipt (met clip-hulp, viraal-score en hooktekst).
        Clips = ($b -eq 'stream' -or $b -eq 'lang')
        KorteClips = (($ow.Code -eq 'gamen' -or $ow.Code -eq 'humor' -or $ow.Code -eq 'muziek') -or $b -eq 'stream')
        Kleur = $kleur; A1 = $KanaalKleuren[$kleur].A1; A2 = $KanaalKleuren[$kleur].A2
    }
}
# "Nieuws en uitleg  ·  AI of animatie  ·  Geld via het platform"
function Get-KanaalSoortTekst($p = (Get-KanaalProfiel)) { return ('{0} · {1} · {2}' -f $p.OnderwerpNaam, $p.BronNaam, $p.DoelNaam) }
# Goed om te weten bij deze soort kanaal (regels van Kliplab, de platforms en de Nederlandse wet), in gewone taal.
function Get-KanaalWaarschuwingen($p = (Get-KanaalProfiel)) {
    $w = New-Object System.Collections.Generic.List[string]
    if ($p.BronVerplicht) { $w.Add('Elke video heeft een regel "Bron: ..." in de tekst nodig. Zonder bron gaat hij niet online.') }
    if ($p.DatumBelangrijk) { $w.Add('Zet een regel "DATUM: 20-12-2026" (of "TOT: ...") in de .txt. Na die dag post Kliplab de video niet meer.') }
    if ($p.Sponsors) { $w.Add('Reclame? Zet "RECLAME: merknaam" in de .txt. Kliplab zet dan #adv in de tekst en de reclamemelding aan op YouTube. Op TikTok zet jij bekendmaken aan.') }
    if ($p.EigenMerk) { $w.Add('Je website, adres of openingstijden komen onder elke post (vaste regel).') }
    if ($p.Onderwerp -eq 'kinderen') { $w.Add('Gemaakt voor kinderen: YouTube zet dan onder meer de reacties uit.') }
    if ($p.Onderwerp -eq 'familievlog') { $w.Add('Verdien je geld met video''s waarin je kinderen regelmatig te zien zijn? De overheid werkt aan een ontheffingsplicht voor zulke vlogs. Die wet geldt nog niet.') }
    if ($p.Onderwerp -eq 'geld') { $w.Add('Beleggingsadvies geven mag alleen met een vergunning van de AFM, ook met een disclaimer erbij. Kliplab plaatst je video''s, maar controleert de inhoud niet.') }
    if ($p.Onderwerp -eq 'muziek' -or $p.Bron -eq 'anderen') { $w.Add('Muziek of beelden van anderen kunnen een claim opleveren. YouTube betaalt meestal niet voor hergebruikte video''s zonder eigen inbreng.') }
    if ($p.Bron -eq 'ai') { $w.Add('Lijkt een beeld of stem echt (bijvoorbeeld een nagemaakte stem)? Dan zet Kliplab het AI-label aan op YouTube en TikTok.') }
    if ($p.NietOpenbaar) { $w.Add('Op YouTube staan je video''s standaard verborgen (alleen met de link te zien). Instagram via Kliplab is altijd openbaar, daarom post Kliplab voor dit kanaal niet vanzelf naar Instagram.') }
    if ($p.Doel -ne 'familie') { $w.Add('Verdien je aan je video''s? Kijk met de registratiecheck van het Commissariaat voor de Media of je je moet registreren: ' + $CvdmCheck) }
    return $w.ToArray()
}
# De gekozen soort in de instellingen van een kanaal zetten. $soort: Onderwerp, Bron, Doel, Kleur, VoorKinderen,
# AiEcht en (optioneel) Regel, de vaste regel onder elke post.
function Set-KanaalSoort($cfg, $soort) {
    foreach ($n in 'Onderwerp', 'Bron', 'Doel', 'Kleur') { Set-Prop $cfg $n ([string]$soort.$n) }
    Set-Prop $cfg 'VoorKinderen' ([bool]$soort.VoorKinderen)
    Set-Prop $cfg 'AiEcht' ([bool]$soort.AiEcht)
    if ($null -ne $soort.Regel) { Set-Prop $cfg 'TwitchRegel' ([string]$soort.Regel).Trim() }
    # Alleen voor familie en vrienden: op YouTube standaard verborgen (alleen met de link te zien).
    if ([string]$soort.Doel -eq 'familie' -and [string]$cfg.Privacy -eq 'public') { $cfg.Privacy = 'unlisted' }
}

# Een extra kanaal maken. Geeft de mapnaam (slug) terug. $soort (optioneel): wat je op dit kanaal post (Set-KanaalSoort).
function New-Kanaal([string]$naam, $soort = $null) {
    $naam = ([string]$naam).Trim()
    $slug = Get-KanaalSlug $naam
    if (-not $slug) { throw 'Kies een naam met letters of cijfers.' }
    if (Test-KanaalBestaat $slug) { throw ('Er is al een kanaal met de naam "' + $slug + '".') }
    $map = Join-Path (Get-KanalenMap) $slug
    New-Item -ItemType Directory -Force -Path $map | Out-Null
    $clips = Get-StandaardKanaalmap $slug
    $cfg = $DefaultCfg.PSObject.Copy()
    $cfg.KanaalNaam = $naam
    $cfg.ClipsMap = $clips
    # Video's van buiten Kliplab (bijvoorbeeld uit HeyGen) hebben geen viraal-score: die gaan allemaal mee.
    $cfg.MinScore = 0
    # Iets later dan het hoofdkanaal, zodat twee kanalen niet op dezelfde minuut uploaden.
    $cfg.Tijden = @('12:37', '16:34', '19:36', '21:33')
    if ($soort) {
        Set-KanaalSoort $cfg $soort
        # Clips die Kliplab zelf maakt hebben wel een viraal-score: dan de zwakke niet vanzelf posten.
        if ([string]$soort.Bron -eq 'stream') { $cfg.MinScore = 30 }
    }
    # Meldingen komen in dezelfde telefoon-app binnen als die van het hoofdkanaal (met de kanaalnaam ervoor).
    $bc = Load-Json (Join-Path $BasisAppDir 'config.json') $null
    if ($bc) { foreach ($n in 'NtfyTopic', 'TelefoonIngesteld') { if (($bc.PSObject.Properties.Name -contains $n) -and $bc.$n) { Set-Prop $cfg $n $bc.$n } } }
    Save-Json (Join-Path $map 'config.json') $cfg
    foreach ($m in $clips, (Join-Path $clips 'Vandaag posten')) { New-Item -ItemType Directory -Force -Path $m | Out-Null }
    return $slug
}
# Wisselen naar een ander kanaal ('' = hoofdkanaal). Daarna werkt alles (posten, koppelen, taak) voor dat kanaal.
function Use-Kanaal([string]$slug) {
    if ($slug -and -not (Test-KanaalBestaat $slug)) { throw ('Het kanaal "' + $slug + '" bestaat niet.') }
    $vorige = [string]$script:KanaalSlug
    try { Set-KanaalPaden $slug; Initialize-Cfg; Set-Folders; Reload-State }
    catch {
        # Half gewisseld (bijv. onleesbare instellingen) mag nooit: dan terug naar het vorige kanaal, helemaal.
        $fout = $_
        try { Set-KanaalPaden $vorige; Initialize-Cfg; Set-Folders; Reload-State } catch { }
        throw $fout
    }
}

$script:PhoneLog = @()
# Pushmelding naar de telefoon (app "ntfy", abonneer op het onderwerp uit de knop "Telefoon").
# Er gaan alleen korte meldingen heen (titel van de clip, fout), geen inloggegevens.
function Send-PhoneCore([string]$title, [string]$msg, [string]$prio = 'default') {
    if (-not $script:Cfg.NtfyTopic) { return $false }
    # Extra kanaal: de kanaalnaam ervoor, zodat je ziet over welk kanaal een melding gaat.
    if ($script:KanaalSlug) { $title = '[' + (Get-KanaalTekst) + '] ' + $title }
    if ($env:CLIPPOSTER_TESTROOT) { $script:PhoneLog += ,('{0}: {1}' -f $title, $msg); return $true }   # testen: niet echt versturen
    try {
        $t = ($title -replace '[^\x20-\x7E]', '')   # kopteksten mogen alleen gewone tekens bevatten
        Invoke-RestMethod -TimeoutSec 15 -Method Post -Uri ('https://ntfy.sh/' + $script:Cfg.NtfyTopic) -Body ([Text.Encoding]::UTF8.GetBytes($msg)) `
            -Headers @{ Title = $t; Priority = $prio; Tags = 'clapper' } -ContentType 'text/plain; charset=utf-8' | Out-Null
        return $true
    } catch { return $false }
}
# Opnieuw inlezen: het venster en de automatische taak kunnen allebei iets veranderd hebben.
function Reload-Cfg {
    $c = Load-Json $ConfigFile $null
    if ($c -and ($c.PSObject.Properties.Name -contains 'Versie') -and [int]$c.Versie -ge 5) { $script:Cfg = $c; Complete-Cfg; Set-Folders }
}

# ---------------------------------------------------------------- wat al gepost is (per moment uit de stream)
# De status wordt steeds vers uit het bestand gelezen (Reload-State), vlak voordat iets wordt bekeken
# of veranderd. Zo kunnen het venster en de automatische taak elkaars werk niet overschrijven.
function Load-Status {
    foreach ($p in @($StatusFile, ($StatusFile + '.bak'))) {
        if (Test-Path -LiteralPath $p) { try { return (Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { } }
    }
    if (Test-Path -LiteralPath $StatusFile) { throw 'Het bestand met geposte clips (gepost-v4.json) is onleesbaar. Uit veiligheid wordt er niets gepost.' }
    return $null
}
function Reload-State {
    $script:Done = @{}
    $saved = Load-Status
    if ($saved) { foreach ($p in $saved.PSObject.Properties) { $script:Done[$p.Name] = $p.Value } }
}
Reload-State
function Save-Status {
    $o = New-Object psobject
    foreach ($k in ($script:Done.Keys | Sort-Object)) { $o | Add-Member -NotePropertyName $k -NotePropertyValue $script:Done[$k] }
    Save-Json $StatusFile $o
}
function Get-State([string]$key) {
    if (-not $script:Done.ContainsKey($key)) { $script:Done[$key] = [pscustomobject]@{ youtube = ''; kanaal = ''; tiktok = $false; datum = ''; verkeerd = ''; fouten = 0 } }
    $s = $script:Done[$key]
    foreach ($n in 'youtube', 'kanaal', 'tiktok', 'datum', 'verkeerd', 'fouten', 'muziekFouten', 'instagram', 'twitch', 'twitchFouten', 'instaPogingen', 'storingen', 'test') {
        if (-not ($s.PSObject.Properties.Name -contains $n)) { Set-Prop $s $n $(if ($n -eq 'tiktok') { $false } elseif ($n -like '*outen' -or $n -in 'instaPogingen', 'storingen') { 0 } else { '' }) }
    }
    return $s
}

# Slot: er kan per kanaal maar één upload tegelijk lopen (venster of automatische taak). $LockFile staat in Set-KanaalPaden.
function Enter-UploadLock {
    if (Test-Path -LiteralPath $LockFile) {
        $age = (Get-Date) - (Get-Item -LiteralPath $LockFile).LastWriteTime
        if ($age.TotalMinutes -lt 60) { return $false }   # ouder dan een uur: vastgelopen, opnieuw pakken
        Remove-Item -LiteralPath $LockFile -Force -ErrorAction SilentlyContinue
    }
    try {
        $fs = [IO.File]::Open($LockFile, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
        $b = [Text.Encoding]::UTF8.GetBytes(("{0} {1}" -f $PID, (Get-Date -Format s)))
        $fs.Write($b, 0, $b.Length); $fs.Close()
        return $true
    } catch { return $false }
}
function Exit-UploadLock { Remove-Item -LiteralPath $LockFile -Force -ErrorAction SilentlyContinue }

# Geheimen (de inlogsleutel van YouTube) worden versleuteld met Windows (DPAPI).
function Protect-Text([string]$plain) { ConvertTo-SecureString $plain -AsPlainText -Force | ConvertFrom-SecureString }
function Unprotect-Text([string]$enc) {
    $sec = ConvertTo-SecureString $enc
    $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}

function Send-Phone([string]$title, [string]$msg, [string]$prio = 'default') { [void](Send-PhoneCore $title $msg $prio) }

# ---------------------------------------------------------------- clips herkennen
# Sleutel van een moment: "Kliplab 2026-11-19 16-47-23 moment 15" -> "2026-11-19 16-47-23 m15" (oude naam: "Replay ...")
function Get-MomentKey([string]$s) {
    if ($s -match '(?:Kliplab|Replay) (\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2})(?: moment (\d+))?') {
        if ($Matches[2]) { return ('{0} m{1:D2}' -f $Matches[1], [int]$Matches[2]) }
        return $Matches[1]
    }
    return ''
}

# Waarom kan Kliplab een staande clip niet in de wachtrij zetten op grond van zijn naam? '' = naam is goed.
# $key: de sleutel uit Get-MomentKey ('' = niet herkend), $bekend: sleutels die al bij een andere clip horen.
function Get-ClipnaamProbleem([string]$base, [string]$key, $bekend) {
    $voorbeeld = 'verwacht "Kliplab JJJJ-MM-DD UU-MM-SS moment NN - staand.mp4"'
    if (-not (Is-Clipnaam $base)) { return ('naam niet herkend: begint niet met "Kliplab " ({0})' -f $voorbeeld) }
    if (-not $key) {
        if ($base -match '^\S+ \d{4}-\d{2}-\d{2}(?! \d{2}-\d{2}-\d{2})') { return ('naam niet herkend: tijd na de datum ontbreekt of heeft een andere vorm ({0})' -f $voorbeeld) }
        return ('naam niet herkend ({0})' -f $voorbeeld)
    }
    if ($bekend -and $bekend.ContainsKey($key)) { return ('dubbel: er staat al een staande clip van hetzelfde moment ({0}) in de clipsmap' -f $key) }
    return ''
}

# Bestanden in de clipsmap die Kliplab nooit als clip ziet, en waar anders niets over gezegd wordt:
#  - een "- tekst.txt" zonder "- staand.mp4" ernaast (en ook niet in Gepost): de video ontbreekt;
#  - een staande video met een net andere naam ("- staand (1).mp4", "-staand.mp4", ".MP4" ...).
# Geeft meldingen voor Controle van de wachtrij. Leeg = niets gevonden.
function Get-LosseBestanden([string]$map, [string]$gepost) {
    $uit = New-Object System.Collections.Generic.List[string]
    if (-not $map -or -not (Test-Path -LiteralPath $map)) { return $uit.ToArray() }
    $files = @(Get-ChildItem -LiteralPath $map -File -ErrorAction SilentlyContinue)
    $namen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($f in $files) { [void]$namen.Add($f.Name) }
    $zonder = @($files | Where-Object { $_.Name -match '^(Kliplab|Replay) .* - tekst\.txt$' } | Where-Object {
        $v = ($_.Name -replace ' - tekst\.txt$', '') + ' - staand.mp4'
        -not $namen.Contains($v) -and -not ($gepost -and (Test-Path -LiteralPath (Join-Path $gepost $v)))
    } | Sort-Object Name)
    if ($zonder.Count) {
        $lijst = (@($zonder | Select-Object -First 3 | ForEach-Object { $_.Name }) -join ', ') + $(if ($zonder.Count -gt 3) { (' en nog {0}' -f ($zonder.Count - 3)) } else { '' })
        $uit.Add(('{0} tekst(en) zonder staande video: {1}. Zonder "- staand.mp4" met dezelfde naam komt zo''n clip niet in de wachtrij en niet op je telefoon. Is het maken mislukt of nog bezig, of is de video verplaatst of hernoemd?' -f $zonder.Count, $lijst))
    }
    foreach ($f in @($files | Where-Object { $_.Name -match '(?i)staand' -and $_.Extension -ieq '.mp4' -and $_.Name -notmatch ' - staand\.mp4$' } | Sort-Object Name)) {
        $uit.Add(('Video met een afwijkende naam: {0}. Kliplab ziet alleen staande clips die eindigen op " - staand.mp4". Hernoem hem, dan komt hij in de wachtrij.' -f $f.Name))
    }
    return $uit.ToArray()
}

# Titel uit een bestandsnaam: zonder volgnummer en zonder "- MUZIEK" / "- staand" / "- tekst".
function Get-CleanTitle([string]$base) {
    $t = $base -replace '^\d+\s*-\s*', ''
    for ($i = 0; $i -lt 3; $i++) { $t = $t -replace '\s*-\s*(MUZIEK|staand|tekst)\s*$', '' }
    return $t.Trim()
}

# De game herkennen aan de hashtags (instelbaar bij Instellingen).
function Get-GameFromText([string]$text) {
    foreach ($g in @($script:Cfg.Games)) {
        if (-not $g -or -not $g.Naam) { continue }
        foreach ($t in @($g.Tags)) {
            $t = ([string]$t).Trim().TrimStart('#')
            if ($t -and $text -match ('(?i)#' + [regex]::Escape($t) + '\b')) { return [string]$g.Naam }
        }
    }
    return ''
}
# De game uit een bestandsnaam (bijv. "12 - Titel - GTA 6.mp4").
function Get-GameFromName([string]$name) {
    # Alleen hele woorden: "GTA 6" of "gta6" in de naam, maar niet "arma" in "Karma".
    $w1 = ' ' + (($name.ToLower() -replace '[^a-z0-9]+', ' ').Trim()) + ' '
    $w2 = $w1 -replace '([a-z]) (?=\d)', '$1'          # "gta 6" -> "gta6"
    foreach ($g in @($script:Cfg.Games)) {
        if (-not $g -or -not $g.Naam) { continue }
        $cands = @((([string]$g.Naam).ToLower() -replace '[^a-z0-9]+', ' ').Trim()) + @($g.Tags | ForEach-Object { ([string]$_).Trim().TrimStart('#').ToLower() })
        foreach ($c in $cands) {
            if ($c.Length -lt 3) { continue }
            $c2 = $c -replace '([a-z]) (?=\d)', '$1'
            if ($w1.Contains(' ' + $c + ' ') -or $w2.Contains(' ' + $c2 + ' ')) { return [string]$g.Naam }
        }
    }
    return ''
}
function Get-GameProbleem {
    $tags = @(@($script:Cfg.Games) | ForEach-Object { @($_.Tags) | Select-Object -First 1 } | Where-Object { $_ } | ForEach-Object { '#' + ([string]$_).TrimStart('#') })
    if ($tags.Count) { return ('game onbekend (geen {0} in de tekst)' -f ($tags -join ' of ')) }
    return 'game onbekend (stel bij Instellingen in aan welke hashtags je games herkend worden)'
}

# Korte titel uit de eerste zin van de tekst (zonder emoji en hashtags), met de game erachter.
function Get-TitleFromText([string]$text, [string]$game) {
    $first = ''
    foreach ($l in ($text -split "`r?`n")) { $c = ($l -replace '#\S+', '').Trim(); if ($c) { $first = $c; break } }
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $first.ToCharArray()) {
        $code = [int]$ch
        if ([char]::IsSurrogate($ch) -or ($code -ge 0x2190 -and $code -le 0x2BFF) -or $code -eq 0xFE0F -or $code -eq 0x200D) { [void]$sb.Append([char]0x1F); continue }
        [void]$sb.Append($ch)
    }
    # Een emoji tussen twee zinnen ("struik [emoji] Niemand ziet ons") werkt als zinseinde.
    $t = $sb.ToString() -replace ('([^.!?\s])\s*' + [char]0x1F + '[\s' + [char]0x1F + ']*(?=[A-Z])'), '$1. '
    $t = ($t -replace [string][char]0x1F, ' ' -replace '\s+', ' ').Trim()
    # Aanhalingstekens (ook de schuine varianten, als tekencode) aan begin en eind weghalen.
    $q = "'" + '"' + [char]0x2018 + [char]0x2019 + [char]0x201C + [char]0x201D
    $t = $t.TrimStart($q.ToCharArray())
    $ell = [string][char]0x2026
    $t = $t.Replace($ell, '...')
    # Zinnen tot er minstens 25 tekens zijn ("..." hoort bij de grap, dus daar loopt de zin door).
    $zinnen = [regex]::Matches($t, '.+?(?:(?<!\.)[.!?](?!\.)[' + [regex]::Escape($q) + ']?(?=\s|$)|$)')
    $res = ''
    foreach ($m in $zinnen) {
        $z = $m.Value.Trim(); if (-not $z) { continue }
        $kandidaat = ($res + ' ' + $z).Trim()
        if ($res -and $kandidaat.Length -gt 70) { break }
        $res = $kandidaat
        if ($res.Length -ge 25) { break }
    }
    if ($res) { $t = $res }
    # Te lang: afkappen bij een heel woord, met "..." erachter.
    if ($t.Length -gt 70) {
        # Liefst afkappen na "..." of bij een komma, dan pas bij een heel woord.
        $head = $t.Substring(0, 70)
        $e3 = $head.LastIndexOf('...')
        $cm = $head.LastIndexOf(', ')
        if ($e3 -ge 20) { $t = $head.Substring(0, $e3 + 3) }
        elseif ($cm -ge 25) { $t = $head.Substring(0, $cm) }
    }
    if ($t.Length -gt 70) {
        $cut = $t.Substring(0, 70)
        $sp = $cut.LastIndexOf(' ')
        if ($sp -gt 30) { $cut = $cut.Substring(0, $sp) }
        $t = $cut.TrimEnd(' ,;:-'.ToCharArray()) + '...'
    }
    # Een losse punt aan het eind weg (vraag- en uitroeptekens en "..." blijven staan).
    if ($t -match '[^.]\.$') { $t = $t.Substring(0, $t.Length - 1) }
    $t = $t.Trim((' -,:;' + [char]0x2013 + $q).ToCharArray())
    if (-not $t) { $t = 'Clip' }
    # De game erachter, behalve als hij al in de titel staat ("Zo snel kan het gaan in Arma Reforger").
    if ($game -and $t.IndexOf($game, [StringComparison]::OrdinalIgnoreCase) -lt 0) { $t = '{0} | {1}' -f $t, $game }
    return $t
}

# Een datum zoals mensen hem typen: 20-12-2026, 2026-12-20, 20/12/2026, 20 december 2026 of 20 december.
# Zonder jaartal: dit jaar (of volgend jaar als die dag al ruim voorbij is). $null = geen datum.
function ConvertFrom-NlDatum([string]$s) {
    $s = ([string]$s).Trim().TrimEnd('.').Trim()
    if (-not $s) { return $null }
    $nl = [Globalization.CultureInfo]::GetCultureInfo('nl-NL')
    $dt = [datetime]::MinValue
    $f = [string[]]@('yyyy-MM-dd', 'd-M-yyyy', 'd-M-yy', 'd/M/yyyy', 'd.M.yyyy', 'd MMMM yyyy', 'dddd d MMMM yyyy')
    if ([datetime]::TryParseExact($s, $f, $nl, [Globalization.DateTimeStyles]::AllowWhiteSpaces, [ref]$dt)) { return $dt.Date }
    if ([datetime]::TryParseExact($s, [string[]]@('d MMMM', 'd-M', 'd/M', 'dddd d MMMM'), $nl, [Globalization.DateTimeStyles]::AllowWhiteSpaces, [ref]$dt)) {
        $dt = $dt.Date
        if ($dt -lt (Get-Date).Date.AddDays(-60)) { $dt = $dt.AddYears(1) }
        return $dt
    }
    return $null
}
function Format-NlDatum($d) { if (-not $d) { return '' }; return ([datetime]$d).ToString('d MMMM yyyy', [Globalization.CultureInfo]::GetCultureInfo('nl-NL')) }
# Regels in de .txt die alleen voor Kliplab zijn. Ze gaan niet mee in de tekst van de post.
#   DATUM: 20-12-2026  (of TOT: ...)   na die dag wordt de video niet meer gepost (evenement, vacature)
#   RECLAME: merknaam  (of RECLAME)    de video is reclame: melding op YouTube en TikTok, #adv in de tekst
#   GEEN RECLAME                       geen reclame, ook al staat er bijvoorbeeld "sponsor" in de tekst
function Split-Stuurregels([string]$text) {
    $res = @{ Text = [string]$text; Tot = $null; Reclame = $null; Merk = '' }
    if (-not $text) { return $res }
    $blijf = New-Object System.Collections.Generic.List[string]
    $weg = $false
    foreach ($l in ($text -split "`r?`n")) {
        if ($l -match '^\s*(?:DATUM|TOT(?: EN MET)?|SLUITDATUM|EINDDATUM)\s*:\s*(.+?)\s*$') {
            $dt = ConvertFrom-NlDatum $Matches[1]
            if ($dt) { if (-not $res.Tot -or $dt -lt $res.Tot) { $res.Tot = $dt }; $weg = $true; continue }
        }
        if ($l -match '^\s*GEEN\s+RECLAME\s*\.?\s*$') { $res.Reclame = $false; $weg = $true; continue }
        if ($l -match '^\s*RECLAME\s*(?::\s*(.*?))?\s*$') { $res.Reclame = $true; $res.Merk = [string]$Matches[1]; $weg = $true; continue }
        $blijf.Add($l)
    }
    # Alleen opnieuw opbouwen als er een regel weg is (anders blijft de tekst precies zoals hij was).
    $res.Text = $(if ($weg) { (($blijf -join "`r`n").Trim()) } else { ([string]$text).Trim() })
    return $res
}
# Herkenbare reclamemelding in de tekst (Reclamecode: reclame moet herkenbaar zijn, bijvoorbeeld met #adv of #spon).
$ReclameMelding = '(?i)(#(adv|spon|sponsored|ad|advertentie|reclame)\b|betaalde samenwerking|gesponsord door)'
# Woorden die op reclame wijzen (alleen gebruikt bij kanalen met sponsors als doel).
$ReclameSignaal = '(?i)(kortingscode|korting met (de )?code|affiliate|partnerlink|sponsor|gesponsord)'
# Een bronvermelding: "Bron: NOS" of "Bronnen: ...".
$BronRegel = '(?i)\bbron(nen)?\s*:\s*\S'

# Een .txt in het vaste formaat (YOUTUBE-TITEL: ... / TEKST (...): ... / --- voetnoot) opsplitsen.
function Split-ClipTxt([string]$raw) {
    $res = @{ Title = ''; Text = ''; Origineel = ''; Structured = $false; Tot = $null; Reclame = $null; Merk = '' }
    if ($raw -match '(?im)^\s*Origineel\s*:\s*(.+?)\s*$') { $res.Origineel = $Matches[1] }
    # Regels voor Kliplab (DATUM, RECLAME) mogen overal in het bestand staan.
    $sr = Split-Stuurregels $raw; $res.Tot = $sr.Tot; $res.Reclame = $sr.Reclame; $res.Merk = $sr.Merk
    if ($raw -notmatch '(?im)^\s*YOUTUBE-TITEL\s*:') { $res.Text = $sr.Text; return $res }
    $res.Structured = $true
    $title = ''; $body = New-Object System.Collections.Generic.List[string]; $mode = ''
    foreach ($l in ($raw -split "`r?`n")) {
        if ($l -match '^\s*YOUTUBE-TITEL\s*:\s*(.*)$') { $mode = 'titel'; if ($Matches[1].Trim()) { $title = $Matches[1].Trim() }; continue }
        if ($l -match '^\s*TEKST\b.*:\s*$') { $mode = 'tekst'; continue }
        if ($l -match '^\s*---\s*$') { break }
        if ($mode -eq 'titel' -and -not $title -and $l.Trim()) { $title = $l.Trim(); continue }
        if ($mode -eq 'tekst') { $body.Add($l) }
    }
    $res.Title = $title
    $res.Text = (Split-Stuurregels (($body -join "`r`n").Trim())).Text
    return $res
}

function Read-Text([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    return ([IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)).Trim([char]0xFEFF).Trim()
}

# Titels uit Videos\AI-clips\<game>\NN - Titel.mp4, gekoppeld aan het moment via de bestandsgrootte
# van het origineel (Videos\AI-clips\Kliplab ... moment NN.mp4). Kleine verschillen (< 0,1%) mogen.
function Get-AiTitleIndex {
    $index = @{}
    if (-not (Test-Path -LiteralPath $AiDir)) { return $index }
    $named = New-Object System.Collections.Generic.List[object]
    foreach ($d in (Get-ChildItem -LiteralPath $AiDir -Directory -ErrorAction SilentlyContinue)) {
        if ($d.Name -like '_*') { continue }
        foreach ($f in (Get-ChildItem -LiteralPath $d.FullName -Filter *.mp4 -File -ErrorAction SilentlyContinue)) {
            $named.Add([pscustomobject]@{ Size = [double]$f.Length; Title = (Get-CleanTitle $f.BaseName); Game = $d.Name; Used = $false })
        }
    }
    $origs = @()
    foreach ($dir in @($AiDir, (Join-Path $AiDir '_Originelen'))) {
        $origs += @(Get-ChildItem -LiteralPath $dir -Filter '*.mp4' -File -ErrorAction SilentlyContinue | Where-Object { Is-Clipnaam $_.Name })
    }
    # Eerst de beste (kleinste verschil) koppelingen, zodat elke titel maar één keer gebruikt wordt.
    $pairs = New-Object System.Collections.Generic.List[object]
    foreach ($o in $origs) {
        $key = Get-MomentKey $o.BaseName; if (-not $key) { continue }
        foreach ($n in $named) {
            $diff = [math]::Abs($n.Size - [double]$o.Length) / [math]::Max(1, [double]$o.Length)
            if ($diff -le 0.001) { $pairs.Add([pscustomobject]@{ Key = $key; N = $n; Diff = $diff }) }
        }
    }
    foreach ($p in ($pairs | Sort-Object Diff)) {
        if ($index.ContainsKey($p.Key) -or $p.N.Used) { continue }
        $p.N.Used = $true
        $index[$p.Key] = @{ Title = $p.N.Title; Game = $p.N.Game }
    }
    return $index
}

function New-Clip {
    return [pscustomobject]@{
        Key = ''; Game = ''; Title = ''; Text = ''; Mp4 = ''; Txt = ''; Bron = ''; Nr = 0
        Probleem = ''; MuziekNodig = $false; Gepost = $false; TikTok = $false; TikTokInbox = $false; YouTubeId = ''; Instagram = $false
        Score = -1; Label = ''; Soort = ''; Hook = ''; Zwak = $false; ZwakReden = ''; Conclusie = ''
        # Eerst zelf nakijken (Nakijken = de reden), en of dat door je privélijst komt: 'gevonden' of 'onbekend' (zie prive-controle.ps1).
        Nakijken = ''; Prive = ''
        # Gevonden toen de clip al online stond: dezelfde reden, en de dag waarop (zie Uitspraak-ControleerKlaar).
        Uitspraak = ''; UitspraakOp = ''
        # Uit de .txt (zie Split-Stuurregels): niet meer posten na Tot, reclame ja/nee, en wanneer hij klaarkwam.
        Tot = $null; Reclame = $false; ReclameRegel = $null; Merk = ''; Toegevoegd = [datetime]::MinValue
        # Wanneer het moment echt gebeurde (UTC, uit info.json), en of je de clip zelf hebt goed- of afgekeurd (zie Set-Overlap).
        Van = $null; Einde = $null; Goed = $false; Afgekeurd = $false
        # Test op Instagram: '' (nog niet getest), 'loopt', 'goed', 'af' of 'onbekend' (geen uitslag: gaat gewoon door).
        Test = ''; TestViews = 0
    }
}

# Waarom kreeg een clip een lage viraal-score? In gewone taal, uit info.json (werkt ook voor clips die er al staan).
# De score kijkt vooral naar het geluid: zonder lach, gil of harde roep komt een clip bijna nooit boven de 45.
function Get-ZwakReden($info) {
    if (-not $info) { return '' }
    $menu = 0.0; try { if ($null -ne $info.menu -and [string]$info.menu -ne '') { $menu = [double]$info.menu } } catch { }
    if ($menu -ge 0.25) { return 'veel menu, laadscherm, wachtrij of pauzescherm in beeld' }
    $kaart = 0.0; try { if ($null -ne $info.kaart -and [string]$info.kaart -ne '') { $kaart = [double]$info.kaart } } catch { }
    if ($kaart -ge 0.6) { return 'bijna alleen de landkaart in beeld' }
    $stil = 0.0; try { if ($null -ne $info.stil -and [string]$info.stil -ne '') { $stil = [double]$info.stil } } catch { }
    if ($stil -ge 0.8) { return 'het beeld staat stil en jullie zijn niet te zien, waarschijnlijk je start- of pauzescherm' }
    $donker = 0.0; try { if ($null -ne $info.donker -and [string]$info.donker -ne '') { $donker = [double]$info.donker } } catch { }
    if ($donker -ge 0.8) { return 'het spel is bijna zwart en jullie zijn niet te zien' }
    if ([string]$info.gesprek -match '^\d+$') { return ('gesprek niet sterk genoeg, {0} van 10' -f [string]$info.gesprek) }
    if ([string]$info.keuze -eq 'rustig') { return 'geen lach, gil of harde roep gehoord' }
    if ([string]$info.claude -match '^[1-4]([.,]\d+)?$') { return ('Claude gaf een {0} van 10' -f [string]$info.claude) }
    return 'start en hoogtepunt niet sterk genoeg'
}

# Is er iets gezegd dat je eerst zelf moet horen (discriminatie, bedreiging, misbruik, privegegevens)? '' = nee.
# Kliplab verwijdert niets: zo'n clip gaat alleen niet vanzelf online, welke score hij ook heeft.
function Get-NakijkReden($info) {
    if (-not $info -or -not ($info.PSObject.Properties.Name -contains 'nakijken')) { return '' }
    $s = @(@($info.nakijken) | ForEach-Object { [string]$_ } | Where-Object { $_ })
    if (-not $s.Count) { return '' }
    return ('eerst zelf luisteren, mogelijk ' + ($s -join ' en '))
}

# Viraal-gegevens die Kliplab bij het maken van een staande clip bewaart ("Kliplab ... - info.json":
# score, soort moment, hooktekst, sterke start, ondertitels). $null = geen (bijv. een oudere clip).
function Get-ClipInfo([string]$key) {
    $base = Get-OriginalName $key
    if (-not $base -or -not (Is-Clipnaam $base)) { return $null }
    foreach ($d in @($SocialsDir, $GepostDir)) {
        foreach ($b in @($base, ($base -replace '^Kliplab ', 'Replay '))) {
            $p = Join-Path $d ($b + ' - info.json')
            if (Test-Path -LiteralPath $p) { $j = Load-Json $p $null; if ($j) { return $j } }
        }
    }
    return $null
}

# Waar staat het origineel van een clip (de OBS-replay waar de staande clip van gemaakt is)? $null = niet gevonden.
function Find-Origineel([string]$base, [string[]]$mappen) {
    foreach ($m in @($mappen)) {
        if (-not $m) { continue }
        foreach ($b in @($base, ($base -replace '^Kliplab ', 'Replay '))) {
            $p = Join-Path $m ($b + '.mp4')
            if (Test-Path -LiteralPath $p) { return $p }
        }
    }
    return $null
}
# Clips die nog niet op YouTube staan en opnieuw gemaakt kunnen worden (het origineel staat nog in een van $mappen).
# Zonder -OokNieuwe alleen clips die nog zonder de viraal-functies zijn gemaakt: zonder info.json, of met een
# info.json zonder "keuze" (dan liep de sterke start niet, bijvoorbeeld omdat Python ontbrak).
function Get-OpnieuwKandidaten([string[]]$mappen, [switch]$OokNieuwe) {
    $uit = New-Object System.Collections.Generic.List[object]
    foreach ($c in @(Get-AllClips)) {
        if ($c.Gepost) { continue }
        $base = Get-OriginalName $c.Key
        if (-not (Is-Clipnaam $base)) { continue }
        if (-not $OokNieuwe) {
            $info = Load-Json (Join-Path $SocialsDir ($base + ' - info.json')) $null
            if ($info -and [string]$info.keuze) { continue }
        }
        if (-not (Find-Origineel $base $mappen)) { continue }
        $uit.Add($c)
    }
    return $uit.ToArray()
}

# Alle clips die er nu klaarstaan (nog niet in "Gepost").
function Get-AllClips {
    Reload-State
    Reload-Cfg
    # Een extra kanaal met dezelfde clipsmap als een ander kanaal zou de clips van dat kanaal posten. Dan stopt
    # dit kanaal (het andere kanaal gaat gewoon door) tot het een eigen map heeft.
    if ($script:KanaalSlug) {
        $ander = Get-AnderKanaalMetMap $SocialsDir
        if ($ander) { throw ('Dit kanaal gebruikt dezelfde map met clips als het kanaal "{0}" ({1}). Kies bij Posttijden en regels een eigen map. Tot die tijd wordt er voor dit kanaal niets gepost.' -f $ander, $SocialsDir) }
    }
    $list = New-Object System.Collections.Generic.List[object]
    $keys = @{}
    $ai = Get-AiTitleIndex
    $echo = @($script:Cfg.EchoDatums)

    # 1. Vandaag posten (deze hebben voorrang: daar zit muziek onder en een eigen titel)
    foreach ($f in (Get-ChildItem -LiteralPath $VandaagDir -Filter *.mp4 -File -ErrorAction SilentlyContinue)) {
        $c = New-Clip
        $c.Mp4 = $f.FullName; $c.Bron = 'Vandaag posten'
        if ($f.BaseName -match '^(\d+)') { $c.Nr = [int]$Matches[1] }
        $c.Txt = Join-Path $f.DirectoryName ($f.BaseName + '.txt')
        $raw = Read-Text $c.Txt
        if ($null -eq $raw) { $c.Probleem = 'geen .txt met tekst'; $raw = '' }
        $parts = Split-ClipTxt $raw
        $c.Text = $parts.Text
        $c.Tot = $parts.Tot; $c.ReclameRegel = $parts.Reclame; $c.Merk = [string]$parts.Merk; $c.Toegevoegd = $f.LastWriteTime
        $c.Key = Get-MomentKey $parts.Origineel
        if (-not $c.Key) { $c.Key = Get-MomentKey $f.BaseName }
        if (-not $c.Key) {
            $c.Key = 'vandaag:' + $f.BaseName
            if ($script:Cfg.OrigineelVerplicht -and -not $c.Probleem) { $c.Probleem = 'geen regel "Origineel: Kliplab ..." in de .txt (anders kan hij dubbel gepost worden)' }
        }
        $c.Game = Get-GameFromText $c.Text
        if (-not $c.Game) { $c.Game = Get-GameFromName $f.BaseName }
        $c.Title = $parts.Title
        if (-not $c.Title -and $ai.ContainsKey($c.Key)) { $c.Title = '{0} | {1}' -f $ai[$c.Key].Title, $ai[$c.Key].Game }
        if (-not $c.Title) { $c.Title = Get-CleanTitle $f.BaseName }
        if (-not $c.Text -and -not $c.Probleem) { $c.Probleem = 'tekst is leeg' }
        if (-not $c.Game -and -not $c.Probleem -and $script:Cfg.GameVerplicht) { $c.Probleem = Get-GameProbleem }
        $list.Add($c); $keys[$c.Key] = $true
    }

    # 2. Staande clips in de clipsmap (Socials)
    $vanVandaag = @{} + $keys
    foreach ($f in (Get-ChildItem -LiteralPath $SocialsDir -Filter '* - staand.mp4' -File -ErrorAction SilentlyContinue)) {
        $c = New-Clip
        $c.Mp4 = $f.FullName; $c.Bron = 'Socials'
        $c.Key = $(if (Is-Clipnaam $f.Name) { Get-MomentKey $f.BaseName } else { '' })
        if ($c.Key -and $vanVandaag.ContainsKey($c.Key)) { continue }   # dubbel: de versie in Vandaag posten wint
        # Naam niet herkend of twee clips met hetzelfde moment: niet stil overslaan, maar laten zien waarom niet.
        $fout = Get-ClipnaamProbleem $f.BaseName $c.Key $keys
        if ($fout) {
            $c.Key = 'onbekend:' + $f.BaseName; $c.Title = $f.BaseName; $c.Probleem = $fout
            $c.Toegevoegd = $f.LastWriteTime
            $list.Add($c); continue
        }
        $c.Txt = Join-Path $f.DirectoryName (($f.BaseName -replace '\s*-\s*staand$', '') + ' - tekst.txt')
        $raw = Read-Text $c.Txt
        if ($null -eq $raw) { $c.Probleem = 'geen tekst.txt'; $raw = '' }
        # Een lege video (0 bytes) is mislukt of nog niet klaar: uploaden mislukt dan elke keer.
        if ($f.Length -eq 0 -and -not $c.Probleem) { $c.Probleem = 'video is leeg (0 bytes): het maken is mislukt of nog bezig' }
        $parts = Split-ClipTxt $raw
        $c.Text = $parts.Text
        $c.Tot = $parts.Tot; $c.ReclameRegel = $parts.Reclame; $c.Merk = [string]$parts.Merk; $c.Toegevoegd = $f.LastWriteTime
        $c.Game = Get-GameFromText $c.Text
        if (-not $c.Game -and $ai.ContainsKey($c.Key)) { $c.Game = $ai[$c.Key].Game }
        # De titel komt uit dezelfde tekst als de beschrijving, zodat ze altijd bij elkaar passen.
        # Alleen als er geen tekst is, wordt de naam uit Videos\AI-clips gebruikt.
        if ($c.Text) { $c.Title = Get-TitleFromText $c.Text $c.Game }
        elseif ($ai.ContainsKey($c.Key)) { $c.Title = '{0} | {1}' -f $ai[$c.Key].Title, $c.Game }
        if (-not $c.Game -and -not $c.Probleem -and $script:Cfg.GameVerplicht) { $c.Probleem = Get-GameProbleem }
        if (-not $c.Text -and -not $c.Probleem) { $c.Probleem = 'tekst is leeg' }
        $datum = $c.Key.Substring(0, [math]::Min(10, $c.Key.Length))
        # Stream met slecht geluid (bijv. echo): clips van de muziek-game, en voor de zekerheid ook clips
        # waarvan de game niet uit de tekst blijkt, gaan pas met muziek eronder.
        $mg = [string]$script:Cfg.MuziekGame
        if ($echo -contains $datum -and ((-not $mg) -or $c.Game -eq $mg -or -not (Get-GameFromText $c.Text))) { $c.MuziekNodig = $true }
        $list.Add($c); $keys[$c.Key] = $true
    }

    $profiel = Get-KanaalProfiel
    $tel = Telefoon-Lees $script:TelefoonMap
    $prive = Prive-Lees $script:TelefoonMap
    $testen = Test-EerstTesten
    foreach ($c in $list) {
        $s = Get-State $c.Key
        $c.YouTubeId = [string]$s.youtube
        $c.Gepost = [bool]([string]$s.youtube)
        if ([int]$s.fouten -ge 3 -and -not $c.Probleem -and -not $c.Gepost) { $c.Probleem = 'upload 3 keer mislukt' }
        $c.TikTok = [bool]$s.tiktok
        $c.TikTokInbox = Test-InTikTokInbox $s   # al gestuurd, nog af te maken in de TikTok-app
        $c.Instagram = [bool]([string]$s.instagram)
        if ($c.Title.Length -gt 100) { $c.Title = $c.Title.Substring(0, 100).Trim() }
        # Viraal-score: zwakke clips gaan niet vanzelf online (wel met de hand).
        $info = Get-ClipInfo $c.Key
        if ($info) {
            if ($null -ne $info.score -and [string]$info.score -ne '') { $c.Score = [int]$info.score }
            $c.Label = [string]$info.label; $c.Soort = [string]$info.soort; $c.Hook = [string]$info.hook; $c.Conclusie = [string]$info.conclusie
            if ($info.PSObject.Properties.Name -contains 'twitch' -and $info.twitch) { $c.Van = Twitch-IsoTijd $info.twitch.van; $c.Einde = Twitch-IsoTijd $info.twitch.tot }
            $min = [int]$script:Cfg.MinScore
            # Label Zwak telt ook (de grens ligt op 45, de minimale score staat meestal lager); 0 = alles posten.
            if ($min -gt 0 -and $c.Score -ge 0 -and ($c.Score -lt $min -or $c.Label -eq 'Zwak') -and -not $c.Gepost) { $c.Zwak = $true; $c.ZwakReden = Get-ZwakReden $info }
            # Een uitspraak die je eerst zelf moet horen: ook met een hoge score, en ook als de minimale score op 0 staat.
            $nk = Get-NakijkReden $info
            if ($nk -and -not $c.Gepost) { $c.Zwak = $true; $c.ZwakReden = $nk; $c.Nakijken = $nk }
            if ($nk -and $c.Gepost -and ($info.PSObject.Properties.Name -contains 'nakijkOnline') -and [string]$info.nakijkOnline) { $c.Uitspraak = $nk; $c.UitspraakOp = [string]$info.nakijkOnline }
        }
        # Clips keuren op je telefoon: goedgekeurd = mag (ook met een lage score), afgekeurd of nog niet gekeurd = wacht.
        if (-not $c.Gepost -and $c.Bron -eq 'Socials') {
            $tn = ((Split-Path $c.Mp4 -Leaf) -replace '\s*-\s*staand\.mp4$', '')
            # (Een clip om eerst zelf na te kijken kun je ook goedkeuren als keuren op de telefoon uit staat.)
            $pg = $tel.Clips.PSObject.Properties[$tn]
            if ((Telefoon-IsGoed $tel $tn) -or ($c.Nakijken -and $pg -and [string]$pg.Value.Status -eq 'goed')) { $c.Goed = $true; $c.Zwak = $false; $c.ZwakReden = ''; $c.Nakijken = '' }
            else {
                $rd = Telefoon-Reden $tel $SocialsDir $tn
                $c.Afgekeurd = ($rd -like 'afgekeurd*')
                if ($rd -and -not $c.Probleem) { $c.Probleem = $rd }
            }
        }
        if ($prive.Aan) { Set-Prive $c $prive $tel }
        Set-KanaalRegels $c $profiel
        if ($testen -and -not $c.Gepost) {
            $c.Test = Get-TestStand $s
            if ($c.Test) { $c.TestViews = [int]$s.testViews }
            if ($c.Test -eq 'af') { $c.Zwak = $true; $c.ZwakReden = Get-TestTekst $c }
        }
    }
    if ([bool]$script:Cfg.OverlapOverslaan) { Set-Overlap $list }
    return $list.ToArray()
}

# Je privélijst toepassen: staat er iets van in de clip, dan gaat hij niet vanzelf online en staat hij bij Te keuren. Ook niet
# als Kliplab nog niet weet wat er gezegd wordt. Goedgekeurd na de laatste wijziging van de lijst: dan mag hij.
function Set-Prive($c, $lijst, $tel) {
    if (-not $c.Mp4) { return }
    foreach ($n in @((Get-OriginalName $c.Key), ((Split-Path $c.Mp4 -Leaf) -replace '\s*-\s*staand\.mp4$', ''))) {
        if (Prive-IsGoed $tel $n $lijst) { $c.Goed = $true; return }
    }
    $r = Prive-Controleer $script:TelefoonMap $lijst $c.Mp4 $c.Title $c.Text $c.Hook
    if (-not $r.Soort) { return }
    if ($c.Gepost -and $r.Soort -ne 'gevonden') { return }
    $c.Prive = $r.Soort
    if ($c.Gepost) { return }   # staat al online; Kliplab zet hem dan niet ook nog vanzelf op Instagram of Twitch
    $c.Goed = $false
    if ($r.Reden -like 'eerst zelf*') { $c.Nakijken = $r.Reden }
    if (-not $c.Probleem -or ($c.Nakijken -and $c.Probleem -eq 'wacht op je goedkeuring')) { $c.Probleem = $r.Reden }
}
# Clips die wachten tot jij ze nakijkt, of tot Kliplab ze beluisterd heeft. Wat je al afkeurde telt niet mee.
function Get-NakijkClips($all) { return @($all | Where-Object { $_ -and -not $_.Gepost -and -not $_.Afgekeurd -and ($_.Nakijken -or $_.Prive -eq 'onbekend') }) }
# Hoeveel clips moet je eerst zelf nakijken, en hoeveel worden er nog beluisterd?
function Get-NakijkTekst($all) {
    $w = @(Get-NakijkClips $all)
    $n = @($w | Where-Object { $_.Nakijken }).Count
    $l = $w.Count - $n
    $t = ''
    if ($n) { $t += (' {0} clip(s) moet je eerst zelf nakijken (Clips > Te keuren).' -f $n) }
    if ($l) { $t += (' {0} clip(s) worden nog beluisterd voor je privélijst; laat de clip-hulp aan staan.' -f $l) }
    return $t
}

# Clips die al online stonden toen Kliplab er iets in hoorde dat misschien niet online mag. Na 30 dagen noemt Kliplab ze niet
# meer: dan heb je ze beluisterd of laten staan. Kliplab haalt zelf niets weg. '' = geen.
function Get-UitspraakOnlineTekst($all, [datetime]$nu = (Get-Date)) {
    $grens = $nu.AddDays(-30).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
    $w = @($all | Where-Object { $_ -and $_.Uitspraak -and [string]$_.UitspraakOp -ge $grens } | Sort-Object Key -Descending)
    if (-not $w.Count) { return '' }
    $toon = @($w | Select-Object -First 5 | ForEach-Object { '"{0}" ({1}: {2})' -f $_.Title, (Get-OriginalName $_.Key), ($_.Uitspraak -replace '^eerst zelf luisteren, ', '') }) -join ', '
    if ($w.Count -gt 5) { $toon += (' en nog {0}' -f ($w.Count - 5)) }
    $een = ($w.Count -eq 1)
    return ('{0} al online terwijl er misschien iets in gezegd wordt dat niet online mag: {1}. Luister {2} zelf na en haal weg wat echt niet kan (YouTube, Instagram). Kliplab stelt {2} niet meer voor TikTok voor en probeert {2} niet opnieuw op Instagram.' -f $(if ($een) { '1 clip staat' } else { '{0} clips staan' -f $w.Count }), $toon, $(if ($een) { 'hem' } else { 'ze' }))
}

# Welk deel (0 tot 1) van de kortste van twee clips zit ook in de andere? 0 = geen overlap of tijd onbekend.
function Get-OverlapDeel($a, $b) {
    if (-not $a.Van -or -not $a.Einde -or -not $b.Van -or -not $b.Einde) { return 0.0 }
    $van = $(if ($a.Van -gt $b.Van) { $a.Van } else { $b.Van }); $tot = $(if ($a.Einde -lt $b.Einde) { $a.Einde } else { $b.Einde })
    $kort = [math]::Min(($a.Einde - $a.Van).TotalSeconds, ($b.Einde - $b.Van).TotalSeconds)
    if ($kort -le 0) { return 0.0 }
    return [math]::Max(0.0, ($tot - $van).TotalSeconds / $kort)
}
# Twee keer vlak na elkaar op F9, of F9 op een moment dat Kliplab zelf ook koos: dan zie je hetzelfde twee keer.
# Overlapt minstens 30 procent van de kortste clip, dan gaat alleen de sterkste vanzelf online: eerst wat al gepost is,
# dan wat je zelf goedkeurde, dan de hoogste score. De andere staat bij Overgeslagen met de reden; er wordt niets
# weggegooid. Een clip die je zelf goedkeurt gaat altijd door. Clips die zelf niet online gaan, houden niets tegen.
# Een clip die op Instagram staat (of stond) houdt het moment wel bezet, ook als hij de test niet haalde: anders kwam de
# andere clip van dat moment er alsnog naast te staan.
function Set-Overlap($clips) {
    $rij = @($clips | Where-Object { $_.Van -and $_.Einde -and ($_.Gepost -or $_.Instagram -or (-not $_.Probleem -and -not $_.Zwak -and -not $_.MuziekNodig)) } |
        Sort-Object @{ Expression = { if ($_.Gepost) { 2 } elseif ($_.Instagram) { 1 } else { 0 } }; Descending = $true }, @{ Expression = { [int][bool]$_.Goed }; Descending = $true }, @{ Expression = { [int]$_.Score }; Descending = $true }, Key)
    $blijft = New-Object System.Collections.Generic.List[object]
    foreach ($c in $rij) {
        if (-not $c.Gepost -and -not $c.Goed -and $c.Test -notin 'loopt', 'goed', 'af') {
            $w = $null
            foreach ($b in $blijft) { if ((Get-OverlapDeel $c $b) -ge 0.3) { $w = $b; break } }
            if ($w) {
                $c.Probleem = ('zelfde moment als "{0}" ({1}), die {2}' -f $w.Title, $w.Key, $(if ($w.Gepost) { 'al online staat' } elseif ($w.Instagram) { $(if ([int](Get-State $w.Key).testViews -lt 0) { 'je van Instagram hebt gehaald' } else { 'al op Instagram staat' }) } elseif ($w.Goed) { 'je hebt goedgekeurd' } else { 'even sterk of sterker is' }))
                continue
            }
        }
        $blijft.Add($c)
    }
}

# Hoeveel clips wachten alleen nog op je goedkeuring ("Pas posten nadat ik een clip heb goedgekeurd" staat aan)?
function Get-KeurWacht($all) { return @($all | Where-Object { -not $_.Gepost -and [string]$_.Probleem -eq 'wacht op je goedkeuring' }).Count }
function Get-KeurWachtTekst([int]$n) {
    if (-not $n) { return '' }
    return ('{0} clip(s) wachten op je goedkeuring en gaan tot dan niet online. Keur ze bij Clips > Te keuren of op je telefoon. Of zet bij Instellingen > Koppelingen > Clips keuren op je telefoon het vinkje "Pas posten nadat ik een clip heb goedgekeurd" uit.' -f $n)
}
# Het vinkje uitzetten: posten gaat door zonder keuring (alleen afgekeurde clips niet). Alleen na een klik van de gebruiker.
function Set-PostenZonderKeuren {
    $slot = Telefoon-SlotOp
    try { $t = Telefoon-Lees $script:TelefoonMap; $t.VoorPosten = $false; Telefoon-Bewaar $script:TelefoonMap $t } finally { Telefoon-SlotAf $slot }
    Write-Log 'Clips keuren op je telefoon: posten gaat door zonder goedkeuring (gekozen op Overzicht).'
}

# ---------------------------------------------------------------- staat het posten stil?
# Automatisch posten staat aan en er liggen clips klaar, maar er is al een dag niets op YouTube of Instagram gezet.
# Dan moet Kliplab dat zelf zeggen, met de reden, ook als de Windows-taak helemaal niet meer draait.
# Zwakke en afgekeurde clips tellen niet mee: die houdt Kliplab met opzet tegen.
function Get-LaatstGepost {
    $laatst = $null; $d = [datetime]::MinValue
    foreach ($s in $script:Done.Values) {
        foreach ($n in 'datum', 'instaDatum') {
            $t = ([string]$s.$n).Trim(); if ($t.Length -lt 16) { continue }
            if ([datetime]::TryParseExact($t.Substring(0, 16), 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d)) {
                if ($null -eq $laatst -or $d -gt $laatst) { $laatst = $d }
            }
        }
    }
    return $laatst
}
# Geeft $null als alles loopt, anders de uren, de reden (Soort) en een zin voor het venster en de telefoon.
function Get-Stilstand($all, $q, [datetime]$nu = (Get-Date)) {
    $laatst = Get-LaatstGepost
    if ($null -eq $laatst) { return $null }                       # nog nooit gepost: niets om mee te vergelijken
    $keur = @($all | Where-Object { -not $_.Gepost -and [string]$_.Probleem -eq 'wacht op je goedkeuring' })
    $game = @($all | Where-Object { -not $_.Gepost -and [string]$_.Probleem -like 'game onbekend*' })
    $mis  = @($all | Where-Object { -not $_.Gepost -and [string]$_.Probleem -eq 'upload 3 keer mislukt' })
    $nakijk = @(Get-NakijkClips $all)                             # privélijst, of een uitspraak die je eerst zelf moet horen
    $wacht = @(@($q) + $keur + $nakijk + $game + $mis | Where-Object { $_ })
    if (-not $wacht.Count) { return $null }
    # Pas tellen vanaf het moment dat er iets klaarlag. Met een posttijd per dag zit er al 24 uur tussen twee posts.
    $sinds = @($wacht | ForEach-Object { [datetime]$_.Toegevoegd } | Sort-Object)[0]
    if ($sinds -lt $laatst) { $sinds = $laatst }
    $grens = $(if (@($script:Cfg.Tijden).Count -ge 2) { 24 } else { 26 })
    if (($nu - $sinds).TotalHours -lt $grens) { return $null }
    if (-not (Get-AutoTask)) { return $null }                     # automatisch posten staat uit: dat heb je zelf gekozen
    if ($script:Cfg.AutoGepauzeerd) { $soort = 'pauze'; $reden = 'Posten staat op pauze: ' + [string]$script:Cfg.AutoReden }
    elseif (@($q).Count) { $soort = 'taak'; $reden = ('Er staan {0} clip(s) in de wachtrij, maar het posten lukt niet of start niet. Open Kliplab en kijk bij Clips onderaan wat de laatste melding was.' -f @($q).Count) }
    elseif ($keur.Count) { $soort = 'keuren'; $reden = Get-KeurWachtTekst $keur.Count }
    elseif ($nakijk.Count) { $soort = 'nakijken'; $reden = (Get-NakijkTekst $all).Trim() }
    elseif ($game.Count) { $soort = 'game'; $reden = (Get-GeenGameTekst $all).Trim() }
    else { $soort = 'mislukt'; $reden = ('{0} clip(s) zijn 3 keer niet gelukt. Je vindt ze bij Clips > Overgeslagen.' -f $mis.Count) }
    return [pscustomobject]@{ Laatst = $laatst; Uren = [int][math]::Floor(($nu - $laatst).TotalHours); Soort = $soort; Reden = $reden
        Tekst = ('Er is sinds {0} om {1} niets gepost. {2}' -f (Format-NlDatum $laatst), $laatst.ToString('HH:mm', [Globalization.CultureInfo]::InvariantCulture), $reden) }
}
# Staat posten op pauze? Get-Stilstand zegt dat pas na een dag; dit meteen, want tot je iets doet gaat er niets online.
# Leest config.json zelf: de pauze wordt meestal gezet door de Windows-taak, terwijl het venster al open stond.
function Get-PauzeTekst {
    $c = Load-Json $ConfigFile $null
    if (-not $c -or -not $c.AutoGepauzeerd -or -not (Get-AutoTask)) { return '' }
    return ('Posten staat op pauze: ' + [string]$c.AutoReden).Trim()
}
# Verder posten (menu onder Automatisch: op pauze). Geeft de zin voor het venster terug.
function Resume-AutoPost {
    Reload-Cfg
    if (-not $script:Cfg.AutoGepauzeerd) { return 'Posten staat al niet meer op pauze.' }
    # Na een upload naar het verkeerde kanaal is de inlog weggegooid: eerst koppelen, dat haalt de pauze er zelf af.
    if (-not (Test-Path -LiteralPath $TokenFile)) { return 'LET OP: koppel eerst YouTube (Instellingen > Koppelingen > YouTube koppelen). Daarna gaat het posten vanzelf verder.' }
    $script:Cfg.AutoGepauzeerd = $false; $script:Cfg.AutoReden = ''; Save-Cfg
    Write-Log 'Posten gaat verder: de pauze is met de hand opgeheven.'
    return ('Posten gaat weer verder, op je vaste tijden ({0}).' -f (@($script:Cfg.Tijden) -join ', '))
}
# Een keer per dag een melding op de telefoon. De datum staat in een eigen bestandje, niet in config.json: deze controle
# draait los naast het venster en mag nooit een net gewijzigde instelling terugzetten.
function Get-StilGemeld { try { return ([IO.File]::ReadAllText((Join-Path $script:AppDir 'stilstand-gemeld.txt'))).Trim() } catch { return '' } }
function Invoke-Stilstand([datetime]$nu = (Get-Date)) {
    Reload-Cfg; Reload-State
    $vandaag = $nu.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
    # Vandaag al gemeld, hier of bij een lege wachtrij (Invoke-AutoPost)? Dan niet nog eens.
    if ((Get-StilGemeld) -eq $vandaag -or [string]$script:Cfg.LeegGemeld -eq $vandaag) { return $null }
    $all = @(Get-AllClips); $st = Get-Stilstand $all @(Get-Queue $all) $nu
    if (-not $st) { return $null }
    $gelukt = Send-PhoneCore ($Merk + ': er wordt niets gepost') $st.Tekst 'high'
    if ($script:Cfg.NtfyTopic -and -not $gelukt) { return $st }    # geen internet: over een uur opnieuw proberen
    Write-Log ('Posten staat stil. ' + $st.Tekst)
    [IO.File]::WriteAllText((Join-Path $script:AppDir 'stilstand-gemeld.txt'), $vandaag)
    return $st
}

# ---------------------------------------------------------------- eerst testen op Instagram
# Een nieuwe clip gaat eerst alleen naar Instagram. Na $TestUren uur telt Kliplab de weergaven en vergelijkt die met je
# laatste $TestVergelijk Reels. Zit de clip bij het beste derde deel, dan gaat hij ook naar YouTube (en daarna naar de
# lijst voor TikTok). De rest gaat niet vanzelf verder. Vergelijken met je eigen Reels werkt voor een klein en een groot
# account. Zijn er nog geen $TestNodig Reels gemeten, dan post Kliplab zoals altijd: YouTube en Instagram tegelijk.
$TestUren = 72
$TestMaxDagen = 7        # daarna nog geen cijfers: de clip gaat gewoon door, zodat een storing niets voorgoed tegenhoudt
$TestNodig = 5
$TestVergelijk = 20
$ProefVolgers = 200      # vanaf zoveel volgers laat Instagram proefreels toe (alleen te zien voor wie je nog niet volgt)
# Alleen voor clips uit streams en lange video's. Niet bij nieuws en bij clips met een einddatum: die zijn na 3 dagen verouderd.
function Test-EerstTesten {
    if (-not $script:Cfg.EerstTesten -or -not (Test-InstaAuto)) { return $false }
    $p = Get-KanaalProfiel
    return [bool]($p.Clips -and -not $p.NieuwsteEerst -and -not $p.DatumBelangrijk)
}
function Set-EerstTesten([bool]$aan) {
    Reload-Cfg; Set-Prop $script:Cfg 'EerstTesten' $aan; Save-Cfg
    Write-Log ('Eerst testen op Instagram: ' + $(if ($aan) { 'aan' } else { 'uit' }))
}
# Hoeveel uur staat de Reel online? -1 = onbekend.
function Get-ReelUren($s, [datetime]$nu = (Get-Date)) {
    $t = [string]$s.instaDatum; if (-not $t) { $t = [string]$s.datum }
    $d = [datetime]::MinValue
    if (-not [datetime]::TryParseExact($t, 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d)) { return -1.0 }
    return ($nu - $d).TotalHours
}
# Hoe staat het met de test van een clip die nog niet op YouTube staat? (Zie New-Clip voor de uitkomsten.)
function Get-TestStand($s, [datetime]$nu = (Get-Date)) {
    $ig = [string]$s.instagram
    if (-not $ig) { return $(if ([int]$s.instaPogingen -ge $script:InstaMaxPogingen) { 'onbekend' } else { '' }) }
    if ([string]$s.test -in 'goed', 'af') { return [string]$s.test }
    if ($null -ne $s.testViews -and [int]$s.testViews -lt 0) { return 'af' }     # de Reel is van Instagram gehaald
    if ($ig -notmatch '^\d+$') { return 'onbekend' }                             # het nummer van de Reel is niet bekend
    $uren = Get-ReelUren $s $nu
    if ($uren -lt 0 -or $uren -gt 24 * $TestMaxDagen) { return 'onbekend' }
    return 'loopt'
}
function Get-TestTekst($c) {
    $s = Get-State $c.Key
    switch ([string]$c.Test) {
        'loopt' { return ('test loopt, uitslag 3 dagen na het plaatsen ({0})' -f [string]$s.instaDatum) }
        'goed'  { return ('test geslaagd met {0} weergaven' -f [int]$s.testViews) }
        'af'    { return $(if ($null -ne $s.testViews -and [int]$s.testViews -lt 0) { 'de Reel staat niet meer op Instagram' } else { 'test op Instagram: {0} weergaven, nodig waren er {1}' -f [int]$s.testViews, [int]$s.testNodig }) }
        'onbekend' { return 'test zonder uitslag, gaat gewoon door' }
    }
    return ''
}
# De gemeten weergaven van de laatste Reels, nieuwste eerst.
function Get-TestMetingen {
    return @($script:Done.Values | Where-Object { [string]$_.instagram -match '^\d+$' -and $null -ne $_.testViews -and [int]$_.testViews -ge 0 } |
        Sort-Object { $d = [string]$_.instaDatum; if (-not $d) { $d = [string]$_.datum }; $d } -Descending |
        Select-Object -First $TestVergelijk | ForEach-Object { [int]$_.testViews })
}
# Vanaf hoeveel weergaven hoort een clip bij het beste derde deel? 0 = nog te weinig gemeten.
function Get-TestGrens($metingen) {
    $m = @(@($metingen) | Sort-Object -Descending)
    if ($m.Count -lt $TestNodig) { return 0 }
    return [math]::Max(1, [int]$m[[int][math]::Ceiling($m.Count / 3.0) - 1])
}
# Is deze Reel echt van Instagram gehaald? "Does not exist" zegt Instagram ook als er een ander account gekoppeld is of als
# de toestemming ontbreekt. Dus pas ja als het profiel wel andere Reels van Kliplab laat zien, en deze niet.
function Test-ReelWeg([string]$token, [string]$basis, [string]$id) {
    try { $r = Invoke-RestMethod -TimeoutSec 30 -Uri ($basis + '/' + $MetaVersie + '/' + [string](Get-Koppeling $InstaFile).IgId + '/media') -Body @{ fields = 'id'; limit = 100; access_token = $token } }
    catch { return $false }
    $opProfiel = @($r.data | Where-Object { $_ } | ForEach-Object { [string]$_.id })
    if ($opProfiel -contains $id) { return $false }
    return [bool]@($script:Done.Values | Where-Object { $opProfiel -contains [string]$_.instagram }).Count
}
# Haalt de weergaven op van Reels die lang genoeg online staan en beslist welke tests geslaagd zijn. Elke Reel wordt een
# keer gemeten, ook de Reels van voor deze functie: daar vergelijkt Kliplab mee.
function Update-TestUitslagen([datetime]$nu = (Get-Date)) {
    $token = Get-InstaToken; if (-not $token) { return }
    $basis = Get-InstaBasis (Get-Koppeling $InstaFile)
    Reload-State
    $open = @($script:Done.Keys | Where-Object { $s = $script:Done[$_]; [string]$s.instagram -match '^\d+$' -and $null -eq $s.testViews -and -not $s.testLeeg -and (Get-ReelUren $s $nu) -ge $TestUren } |
        Sort-Object @{ Expression = { [int][bool][string]$script:Done[$_].youtube } }, @{ Expression = { Get-ReelUren $script:Done[$_] $nu } } | Select-Object -First $TestVergelijk)
    $uit = @{}; $leeg = @(); $mis = 0; $gelukt = $false
    foreach ($k in $open) {
        $id = [string]$script:Done[$k].instagram
        try {
            $cijfers = Get-InstaReelCijfers $token $basis $id; $mis = 0; $gelukt = $true; Set-InstaMeetFout ''
            if (-not $cijfers.Leeg) { $uit[$k] = [int]$cijfers.Views; continue }
            # Instagram heeft (nog) geen cijfers: dat is iets anders dan 0 weergaven. Later opnieuw, na 7 dagen niet meer.
            Write-Log ('Test op Instagram: nog geen cijfers voor ' + $k + '.')
            if ((Get-ReelUren $script:Done[$k] $nu) -gt 24 * $TestMaxDagen) { $leeg += $k }
        }
        catch {
            $f = Get-WebFout $_
            $weg = ($f -match 'does not exist')
            if ($weg -and (Test-ReelWeg $token $basis $id)) { $uit[$k] = -1; $mis = 0; continue }
            $mis++
            $uitleg = $(if ($weg) { ('lukte niet: Instagram kent de Reel van {0} niet bij dit account. Heb je een ander Instagram-account gekoppeld, of mist Kliplab toestemming? Koppel Instagram dan opnieuw (Instellingen > Koppelingen).' -f $k) } else { Get-InstaUitleg $f })
            Write-Log ('Test op Instagram: cijfers ophalen ' + $uitleg)
            if ($uitleg -like 'nog geen toestemming*' -and -not $gelukt) { Set-InstaMeetFout 'toestemming' }
            if ($mis -ge 3 -or $uitleg -like 'nog geen toestemming*') { break }
        }
    }
    if ($uit.Count -or $leeg.Count) {
        Reload-State
        foreach ($k in $uit.Keys) { Set-Prop (Get-State $k) 'testViews' $uit[$k] }
        foreach ($k in $leeg) { Set-Prop (Get-State $k) 'testLeeg' $true }
        Save-Status
    }
    $grens = Get-TestGrens (Get-TestMetingen)
    if (-not $grens) { return }
    $meld = @()
    foreach ($k in @($script:Done.Keys)) {
        $s = $script:Done[$k]
        if ([string]$s.youtube -or [string]$s.test -or $null -eq $s.testViews -or [int]$s.testViews -lt 0) { continue }
        $goed = ([int]$s.testViews -ge $grens)
        Set-Prop $s 'test' $(if ($goed) { 'goed' } else { 'af' }); Set-Prop $s 'testNodig' $grens
        $meld += @{ Key = $k; Goed = $goed; Views = [int]$s.testViews; Proef = [bool]$s.proef }
    }
    if (-not $meld.Count) { return }
    Save-Status
    foreach ($m in $meld) { Write-Log ('Test op Instagram: {0} haalde {1} weergaven (nodig: {2}), {3}.' -f $m.Key, $m.Views, $grens, $(if ($m.Goed) { 'gaat door naar YouTube' } else { 'gaat niet verder' })) }
    $g = @($meld | Where-Object { $_.Goed })
    if ($g.Count) {
        $tekst = ('{0} van de {1} clips deden het goed op Instagram ({2} weergaven) en gaan nu ook naar YouTube.' -f $g.Count, $meld.Count, (@($g | ForEach-Object { $_.Views }) -join ', '))
        if (@($g | Where-Object { $_.Proef }).Count) { $tekst += ' Staat een proefreel nog niet op je profiel? Tik in Instagram op Delen met iedereen.' }
        Send-Phone ($Merk + ': test geslaagd') $tekst 'low'
    }
}
# Mag dit account proefreels plaatsen? Lukt het opvragen niet, dan een gewone Reel.
function Test-ProefReels([string]$token, $ki) {
    try {
        $r = Invoke-RestMethod -TimeoutSec 30 -Uri ((Get-InstaBasis $ki) + '/' + $MetaVersie + '/' + [string]$ki.IgId) -Body @{ fields = 'followers_count'; access_token = $token }
        return ([int]$r.followers_count -ge $ProefVolgers)
    } catch { Write-Log ('Instagram: aantal volgers opvragen lukte niet: ' + $_.Exception.Message); return $false }
}
# De volgende nieuwe clip als test op Instagram zetten.
function Invoke-TestBeurt($q, $ki) {
    if (-not @($q).Count) { return }
    $c = Select-Volgende $q (Get-Date)
    if (-not (Test-FileReady $c.Mp4)) { Write-Log ('Clip wordt nog gekopieerd of is in gebruik, deze beurt overgeslagen: ' + (Split-Path $c.Mp4 -Leaf)); return }
    Write-Log ('Eerst testen op Instagram: uploaden [{0}] {1}' -f $c.Game, $c.Title)
    Send-InstaAuto $c $ki $true
}

# De regels van de soort kanaal op een clip toepassen. Harde regels: de clip gaat niet vanzelf online en staat
# bij Overgeslagen met de reden erbij (met de hand posten kan nog, na een vraag).
function Set-KanaalRegels($c, $p) {
    if ($c.Gepost) { return }
    # Reclame: een RECLAME-regel in de .txt, of een reclamemelding in de tekst (tenzij GEEN RECLAME).
    $melding = [bool]($c.Text -match $ReclameMelding)
    $c.Reclame = (($c.ReclameRegel -eq $true) -or ($melding -and $c.ReclameRegel -ne $false))
    # Reclame moet herkenbaar zijn: staat er nog geen melding in de tekst, dan zet Kliplab #adv vooraan.
    if ($c.Reclame -and -not $melding -and $c.Text) { $c.Text = '#adv ' + $c.Text }
    if ($c.Probleem) { return }
    if ($c.Tot -and (Get-Date).Date -gt ([datetime]$c.Tot).Date) {
        $c.Probleem = ('datum voorbij: {0} (daarna post Kliplab hem niet meer)' -f (Format-NlDatum $c.Tot)); return
    }
    if ($p.BronVerplicht -and $c.Text -notmatch $BronRegel) { $c.Probleem = 'geen bron in de tekst (zet er een regel "Bron: ..." in)'; return }
    if ($p.Sponsors -and -not $c.Reclame -and $c.ReclameRegel -ne $false -and $c.Text -match $ReclameSignaal) {
        $c.Probleem = 'lijkt reclame, maar er staat geen #adv bij (zet "RECLAME: merknaam" of "GEEN RECLAME" in de .txt)'; return
    }
}

$script:ExtraElke = 6
# Games die om en om gaan: de ingestelde rotatie, of anders alle ingestelde games.
function Get-Rotatie {
    $namen = @(@($script:Cfg.Games) | Where-Object { $_ -and $_.Naam } | ForEach-Object { [string]$_.Naam })
    $r = New-Object System.Collections.Generic.List[string]
    foreach ($x in @(@($script:Cfg.Rotatie) | Where-Object { $_ })) {
        # Schrijfwijze van de game zelf gebruiken ("gta 6" -> "GTA 6").
        $echt = @($namen | Where-Object { $_ -ieq ([string]$x).Trim() }) | Select-Object -First 1
        if (-not $echt) { $echt = ([string]$x).Trim() }
        if (-not ($r | Where-Object { $_ -ieq $echt })) { $r.Add($echt) }
    }
    if (-not $r.Count) { foreach ($n in $namen) { $r.Add($n) } }
    return $r.ToArray()
}
function Get-SortKey($c) {
    # Clips zonder Origineel-regel: op hun nummer ("2 - ..." voor "10 - ..."), niet op de tekst van de naam.
    if ($c.Key -like 'vandaag:*') { return ('vandaag:{0:D6}|{1}' -f $c.Nr, $c.Key) }
    return ('{0}|{1:D4}' -f $c.Key, $c.Nr)
}

# Van welke stream is een clip? Het begin van de sleutel ("2026-12-20 21-04-11"). Leeg = onbekend.
function Get-StreamVanClip($c) {
    if ([string]$c.Key -match '^(\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2})') { return $Matches[1] }
    return ''
}
# Per game: de nieuwste stream eerst, en binnen een stream de momenten op volgorde (1, 2, 3 ...). Nieuwe clips
# zijn met de nieuwste bewerking gemaakt en horen bij wat er nu gespeeld wordt; ze hoeven dan niet achter een
# lange rij oude clips te wachten. Clips zonder bekende stream komen per game achteraan. Instelling
# OudsteEerst = true in config.json: zoals voor 1.24, oud naar nieuw.
function Sort-PerGame($clips) {
    if ([bool]$script:Cfg.OudsteEerst) { return @(@($clips) | Sort-Object { Get-SortKey $_ }) }
    $met = @(@($clips) | Where-Object { Get-StreamVanClip $_ } | Sort-Object @{ Expression = { Get-StreamVanClip $_ }; Descending = $true }, @{ Expression = { Get-SortKey $_ } })
    $zonder = @(@($clips) | Where-Object { -not (Get-StreamVanClip $_) } | Sort-Object { Get-SortKey $_ })
    return @($met + $zonder)
}

# De wachtrij voor YouTube: per game de nieuwste stream eerst (Sort-PerGame), om en om volgens de rotatie.
# Nieuws: de nieuwste video eerst (nieuws veroudert snel). Evenementen en vacatures: de eerste datum eerst.
# Clips die op Instagram getest zijn en door mogen gaan voor, de beste eerst. Clips waarvan de test loopt wachten.
function Get-Queue($all) {
    if (@($all | Where-Object { $_.Test }).Count) {
        $door = @($all | Where-Object { $_.Test -in 'goed', 'onbekend' -and -not $_.Gepost -and -not $_.Probleem -and -not $_.MuziekNodig -and -not $_.Zwak } |
            Sort-Object @{ Expression = { [int]$_.TestViews }; Descending = $true }, @{ Expression = { Get-SortKey $_ } })
        return @($door) + @(Get-Queue @($all | Where-Object { -not $_.Test }))
    }
    $ok = @($all | Where-Object { -not $_.Gepost -and -not $_.Probleem -and -not $_.MuziekNodig -and -not $_.Zwak })
    $p = Get-KanaalProfiel
    if ($p.NieuwsteEerst) {
        return @($ok | Sort-Object @{ Expression = { [datetime]$_.Toegevoegd }; Descending = $true }, @{ Expression = { Get-SortKey $_ } })
    }
    if ($p.DatumBelangrijk) {
        $met = @($ok | Where-Object { $_.Tot } | Sort-Object @{ Expression = { [datetime]$_.Tot } }, @{ Expression = { Get-SortKey $_ } })
        $zonder = @($ok | Where-Object { -not $_.Tot } | Sort-Object { Get-SortKey $_ })
        return @($met + $zonder)
    }
    $perGame = [ordered]@{}
    foreach ($c in @(Sort-PerGame $ok)) {
        if (-not $perGame.Contains($c.Game)) { $perGame[$c.Game] = New-Object System.Collections.Generic.Queue[object] }
        $perGame[$c.Game].Enqueue($c)
    }
    # Hoofdrotatie (bijv. GTA 6 en Arma Reforger om en om). Andere games (bijv. Fall Guys) komen
    # er af en toe tussen: één na elke $ExtraElke posts uit de hoofdrotatie.
    $ExtraElke = $script:ExtraElke
    $rot = New-Object System.Collections.Generic.List[string]
    $inRot = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($g in @(Get-Rotatie)) {
        foreach ($k in @($perGame.Keys)) { if ([string]$k -ieq $g -and $inRot.Add([string]$k)) { $rot.Add([string]$k) } }
    }
    $extra = New-Object System.Collections.Generic.Queue[object]
    foreach ($g in @($perGame.Keys)) { if (-not $inRot.Contains([string]$g)) { foreach ($c in $perGame[$g]) { $extra.Enqueue($c) } } }
    $main = New-Object System.Collections.Generic.List[object]
    if ($rot.Count -gt 0) {
        # Begin met de game na de laatst geposte, zodat het ook over dagen heen om en om blijft.
        $start = 0
        $last = [string]$script:Cfg.LaatsteGame
        for ($j = 0; $j -lt $rot.Count; $j++) { if ($last -and $rot[$j] -ieq $last) { $start = ($j + 1) % $rot.Count } }
        $total = 0; foreach ($g in $rot) { $total += $perGame[$g].Count }
        $i = $start
        while ($main.Count -lt $total) {
            $g = $rot[$i % $rot.Count]
            if ($perGame[$g].Count -gt 0) { $main.Add($perGame[$g].Dequeue()) }
            $i++
        }
    }
    $out = New-Object System.Collections.Generic.List[object]
    $n = [int]$script:Cfg.SindsExtra
    if ($n -ge $ExtraElke -and $extra.Count -gt 0) { $out.Add($extra.Dequeue()); $n = 0 }
    foreach ($c in $main) {
        $out.Add($c); $n++
        if ($n % $ExtraElke -eq 0 -and $extra.Count -gt 0) { $out.Add($extra.Dequeue()) }
    }
    while ($extra.Count -gt 0) { $out.Add($extra.Dequeue()) }
    return $out.ToArray()
}

# De posttijd waarop de beste clip gaat: uit de cijfers (BesteTijd), anders de ingestelde tijd het dichtst bij 19:00.
function Get-BesteTijd {
    $tijden = @(@($script:Cfg.Tijden) | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ -match '^\d{1,2}:\d{2}$' })
    if (-not $tijden.Count) { return '' }
    $bt = ([string]$script:Cfg.BesteTijd).Trim()
    if ($bt -and ($tijden -contains $bt)) { return $bt }
    return ($tijden | Sort-Object { [math]::Abs((Get-TijdVanDag $_).TotalMinutes - 19 * 60) } | Select-Object -First 1)
}
function Get-TijdVanDag([string]$t) {
    return ([datetime]::ParseExact($t.Trim(), [string[]]@('HH:mm', 'H:mm'), [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None).TimeOfDay)
}
# Welke clip gaat er nu online? Normaal de eerste uit de wachtrij. Rond de beste posttijd (45 minuten ervoor
# of erna): de clip met de hoogste viraal-score van de game die aan de beurt is. Om en om blijft zo gelijk.
function Select-Volgende($q, [datetime]$nu) {
    $q = @($q)
    if (-not $q.Count) { return $null }
    $bt = Get-BesteTijd
    if (-not $bt) { return $q[0] }
    if ([math]::Abs(($nu.TimeOfDay - (Get-TijdVanDag $bt)).TotalMinutes) -gt 45) { return $q[0] }
    $game = [string]$q[0].Game
    $beste = @($q | Where-Object { [string]$_.Game -eq $game -and $_.Score -ge 0 } |
        Sort-Object @{ Expression = { [int]$_.Score }; Descending = $true }, @{ Expression = { Get-SortKey $_ } }) | Select-Object -First 1
    if ($beste -and [int]$beste.Score -gt [int]$q[0].Score) { return $beste }
    return $q[0]
}

# Controle: klopt de volgorde, zijn er dubbele of kapotte clips?
function Get-Checks($all) {
    $msgs = New-Object System.Collections.Generic.List[string]
    if (-not (Test-Path -LiteralPath $SocialsDir)) { $msgs.Add(('De map met clips bestaat niet: {0}. Kliplab ziet daardoor geen clips. Kies de goede map bij Instellingen > Mappen en programma''s.' -f $SocialsDir)) }
    # Een oudere Kliplab kan verklaren waarom een clip niet doet wat je verwacht (gezet door Stream-app.ps1).
    if ([string]$script:UpdateRegel) { $msgs.Add([string]$script:UpdateRegel) }
    # Waar de clip-hulp op vastloopt (ook gezet door Stream-app.ps1, zie storingen.ps1).
    foreach ($r in @($script:StoringRegels | Where-Object { $_ })) { $msgs.Add([string]$r) }
    $im = Get-InstaMeetTekst; if ($im -and -not $msgs.Contains($im)) { $msgs.Add($im) }
    $ig = Get-InstaGemistTekst $all; if ($ig) { $msgs.Add($ig) }
    $stil = Get-Stilstand $all @(Get-Queue $all)
    if ($stil -and $stil.Soort -notin 'keuren', 'nakijken') { $msgs.Add($stil.Tekst) }
    $pz = Get-PauzeTekst; if ($pz -and -not ($stil -and $stil.Soort -eq 'pauze')) { $msgs.Add($pz) }
    $kw = Get-KeurWacht $all
    if ($kw) { $msgs.Add((Get-KeurWachtTekst $kw)) }
    $nt = (Get-NakijkTekst $all).Trim(); if ($nt) { $msgs.Add($nt) }
    $uo = Get-UitspraakOnlineTekst $all; if ($uo) { $msgs.Add($uo) }
    # Beluisteren lukte niet: zo'n clip kan online gaan zonder controle op uitspraken. Dat moet je dan wel weten.
    $nb = @(Get-Queue $all | Where-Object { $_.Bron -eq 'Socials' -and -not $_.Goed -and (Uitspraak-NietBeluisterd $script:TelefoonMap $_.Mp4) })
    if ($nb.Count) {
        $msgs.Add(('{0} clip(s) in de wachtrij zijn niet gecontroleerd op uitspraken, want beluisteren lukte {1} keer niet. Ze kunnen wel vanzelf online gaan, dus luister ze eerst zelf (Clips > Hele wachtrij): {2}{3}.' -f $nb.Count, $script:PriveMaxPogingen, (@($nb | Select-Object -First 5 | ForEach-Object { (Split-Path $_.Mp4 -Leaf) -replace '\s*-\s*staand\.mp4$', '' }) -join ', '), $(if ($nb.Count -gt 5) { ' en nog ' + ($nb.Count - 5) } else { '' })))
    }
    # Volgorde in Vandaag posten: oplopende nummers moeten ook oud-naar-nieuw zijn.
    $v = @($all | Where-Object { $_.Bron -eq 'Vandaag posten' -and $_.Nr -gt 0 } | Sort-Object Nr)
    for ($i = 1; $i -lt $v.Count; $i++) {
        if ($v[$i].Nr -eq $v[$i - 1].Nr) { $msgs.Add(('Vandaag posten: nummer {0} komt twee keer voor.' -f $v[$i].Nr)) }
        elseif ($v[$i].Game -eq $v[$i - 1].Game -and $v[$i].Key -notlike 'vandaag:*' -and $v[$i - 1].Key -notlike 'vandaag:*' -and $v[$i].Key -lt $v[$i - 1].Key) {
            $msgs.Add((('Vandaag posten: nummer {0} is eerder opgenomen dan nummer {1}. ' + $MerkDeH + ' post ze in de goede volgorde.') -f $v[$i].Nr, $v[$i - 1].Nr))
        }
    }
    foreach ($g in (@($all | Where-Object { $_.Bron -eq 'Vandaag posten' }) | Group-Object Key | Where-Object { $_.Count -gt 1 })) {
        $msgs.Add(('Vandaag posten: hetzelfde moment staat er {0} keer in ({1}). Haal er een weg; er wordt er maar één gepost.' -f $g.Count, (($g.Group | ForEach-Object { Split-Path $_.Mp4 -Leaf }) -join ', ')))
    }
    foreach ($c in ($all | Where-Object { $_.Probleem -and [string]$_.Probleem -ne 'wacht op je goedkeuring' -and -not ($_.Prive -eq 'onbekend' -and -not $_.Nakijken) })) { $msgs.Add(('Overgeslagen: {0} ({1})' -f (Split-Path $c.Mp4 -Leaf), $c.Probleem)) }
    foreach ($l in @(Get-LosseBestanden $SocialsDir $GepostDir)) { $msgs.Add($l) }
    $m = @($all | Where-Object { $_.MuziekNodig -and -not $_.Gepost })
    if ($m.Count) { $msgs.Add(('{0} clips van een stream met slecht geluid worden overgeslagen tot er muziek onder zit (Clips > Hele wachtrij > Muziek onder clips zetten).' -f $m.Count)) }
    $zw = @($all | Where-Object { $_.Zwak -and -not $_.Test -and -not $_.Gepost -and -not $_.Probleem })
    if ($zw.Count) {
        $waarom = (@($zw | Where-Object { $_.ZwakReden } | Group-Object ZwakReden | Sort-Object Count -Descending | ForEach-Object { '{0} keer {1}' -f $_.Count, $_.Name }) -join ', ')
        if ($waarom) { $waarom = ' Waarom: ' + $waarom + '.' }
        $msgs.Add(('{0} zwakke clips (label Zwak of viraal-score onder {1}) gaan niet vanzelf online.{2} Wil je er toch een posten, kies hem dan bij Clips > Overgeslagen of keur hem goed op je telefoon.' -f $zw.Count, [int]$script:Cfg.MinScore, $waarom))
    }
    $per = @{}
    foreach ($c in @(Get-Queue $all)) { if (-not $per.ContainsKey($c.Game)) { $per[$c.Game] = 0 }; $per[$c.Game]++ }
    $perDag = [math]::Max(1, @($script:Cfg.Tijden).Count)
    # Waar staat de nieuwste clip? Bij oud naar nieuw (OudsteEerst) achteraan; anders vooraan bij zijn game.
    $rij = @(Get-Queue $all)
    $nieuwste = @($rij | Where-Object { $_.Bron -eq 'Socials' } | Sort-Object { [datetime]$_.Toegevoegd } -Descending) | Select-Object -First 1
    if ($nieuwste -and -not (Get-KanaalProfiel).NieuwsteEerst) {
        $plek = 1 + [Array]::IndexOf([string[]]@($rij | ForEach-Object { [string]$_.Key }), [string]$nieuwste.Key)
        if ($plek -gt $perDag) { $msgs.Add(('Je nieuwste clip in de wachtrij ("{0}") staat op plek {1} van {2} en is over ongeveer {3} dagen aan de beurt: {4}. Eerder posten? Kies de clip in de lijst en klik op posten.' -f $nieuwste.Title, $plek, $rij.Count, [math]::Ceiling($plek / $perDag), $(if ([bool]$script:Cfg.OudsteEerst) { 'Kliplab post per game de oudste clip eerst' } else { 'Kliplab post de games om en om, per game de nieuwste stream eerst' }))) }
    }
    if (-not $script:KanaalSlug) {
        $tw = Telefoon-Waarom $script:TelefoonMap (Telefoon-Lees $script:TelefoonMap) ([bool](Telefoon-Sessie $script:TelefoonMap))
        if ($tw) { $msgs.Add('Telefoon: ' + $tw) }
    }
    $rotatie = @(Get-Rotatie)
    if (-not $rotatie.Count) {
        $n = @(Get-Queue $all).Count
        if ($n -eq 0) { $msgs.Add('Er staan geen clips meer klaar om te posten.') }
        elseif ([math]::Floor($n / $perDag) -le 3) { $msgs.Add(('Nog maar {0} clips klaar (ongeveer {1} dagen). Zet op tijd nieuwe clips klaar.' -f $n, [math]::Max(1, [math]::Floor($n / $perDag)))) }
    }
    foreach ($g in $rotatie) {
        $n = 0; if ($per.ContainsKey($g)) { $n = $per[$g] }
        $dagen = [math]::Floor($n * $rotatie.Count / $perDag)
        if ($n -eq 0) { $msgs.Add(('Er staan geen {0}-clips meer klaar. De andere games gaan gewoon door.' -f $g)) }
        elseif ($dagen -le 3) { $msgs.Add(('Nog maar {0} {1}-clips klaar (ongeveer {2} dagen). Zet op tijd nieuwe clips klaar.' -f $n, $g, [math]::Max(1, $dagen))) }
    }
    # Per soort kanaal: wat goed is om te weten over de video's die klaarstaan.
    $p = Get-KanaalProfiel
    $open = @($all | Where-Object { -not $_.Gepost -and -not $_.Probleem })
    if ($p.DatumBelangrijk) {
        $zd = @($open | Where-Object { -not $_.Tot }).Count
        if ($zd) { $msgs.Add(('{0} video''s zonder datum. Zet "DATUM: 20-12-2026" of "TOT: ..." in de .txt, dan stopt Kliplab na die dag.' -f $zd)) }
    }
    if ($p.NieuwsteEerst) {
        $oud = @($open | Where-Object { [datetime]$_.Toegevoegd -gt [datetime]::MinValue -and [datetime]$_.Toegevoegd -lt (Get-Date).AddDays(-3) }).Count
        if ($oud) { $msgs.Add(('{0} nieuwsvideo''s staan al langer dan 3 dagen klaar. Nieuws veroudert snel: post ze met de hand of haal ze weg.' -f $oud)) }
    }
    $rc = @($open | Where-Object { $_.Reclame }).Count
    if ($rc) { $msgs.Add(('{0} video''s zijn reclame: Kliplab zet de reclamemelding aan op YouTube en #adv in de tekst. Zet op TikTok zelf "Inhoud bekendmaken" aan.' -f $rc)) }
    $klaar = @($all | Where-Object { $_.Gepost -and $_.TikTok })
    if ($klaar.Count) { $msgs.Add(('{0} clips staan al op YouTube en TikTok. Verplaats ze naar de map Gepost met Clips > Hele wachtrij > Opruimen.' -f $klaar.Count)) }
    if (-not $msgs.Count) { $msgs.Add('Alles in orde: geen dubbele clips, volgorde klopt, alle teksten aanwezig.') }
    return $msgs.ToArray()
}

# ---------------------------------------------------------------- Kliplab-server (centrale koppeling)
# Klanten hoeven geen eigen Google-, Meta- of TikTok-app te maken: Kliplab heeft er één van elk.
# De geheime sleutels staan op de Kliplab-server; die ruilt alleen inlogcodes om voor tokens.
# De tokens zelf blijven op deze pc (versleuteld). Is de server niet bereikbaar of nog niet ingesteld,
# dan werkt alles zoals eerst met eigen sleutels.
$KliplabServer = if ($env:KLIPLAB_SERVER) { $env:KLIPLAB_SERVER.TrimEnd('/') } else { 'https://kliplab.freddy-fdh.workers.dev' }
$script:CentraalCfg = $null
function Get-CentraleConfig {
    if ($script:CentraalCfg) { return $script:CentraalCfg }
    if (-not $KliplabServer) { return $null }
    try { $script:CentraalCfg = Invoke-RestMethod -Uri ($KliplabServer + '/config') -TimeoutSec 8 }
    catch { Write-Log ('Kliplab-server niet bereikbaar: ' + $_.Exception.Message); return $null }
    return $script:CentraalCfg
}
# Is de centrale koppeling klaar voor dit platform? ($veld = google_client_id, instagram_app_id of tiktok_client_key)
function Test-Centraal([string]$veld) { $c = Get-CentraleConfig; return [bool]($c -and [string]$c.$veld) }
# $token (optioneel): sessie van het Kliplab-account, voor betaalde uitbreidingen.
function Invoke-KliplabServer([string]$pad, $body, [string]$token = '') {
    $json = $body | ConvertTo-Json -Compress
    $p = @{ Method = 'Post'; Uri = ($KliplabServer + $pad); ContentType = 'application/json; charset=utf-8'; Body = ([Text.Encoding]::UTF8.GetBytes($json)); TimeoutSec = 30 }
    if ($token) { $p.Headers = @{ Authorization = ('Bearer ' + $token) } }
    return (Invoke-RestMethod @p)
}

# ---------------------------------------------------------------- inloggen bij YouTube (OAuth met PKCE)
function ConvertTo-Base64Url([byte[]]$b) { [Convert]::ToBase64String($b).TrimEnd('=').Replace('+', '-').Replace('/', '_') }
function New-RandomString([int]$bytes) {
    $buf = New-Object byte[] $bytes
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($buf)
    return (ConvertTo-Base64Url $buf)
}

# client_secret.json (eigen Google-project). Een extra kanaal zonder eigen bestand gebruikt dat van het
# hoofdkanaal: met hetzelfde Google-project log je gewoon in op een ander YouTube-kanaal.
function Get-SecretPad {
    if ($script:KanaalSlug -and -not (Test-Path -LiteralPath $SecretFile)) {
        $hoofd = Join-Path $BasisAppDir 'client_secret.json'
        if (Test-Path -LiteralPath $hoofd) { return $hoofd }
    }
    return $SecretFile
}

function Get-ClientSecret {
    $pad = Get-SecretPad
    if (-not (Test-Path -LiteralPath $pad)) {
        # Geen eigen Google-project: dan de centrale Kliplab-koppeling.
        $cfg = Get-CentraleConfig
        if ($cfg -and [string]$cfg.google_client_id) { return [pscustomobject]@{ client_id = [string]$cfg.google_client_id; Centraal = $true } }
        throw 'YouTube is nog niet gekoppeld, of de Kliplab-server is niet bereikbaar. Klik bij Instellingen > Koppelingen op YouTube koppelen.'
    }
    $j = Get-Content -LiteralPath $pad -Raw | ConvertFrom-Json
    if ($j.installed) { return $j.installed }
    throw 'client_secret.json is niet van het type "Desktop-app". Maak in Google Cloud een OAuth-client van het type Desktop-app.'
}

function Invoke-Login($client) {
    if (-not $script:HasGui) { throw ('Opnieuw inloggen nodig: open ' + $MerkDe + ' en klik bij Instellingen > Koppelingen op YouTube koppelen.') }
    $verifier  = New-RandomString 48
    $sha       = [Security.Cryptography.SHA256]::Create()
    $challenge = ConvertTo-Base64Url ($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($verifier)))
    $state     = New-RandomString 16
    $tcp = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0)
    $tcp.Start()
    $port = $tcp.LocalEndpoint.Port
    $redirect = "http://127.0.0.1:$port"
    $q = @{
        client_id = $client.client_id; redirect_uri = $redirect; response_type = 'code'
        # yt-analytics.readonly: kijkcijfers per clip lezen (hoeveel kijkers bleven, hoeveel procent ze keken).
        scope = 'https://www.googleapis.com/auth/youtube.upload https://www.googleapis.com/auth/youtube.readonly https://www.googleapis.com/auth/yt-analytics.readonly'; code_challenge = $challenge
        code_challenge_method = 'S256'; access_type = 'offline'; prompt = 'consent select_account'; state = $state
    }
    $qs = ($q.GetEnumerator() | ForEach-Object { '{0}={1}' -f $_.Key, [Uri]::EscapeDataString([string]$_.Value) }) -join '&'
    Start-Process ('https://accounts.google.com/o/oauth2/v2/auth?' + $qs)
    Set-Status ('Log in bij Google in je browser. Kies {0} en geef toestemming...' -f (Get-KanaalKeuze))
    $first = $null
    $end = [DateTime]::UtcNow.AddMinutes(5)
    try {
        # Browsers openen soms een lege verbinding vooraf; die slaan we over tot het echte antwoord van Google binnenkomt.
        while (-not $first) {
            $acc = $tcp.AcceptTcpClientAsync()
            while (-not $acc.Wait(200)) {
                [System.Windows.Forms.Application]::DoEvents()
                if ([DateTime]::UtcNow -gt $end) { throw 'Inloggen duurde te lang (5 minuten). Probeer het opnieuw.' }
            }
            $client2 = $acc.Result
            $client2.ReceiveTimeout = 3000
            try {
                $stream = $client2.GetStream()
                $reader = New-Object IO.StreamReader($stream)
                $line = $reader.ReadLine()
                if ($line -and ($line -match '[?&](code|error)=')) {
                    $first = $line
                    $html = '<html><body style="font-family:Segoe UI"><h2>Klaar! Je kunt dit tabblad sluiten.</h2></body></html>'
                    $resp = "HTTP/1.1 200 OK`r`nContent-Type: text/html; charset=utf-8`r`nConnection: close`r`n`r`n$html"
                    $bytes = [Text.Encoding]::UTF8.GetBytes($resp)
                    $stream.Write($bytes, 0, $bytes.Length); $stream.Flush()
                }
            } catch { } finally { $client2.Close() }
        }
    } finally { $tcp.Stop() }
    $path = ($first -split ' ')[1]
    $query = [Web.HttpUtility]::ParseQueryString(($path -split '\?', 2)[1])
    if ($query['error']) { throw ('Google gaf geen toestemming: ' + $query['error']) }
    if ($query['state'] -ne $state) { throw 'Onverwacht antwoord van Google (state klopt niet).' }
    if ($client.Centraal) {
        try { $tok = Invoke-KliplabServer '/google/token' @{ code = $query['code']; code_verifier = $verifier; redirect_uri = $redirect } }
        catch { throw ('Inloggen bij Google mislukt: ' + (Get-ApiFout $_)) }
    } else {
        $tok = Invoke-RestMethod -TimeoutSec 30 -Method Post -Uri 'https://oauth2.googleapis.com/token' -Body @{
            code = $query['code']; client_id = $client.client_id; client_secret = $client.client_secret
            redirect_uri = $redirect; grant_type = 'authorization_code'; code_verifier = $verifier
        }
    }
    if ([string]$tok.scope -notmatch 'youtube\.upload') { throw 'Je hebt bij Google het vinkje voor "video''s uploaden" uitgezet. Klik opnieuw op YouTube koppelen en laat alle vinkjes aan staan.' }
    if ($tok.refresh_token) { Set-Content -LiteralPath $TokenFile -Value (Protect-Text $tok.refresh_token) }
    return $tok.access_token
}

# Bij welk YouTube-kanaal hoort deze inlog? $null als dat niet op te vragen is.
function Get-YouTubeKanaal([string]$token) {
    try { return (@((Invoke-RestMethod -TimeoutSec 20 -Uri 'https://www.googleapis.com/youtube/v3/channels?part=snippet&mine=true' -Headers @{ Authorization = "Bearer $token" }).items) | Select-Object -First 1) }
    catch { return $null }
}

# Vóór elke upload: hoort de inlog bij het ingestelde kanaal? Zo niet, dan wordt er niets geüpload.
# (Eerder werd dat pas ná de upload gezien, en dan stond de clip al op het verkeerde kanaal.)
function Assert-YouTubeKanaal([string]$token) {
    if (-not $script:Cfg.KanaalId) {
        # Nog geen kanaal onthouden (eerste upload). Bij meerdere kanalen: deze inlog mag niet bij een ander
        # kanaal in Kliplab horen, anders komen de video's van dit kanaal op dat andere kanaal.
        if (@(Get-Kanalen).Count -gt 1) {
            $kan = Get-YouTubeKanaal $token
            $ander = $(if ($kan) { Get-AnderKanaalMetYouTube ([string]$kan.id) } else { '' })
            if ($ander) {
                Remove-Item -LiteralPath $TokenFile -ErrorAction SilentlyContinue
                $msg = ('Je bent bij Google ingelogd op het YouTube-kanaal "{0}", en dat hoort in {1} al bij het kanaal "{2}". Er is niets geüpload. Klik bij Instellingen > Koppelingen op YouTube koppelen en kies het YouTube-kanaal van {3}.' -f [string]$kan.snippet.title, $MerkDe, $ander, (Get-KanaalTekst))
                Write-Log $msg
                throw $msg
            }
        }
        return
    }
    $kan = Get-YouTubeKanaal $token
    # Niet op te vragen (oude inlog zonder leesrecht, of storing): dan vangt de controle na de upload het nog op.
    if (-not $kan) { return }
    if ([string]$kan.id -eq [string]$script:Cfg.KanaalId) {
        # Goed kanaal: een pauze die door een verkeerd kanaal kwam mag weg.
        if ($script:Cfg.AutoGepauzeerd -and [string]$script:Cfg.AutoReden -match 'kanaal') { $script:Cfg.AutoGepauzeerd = $false; $script:Cfg.AutoReden = ''; Save-Cfg }
        return
    }
    # Deze inlog is voor posten onbruikbaar: weggooien, zodat de volgende keer opnieuw ingelogd wordt.
    Remove-Item -LiteralPath $TokenFile -ErrorAction SilentlyContinue
    $msg = ('Je bent bij Google ingelogd op het kanaal "{0}", maar {1} post naar {2}. Er is niets geüpload. Klik bij Instellingen > Koppelingen op YouTube koppelen en kies {2}.' -f [string]$kan.snippet.title, $MerkDe, (Get-KanaalTekst))
    Write-Log $msg
    throw $msg
}

function Get-AccessToken([switch]$ZonderKanaalCheck) {
    $tok = Get-AccessTokenRuw
    if (-not $ZonderKanaalCheck) { Assert-YouTubeKanaal $tok }
    return $tok
}

function Get-AccessTokenRuw {
    $client = Get-ClientSecret
    if (Test-Path -LiteralPath $TokenFile) {
        try {
            $refresh = Unprotect-Text (Get-Content -LiteralPath $TokenFile -Raw).Trim()
            if ($client.Centraal) { $tok = Invoke-KliplabServer '/google/refresh' @{ refresh_token = $refresh } }
            else {
                $tok = Invoke-RestMethod -TimeoutSec 30 -Method Post -Uri 'https://oauth2.googleapis.com/token' -Body @{
                    client_id = $client.client_id; client_secret = $client.client_secret
                    refresh_token = $refresh; grant_type = 'refresh_token'
                }
            }
            return $tok.access_token
        } catch {
            # Alleen bij een echte afwijzing de inlog weggooien (niet bij geen internet).
            # Google geeft bij een verlopen of ingetrokken koppeling 400/401 terug. Windows PowerShell 5.1 vult
            # ErrorDetails niet altijd, dus ook naar de statuscode kijken.
            $msg = [string]$_.ErrorDetails.Message
            $status = 0; try { $status = [int]$_.Exception.Response.StatusCode } catch { }
            if ($msg -match 'invalid_grant|unauthorized_client|invalid_client' -or $status -in 400, 401) {
                Remove-Item -LiteralPath $TokenFile -ErrorAction SilentlyContinue
                Write-Log 'YouTube-koppeling is verlopen. Kliplab vraagt je opnieuw in te loggen.'
            }
            else { throw ('Geen verbinding met Google: ' + $_.Exception.Message) }
        }
    }
    return (Invoke-Login $client)
}

# ---------------------------------------------------------------- TikTok en Instagram (koppelen en posten)
# Beide gebruiken een eigen app van de gebruiker (TikTok for Developers en Meta for Developers), net als
# YouTube een eigen Google-project gebruikt. Sleutels en inlogcodes staan alleen op deze pc, versleuteld (DPAPI).
# Elk kanaal heeft zijn eigen tiktok.json en instagram.json ($TikTokFile en $InstaFile, zie Set-KanaalPaden).
$KoppelPoort  = 53682
$TikTokRedirect = 'http://127.0.0.1:53682/tiktok/'
# Meta staat alleen https toe. Deze pagina stuurt het antwoord door naar http://localhost:53682/instagram/.
$InstaRedirect  = 'https://freddydenhaan.com/clip-poster/terug/instagram.html'
$MetaVersie   = 'v23.0'
$TikTokScopes = 'user.info.basic,video.publish'
# instagram_manage_insights: weergaven van je Reels (eerst testen, en de beste clips voor TikTok).
$InstaScopes  = 'instagram_basic,instagram_content_publish,instagram_manage_insights,pages_show_list,pages_read_engagement,business_management'
$TikTokPrivacyNaam = [ordered]@{
    'PUBLIC_TO_EVERYONE'    = 'Iedereen'
    'MUTUAL_FOLLOW_FRIENDS' = 'Vrienden (volgers die jij ook volgt)'
    'FOLLOWER_OF_CREATOR'   = 'Volgers'
    'SELF_ONLY'             = 'Alleen ik'
}

# PowerShell 5.1 leest antwoorden soms als Latin-1; dan staan er rare tekens in namen. Terugzetten naar UTF-8.
function Repair-Utf8([string]$t) {
    if ($t -and ($t.IndexOf([char]0x00C3) -ge 0 -or $t.IndexOf([char]0x00F0) -ge 0)) { return [Text.Encoding]::UTF8.GetString([Text.Encoding]::GetEncoding(28591).GetBytes($t)) }
    return $t
}
# Het hele antwoord bij een fout, plus de melding zelf. Windows PowerShell 5.1 laat ErrorDetails vaak leeg: dan zelf
# uitlezen, anders zie je alleen "(400) Ongeldige opdracht" en niet dat er bijvoorbeeld toestemming ontbreekt.
function Get-WebFout($err) {
    $m = ''; try { $m = [string]$err.ErrorDetails.Message } catch { }
    if (-not $m) {
        try { $rs = $err.Exception.Response.GetResponseStream(); if ($rs.CanSeek) { $rs.Position = 0 }; $m = (New-Object IO.StreamReader($rs)).ReadToEnd() } catch { }
    }
    return ($m + ' ' + $err.Exception.Message).Trim()
}
# Foutmelding uit een API-antwoord halen (TikTok: error.code/message, Meta: error.message).
function Get-ApiFout($err) {
    $m = ''
    try { $m = [string]$err.ErrorDetails.Message } catch { }
    if ($m) {
        try {
            $j = $m | ConvertFrom-Json
            if ($j.error -and $j.error.message) { return ('{0} ({1})' -f $j.error.message, $j.error.code) }
            if ($j.error -and $j.error.code) { return [string]$j.error.code }
            if ($j.error_description) { return [string]$j.error_description }
            if ($j.message) { return [string]$j.message }
        } catch { }
        return $m
    }
    return $err.Exception.Message
}
function Get-Koppeling([string]$path) { return (Load-Json $path $null) }
function Save-Koppeling([string]$path, $obj) { Save-Json $path $obj }
# Hoort het gekoppelde Instagram-account al bij een ander kanaal in Kliplab? Dan de naam daarvan, anders ''.
function Get-AnderKanaalMetInsta {
    $k = Get-Koppeling $InstaFile
    if (-not ($k -and [string]$k.IgId)) { return '' }
    foreach ($kn in Get-Kanalen) {
        if ($kn.Slug -eq $script:KanaalSlug) { continue }
        $map = $(if ($kn.Slug) { Join-Path (Get-KanalenMap) $kn.Slug } else { $BasisAppDir })
        $o = Load-Json (Join-Path $map 'instagram.json') $null
        if ($o -and [string]$o.IgId -eq [string]$k.IgId) { return [string]$kn.Naam }
    }
    return ''
}
# Voor een extra kanaal: de koppeling van het hoofdkanaal ('tiktok.json' of 'instagram.json'), zodat dezelfde
# eigen app-sleutels voorgesteld worden. Alleen de app-sleutels; de inlog zelf is altijd per kanaal.
function Get-HoofdKoppeling([string]$bestand) {
    if (-not $script:KanaalSlug) { return $null }
    return (Load-Json (Join-Path $BasisAppDir $bestand) $null)
}
function Get-Geheim($obj, [string]$naam) {
    if (-not $obj -or -not ($obj.PSObject.Properties.Name -contains $naam) -or -not [string]$obj.$naam) { return '' }
    try { return (Unprotect-Text ([string]$obj.$naam)) } catch { return '' }
}
function Test-TikTokGekoppeld { $k = Get-Koppeling $TikTokFile; return [bool]($k -and (Get-Geheim $k 'Refresh')) }
function Test-InstaGekoppeld { $k = Get-Koppeling $InstaFile; return [bool]($k -and $k.IgId -and (Get-Geheim $k 'Token')) }
# Gaat automatisch posten ook naar Instagram?
# Niet bij een kanaal voor alleen familie en vrienden: Instagram via Kliplab is altijd openbaar.
function Test-InstaAuto { $k = Get-Koppeling $InstaFile; return [bool]($k -and $k.Auto -and (Test-InstaGekoppeld) -and -not (Get-KanaalProfiel).NietOpenbaar) }
function Set-InstaAuto([bool]$aan) {
    $k = Get-Koppeling $InstaFile
    if (-not $k) { return }
    if ($aan -and (Get-KanaalProfiel).NietOpenbaar) { throw 'Dit kanaal is alleen voor familie en vrienden. Een Instagram-account dat via Kliplab post is zakelijk of creator, en dus altijd openbaar. Daarom post Kliplab voor dit kanaal niet vanzelf naar Instagram.' }
    Set-Prop $k 'Auto' $aan; Save-Koppeling $InstaFile $k
    Write-Log ('Automatisch posten op Instagram: ' + $(if ($aan) { 'aan' } else { 'uit' }))
}

# Luisteren op deze pc (alleen lokaal) voor het antwoord van de browser na het inloggen.
# Eerst poort 53682. Is die bezet (of door Windows gereserveerd), dan kiest Windows een vrije poort,
# behalve als de poort vast moet zijn (TikTok: daar staat 53682 in de app-instellingen).
function New-KoppelListener([bool]$vastePoort) {
    $l4 = $null
    try { $l4 = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, $KoppelPoort); $l4.Start() }
    catch {
        $l4 = $null
        if ($vastePoort) { throw ('Poort {0} op deze pc is bezet of door Windows gereserveerd. Herstart de pc en probeer het opnieuw.' -f $KoppelPoort) }
        $l4 = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $l4.Start()
    }
    $poort = $l4.LocalEndpoint.Port
    $lijst = @($l4)
    try { $l6 = New-Object Net.Sockets.TcpListener([Net.IPAddress]::IPv6Loopback, $poort); $l6.Start(); $lijst += $l6 } catch { }
    Write-Log ('Wacht op inloggen via poort ' + $poort)
    return [pscustomobject]@{ Poort = $poort; Listeners = $lijst }
}
# Wacht tot de browser terugkomt met ?code=...
function Receive-OAuthCode([string]$wie, $koppel) {
    $listeners = @($koppel.Listeners)
    $gevonden = $null
    $end = [DateTime]::UtcNow.AddMinutes(5)
    try {
        $wacht = @{}
        while (-not $gevonden) {
            foreach ($l in $listeners) { if (-not $wacht.ContainsKey($l)) { $wacht[$l] = $l.AcceptTcpClientAsync() } }
            $klaar = $null
            while (-not $klaar) {
                foreach ($l in $listeners) { if ($wacht[$l].IsCompleted) { $klaar = $l; break } }
                if (-not $klaar) {
                    Start-Sleep -Milliseconds 150
                    if ($script:HasGui) { [System.Windows.Forms.Application]::DoEvents() }
                    if ([DateTime]::UtcNow -gt $end) { throw ('Inloggen bij {0} duurde te lang (5 minuten). Probeer het opnieuw.' -f $wie) }
                }
            }
            $cl = $null
            try { $cl = $wacht[$klaar].Result } catch { }
            $wacht.Remove($klaar)
            if (-not $cl) { continue }
            $cl.ReceiveTimeout = 3000
            try {
                $stream = $cl.GetStream()
                $line = (New-Object IO.StreamReader($stream)).ReadLine()
                if ($line -and ($line -match '[?&](code|error)=')) {
                    $gevonden = $line
                    $html = '<html><body style="font-family:Segoe UI;background:#0f1117;color:#e8eaf0;padding:40px"><h2>Gekoppeld met ' + $wie + '.</h2><p>Je kunt dit tabblad sluiten en teruggaan naar Kliplab.</p></body></html>'
                } else {
                    $html = '<html><body></body></html>'
                }
                $bytes = [Text.Encoding]::UTF8.GetBytes("HTTP/1.1 200 OK`r`nContent-Type: text/html; charset=utf-8`r`nConnection: close`r`n`r`n" + $html)
                $stream.Write($bytes, 0, $bytes.Length); $stream.Flush()
            } catch { } finally { $cl.Close() }
        }
    } finally { foreach ($l in $listeners) { try { $l.Stop() } catch { } } }
    $path = ($gevonden -split ' ')[1]
    # Met een komma ervoor: anders geeft PowerShell alleen de namen terug in plaats van de hele lijst.
    return , ([Web.HttpUtility]::ParseQueryString(($path -split '\?', 2)[1]))
}

# ---------- TikTok (Login Kit voor desktop + Content Posting API, Direct Post)
# PKCE voor TikTok-desktop: code_challenge = SHA256 van de verifier, als hex (niet base64).
function New-TikTokVerifier {
    $tekens = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~'.ToCharArray()
    $buf = New-Object byte[] 64; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($buf)
    return (-join ($buf | ForEach-Object { $tekens[$_ % $tekens.Length] }))
}
function Get-TikTokChallenge([string]$verifier) {
    $h = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::ASCII.GetBytes($verifier))
    return (-join ($h | ForEach-Object { $_.ToString('x2') }))
}
function Save-TikTokToken($k, $tok) {
    Set-Prop $k 'Access' (Protect-Text ([string]$tok.access_token))
    Set-Prop $k 'AccessTot' ((Get-Date).ToUniversalTime().AddSeconds([int]$tok.expires_in).ToString('o'))
    if ($tok.refresh_token) {
        Set-Prop $k 'Refresh' (Protect-Text ([string]$tok.refresh_token))
        Set-Prop $k 'RefreshTot' ((Get-Date).ToUniversalTime().AddSeconds([int]$tok.refresh_expires_in).ToString('o'))
    }
    if ($tok.open_id) { Set-Prop $k 'OpenId' ([string]$tok.open_id) }
    if ($tok.scope) { Set-Prop $k 'Scope' ([string]$tok.scope) }
    Save-Koppeling $TikTokFile $k
}
# Zonder eigen sleutels: de centrale Kliplab-app. Tot TikTok de Direct Post-audit goedkeurt gaat de video naar de
# TikTok-inbox van de maker (video.upload); de maker maakt de post af in de TikTok-app.
function Connect-TikTok([string]$clientKey, [string]$clientSecret) {
    if (-not $script:HasGui) { throw 'TikTok koppelen kan alleen vanuit het venster.' }
    $clientKey = ([string]$clientKey).Trim(); $clientSecret = ([string]$clientSecret).Trim()
    $centraal = (-not $clientKey) -and (Test-Centraal 'tiktok_client_key')
    $scopes = $TikTokScopes
    if ($centraal) {
        $cfg = Get-CentraleConfig
        $clientKey = [string]$cfg.tiktok_client_key
        # Ook video.publish: nodig om je accountnaam op te vragen, en dan hoef je na de Direct Post-audit niet opnieuw te koppelen.
        $scopes = 'user.info.basic,video.upload,video.publish'
    }
    elseif (-not $clientKey -or -not $clientSecret) { throw 'Vul de Client key en Client secret van je TikTok-app in.' }
    $verifier = New-TikTokVerifier
    $state = New-RandomString 16
    $q = [ordered]@{
        client_key = $clientKey; scope = $scopes; response_type = 'code'; redirect_uri = $TikTokRedirect
        state = $state; code_challenge = (Get-TikTokChallenge $verifier); code_challenge_method = 'S256'
    }
    $qs = ($q.GetEnumerator() | ForEach-Object { '{0}={1}' -f $_.Key, [Uri]::EscapeDataString([string]$_.Value) }) -join '&'
    $koppel = New-KoppelListener $true
    Start-Process ('https://www.tiktok.com/v2/auth/authorize/?' + $qs)
    $query = Receive-OAuthCode 'TikTok' $koppel
    if ($query['error']) { throw ('TikTok gaf geen toestemming: ' + $query['error'] + ' ' + $query['error_description']) }
    if ($query['state'] -ne $state) { throw 'Onverwacht antwoord van TikTok (state klopt niet).' }
    try {
        if ($centraal) { $tok = Invoke-KliplabServer '/tiktok/token' @{ code = $query['code']; code_verifier = $verifier; redirect_uri = $TikTokRedirect } }
        else {
            $tok = Invoke-RestMethod -TimeoutSec 30 -Method Post -Uri 'https://open.tiktokapis.com/v2/oauth/token/' -ContentType 'application/x-www-form-urlencoded' -Body @{
                client_key = $clientKey; client_secret = $clientSecret; code = $query['code']; grant_type = 'authorization_code'
                redirect_uri = $TikTokRedirect; code_verifier = $verifier
            }
        }
    } catch { throw ('TikTok-inlog mislukt: ' + (Get-ApiFout $_)) }
    if ($tok.error) { throw ('TikTok-inlog mislukt: ' + $tok.error + ' ' + $tok.error_description) }
    if ([string]$tok.scope -notmatch 'video\.(publish|upload)') { throw 'Je hebt bij TikTok geen toestemming gegeven om video''s te posten. Koppel opnieuw en laat alle vinkjes aan staan.' }
    $oud = Get-Koppeling $TikTokFile
    $k = [pscustomobject]@{ ClientKey = $clientKey; Secret = $(if ($centraal) { '' } else { Protect-Text $clientSecret }); Centraal = $centraal; Goedgekeurd = [bool]($oud -and $oud.Goedgekeurd -and -not $centraal); Naam = '' }
    Save-TikTokToken $k $tok
    try {
        $info = Get-TikTokCreator
        $k.Naam = ('{0} (@{1})' -f (Repair-Utf8 ([string]$info.creator_nickname)), [string]$info.creator_username)
        Save-Koppeling $TikTokFile $k
    } catch { }
    Write-Log ('TikTok gekoppeld: ' + $k.Naam)
    return $k
}
function Get-TikTokToken {
    $k = Get-Koppeling $TikTokFile
    if (-not $k) { throw 'TikTok is nog niet gekoppeld (Instellingen > Koppelingen > Instagram en TikTok koppelen).' }
    $tot = [datetime]::MinValue
    if ($k.AccessTot) { [void][datetime]::TryParse([string]$k.AccessTot, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$tot) }
    $acc = Get-Geheim $k 'Access'
    if ($acc -and $tot.ToUniversalTime() -gt (Get-Date).ToUniversalTime().AddMinutes(5)) { return $acc }
    $refresh = Get-Geheim $k 'Refresh'
    if (-not $refresh) { throw 'TikTok moet opnieuw gekoppeld worden (Instellingen > Koppelingen > Instagram en TikTok koppelen).' }
    try {
        if ($k.Centraal) { $tok = Invoke-KliplabServer '/tiktok/refresh' @{ refresh_token = $refresh } }
        else {
            $tok = Invoke-RestMethod -TimeoutSec 30 -Method Post -Uri 'https://open.tiktokapis.com/v2/oauth/token/' -ContentType 'application/x-www-form-urlencoded' -Body @{
                client_key = [string]$k.ClientKey; client_secret = (Get-Geheim $k 'Secret'); grant_type = 'refresh_token'; refresh_token = $refresh
            }
        }
    } catch {
        $f = Get-ApiFout $_
        if ($f -match 'invalid_grant|invalid_client|access_token_invalid') { Set-Prop $k 'Refresh' ''; Save-Koppeling $TikTokFile $k; throw 'TikTok moet opnieuw gekoppeld worden (Instellingen > Koppelingen > Instagram en TikTok koppelen).' }
        throw ('Geen verbinding met TikTok: ' + $f)
    }
    if ($tok.error) {
        Set-Prop $k 'Refresh' ''; Save-Koppeling $TikTokFile $k
        throw ('TikTok moet opnieuw gekoppeld worden: ' + $tok.error_description)
    }
    Save-TikTokToken $k $tok
    return [string]$tok.access_token
}
function Invoke-TikTokApi([string]$url, $body) {
    $token = Get-TikTokToken
    $p = @{ Method = 'Post'; Uri = $url; Headers = @{ Authorization = "Bearer $token" }; ContentType = 'application/json; charset=UTF-8'; TimeoutSec = 30 }
    if ($null -ne $body) { $p.Body = [Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json -Depth 5 -Compress)) }
    try { $r = Invoke-RestMethod @p } catch { throw ('TikTok: ' + (Get-ApiFout $_)) }
    if ($r.error -and [string]$r.error.code -ne 'ok') { throw ('TikTok: ' + [string]$r.error.code + ' ' + [string]$r.error.message) }
    return $r.data
}
# Wie is ingelogd en wat mag hij nu? (Moet elke keer vers opgehaald worden als het postvenster opent.)
function Get-TikTokCreator { return (Invoke-TikTokApi 'https://open.tiktokapis.com/v2/post/publish/creator_info/query/' $null) }
function Get-TikTokStatus([string]$publishId) { return (Invoke-TikTokApi 'https://open.tiktokapis.com/v2/post/publish/status/fetch/' @{ publish_id = $publishId }) }
# inbox = centrale koppeling zonder Direct Post (tot de TikTok-audit), direct = postvenster hieronder.
function Get-TikTokModus {
    $k = Get-Koppeling $TikTokFile
    if (-not ($k -and $k.Centraal)) { return 'direct' }
    $cfg = Get-CentraleConfig
    if ($cfg -and $cfg.tiktok_direct_post -and ([string]$k.Scope -match 'video\.publish')) { return 'direct' }
    return 'inbox'
}
# Uitleg in gewone taal bij foutcodes van TikTok.
function Get-TikTokUitleg([string]$code) {
    switch -Regex ($code) {
        'spam_risk_too_many_pending_share'   { return 'Er staan al 5 video''s in je TikTok-inbox die nog niet gepost zijn. Maak die eerst af in de TikTok-app.' }
        'spam_risk_too_many_posts'           { return 'Je hebt vandaag het maximum aantal posts via apps bereikt. Probeer het morgen opnieuw.' }
        'spam_risk_user_banned_from_posting' { return 'TikTok laat dit account nu niet posten.' }
        'reached_active_user_cap'            { return 'De app heeft vandaag het maximum aantal gebruikers bereikt. Probeer het later opnieuw.' }
        'unaudited_client_can_only_post_to_private_accounts' { return 'Je TikTok-app is nog niet goedgekeurd: dan moet je TikTok-account op privé staan en kun je alleen posten met "Alleen ik".' }
        'privacy_level_option_mismatch'      { return 'Deze zichtbaarheid mag niet voor dit account. Kies een andere.' }
        'time-?out|timed out'                { return 'TikTok reageerde niet op tijd. Probeer het over een paar minuten opnieuw.' }
        'duration_check_failed'              { return 'De video is te lang voor dit account.' }
        'file_format_check_failed'           { return 'TikTok accepteert dit videobestand niet (gebruik mp4 met H.264).' }
        'frame_rate_check_failed|picture_size_check_failed' { return 'De beeldgrootte of beeldsnelheid van de video wordt niet geaccepteerd.' }
        'spam_risk'                          { return 'TikTok heeft de post tegengehouden (te veel dezelfde posts of tekst).' }
        'scope_not_authorized|scope_permission_missed' { return 'De TikTok-koppeling mist het recht om te posten. Koppel TikTok opnieuw en laat alle vinkjes aan.' }
        '\(403\)|^403|forbidden'             { return 'TikTok weigert de post. Zolang je TikTok-app nog niet is goedgekeurd moet je TikTok-account op privé staan (TikTok-app > Profiel > Instellingen > Privacy > Privé-account) en kun je alleen posten met "Alleen ik".' }
        default                              { return '' }
    }
}

# Een video die naar TikTok is gestuurd maar nog niet bevestigd is, blijft bij de clip bewaard (ttId). Sluit je het venster,
# valt het internet weg of duurt het verwerken lang, dan kijkt Kliplab dat na voordat dezelfde clip nog een keer gaat.
function Set-TikTokBezig([string]$key, [string]$id) {
    Reload-State; $s = Get-State $key
    Set-Prop $s 'ttId' $id; Set-Prop $s 'ttTijd' $(if ($id) { Get-Date -Format 'yyyy-MM-dd HH:mm' } else { '' }); Save-Status
}
function Set-TikTokGepost($c) {
    Reload-State; $s = Get-State $c.Key; $s.tiktok = $true; Set-Prop $s 'ttId' ''; Set-Prop $s 'ttTijd' ''; Save-Status
    $c.TikTok = $true
}
# vrij = mag gestuurd worden, gepost = de vorige keer is toch gelukt, inbox = staat in de TikTok-inbox, bezig = niet zeker.
function Get-TikTokVorige($c) {
    Reload-State; $s = Get-State $c.Key; $id = [string]$s.ttId
    if (-not $id -or $s.tiktok) { return 'vrij' }
    try { $st = Get-TikTokStatus $id } catch { Write-Log ('TikTok: vorige keer nakijken lukte niet: ' + $_.Exception.Message); return 'bezig' }
    switch ([string]$st.status) {
        'PUBLISH_COMPLETE'   { Set-TikTokGepost $c; Write-Log ('TikTok: stond er al op: ' + $c.Title); return 'gepost' }
        'SEND_TO_USER_INBOX' { return 'inbox' }
        'FAILED'             { Set-TikTokBezig $c.Key ''; return 'vrij' }
    }
    return 'bezig'
}

# Upload naar TikTok (draait als achtergrondtaak, zodat het venster blijft reageren).
# Geeft OK|publish_id, FOUT|melding (staat er zeker niet op) of ONZEKER|publish_id (alles verstuurd, maar geen antwoord).
# TikTok plaatst de video zodra alles binnen is, ook als het antwoord nooit aankomt. Daarom vraagt Kliplab eerst na wat er
# binnen is, en stuurt anders hetzelfde deel nog een keer voor dezelfde post (dat kan geen tweede post worden).
$TikTokJob = {
    param($token, $path, $postInfoJson, $modus, [string]$basis = 'https://open.tiktokapis.com', $wachten = @(5, 15, 30, 60, 120))
    $ProgressPreference = 'SilentlyContinue'
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }
    Add-Type -AssemblyName System.Net.Http
    $hc = $null; $fs = $null
    try {
        $size = (Get-Item -LiteralPath $path).Length
        $mb = 1024 * 1024
        if ($size -le 64 * $mb) { $chunk = $size; $count = 1 } else { $chunk = 10 * $mb; $count = [int][math]::Floor($size / $chunk) }
        $bron = @{ source = 'FILE_UPLOAD'; video_size = $size; chunk_size = $chunk; total_chunk_count = $count }
        # inbox: video gaat naar de TikTok-inbox van de maker (geen post_info; de maker kiest alles in de TikTok-app).
        if ($modus -eq 'inbox') { $initUrl = $basis + '/v2/post/publish/inbox/video/init/'; $body = @{ source_info = $bron } | ConvertTo-Json -Depth 5 -Compress }
        else { $initUrl = $basis + '/v2/post/publish/video/init/'; $body = @{ post_info = ($postInfoJson | ConvertFrom-Json); source_info = $bron } | ConvertTo-Json -Depth 5 -Compress }
        try {
            $init = Invoke-RestMethod -TimeoutSec 60 -Method Post -Uri $initUrl -Headers @{ Authorization = "Bearer $token" } `
                -ContentType 'application/json; charset=UTF-8' -Body ([Text.Encoding]::UTF8.GetBytes($body))
        } catch {
            $d = if ($_.ErrorDetails -and $_.ErrorDetails.Message) { $_.ErrorDetails.Message } else { $_.Exception.Message }
            # Windows PowerShell geeft het antwoord van TikTok soms niet mee; dan zelf uitlezen (daar staat de echte reden in).
            if (-not ($_.ErrorDetails -and $_.ErrorDetails.Message)) {
                try { $rs = $_.Exception.Response.GetResponseStream(); if ($rs.CanSeek) { $rs.Position = 0 }; $b = (New-Object IO.StreamReader($rs)).ReadToEnd(); if ($b) { $d = $b } } catch { }
            }
            try { $j = $d | ConvertFrom-Json; if ($j.error.code) { $d = [string]$j.error.code + ' ' + [string]$j.error.message } } catch { }
            throw $d
        }
        if ($init.error -and [string]$init.error.code -ne 'ok') { throw ([string]$init.error.code + ' ' + [string]$init.error.message) }
        $url = [string]$init.data.upload_url; $id = [string]$init.data.publish_id
        $type = switch ([IO.Path]::GetExtension($path).ToLower()) { '.mov' { 'video/quicktime' } '.webm' { 'video/webm' } default { 'video/mp4' } }
        $hc = New-Object System.Net.Http.HttpClient
        $hc.Timeout = [TimeSpan]::FromMinutes(30)
        $fs = [IO.File]::OpenRead($path)
        for ($i = 0; $i -lt $count; $i++) {
            $first = [int64]$i * $chunk
            $len = if ($i -eq $count - 1) { $size - $first } else { $chunk }
            $buf = New-Object byte[] $len
            $read = 0
            while ($read -lt $len) { $n = $fs.Read($buf, $read, [int]($len - $read)); if ($n -le 0) { break }; $read += $n }
            $ronde = 0; $twijfel = $false
            while ($true) {
                $code = 0; $tekst = ''
                try {
                    $content = New-Object System.Net.Http.ByteArrayContent(, $buf)
                    $content.Headers.ContentType = New-Object System.Net.Http.Headers.MediaTypeHeaderValue($type)
                    $content.Headers.ContentRange = New-Object System.Net.Http.Headers.ContentRangeHeaderValue($first, ($first + $len - 1), $size)
                    $resp = $hc.PutAsync($url, $content).GetAwaiter().GetResult()
                    $code = [int]$resp.StatusCode; $tekst = [string]$resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
                } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; $tekst = [string]$e.Message }
                if ($code -ge 200 -and $code -lt 300) { break }
                $fout = 'upload deel {0} gaf {1}: {2}' -f ($i + 1), $code, $tekst
                # Een duidelijke weigering bij de eerste keer: dan is er niets geplaatst.
                if (-not $twijfel -and $code -notin 0, 408, 429 -and $code -lt 500) { throw $fout }
                $twijfel = $true
                if ($ronde -ge @($wachten).Count) { if ($i -eq $count - 1) { return "ONZEKER|$id" }; throw $fout }
                Start-Sleep -Seconds (@($wachten)[$ronde]); $ronde++
                $st = $null
                try {
                    $st = (Invoke-RestMethod -TimeoutSec 30 -Method Post -Uri ($basis + '/v2/post/publish/status/fetch/') -Headers @{ Authorization = "Bearer $token" } `
                        -ContentType 'application/json; charset=UTF-8' -Body (@{ publish_id = $id } | ConvertTo-Json -Compress)).data
                } catch { }
                if ($st -and [string]$st.status -eq 'FAILED') { throw ([string]$st.fail_reason) }
                if ($st -and ([string]$st.status -in 'PUBLISH_COMPLETE', 'SEND_TO_USER_INBOX' -or [int64]$st.uploaded_bytes -ge ($first + $len))) { break }
            }
        }
        "OK|$id"
    } catch {
        "FOUT|$(([string]$_.Exception.Message) -replace '[\r\n|]+', ' ')"
    } finally { if ($fs) { $fs.Dispose() }; if ($hc) { $hc.Dispose() } }
}

# ---------- Instagram (Instagram Graph API via Facebook-login; Reels uploaden vanaf deze pc)
# Nodig: een professioneel Instagram-account (Creator of Bedrijf), gekoppeld aan een Facebook-pagina,
# en een eigen Meta-app. Voor je eigen account is geen app review nodig.
function Connect-Instagram([string]$appId, [string]$appSecret) {
    if (-not $script:HasGui) { throw 'Instagram koppelen kan alleen vanuit het venster.' }
    $appId = $appId.Trim(); $appSecret = $appSecret.Trim()
    if (-not $appId -or -not $appSecret) { throw 'Vul de App-ID en het App-geheim van je Meta-app in.' }
    $koppel = New-KoppelListener $false
    # De poort gaat mee in "state": de doorstuurpagina stuurt het antwoord naar die poort op deze pc.
    $state = (New-RandomString 16) + '.' + $koppel.Poort
    # extras = het Instagram-keuzescherm van Meta: daar kies je je Instagram-account en de pagina waar het aan hangt.
    $q = [ordered]@{ client_id = $appId; redirect_uri = $InstaRedirect; state = $state; response_type = 'code'; scope = $InstaScopes; extras = '{"setup":{"channel":"IG_API_ONBOARDING"}}' }
    $qs = ($q.GetEnumerator() | ForEach-Object { '{0}={1}' -f $_.Key, [Uri]::EscapeDataString([string]$_.Value) }) -join '&'
    Start-Process ('https://www.facebook.com/' + $MetaVersie + '/dialog/oauth?' + $qs)
    $query = Receive-OAuthCode 'Instagram' $koppel
    if ($query['error']) { throw ('Geen toestemming gegeven: ' + $query['error_description']) }
    if ($query['state'] -ne $state) { throw 'Onverwacht antwoord van Facebook (state klopt niet).' }
    $g = 'https://graph.facebook.com/' + $MetaVersie
    try {
        $kort = Invoke-RestMethod -TimeoutSec 30 -Uri ($g + '/oauth/access_token') -Body @{ client_id = $appId; client_secret = $appSecret; redirect_uri = $InstaRedirect; code = $query['code'] }
        $lang = Invoke-RestMethod -TimeoutSec 30 -Uri ($g + '/oauth/access_token') -Body @{ grant_type = 'fb_exchange_token'; client_id = $appId; client_secret = $appSecret; fb_exchange_token = $kort.access_token }
    } catch { throw ('Koppelen met Instagram mislukt: ' + (Get-ApiFout $_)) }
    $ut = $lang.access_token
    $velden = 'name,access_token,instagram_business_account{id,username},connected_instagram_account{id,username}'
    # Alle pagina's die je beheert: rechtstreeks, en (als je een bedrijfsportfolio hebt) via dat portfolio.
    $pages = @()
    try { $pages += @((Invoke-RestMethod -TimeoutSec 30 -Uri ($g + '/me/accounts') -Body @{ fields = $velden; limit = 100; access_token = $ut }).data) } catch { Write-Log ('Instagram: pagina''s ophalen mislukt: ' + (Get-ApiFout $_)) }
    try {
        foreach ($bz in @((Invoke-RestMethod -TimeoutSec 30 -Uri ($g + '/me/businesses') -Body @{ fields = 'name'; access_token = $ut }).data)) {
            foreach ($soort in 'owned_pages', 'client_pages') {
                try { $pages += @((Invoke-RestMethod -TimeoutSec 30 -Uri ($g + '/' + $bz.id + '/' + $soort) -Body @{ fields = $velden; limit = 100; access_token = $ut }).data) } catch { }
            }
        }
    } catch { }
    foreach ($p in $pages) {
        if (-not ($p.instagram_business_account -and $p.instagram_business_account.id) -and $p.connected_instagram_account -and $p.connected_instagram_account.id) {
            Set-Prop $p 'instagram_business_account' $p.connected_instagram_account
        }
    }
    $metIg = @($pages | Where-Object { $_.instagram_business_account -and $_.instagram_business_account.id -and $_.access_token })
    if (-not $metIg.Count) {
        # Precies uitleggen wat er mis is, in plaats van een algemene melding.
        $geweigerd = @()
        try { $geweigerd = @((Invoke-RestMethod -TimeoutSec 30 -Uri ($g + '/me/permissions') -Body @{ access_token = $ut }).data | Where-Object { $_.status -ne 'granted' } | ForEach-Object { $_.permission }) } catch { }
        $namen = @($pages | ForEach-Object { '"' + (Repair-Utf8 ([string]$_.name)) + '"' } | Select-Object -Unique)
        Write-Log ('Instagram: pagina''s gevonden: ' + $(if ($namen.Count) { $namen -join ', ' } else { 'geen' }) + '; niet toegestaan: ' + $(if ($geweigerd.Count) { $geweigerd -join ', ' } else { 'niets' }))
        if ($geweigerd.Count) { throw ('Bij het inloggen is geen toestemming gegeven voor: ' + ($geweigerd -join ', ') + '. Klik opnieuw op Instagram koppelen en laat bij Facebook alle vinkjes aan.') }
        if (-not $namen.Count) { throw 'Facebook gaf geen enkele Facebook-pagina terug. Vink bij het inloggen je Facebook-pagina aan (bij "Kies de pagina''s"), of maak eerst een Facebook-pagina en koppel je Instagram daaraan.' }
        throw ('Facebook vond je pagina ' + ($namen -join ', ') + ', maar daar hangt geen Instagram-account aan. Koppel je Instagram aan die pagina: open de pagina op Facebook > Instellingen > Gekoppelde accounts > Instagram > Account koppelen. Klik daarna opnieuw op Instagram koppelen.')
    }
    $keuze = $metIg[0]
    if ($metIg.Count -gt 1) {
        foreach ($p in $metIg) {
            $a = [System.Windows.Forms.MessageBox]::Show(('Posten naar Instagram-account @{0} (pagina "{1}")?' -f $p.instagram_business_account.username, (Repair-Utf8 ([string]$p.name))), 'Instagram-account kiezen', 'YesNo')
            if ($a -eq 'Yes') { $keuze = $p; break }
        }
    }
    $oud = Get-Koppeling $InstaFile
    $k = [pscustomobject]@{
        AppId = $appId; Secret = (Protect-Text $appSecret); Token = (Protect-Text ([string]$keuze.access_token))
        IgId = [string]$keuze.instagram_business_account.id; IgNaam = [string]$keuze.instagram_business_account.username
        Pagina = (Repair-Utf8 ([string]$keuze.name))
        # Eerste keer gekoppeld: automatisch posten gaat ook naar Instagram. Daarna blijft je eigen keuze staan.
        Auto = $(if ($oud -and ($oud.PSObject.Properties.Name -contains 'Auto')) { [bool]$oud.Auto } else { $true })
    }
    Save-Koppeling $InstaFile $k
    Reset-InstaMeting
    Write-Log ('Instagram gekoppeld: @' + $k.IgNaam)
    return $k
}

# ---------- Instagram via de centrale Kliplab-app (Meta "Unified login" = Facebook Login for Business met config_id).
# Geen Facebook-pagina en geen eigen Meta-app nodig: alleen een professioneel Instagram-account (Creator of Bedrijf).
# De rechten staan in de configuratie bij Meta (config_id). Het token (Business Integration System User) verloopt
# standaard niet. Posten gaat via graph.facebook.com, net als bij de oude koppeling.
function ConvertFrom-IsoTijd([string]$t) {
    $d = [datetime]::MinValue
    if ($t) { [void][datetime]::TryParse($t, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$d) }
    return $d.ToUniversalTime()
}
function Connect-InstagramCentraal {
    if (-not $script:HasGui) { throw 'Instagram koppelen kan alleen vanuit het venster.' }
    $cfg = Get-CentraleConfig
    if (-not ($cfg -and [string]$cfg.instagram_app_id -and [string]$cfg.instagram_config_id)) { throw 'De Kliplab-server is niet bereikbaar. Controleer je internet en probeer het opnieuw.' }
    $koppel = New-KoppelListener $false
    # De poort gaat mee in "state": de terugpagina op de Kliplab-server stuurt het antwoord naar die poort op deze pc.
    $state = (New-RandomString 16) + '.' + $koppel.Poort
    $q = [ordered]@{
        client_id = [string]$cfg.instagram_app_id; redirect_uri = ($KliplabServer + '/terug/instagram'); config_id = [string]$cfg.instagram_config_id
        response_type = 'code'; override_default_response_type = 'true'; state = $state
    }
    $qs = ($q.GetEnumerator() | ForEach-Object { '{0}={1}' -f $_.Key, [Uri]::EscapeDataString([string]$_.Value) }) -join '&'
    Start-Process ('https://www.facebook.com/' + $MetaVersie + '/dialog/oauth?' + $qs)
    $query = Receive-OAuthCode 'Instagram' $koppel
    if ($query['error']) { throw ('Geen toestemming gegeven: ' + $query['error_description']) }
    if ($query['state'] -ne $state) { throw 'Onverwacht antwoord van Instagram (state klopt niet).' }
    try { $tok = Invoke-KliplabServer '/instagram/token' @{ code = $query['code'] } } catch { throw ('Koppelen met Instagram mislukt: ' + (Get-ApiFout $_)) }
    if (-not $tok.access_token) { throw 'Koppelen met Instagram mislukt: geen token ontvangen.' }
    try { $accounts = @((Invoke-RestMethod -TimeoutSec 30 -Uri ('https://graph.facebook.com/' + $MetaVersie + '/me/assigned_instagram_accounts') -Body @{ fields = 'id,username'; access_token = [string]$tok.access_token }).data) }
    catch { throw ('Instagram-account ophalen mislukt: ' + (Get-ApiFout $_)) }
    $acc = $accounts | Where-Object { $_.id } | Select-Object -First 1
    if (-not $acc) { throw 'Je hebt bij het inloggen geen Instagram-account gedeeld met Kliplab. Klik opnieuw op Instagram koppelen en kies je Instagram-account.' }
    $nu = (Get-Date).ToUniversalTime()
    $oud = Get-Koppeling $InstaFile
    $k = [pscustomobject]@{
        Soort = 'unified'; IgId = [string]$acc.id; IgNaam = [string]$acc.username; Pagina = ''
        Token = (Protect-Text ([string]$tok.access_token)); TokenVan = $nu.ToString('o')
        TokenTot = $(if ([int]$tok.expires_in -gt 0) { $nu.AddSeconds([int]$tok.expires_in).ToString('o') } else { '' })
        Auto = $(if ($oud -and ($oud.PSObject.Properties.Name -contains 'Auto')) { [bool]$oud.Auto } else { $true })
    }
    Save-Koppeling $InstaFile $k
    Reset-InstaMeting
    Write-Log ('Instagram gekoppeld (Unified login): @' + $k.IgNaam)
    return $k
}
# Token om mee te posten. Unified login: verloopt meestal niet (anders opnieuw koppelen na TokenTot).
# Oude Instagram Login-koppeling (Soort 'instagram'): verlengen als het minder dan 50 dagen geldig is (mag pas na 24 uur).
function Get-InstaToken {
    $k = Get-Koppeling $InstaFile
    $tok = Get-Geheim $k 'Token'
    if (-not $tok) { return $tok }
    $nu = (Get-Date).ToUniversalTime()
    if ([string]$k.Soort -eq 'unified') {
        if ($k.TokenTot -and (ConvertFrom-IsoTijd ([string]$k.TokenTot)) -lt $nu) { Write-Log 'Instagram: koppeling verlopen, opnieuw koppelen nodig.'; return '' }
        return $tok
    }
    if ([string]$k.Soort -ne 'instagram') { return $tok }
    $tot = ConvertFrom-IsoTijd ([string]$k.TokenTot); $van = ConvertFrom-IsoTijd ([string]$k.TokenVan)
    if ($k.TokenTot -and $tot -lt $nu) { Write-Log 'Instagram: koppeling verlopen, opnieuw koppelen nodig.'; return '' }
    if ((($tot - $nu).TotalDays -lt 50) -and (($nu - $van).TotalHours -gt 24)) {
        try {
            $r = Invoke-RestMethod -TimeoutSec 30 -Uri 'https://graph.instagram.com/refresh_access_token' -Body @{ grant_type = 'ig_refresh_token'; access_token = $tok }
            if ($r.access_token) {
                $tok = [string]$r.access_token
                Set-Prop $k 'Token' (Protect-Text $tok); Set-Prop $k 'TokenVan' $nu.ToString('o')
                Set-Prop $k 'TokenTot' $nu.AddSeconds([int]$r.expires_in).ToString('o'); Save-Koppeling $InstaFile $k
                Write-Log 'Instagram: koppeling verlengd.'
            }
        } catch { Write-Log ('Instagram: verlengen lukte niet: ' + (Get-ApiFout $_)) }
    }
    return $tok
}
# Alleen de oude Instagram Login-koppeling gebruikt graph.instagram.com; Unified login en de koppeling via een Facebook-pagina graph.facebook.com.
function Get-InstaBasis($k) { if ($k -and [string]$k.Soort -eq 'instagram') { return 'https://graph.instagram.com' } else { return 'https://graph.facebook.com' } }

# Upload naar Instagram als Reel (achtergrondtaak): container maken, bestand uploaden, wachten tot Instagram
# klaar is met verwerken, publiceren. Geeft OK|media-id|link of FOUT|melding.
# $proef = als proefreel (eerst alleen voor wie je nog niet volgt; doet hij het goed, dan deelt Instagram hem zelf met je
# volgers). Wil Instagram dat niet, dan een gewone Reel. Bij een proefreel staat er |proef achter het antwoord.
# Vlak voor het publiceren komt het nummer van de container in $bezig. Valt de pc dan uit, dan kijkt Kliplab de volgende
# keer eerst of de Reel er al staat. Complete-Insta haalt het bestand weg als de Reel er staat.
# Instagram verwerkt de video al tijdens het uploaden en geeft het na ongeveer 32 seconden op (ProcessingFailedError). Een
# clip van een minuut in 1080p haalt dat niet, ook niet bij een nieuwe poging; dezelfde clip in 720p wel (gemeten 29-12-2026).
# Daarom: twee keer de gewone clip, en dan met $ffmpeg een kleinere versie. Dan staat er |klein achter het antwoord.
$InstaJob = {
    param($token, $igId, $path, $caption, [bool]$feed, $versie, $basis, [int]$tel = 5, [string]$bezig = '', [bool]$proef = $false, [string]$ffmpeg = '')   # $tel = seconden tussen twee controles
    $ProgressPreference = 'SilentlyContinue'
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }
    Add-Type -AssemblyName System.Net.Http
    function Fout($e) {
        $d = if ($e.ErrorDetails -and $e.ErrorDetails.Message) { $e.ErrorDetails.Message } else { $e.Exception.Message }
        try { $j = $d | ConvertFrom-Json; if ($j.error.message) { $d = [string]$j.error.message } } catch { }
        return $d
    }
    # Het nummer van de Reel met dit bijschrift, geplaatst rond $rond. Veel clips hebben dezelfde tekst, dus het tijdstip telt mee.
    function Zoek-Reel([string]$bijschrift, [DateTime]$rond, [int]$aantal) {
        $wil = ($bijschrift -replace '\s+', ' ').Trim(); $best = ''; $verschil = 5.0   # hooguit 5 minuten ernaast
        foreach ($m in @((Invoke-RestMethod -TimeoutSec 30 -Uri ($g + '/' + $igId + '/media') -Body @{ fields = 'id,caption,timestamp'; limit = $aantal; access_token = $token }).data)) {
            if ((([string]$m.caption) -replace '\s+', ' ').Trim() -ne $wil) { continue }
            try { $t = $(if ($m.timestamp -is [DateTime]) { $m.timestamp.ToUniversalTime() } else { [DateTimeOffset]::Parse([string]$m.timestamp, [Globalization.CultureInfo]::InvariantCulture).UtcDateTime }) } catch { continue }
            $v = [Math]::Abs(($t - $rond).TotalMinutes)
            if ($v -lt $verschil) { $verschil = $v; $best = [string]$m.id }
        }
        return $best
    }
    function Klaar([string]$nummer) {
        if (-not $nummer) { return 'OK|geplaatst|' }
        $link = ''
        try { $link = [string](Invoke-RestMethod -TimeoutSec 30 -Uri ($g + '/' + $nummer) -Body @{ fields = 'permalink'; access_token = $token }).permalink } catch { }
        return "OK|$nummer|$link"
    }
    $g = $(if ($basis) { $basis } else { 'https://graph.facebook.com' }) + '/' + $versie
    $hc = $null; $fs = $null; $klein = ''
    try {
        # Ging de vorige poging mis tijdens het publiceren? Eerst kijken of de Reel er toch staat.
        $v = $null; $vTijd = [DateTime]::MinValue
        if ($bezig -and (Test-Path -LiteralPath $bezig)) {
            try { $v = [IO.File]::ReadAllText($bezig) | ConvertFrom-Json; $vTijd = New-Object DateTime ([long]$v.tijd), ([DateTimeKind]::Utc) } catch { $v = $null }
            if ($v -and ([string]$v.account -ne [string]$igId -or -not [string]$v.container)) { $v = $null }   # intussen een ander account gekoppeld
        }
        if ($v) {
            try {
                $staat = ''
                try { $staat = [string](Invoke-RestMethod -TimeoutSec 30 -Uri ($g + '/' + [string]$v.container) -Body @{ fields = 'status_code'; access_token = $token }).status_code }
                catch {
                    $code = 0; try { $code = [int]$_.Exception.Response.StatusCode } catch { }
                    if ($code -notin 400, 404) { throw }   # 400 of 404: Instagram kent de container niet meer, dan telt alleen het profiel
                }
                if ($staat -eq 'PUBLISHED') {
                    $nr = ''; try { $nr = Zoek-Reel ([string]$v.bijschrift) $vTijd 50 } catch { }
                    return (Klaar $nr)
                }
                if ($staat -notin 'FINISHED', 'ERROR', 'EXPIRED') {
                    $nr = Zoek-Reel ([string]$v.bijschrift) $vTijd 50
                    if ($nr) { return (Klaar $nr) }
                    if ($staat) { throw ('Instagram is er nog mee bezig (' + $staat + ')') }
                }
            } catch { throw ('kon niet nakijken of deze clip al op Instagram staat: ' + (Fout $_)) }
            Remove-Item -LiteralPath $bezig -Force -ErrorAction SilentlyContinue   # staat er zeker niet op: gewoon opnieuw
        }
        $video = $path
        for ($beurt = 1; ; $beurt++) {
            $c = $null
            if ($proef) {
                # Meta: trial_params met graduation_strategy MANUAL of SS_PERFORMANCE; share_to_feed hoort daar niet bij.
                try {
                    $c = Invoke-RestMethod -TimeoutSec 60 -Method Post -Uri ($g + '/' + $igId + '/media') -ContentType 'application/x-www-form-urlencoded; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes(
                        ('media_type=REELS&upload_type=resumable&trial_params={0}&caption={1}&access_token={2}' -f [Uri]::EscapeDataString('{"graduation_strategy":"SS_PERFORMANCE"}'), [Uri]::EscapeDataString($caption), [Uri]::EscapeDataString($token))))
                } catch { $c = $null; $proef = $false }
            }
            if (-not $c) { try {
                $c = Invoke-RestMethod -TimeoutSec 60 -Method Post -Uri ($g + '/' + $igId + '/media') -ContentType 'application/x-www-form-urlencoded; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes(
                    ('media_type=REELS&upload_type=resumable&share_to_feed={0}&caption={1}&access_token={2}' -f $(if ($feed) { 'true' } else { 'false' }), [Uri]::EscapeDataString($caption), [Uri]::EscapeDataString($token))))
            } catch { throw ('container maken: ' + (Fout $_)) } }
            $id = [string]$c.id
            $uri = if ($c.uri) { [string]$c.uri } else { 'https://rupload.facebook.com/ig-api-upload/' + $versie + '/' + $id }
            $mislukt = ''; $verwerkFout = $false
            try {
                $size = (Get-Item -LiteralPath $video).Length
                $hc = New-Object System.Net.Http.HttpClient
                $hc.Timeout = [TimeSpan]::FromMinutes(30)
                $fs = [IO.File]::OpenRead($video)
                $req = New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Post, $uri)
                [void]$req.Headers.TryAddWithoutValidation('Authorization', 'OAuth ' + $token)
                [void]$req.Headers.TryAddWithoutValidation('offset', '0')
                [void]$req.Headers.TryAddWithoutValidation('file_size', [string]$size)
                $req.Content = New-Object System.Net.Http.StreamContent($fs)
                $resp = $hc.SendAsync($req).GetAwaiter().GetResult()
                if (-not $resp.IsSuccessStatusCode) { throw ('uploaden gaf {0}: {1}' -f [int]$resp.StatusCode, $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()) }
                $fs.Dispose(); $fs = $null
                $eind = (Get-Date).AddMinutes(15); $mis = 0
                while ($true) {
                    Start-Sleep -Seconds $tel
                    try { $st = Invoke-RestMethod -TimeoutSec 30 -Uri ($g + '/' + $id) -Body @{ fields = 'status_code,status'; access_token = $token }; $mis = 0 }
                    catch { $mis++; if ($mis -ge 5) { throw ('status: ' + (Fout $_)) }; continue }   # een hapering is geen mislukte post
                    if ($st.status_code -eq 'FINISHED') { break }
                    if ($st.status_code -in 'ERROR', 'EXPIRED') { $verwerkFout = ($st.status_code -eq 'ERROR'); throw ('Instagram kon de video niet verwerken: ' + [string]$st.status) }
                    if ((Get-Date) -gt $eind) { throw 'Instagram is na 15 minuten nog niet klaar met verwerken.' }
                }
            } catch {
                $mislukt = [string]$_.Exception.Message
                # Soms neemt Instagram de upload aan en zegt het pas daarna (status ERROR) dat verwerken niet lukte.
                if ($mislukt -notmatch 'ProcessingFailed|retriable"?:\s*true' -and -not $verwerkFout) { throw }
            } finally { if ($fs) { $fs.Dispose(); $fs = $null }; if ($hc) { $hc.Dispose(); $hc = $null } }
            if (-not $mislukt) { break }
            if ($beurt -eq 1) { Start-Sleep -Seconds (6 * $tel); continue }   # vaak lukt het een halve minuut later wel
            if ($beurt -ge 3) { throw ('Instagram kreeg de video niet verwerkt, ook niet in een kleinere versie. ' + $mislukt) }
            if (-not $ffmpeg) { throw ('Instagram kreeg de video niet verwerkt, en zonder ffmpeg kan Kliplab geen kleinere versie maken. ' + $mislukt) }
            $klein = Join-Path ([IO.Path]::GetTempPath()) ('kliplab-insta-' + [guid]::NewGuid().ToString('N') + '.mp4')
            # -threads 2: je kunt op dit moment aan het streamen zijn.
            $ErrorActionPreference = 'Continue'
            & $ffmpeg -nostdin -y -v error -threads 2 -i $path -vf "scale='min(720,iw)':-2,fps=30" -c:v libx264 -threads 2 -preset veryfast -crf 20 -pix_fmt yuv420p -c:a copy -movflags '+faststart' $klein 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $klein)) { throw ('Instagram kreeg de video niet verwerkt, en een kleinere versie maken lukte niet. ' + $mislukt) }
            $video = $klein
        }
        $extra = $(if ($proef) { '|proef' } else { '' }) + $(if ($klein) { '|klein' } else { '' })
        $pub = $null; $sinds = (Get-Date).ToUniversalTime()
        if ($bezig) {
            # Lukt bewaren niet, dan gewoon doorgaan met plaatsen.
            try {
                $map = Split-Path $bezig -Parent
                if (-not (Test-Path -LiteralPath $map)) { [void](New-Item -ItemType Directory -Path $map -Force) }
                [IO.File]::WriteAllText($bezig, (@{ container = $id; account = [string]$igId; bijschrift = [string]$caption; tijd = [string]$sinds.Ticks } | ConvertTo-Json -Compress))
            } catch { }
        }
        try { $pub = Invoke-RestMethod -TimeoutSec 60 -Method Post -Uri ($g + '/' + $igId + '/media_publish') -Body @{ creation_id = $id; access_token = $token } }
        catch {
            # Geen antwoord betekent niet dat het mislukt is: soms staat de Reel er al. Eerst nakijken, anders zet Kliplab hem
            # bij de volgende posttijd nog een keer online.
            $pf = Fout $_; $staat = ''
            for ($n = 0; $n -lt 6 -and $staat -ne 'PUBLISHED'; $n++) {
                Start-Sleep -Seconds $tel
                try { $staat = [string](Invoke-RestMethod -TimeoutSec 30 -Uri ($g + '/' + $id) -Body @{ fields = 'status_code'; access_token = $token }).status_code } catch { }
            }
            if ($staat -ne 'PUBLISHED') { throw ('publiceren: ' + $pf) }
            # Het nummer van de Reel opzoeken (nodig voor de cijfers).
            $nr = ''; try { $nr = Zoek-Reel $caption $sinds 5 } catch { }
            return ((Klaar $nr) + $extra)
        }
        (Klaar ([string]$pub.id)) + $extra
    } catch {
        "FOUT|$(([string]$_.Exception.Message) -replace '[\r\n|]+', ' ')"
    } finally { if ($klein) { Remove-Item -LiteralPath $klein -Force -ErrorAction SilentlyContinue } }
}
function Get-InstaBezig([string]$key) { return ((Get-UploadBezig $key) -replace '\.json$', '-insta.json') }
function Complete-Insta($c, [string]$out, [bool]$test = $false) {
    if ($out -notlike 'OK|*') {
        $msg = 'Instagram mislukt: ' + ($out -replace '^FOUT\|', '')
        Write-Log $msg; Send-Phone 'Kliplab: Instagram mislukt' $msg 'high'
        return $msg
    }
    $parts = $out.Split('|')
    Reload-State; $s = Get-State $c.Key; $s.instagram = $parts[1]; Set-Prop $s 'instaDatum' (Get-Date -Format 'yyyy-MM-dd HH:mm')
    if ([string]$s.instaFout) { Set-Prop $s 'instaFout' '' }
    if ($parts -contains 'proef') { Set-Prop $s 'proef' $true }
    if ($test) { Add-ClipGegevens $s $c.Key }
    Save-Status
    Remove-Item -LiteralPath (Get-InstaBezig $c.Key) -Force -ErrorAction SilentlyContinue
    $c.Instagram = $true
    $msg = 'Op Instagram gezet: ' + $(if ($parts[2]) { $parts[2] } elseif ($parts[1] -match '^\d+$') { 'Reel ' + $parts[1] } else { 'de link kon Kliplab niet ophalen, kijk op je profiel' })
    if ($parts -contains 'klein') { $msg += ' (in 720p: de gewone versie kreeg Instagram niet verwerkt)' }
    if ($test) { $msg += $(if ($s.proef) { ' (als proefreel)' } else { '' }) + '. Dit is een test: over 3 dagen kijkt Kliplab of hij ook naar YouTube gaat.' }
    Write-Log $msg; Send-Phone 'Kliplab: op Instagram' ('[{0}] {1}' -f $c.Game, $msg) 'low'
    return $msg
}
function Get-InstaCaption($c) { return (Add-TwitchLine ([string]$c.Text)) }

# Een clip automatisch op Instagram zetten. De poging wordt eerst onthouden (instaPogingen): loopt de taak vast of
# wordt hij afgebroken, dan weet de volgende beurt nog dat Instagram niet gelukt is.
$script:InstaMaxPogingen = 3
# $test = eerst testen (zie Update-TestUitslagen). De eerste poging gaat als proefreel, als het account dat mag.
function Send-InstaAuto($c, $ki, [bool]$test = $false) {
    $proef = ($test -and [int](Get-State $c.Key).instaPogingen -eq 0 -and (Test-ProefReels (Get-InstaToken) $ki))
    Reload-State; $s = Get-State $c.Key; Set-Prop $s 'instaPogingen' ([int]$s.instaPogingen + 1); Save-Status
    $iout = [string](& $InstaJob (Get-InstaToken) ([string]$ki.IgId) $c.Mp4 (Get-InstaCaption $c) $true $MetaVersie (Get-InstaBasis $ki) 5 (Get-InstaBezig $c.Key) $proef ([string](Find-Ffmpeg)) | Select-Object -Last 1)
    [void](Complete-Insta $c $iout $test)
    if ($test -and $iout -like 'OK|*') { Reload-Cfg; Set-GameBeurt ([string]$c.Game); Save-Cfg }
    if ($iout -notlike 'OK|*') {
        Reload-State; $s = Get-State $c.Key; $p = [int]$s.instaPogingen
        Set-Prop $s 'instaFout' (Get-InstaFoutKort $iout); Save-Status   # voor Controle van de wachtrij
        if ($p -ge $script:InstaMaxPogingen) {
            $m = ('Instagram lukte {0} keer niet voor "{1}". Kliplab probeert het niet meer: {2}zet hem zelf op Instagram (Clips > Posten > Instagram).{3}' -f $p, $c.Title, $(if (Test-Path -LiteralPath (Get-InstaBezig $c.Key)) { 'kijk eerst op je profiel of hij er al staat. Zo niet, ' } else { '' }), $(if ($test) { ' Hij gaat zonder test naar YouTube.' } else { '' }))
            Write-Log $m; Send-Phone ($Merk + ': Instagram opgegeven') $m 'high'
        } else { Write-Log ('Instagram: bij de volgende posttijd nog een keer (poging {0} van {1}).' -f ($p + 1), $script:InstaMaxPogingen) }
    }
}
# ---------------------------------------------------------------- verhaal op Instagram (zie verhaal.ps1)
# Het bestand naar Instagram sturen (hetzelfde uploadadres als bij een Reel).
function Send-InstaBestand([string]$uri, [string]$token, [string]$path) {
    Add-Type -AssemblyName System.Net.Http
    $hc = New-Object System.Net.Http.HttpClient; $fs = $null
    try {
        $hc.Timeout = [TimeSpan]::FromMinutes(10)
        $fs = [IO.File]::OpenRead($path)
        $req = New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Post, $uri)
        [void]$req.Headers.TryAddWithoutValidation('Authorization', 'OAuth ' + $token)
        [void]$req.Headers.TryAddWithoutValidation('offset', '0')
        [void]$req.Headers.TryAddWithoutValidation('file_size', [string](Get-Item -LiteralPath $path).Length)
        $req.Content = New-Object System.Net.Http.StreamContent($fs)
        $resp = $hc.SendAsync($req).GetAwaiter().GetResult()
        if (-not $resp.IsSuccessStatusCode) { throw ('uploaden gaf {0}: {1}' -f [int]$resp.StatusCode, $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()) }
    } finally { if ($fs) { $fs.Dispose() }; $hc.Dispose() }
}
# Instagram laat alleen zakelijke accounts een verhaal plaatsen via een app. De melding van Instagram zegt dat niet altijd
# duidelijk, daarom staat het erbij als het daarop lijkt.
function Get-VerhaalUitleg([string]$m) {
    if ($m.Length -gt 220) { $m = $m.Substring(0, 220) }
    if ($m -match '(?i)business|not supported|unsupported|\(#10\)|permission|media type') {
        return ($m.Trim() + '. Instagram laat een app alleen een verhaal plaatsen bij een zakelijk account (niet bij een makersaccount). Kijk in de Instagram-app welk soort account je hebt')
    }
    return $m.Trim()
}
# Een filmpje als verhaal op Instagram zetten. Geeft 'OK|nummer' of 'FOUT|reden'. $tel = seconden tussen twee controles.
# Een verhaal heeft geen tekst en geen stickers: die kan Instagram via een app niet plaatsen.
function Send-InstaVerhaal([string]$mp4, [int]$tel = 5) {
    if (-not (Test-InstaGekoppeld)) { return 'FOUT|Instagram is niet gekoppeld (Instellingen > Koppelingen > Instagram en TikTok koppelen)' }
    $token = Get-InstaToken
    if (-not $token) { return 'FOUT|de koppeling met Instagram is verlopen, koppel Instagram opnieuw' }
    if (-not (Test-Path -LiteralPath $mp4)) { return 'FOUT|het filmpje bestaat niet meer' }
    $ki = Get-Koppeling $InstaFile; $igId = [string]$ki.IgId
    $g = (Get-InstaBasis $ki) + '/' + $MetaVersie
    try {
        try {
            $c = Invoke-RestMethod -TimeoutSec 60 -Method Post -Uri ($g + '/' + $igId + '/media') -ContentType 'application/x-www-form-urlencoded; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes(
                ('media_type=STORIES&upload_type=resumable&access_token={0}' -f [Uri]::EscapeDataString($token))))
        } catch {
            # Helemaal geen antwoord: geen internet of Instagram is weg. De clip-hulp probeert het dan later opnieuw.
            $antw = $null; try { $antw = $_.Exception.Response } catch { }
            if (-not $antw -and -not [string]$_.ErrorDetails.Message -and $_.Exception.GetType().Name -in 'WebException', 'HttpRequestException', 'TaskCanceledException') { return ('FOUT|' + $VerhaalGeenNet + ': ' + (([string]$_.Exception.Message) -replace '[\r\n|]+', ' ')) }
            throw ('verhaal aanmaken: ' + (Get-ApiFout $_))
        }
        $id = [string]$c.id
        if (-not $id) { throw 'verhaal aanmaken: Instagram gaf geen nummer terug' }
        $uri = $(if ($c.uri) { [string]$c.uri } else { 'https://rupload.facebook.com/ig-api-upload/' + $MetaVersie + '/' + $id })
        Send-InstaBestand $uri $token $mp4
        $eind = (Get-Date).AddMinutes(5); $mis = 0
        while ($true) {
            Start-Sleep -Seconds $tel
            try { $st = Invoke-RestMethod -TimeoutSec 30 -Uri ($g + '/' + $id) -Body @{ fields = 'status_code,status'; access_token = $token }; $mis = 0 }
            catch { $mis++; if ($mis -ge 5) { throw ('status: ' + (Get-ApiFout $_)) }; continue }
            if ($st.status_code -eq 'FINISHED') { break }
            if ($st.status_code -in 'ERROR', 'EXPIRED') { throw ('Instagram kon het filmpje niet verwerken: ' + [string]$st.status) }
            if ((Get-Date) -gt $eind) { throw 'Instagram is na 5 minuten nog niet klaar met verwerken' }
        }
        try { $pub = Invoke-RestMethod -TimeoutSec 60 -Method Post -Uri ($g + '/' + $igId + '/media_publish') -Body @{ creation_id = $id; access_token = $token } }
        catch {
            # Geen antwoord betekent niet dat het mislukt is: soms staat het verhaal er al. Eerst nakijken, anders vraagt
            # Kliplab je om het zelf nog een keer te delen.
            $pf = Get-ApiFout $_; $staat = ''
            for ($n = 0; $n -lt 6 -and $staat -ne 'PUBLISHED'; $n++) {
                Start-Sleep -Seconds $tel
                try { $staat = [string](Invoke-RestMethod -TimeoutSec 30 -Uri ($g + '/' + $id) -Body @{ fields = 'status_code'; access_token = $token }).status_code } catch { }
            }
            if ($staat -ne 'PUBLISHED') { throw ('plaatsen: ' + $pf) }
            return ('OK|' + $id)
        }
        return ('OK|' + [string]$pub.id)
    } catch { return ('FOUT|' + ((Get-VerhaalUitleg ([string]$_.Exception.Message)) -replace '[\r\n|]+', ' ')) }
}
# ClipPoster.ps1 -Verhaal <bestand>: plaatsen en de uitslag naast het bestand zetten (de clip-hulp leest die).
function Invoke-VerhaalPost([string]$mp4) {
    $uit = [string](Send-InstaVerhaal $mp4 | Select-Object -Last 1)
    Write-Log ('Verhaal op Instagram: ' + $(if ($uit -like 'OK|*') { 'geplaatst.' } else { 'mislukt: ' + ($uit -replace '^FOUT\|', '') }))
    try { [IO.File]::WriteAllText(($mp4 + '.uitslag.txt'), $uit) } catch { }
    return $uit
}
function Get-VerhaalTekst {
    $c = Verhaal-Lees $script:TelefoonMap
    if (-not $c.Aan) { return 'uit' }
    $d = @(); if ($c.Vooraf) { $d += 'om ' + (Verhaal-PlaatsTijd $c) + ' vanzelf op Instagram' }; if ($c.Live) { $d += 'bij live gaan naar je telefoon' }
    return ('aan (start {0}; {1})' -f (Verhaal-TijdTekst ([string]$c.Starttijd)), $(if ($d.Count) { $d -join ', ' } else { 'beide onderdelen staan uit' }))
}

# Welke clip mag nog een keer naar Instagram? Op YouTube gezet in de afgelopen 3 dagen, Instagram wel geprobeerd
# maar niet gelukt, minder dan 3 pogingen, en de video is er nog. Oudste eerst. $null = geen.
function Get-InstaHerkansing($all, [string]$behalve = '', [datetime]$nu = (Get-Date)) {
    $grens = $nu.AddDays(-3).ToString('yyyy-MM-dd HH:mm')
    foreach ($c in @($all | Sort-Object { [string](Get-State $_.Key).datum })) {
        if ($c.Key -eq $behalve) { continue }
        $s = Get-State $c.Key
        if (-not [string]$s.youtube -or [string]$s.instagram) { continue }
        $p = [int]$s.instaPogingen
        if ($p -lt 1 -or $p -ge $script:InstaMaxPogingen) { continue }
        if ([string]$c.Prive -or [string]$c.Uitspraak) { continue }   # iets van je privélijst, of iets dat misschien niet online mag: niet vanzelf
        if ([string]$s.datum -lt $grens) { continue }
        if (-not $c.Mp4 -or -not (Test-Path -LiteralPath $c.Mp4)) { continue }
        return $c
    }
    return $null
}
# De reden van een mislukte post, kort genoeg voor Controle van de wachtrij.
function Get-InstaFoutKort([string]$out) {
    $m = ($out -replace '^FOUT\|', '').Trim()
    if ($m -match 'ProcessingFailed') { $m = $m -replace '\s*uploaden gaf \d+:.*$', '' }   # de rest is technische tekst van Instagram
    if ($m.Length -gt 160) { $m = $m.Substring(0, 160).TrimEnd() + '...' }
    return $m.TrimEnd('.', ' ')
}
# Clips die wel op YouTube staan maar niet op Instagram, en die Kliplab niet meer vanzelf probeert: 3 keer mislukt, of
# binnen 3 dagen niet gelukt. Na 2 weken noemt Kliplab ze niet meer. '' = geen.
function Get-InstaGemistTekst($all, [datetime]$nu = (Get-Date)) {
    $ki = Get-Koppeling $InstaFile
    if (-not $ki -or -not $ki.Auto -or (Get-KanaalProfiel).NietOpenbaar) { return '' }
    $kans = $nu.AddDays(-3).ToString('yyyy-MM-dd HH:mm'); $oud = $nu.AddDays(-14).ToString('yyyy-MM-dd HH:mm')
    $mis = @(foreach ($c in @($all)) {
        $s = Get-State $c.Key; $p = [int]$s.instaPogingen
        if (-not [string]$s.youtube -or [string]$s.instagram -or $p -lt 1 -or [string]$s.datum -lt $oud) { continue }
        if ($p -lt $script:InstaMaxPogingen -and [string]$s.datum -ge $kans) { continue }   # komt nog aan de beurt
        [pscustomobject]@{ Datum = [string]$s.datum; Tekst = ('"{0}" ({1})' -f $c.Title, $(if ([string]$s.instaFout) { [string]$s.instaFout } else { 'de reden staat in het logboek' })) }
    })
    if (-not $mis.Count) { return '' }
    $toon = @($mis | Sort-Object Datum -Descending | Select-Object -First 3 | ForEach-Object { $_.Tekst }) -join ', '
    if ($mis.Count -gt 3) { $toon += (' en nog {0}' -f ($mis.Count - 3)) }
    return ('{0} wel op YouTube maar niet op Instagram, en Kliplab probeert het niet meer: {1}. Kijk op je profiel of hij er echt niet staat en zet hem dan zelf op Instagram (Clips > Posten > Instagram). Een te zware clip stuurt Kliplab nu vanzelf in 720p.' -f $(if ($mis.Count -eq 1) { '1 clip staat' } else { '{0} clips staan' -f $mis.Count }), $toon)
}
function Invoke-InstaHerkansing($ki, [string]$behalve = '') {
    try {
        if (-not $ki -or -not $ki.Auto -or $script:Cfg.AutoGepauzeerd -or -not (Test-InstaGekoppeld) -or (Get-KanaalProfiel).NietOpenbaar) { return }
        Reload-State
        $c = Get-InstaHerkansing @(Get-AllClips) $behalve
        if (-not $c) { return }
        Write-Log ('Instagram: nog een keer proberen (poging {0} van {1}) [{2}] {3}' -f ([int](Get-State $c.Key).instaPogingen + 1), $script:InstaMaxPogingen, $c.Game, $c.Title)
        Send-InstaAuto $c $ki
    } catch { Write-Log ('Instagram opnieuw proberen: ' + $_.Exception.Message) }
}

# ---------------------------------------------------------------- uploaden
# Geeft OK|video-id|zichtbaarheid|kanaal-id|kanaalnaam, FOUT|melding (ligt aan de clip) of STORING|melding (ligt niet aan
# de clip: geen internet, storing bij YouTube, te druk, of de inlog).
# Valt de verbinding weg, dan vraagt Kliplab YouTube eerst hoeveel er al binnen is. Alles binnen: klaar, dus niet nog een
# keer uploaden (anders staat de clip er dubbel op). Een deel binnen: alleen de rest sturen.
# Het adres van een lopende upload staat in $bezig. Valt de pc uit of blijft het internet lang weg, dan kijkt Kliplab de
# volgende keer daar eerst. Complete-Upload haalt het bestand weg als het resultaat is bewaard.
# https://developers.google.com/youtube/v3/guides/using_resumable_upload_protocol
$UploadBasis = 'https://www.googleapis.com'
$UploadWacht = @(5, 15, 30, 60, 120, 180)
function Get-UploadBezig([string]$key) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $h = -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($key)) | Select-Object -First 12 | ForEach-Object { $_.ToString('x2') }) } finally { $sha.Dispose() }
    return (Join-Path (Join-Path $script:AppDir 'uploads') ($h + '.json'))
}
function Clear-UploadBezig([string]$key) { if ($key) { Remove-Item -LiteralPath (Get-UploadBezig $key) -Force -ErrorAction SilentlyContinue } }
function Get-UploadArgs($c, [string]$token, [string]$meta) { return , @($token, [string]$c.Mp4, $meta, $UploadBasis, $UploadWacht, (Get-UploadBezig $c.Key), [string]$script:Cfg.KanaalId) }
# De eerste clip uit de wachtrij waarvan een upload is afgebroken: die gaat voor, want YouTube bewaart zo'n upload maar een week.
function Get-Afgebroken($q) {
    Get-ChildItem -LiteralPath (Join-Path $script:AppDir 'uploads') -Filter *.json -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-7) } | Remove-Item -Force -ErrorAction SilentlyContinue
    return ($q | Where-Object { $f = Get-UploadBezig $_.Key; (Test-Path -LiteralPath $f) -and (Get-Item -LiteralPath $f).LastWriteTime -gt (Get-Date).AddDays(-6) } | Select-Object -First 1)
}
$UploadJob = {
    param($token, $path, $metaJson, [string]$basis = 'https://www.googleapis.com', $wachten = @(5, 15, 30, 60, 120, 180), [string]$bezig = '', [string]$kanaal = '')
    $ProgressPreference = 'SilentlyContinue'
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }
    Add-Type -AssemblyName System.Net.Http
    function Schoon([string]$t) { return ($t -replace '[\r\n|]+', ' ') }
    # 400, 404 en dergelijke: YouTube wil deze video niet. De rest (ook geen antwoord: 0) ligt niet aan de clip.
    function Is-Storing([int]$code) { return ($code -eq 0 -or $code -in 401, 403, 408, 429 -or $code -ge 500) }
    function Diepste($e) { while ($e.InnerException) { $e = $e.InnerException }; return [string]$e.Message }
    # Stuurt de video vanaf byte $van, of (met $van = -1) alleen de vraag hoeveel er al binnen is.
    function Stuur([long]$van) {
        $fs = $null; $req = $null; $resp = $null
        try {
            $req = New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Put, $location)
            [void]$req.Headers.TryAddWithoutValidation('Authorization', 'Bearer ' + $token)
            if ($van -lt 0) {
                $req.Content = New-Object System.Net.Http.StringContent('')
                [void]$req.Content.Headers.TryAddWithoutValidation('Content-Range', "bytes */$size")
            } else {
                $fs = [IO.File]::Open($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
                [void]$fs.Seek($van, [IO.SeekOrigin]::Begin)
                $req.Content = New-Object System.Net.Http.StreamContent($fs)
                $req.Content.Headers.ContentType = [System.Net.Http.Headers.MediaTypeHeaderValue]::Parse('video/mp4')
                if ($van -gt 0) { [void]$req.Content.Headers.TryAddWithoutValidation('Content-Range', "bytes $van-$($size - 1)/$size") }
            }
            $resp = $hc.SendAsync($req).GetAwaiter().GetResult()
            $tekst = [string]$resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
            $tot = [long]0
            foreach ($h in $resp.Headers) { if ($h.Key -eq 'Range' -and (@($h.Value) -join '') -match '-(\d+)$') { $tot = [long]$Matches[1] + 1 } }
            return @{ Code = [int]$resp.StatusCode; Tekst = $tekst; Binnen = $tot }
        } catch { return @{ Code = 0; Tekst = (Diepste $_.Exception); Binnen = [long]0 } }
        finally { if ($resp) { $resp.Dispose() }; if ($req) { $req.Dispose() }; if ($fs) { $fs.Dispose() } }
    }
    function Klaar($a) {
        $video = $a.Tekst | ConvertFrom-Json
        return "OK|$($video.id)|$($video.status.privacyStatus)|$($video.snippet.channelId)|$($video.snippet.channelTitle)"
    }
    $hc = $null
    try {
        $bestand = Get-Item -LiteralPath $path
        $size = [long]$bestand.Length
        $hh = New-Object System.Net.Http.HttpClientHandler; $hh.AllowAutoRedirect = $false   # 308 betekent hier: nog niet alles binnen
        $hc = New-Object System.Net.Http.HttpClient($hh); $hc.Timeout = [TimeSpan]::FromMinutes(25)
        $sha = [Security.Cryptography.SHA256]::Create()
        $merk = '{0}-{1}-{2}' -f $size, $bestand.LastWriteTimeUtc.Ticks, [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($metaJson)))
        $location = ''; $a = $null; $fout = $null; $begin = Get-Date
        # Liep er al een upload van deze clip? Eerst vragen of die toch gelukt is.
        $v = $null
        if ($bezig -and (Test-Path -LiteralPath $bezig)) {
            try {
                $v = [IO.File]::ReadAllText($bezig) | ConvertFrom-Json
                $location = (New-Object Net.NetworkCredential('', (ConvertTo-SecureString ([string]$v.adres)))).Password
                $oud = ((Get-Date).ToUniversalTime().Ticks - [long]$v.tijd) -gt [TimeSpan]::FromDays(6).Ticks
                if ($oud -or ($kanaal -and [string]$v.kanaal -and [string]$v.kanaal -ne $kanaal)) { $v = $null; $location = '' }
            } catch { $v = $null; $location = '' }
        }
        if ($v -and $location) {
            $nu = $size; $size = [long]$v.grootte
            $a = Stuur (-1)
            foreach ($sec in @($wachten)) {
                if ($a.Code -notin 0, 408, 429 -and $a.Code -lt 500) { break }
                Start-Sleep -Seconds $sec; $a = Stuur (-1)
            }
            if ($a.Code -in 200, 201) { return (Klaar $a) }
            if (Is-Storing $a.Code) { return ('STORING|kon niet nakijken of de vorige upload van deze clip gelukt is: ' + (Schoon $(if ($a.Tekst) { $a.Tekst } else { 'YouTube gaf code ' + $a.Code }))) }
            $size = $nu
            # Niet af: verder waar hij was. Is de video of de titel intussen veranderd, of kent YouTube hem niet meer: opnieuw.
            if ($a.Code -eq 308 -and [string]$v.merk -eq $merk) { $fout = $a } else { $location = ''; $a = $null }
        }
        if (-not $location) {
        # Reclame (betaalde productplaatsing) staat in een eigen deel van de video-gegevens.
        $delen = 'snippet,status'; if ($metaJson -match '"paidProductPlacementDetails"') { $delen += ',paidProductPlacementDetails' }
        try {
            $init = Invoke-WebRequest -UseBasicParsing -TimeoutSec 60 -Method Post `
                -Uri ($basis + '/upload/youtube/v3/videos?uploadType=resumable&part=' + $delen) `
                -Headers @{ Authorization = "Bearer $token"; 'X-Upload-Content-Type' = 'video/mp4'; 'X-Upload-Content-Length' = "$size" } `
                -ContentType 'application/json; charset=UTF-8' -Body ([Text.Encoding]::UTF8.GetBytes($metaJson))
        } catch {
            $code = 0; try { $code = [int]$_.Exception.Response.StatusCode } catch { }
            $detail = if ($_.ErrorDetails -and $_.ErrorDetails.Message) { $_.ErrorDetails.Message } else { $_.Exception.Message }
            return ('{0}|{1}' -f $(if (Is-Storing $code) { 'STORING' } else { 'FOUT' }), (Schoon $detail))
        }
        $location = [string](@($init.Headers['Location'])[0])
        if ($bezig) {
            # Lukt bewaren niet, dan gewoon doorgaan met uploaden.
            try {
                $map = Split-Path $bezig -Parent
                if (-not (Test-Path -LiteralPath $map)) { [void](New-Item -ItemType Directory -Path $map -Force) }
                $o = @{ adres = (ConvertTo-SecureString $location -AsPlainText -Force | ConvertFrom-SecureString); grootte = $size; merk = $merk; kanaal = $kanaal; tijd = [string](Get-Date).ToUniversalTime().Ticks }
                [IO.File]::WriteAllText($bezig, ($o | ConvertTo-Json -Compress))
            } catch { }
        }
        $a = Stuur 0; $fout = $a
        }
        foreach ($sec in @($wachten)) {
            # Opnieuw proberen helpt alleen bij een weggevallen verbinding of drukte. En nooit langer dan het uploadslot duurt.
            if ($a.Code -notin 0, 308, 408, 429 -and $a.Code -lt 500) { break }
            if (((Get-Date) - $begin).TotalMinutes -gt 25) { break }
            Start-Sleep -Seconds $sec
            $a = Stuur (-1)                                       # wat is er al binnen?
            if ($a.Code -eq 308 -and $a.Binnen -lt $size) { $a = Stuur ([long]$a.Binnen) } # alleen de rest
            if ($a.Code -notin 200, 201, 308) { $fout = $a }
        }
        if ($a.Code -in 200, 201) {
            return (Klaar $a)
        }
        $detail = Schoon $(if ($fout.Tekst) { $fout.Tekst } else { 'YouTube gaf code ' + $fout.Code })
        if ($a.Code -eq 308 -or (Is-Storing $a.Code)) { return ('STORING|de verbinding viel weg tijdens het uploaden: ' + $detail) }
        # 404 of 410 bij het hervatten: YouTube kent deze upload niet meer. Dat ligt ook niet aan de clip.
        return ('{0}|{1}' -f $(if ($a.Code -in 404, 410) { 'STORING' } else { 'FOUT' }), $detail)
    } catch {
        "FOUT|$(Schoon (Diepste $_.Exception))"
    } finally { if ($hc) { $hc.Dispose() } }
}

# De vaste regel onder elke post (bijvoorbeeld je Twitch-link, of je website en openingstijden). Staat hij er al, dan niet nog een keer.
function Add-TwitchLine([string]$text) {
    $r = ([string]$script:Cfg.TwitchRegel).Trim()
    if (-not $r) { return $text }
    if ($r -match 'twitch\.tv/' -and $text -match 'twitch\.tv/') { return $text }
    if ($text.IndexOf($r, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $text }
    return ($text.TrimEnd() + "`r`n`r`n" + $r)
}
# Tekst voor TikTok: de tekst van de clip. Bij een kanaal voor klanten ook de vaste regel (website, adres).
function Get-TikTokTekst($c) { if ((Get-KanaalProfiel).EigenMerk) { return (Add-TwitchLine ([string]$c.Text)) } else { return [string]$c.Text } }
# Gegevens van de video voor YouTube. De soort kanaal bepaalt de categorie, "gemaakt voor kinderen" en het AI-label;
# een reclamevideo ($clip.Reclame) krijgt de melding voor betaalde productplaatsing.
function New-UploadMeta([string]$title, [string]$text, [string]$privacy, $clip = $null) {
    $text = Add-TwitchLine $text
    $tags = @([regex]::Matches($text, '#(\w+)') | ForEach-Object { $_.Groups[1].Value } | Select-Object -First 15)
    $title = ($title -replace '[<>]', '').Trim()
    if ($title.Length -gt 100) { $title = $title.Substring(0, 100) }
    $p = Get-KanaalProfiel
    $status = [ordered]@{ privacyStatus = $privacy; selfDeclaredMadeForKids = [bool]$p.VoorKinderen }
    if ($p.AiLabel) { $status.containsSyntheticMedia = $true }
    $meta = [ordered]@{
        snippet = [ordered]@{ title = $title; description = ($text -replace '[<>]', ''); categoryId = [string]$p.Categorie; tags = $tags }
        status  = $status
    }
    if ($clip -and $clip.Reclame) { $meta.paidProductPlacementDetails = @{ hasPaidProductPlacement = $true } }
    return ($meta | ConvertTo-Json -Depth 5 -Compress)
}

# Viraal-gegevens bij de post bewaren: dan kunnen de cijfers later laten zien wat werkt.
function Add-ClipGegevens($s, [string]$key) {
    $ci = Get-ClipInfo $key
    if ($ci) { foreach ($n in 'score', 'label', 'soort', 'teaser', 'ondertitels', 'duur', 'hook', 'hooksoort', 'zoom', 'edits', 'stijl', 'opmaak', 'moment', 'gesprek', 'gemaakt', 'kliplab', 'menuWeg', 'opening', 'signalen') { if ($ci.PSObject.Properties.Name -contains $n) { Set-Prop $s $n $ci.$n } } }
}
# Onthouden welke game aan de beurt was, zodat het om en om blijft (zie Get-Queue).
function Set-GameBeurt([string]$game) {
    if (@(Get-Rotatie | Where-Object { $_ -ieq $game }).Count) { $script:Cfg.LaatsteGame = $game; $script:Cfg.SindsExtra = [int]$script:Cfg.SindsExtra + 1 }
    else { $script:Cfg.SindsExtra = 0 }
}
$StoringGrens = 6
# Verwerk het antwoord van een upload. Geeft een tekst terug voor de status.
function Complete-Upload([string]$key, [string]$game, [string]$out, [string]$wantPrivacy = 'public') {
    if ($out -notlike 'OK|*') {
        $msg = 'Upload mislukt: ' + ($out -replace '^(FOUT|STORING)\|', '')
        if ($out -like 'FOUT|*') { Clear-UploadBezig $key }
        if ($msg -match 'quotaExceeded|uploadLimitExceeded') { $msg += ' (YouTube-limiet voor vandaag bereikt; morgen gaat het vanzelf verder.)' }
        elseif ($out -like 'STORING|*') {
            # Geen internet, storing bij YouTube of een probleem met de inlog: niet de schuld van de clip. Anders verdween bij een
            # lange storing de ene goede clip na de andere voorgoed uit de wachtrij. Blijft het bij dezelfde clip misgaan, dan
            # telt het na $StoringGrens keer toch mee, zodat een clip nooit de hele wachtrij blokkeert.
            $weg = $false
            if ($key) {
                Reload-State; $s = Get-State $key; Set-Prop $s 'storingen' ([int]$s.storingen + 1)
                if ([int]$s.storingen -gt $StoringGrens) { $s.fouten = [int]$s.fouten + 1 }
                $weg = ([int]$s.fouten -ge 3); Save-Status
            }
            $msg += $(if ($weg) { ' (Dit lukte bij deze clip te vaak niet. Hij staat nu bij Clips > Overgeslagen.)' } else { ' (Dit ligt niet aan de clip: hij blijft in de wachtrij.)' })
        }
        elseif ($key) {
            # Telt mee: na 3 mislukte pogingen wordt de clip overgeslagen, zodat de rest gewoon doorgaat.
            Reload-State; $s = Get-State $key; $s.fouten = [int]$s.fouten + 1; Save-Status
        }
        Write-Log $msg
        Send-Phone ($Merk + ': upload mislukt') $msg 'high'
        return $msg
    }
    $parts = $out.Split('|')
    Reload-State; Reload-Cfg
    $s = Get-State $key
    # Eerste upload van dit kanaal, maar op een YouTube-kanaal dat al bij een ander kanaal in Kliplab hoort: ook verkeerd.
    $anderKanaal = $(if (-not $script:Cfg.KanaalId -and $parts[3]) { Get-AnderKanaalMetYouTube $parts[3] } else { '' })
    if (($script:Cfg.KanaalId -and $parts[3] -and $parts[3] -ne $script:Cfg.KanaalId) -or $anderKanaal) {
        # Verkeerd kanaal: NIET als gepost tellen, zodat de clip in de wachtrij blijft voor het goede kanaal.
        $s.verkeerd = $parts[1]; Save-Status; Clear-UploadBezig $key
        # Deze inlog hoort bij het verkeerde kanaal: weggooien, zodat de volgende upload er niet ook heen gaat.
        Remove-Item -LiteralPath $TokenFile -ErrorAction SilentlyContinue
        $script:Cfg.AutoGepauzeerd = $true
        $script:Cfg.AutoReden = ('Upload ging naar kanaal "{0}" in plaats van {1} (video https://youtube.com/shorts/{2}). Klik bij Instellingen > Koppelingen op YouTube koppelen en kies het goede kanaal.' -f $parts[4], (Get-KanaalTekst), $parts[1])
        Save-Cfg
        $msg = 'LET OP: ' + $script:Cfg.AutoReden + ' Posten staat op pauze.'
        Write-Log $msg
        Send-Phone ($Merk + ': verkeerd kanaal, op pauze') $msg 'high'
        return $msg
    }
    $s.youtube = $parts[1]; $s.kanaal = $parts[3]; $s.datum = (Get-Date -Format 'yyyy-MM-dd HH:mm')
    Add-ClipGegevens $s $key
    Save-Status; Clear-UploadBezig $key
    # Eerste geslaagde upload: dit kanaal onthouden, zodat een upload naar een ander kanaal later opvalt.
    if (-not $script:Cfg.KanaalId -and $parts[3]) {
        $script:Cfg.KanaalId = $parts[3]
        if (-not $script:Cfg.KanaalNaam -and $parts[4]) { $script:Cfg.KanaalNaam = $parts[4] }
    }
    # Een geteste clip was al aan de beurt toen hij naar Instagram ging.
    if (-not [string]$s.instagram) { Set-GameBeurt $game }
    Save-Cfg
    $msg = 'Op YouTube gezet ({0}) op kanaal "{1}": https://youtube.com/shorts/{2}' -f $parts[2], $parts[4], $parts[1]
    if ($wantPrivacy -ne 'private' -and $parts[2] -eq 'private') {
        $script:Cfg.AutoGepauzeerd = $true
        $script:Cfg.AutoReden = 'YouTube heeft de video op privé gezet. Kijk in YouTube Studio of er een reden bij staat en zet de video zelf op Openbaar. Weer verder posten: klik bij Clips op Automatisch: op pauze en kies Verder posten. Uitleg: https://freddydenhaan.com/clip-poster/handleiding.html#youtube-prive'
        Save-Cfg
        $msg += "`nLET OP: " + $script:Cfg.AutoReden + ' Posten staat op pauze.'
        Send-Phone ($Merk + ': video op prive, op pauze') $msg 'high'
    } else {
        $gameDeel = $(if ($game) { '[' + $game + '] ' } else { '' })   # kanalen zonder games: geen lege []
        Send-Phone ($Merk + ': gepost op YouTube') ('{0}https://youtube.com/shorts/{1}  -  zet hem ook op TikTok (TikTok-ronde).' -f $gameDeel, $parts[1]) 'low'
    }
    Write-Log $msg
    return $msg
}

# ---------------------------------------------------------------- automatisch posten (Windows-taak)
# Is het bestand klaar (niet net neergezet en niet meer in gebruik door bijv. kopiëren)?
# ---------------------------------------------------------------- Twitch (clips uit de opgeslagen uitzending)
# Twitch laat apps geen video's uploaden. Wel kan Kliplab een Twitch-clip maken uit je opgeslagen uitzending
# (Create Clip From VOD, 5 tot 60 seconden). Dat doet hij voor elk moment dat een staande clip werd, met dezelfde
# titel als op YouTube. Opgeslagen uitzendingen blijven meestal 7 dagen staan: daarom gebeurt dit zo snel mogelijk,
# los van de wachtrij. Koppelen gaat altijd via de Kliplab-server (daar staat het Twitch-geheim).
# Elk kanaal heeft een eigen twitch.json ($TwitchFile, zie Set-KanaalPaden).
$TwitchRedirect = 'http://localhost:53682/twitch/'
$TwitchScopes = 'channel:manage:clips'
$TwitchHelix = 'https://api.twitch.tv/helix'
$TwitchClipsUitleg = 'Op Twitch: Instellingen > Stream > Uitzendingen opslaan aan, en bij Clips: clips aan voor iedereen.'

function Test-TwitchGekoppeld { $k = Get-Koppeling $TwitchFile; return [bool]($k -and $k.UserId -and (Get-Geheim $k 'Refresh')) }
# Maakt Kliplab vanzelf Twitch-clips (bij elke beurt van Automatisch posten)?
function Test-TwitchAuto { $k = Get-Koppeling $TwitchFile; return [bool]($k -and $k.Auto -and (Test-TwitchGekoppeld)) }
function Set-TwitchAuto([bool]$aan) {
    $k = Get-Koppeling $TwitchFile
    if (-not $k) { return }
    Set-Prop $k 'Auto' $aan; Save-Koppeling $TwitchFile $k
    Write-Log ('Twitch-clips vanzelf maken: ' + $(if ($aan) { 'aan' } else { 'uit' }))
}
function Get-HttpCode($err) {
    try { if ($err.Exception.Data.Contains('Code')) { return [int]$err.Exception.Data['Code'] } } catch { }
    try { return [int]$err.Exception.Response.StatusCode } catch { return 0 }
}
function Save-TwitchToken($k, $tok) {
    Set-Prop $k 'Access' (Protect-Text ([string]$tok.access_token))
    $sec = 3600; if ($tok.expires_in) { $sec = [int]$tok.expires_in }
    Set-Prop $k 'AccessTot' ((Get-Date).ToUniversalTime().AddSeconds($sec).ToString('o'))
    if ($tok.refresh_token) { Set-Prop $k 'Refresh' (Protect-Text ([string]$tok.refresh_token)) }
    Save-Koppeling $TwitchFile $k
}
function Format-TwitchQuery($q) {
    if (-not $q -or -not $q.Count) { return '' }
    $inv = [Globalization.CultureInfo]::InvariantCulture
    return ('?' + (($q.GetEnumerator() | ForEach-Object {
        $v = $_.Value
        $t = $(if ($v -is [double] -or $v -is [single] -or $v -is [decimal]) { ([double]$v).ToString('0.0', $inv) } else { [string]$v })
        $_.Key + '=' + [Uri]::EscapeDataString($t)
    }) -join '&'))
}
function Connect-Twitch {
    if (-not $script:HasGui) { throw 'Twitch koppelen kan alleen vanuit het venster.' }
    $cfg = Get-CentraleConfig
    if (-not ($cfg -and [string]$cfg.twitch_client_id)) { throw 'Twitch koppelen kan nu niet: de Kliplab-server is niet bereikbaar, of Twitch is daar nog niet ingesteld.' }
    $clientId = [string]$cfg.twitch_client_id
    $state = New-RandomString 16
    $q = [ordered]@{ client_id = $clientId; redirect_uri = $TwitchRedirect; response_type = 'code'; scope = $TwitchScopes; state = $state; force_verify = 'true' }
    $koppel = New-KoppelListener $true
    Start-Process ('https://id.twitch.tv/oauth2/authorize' + (Format-TwitchQuery $q))
    $query = Receive-OAuthCode 'Twitch' $koppel
    if ($query['error']) { throw ('Twitch gaf geen toestemming: ' + $query['error'] + ' ' + $query['error_description']) }
    if ($query['state'] -ne $state) { throw 'Onverwacht antwoord van Twitch (state klopt niet).' }
    try { $tok = Invoke-KliplabServer '/twitch/token' @{ code = $query['code']; redirect_uri = $TwitchRedirect } }
    catch { throw ('Twitch-inlog mislukt: ' + (Get-ApiFout $_)) }
    if (-not $tok.access_token) { throw ('Twitch-inlog mislukt: ' + [string]$tok.message) }
    if ((@($tok.scope) -join ' ') -notmatch 'channel:manage:clips') { throw 'Je hebt bij Twitch geen toestemming gegeven om clips te maken. Koppel opnieuw en klik op Toestaan.' }
    try { $u = Invoke-RestMethod -TimeoutSec 30 -Uri ($TwitchHelix + '/users') -Headers @{ Authorization = ('Bearer ' + [string]$tok.access_token); 'Client-Id' = $clientId } }
    catch { throw ('Je Twitch-account ophalen lukte niet: ' + (Get-ApiFout $_)) }
    $user = @($u.data) | Select-Object -First 1
    if (-not $user -or -not [string]$user.id) { throw 'Twitch gaf geen account terug. Probeer het opnieuw.' }
    $oud = Get-Koppeling $TwitchFile
    $auto = $true; if ($oud -and ($oud.PSObject.Properties.Name -contains 'Auto')) { $auto = [bool]$oud.Auto }
    $k = [pscustomobject]@{ ClientId = $clientId; UserId = [string]$user.id; Login = [string]$user.login; Naam = [string]$user.display_name; Auto = $auto }
    Save-TwitchToken $k $tok
    Write-Log ('Twitch gekoppeld: ' + $k.Naam)
    return $k
}
function Get-TwitchToken([switch]$Vers) {
    $k = Get-Koppeling $TwitchFile
    if (-not $k) { throw 'Twitch is nog niet gekoppeld (Instellingen > Koppelingen > Twitch-clips).' }
    $tot = [datetime]::MinValue
    if ($k.AccessTot) { [void][datetime]::TryParse([string]$k.AccessTot, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$tot) }
    $acc = Get-Geheim $k 'Access'
    if (-not $Vers -and $acc -and $tot.ToUniversalTime() -gt (Get-Date).ToUniversalTime().AddMinutes(5)) { return $acc }
    $refresh = Get-Geheim $k 'Refresh'
    if (-not $refresh) { throw 'Twitch moet opnieuw gekoppeld worden (Instellingen > Koppelingen > Twitch-clips).' }
    try { $tok = Invoke-KliplabServer '/twitch/refresh' @{ refresh_token = $refresh } }
    catch {
        $code = Get-HttpCode $_
        if ($code -eq 400 -or $code -eq 401) { Set-Prop $k 'Refresh' ''; Save-Koppeling $TwitchFile $k; throw 'Twitch moet opnieuw gekoppeld worden (Instellingen > Koppelingen > Twitch-clips).' }
        throw ('Geen verbinding met Twitch: ' + (Get-ApiFout $_))
    }
    if (-not $tok.access_token) { throw ('Geen verbinding met Twitch: ' + [string]$tok.message) }
    Save-TwitchToken $k $tok
    return [string]$tok.access_token
}
# Een aanroep naar Twitch (Helix). Bij 401 een keer met een vers token. Fouten: 'Twitch: ...', met de HTTP-code erbij.
function Invoke-TwitchApi([string]$methode, [string]$pad, $query) {
    $k = Get-Koppeling $TwitchFile
    for ($poging = 0; $poging -lt 2; $poging++) {
        $tok = Get-TwitchToken -Vers:($poging -gt 0)
        try { return (Invoke-RestMethod -TimeoutSec 30 -Method $methode -Uri ($TwitchHelix + $pad + (Format-TwitchQuery $query)) -Headers @{ Authorization = ('Bearer ' + $tok); 'Client-Id' = [string]$k.ClientId }) }
        catch {
            $code = Get-HttpCode $_
            if ($code -eq 401 -and $poging -eq 0) { continue }
            $e = New-Object Exception ('Twitch: ' + (Get-ApiFout $_)); $e.Data['Code'] = $code
            throw $e
        }
    }
}
# Map met de kniplijsten van de clip-hulp (Werkbestanden\Knippen): waar elke AI-clip in de opname begint.
function Get-KnipMap {
    if ($env:CLIPPOSTER_TESTROOT) { return (Join-Path (Join-Path $VideosDir 'Hele streams') 'Knippen') }
    $d = Get-KliplabMap 'DataMap'
    if (-not $d) { $d = $(if (Test-Path -LiteralPath (Join-Path $VideosDir 'Hele streams')) { Join-Path $VideosDir 'Hele streams' } else { Join-Path (Join-Path $VideosDir 'Kliplab') 'Werkbestanden' }) }
    return (Join-Path $d 'Knippen')
}
# Wanneer gebeurde het moment van deze clip (UTC)? @{ Van; Tot } of $null.
# Nieuwe clips: uit info.json (maak-staand bewaart het stuk dat in de staande clip zit). Oudere clips: uit de naam
# en de kniplijst (AI-clip: het moment met 3 seconden reactie erna; F9-clip: de laatste 30 seconden voor het opslaan).
function Get-TwitchMoment($c) {
    $info = Get-ClipInfo $c.Key
    if ($info -and ($info.PSObject.Properties.Name -contains 'twitch') -and $info.twitch -and [string]$info.twitch.van) {
        $a = Twitch-IsoTijd $info.twitch.van; $b = Twitch-IsoTijd $info.twitch.tot
        if ($a -and $b -and $b -gt $a) { return @{ Van = $a; Tot = $b } }
    }
    $t = Twitch-TijdUitNaam $c.Key
    if (-not $t) { return $null }
    if ($c.Key -match '^(\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}) m(\d+)$') {
        $stream = $Matches[1]; $nr = [int]$Matches[2]; $knip = $null
        $inv = [Globalization.CultureInfo]::InvariantCulture
        foreach ($f in @(($stream + '.gedaan.txt'), ($stream + '.txt'))) {
            $p = Join-Path (Get-KnipMap) $f
            if (-not (Test-Path -LiteralPath $p)) { continue }
            foreach ($r in [IO.File]::ReadAllLines($p)) {
                $d = $r.Split(';')
                if ($r.StartsWith('#') -or $d.Count -lt 6 -or $d[2] -notmatch (' moment 0*' + $nr + '\.mp4$')) { continue }
                $knip = @{ Start = [double]::Parse($d[0], $inv); Duur = [double]::Parse($d[1], $inv); Van = [double]::Parse($d[4], $inv); Tot = [double]::Parse($d[5], $inv) }
                break
            }
            if ($knip) { break }
        }
        if (-not $knip) { return $null }
        $e = [Math]::Min($knip.Duur, $knip.Tot + 3.0)
        $s = [Math]::Max(0.0, [Math]::Min($knip.Van - 2.0, $e - 20.0))
        $w = Twitch-Venster ($t.AddSeconds($knip.Start)) $s $e ([double]::NaN) $knip.Duur
    } else { $w = Twitch-Venster ($t.AddSeconds(-30)) 0 30 }
    return @{ Van = (Twitch-IsoTijd $w.van); Tot = (Twitch-IsoTijd $w.tot) }
}
function Set-TwitchStand([string]$key, [string]$stand, [switch]$Fout) {
    Reload-State
    $s = Get-State $key
    if ($Fout) { $s.twitchFouten = [int]$s.twitchFouten + 1 } else { $s.twitch = $stand }
    Save-Status
}
# Maakt Twitch-clips van de momenten die nog geen Twitch-clip hebben (hooguit $max per keer). Geeft het aantal.
# Een moment krijgt een vaste stand: het clip-ID, 'verlopen' (uitzending al weg), 'niet gestreamd' of 'tijd onbekend'.
# Staat het moment nog niet op Twitch (stream bezig of net klaar), dan de volgende keer opnieuw.
function Invoke-TwitchClips([int]$max = 10) {
    if (-not (Test-TwitchGekoppeld)) { return 0 }
    # Maar een tegelijk (venster en automatische taak), anders kan hetzelfde moment twee Twitch-clips krijgen.
    $slot = Join-Path $AppDir 'twitch.lock'
    if ((Test-Path -LiteralPath $slot) -and ((Get-Date) - (Get-Item -LiteralPath $slot).LastWriteTime).TotalMinutes -lt 30) { Write-Log 'Twitch-clips: er is al een ronde bezig.'; return 0 }
    try { [IO.File]::WriteAllText($slot, [string]$PID) } catch { }
    try { return (Invoke-TwitchClipsRonde $max) } finally { Remove-Item -LiteralPath $slot -Force -ErrorAction SilentlyContinue }
}
$script:TwitchWacht = 20   # seconden wachten als Twitch zegt dat het te snel gaat
function Invoke-TwitchClipsRonde([int]$max) {
    $k = Get-Koppeling $TwitchFile
    try { $vids = @((Invoke-TwitchApi 'Get' '/videos' ([ordered]@{ user_id = [string]$k.UserId; type = 'archive'; first = 100 })).data) }
    catch { Write-Log ('Twitch: opgeslagen uitzendingen ophalen lukte niet: ' + $_.Exception.Message); return 0 }
    # Oudste eerst: die uitzending verdwijnt het eerst. (Get-AllClips geeft elk moment maar een keer.)
    # Een Twitch-clip is meteen openbaar: afgekeurd, zwak of eerst zelf nakijken slaat Kliplab dus over. Keur je hem later
    # toch goed, dan komt de Twitch-clip alsnog (als de uitzending er nog staat).
    $kand = @(Get-AllClips | Where-Object { $_.Key -match '^\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}( m\d+)?$' -and -not $_.Zwak -and -not $_.Prive -and -not $_.Uitspraak -and -not $_.Afgekeurd } | Sort-Object Key)
    $gemaakt = 0
    foreach ($c in $kand) {
        if ($gemaakt -ge $max) { break }
        Reload-State
        $st = Get-State $c.Key
        if ([string]$st.twitch -or [int]$st.twitchFouten -ge 3) { continue }
        $m = $null; try { $m = Get-TwitchMoment $c } catch { }
        if (-not $m) { Set-TwitchStand $c.Key 'tijd onbekend'; continue }
        $r = Twitch-KiesVod $vids $m.Van $m.Tot
        if ($r.Uitkomst -eq 'later') { continue }
        if ($r.Uitkomst -eq 'verlopen') { Set-TwitchStand $c.Key 'verlopen'; Write-Log ('Twitch: de uitzending van ' + $c.Key + ' staat niet meer op Twitch; geen Twitch-clip.'); continue }
        if ($r.Uitkomst -eq 'geen') { Set-TwitchStand $c.Key 'niet gestreamd'; continue }
        $titel = Twitch-Titel $c.Title
        if ($Proef) { Write-Log ('PROEF: zou Twitch-clip maken: {0} (uitzending {1}, tot {2} s, {3} s lang)' -f $titel, $r.VodId, $r.Offset, $r.Duur); $gemaakt++; continue }
        $q = [ordered]@{ editor_id = [string]$k.UserId; broadcaster_id = [string]$k.UserId; vod_id = $r.VodId; vod_offset = [int]$r.Offset; duration = [double]$r.Duur; title = $titel }
        $res = $null; $gewacht = $false
        for ($poging = 0; $poging -lt 2 -and -not $res; $poging++) {
            try { $res = Invoke-TwitchApi 'Post' '/videos/clips' $q }
            catch {
                $code = Get-HttpCode $_; $f = $_.Exception.Message
                if ($code -eq 400 -and $f -match 'AutoMod' -and $poging -eq 0) { $q.title = 'Moment uit de stream'; continue }   # titel afgekeurd: neutrale titel
                if ($code -eq 403) {
                    Write-Log ('Twitch-clips maken mag nu niet op dit kanaal (' + $f + '). ' + $TwitchClipsUitleg)
                    $vandaag = Get-Date -Format 'yyyy-MM-dd'
                    if ([string]$k.Gemeld -ne $vandaag) { Send-Phone ($Merk + ': Twitch-clips lukken niet') ('Twitch staat geen clips toe. ' + $TwitchClipsUitleg); Set-Prop $k 'Gemeld' $vandaag; Save-Koppeling $TwitchFile $k }
                    return $gemaakt
                }
                # Te snel achter elkaar: dat is geen fout van deze clip (na 3 fouten probeert Kliplab hem nooit meer).
                if ($code -eq 429 -or $f -match 'rate limit') {
                    if (-not $gewacht) { $gewacht = $true; Start-Sleep -Seconds $script:TwitchWacht; $poging--; continue }
                    Write-Log 'Twitch laat nu even geen nieuwe clips toe. De rest volgt bij de volgende posttijd.'
                    return $gemaakt
                }
                Set-TwitchStand $c.Key '' -Fout
                Write-Log ('Twitch-clip maken mislukt voor ' + $c.Key + ': ' + $f)
                break
            }
        }
        if (-not $res) { continue }
        $id = [string](@($res.data) | Select-Object -First 1).id
        if (-not $id) { Set-TwitchStand $c.Key '' -Fout; Write-Log ('Twitch gaf geen clip terug voor ' + $c.Key + '.'); continue }
        Set-TwitchStand $c.Key $id
        Write-Log ('Twitch-clip gemaakt: ' + [string]$q.title + ' (https://clips.twitch.tv/' + $id + ')')
        $gemaakt++
    }
    return $gemaakt
}

function Test-FileReady([string]$path) {
    try {
        $fi = Get-Item -LiteralPath $path
        if ($fi.CreationTime -gt (Get-Date).AddMinutes(-3) -or $fi.LastWriteTime -gt (Get-Date).AddMinutes(-3)) { return $false }
        $fs = [IO.File]::Open($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None); $fs.Close()
        return $true
    } catch { return $false }
}

# Clips die niet gepost worden omdat de game niet bekend is (de clip-hulp vult die per stream aan als hij hem weet).
function Get-GeenGameTekst($all) {
    $n = @($all | Where-Object { -not $_.Gepost -and ([string]$_.Probleem) -like 'game onbekend*' }).Count
    if (-not $n) { return '' }
    return (' {0} clips wachten op een game: kies die bij Clips > Overgeslagen > kies een clip > Aanpassen > Game kiezen. Een nieuwe game voeg je daar ook toe.' -f $n)
}
# Bijna geen clips meer? Een keer per dag een melding op de telefoon, voordat de wachtrij echt leeg is.
function Send-VoorraadLaag($all, $q) {
    $perDag = [math]::Max(1, @($script:Cfg.Tijden).Count)
    $n = @($q).Count
    if (-not $n -or $n -gt 2 * $perDag) { return }
    $vandaag = Get-Date -Format 'yyyy-MM-dd'
    if ([string]$script:Cfg.LaagGemeld -eq $vandaag) { return }
    $dagen = [math]::Floor($n / $perDag)
    $m = $(if ($dagen -ge 1) { 'Nog {0} clips klaar, genoeg voor ongeveer {1} dag(en).' -f $n, $dagen } else { 'Nog {0} clip(s) klaar, minder dan een dag.' -f $n })
    $m += ' Na een nieuwe stream maakt Kliplab er vanzelf nieuwe bij (laat de clip-hulp aan staan).'
    $m += (Get-GeenGameTekst $all)
    Write-Log ('Voorraad bijna op: ' + $m)
    Send-Phone ($Merk + ': bijna geen clips meer') $m
    Set-Prop $script:Cfg 'LaagGemeld' $vandaag; Save-Cfg
}

# Een clip uit $q op YouTube zetten, en (als dat aan staat) ook op Instagram. $half = een afgebroken upload: die gaat voor.
# Geeft de sleutel van de clip, of '' als er niets geprobeerd is.
function Send-YouTubeAuto($q, $half) {
    $c = $(if ($half) { $half } elseif ($q[0].Test) { $q[0] } else { Select-Volgende $q (Get-Date) })
    if ($half) { Write-Log 'Deze upload is eerder afgebroken: Kliplab kijkt eerst of hij toch gelukt is.' }
    $gekozen = (-not $half -and $c.Key -ne $q[0].Key)
    if ($gekozen) { Write-Log ('Beste posttijd: de clip met de hoogste viraal-score ({0}) gaat nu.' -f $c.Score) }
    if (-not (Test-FileReady $c.Mp4)) { Write-Log ('Clip wordt nog gekopieerd of is in gebruik, deze beurt overgeslagen: ' + (Split-Path $c.Mp4 -Leaf)); return '' }
    try { $token = Get-AccessToken } catch { Write-Log ('Inloggen mislukt: ' + $_.Exception.Message); Send-Phone ($Merk + ': inloggen mislukt') ('Automatisch posten lukt niet: ' + $_.Exception.Message) 'high'; return '' }
    $priv = [string]$script:Cfg.Privacy
    $meta = New-UploadMeta $c.Title $c.Text $priv $c
    Write-Log ('Uploaden: [{0}] {1}' -f $c.Game, $c.Title)
    $ua = Get-UploadArgs $c $token $meta
    $out = [string](& $UploadJob @ua | Select-Object -Last 1)
    [void](Complete-Upload $c.Key $c.Game $out $priv)
    # Onthouden dat deze clip als beste is voorgetrokken: bij het vergelijken van posttijden telt hij niet mee
    # (anders lijkt de beste posttijd vanzelf steeds beter, alleen omdat daar de beste clips gaan).
    if ($gekozen -and $out -like 'OK|*') { Reload-State; Set-Prop (Get-State $c.Key) 'gekozen' $true; Save-Status }
    # Ook naar Instagram (als dat aan staat en YouTube gelukt is). Niet bij een kanaal voor alleen familie en
    # vrienden: een Instagram-account dat via Kliplab post is zakelijk of creator, en dus altijd openbaar.
    $ki = Get-Koppeling $InstaFile
    if ($out -like 'OK|*' -and $ki -and $ki.Auto -and (Get-KanaalProfiel).NietOpenbaar) { Write-Log 'Instagram overgeslagen: dit kanaal is alleen voor familie en vrienden, en Instagram via Kliplab is altijd openbaar.' }
    elseif ($out -like 'OK|*' -and -not $script:Cfg.AutoGepauzeerd -and $ki -and $ki.Auto -and (Test-InstaGekoppeld) -and -not [string](Get-State $c.Key).instagram -and [int](Get-State $c.Key).instaPogingen -lt $script:InstaMaxPogingen) {
        Write-Log ('Instagram: uploaden [{0}] {1}' -f $c.Game, $c.Title)
        Send-InstaAuto $c $ki
    }
    return [string]$c.Key
}

function Invoke-AutoPost {
    Reload-Cfg
    # Twitch-clips eerst, ook als posten op pauze staat of de wachtrij leeg is: opgeslagen uitzendingen zijn
    # maar een paar dagen te gebruiken.
    if (Test-TwitchAuto) {
        try { $nt = Invoke-TwitchClips 10; if ($nt) { Write-Log ('{0} Twitch-clip(s) gemaakt.' -f $nt) } } catch { Write-Log ('Twitch-clips: ' + $_.Exception.Message) }
    }
    if ($script:Cfg.AutoGepauzeerd) { Write-Log ('Automatisch posten staat op pauze: ' + $script:Cfg.AutoReden); return }
    # Bijna geen clips van de muziek-game meer klaar? Dan eerst twee clips van muziek voorzien.
    try {
        $mg = [string]$script:Cfg.MuziekGame
        $wacht = @(Get-AllClips | Where-Object { $_.MuziekNodig -and -not $_.Gepost -and -not $_.Probleem }).Count
        $klaarMg = @(Get-Queue (Get-AllClips) | Where-Object { (-not $mg) -or $_.Game -eq $mg }).Count
        if ($wacht -and $klaarMg -lt [int]$script:Cfg.MinGtaKlaar -and -not $Proef -and (Find-Ffmpeg)) {
            $n = Invoke-MusicBatch 2
            if ($n) { Write-Log ('{0} clips van muziek voorzien.' -f $n) }
        }
    } catch { Write-Log ('Muziek toevoegen mislukt: ' + $_.Exception.Message) }
    # Clips die je intussen in de TikTok-app hebt afgemaakt vanzelf afvinken.
    if (-not $Proef) { try { [void](Update-TikTokInbox) } catch { Write-Log ('TikTok-inbox nakijken: ' + $_.Exception.Message) } }
    if (-not $Proef -and (Test-EerstTesten)) { try { Update-TestUitslagen } catch { Write-Log ('Test op Instagram: ' + $_.Exception.Message) } }
    $all = Get-AllClips
    $q = @(Get-Queue $all)
    if ($script:Cfg.AutoGepauzeerd) { Write-Log ('Automatisch posten staat op pauze: ' + $script:Cfg.AutoReden); return }
    if (-not $q.Count) {
        $zw = @($all | Where-Object { $_.Zwak -and -not $_.Test -and -not $_.Gepost -and -not $_.Probleem }).Count
        $extraZwak = ''; if ($zw) { $extraZwak = (' ({0} zwakke clips overgeslagen: die kun je met de hand posten.)' -f $zw) }
        $lt = @($all | Where-Object { $_.Test -eq 'loopt' }).Count
        if ($lt) { $extraZwak += (' {0} clip(s) worden nu getest op Instagram.' -f $lt) }
        $extraZwak += (Get-GeenGameTekst $all) + (Get-NakijkTekst $all)
        # Er staan wel clips, maar ze wachten op goedkeuring: zeg dat eerst, en niet "zet nieuwe clips klaar".
        $wachtTel = Get-KeurWacht $all
        $wachtNk = @(Get-NakijkClips $all).Count
        $kop = $(if ($wachtTel -or $wachtNk) { 'er wordt niets gepost' } else { 'wachtrij leeg' })
        $leeg = $(if ($wachtTel) { 'Er wordt niets gepost. ' + (Get-KeurWachtTekst $wachtTel) } elseif ($wachtNk) { 'Er wordt niets gepost.' } else { 'Er staan geen clips meer klaar om te posten. Zet nieuwe clips klaar.' }) + $extraZwak
        Write-Log $leeg
        $vandaag = Get-Date -Format 'yyyy-MM-dd'
        if ([string]$script:Cfg.LeegGemeld -ne $vandaag -and (Get-StilGemeld) -ne $vandaag) { Send-Phone ($Merk + ': ' + $kop) $leeg 'high'; Set-Prop $script:Cfg 'LeegGemeld' $vandaag; Save-Cfg }
        # Ook zonder nieuwe clip: een eerder mislukte Instagram-post nog een keer proberen.
        if (-not $Proef -and (Enter-UploadLock)) { try { Invoke-InstaHerkansing (Get-Koppeling $InstaFile) '' } finally { Exit-UploadLock } }
        return
    }
    if (-not $Proef) { Send-VoorraadLaag $all $q }
    # Eerst testen: deze beurt gaat er een nieuwe clip naar Instagram, en naar YouTube alleen een clip die de test doorstond.
    $testen = ((Test-EerstTesten) -and (Get-TestGrens (Get-TestMetingen)) -gt 0 -and (Get-InstaToken))
    if ($Proef -and $testen) {
        $tn = @($q | Where-Object { -not $_.Test }); $tw = @($q | Where-Object { $_.Test })
        if ($tn.Count) { $c = Select-Volgende $tn (Get-Date); Write-Log ('PROEF: zou nu testen op Instagram: [{0}] {1}' -f $c.Game, $c.Title) }
        if ($tw.Count) { Write-Log ('PROEF: zou nu op YouTube zetten (test geslaagd): [{0}] {1}' -f $tw[0].Game, $tw[0].Title) }
        return
    }
    $c = Select-Volgende $q (Get-Date)
    if ($Proef) { Write-Log ('PROEF: zou nu posten: [{0}] {1}  ({2}{3})' -f $c.Game, $c.Title, (Split-Path $c.Mp4 -Leaf), $(if ($c.Score -ge 0) { ', viraal-score ' + $c.Score } else { '' })); return }
    if (-not (Enter-UploadLock)) { Write-Log 'Er loopt al een upload (venster of taak). Deze beurt wordt overgeslagen.'; return }
    try {
        # Vlak voor de upload nog een keer kijken of de clip intussen al gepost is.
        $all = Get-AllClips; $q = @(Get-Queue $all)
        if (-not $q.Count) { Write-Log 'Geen clips meer in de wachtrij.'; return }
        $half = Get-Afgebroken $q
        $ki = Get-Koppeling $InstaFile; $gedaan = ''
        if ($testen -and -not $half) {
            Invoke-TestBeurt @($q | Where-Object { -not $_.Test }) $ki
            $q = @($q | Where-Object { $_.Test })
        }
        if ($q.Count) { $gedaan = [string](Send-YouTubeAuto $q $half | Select-Object -Last 1) }
        # Een eerder mislukte Instagram-post (van de afgelopen 3 dagen) nog een keer proberen.
        Invoke-InstaHerkansing $ki $gedaan
    } finally { Exit-UploadLock }
    Update-CijfersWekelijks
    try { Update-CijfersDagelijks } catch { Write-Log ('Weergaven bijwerken lukte niet: ' + $_.Exception.Message) }
    # Oudere geposte clips (van voor de kluis) stukje bij beetje in de kluis zetten.
    if (Get-Command Kluis-MapOpbergen -ErrorAction SilentlyContinue) { try { $nk = Kluis-MapOpbergen $GepostDir 10; if ($nk) { Write-Log ('Kluis: {0} geposte clips versleuteld.' -f $nk) } } catch { Write-Log ('Kluis: ' + $_.Exception.Message) } }
}

# Een keer per week de cijfers ophalen, zodat de beste posttijd vanzelf meegaat met wat werkt.
function Update-CijfersWekelijks {
    try {
        Reload-Cfg
        $laatst = [string]$script:Cfg.CijfersDatum
        if ($laatst -and $laatst -ge (Get-Date).AddDays(-7).ToString('yyyy-MM-dd')) { return }
        $rows = @(Get-YouTubeStats)
        Update-KijkLijnen $rows
        $bt = Update-BesteTijd $rows
        $pub = Get-Publiek
        $gel = Update-Geleerd $rows $pub
        $geleerd = @(Format-Geleerd $gel)
        $tr = Update-Trends $rows
        if ($tr) { Write-Log ('Populaire Shorts bekeken van: ' + (@($tr.Keys) -join ', ') + '.') }
        Reload-Cfg; Set-Prop $script:Cfg 'CijfersDatum' (Get-Date -Format 'yyyy-MM-dd'); Save-Cfg
        if ($bt) { Write-Log ('Cijfers bekeken: de beste clips gaan voortaan om ' + $bt + '.') }
        foreach ($r in $geleerd) { Write-Log ('Geleerd: ' + $r) }
        # Weekrapport op de telefoon (alleen als meldingen aan staan).
        $bleef = Get-BleefProcent $rows
        $kort = @()
        if ($bleef -ge 0) { $kort += ('{0} clips, {1}% bleef kijken.' -f @($rows).Count, $bleef) }
        $ic = Get-InstaConclusie $rows; if ($ic) { $kort += ('Instagram: ' + ($ic.conclusie -join ' ')); Write-Log ('Conclusie Instagram: ' + ($ic.conclusie -join ' ')) }
        $bv = Get-BewerkingVergelijking $rows; if ($bv) { $kort += ('Bewerking: ' + ($bv.conclusie -join ' ')); Write-Log ('Oude tegen nieuwe bewerking: ' + ($bv.conclusie -join ' ')) }
        if ($bt) { $kort += ('Beste posttijd: ' + $bt + '.') }
        $gedrag = @(@($gel.kijkgedrag.regels) | Where-Object { $_ }); foreach ($r in $gedrag) { Write-Log ('Kijkgedrag: ' + $r) }
        $kort += $gedrag
        $kort += @(@($gel.publiek.regels) | Where-Object { $_ } | ForEach-Object { 'Kijkers op ' + $_ })
        $kort += $geleerd
        if ((Get-KanaalProfiel).Doel -eq 'geld') {
            try {
                $ypp = Get-YppVoortgang (Get-AccessToken)
                if ($ypp.Abonnees -ge 0 -and $ypp.Uren -ge 0) { $kort += ('Partnerprogramma: {0} van {1} abonnees, {2} van {3} kijkuren, {4} van {5} Shorts-weergaven (schatting).' -f $ypp.Abonnees, $ypp.Drempel.Abonnees, $ypp.Uren, $ypp.Drempel.Uren, (Format-Aantal $ypp.Shorts), (Format-Aantal $ypp.Drempel.Shorts)) }
            } catch { }
        }
        if (@($rows).Count) { Send-Phone ($Merk + ': weekrapport') ($kort -join "`n") 'low' }
    } catch { Write-Log ('Cijfers bekijken lukte niet: ' + $_.Exception.Message) }
}

# Naar welke socials gaat automatisch posten? (Voor knoppen en meldingen.)
function Get-AutoPlatforms { if (Test-EerstTesten) { return 'eerst testen op Instagram, de beste ook op YouTube' } elseif (Test-InstaAuto) { return 'YouTube en Instagram' } else { return 'alleen YouTube' } }

function Get-AutoTask {
    if (-not $env:CLIPPOSTER_TESTROOT -and -not $script:KanaalSlug) { [void](Zet-TaakOm) }   # oude naam 'Clip-poster automatisch' een keer omzetten
    try { return (Get-ScheduledTask -TaskName $TaskName -ErrorAction Stop) } catch { return $null }
}

# Wat de Windows-taak start: ClipPoster.ps1 -Auto, en voor een extra kanaal ook -Kanaal <naam>.
function Get-TaakArgumenten([string]$scriptPath, [string]$slug = $script:KanaalSlug) {
    $a = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Auto' -f $scriptPath
    if ($slug) { $a += ' -Kanaal "' + $slug + '"' }
    return $a
}

function Set-AutoTask([bool]$on, [switch]$HoudPauze) {
    if (-not $on) {
        if (Get-AutoTask) { Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false }
        Write-Log 'Automatisch posten uitgezet.'
        return
    }
    $scriptPath = $PSCommandPath
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument (Get-TaakArgumenten $scriptPath)
    $triggers = @()
    foreach ($t in @($script:Cfg.Tijden)) {
        $at = [datetime]::ParseExact(([string]$t).Trim(), [string[]]@('HH:mm', 'H:mm'), [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None)
        $triggers += New-ScheduledTaskTrigger -Daily -At $at
    }
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 1) -MultipleInstances IgnoreNew
    $principal = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
    $omschrijving = $Merk + ': zet op vaste tijden de volgende clip op YouTube.'
    if ($script:KanaalSlug) { $omschrijving = $Merk + ': zet op vaste tijden de volgende clip van het kanaal ' + (Get-KanaalTekst) + ' op YouTube.' }
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $triggers -Settings $settings -Principal $principal -Description $omschrijving -Force | Out-Null
    if (-not $HoudPauze) { $script:Cfg.AutoGepauzeerd = $false; $script:Cfg.AutoReden = '' }
    Save-Cfg
    Write-Log ('Automatisch posten ingesteld: ' + (@($script:Cfg.Tijden) -join ', '))
}

# Video en tekst naar de map Gepost (alleen als hij op YouTube én TikTok staat).
function Move-ToGepost($c) {
    if (-not (Test-Path -LiteralPath $GepostDir)) { New-Item -ItemType Directory -Path $GepostDir -Force | Out-Null }
    $paths = @($c.Mp4, $c.Txt)
    # Bij een clip uit Vandaag posten staat de staande versie (zonder muziek) van hetzelfde moment
    # vaak nog in de clipsmap. Die gaat mee, zodat hij niet blijft slingeren.
    if ($c.Key -match '^(\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2})(?: m(\d+))?$') {
        $eind = $Matches[1]; if ($Matches[2]) { $eind += (' moment {0}' -f $Matches[2]) }
        foreach ($vv in @('Kliplab ', 'Replay ')) {
            $base = $vv + $eind
            $paths += (Join-Path $SocialsDir ($base + ' - staand.mp4'))
            $paths += (Join-Path $SocialsDir ($base + ' - tekst.txt'))
            $paths += (Join-Path $SocialsDir ($base + ' - info.json'))
        }
    }
    foreach ($p in ($paths | Select-Object -Unique)) {
        if ($p -and (Test-Path -LiteralPath $p)) {
            $dest = Join-Path $GepostDir (Split-Path $p -Leaf)
            if (Test-Path -LiteralPath $dest) {
                $dest = Join-Path $GepostDir ('{0} ({1}){2}' -f [IO.Path]::GetFileNameWithoutExtension($p), (Get-Date -Format 'yyyyMMdd-HHmmss'), [IO.Path]::GetExtension($p))
            }
            Move-Item -LiteralPath $p -Destination $dest
            # De video zelf gaat versleuteld de kluis in. Lukt dat niet, dan blijft hij gewoon in Gepost staan.
            if ($dest -like '*.mp4' -and (Get-Command Kluis-Opbergen -ErrorAction SilentlyContinue)) { try { [void](Kluis-Opbergen $dest) } catch { Write-Log ('Kluis: versleutelen mislukt voor ' + (Split-Path $dest -Leaf) + ': ' + $_.Exception.Message) } }
        }
    }
}


# ---------------------------------------------------------------- muziek onder clips (ffmpeg)
function Find-Ffmpeg {
    foreach ($n in 'ffmpeg.exe', 'ffmpeg') { $cmd = Get-Command $n -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1; if ($cmd) { return $cmd.Source } }
    $roots = @()
    if ($env:LOCALAPPDATA) { $roots += (Join-Path $env:LOCALAPPDATA 'Kliplab\ffmpeg'); $roots += (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'); $roots += (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links') }
    foreach ($r in $roots) {
        if (Test-Path -LiteralPath $r) {
            $f = Get-ChildItem -LiteralPath $r -Recurse -Filter 'ffmpeg.exe' -File -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($f) { return $f.FullName }
        }
    }
    return $null
}

# ffmpeg installeren via winget (de officiële pakketbron van Windows, pakket Gyan.FFmpeg).
function Install-Ffmpeg {
    $w = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $w) { throw 'winget ontbreekt op deze pc. Installeer "App Installer" uit de Microsoft Store en probeer het opnieuw.' }
    $p = Start-Process -FilePath $w.Source -ArgumentList 'install --id Gyan.FFmpeg -e --silent --accept-source-agreements --accept-package-agreements' -Wait -PassThru -WindowStyle Hidden
    $f = Find-Ffmpeg
    if (-not $f) { throw ('ffmpeg is niet gevonden na installatie (code {0}). Herstart de pc en probeer het opnieuw.' -f $p.ExitCode) }
    Write-Log ('ffmpeg geïnstalleerd: ' + $f)
    return $f
}

# Een extern programma (ffmpeg/ffprobe) starten. In Windows PowerShell 5.1 wordt elke regel die zo'n
# programma als waarschuwing schrijft anders als fout gezien; daarom hier tijdelijk 'Continue'.
function Invoke-Native([string]$exe, [string[]]$argList) {
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try {
        $out = & $exe @argList 2>&1
        $code = $LASTEXITCODE
        return @{ Code = $code; Out = (@($out | ForEach-Object { [string]$_ }) -join "`n") }
    } finally { $ErrorActionPreference = $old }
}

function Find-Ffprobe([string]$ffmpeg) {
    foreach ($n in 'ffprobe.exe', 'ffprobe') { $p = Join-Path (Split-Path $ffmpeg) $n; if (Test-Path -LiteralPath $p) { return $p } }
    foreach ($n in 'ffprobe.exe', 'ffprobe') { $cmd = Get-Command $n -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1; if ($cmd) { return $cmd.Source } }
    return $null
}

function Get-MediaDuration([string]$ffmpeg, [string]$path) {
    $probe = Find-Ffprobe $ffmpeg
    if ($probe) {
        $r = Invoke-Native $probe @('-v', 'error', '-show_entries', 'format=duration', '-of', 'default=noprint_wrappers=1:nokey=1', $path)
        $v = 0.0
        if ([double]::TryParse(([string]$r.Out).Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v)) { return $v }
    }
    return 0.0
}

# Heeft de video een geluidsspoor? ($null = onbekend, want geen ffprobe)
function Test-HasAudio([string]$ffmpeg, [string]$path) {
    $probe = Find-Ffprobe $ffmpeg
    if (-not $probe) { return $null }
    $r = Invoke-Native $probe @('-v', 'error', '-select_streams', 'a', '-show_entries', 'stream=index', '-of', 'csv=p=0', $path)
    return [bool](([string]$r.Out).Trim())
}

# Volgende vrije nummer voor "Vandaag posten" (kijkt ook in Gepost en Instagram posten).
function Get-NextVandaagNr {
    $max = 0
    foreach ($d in @($VandaagDir, $GepostDir, $InstaDir)) {
        foreach ($f in (Get-ChildItem -LiteralPath $d -Filter '*.mp4*' -File -ErrorAction SilentlyContinue)) {   # ook .mp4.kliplab (kluis)
            if ($f.Name -match '^(\d+)\s*-') { $max = [math]::Max($max, [int]$Matches[1]) }
        }
    }
    return ($max + 1)
}

function Get-SafeFileName([string]$t) {
    $bad = [IO.Path]::GetInvalidFileNameChars()
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $t.ToCharArray()) { if ($bad -contains $ch) { [void]$sb.Append(' ') } else { [void]$sb.Append($ch) } }
    $r = ($sb.ToString() -replace '\|', '-' -replace '\s+', ' ').Trim().TrimEnd('.')
    if ($r.Length -gt 80) { $r = $r.Substring(0, 80).Trim() }
    return $r
}

function Get-OriginalName([string]$key) {
    if ($key -match '^(\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2})(?: m(\d+))?$') {
        $n = $KliplabVoorvoegsel + ' ' + $Matches[1]; if ($Matches[2]) { $n += (' moment {0}' -f $Matches[2]) }; return $n
    }
    return $key
}

# Zet muziek onder één staande clip en zet hem met tekst in "Vandaag posten".
function Add-MusicToClip($c, [string]$ffmpeg) {
    Reload-Cfg
    $tracks = @(Get-ChildItem -LiteralPath $MuziekDir -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -match '^\.(mp3|m4a|wav)$' } | Sort-Object Name)
    if (-not $tracks.Count) { throw ('Geen muziek gevonden in ' + $MuziekDir) }
    $i = [int]$script:Cfg.MuziekIndex % $tracks.Count
    $track = $tracks[$i]
    $nr = Get-NextVandaagNr
    $game = if ($c.Game) { $c.Game } elseif ($script:Cfg.MuziekGame) { [string]$script:Cfg.MuziekGame } else { '' }
    $title = $c.Title
    if ($game) { $title = $title -replace ('\s*\|\s*' + [regex]::Escape($game) + '\s*$'), '' }
    $base = '{0} - {1}' -f $nr, (Get-SafeFileName $title)
    if ($game) { $base += ' - ' + (Get-SafeFileName $game) }
    $out = Join-Path $VandaagDir ($base + '.mp4')
    $tmpOut = Join-Path $SocialsDir ($base + '.bezig.mp4')   # buiten Vandaag posten, zodat een half bestand nooit in de rij komt
    $gv = ([double]$script:Cfg.GameVolume).ToString([Globalization.CultureInfo]::InvariantCulture)
    $mv = ([double]$script:Cfg.MuziekVolume).ToString([Globalization.CultureInfo]::InvariantCulture)
    $dur = Get-MediaDuration $ffmpeg $c.Mp4
    $fade = ''
    if ($dur -gt 4) { $fade = (',afade=t=out:st={0}:d=1.5' -f ($dur - 1.5).ToString('0.00', [Globalization.CultureInfo]::InvariantCulture)) }
    $hasAudio = Test-HasAudio $ffmpeg $c.Mp4
    $common = @('-hide_banner', '-loglevel', 'error', '-y', '-i', $c.Mp4, '-stream_loop', '-1', '-i', $track.FullName)
    $tail = @('-map', '0:v', '-map', '[a]', '-c:v', 'copy', '-c:a', 'aac', '-b:a', '192k', '-shortest', '-movflags', '+faststart', $tmpOut)
    $mix = "[0:a]volume=$gv[g];[1:a]volume=$mv$fade[m];[g][m]amix=inputs=2:duration=first:dropout_transition=0:normalize=0[a]"
    $onlyMusic = "[1:a]volume=$mv$fade[a]"
    try {
        $r = $null
        if ($hasAudio -ne $false) { $r = Invoke-Native $ffmpeg ($common + @('-filter_complex', $mix) + $tail) }
        # Alleen muziek als de clip zeker geen geluid heeft (of als ffprobe ontbreekt en het mengen mislukte).
        if (($hasAudio -eq $false) -or ($null -eq $hasAudio -and ($r.Code -ne 0 -or -not (Test-Path -LiteralPath $tmpOut)))) {
            $r = Invoke-Native $ffmpeg ($common + @('-filter_complex', $onlyMusic) + $tail)
        }
        if ($r.Code -ne 0 -or -not (Test-Path -LiteralPath $tmpOut)) { throw ('ffmpeg kon geen muziek onder ' + (Split-Path $c.Mp4 -Leaf) + ' zetten: ' + ([string]$r.Out).Trim()) }
        # Eerst de tekst, dan pas de video in Vandaag posten (dan staat er nooit een video zonder tekst).
        $txt = "YOUTUBE-TITEL:`r`n{0}`r`n`r`nTEKST (YouTube-beschrijving, TikTok en Instagram):`r`n{1}`r`n`r`n---`r`nMuziek: {2} (automatisch toegevoegd)`r`nOrigineel: {3}`r`n" -f $c.Title, $c.Text, $track.BaseName, (Get-OriginalName $c.Key)
        [IO.File]::WriteAllText((Join-Path $VandaagDir ($base + '.txt')), $txt, (New-Object System.Text.UTF8Encoding($true)))
        $old = (Get-Date).AddMinutes(-10); (Get-Item -LiteralPath $tmpOut).CreationTime = $old; (Get-Item -LiteralPath $tmpOut).LastWriteTime = $old
        Move-Item -LiteralPath $tmpOut -Destination $out
    } finally { Remove-Item -LiteralPath $tmpOut -ErrorAction SilentlyContinue }
    Reload-Cfg; $script:Cfg.MuziekIndex = $i + 1; Save-Cfg
    Write-Log ('Muziek toegevoegd: {0}  ({1})' -f $base, $track.BaseName)
    return $out
}

# Muziek onder de volgende echo-clips (oud naar nieuw). $max = hoeveel er maximaal gemaakt worden.
# ($MusicLockFile staat per kanaal in Set-KanaalPaden.)
function Invoke-MusicBatch([int]$max) {
    $ff = Find-Ffmpeg
    if (-not $ff) { throw 'ffmpeg is nog niet geïnstalleerd. Installeren kan in Kliplab bij Instellingen > Onderhoud > Onderdelen opnieuw installeren.' }
    # Slot: het venster en de taak maken nooit tegelijk muziek (anders ontstaan dubbele clips).
    if (Test-Path -LiteralPath $MusicLockFile) {
        if (((Get-Date) - (Get-Item -LiteralPath $MusicLockFile).LastWriteTime).TotalMinutes -lt 60) { throw 'Er wordt al muziek toegevoegd (venster of taak). Probeer het later opnieuw.' }
        Remove-Item -LiteralPath $MusicLockFile -Force -ErrorAction SilentlyContinue
    }
    try { $fs = [IO.File]::Open($MusicLockFile, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write); $fs.Close() } catch { throw 'Er wordt al muziek toegevoegd (venster of taak). Probeer het later opnieuw.' }
    $n = 0
    try {
        $keys = @(Get-AllClips | Where-Object { $_.MuziekNodig -and -not $_.Gepost -and -not $_.Probleem } | Sort-Object Key | ForEach-Object { $_.Key })
        $total = [math]::Min($max, $keys.Count)
        foreach ($k in $keys) {
            if ($n -ge $max) { break }
            # Vers kijken: misschien is deze clip intussen al gemaakt of gepost.
            $c = @(Get-AllClips | Where-Object { $_.Key -eq $k -and $_.MuziekNodig -and -not $_.Gepost -and -not $_.Probleem }) | Select-Object -First 1
            if (-not $c) { continue }
            $st = Get-State $k
            if ([int]$st.muziekFouten -ge 2) { continue }   # deze lukt niet; de rest gaat gewoon door
            try {
                [void](Add-MusicToClip $c $ff); $n++
                if ($script:HasGui) { Set-Status ('Muziek eronder zetten... {0} van {1}' -f $n, $total) }
            } catch {
                Reload-State; $st = Get-State $k; Set-Prop $st 'muziekFouten' ([int]$st.muziekFouten + 1); Save-Status
                Write-Log ('Muziek mislukt, clip overgeslagen: ' + $_.Exception.Message)
            }
        }
    } finally { Remove-Item -LiteralPath $MusicLockFile -Force -ErrorAction SilentlyContinue }
    return $n
}

# ---------------------------------------------------------------- cijfers van YouTube
# Kijkcijfers per clip (YouTube Analytics): weergaven, hoeveel kijkers bleven (engagedViews: verder gekeken
# dan het begin), hoeveel procent van de clip ze zagen, delen en nieuwe abonnees. De 200 best bekeken
# video's van het kanaal sinds $van. Geeft een hashtabel video-ID -> cijfers.
function Get-YouTubeAnalytics([string]$token, [string]$van) {
    $tot = (Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
    $metrics = 'views,engagedViews,averageViewDuration,averageViewPercentage,shares,subscribersGained'
    $u = ('https://youtubeanalytics.googleapis.com/v2/reports?ids=channel%3D%3DMINE&startDate={0}&endDate={1}&metrics={2}&dimensions=video&sort=-views&maxResults=200' -f $van, $tot, $metrics)
    $r = Invoke-RestMethod -TimeoutSec 60 -Uri $u -Headers @{ Authorization = "Bearer $token" }
    $kol = @{}; $i = 0
    foreach ($h in @($r.columnHeaders)) { $kol[[string]$h.name] = $i; $i++ }
    $uit = @{}
    foreach ($row in @($r.rows)) {
        if ($null -eq $row) { continue }
        $uit[[string]$row[$kol['video']]] = [pscustomobject]@{
            Views = [int]$row[$kol['views']]; Engaged = [int]$row[$kol['engagedViews']]; Duur = [double]$row[$kol['averageViewDuration']]
            Procent = [double]$row[$kol['averageViewPercentage']]; Delen = [int]$row[$kol['shares']]; Abonnees = [int]$row[$kol['subscribersGained']]
        }
    }
    return $uit
}
# Een foutmelding van YouTube Analytics in gewone taal, met wat je moet doen.
function Get-AnalyticsUitleg($err) {
    $m = ([string]$err.ErrorDetails.Message + ' ' + [string]$err.Exception.Message)
    if ($m -match 'SCOPE_INSUFFICIENT|insufficient authentication scopes|insufficientPermissions') {
        return 'nog geen toestemming. Klik een keer op "YouTube koppelen" (Instellingen > Koppelingen) en laat alle vinkjes aan (nieuw: kijkcijfers bekijken).'
    }
    if ($m -match 'accessNotConfigured|SERVICE_DISABLED|has not been used in project|is disabled') {
        return 'de YouTube Analytics API staat nog uit in je Google-project. Zet hem aan op https://console.cloud.google.com/apis/library/youtubeanalytics.googleapis.com (zelfde project als bij YouTube koppelen) en probeer het over een paar minuten opnieuw.'
    }
    if ($m.Length -gt 200) { $m = $m.Substring(0, 200) }
    return ('lukte nu niet (' + $m.Trim() + ').')
}

$script:AnalyticsFout = ''
# Met welke bewerking is een clip gemaakt? 'nieuw' = Kliplab 1.22 of nieuwer (vloeiende Pro-bewerking en alles
# daarna), 'oud' = daarvoor, '' = niet te zeggen. Sinds 1.24 staat de versie in info.json (kliplab). Oudere clips:
# menuWeg staat er pas in sinds 1.23.0 (dus nieuw); zonder menuWeg en gemaakt voor 20 december 2026 (1.22.0 kwam
# 20 december uit) is het oud. Zonder menuWeg en vanaf 20 december kan het 1.21 of 1.22 zijn: niet te zeggen.
$NieuweBewerkingVanaf = '1.22.0'
function Get-Bewerking($s, $ci) {
    $v = ''; foreach ($b in @($s, $ci)) { if ($b -and $b.PSObject.Properties.Name -contains 'kliplab' -and [string]$b.kliplab) { $v = [string]$b.kliplab; break } }
    if ($v -match '^\d+\.\d+\.\d+$') { if ([version]$v -ge [version]$NieuweBewerkingVanaf) { return 'nieuw' } else { return 'oud' } }
    foreach ($b in @($s, $ci)) { if ($b -and $b.PSObject.Properties.Name -contains 'menuWeg') { return 'nieuw' } }
    $gm = ''; foreach ($b in @($s, $ci)) { if ($b -and $b.PSObject.Properties.Name -contains 'gemaakt' -and [string]$b.gemaakt) { $gm = [string]$b.gemaakt; break } }
    if ($gm -and $gm.Length -ge 10 -and $gm.Substring(0, 10) -lt '2026-12-20') { return 'oud' }
    return ''
}
# Een rij met cijfers voor een geposte clip. $v = de video van YouTube ($null: de clip staat niet op YouTube,
# bijvoorbeeld alleen op Instagram; dan komen de cijfers alleen van Instagram).
function New-CijferRij([string]$key, $s, $v) {
    $uur = -1; $dag = ''; $dt = $null
    $pd = [string]$s.datum; if (-not $pd -and $s.PSObject.Properties.Name -contains 'instaDatum') { $pd = [string]$s.instaDatum }
    if ($pd) { try { $dt = [datetime]::ParseExact($pd, 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture); $uur = $dt.Hour; $dag = $dt.ToString('ddd', [Globalization.CultureInfo]'nl-NL') } catch { } }
    $ci = $null; try { $ci = Get-ClipInfo $key } catch { }
    $game = ''
    if ($v) { $game = Get-GameFromText ([string]$v.snippet.description) }
    if (-not $game -and $ci -and $ci.PSObject.Properties.Name -contains 'game') { $game = [string]$ci.game }
    # Niet bij de post bewaard (oudere posts, of alleen op Instagram): uit info.json van de clip.
    $w = { param($n) if ($s.PSObject.Properties.Name -contains $n) { $s.$n } elseif ($ci -and $ci.PSObject.Properties.Name -contains $n) { $ci.$n } else { $null } }
    $heeft = { param($n) ($s.PSObject.Properties.Name -contains $n) -or ($ci -and $ci.PSObject.Properties.Name -contains $n) }
    $duur = [double](& $w 'duur')
    $row = [pscustomobject]@{ Key = $key; IgViews = 0; IgKijk = 0.0; IgDelen = 0; Oud = $(if ($dt) { ((Get-Date) - $dt).TotalDays } else { -1 })
        Titel = $(if ($v) { [string]$v.snippet.title } elseif ($ci -and [string]$ci.naam) { [string]$ci.naam } else { $key }); Game = $game; Uur = $uur; Dag = $dag
        Views = $(if ($v) { [int]$v.statistics.viewCount } else { 0 }); Likes = $(if ($v) { [int]$v.statistics.likeCount } else { 0 }); Id = $(if ($v) { [string]$v.id } else { '' })
        AnViews = 0; Engaged = 0; Procent = 0.0; Delen = 0; Abonnees = 0; KijkSom = 0.0; KijkViews = 0
        IgWeg = -1.0                                                            # Instagram: % dat binnen 3 s wegswipet
        YtGezien = 0; YtBleef = 0; YtKijk = 0.0; YtNa3 = -1.0; YtEind = -1.0; YtAfhaak = -1.0   # YouTube apart (kijklijn: Update-KijkLijnen)
        Opening = $(if ($OpeningNamen.Contains([string](& $w 'opening'))) { [string](& $w 'opening') } else { '' })
        Signalen = (& $w 'signalen')
        Soort = [string](& $w 'soort'); Label = [string](& $w 'label'); Score = $(if ($null -ne (& $w 'score') -and [string](& $w 'score') -ne '') { [int](& $w 'score') } else { -1 }); Gekozen = [bool]$s.gekozen
        Start = $(if (& $heeft 'teaser') { if (& $w 'teaser') { 'hoogtepunt eerst' } else { 'direct bij de actie' } } else { '' })
        Ondertitels = $(if (& $heeft 'ondertitels') { if (& $w 'ondertitels') { 'met ondertitels' } else { 'zonder ondertitels' } } else { '' })
        Hooksoort = $(if (($HookSoortNamen + 'chat') -contains [string](& $w 'hooksoort')) { [string](& $w 'hooksoort') } else { '' })   # chat = het chatbericht als hook (chat.ps1): telt mee in de vergelijking
        # (Bij de opening 'gezicht' vervangt de webcam vaak de zoom: dan zegt "geen zoom" niets en telt de clip daar niet mee.)
        Zoom = $(if ([string](& $w 'opening') -eq 'gezicht' -and [int](& $w 'zoom') -le 0) { '' } elseif (& $heeft 'zoom') { if ([int](& $w 'zoom') -gt 0) { 'met zoom' } else { 'zonder zoom' } } else { '' })
        Stijl = $(if ($StijlNamen -contains [string](& $w 'stijl')) { [string](& $w 'stijl') } else { '' })
        Opmaak = $(if ($OpmaakNamen.Contains([string](& $w 'opmaak'))) { [string](& $w 'opmaak') } else { '' })
        Moment = $(if ($MomentNamen.Contains([string](& $w 'moment'))) { [string](& $w 'moment') } else { '' })
        Lengte = $(if ($duur -gt 0) { Get-Lengtegroep $duur } else { '' })
        Duur = $duur
        Bewerking = (Get-Bewerking $s $ci)
        Hashtags = $(if ($v) { @(Get-Hashtags ([string]$v.snippet.description)) } else { @() }) }
    # Video's die Kliplab niet zelf knipte (bijvoorbeeld uit HeyGen): de lengte komt dan van YouTube.
    if (-not $row.Lengte -and $v -and $v.contentDetails) { $sec = ConvertFrom-IsoDuur ([string]$v.contentDetails.duration); if ($sec -gt 0) { $row.Lengte = Get-Lengtegroep $sec; $row.Duur = $sec } }
    return $row
}
# De cijfers van alle geposte clips: YouTube (weergaven en, met toestemming, wie bleef kijken) en Instagram.
# Een clip die alleen op Instagram staat telt ook mee, en Instagram werkt ook als YouTube niet gekoppeld is.
function Get-YouTubeStats {
    Reload-State
    $ids = @{}
    $eerste = ''
    foreach ($k in $script:Done.Keys) {
        $s = $script:Done[$k]
        $id = [string]$s.youtube
        if ($id -and $id -ne 'al eerder gepost' -and $id -notlike 'sim*') {
            $ids[$id] = $k
            $d = ([string]$s.datum); if ($d.Length -ge 10) { $d = $d.Substring(0, 10); if (-not $eerste -or $d -lt $eerste) { $eerste = $d } }
        }
    }
    $alleenInsta = @($script:Done.Keys | Where-Object { ([string]$script:Done[$_].instagram) -match '^\d+$' -and -not ($ids.Values -contains $_) })
    if (-not $ids.Count -and -not $alleenInsta.Count) { return @() }
    $rows = New-Object System.Collections.Generic.List[object]
    $an = @{}; $script:AnalyticsFout = ''
    if ($ids.Count) {
        # Zonder YouTube-clips op Instagram: YouTube moet werken. Met: een YouTube-fout laat Instagram doorgaan.
        $token = $null
        try { $token = Get-AccessToken } catch { if (-not $alleenInsta.Count -and -not @($ids.Values | Where-Object { ([string]$script:Done[$_].instagram) -match '^\d+$' }).Count) { throw }; Write-Log ('Cijfers: YouTube lukte niet (' + $_.Exception.Message + '); alleen Instagram.') }
        if ($token) {
            if (-not $eerste) { $eerste = (Get-Date).AddDays(-90).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
            try { $an = Get-YouTubeAnalytics $token $eerste } catch { $script:AnalyticsFout = Get-AnalyticsUitleg $_ }
            $all = @($ids.Keys)
            for ($i = 0; $i -lt $all.Count; $i += 50) {
                $chunk = $all[$i..([math]::Min($i + 49, $all.Count - 1))] -join ','
                $r = Invoke-RestMethod -TimeoutSec 60 -Uri ('https://www.googleapis.com/youtube/v3/videos?part=statistics,snippet,contentDetails&id=' + $chunk) -Headers @{ Authorization = "Bearer $token" }
                foreach ($v in $r.items) {
                    $row = New-CijferRij ([string]$ids[$v.id]) $script:Done[$ids[$v.id]] $v
                    if ($an.ContainsKey([string]$v.id)) {
                        $x = $an[[string]$v.id]
                        $row.AnViews = $x.Views; $row.Engaged = $x.Engaged; $row.Procent = $x.Procent; $row.Delen = $x.Delen; $row.Abonnees = $x.Abonnees
                        $row.KijkSom = [double]$x.Duur * [int]$x.Views; $row.KijkViews = [int]$x.Views
                        $row.YtGezien = [int]$x.Views; $row.YtBleef = [int]$x.Engaged; $row.YtKijk = [double]$x.Duur
                    }
                    $rows.Add($row)
                }
            }
        } else {
            # YouTube lukte niet: de clips die ook op Instagram staan wel meenemen.
            foreach ($k in @($ids.Values | Where-Object { ([string]$script:Done[$_].instagram) -match '^\d+$' })) { $rows.Add((New-CijferRij $k $script:Done[$k] $null)) }
        }
    }
    foreach ($k in $alleenInsta) { $rows.Add((New-CijferRij $k $script:Done[$k] $null)) }
    # Als array doorgeven: @(@(List)) geeft in PowerShell 7 "Argument types do not match", en dan telde Instagram nooit mee.
    $rij = $rows.ToArray()
    try { Add-InstaCijfers $rij } catch { Write-Log ('Instagram-cijfers: ' + $_.Exception.Message) }
    try { Add-KijkLijnen $rij } catch { }
    try { Update-Doorkliks $rij } catch { Write-Log ('Doorkliks meten lukte niet: ' + $_.Exception.Message) }
    try { Save-Cijfers $rij } catch { Write-Log ('Weergaven bewaren lukte niet: ' + $_.Exception.Message) }
    return $rij
}

# ---------------------------------------------------------------- wie komt er naar je stream? (doorkliks.ps1)
function Get-DoorFile { return (Join-Path $script:AppDir 'doorkliks.json') }
function Get-Doorkliks { return (Load-Json (Get-DoorFile) $null) }
# De kijklink voor in je bio, met per platform een eigen adres, en hoe vaak er op geklikt is. Alleen voor wie Twitch
# gekoppeld heeft: daarmee weet de server dat het jouw kanaal is. $null = kan nu niet.
function Get-Kijklink {
    if (-not (Test-TwitchGekoppeld)) { return $null }
    for ($poging = 0; $poging -lt 2; $poging++) {
        try { return (Invoke-RestMethod -TimeoutSec 30 -Uri ($KliplabServer + '/kijklink/stand') -Headers @{ Authorization = ('Bearer ' + (Get-TwitchToken -Vers:($poging -gt 0))) }) }
        catch { if ((Get-HttpCode $_) -ne 401 -or $poging) { Write-Log ('Kijklink: ' + (Get-ApiFout $_)); return $null } }
    }
}
# Een meting erbij (hooguit een per dag): nieuwe volgers, kliks op de kijklink, en welke clips er weergaven bij kregen.
function Update-Doorkliks($rows, [datetime]$nu = (Get-Date)) {
    $door = Get-Doorkliks; $gekoppeld = Test-TwitchGekoppeld
    if (-not $door -and -not $gekoppeld) { return }
    if ($door -and $door.stand) { $u = ($nu.ToUniversalTime() - (Door-Tijd $door.stand.tijd)).TotalHours; if ($u -ge 0 -and $u -lt $DoorMinUren) { return } }
    $volgers = $null; $kliks = $null; $vods = @()
    if ($gekoppeld) {
        $id = [string](Get-Koppeling $TwitchFile).UserId
        try { $v = Invoke-TwitchApi 'Get' '/channels/followers' ([ordered]@{ broadcaster_id = $id; first = 1 }); if ($null -ne $v.total) { $volgers = [int]$v.total } } catch { Write-Log ('Volgers op Twitch: ' + $_.Exception.Message) }
        try { $vods = @((Invoke-TwitchApi 'Get' '/videos' ([ordered]@{ user_id = $id; type = 'archive'; first = 20 })).data) } catch { }
        $kl = Get-Kijklink; if ($kl -and $kl.kliks) { $kliks = $kl.kliks }
    }
    Save-Json (Get-DoorFile) (Door-Meet $door $rows $volgers $kliks $vods $nu)
}

# ---------------------------------------------------------------- waar haken ze af? (kijklijn per clip, YouTube)
# YouTube geeft de kijklijn van een video per keer: een aanvraag per clip. Daarom alleen bij het wekelijks ophalen en bij
# "Cijfers nu ophalen", voor de nieuwste 30 clips. Wat eruit komt blijft bewaard in kijklijnen.json. Heeft een clip te
# weinig weergaven, dan geeft YouTube niets terug en leert Kliplab van "verder gekeken dan het begin".
$KijkLijnMax = 30
function Get-KijkLijnFile { return (Join-Path $script:AppDir 'kijklijnen.json') }
function Lees-KijkLijnen {
    try { $p = Get-KijkLijnFile; if (Test-Path -LiteralPath $p) { return (Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json) } } catch { }
    return [pscustomobject]@{}
}
# Vult de bewaarde kijklijnen in bij de rijen.
function Add-KijkLijnen($rows) {
    $b = Lees-KijkLijnen
    foreach ($r in @($rows)) {
        if (-not $r -or -not [string]$r.Id) { continue }
        $x = $b.PSObject.Properties[[string]$r.Id]
        if ($x) { $r.YtNa3 = [double]$x.Value.na3; $r.YtEind = [double]$x.Value.eind; $r.YtAfhaak = [double]$x.Value.afhaak }
    }
}
function Get-YouTubeKijkLijn([string]$token, [string]$id, [string]$van) {
    $u = ('https://youtubeanalytics.googleapis.com/v2/reports?ids=channel%3D%3DMINE&startDate={0}&endDate={1}&metrics=audienceWatchRatio&dimensions=elapsedVideoTimeRatio&filters=video%3D%3D{2}' -f $van, (Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture), $id)
    $r = Invoke-RestMethod -TimeoutSec 60 -Uri $u -Headers @{ Authorization = "Bearer $token" }
    $uit = @(foreach ($p in @($r.rows)) { if ($null -ne $p) { , @([double]$p[0], [double]$p[1]) } })
    return , $uit
}
function Update-KijkLijnen($rows) {
    $doe = @(@($rows) | Where-Object { $_ -and [string]$_.Id -and [int]$_.YtGezien -ge 20 -and [double]$_.Oud -ge 2 -and [double]$_.Duur -ge 5 } | Sort-Object Oud | Select-Object -First $KijkLijnMax)
    if (-not $doe.Count) { return }
    try {
        $token = Get-AccessToken; $b = Lees-KijkLijnen; $mis = 0; $n = 0
        foreach ($r in $doe) {
            # Na een maand verandert de lijn nauwelijks nog: dan is een keer genoeg.
            if ([double]$r.Oud -gt 35 -and $b.PSObject.Properties[[string]$r.Id]) { continue }
            try { $l = Leer-Kijklijn (Get-YouTubeKijkLijn $token ([string]$r.Id) (Get-Date).AddDays(-[math]::Ceiling([double]$r.Oud) - 2).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)) ([double]$r.Duur); $mis = 0 }
            catch { $mis++; if ($mis -ge 3) { Write-Log ('Kijklijn van YouTube: ' + (Get-AnalyticsUitleg $_)); break }; continue }
            if ($l) { Set-Prop $b ([string]$r.Id) ([pscustomobject]@{ na3 = $l.Na3; eind = $l.Eind; afhaak = $l.AfhaakSec }); $n++ }
        }
        if ($n) { Save-Json (Get-KijkLijnFile) $b }
        Add-KijkLijnen $rows
    } catch { Write-Log ('Kijklijn van YouTube: ' + $_.Exception.Message) }
}

# ---------------------------------------------------------------- wie kijkt er?
# Alleen totalen (leeftijdsgroep, geslacht, land), nooit wie iemand is: meer geven YouTube en Instagram niet.
function Get-YouTubePubliek([string]$token) {
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $basis = ('https://youtubeanalytics.googleapis.com/v2/reports?ids=channel%3D%3DMINE&startDate={0}&endDate={1}' -f (Get-Date).AddDays(-90).ToString('yyyy-MM-dd', $inv), (Get-Date).ToString('yyyy-MM-dd', $inv))
    $haal = { param($rest) $r = Invoke-RestMethod -TimeoutSec 60 -Uri ($basis + $rest) -Headers @{ Authorization = "Bearer $token" }; , @(@($r.rows) | Where-Object { $null -ne $_ }) }
    $uit = @{ leeftijd = @{}; geslacht = @{}; land = @{}; abonnee = $null }
    try {
        foreach ($p in (& $haal '&metrics=viewerPercentage&dimensions=ageGroup,gender')) {
            $a = ([string]$p[0]) -replace '^age', '' -replace '-$', '+'; $g = @{ male = 'man'; female = 'vrouw' }[[string]$p[1]]; if (-not $g) { $g = 'anders' }
            $uit.leeftijd[$a] = [double]$uit.leeftijd[$a] + [double]$p[2]; $uit.geslacht[$g] = [double]$uit.geslacht[$g] + [double]$p[2]
        }
    } catch { }
    try {
        $l = & $haal '&metrics=views&dimensions=country&sort=-views&maxResults=25'; $som = 0.0; foreach ($p in $l) { $som += [double]$p[1] }
        if ($som -ge 20) { foreach ($p in $l) { $uit.land[[string]$p[0]] = 100 * [double]$p[1] / $som } }
    } catch { }
    try {
        $l = & $haal '&metrics=views&dimensions=subscribedStatus'; $som = 0.0; $ja = 0.0
        foreach ($p in $l) { $som += [double]$p[1]; if ([string]$p[0] -eq 'SUBSCRIBED') { $ja += [double]$p[1] } }
        if ($som -ge 20) { $uit.abonnee = 100 * $ja / $som }
    } catch { }
    if (-not $uit.leeftijd.Count -and -not $uit.land.Count) { return $null }
    return $uit
}
# Instagram geeft dit pas vanaf 100 volgers. Tot dan blijft Waarom gevuld, zodat je weet waarom er niets staat.
$InstaPubliekVolgers = 100
function Get-InstaPubliek([string]$token, $ki) {
    $u = (Get-InstaBasis $ki) + '/' + $MetaVersie + '/' + [string]$ki.IgId
    $volgers = [int](Invoke-RestMethod -TimeoutSec 30 -Uri $u -Body @{ fields = 'followers_count'; access_token = $token }).followers_count
    if ($volgers -lt $InstaPubliekVolgers) { return @{ Waarom = ('laat pas vanaf {0} volgers zien wie er kijkt (je hebt er nu {1}).' -f $InstaPubliekVolgers, $volgers) } }
    foreach ($metric in 'reached_audience_demographics', 'engaged_audience_demographics') {
        $uit = @{ leeftijd = @{}; geslacht = @{}; land = @{}; abonnee = $null; Waarom = '' }
        foreach ($b in @(@('age', 'leeftijd'), @('gender', 'geslacht'), @('country', 'land'))) {
            try {
                $r = Invoke-RestMethod -TimeoutSec 60 -Uri ($u + '/insights') -Body @{ metric = $metric; period = 'lifetime'; metric_type = 'total_value'; timeframe = 'this_month'; breakdown = $b[0]; access_token = $token }
                $d = @(@(@($r.data)[0].total_value.breakdowns)[0].results | Where-Object { $_ }); $som = 0.0; foreach ($x in $d) { $som += [double]$x.value }
                if ($som -le 0) { continue }
                foreach ($x in $d) {
                    $k = [string]@($x.dimension_values)[0]
                    if ($b[0] -eq 'gender') { $k = @{ M = 'man'; F = 'vrouw' }[$k]; if (-not $k) { $k = 'onbekend' } }
                    $uit[$b[1]][$k] = 100 * [double]$x.value / $som
                }
            } catch { }
        }
        if ($uit.leeftijd.Count -or $uit.land.Count) { return $uit }
    }
    return @{ Waarom = 'gaf deze maand nog geen gegevens over wie er kijkt (daar zijn 100 bereikte mensen voor nodig).' }
}
function Get-Publiek {
    $yt = $null; $ig = $null; $waarom = ''
    try { $yt = Get-YouTubePubliek (Get-AccessToken) } catch { }
    try {
        $token = Get-InstaToken
        if ($token) { $ig = Get-InstaPubliek $token (Get-Koppeling $InstaFile); $waarom = [string]$ig.Waarom; if ($waarom) { $ig = $null } }
    } catch { }
    $r = @(Leer-Publiek $yt $ig $waarom)
    if (-not $r.Count) { return $null }
    return [ordered]@{ datum = (Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture); regels = $r }
}

# ---------------------------------------------------------------- Instagram-cijfers
# Van elke clip die ook op Instagram staat: weergaven en gemiddelde kijktijd van de Reel. Daaruit schat Kliplab
# hoeveel kijkers bleven kijken (weergaven x deel van de clip dat gemiddeld bekeken werd), zodat het leren
# (soort hooktekst, zoom, lengte) YouTube en Instagram samen gebruikt.
$script:InstaFout = ''
function Get-InstaUitleg([string]$m) {
    if ($m -match '\(#10\)|\(#200\)|permission|instagram_manage_insights') { return 'nog geen toestemming voor kijkcijfers. Klik een keer op "Instagram koppelen" (Instellingen > Koppelingen) en geef toestemming voor statistieken.' }
    if ($m.Length -gt 200) { $m = $m.Substring(0, 200) }
    return ('lukte nu niet (' + $m.Trim() + ').')
}
# Kan Kliplab de weergaven van je Reels niet zien, dan vergelijkt 'Eerst testen op Instagram' niets en mist TikTok de beste
# clips. Dat stond alleen in het logboek. Nu onthoudt Kliplab het (per kanaal), tot het meten weer lukt of je opnieuw
# koppelt. $soort: 'toestemming' of '' (opgelost). Hooguit een keer per week een melding op je telefoon.
function Get-InstaMeetFile { return (Join-Path $script:AppDir 'insta-meten.json') }
function Set-InstaMeetFout([string]$soort, [datetime]$nu = (Get-Date)) {
    $f = Get-InstaMeetFile; $oud = Load-Json $f $null
    if ([string]$oud.soort -eq $soort) { return }
    $grens = $nu.AddDays(-7).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
    $meld = [bool]($soort -and [string]$oud.gemeld -lt $grens)
    $gemeld = $(if ($meld) { $nu.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) } else { [string]$oud.gemeld })
    try { Save-Json $f ([pscustomobject]@{ soort = $soort; gemeld = $gemeld }) } catch { return }
    if ($meld -and (Get-InstaMeetTekst)) { Send-Phone ($Merk + ': koppel Instagram opnieuw') (Get-InstaMeetTekst) }
}
# De uitleg voor Overzicht, Controle van de wachtrij en je telefoon. '' = meten lukt, of Instagram is niet gekoppeld.
function Get-InstaMeetTekst {
    if (-not [string](Load-Json (Get-InstaMeetFile) $null).soort -or -not (Get-Koppeling $InstaFile)) { return '' }
    return ('Kliplab ziet de weergaven van je Reels niet: Instagram heeft daar geen toestemming voor gekregen.' +
        $(if (Test-EerstTesten) { ' Daardoor kan "Eerst testen op Instagram" niets meten.' } else { '' }) +
        ' Koppel Instagram een keer opnieuw (Instellingen > Koppelingen) en geef toestemming voor statistieken.')
}
# Net opnieuw gekoppeld: de melding weg, en de weergaven bij de eerstvolgende keer meteen ophalen in plaats van na een dag.
function Reset-InstaMeting {
    Set-InstaMeetFout ''
    try { $c = Load-Json (Get-CijferFile) $null; if ($c) { Set-Prop $c 'datum' ''; Save-Json (Get-CijferFile) $c } } catch { }
}
# reels_skip_rate: hoeveel procent swipete binnen 3 seconden weg. Kent dit account dat cijfer niet, dan
# vraagt Kliplab de rest van deze keer alleen de andere drie, zodat de weergaven altijd blijven werken.
$InstaCijfersBasis = 'views,ig_reels_avg_watch_time,shares'
$InstaCijfersAlles = $InstaCijfersBasis + ',reels_skip_rate'
$script:InstaMetrics = $InstaCijfersAlles
function Get-InstaReelCijfers([string]$token, [string]$basis, [string]$mediaId) {
    $u = $basis + '/' + $MetaVersie + '/' + $mediaId + '/insights'
    try { $r = Invoke-RestMethod -TimeoutSec 60 -Uri $u -Body @{ metric = $script:InstaMetrics; access_token = $token } }
    catch {
        if ($script:InstaMetrics -eq $InstaCijfersBasis -or (Get-WebFout $_) -notmatch 'metric') { throw }
        Write-Log ('Instagram geeft nog geen wegswipers voor dit account: ' + (Get-WebFout $_))
        $script:InstaMetrics = $InstaCijfersBasis
        $r = Invoke-RestMethod -TimeoutSec 60 -Uri $u -Body @{ metric = $script:InstaMetrics; access_token = $token }
    }
    # Leeg: Instagram stuurt een lege lijst (geen 0) als er geen cijfers zijn.
    $uit = @{ Views = 0; KijkSec = 0.0; Delen = 0; Leeg = $true; Weg = -1.0 }
    foreach ($m in @($r.data)) {
        $w = @($m.values)[0].value
        if ([string]$m.name -eq 'views' -and $null -ne $w) { $uit.Views = [int]$w; $uit.Leeg = $false }
        elseif ([string]$m.name -eq 'ig_reels_avg_watch_time') { $uit.KijkSec = [double]$w / 1000.0 }
        elseif ([string]$m.name -eq 'shares') { $uit.Delen = [int]$w }
        elseif ([string]$m.name -eq 'reels_skip_rate' -and $null -ne $w) { $uit.Weg = [double]$w }
    }
    return $uit
}
# Vult bij elke rij (een clip die op YouTube staat) de Instagram-cijfers aan, als die clip ook op Instagram staat.
function Add-InstaCijfers($rows) {
    $script:InstaFout = ''
    $metInsta = @(@($rows) | Where-Object { $_.Key -and $script:Done[$_.Key] -and ([string]$script:Done[$_.Key].instagram) -match '^\d+$' })
    if (-not $metInsta.Count) { return }
    $token = Get-InstaToken
    if (-not $token) { return }
    $basis = Get-InstaBasis (Get-Koppeling $InstaFile)
    $script:InstaMetrics = $InstaCijfersAlles
    # De nieuwste 100. Een Reel die je zelf van Instagram haalde geeft een fout: die overslaan. Geen toestemming, of
    # 3 fouten achter elkaar: stoppen.
    $mis = 0; $gelukt = $false
    foreach ($r in ($metInsta | Sort-Object { $d = [string]$script:Done[$_.Key].datum; if (-not $d) { $d = [string]$script:Done[$_.Key].instaDatum }; $d } -Descending | Select-Object -First 100)) {
        $s = $script:Done[$r.Key]
        try { $c = Get-InstaReelCijfers $token $basis ([string]$s.instagram); $mis = 0; $gelukt = $true; Set-InstaMeetFout '' }
        catch {
            $uitleg = Get-InstaUitleg (Get-WebFout $_); $mis++
            Write-Log ('Instagram-cijfers: ' + $uitleg)
            if ($uitleg -like 'nog geen toestemming*' -and -not $gelukt) { Set-InstaMeetFout 'toestemming' }
            if ($mis -ge 3 -or $uitleg -like 'nog geen toestemming*') { $script:InstaFout = $uitleg; break }
            continue
        }
        # Lengte van de clip: bij de post bewaard, of (oudere posts) uit info.json van de clip (New-CijferRij).
        $duur = 0.0; if ($s.PSObject.Properties.Name -contains 'duur') { $duur = [double]$s.duur }
        if ($duur -le 0 -and $r.PSObject.Properties.Name -contains 'Duur') { $duur = [double]$r.Duur }
        $r.IgViews = $c.Views; $r.IgKijk = [math]::Round($c.KijkSec, 1); if ($r.PSObject.Properties.Name -contains 'IgDelen') { $r.IgDelen = $c.Delen }
        if ($r.PSObject.Properties.Name -contains 'IgWeg') { $r.IgWeg = $c.Weg }
        # Samen met YouTube: hoeveel seconden er gemiddeld gekeken werd (zie Get-LengteStand).
        if ($c.Views -gt 0 -and $c.KijkSec -gt 0 -and $r.PSObject.Properties.Name -contains 'KijkSom') { $r.KijkSom += $c.KijkSec * $c.Views; $r.KijkViews += $c.Views }
        if ($c.Views -gt 0 -and $duur -gt 0) {
            $deel = [math]::Min(1.0, $c.KijkSec / $duur)
            $r.AnViews += $c.Views; $r.Engaged += [int][math]::Round($c.Views * $deel)
        }
    }
    # Meta zegt "percentage" maar noemt geen voorbeeld. Zijn alle waarden hooguit 1, dan is het een deel (0,35 = 35%).
    $weg = @($metInsta | Where-Object { $_.PSObject.Properties.Name -contains 'IgWeg' -and [double]$_.IgWeg -ge 0 })
    if (@($weg | Where-Object { [double]$_.IgWeg -gt 0 }).Count -and -not @($weg | Where-Object { [double]$_.IgWeg -gt 1 }).Count) { foreach ($r in $weg) { $r.IgWeg = 100 * [double]$r.IgWeg } }
}

# ---------------------------------------------------------------- conclusie: pak je views op Instagram, en met wat?
# Bij een klein kanaal blijven de meeste Reels op ongeveer hetzelfde aantal hangen en halen een paar uitschieters
# de helft van alle weergaven. Een gewoon gemiddelde zegt dan niets over een groep. Daarom: de middelste Reel, het
# aantal uitschieters, en bij gesprekken tegen actie een vergelijking op verhouding (logaritme) met een controle
# of het verschil groter is dan toeval.
$InstaGesprek = @('praten met anderen', 'druk gesprek met elkaar')
$InstaActie = @('lachen of gillen', 'dood met reactie')
$InstaNodig = 8        # zoveel Reels per groep voor een oordeel
$InstaMinDagen = 3     # jongere Reels lopen nog
function Get-Middelste($getallen) {
    $s = @(@($getallen) | ForEach-Object { [double]$_ } | Sort-Object)
    if (-not $s.Count) { return 0 }
    $h = [int][math]::Floor($s.Count / 2)
    if ($s.Count % 2) { return $s[$h] } else { return ($s[$h - 1] + $s[$h]) / 2 }
}
function Get-LogStand($rijen) {
    $l = @(@($rijen) | ForEach-Object { [math]::Log([double]$_.IgViews + 1) })
    $gem = ($l | Measure-Object -Average).Average
    $som = 0.0; foreach ($x in $l) { $som += ($x - $gem) * ($x - $gem) }
    return @{ N = $l.Count; Gem = $gem; Fout2 = $(if ($l.Count -gt 1) { $som / ($l.Count - 1) / $l.Count } else { 0.0 }) }
}
function Get-InstaConclusie($rows) {
    $ig = @(@($rows) | Where-Object { [int]$_.IgViews -gt 0 -and [double]$_.Oud -ge $InstaMinDagen })
    if (-not $ig.Count) { return $null }
    $mid = Get-Middelste @($ig | ForEach-Object { $_.IgViews })
    $totaal = ($ig | Measure-Object IgViews -Sum).Sum
    $uitsch = @($ig | Where-Object { [int]$_.IgViews -ge 2 * $mid } | Sort-Object IgViews -Descending)
    $ges = @($ig | Where-Object { $InstaGesprek -contains [string]$_.Soort }); $act = @($ig | Where-Object { $InstaActie -contains [string]$_.Soort })
    $t = New-Object System.Collections.Generic.List[string]
    $t.Add(('Je middelste Reel haalt {0} weergaven ({1} Reels van {2} dagen of ouder, samen {3}).' -f [int]$mid, $ig.Count, $InstaMinDagen, (Format-Aantal ([int64]$totaal))))
    if ($uitsch.Count) {
        $deel = [int][math]::Round(100.0 * ($uitsch | Measure-Object IgViews -Sum).Sum / $totaal)
        $t.Add(('{0} uitschieters (minstens 2 keer zoveel) halen samen {1}% van alle weergaven. De beste: "{2}" met {3}.' -f $uitsch.Count, $deel, [string]$uitsch[0].Titel, $uitsch[0].IgViews))
    } else { $t.Add('Er zijn geen uitschieters: alle Reels blijven rond hetzelfde aantal hangen.') }
    $oordeel = ''
    if ($ges.Count -lt $InstaNodig -or $act.Count -lt $InstaNodig) {
        $t.Add(('Gesprekken of actie: nog geen oordeel. Nodig zijn {0} Reels van elk (nu {1} gesprekken en {2} met een lach, gil of dood).' -f $InstaNodig, $ges.Count, $act.Count))
    } else {
        $a = Get-LogStand $ges; $b = Get-LogStand $act
        $verh = [math]::Exp($a.Gem - $b.Gem); $fout = [math]::Sqrt($a.Fout2 + $b.Fout2)
        $duidelijk = ([math]::Abs($a.Gem - $b.Gem) -ge 2 * $fout)
        $getal = ('middelste gesprek {0}, middelste actieclip {1}' -f [int](Get-Middelste @($ges | ForEach-Object { $_.IgViews })), [int](Get-Middelste @($act | ForEach-Object { $_.IgViews })))
        if ($duidelijk -and $verh -ge 1.25) { $oordeel = 'beter'; $t.Add(('Ja, met gesprekken pak je views: ze lopen beter dan actieclips ({0}). Kliplab geeft goede gesprekken nu een hogere score.' -f $getal)) }
        elseif ($duidelijk -and $verh -le 0.8) { $oordeel = 'slechter'; $t.Add(('Nee, gesprekken lopen slechter dan actieclips ({0}). Kliplab is er nu strenger op.' -f $getal)) }
        else { $oordeel = 'gelijk'; $t.Add(('Gesprekken en actieclips lopen ongeveer gelijk ({0}). Het verschil kan toeval zijn.' -f $getal)) }
        $kg = @($ges | Where-Object { [double]$_.IgKijk -gt 0 }); $ka = @($act | Where-Object { [double]$_.IgKijk -gt 0 })
        if ($kg.Count -and $ka.Count) {
            $nl = [Globalization.CultureInfo]'nl-NL'
            $t.Add(('Kijktijd: gesprekken {0} s, actieclips {1} s. Doorgestuurd: {2} en {3} keer.' -f ([math]::Round(($kg | Measure-Object IgKijk -Average).Average, 1)).ToString($nl), ([math]::Round(($ka | Measure-Object IgKijk -Average).Average, 1)).ToString($nl), [int]($ges | Measure-Object IgDelen -Sum).Sum, [int]($act | Measure-Object IgDelen -Sum).Sum))
        }
    }
    return [ordered]@{ datum = (Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture); reels = $ig.Count; middelste = [int]$mid; uitschieters = $uitsch.Count
        gesprekken = $ges.Count; acties = $act.Count; oordeel = $oordeel; conclusie = $t.ToArray() }
}

# Haalt de nieuwe bewerking (1.22 en later: vloeiende Pro-bewerking, geen menu-clips) meer views dan de oude?
# Per platform de middelste clip van elke groep (zoals bij Instagram: een paar uitschieters zeggen anders te veel).
# Alleen clips van $InstaMinDagen dagen of ouder (jongere lopen nog). Oordeel pas bij $InstaNodig clips per groep.
function Get-BewerkingVergelijking($rows) {
    $rows = @(@($rows) | Where-Object { [double]$_.Oud -ge $InstaMinDagen -and ([string]$_.Bewerking -eq 'oud' -or [string]$_.Bewerking -eq 'nieuw') })
    $oud = @($rows | Where-Object { $_.Bewerking -eq 'oud' }); $nieuw = @($rows | Where-Object { $_.Bewerking -eq 'nieuw' })
    if (-not $nieuw.Count -and -not $oud.Count) { return $null }
    $plat = [ordered]@{}
    foreach ($pl in @(@{ Naam = 'Instagram'; Veld = 'IgViews' }, @{ Naam = 'YouTube'; Veld = 'Views' })) {
        $o = @($oud | Where-Object { [int]$_.($pl.Veld) -gt 0 }); $n = @($nieuw | Where-Object { [int]$_.($pl.Veld) -gt 0 })
        if (-not $o.Count -and -not $n.Count) { continue }
        $plat[$pl.Naam] = [ordered]@{ oud = $o.Count; nieuw = $n.Count
            middelsteOud = [int](Get-Middelste @($o | ForEach-Object { $_.($pl.Veld) })); middelsteNieuw = [int](Get-Middelste @($n | ForEach-Object { $_.($pl.Veld) })) }
    }
    $t = New-Object System.Collections.Generic.List[string]
    $oordeel = ''
    foreach ($naam in @($plat.Keys)) {
        $x = $plat[$naam]
        if ($x.oud -lt $InstaNodig -or $x.nieuw -lt $InstaNodig) {
            $t.Add(('{0}: nog geen oordeel. Nodig zijn {1} clips van elk (nu {2} met de oude en {3} met de nieuwe bewerking{4}).' -f $naam, $InstaNodig, $x.oud, $x.nieuw,
                $(if ($x.oud -and $x.nieuw) { (', middelste {0} tegen {1}' -f $x.middelsteOud, $x.middelsteNieuw) } else { '' })))
            continue
        }
        $mo = [math]::Max(1, $x.middelsteOud); $verh = $x.middelsteNieuw / $mo
        if ($verh -ge 1.25) { $u = 'beter'; $t.Add(('{0}: de nieuwe bewerking loopt beter: middelste clip {1} weergaven tegen {2} met de oude ({3} en {4} clips).' -f $naam, $x.middelsteNieuw, $x.middelsteOud, $x.nieuw, $x.oud)) }
        elseif ($verh -le 0.8) { $u = 'slechter'; $t.Add(('{0}: de nieuwe bewerking loopt slechter: middelste clip {1} weergaven tegen {2} met de oude ({3} en {4} clips).' -f $naam, $x.middelsteNieuw, $x.middelsteOud, $x.nieuw, $x.oud)) }
        else { $u = 'gelijk'; $t.Add(('{0}: oude en nieuwe bewerking lopen ongeveer gelijk: middelste clip {1} tegen {2} ({3} en {4} clips).' -f $naam, $x.middelsteNieuw, $x.middelsteOud, $x.nieuw, $x.oud)) }
        if (-not $oordeel) { $oordeel = $u }
    }
    if (-not $t.Count) { return $null }
    return [ordered]@{ datum = (Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture); oordeel = $oordeel; platforms = $plat; conclusie = $t.ToArray() }
}

# "Bleef kijken": van alle keren dat een clip in beeld kwam, hoe vaak keek iemand verder dan het begin (in %).
function Get-BleefProcent($rows) {
    $v = 0; $e = 0
    foreach ($r in @($rows)) { if ([int]$r.AnViews -gt 0) { $v += [int]$r.AnViews; $e += [int]$r.Engaged } }
    if ($v -le 0) { return -1 }
    return [int][math]::Round(100.0 * $e / $v)
}
function Get-GemProcent($rows) {
    $x = @(@($rows) | Where-Object { [int]$_.AnViews -gt 0 })
    if (-not $x.Count) { return -1 }
    return [int][math]::Round((($x | Measure-Object Procent -Average).Average))
}
# Het uur met de meeste weergaven (minstens 3 clips op dat uur). $null = nog te weinig cijfers.
# Clips die als beste naar de beste posttijd zijn voorgetrokken tellen niet mee (die zouden dat uur mooier maken).
function Get-BesteUur($rows) {
    $best = $null
    foreach ($h in (@($rows) | Where-Object { $_.Uur -ge 0 -and -not $_.Gekozen } | Group-Object Uur)) {
        $avg = [math]::Round((($h.Group | Measure-Object Views -Average).Average), 0)
        if ($h.Count -ge 3 -and (-not $best -or $avg -gt $best.Avg)) { $best = @{ Uur = [int]$h.Name; Avg = $avg } }
    }
    return $best
}
# Zet de beste posttijd (BesteTijd) op de ingestelde posttijd die het dichtst bij het beste uur ligt.
# Geeft die tijd terug, of '' als er nog te weinig cijfers zijn.
function Update-BesteTijd($rows) {
    $best = Get-BesteUur $rows
    if (-not $best) { return '' }
    $tijden = @(@($script:Cfg.Tijden) | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ -match '^\d{1,2}:\d{2}$' })
    if (-not $tijden.Count) { return '' }
    $bt = $tijden | Sort-Object { [math]::Abs((Get-TijdVanDag $_).TotalMinutes - ($best.Uur * 60 + 30)) } | Select-Object -First 1
    Reload-Cfg
    if ([string]$script:Cfg.BesteTijd -ne $bt) { $script:Cfg.BesteTijd = $bt; Save-Cfg }
    return $bt
}

# ---------------------------------------------------------------- leren wat werkt
# De soorten hooktekst die het maken van clips gebruikt (maak-staand.ps1).
$HookSoortNamen = @('vraag', 'schok', 'uitspraak', 'herkenning', 'eigen')
# De clipstijlen van maak-staand.ps1 (reactie, chaos, filmisch; klassiek = de stijl van voor 1.15).
$StijlNamen = @('reactie', 'chaos', 'filmisch', 'klassiek')
# De opmaak van het beeld en de soorten momenten (beeld-opmaak.ps1), met hoe ze in gewone taal heten.
$OpmaakNamen = [ordered]@{ gesplitst = 'webcam boven, spel onder'; heel = 'heel streambeeld'; webcam = 'webcam groot' }
$MomentNamen = [ordered]@{ samen = 'jullie samen op de webcam'; reactie = 'een grote reactie'; gesprek = 'een gesprek'; actie = 'actie in het spel'; gewoon = 'rustig spelen' }
# Pas iets leren als elke groep die meetelt minstens zoveel clips met kijkcijfers heeft.
$LeerMinimum = 5
# Lengtegroepen per soort kanaal: korte clips (gamen, humor, muziek, stream) of langere video's (uitleg, les, vlog).
function Get-Lengtegroep([double]$d) {
    if ((Get-KanaalProfiel).KorteClips) {
        if ($d -lt 15) { return 'korter dan 15 s' } elseif ($d -lt 25) { return '15 tot 25 s' } elseif ($d -le 35) { return '25 tot 35 s' } elseif ($d -le 45) { return '35 tot 45 s' } elseif ($d -le 60) { return '45 tot 60 s' } else { return 'langer dan 60 s' }
    }
    if ($d -lt 30) { return 'korter dan 30 s' } elseif ($d -lt 45) { return '30 tot 45 s' } elseif ($d -le 60) { return '45 tot 60 s' } elseif ($d -le 90) { return '60 tot 90 s' } else { return 'langer dan 90 s' }
}
# Hashtags in een tekst, klein geschreven, zonder de algemene (#shorts, #fyp) en zonder de reclamemelding.
$AlgemeneHashtags = @('shorts', 'short', 'youtubeshorts', 'fyp', 'foryou', 'foryoupage', 'fy', 'viral', 'trending', 'reels', 'adv', 'ad', 'spon', 'sponsored')
function Get-Hashtags([string]$text) {
    return @([regex]::Matches([string]$text, '#(\w+)') | ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() } |
        Where-Object { $AlgemeneHashtags -notcontains $_ } | Select-Object -Unique)
}
# Welke hashtags houden kijkers het best vast? Alleen hashtags met minstens $LeerMinimum video's met kijkcijfers.
# Beste = hoger dan het gemiddelde van het kanaal (maximaal 3).
function Get-HashtagStand($rows) {
    $met = @(@($rows) | Where-Object { [int]$_.AnViews -gt 0 -and @($_.Hashtags | Where-Object { $_ }).Count })
    $per = @{}
    foreach ($r in $met) { foreach ($t in @($r.Hashtags | Where-Object { $_ })) { if (-not $per.ContainsKey([string]$t)) { $per[[string]$t] = New-Object System.Collections.Generic.List[object] }; $per[[string]$t].Add($r) } }
    $groepen = [ordered]@{}
    foreach ($t in @($per.Keys | Sort-Object)) {
        $rijen = $per[$t].ToArray()   # (een List met objecten geeft in PowerShell 7 een fout bij @(...))
        if ($rijen.Count -lt $LeerMinimum) { continue }
        $groepen[$t] = [ordered]@{ clips = $rijen.Count; bleef = (Get-BleefProcent $rijen); views = [int][math]::Round((($rijen | Measure-Object Views -Average).Average)) }
    }
    $gem = Get-BleefProcent $met
    if ($groepen.Count -ge 2) {
        $m = @(foreach ($t in @($groepen.Keys)) { foreach ($r in $per[$t].ToArray()) { foreach ($x in (Leer-Vast $r)) { $x['Groep'] = $t; $x } } })
        # Alleen het effect van de lengte eruit: wat scheelt het als Kliplab er wel en niet voor corrigeert?
        $met1 = Leer-Groepen $m @($groepen.Keys) $VastSpreiding -Lengte; $zonder1 = Leer-Groepen $m @($groepen.Keys) $VastSpreiding
        foreach ($t in @($groepen.Keys)) { $groepen[$t].bleef = Get-EerlijkProcent $groepen[$t].bleef ($met1.groepen[$t].ruw - $zonder1.groepen[$t].ruw) }
    }
    $beste = @(@($groepen.Keys) | Where-Object { [int]$groepen[$_].bleef -gt $gem } | Sort-Object { - [int]$groepen[$_].bleef } | Select-Object -First 3)
    return [ordered]@{ beste = $beste; groepen = $groepen; gemiddeld = $gem; nodig = $LeerMinimum }
}
# "Bleef kijken" eerlijk vergeleken. Een lange clip wordt vanzelf voor een kleiner deel bekeken, en YouTube en Instagram
# meten het anders. Kliplab rekent beide eruit (Leer-ZonderLengte in leren.ps1). Het procent dat je ziet is wat een groep
# zou halen als al je clips even lang waren.
$VastSpreiding = 0.35
function Get-EerlijkProcent([double]$gemiddeld, [double]$verschil) { return [int][math]::Round([math]::Max(0.0, [math]::Min(100.0, $gemiddeld * [math]::Exp($verschil)))) }
function Get-EerlijkeBleef($rows, [string]$veld) {
    $met = @(@($rows) | Where-Object { [int]$_.AnViews -gt 0 -and [string]$_.$veld }); $uit = @{}
    $namen = @($met | ForEach-Object { [string]$_.$veld } | Sort-Object -Unique); if (-not $namen.Count) { return $uit }
    $gem = Get-BleefProcent $met
    $l = Leer-Groepen (Leer-Metingen $met $veld { param($r) Leer-Vast $r }) $namen $VastSpreiding -Lengte
    # Zo verschoven dat alle clips samen weer op het echte gemiddelde uitkomen.
    $som = 0.0; $tel = 0; foreach ($g in @($met | Group-Object $veld)) { $som += $g.Count * [math]::Exp($l.groepen[[string]$g.Name].ruw); $tel += $g.Count }
    foreach ($n in $namen) { $uit[$n] = Get-EerlijkProcent ($gem * $tel / $som) $l.groepen[$n].ruw }
    return $uit
}
# Per groep (bijv. per soort hook): aantal clips met kijkcijfers en hoeveel procent bleef kijken, zonder het effect van de lengte.
# Beste pas als minstens 2 groepen elk $LeerMinimum clips hebben en het verschil waarschijnlijk geen toeval is.
# Wijzen de doorkliks zelf een winnaar aan ($door, doorkliks.ps1), dan gaat die voor: op = 'stream'.
function Get-Leerstand($rows, [string]$veld, [string[]]$alleen = @(), $door = $null) {
    $met = @(@($rows) | Where-Object { [int]$_.AnViews -gt 0 -and [string]$_.$veld -and (-not $alleen.Count -or $alleen -contains [string]$_.$veld) })
    $eerlijk = Get-EerlijkeBleef $met $veld
    $groepen = [ordered]@{}
    foreach ($g in ($met | Group-Object $veld | Sort-Object Name)) { $groepen[[string]$g.Name] = [ordered]@{ clips = $g.Count; bleef = $eerlijk[[string]$g.Name] } }
    $genoeg = @($groepen.Keys | Where-Object { $groepen[$_].clips -ge $LeerMinimum })
    $beste = ''; $op = 'kijken'
    if ($genoeg.Count -ge 2) {
        $m = Leer-Metingen @($met | Where-Object { $genoeg -contains [string]$_.$veld }) $veld { param($r) Leer-Vast $r }
        $l = Leer-Groepen $m $genoeg $VastSpreiding -Lengte; if ($l.kans -ge $LeerZeker) { $beste = [string]$l.beste }
        $d = Leer-Doel $met $veld $genoeg $door
        if ($d) { $beste = [string]$d.beste; $op = 'stream' }
    }
    return [ordered]@{ beste = $beste; op = $op; groepen = $groepen; nodig = $LeerMinimum; vergeleken = $genoeg.Count }
}
# Hoeveel seconden keek men gemiddeld? YouTube en Instagram samen, elke weergave telt even zwaar. -1 = onbekend.
function Get-KijkSeconden($rows) {
    $som = 0.0; $v = 0
    foreach ($r in @($rows)) { if ([int]$r.KijkViews -gt 0) { $som += [double]$r.KijkSom; $v += [int]$r.KijkViews } }
    if ($v -le 0) { return -1 }
    return [math]::Round($som / $v, 1)
}
# Lengtegroepen van kort naar lang ("korter dan" vooraan, "langer dan" achteraan).
function Sort-Lengtegroepen($groepen) {
    return @(@($groepen) | Sort-Object { $n = [string]$_.Name; if ($n -like 'korter*') { 0 } elseif ($n -like 'langer*') { 999 } else { [int]([regex]::Match($n, '\d+').Value) } })
}
# Welke lengte loopt het best? Niet op "bleef kijken": een korte clip wordt vanzelf voor een groter deel bekeken, dus
# dan wint kort altijd. Ook niet op seconden: dan wint lang. Wel op weergaven, per platform gedeeld door de middelste
# clip van dat platform (een clip die maar op een van de twee staat, telt zo eerlijk mee).
# Alleen clips van $InstaMinDagen dagen of ouder. Beste pas bij $InstaNodig clips per lengte, en als het verschil met
# de andere lengtes minstens een kwart is en groter dan toeval (zelfde regel als Get-InstaConclusie).
function Get-LengteStand($rows) {
    $rijen = @(@($rows) | Where-Object { [string]$_.Lengte -and [double]$_.Oud -ge $InstaMinDagen -and ([int]$_.Views -gt 0 -or [int]$_.IgViews -gt 0) })
    $mid = @{}
    foreach ($veld in 'Views', 'IgViews') { $mid[$veld] = Get-Middelste @($rijen | Where-Object { [int]$_.$veld -gt 0 } | ForEach-Object { $_.$veld }) }
    $groepen = [ordered]@{}; $waarden = @{}
    foreach ($g in (Sort-Lengtegroepen @($rijen | Group-Object Lengte))) {
        $naam = [string]$g.Name
        $waarden[$naam] = @($g.Group | ForEach-Object {
            $rij = $_; $l = @(foreach ($veld in 'Views', 'IgViews') { if ([int]$rij.$veld -gt 0) { [math]::Log([double]$rij.$veld / $mid[$veld]) } })
            ($l | Measure-Object -Average).Average })
        $groepen[$naam] = [ordered]@{ clips = $g.Count; seconden = (Get-KijkSeconden $g.Group); keer = 0.0 }
    }
    $genoeg = @($groepen.Keys | Where-Object { $groepen[$_].clips -ge $InstaNodig })
    $stand = { param($x) $gem = ($x | Measure-Object -Average).Average; $som = 0.0; foreach ($y in $x) { $som += ($y - $gem) * ($y - $gem) }; @{ Gem = $gem; Fout2 = $som / ($x.Count - 1) / $x.Count } }
    $beste = ''
    if ($genoeg.Count -ge 2) {
        foreach ($naam in $genoeg) {
            $a = & $stand $waarden[$naam]; $b = & $stand @($genoeg | Where-Object { $_ -ne $naam } | ForEach-Object { $waarden[$_] })
            $groepen[$naam].keer = [math]::Round([math]::Exp($a.Gem - $b.Gem), 2)
            $duidelijk = ($a.Gem - $b.Gem) -ge 2 * [math]::Sqrt($a.Fout2 + $b.Fout2)
            if ($duidelijk -and $groepen[$naam].keer -ge 1.25 -and (-not $beste -or $groepen[$naam].keer -gt $groepen[$beste].keer)) { $beste = $naam }
        }
    }
    return [ordered]@{ beste = $beste; groepen = $groepen; nodig = $InstaNodig; vergeleken = $genoeg.Count }
}
# Leert uit de cijfers welke soort hooktekst en zoom kijkers het best vasthouden en welke lengte het best loopt, en bewaart dat in
# geleerd.json. Het maken van clips leest dat en kiest dan vaker wat werkt (en blijft af en toe iets anders proberen).
function Update-Geleerd($rows, $publiek = $null) {
    $door = Get-Doorkliks; if (-not (Door-Genoeg $door)) { $doorNu = $null } else { $doorNu = $door }
    $g = [ordered]@{
        datum = (Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
        clips = @(@($rows) | Where-Object { [int]$_.AnViews -gt 0 }).Count
        hooksoort = (Get-Leerstand $rows 'Hooksoort' $HookSoortNamen $doorNu)
        zoom = (Get-Leerstand $rows 'Zoom' @() $doorNu)
        lengte = (Get-LengteStand $rows)
        stijl = (Get-Leerstand $rows 'Stijl' $StijlNamen $doorNu)
        opmaak = (Get-Leerstand $rows 'Opmaak' @($OpmaakNamen.Keys) $doorNu)
        hashtags = (Get-HashtagStand $rows)
        soort = (Get-KanaalProfiel).Onderwerp
        slim = (Leer-Alles $rows $doorNu)                # opening, hooktekst, momenten en signalen (leren.ps1)
        kijkgedrag = (Leer-Kijkgedrag $rows)     # hoe lang kijken ze, en waar gaat het mis
        stream = (Door-Verslag $door $rows)      # welke clips brengen mensen naar je stream (doorkliks.ps1)
    }
    # Per game de beste clipstijl (alleen games met genoeg clips per stijl); maak-staand gebruikt die voor die game.
    $perGame = [ordered]@{}
    foreach ($gg in (@($rows) | Where-Object { [string]$_.Game } | Group-Object Game)) {
        $ls = Get-Leerstand $gg.Group 'Stijl' $StijlNamen
        if ($ls.beste) { $perGame[[string]$gg.Name] = $ls.beste }
    }
    $g.stijl['games'] = $perGame
    # Per soort moment de beste opmaak (alleen momenten met genoeg clips per opmaak); maak-staand kiest daarmee.
    $perMoment = [ordered]@{}
    foreach ($mg in (@($rows) | Where-Object { [string]$_.Moment } | Group-Object Moment)) {
        $ls = Get-Leerstand $mg.Group 'Opmaak' @($OpmaakNamen.Keys)
        if ($ls.beste) { $perMoment[[string]$mg.Name] = $ls.beste }
    }
    $g.opmaak['momenten'] = $perMoment
    try {
        # De populaire Shorts (Update-Trends) staan ook in geleerd.json: die laten staan.
        $oud = Lees-GeleerdBestand
        if ($oud -and $oud.trends) { $g['trends'] = $oud.trends }
        # Instagram: de nieuwe conclusie, of (cijfers ophalen lukte nu niet) de vorige.
        $ic = Get-InstaConclusie $rows
        if ($ic) { $g['instagram'] = $ic } elseif ($oud -and $oud.instagram) { $g['instagram'] = $oud.instagram }
        # Oude tegen nieuwe bewerking: de nieuwe vergelijking, of (geen cijfers nu) de vorige.
        $bv = Get-BewerkingVergelijking $rows
        if ($bv) { $g['bewerking'] = $bv } elseif ($oud -and $oud.bewerking) { $g['bewerking'] = $oud.bewerking }
        # Wie er kijkt wordt niet elke keer opgehaald: anders de vorige keer.
        if ($publiek) { $g['publiek'] = $publiek } elseif ($oud -and $oud.publiek) { $g['publiek'] = $oud.publiek }
        Save-GeleerdBestand $g
    } catch { Write-Log ('Geleerd bewaren lukte niet: ' + $_.Exception.Message) }
    return $g
}
# Waarom is deze groep de beste?
function Get-GeleerdWaarom($st) {
    if ([string]$st.op -eq 'stream') { return 'brengt de meeste mensen naar je stream (schatting)' }
    return ('houdt kijkers het best vast ({0}% bleef kijken, bij gelijke lengte)' -f $st.groepen[$st.beste].bleef)
}
# Wat Kliplab geleerd heeft, in gewone taal (voor het weekrapport, de cijfers en de telefoon).
function Format-Geleerd($g) {
    $regels = New-Object System.Collections.Generic.List[string]
    if (-not $g) { return $regels }
    # Hooktekst en zoom horen bij clips die Kliplab zelf knipt; bij eigen video's (bijvoorbeeld uitleg) niet.
    $prof = Get-KanaalProfiel
    if ($prof.Clips) {
        $h = $g.hooksoort; $sl = $g.slim
        if ($g.stream) { foreach ($r in @($g.stream.regels)) { $regels.Add($r) } }
        if ($sl) { foreach ($r in @(Leer-Tekst $sl)) { $regels.Add($r) } }
        # Zijn er cijfers over de eerste 3 seconden, dan kiest Kliplab de hooktekst daarop (de regel staat dan hierboven).
        if ($sl -and [int]$sl.hook.metingen -gt 0) { }
        elseif ($h.beste) { $regels.Add(('Hooktekst: de soort "{0}" {1}. Kliplab gebruikt die nu bij ongeveer 3 van de 4 clips.' -f $h.beste, (Get-GeleerdWaarom $h))) }
        elseif ($h.vergeleken -ge 2) { $regels.Add('Hooktekst: geen soort houdt kijkers duidelijk beter vast. Kliplab blijft wisselen.') }
        else {
            $nu = @($h.groepen.Keys | ForEach-Object { $_ + ' ' + $h.groepen[$_].clips }) -join ', '
            $regels.Add(('Hooktekst: Kliplab wisselt nog tussen 4 soorten. Nodig: per soort {0} clips met cijfers{1}.' -f $h.nodig, $(if ($nu) { ' (nu: ' + $nu + ')' } else { '' })))
        }
        $z = $g.zoom
        if ($z.beste -and $z.op -eq 'stream') { $regels.Add(('Zoom: clips {0} brengen de meeste mensen naar je stream (schatting). Kliplab maakt er daar meer van.' -f $z.beste)) }
        elseif ($z.beste) {
            if ($z.beste -eq 'zonder zoom') { $regels.Add(('Zoom: clips zonder zoom houden kijkers beter vast ({0}% tegen {1}%). Kliplab zoomt nu nog maar bij 1 van de 5 clips.' -f $z.groepen['zonder zoom'].bleef, $z.groepen['met zoom'].bleef)) }
            else { $regels.Add(('Zoom: clips met zoom houden kijkers beter vast ({0}% tegen {1}%). Kliplab blijft zoomen.' -f $z.groepen['met zoom'].bleef, $z.groepen['zonder zoom'].bleef)) }
        } elseif ($z.vergeleken -ge 2) { $regels.Add('Zoom: met of zonder zoom maakt geen duidelijk verschil. Kliplab blijft meestal zoomen.') }
        else { $regels.Add(('Zoom: nog te weinig clips om te vergelijken (nodig: {0} met en {0} zonder zoom).' -f $z.nodig)) }
    }
    $st = $g.stijl; if (-not $prof.Clips) { $st = $null }
    if ($st -and $st.beste) {
        $regels.Add(('Clipstijl: "{0}" {1}. Kliplab gebruikt die nu bij ongeveer 3 van de 4 clips (bij automatisch).' -f $st.beste, (Get-GeleerdWaarom $st)))
        foreach ($k in @($st.games.Keys)) { $regels.Add(('Clipstijl bij {0}: "{1}" werkt het best.' -f $k, $st.games[$k])) }
    } elseif ($st -and $st.vergeleken -ge 2) { $regels.Add('Clipstijl: geen stijl houdt kijkers duidelijk beter vast. Kliplab kiest per game en blijft afwisselen.')
    } elseif ($st) {
        $nu = @($st.groepen.Keys | ForEach-Object { $_ + ' ' + $st.groepen[$_].clips }) -join ', '
        $regels.Add(('Clipstijl: Kliplab kiest nog per game en probeert af en toe een andere stijl. Nodig: per stijl {0} clips met cijfers{1}.' -f $st.nodig, $(if ($nu) { ' (nu: ' + $nu + ')' } else { '' })))
    }
    $op = $g.opmaak; if (-not $prof.Clips) { $op = $null }
    if ($op -and ($op.beste -or @($op.momenten.Keys).Count)) {
        if ($op.beste) { $regels.Add(('Opmaak: "{0}" {1}. Kliplab kiest die vaker als hij bij het moment past.' -f $OpmaakNamen[$op.beste], (Get-GeleerdWaarom $op))) }
        foreach ($k in @($op.momenten.Keys)) { $regels.Add(('Opmaak bij {0}: "{1}" werkt het best.' -f $MomentNamen[$k], $OpmaakNamen[$op.momenten[$k]])) }
    } elseif ($op -and $op.vergeleken -ge 2) { $regels.Add('Opmaak: geen opmaak houdt kijkers duidelijk beter vast. Kliplab kijkt per moment wat past en wisselt af.')
    } elseif ($op) {
        $nu = @($op.groepen.Keys | ForEach-Object { $OpmaakNamen[$_] + ' ' + $op.groepen[$_].clips }) -join ', '
        $regels.Add(('Opmaak: Kliplab kijkt per moment welke opmaak past en wisselt af. Nodig: per opmaak {0} clips met cijfers{1}.' -f $op.nodig, $(if ($nu) { ' (nu: ' + $nu + ')' } else { '' })))
    }
    $wat = $(if ($prof.Clips) { 'clips' } else { 'video''s' })
    $l = $g.lengte
    if ($l.beste) {
        $x = $l.groepen[$l.beste]; $nl = [Globalization.CultureInfo]'nl-NL'
        $regels.Add(('Lengte: {0} van {1} halen de meeste weergaven, {2} keer zoveel als je andere lengtes ({3} {0}{4}). {5}' -f $wat, $l.beste, ([double]$x.keer).ToString('0.0', $nl), $x.clips,
            $(if ($x.seconden -gt 0) { ', gemiddeld ' + ([double]$x.seconden).ToString('0.#', $nl) + ' s bekeken' } else { '' }),
            $(if ($prof.Clips) { 'De langste clip stel je in bij Viraal > Clip-recept.' } else { 'Maak je volgende video''s ongeveer zo lang.' })))
    } elseif ($l.vergeleken -ge 2) { $regels.Add(('Lengte: geen lengte loopt duidelijk beter dan de andere. Je hoeft de lengte van je {0} niet te veranderen.' -f $wat)) }
    else { $regels.Add(('Lengte: nog te weinig {0} om lengtes te vergelijken (nodig: {1} per lengte van {2} dagen of ouder, bij minstens 2 lengtes).' -f $wat, $l.nodig, $InstaMinDagen)) }
    $ht = $g.hashtags
    if ($ht -and @($ht.beste).Count) {
        $delen = @(@($ht.beste) | ForEach-Object { '#' + $_ + ' (' + $ht.groepen[$_].bleef + '%)' })
        $regels.Add(('Hashtags: {0} houden kijkers beter vast dan gemiddeld ({1}%). Gebruik ze vaker.' -f ($delen -join ', '), $ht.gemiddeld))
    } elseif ($ht) { $regels.Add(('Hashtags: nog geen hashtag die er duidelijk uitspringt (Kliplab vergelijkt hashtags vanaf {0} {1} per hashtag).' -f $ht.nodig, $wat)) }
    return $regels
}

# ---------------------------------------------------------------- leren van populaire Shorts van jouw games
# Alleen openbare gegevens via de YouTube-API: titel, lengte en aantal weergaven. Kliplab downloadt geen video's van anderen.
$TrendDagen = 14          # Shorts van de afgelopen 2 weken
$TrendGames = 3           # de games waar je het meest van post
$TrendVoorbeelden = 8     # zoveel titels bewaren per game
function ConvertFrom-IsoDuur([string]$d) {
    $m = [regex]::Match($d, '^P(?:(\d+)D)?T?(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$')
    if (-not $m.Success -or -not $d -or $d -eq 'P' -or $d -eq 'PT') { return -1 }
    $s = 0
    if ($m.Groups[1].Success) { $s += 86400 * [int]$m.Groups[1].Value }
    if ($m.Groups[2].Success) { $s += 3600 * [int]$m.Groups[2].Value }
    if ($m.Groups[3].Success) { $s += 60 * [int]$m.Groups[3].Value }
    if ($m.Groups[4].Success) { $s += [int]$m.Groups[4].Value }
    return $s
}
# De games waar je het meest clips van post (uit je eigen geposte clips). Een kanaal zonder games (nieuws, eten,
# een bedrijf): de hashtags die je het meest gebruikt, zodat Kliplab per onderwerp kan kijken wat populair is.
function Get-TrendGames($rows) {
    $games = @(@($rows) | Where-Object { [string]$_.Game } | Group-Object Game | Sort-Object @{ Expression = 'Count'; Descending = $true }, Name |
        Select-Object -First $TrendGames | ForEach-Object { [string]$_.Name })
    if ($games.Count) { return $games }
    return @(@($rows) | ForEach-Object { @($_.Hashtags) } | Where-Object { $_ } | Group-Object | Where-Object { $_.Count -ge 2 } |
        Sort-Object @{ Expression = 'Count'; Descending = $true }, Name | Select-Object -First $TrendGames | ForEach-Object { '#' + [string]$_.Name })
}
# De best bekeken Shorts over een game van de afgelopen 2 weken (titel, weergaven, lengte, kanaal).
function Get-PopulaireShorts([string]$token, [string]$game) {
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $na = (Get-Date).ToUniversalTime().AddDays(-$TrendDagen).ToString('yyyy-MM-ddTHH:mm:ssZ', $inv)
    $u = 'https://www.googleapis.com/youtube/v3/search?part=snippet&type=video&videoDuration=short&order=viewCount&maxResults=25&publishedAfter=' +
        [uri]::EscapeDataString($na) + '&q=' + [uri]::EscapeDataString($game + ' #shorts')
    $s = Invoke-RestMethod -TimeoutSec 60 -Uri $u -Headers @{ Authorization = "Bearer $token" }
    $ids = @(@($s.items) | ForEach-Object { [string]$_.id.videoId } | Where-Object { $_ })
    if (-not $ids.Count) { return @() }
    $v = Invoke-RestMethod -TimeoutSec 60 -Uri ('https://www.googleapis.com/youtube/v3/videos?part=snippet,statistics,contentDetails&id=' + ($ids -join ',')) -Headers @{ Authorization = "Bearer $token" }
    $uit = @(@($v.items) | ForEach-Object {
        [pscustomobject]@{ Titel = (Repair-Utf8 ([string]$_.snippet.title)); Kanaal = (Repair-Utf8 ([string]$_.snippet.channelTitle))
            Views = [int64]$_.statistics.viewCount; Duur = (ConvertFrom-IsoDuur ([string]$_.contentDetails.duration)) }
    } | Where-Object { $_.Titel -and $_.Duur -gt 0 -and $_.Duur -le 180 })
    return @($uit | Sort-Object Views -Descending)
}
# Wat opvalt aan de populaire Shorts: de meest bekeken titels en de gewone lengte (mediaan).
function Get-TrendSamenvatting([string]$game, $shorts) {
    $shorts = @($shorts | Sort-Object Views -Descending)
    $duren = @($shorts | Select-Object -First 10 | ForEach-Object { [int]$_.Duur } | Sort-Object)
    $med = 0; if ($duren.Count) { $med = $duren[[int][math]::Floor(($duren.Count - 1) / 2)] }
    return [ordered]@{
        datum = (Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
        shorts = $shorts.Count; lengte = $med
        voorbeelden = @($shorts | Select-Object -First $TrendVoorbeelden | ForEach-Object { [ordered]@{ titel = $_.Titel; views = $_.Views; duur = $_.Duur } })
    }
}
function Lees-GeleerdBestand {
    try { if (Test-Path -LiteralPath $GeleerdFile) { return (Get-Content -LiteralPath $GeleerdFile -Raw -Encoding UTF8 | ConvertFrom-Json) } } catch { }
    return $null
}
function Save-GeleerdBestand($g) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $GeleerdFile) | Out-Null
    [IO.File]::WriteAllText($GeleerdFile, (([pscustomobject]$g) | ConvertTo-Json -Depth 8), (New-Object System.Text.UTF8Encoding($false)))
}
# Haalt per game (de 3 waar je het meest van post) de populaire Shorts op en bewaart wat opvalt in geleerd.json.
# Het maken van clips geeft die titels aan Claude mee als voorbeeld voor de hooktekst.
function Update-Trends($rows, [string]$token = '') {
    $games = @(Get-TrendGames $rows)
    if (-not $games.Count) { return $null }
    if (-not $token) { $token = Get-AccessToken }
    $trends = [ordered]@{}
    foreach ($game in $games) {
        try {
            $sh = @(Get-PopulaireShorts $token $game)
            if ($sh.Count) { $trends[$game] = Get-TrendSamenvatting $game $sh }
        } catch { Write-Log ('Populaire Shorts van ' + $game + ' ophalen lukte niet: ' + $_.Exception.Message) }
    }
    if (-not $trends.Count) { return $null }
    try {
        $g = Lees-GeleerdBestand
        if (-not $g) { $g = [pscustomobject]@{} }
        Set-Prop $g 'trends' ([pscustomobject]$trends)
        Save-GeleerdBestand $g
    } catch { Write-Log ('Populaire Shorts bewaren lukte niet: ' + $_.Exception.Message) }
    return $trends
}
function Format-Aantal([int64]$n) {
    if ($n -ge 1000000) { return ([math]::Round($n / 1000000.0, 1).ToString([Globalization.CultureInfo]'nl-NL') + ' mln') }
    if ($n -ge 1000) { return ([math]::Round($n / 1000.0).ToString() + 'k') }
    return [string]$n
}
# Wat Kliplab weet over populaire Shorts van jouw games, in gewone taal.
function Format-Trends($trends) {
    $regels = New-Object System.Collections.Generic.List[string]
    if (-not $trends) { return $regels }
    foreach ($p in @($trends.PSObject.Properties)) {
        $t = $p.Value
        $regels.Add(('{0}: de best bekeken Shorts van de afgelopen 2 weken zijn meestal {1} seconden.' -f $p.Name, $t.lengte))
        foreach ($v in @($t.voorbeelden | Select-Object -First 3)) { $regels.Add(('  "{0}" ({1} weergaven)' -f $v.titel, (Format-Aantal ([int64]$v.views)))) }
    }
    return $regels
}

function Add-Vergelijking($sb, [string]$kop, $rows, [string]$veld) {
    $groepen = @(@($rows) | Where-Object { [int]$_.AnViews -gt 0 -and [string]$_.$veld } | Group-Object $veld | Sort-Object Name)
    if ($groepen.Count -lt 1) { return $null }
    [void]$sb.AppendLine(); [void]$sb.AppendLine($kop)
    $beste = $null; $eerlijk = Get-EerlijkeBleef $rows $veld
    foreach ($g in $groepen) {
        $b = $eerlijk[[string]$g.Name]; $p = Get-GemProcent $g.Group
        $v = [math]::Round((($g.Group | Measure-Object Views -Average).Average), 0)
        [void]$sb.AppendLine(('  {0}: {1}% bleef kijken, {2}% bekeken, {3} weergaven ({4} clips)' -f $g.Name, $b, $p, $v, $g.Count))
        if ($g.Count -ge 3 -and (-not $beste -or $b -gt $beste.Bleef)) { $beste = @{ Naam = $g.Name; Bleef = $b; Aantal = $g.Count } }
    }
    if ($groepen.Count -lt 2) { return $null }
    return $beste
}

# Per lengte: gekeken seconden en weergaven. Bewust geen "bleef kijken": dat is bij korte clips vanzelf hoger.
function Add-LengteCijfers($sb, $rows) {
    $groepen = @(Sort-Lengtegroepen @(@($rows) | Where-Object { [string]$_.Lengte -and ([int]$_.Views -gt 0 -or [int]$_.IgViews -gt 0) } | Group-Object Lengte))
    if (-not $groepen.Count) { return }
    [void]$sb.AppendLine(); [void]$sb.AppendLine('Lengte van de clip:')
    foreach ($g in $groepen) {
        $sec = Get-KijkSeconden $g.Group; $delen = @()
        if ($sec -gt 0) { $delen += ('gemiddeld {0} s bekeken' -f ([double]$sec).ToString('0.#', [Globalization.CultureInfo]'nl-NL')) }
        foreach ($pl in @(@{ Naam = 'YouTube'; Veld = 'Views' }, @{ Naam = 'Instagram'; Veld = 'IgViews' })) {
            $v = @($g.Group | Where-Object { [int]$_.($pl.Veld) -gt 0 } | ForEach-Object { $_.($pl.Veld) })
            if ($v.Count) { $delen += ('middelste clip op {0} {1} weergaven' -f $pl.Naam, [int](Get-Middelste $v)) }
        }
        [void]$sb.AppendLine(('  {0}: {1} ({2} clips)' -f $g.Name, ($delen -join ', '), $g.Count))
    }
}

function Format-Stats($rows) {
    if (-not $rows -or -not @($rows).Count) { return ('Nog geen cijfers: er zijn nog geen clips met ' + $MerkDe + ' gepost.') }
    $rows = @($rows)
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine((('Cijfers van {0} clips die met ' + $MerkDe + ' zijn gepost:') -f $rows.Count))
    $ic = Get-InstaConclusie $rows
    if ($ic) {
        [void]$sb.AppendLine(); [void]$sb.AppendLine('Conclusie Instagram:')
        foreach ($r in $ic.conclusie) { [void]$sb.AppendLine('  ' + $r) }
    }
    $bv = Get-BewerkingVergelijking $rows
    if ($bv) {
        [void]$sb.AppendLine(); [void]$sb.AppendLine('Oude tegen nieuwe bewerking (Kliplab 1.22 en later):')
        foreach ($r in $bv.conclusie) { [void]$sb.AppendLine('  ' + $r) }
    }
    $gel = Update-Geleerd $rows
    if (@($gel.kijkgedrag.regels).Count) {
        [void]$sb.AppendLine(); [void]$sb.AppendLine('Hoe lang kijken ze?')
        foreach ($r in $gel.kijkgedrag.regels) { [void]$sb.AppendLine('  ' + $r) }
        if (@($gel.kijkgedrag.clips).Count) { [void]$sb.AppendLine('  Je laatste clips:') }
        foreach ($c in $gel.kijkgedrag.clips) { [void]$sb.AppendLine(('    {0} ({1}): {2}' -f $c.titel, $c.platform, $c.tekst)) }
    }
    if ($gel['publiek'] -and @($gel.publiek.regels).Count) {
        [void]$sb.AppendLine(); [void]$sb.AppendLine('Wie kijkt er?')
        foreach ($r in $gel.publiek.regels) { [void]$sb.AppendLine('  ' + $r) }
    }
    $advies = New-Object System.Collections.Generic.List[string]
    $metAn = @($rows | Where-Object { [int]$_.AnViews -gt 0 })
    if ($metAn.Count) {
        $ig = @($rows | Where-Object { [int]$_.IgViews -gt 0 })
        [void]$sb.AppendLine(); [void]$sb.AppendLine(('Houden je clips kijkers vast? ({0}, cijfers lopen 1 a 2 dagen achter)' -f $(if ($ig.Count) { 'YouTube en Instagram samen' } else { 'YouTube' })))
        if ($ig.Count) {
            $igv = ($ig | Measure-Object IgViews -Sum).Sum; $igk = [math]::Round((($ig | Measure-Object IgKijk -Average).Average), 1)
            [void]$sb.AppendLine(('  Instagram: {0} weergaven op {1} Reels, gemiddeld {2} s bekeken (bleef kijken is daar geschat uit de kijktijd)' -f $igv, $ig.Count, $igk.ToString([Globalization.CultureInfo]'nl-NL')))
        }
        [void]$sb.AppendLine(('  Bleef kijken: {0}%   (van alle keren dat een clip in beeld kwam, keek men zo vaak verder dan het begin)' -f (Get-BleefProcent $metAn)))
        [void]$sb.AppendLine('  Hieronder is "bleef kijken" omgerekend naar clips van gelijke lengte: lange clips worden vanzelf voor een kleiner deel bekeken.')
        [void]$sb.AppendLine(('  Gemiddeld bekeken: {0}% van de clip' -f (Get-GemProcent $metAn)))
        $d = ($metAn | Measure-Object Delen -Sum).Sum; $ab = ($metAn | Measure-Object Abonnees -Sum).Sum
        [void]$sb.AppendLine(('  Gedeeld: {0} keer   Nieuwe abonnees: {1}' -f $d, $ab))
        $s1 = Add-Vergelijking $sb 'Per soort moment:' $rows 'Soort'
        if ($s1) { $advies.Add(('"{0}" houdt kijkers het best vast ({1}% bleef kijken). Daar mogen er meer van.' -f $s1.Naam, $s1.Bleef)) }
        $s2 = Add-Vergelijking $sb 'Per viraal-score (klopt de score?):' $rows 'Label'
        $s3 = Add-Vergelijking $sb 'Begin van de clip:' $rows 'Start'
        if ($s3) { $advies.Add(('Clips met "{0}" houden kijkers het best vast ({1}%).' -f $s3.Naam, $s3.Bleef)) }
        $s4 = Add-Vergelijking $sb 'Ondertitels:' $rows 'Ondertitels'
        [void](Add-Vergelijking $sb 'Soort hooktekst:' $rows 'Hooksoort')
        [void](Add-Vergelijking $sb 'Zoom op het hoogtepunt:' $rows 'Zoom')
        Add-LengteCijfers $sb $rows
        $top = @($metAn | Where-Object { $_.Label -eq 'Top' }); $zwak = @($metAn | Where-Object { $_.Label -eq 'Zwak' }); $lb = Get-EerlijkeBleef $metAn 'Label'
        if ($top.Count -ge 3 -and $zwak.Count -ge 3 -and $lb['Zwak'] -ge $lb['Top']) {
            $advies.Add('Zwakke clips doen het niet slechter dan Top-clips: zet de minimale viraal-score lager (Instellingen).')
        }
    } elseif ($script:AnalyticsFout) {
        [void]$sb.AppendLine(); [void]$sb.AppendLine('Kijkduur per clip: ' + $script:AnalyticsFout)
    }
    if ($script:InstaFout) { [void]$sb.AppendLine(); [void]$sb.AppendLine('Instagram-cijfers: ' + $script:InstaFout) }
    $prof = Get-KanaalProfiel
    if ($prof.Games -or @($rows | Where-Object { [string]$_.Game }).Count) {
        [void]$sb.AppendLine(); [void]$sb.AppendLine('Gemiddeld aantal weergaven per game:')
        foreach ($g in ($rows | Group-Object Game | Sort-Object Name)) {
            $avg = [math]::Round((($g.Group | Measure-Object Views -Average).Average), 0)
            $b = Get-BleefProcent $g.Group
            [void]$sb.AppendLine(('  {0}: {1} ({2} clips){3}' -f $(if ($g.Name) { $g.Name } else { 'onbekend' }), $avg, $g.Count, $(if ($b -ge 0) { ', ' + $b + '% bleef kijken' } else { '' })))
        }
    }
    # Per hashtag (vaker gebruikte hashtags): zo zie je welke onderwerpen het best werken.
    $ht = Get-HashtagStand $rows
    $htMeest = @(@($ht.groepen.Keys) | Sort-Object { - [int]$ht.groepen[$_].clips } | Select-Object -First 8)
    if ($htMeest.Count) {
        [void]$sb.AppendLine(); [void]$sb.AppendLine(('Per hashtag (minstens {0} video''s, gemiddeld bleef {1}% kijken):' -f $ht.nodig, $ht.gemiddeld))
        foreach ($t in $htMeest) { [void]$sb.AppendLine(('  #{0}: {1}% bleef kijken, {2} weergaven ({3} video''s)' -f $t, $ht.groepen[$t].bleef, $ht.groepen[$t].views, $ht.groepen[$t].clips)) }
    }
    [void]$sb.AppendLine(); [void]$sb.AppendLine('Gemiddeld per posttijd (zonder de clips die als beste zijn voorgetrokken):')
    foreach ($h in ($rows | Where-Object { $_.Uur -ge 0 -and -not $_.Gekozen } | Group-Object Uur | Sort-Object { [int]$_.Name })) {
        $avg = [math]::Round((($h.Group | Measure-Object Views -Average).Average), 0)
        [void]$sb.AppendLine(('  rond {0}:00 uur: {1} ({2} clips)' -f $h.Name, $avg, $h.Count))
    }
    $best = Get-BesteUur $rows
    [void]$sb.AppendLine(); [void]$sb.AppendLine('Best bekeken:')
    foreach ($r in ($rows | Sort-Object Views -Descending | Select-Object -First 5)) {
        $b = ''; if ([int]$r.AnViews -gt 0) { $b = ('  ({0}% bleef kijken)' -f [int][math]::Round(100.0 * $r.Engaged / $r.AnViews)) }
        [void]$sb.AppendLine(('  {0} weergaven  -  {1}{2}' -f $r.Views, $r.Titel, $b))
    }
    [void]$sb.AppendLine()
    if ($best) {
        [void]$sb.AppendLine(('Advies: rond {0}:00 uur doen je clips het best (gemiddeld {1} weergaven).' -f $best.Uur, $best.Avg))
        $bt = Get-BesteTijd; if ($bt) { [void]$sb.AppendLine(('  De clip met de hoogste viraal-score gaat daarom om ' + $bt + '.')) }
    }
    else { [void]$sb.AppendLine('Advies volgt zodra er per posttijd minstens 3 clips zijn (na ongeveer een week automatisch posten).') }
    foreach ($a in $advies) { [void]$sb.AppendLine('  ' + $a) }
    $geleerd = @(Format-Geleerd $gel)
    if ($geleerd.Count) {
        [void]$sb.AppendLine(); [void]$sb.AppendLine('Wat Kliplab hiervan leert (gebruikt bij de volgende clips):')
        foreach ($r in $geleerd) { [void]$sb.AppendLine('  ' + $r) }
    }
    $gb = Lees-GeleerdBestand
    $tr = @(); if ($gb -and $gb.trends) { $tr = @(Format-Trends $gb.trends) }
    if ($tr.Count) {
        $kop = $(if ($prof.Games) { 'Populaire Shorts van jouw games (Kliplab gebruikt deze titels als voorbeeld voor de hooktekst):' } else { 'Populaire Shorts over jouw onderwerpen (als voorbeeld voor titels en lengte):' })
        [void]$sb.AppendLine(); [void]$sb.AppendLine($kop)
        foreach ($r in $tr) { [void]$sb.AppendLine('  ' + $r) }
    }
    return $sb.ToString()
}

# ---------------------------------------------------------------- op weg naar het YouTube-partnerprogramma
# Voor kanalen met "geld via het platform" als doel. Drempels voor nieuwe kanalen (advertentie-inkomsten):
# 1.000 abonnees en 4.000 kijkuren in 12 maanden of 10 mln Shorts-weergaven in 90 dagen; vanaf 1 februari 2027
# 8.000 kijkuren of 20 mln Shorts-weergaven. YouTube telt alleen geldige openbare weergaven: dit is dus een schatting.
function Get-YppDrempels([datetime]$nu = (Get-Date)) {
    if ($nu -ge [datetime]::new(2027, 2, 1)) { return @{ Abonnees = 1000; Uren = 8000; Shorts = 20000000; Vanaf = '' } }
    return @{ Abonnees = 1000; Uren = 4000; Shorts = 10000000; Vanaf = '1 februari 2027' }
}
# Weergaven en kijkminuten per soort video (Shorts, gewone video's, livestreams) over de laatste $dagen dagen.
function Get-KijkPerSoort([string]$token, [int]$dagen) {
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $u = ('https://youtubeanalytics.googleapis.com/v2/reports?ids=channel%3D%3DMINE&startDate={0}&endDate={1}&metrics=views,estimatedMinutesWatched&dimensions=creatorContentType' -f (Get-Date).AddDays(-$dagen).ToString('yyyy-MM-dd', $inv), (Get-Date).ToString('yyyy-MM-dd', $inv))
    $r = Invoke-RestMethod -TimeoutSec 60 -Uri $u -Headers @{ Authorization = "Bearer $token" }
    $kol = @{}; $i = 0; foreach ($h in @($r.columnHeaders)) { $kol[[string]$h.name] = $i; $i++ }
    $uit = @{}
    foreach ($row in @($r.rows)) { if ($null -ne $row) { $uit[[string]$row[$kol['creatorContentType']]] = @{ Views = [int64]$row[$kol['views']]; Minuten = [double]$row[$kol['estimatedMinutesWatched']] } } }
    return $uit
}
function Get-YppVoortgang([string]$token) {
    $v = [pscustomobject]@{ Abonnees = -1; Uren = -1; Shorts = -1; Drempel = (Get-YppDrempels); Fout = '' }
    try {
        $k = @((Invoke-RestMethod -TimeoutSec 30 -Uri 'https://www.googleapis.com/youtube/v3/channels?part=statistics&mine=true' -Headers @{ Authorization = "Bearer $token" }).items)[0]
        if ($k -and -not $k.statistics.hiddenSubscriberCount) { $v.Abonnees = [int64]$k.statistics.subscriberCount }
    } catch { $v.Fout = 'abonnees ophalen lukte niet' }
    try {
        $jaar = Get-KijkPerSoort $token 365
        $min = 0.0; foreach ($s in 'VIDEO_ON_DEMAND', 'LIVE_STREAM') { if ($jaar.ContainsKey($s)) { $min += [double]$jaar[$s].Minuten } }
        $v.Uren = [int64][math]::Floor($min / 60)
        $kwartaal = Get-KijkPerSoort $token 90
        $v.Shorts = $(if ($kwartaal.ContainsKey('SHORTS')) { [int64]$kwartaal['SHORTS'].Views } else { 0 })
    } catch { $v.Fout = 'kijkcijfers: ' + (Get-AnalyticsUitleg $_) }
    return $v
}
function Format-YppVoortgang($v) {
    $nl = [Globalization.CultureInfo]::GetCultureInfo('nl-NL')
    $d = $v.Drempel
    $r = New-Object System.Collections.Generic.List[string]
    $r.Add('Op weg naar het YouTube-partnerprogramma (geld verdienen met advertenties):')
    if ($v.Abonnees -ge 0) { $r.Add(('  Abonnees: {0} van {1}' -f $v.Abonnees.ToString('N0', $nl), $d.Abonnees.ToString('N0', $nl))) }
    if ($v.Uren -ge 0) { $r.Add(('  Kijkuren op gewone video''s en livestreams (12 maanden): {0} van {1}' -f $v.Uren.ToString('N0', $nl), $d.Uren.ToString('N0', $nl))) }
    if ($v.Shorts -ge 0) { $r.Add(('  of Shorts-weergaven (90 dagen): {0} van {1}' -f (Format-Aantal $v.Shorts), (Format-Aantal $d.Shorts))) }
    if ($v.Fout) { $r.Add('  (' + $v.Fout + ')') }
    $r.Add('  Een schatting: YouTube telt alleen geldige openbare weergaven. Je echte stand staat in YouTube Studio bij Verdienen.')
    if ($d.Vanaf) { $r.Add(('  Let op: vanaf {0} worden de drempels voor nieuwe kanalen hoger: 8.000 kijkuren of 20 mln Shorts-weergaven.' -f $d.Vanaf)) }
    return $r.ToArray()
}

# ---------------------------------------------------------------- TikTok inplannen
# Volgende tijdstip om op TikTok in te plannen: zelfde tijden als YouTube, vanaf morgen, max 10 dagen vooruit.
function Get-NextTikTokSlot {
    $times = @($script:Cfg.Tijden | ForEach-Object { [datetime]::ParseExact(([string]$_).Trim(), [string[]]@('HH:mm', 'H:mm'), [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None).TimeOfDay } | Sort-Object)
    $last = $null
    if ($script:Cfg.TikTokLaatsteSlot) { try { $last = [datetime]::ParseExact([string]$script:Cfg.TikTokLaatsteSlot, 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture) } catch { } }
    $min = (Get-Date).AddMinutes(30)
    if ($last -and $last -gt $min) { $min = $last.AddMinutes(1) }
    for ($d = 0; $d -lt 30; $d++) {
        foreach ($t in $times) {
            $cand = (Get-Date).Date.AddDays($d).Add($t)
            if ($cand -ge $min) {
                if ($cand -gt (Get-Date).AddDays(10)) { return $null }
                return $cand
            }
        }
    }
    return $null
}

if ($Auto) { Invoke-AutoPost; return }
if ($Bewaak) { [void](Invoke-Stilstand); return }
if ($Cijfers -or $TikTokTelefoon) {
    try { [void](Update-TikTokInbox) } catch { Write-Log ('TikTok-inbox nakijken: ' + $_.Exception.Message) }
    try { Update-CijfersDagelijks } catch { Write-Log ('Weergaven bijwerken lukte niet: ' + $_.Exception.Message) }
    if ($TikTokTelefoon) { try { $tt = Sync-TikTokTelefoon; if ($tt) { Write-Log $tt } } catch { Write-Log ('TikTok kiezen op je telefoon: ' + $_.Exception.Message) } }
    return
}
if ($Verhaal) { [void](Invoke-VerhaalPost $Verhaal); return }
if ($GeenVenster) { return }   # alleen de functies laden (voor testen)

# ---------------------------------------------------------------- venster
# Kleuren en lettertypes (donker thema)
$Kleur = @{
    Bg      = [System.Drawing.Color]::FromArgb(15, 17, 23)
    Card    = [System.Drawing.Color]::FromArgb(24, 27, 36)
    Input   = [System.Drawing.Color]::FromArgb(32, 36, 48)
    Hover   = [System.Drawing.Color]::FromArgb(44, 49, 64)
    Sel     = [System.Drawing.Color]::FromArgb(40, 36, 66)
    Line    = [System.Drawing.Color]::FromArgb(38, 42, 56)
    Text    = [System.Drawing.Color]::FromArgb(232, 234, 240)
    Muted   = [System.Drawing.Color]::FromArgb(150, 158, 178)
    Accent  = [System.Drawing.Color]::FromArgb(139, 92, 246)
    Accent2 = [System.Drawing.Color]::FromArgb(124, 58, 237)
    Red     = [System.Drawing.Color]::FromArgb(220, 38, 38)
    Green   = [System.Drawing.Color]::FromArgb(22, 163, 74)
    Blue    = [System.Drawing.Color]::FromArgb(37, 99, 235)
    Amber   = [System.Drawing.Color]::FromArgb(245, 158, 11)
    Black   = [System.Drawing.Color]::FromArgb(9, 9, 11)
}
# Als onderdeel van Kliplab: dezelfde kleuren als Kliplab (zwart met limoen).
if ($AlsModule) {
    $Kleur.Bg = [System.Drawing.ColorTranslator]::FromHtml('#05060C'); $Kleur.Card = [System.Drawing.ColorTranslator]::FromHtml('#11131E')
    $Kleur.Input = [System.Drawing.ColorTranslator]::FromHtml('#1A1D2B'); $Kleur.Hover = [System.Drawing.ColorTranslator]::FromHtml('#242838')
    $Kleur.Sel = [System.Drawing.ColorTranslator]::FromHtml('#1A2A22'); $Kleur.Line = [System.Drawing.ColorTranslator]::FromHtml('#2A2F45')
    $Kleur.Text = [System.Drawing.ColorTranslator]::FromHtml('#F1F3FA'); $Kleur.Muted = [System.Drawing.ColorTranslator]::FromHtml('#B4BAD4')
    $Kleur.Accent = [System.Drawing.ColorTranslator]::FromHtml('#C8F560'); $Kleur.Accent2 = [System.Drawing.ColorTranslator]::FromHtml('#9BC23A')
}
$Letter = @{
    App    = New-Object System.Drawing.Font('Segoe UI Semibold', 17)
    Head   = New-Object System.Drawing.Font('Segoe UI Semibold', 10.5)
    Body   = New-Object System.Drawing.Font('Segoe UI', 10)
    Small  = New-Object System.Drawing.Font('Segoe UI', 8.75)
    Badge  = New-Object System.Drawing.Font('Segoe UI Semibold', 8)
    Big    = New-Object System.Drawing.Font('Segoe UI Semibold', 13)
    Btn    = New-Object System.Drawing.Font('Segoe UI Semibold', 9.75)
}
$GamePalette = @(
    [System.Drawing.Color]::FromArgb(236, 72, 153), [System.Drawing.Color]::FromArgb(34, 197, 94),
    [System.Drawing.Color]::FromArgb(59, 130, 246), [System.Drawing.Color]::FromArgb(245, 158, 11),
    [System.Drawing.Color]::FromArgb(168, 85, 247), [System.Drawing.Color]::FromArgb(20, 184, 166),
    [System.Drawing.Color]::FromArgb(239, 68, 68)
)
function Get-GameColor([string]$name) {
    if (-not $name) { return [System.Drawing.Color]::FromArgb(100, 108, 128) }
    $i = 0; foreach ($g in @($script:Cfg.Games)) { if ($g.Naam -eq $name) { return $GamePalette[$i % $GamePalette.Count] }; $i++ }
    $sum = 0; foreach ($ch in $name.ToCharArray()) { $sum += [int]$ch }
    return $GamePalette[$sum % $GamePalette.Count]
}
$script:Brushes = @{}
function Get-Brush($color) {
    $k = $color.ToArgb()
    if (-not $script:Brushes.ContainsKey($k)) { $script:Brushes[$k] = New-Object System.Drawing.SolidBrush($color) }
    return $script:Brushes[$k]
}
function New-RoundPath([System.Drawing.Rectangle]$r, [int]$rad) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $rad * 2
    $p.AddArc($r.X, $r.Y, $d, $d, 180, 90)
    $p.AddArc($r.Right - $d, $r.Y, $d, $d, 270, 90)
    $p.AddArc($r.Right - $d, $r.Bottom - $d, $d, $d, 0, 90)
    $p.AddArc($r.X, $r.Bottom - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}
# Afgeronde hoeken voor knoppen en kaarten: zelf getekend met anti-aliasing (een Region gaf kartelranden).
$script:RondStraal = @{}
function Set-Round($ctrl, [int]$rad) {
    $script:RondStraal[$ctrl] = $rad
    if ($ctrl -is [System.Windows.Forms.ButtonBase]) {
        $ctrl.Add_Paint({ param($s, $e) try { Teken-RondeKnop $s $e.Graphics } catch { } })
        $ctrl.Add_MouseEnter({ param($s, $e) $s.Invalidate() }); $ctrl.Add_MouseLeave({ param($s, $e) $s.Invalidate() })
        $ctrl.Add_MouseDown({ param($s, $e) $s.Invalidate() }); $ctrl.Add_MouseUp({ param($s, $e) $s.Invalidate() })
        $ctrl.Add_EnabledChanged({ param($s, $e) $s.Invalidate() })
    } else {
        $ctrl.Add_Paint({ param($s, $e) try { Teken-RondeHoeken $s $e.Graphics } catch { } })
        $ctrl.Add_Resize({ param($s, $e) $s.Invalidate() })
    }
}
function Get-AchterKleur($c) {
    $o = $c.Parent; while ($o -and $o.BackColor.A -lt 255) { $o = $o.Parent }
    if ($o) { return $o.BackColor } else { return $c.BackColor }
}
function Teken-RondeHoeken($s, $g) {
    $r = [int]$script:RondStraal[$s]; $w = $s.Width; $h = $s.Height
    if ($w -lt 2 * $r + 2 -or $h -lt 2 * $r + 2) { return }
    $q = $r + 1; $oud = $g.Clip
    $reg = New-Object System.Drawing.Region((New-Object System.Drawing.Rectangle(0, 0, $q, $q)))
    $reg.Union((New-Object System.Drawing.Rectangle(($w - $q), 0, $q, $q))); $reg.Union((New-Object System.Drawing.Rectangle(0, ($h - $q), $q, $q))); $reg.Union((New-Object System.Drawing.Rectangle(($w - $q), ($h - $q), $q, $q)))
    $g.SetClip($reg, [System.Drawing.Drawing2D.CombineMode]::Intersect)
    $b = New-Object System.Drawing.SolidBrush((Get-AchterKleur $s)); $g.FillRectangle($b, 0, 0, $w, $h); $b.Dispose()
    $g.SmoothingMode = 'AntiAlias'
    $p = New-RoundPath (New-Object System.Drawing.Rectangle(0, 0, $w, $h)) $r
    $b = New-Object System.Drawing.SolidBrush($s.BackColor); $g.FillPath($b, $p); $b.Dispose(); $p.Dispose()
    $g.Clip = $oud; $reg.Dispose()
}
function Teken-RondeKnop($s, $g) {
    $w = $s.Width; $h = $s.Height
    if ($w -lt 6 -or $h -lt 6) { return }
    $b = New-Object System.Drawing.SolidBrush((Get-AchterKleur $s)); $g.FillRectangle($b, 0, 0, $w, $h); $b.Dispose()
    $g.SmoothingMode = 'AntiAlias'
    $r = [single][Math]::Min([double]$script:RondStraal[$s], ($h - 1) / 2.0); $d = 2 * $r
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddArc([single]0.5, [single]0.5, $d, $d, 180, 90); $p.AddArc([single]($w - 0.5 - $d), [single]0.5, $d, $d, 270, 90)
    $p.AddArc([single]($w - 0.5 - $d), [single]($h - 0.5 - $d), $d, $d, 0, 90); $p.AddArc([single]0.5, [single]($h - 0.5 - $d), $d, $d, 90, 90); $p.CloseFigure()
    $kl = $s.BackColor; $tk = $s.ForeColor
    $muis = $s.ClientRectangle.Contains($s.PointToClient([System.Windows.Forms.Cursor]::Position))
    if (-not $s.Enabled) { $kl = Get-Lighter $kl 6; $tk = [System.Drawing.Color]::FromArgb(0x6B, 0x71, 0x90) }
    elseif ($muis -and [System.Windows.Forms.Control]::MouseButtons -ne 'None') { $kl = $s.FlatAppearance.MouseDownBackColor }
    elseif ($muis) { $kl = $s.FlatAppearance.MouseOverBackColor }
    if ($kl.A -eq 0) { $kl = $s.BackColor }
    $b = New-Object System.Drawing.SolidBrush($kl); $g.FillPath($b, $p); $b.Dispose()
    if ($s.FlatAppearance.BorderSize -gt 0 -and $s.FlatAppearance.BorderColor.A -gt 0) { $pen = New-Object System.Drawing.Pen($s.FlatAppearance.BorderColor, 1); $g.DrawPath($pen, $p); $pen.Dispose() }
    $p.Dispose()
    $vlag = [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, NoPrefix, EndEllipsis'
    if ($s.TextAlign -eq 'MiddleLeft') { $vlag = [System.Windows.Forms.TextFormatFlags]'Left, VerticalCenter, NoPrefix, EndEllipsis' }
    [System.Windows.Forms.TextRenderer]::DrawText($g, $s.Text, $s.Font, (New-Object System.Drawing.Rectangle(($s.Padding.Left + 4), 0, ([Math]::Max(1, $w - $s.Padding.Horizontal - 8)), $h)), $tk, $vlag)
}
function Get-Lighter($c, [int]$n) { return [System.Drawing.Color]::FromArgb([math]::Min(255, $c.R + $n), [math]::Min(255, $c.G + $n), [math]::Min(255, $c.B + $n)) }
function New-Btn($parent, [string]$text, [int]$x, [int]$y, [int]$w, [int]$h, $color, $font) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text; $b.Location = New-Object System.Drawing.Point($x, $y); $b.Size = New-Object System.Drawing.Size($w, $h)
    $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0; $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    if (-not $color) { $color = $Kleur.Input }
    $b.BackColor = $color; $b.ForeColor = $(if ($color.GetBrightness() -gt 0.6) { [System.Drawing.Color]::FromArgb(11, 12, 15) } else { [System.Drawing.Color]::White })
    $b.FlatAppearance.MouseOverBackColor = (Get-Lighter $color 22)
    $b.FlatAppearance.MouseDownBackColor = (Get-Lighter $color 40)
    $b.Font = $(if ($font) { $font } else { $Letter.Btn })
    $b.UseVisualStyleBackColor = $false
    $parent.Controls.Add($b); Set-Round $b 8
    return $b
}
function New-Lbl($parent, [string]$text, [int]$x, [int]$y, $font, $color) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text; $l.Location = New-Object System.Drawing.Point($x, $y); $l.AutoSize = $true
    $l.Font = $(if ($font) { $font } else { $Letter.Small }); $l.ForeColor = $(if ($color) { $color } else { $Kleur.Muted }); $l.BackColor = [System.Drawing.Color]::Transparent
    $parent.Controls.Add($l); return $l
}
function New-Card($parent, [int]$x, [int]$y, [int]$w, [int]$h) {
    $p = New-Object System.Windows.Forms.Panel
    $p.Location = New-Object System.Drawing.Point($x, $y); $p.Size = New-Object System.Drawing.Size($w, $h); $p.BackColor = $Kleur.Card
    $parent.Controls.Add($p); Set-Round $p 12
    return $p
}
# Invoervak zonder harde vierkante rand: de ouder tekent er een afgerond vak omheen; de tekst krijgt binnen wat ruimte.
$script:RondeInvoer = New-Object System.Collections.Generic.HashSet[object]
$script:RondeInvoerOuders = New-Object System.Collections.Generic.HashSet[object]
function Set-Input($t) {
    $t.BackColor = $Kleur.Input; $t.ForeColor = $Kleur.Text; $t.BorderStyle = 'None'; $t.Font = $Letter.Body
    # Een regel tekst wordt zonder rand lager; een paar pixels omlaag zodat hij midden in het oude vak staat.
    if (-not $t.Multiline -and $t.Top -gt 0) { $t.Top += 4 }
    [void]$script:RondeInvoer.Add($t)
    $marge = { param($s, $e) try { [void][Kliplab.InvoerMarge]::SendMessage($s.Handle, 0xD3, [IntPtr]3, [IntPtr](8 + (8 -shl 16))) } catch { } }
    $t.Add_HandleCreated($marge)
    $t.Add_ParentChanged({ param($s, $e) $p = $s.Parent; if ($p -and $script:RondeInvoerOuders.Add($p)) { $p.Add_Paint({ param($s2, $e2) try { Teken-RondeInvoer $s2 $e2.Graphics } catch { } }) } })
    foreach ($ev in 'GotFocus', 'LostFocus', 'LocationChanged', 'SizeChanged', 'VisibleChanged') { $t.('add_' + $ev).Invoke([EventHandler]{ param($s, $e) if ($s.Parent) { $s.Parent.Invalidate() } }) }
}
try { Add-Type -Namespace Kliplab -Name InvoerMarge -ErrorAction Stop -MemberDefinition '[DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);' } catch { }
# Keuzelijst met ronde hoeken en een gladde rand (Windows tekent een gesloten keuzelijst anders hoekig, met een harde rand).
# De regels in de open lijst tekent het eigen DrawItem van elke lijst, zoals eerst.
try {
    if (-not ('KliplabCP.RondeKeuze' -as [type])) {
        Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -ErrorAction Stop -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;
namespace KliplabCP {
    public class RondeKeuze : ComboBox {
        public Color Rand = Color.FromArgb(0x34, 0x3A, 0x55), Accent = Color.FromArgb(0xC8, 0xF5, 0x60), Pijl = Color.FromArgb(0x9A, 0xA6, 0xB8);
        bool boven;
        public RondeKeuze() {
            DropDownStyle = ComboBoxStyle.DropDownList; DrawMode = DrawMode.OwnerDrawFixed; FlatStyle = FlatStyle.Flat;
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        }
        protected override void OnMouseEnter(EventArgs e) { boven = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { boven = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
        protected override void OnSelectedIndexChanged(EventArgs e) { Invalidate(); base.OnSelectedIndexChanged(e); }
        protected override void OnPaint(PaintEventArgs e) {
            Graphics g = e.Graphics;
            Control o = Parent; while (o != null && o.BackColor.A < 255) o = o.Parent;
            using (SolidBrush b = new SolidBrush(o != null ? o.BackColor : BackColor)) g.FillRectangle(b, ClientRectangle);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            float r = 8f, d = 2 * r, w = Width - 1f, h = Height - 1f;
            using (GraphicsPath p = new GraphicsPath()) {
                p.AddArc(0.5f, 0.5f, d, d, 180, 90); p.AddArc(w - d + 0.5f, 0.5f, d, d, 270, 90);
                p.AddArc(w - d + 0.5f, h - d + 0.5f, d, d, 0, 90); p.AddArc(0.5f, h - d + 0.5f, d, d, 90, 90); p.CloseFigure();
                using (SolidBrush b = new SolidBrush(BackColor)) g.FillPath(b, p);
                using (Pen pen = new Pen((boven || Focused) ? Accent : Rand)) g.DrawPath(pen, p);
            }
            string t = SelectedIndex >= 0 ? GetItemText(SelectedItem) : Text;
            TextRenderer.DrawText(g, t, Font, new Rectangle(10, 0, Math.Max(1, Width - 36), Height), Enabled ? ForeColor : Pijl,
                TextFormatFlags.VerticalCenter | TextFormatFlags.Left | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);
            int cx = Width - 16, cy = Height / 2;
            using (SolidBrush b = new SolidBrush(Pijl)) g.FillPolygon(b, new Point[] { new Point(cx - 5, cy - 2), new Point(cx + 5, cy - 2), new Point(cx, cy + 4) });
        }
    }
}
'@
    }
} catch { }
function New-RondeKeuze {
    $c = $null
    try { $c = New-Object KliplabCP.RondeKeuze; $c.Rand = $Kleur.Line; $c.Accent = $Kleur.Accent; $c.Pijl = $Kleur.Muted; $c.Cursor = 'Hand' } catch { $c = New-Object System.Windows.Forms.ComboBox }
    return $c
}
function Teken-RondeInvoer($p, $g) {
    $g.SmoothingMode = 'AntiAlias'
    foreach ($t in $p.Controls) {
        if (-not $script:RondeInvoer.Contains($t) -or -not $t.Visible) { continue }
        # Een regel tekst: het vak is wat hoger dan het veld (zoals de oude rand), de tekst staat in het midden.
        $ey = $(if ($t.Multiline) { 3 } else { 4 })
        $x = [single]($t.Left - 1.5); $y = [single]($t.Top - $ey + 0.5); $w = [single]($t.Width + 2); $h = [single]($t.Height + 2 * $ey - 1); $d = [single]12
        $pad = New-Object System.Drawing.Drawing2D.GraphicsPath
        $pad.AddArc($x, $y, $d, $d, 180, 90); $pad.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
        $pad.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90); $pad.AddArc($x, $y + $h - $d, $d, $d, 90, 90); $pad.CloseFigure()
        $b = New-Object System.Drawing.SolidBrush($t.BackColor); $g.FillPath($b, $pad); $b.Dispose()
        $pen = New-Object System.Drawing.Pen($(if ($t.Focused) { $Kleur.Accent } else { Get-Lighter $t.BackColor 26 }), 1); $g.DrawPath($pen, $pad); $pen.Dispose(); $pad.Dispose()
    }
}

# Schermafbeelding maken (alleen voor de website/handleiding, via CLIPPOSTER_SCREENSHOT).
function Save-Shot($frm, [string]$path) {
    $frm.Activate(); $frm.Refresh(); [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.Application]::DoEvents()
    $b = $frm.Bounds
    $bmp = New-Object System.Drawing.Bitmap($b.Width, $b.Height)
    if ($env:CLIPPOSTER_SHOT_SCREEN) {
        $gr = [System.Drawing.Graphics]::FromImage($bmp); $gr.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size); $gr.Dispose()
    } else { $frm.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $b.Width, $b.Height))) }
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}
# ---------------------------------------------------------------- wat post je? (soort kanaal kiezen)
# Kleur tussen twee kleuren in (t van 0 tot 1), voor vloeiende overgangen.
function Get-Mengkleur($a, $b, [double]$t) {
    $t = [math]::Max(0.0, [math]::Min(1.0, $t))
    return [System.Drawing.Color]::FromArgb([int]($a.R + ($b.R - $a.R) * $t), [int]($a.G + ($b.G - $a.G) * $t), [int]($a.B + ($b.B - $a.B) * $t))
}
# Eerst snel, dan rustig uitlopen.
function Get-Uitloop([double]$t) { $t = [math]::Max(0.0, [math]::Min(1.0, $t)); return (1.0 - [math]::Pow(1.0 - $t, 3)) }
# Venster met de drie vragen en de kleur. Geeft de keuze terug (voor Set-KanaalSoort en New-Kanaal) of $null bij
# Annuleren. -MetNaam: ook de naam van het kanaal vragen (kanaal toevoegen).
function Show-KanaalSoort($cfg = $script:Cfg, [switch]$MetNaam, [string]$titel = 'Wat ga je posten?') {
    $p = Get-KanaalProfiel $cfg
    $W = 700
    $d = New-Object System.Windows.Forms.Form
    if (Get-Command Kliplab-DonkereTitel -ErrorAction SilentlyContinue) { Kliplab-DonkereTitel $d }
    $d.Text = $titel + ' - ' + $Merk
    $d.StartPosition = 'CenterParent'; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.BackColor = $Kleur.Bg; $d.ForeColor = $Kleur.Text; $d.Font = $Letter.Body
    $d.ClientSize = New-Object System.Drawing.Size($W, 560)
    $card = New-Card $d 16 16 ($W - 32) 470
    # Lichtbalk bovenaan in de kleur van het kanaal. Kies je iets anders, dan loopt de kleur vloeiend over.
    $balk = New-Object System.Windows.Forms.Panel
    $balk.Location = New-Object System.Drawing.Point(20, 16); $balk.Size = New-Object System.Drawing.Size(($W - 72), 4); $balk.BackColor = $Kleur.Card
    $card.Controls.Add($balk)
    $null = New-Lbl $card $titel 18 30 $Letter.App $Kleur.Text
    $null = New-Lbl $card 'Kliplab past zich aan: categorie, labels, regels en de kleur van het kanaal.' 21 68 $Letter.Small $Kleur.Muted
    $kolW = [int](($W - 72 - 16) / 2)
    function Nieuwe-Keuzelijst([string]$kop, [string[]]$items, [int]$x, [int]$y, [int]$w) {
        $null = New-Lbl $card $kop $x $y $Letter.Badge $Kleur.Muted
        $c = New-RondeKeuze
        $c.DropDownStyle = 'DropDownList'; $c.FlatStyle = 'Flat'; $c.BackColor = $Kleur.Input; $c.ForeColor = $Kleur.Text
        $c.DrawMode = 'OwnerDrawFixed'; $c.ItemHeight = 24; $c.MaxDropDownItems = 14
        $c.Location = New-Object System.Drawing.Point($x, ($y + 20)); $c.Size = New-Object System.Drawing.Size($w, 30)
        foreach ($i in $items) { [void]$c.Items.Add($i) }
        $card.Controls.Add($c)
        return $c
    }
    $y = 100
    $tbNaam = $null
    if ($MetNaam) {
        $null = New-Lbl $card 'NAAM VAN HET KANAAL' 20 $y $Letter.Badge $Kleur.Muted
        $tbNaam = New-Object System.Windows.Forms.TextBox
        $tbNaam.Location = New-Object System.Drawing.Point(20, ($y + 20)); $tbNaam.Size = New-Object System.Drawing.Size($kolW, 30)
        Set-Input $tbNaam; $card.Controls.Add($tbNaam)
        $cmbO = Nieuwe-Keuzelijst '1. WAAR GAAT HET OVER?' @($KanaalOnderwerpen | ForEach-Object { $_.Naam }) (36 + $kolW) $y $kolW
    } else {
        $cmbO = Nieuwe-Keuzelijst '1. WAAR GAAT HET OVER?' @($KanaalOnderwerpen | ForEach-Object { $_.Naam }) 20 $y ($W - 72)
    }
    $y += 62
    $cmbB = Nieuwe-Keuzelijst '2. WAAR KOMEN JE VIDEO''S VANDAAN?' @($KanaalBronnen.Values) 20 $y $kolW
    $cmbD = Nieuwe-Keuzelijst '3. WAT IS JE DOEL?' @($KanaalDoelen.Values) (36 + $kolW) $y $kolW
    $y += 62
    # Onderwerpen staan per groep; de groep staat rechts in de lijst, met een dun streepje tussen de groepen.
    $cmbO.Add_DrawItem({
        param($s, $e)
        if ($e.Index -lt 0) { return }
        $o = $KanaalOnderwerpen[$e.Index]
        $sel = ($e.State -band [System.Windows.Forms.DrawItemState]::Selected) -ne 0
        $dicht = ($e.State -band [System.Windows.Forms.DrawItemState]::ComboBoxEdit) -ne 0
        $e.Graphics.FillRectangle((Get-Brush $(if ($sel -and -not $dicht) { $Kleur.Hover } else { $Kleur.Input })), $e.Bounds)
        $vak = New-Object System.Drawing.Rectangle(($e.Bounds.X + 8), $e.Bounds.Y, ($e.Bounds.Width - 16), $e.Bounds.Height)
        [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $o.Naam, $Letter.Body, $vak, $Kleur.Text, [System.Windows.Forms.TextFormatFlags]'VerticalCenter, Left, NoPrefix')
        if (-not $dicht) {
            [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $KanaalGroepen[$o.Groep], $Letter.Small, $vak, $Kleur.Muted, [System.Windows.Forms.TextFormatFlags]'VerticalCenter, Right, NoPrefix')
            if ($e.Index -gt 0 -and $KanaalOnderwerpen[$e.Index - 1].Groep -ne $o.Groep) { $e.Graphics.FillRectangle((Get-Brush $Kleur.Line), $e.Bounds.X, $e.Bounds.Y, $e.Bounds.Width, 1) }
        }
    })
    foreach ($c in @($cmbB, $cmbD)) {
        $c.Add_DrawItem({
            param($s, $e)
            if ($e.Index -lt 0) { return }
            $sel = ($e.State -band [System.Windows.Forms.DrawItemState]::Selected) -ne 0
            $dicht = ($e.State -band [System.Windows.Forms.DrawItemState]::ComboBoxEdit) -ne 0
            $e.Graphics.FillRectangle((Get-Brush $(if ($sel -and -not $dicht) { $Kleur.Hover } else { $Kleur.Input })), $e.Bounds)
            $vak = New-Object System.Drawing.Rectangle(($e.Bounds.X + 8), $e.Bounds.Y, ($e.Bounds.Width - 16), $e.Bounds.Height)
            [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, [string]$s.Items[$e.Index], $Letter.Body, $vak, $Kleur.Text, [System.Windows.Forms.TextFormatFlags]'VerticalCenter, Left, NoPrefix')
        })
    }
    # Extra vragen: alleen zichtbaar als ze bij de keuze horen.
    $extra = New-Object System.Windows.Forms.FlowLayoutPanel
    $extra.FlowDirection = 'TopDown'; $extra.WrapContents = $false; $extra.AutoSize = $true; $extra.AutoSizeMode = 'GrowAndShrink'
    $extra.Location = New-Object System.Drawing.Point(20, $y); $extra.BackColor = $Kleur.Card; $extra.Margin = '0,0,0,0'
    $card.Controls.Add($extra)
    $chkKids = New-Object System.Windows.Forms.CheckBox
    $chkKids.Text = 'Mijn video''s zijn gemaakt voor kinderen'; $chkKids.AutoSize = $true; $chkKids.ForeColor = $Kleur.Text; $chkKids.Margin = '0,0,0,6'
    $chkAi = New-Object System.Windows.Forms.CheckBox
    $chkAi.Text = 'Beeld of stem lijkt echt (bijvoorbeeld een nagemaakte stem): AI-label aan'; $chkAi.AutoSize = $true; $chkAi.ForeColor = $Kleur.Text; $chkAi.Margin = '0,0,0,6'
    $lblRegel = New-Object System.Windows.Forms.Label
    $lblRegel.Text = 'ONDER ELKE POST  (bijvoorbeeld je website, adres en openingstijden)'; $lblRegel.AutoSize = $true; $lblRegel.Font = $Letter.Badge; $lblRegel.ForeColor = $Kleur.Muted; $lblRegel.Margin = '0,4,0,2'
    $tbRegel = New-Object System.Windows.Forms.TextBox
    Set-Input $tbRegel; $tbRegel.Width = ($W - 72); $tbRegel.Margin = '2,6,0,10'
    $tbRegel.Text = $(if ($cfg) { [string]$cfg.TwitchRegel } else { '' })
    foreach ($c in @($chkKids, $chkAi, $lblRegel, $tbRegel)) { $extra.Controls.Add($c) }
    # Kleur van het kanaal: zeven kleuren om uit te kiezen.
    $lblKleur = New-Lbl $card 'KLEUR VAN HET KANAAL' 20 0 $Letter.Badge $Kleur.Muted
    $stalen = @()
    $i = 0
    foreach ($code in @($KanaalKleuren.Keys)) {
        $st = New-Object System.Windows.Forms.Panel
        $st.Size = New-Object System.Drawing.Size(30, 30); $st.Tag = $code; $st.Cursor = [System.Windows.Forms.Cursors]::Hand; $st.BackColor = $Kleur.Card
        $tipK = New-Object System.Windows.Forms.ToolTip; $tipK.SetToolTip($st, $KanaalKleuren[$code].Naam)
        $st.Add_Paint({
            param($s, $e)
            $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
            $k = $KanaalKleuren[[string]$s.Tag]
            $r = New-Object System.Drawing.Rectangle(4, 4, ($s.Width - 9), ($s.Height - 9))
            $vb = New-Object System.Drawing.Drawing2D.LinearGradientBrush($r, ([System.Drawing.ColorTranslator]::FromHtml($k.A1)), ([System.Drawing.ColorTranslator]::FromHtml($k.A2)), 45.0)
            $g.FillEllipse($vb, $r); $vb.Dispose()
            if ([string]$s.Tag -eq $script:ksKleur) { $pen = New-Object System.Drawing.Pen($Kleur.Text, 2); $g.DrawEllipse($pen, 1, 1, ($s.Width - 3), ($s.Height - 3)); $pen.Dispose() }
        })
        $st.Add_Click({ param($s, $e) $script:ksKleurZelf = $true; & $zetKleur ([string]$s.Tag) })
        $card.Controls.Add($st); $stalen += $st; $i++
    }
    $lblWeet = New-Lbl $card 'GOED OM TE WETEN' 20 0 $Letter.Badge $Kleur.Muted
    $lblW = New-Lbl $card '' 20 0 $Letter.Small $Kleur.Muted
    $lblW.MaximumSize = New-Object System.Drawing.Size(($W - 72), 0)
    $lnk = New-Object System.Windows.Forms.LinkLabel
    $lnk.Text = 'Doe de registratiecheck van het Commissariaat voor de Media'; $lnk.AutoSize = $true; $lnk.Font = $Letter.Small
    $lnk.LinkColor = $Kleur.Accent; $lnk.ActiveLinkColor = $Kleur.Accent2; $lnk.BackColor = $Kleur.Card
    $lnk.Add_LinkClicked({ Start-Process $CvdmCheck })
    $card.Controls.Add($lnk)
    $lblFout = New-Lbl $d '' 192 0 $Letter.Small $Kleur.Amber
    $lblFout.MaximumSize = New-Object System.Drawing.Size(($W - 460), 0)
    $ok = New-Btn $d 'Opslaan' ($W - 256) 0 240 46 $Kleur.Accent $Letter.Head
    $ann = New-Btn $d 'Annuleren' 16 0 160 46 $Kleur.Card $null

    # Beginstand: de huidige keuze (een kanaal zonder keuze: wat Kliplab nu doet). Nieuw kanaal: nog niets gekozen.
    $script:ksKleur = [string]$p.Kleur
    $script:ksKleurZelf = [bool]($cfg -and [string]$cfg.Kleur)
    $script:ksA1 = [System.Drawing.ColorTranslator]::FromHtml($p.A1); $script:ksA2 = [System.Drawing.ColorTranslator]::FromHtml($p.A2)
    $script:ksVan1 = $script:ksA1; $script:ksVan2 = $script:ksA2; $script:ksNaar1 = $script:ksA1; $script:ksNaar2 = $script:ksA2; $script:ksT = 1.0
    if (-not $MetNaam) {
        $cmbO.SelectedIndex = [array]::IndexOf(@($KanaalOnderwerpen | ForEach-Object { $_.Code }), [string]$p.Onderwerp)
        $cmbB.SelectedIndex = [array]::IndexOf(@($KanaalBronnen.Keys), [string]$p.Bron)
        $cmbD.SelectedIndex = [array]::IndexOf(@($KanaalDoelen.Keys), [string]$p.Doel)
        $chkKids.Checked = [bool]($cfg -and $cfg.VoorKinderen); $chkAi.Checked = [bool]($cfg -and $cfg.AiEcht)
    }
    # Animatie: de kleur loopt in ongeveer een halve seconde over, met een lichtje dat over de balk glijdt.
    $anim = New-Object System.Windows.Forms.Timer; $anim.Interval = 16
    $anim.Add_Tick({
        $script:ksT = [math]::Min(1.0, $script:ksT + 0.045)
        $u = Get-Uitloop $script:ksT
        $script:ksA1 = Get-Mengkleur $script:ksVan1 $script:ksNaar1 $u; $script:ksA2 = Get-Mengkleur $script:ksVan2 $script:ksNaar2 $u
        $ok.BackColor = $script:ksA1; $ok.FlatAppearance.MouseOverBackColor = (Get-Lighter $script:ksA1 22); $lnk.LinkColor = $script:ksA1
        $balk.Invalidate(); foreach ($st in $stalen) { $st.Invalidate() }
        if ($script:ksT -ge 1.0) { $anim.Stop() }
    })
    $balk.Add_Paint({
        param($s, $e)
        $r = $s.ClientRectangle
        if ($r.Width -lt 2) { return }
        $vb = New-Object System.Drawing.Drawing2D.LinearGradientBrush($r, $script:ksA1, $script:ksA2, 0.0)
        $e.Graphics.FillRectangle($vb, $r); $vb.Dispose()
        if ($script:ksT -lt 1.0) {
            # Het lichtje: een smalle witte gloed die van links naar rechts over de balk glijdt.
            $x = [int](-120 + ($r.Width + 240) * (Get-Uitloop $script:ksT))
            $gl = New-Object System.Drawing.Rectangle($x, 0, 120, $r.Height)
            $lb = New-Object System.Drawing.Drawing2D.LinearGradientBrush($gl, [System.Drawing.Color]::FromArgb(0, 255, 255, 255), [System.Drawing.Color]::FromArgb(0, 255, 255, 255), 0.0)
            $mix = New-Object System.Drawing.Drawing2D.ColorBlend(3)
            $mix.Colors = @([System.Drawing.Color]::FromArgb(0, 255, 255, 255), [System.Drawing.Color]::FromArgb(210, 255, 255, 255), [System.Drawing.Color]::FromArgb(0, 255, 255, 255))
            $mix.Positions = [single[]]@(0.0, 0.5, 1.0); $lb.InterpolationColors = $mix
            $e.Graphics.FillRectangle($lb, $gl); $lb.Dispose()
        }
    })
    $zetKleur = {
        param([string]$code)
        if (-not $KanaalKleuren.Contains($code)) { return }
        $script:ksKleur = $code
        $script:ksVan1 = $script:ksA1; $script:ksVan2 = $script:ksA2
        $script:ksNaar1 = [System.Drawing.ColorTranslator]::FromHtml($KanaalKleuren[$code].A1); $script:ksNaar2 = [System.Drawing.ColorTranslator]::FromHtml($KanaalKleuren[$code].A2)
        $script:ksT = 0.0; $anim.Start()
    }
    # De keuze zoals hij nu in het venster staat.
    $keuze = {
        $o = $(if ($cmbO.SelectedIndex -ge 0) { $KanaalOnderwerpen[$cmbO.SelectedIndex].Code } else { '' })
        $b = $(if ($cmbB.SelectedIndex -ge 0) { @($KanaalBronnen.Keys)[$cmbB.SelectedIndex] } else { '' })
        $dl = $(if ($cmbD.SelectedIndex -ge 0) { @($KanaalDoelen.Keys)[$cmbD.SelectedIndex] } else { '' })
        return @{ Onderwerp = $o; Bron = $b; Doel = $dl; Kleur = $script:ksKleur; VoorKinderen = [bool]$chkKids.Checked; AiEcht = [bool]$chkAi.Checked
            Regel = $(if ($dl -eq 'klanten') { $tbRegel.Text.Trim() } else { $null }) }
    }
    # Alles op de goede plek zetten na een keuze (extra vragen erbij of eraf, uitleg langer of korter).
    $herschik = {
        $k = & $keuze
        # (Zichtbaarheid zelf bijhouden: voordat het venster open is, geeft .Visible altijd $false terug.)
        $metKids = ($k.Onderwerp -eq 'familievlog'); $metAi = ($k.Bron -eq 'ai'); $metRegel = ($k.Doel -eq 'klanten')
        $chkKids.Visible = $metKids; $chkAi.Visible = $metAi; $lblRegel.Visible = $metRegel; $tbRegel.Visible = $metRegel
        $hoog = 0
        if ($metKids) { $hoog += $chkKids.PreferredSize.Height + 6 }
        if ($metAi) { $hoog += $chkAi.PreferredSize.Height + 6 }
        if ($metRegel) { $hoog += $lblRegel.PreferredSize.Height + 6 + $tbRegel.Height + 6 }
        $extra.Height = [math]::Max(1, $hoog)
        $yy = $extra.Top + $(if ($hoog) { $hoog + 6 } else { 0 })
        $lblKleur.Top = $yy
        for ($j = 0; $j -lt $stalen.Count; $j++) { $stalen[$j].Location = New-Object System.Drawing.Point((16 + 38 * $j), ($yy + 18)) }
        $yy += 60
        $tmp = [pscustomobject]@{ Onderwerp = $k.Onderwerp; Bron = $k.Bron; Doel = $k.Doel; Kleur = $k.Kleur; VoorKinderen = $k.VoorKinderen; AiEcht = $k.AiEcht }
        # (Niet $w noemen: in PowerShell is dat dezelfde variabele als $W, de breedte van het venster.)
        $weet = @()
        if ($k.Onderwerp) { $weet = @(Get-KanaalWaarschuwingen (Get-KanaalProfiel $tmp) | ForEach-Object { $_ -replace ':\s*https?://\S+$', '.' }) }
        $lblW.Text = $(if ($weet.Count) { (@($weet | ForEach-Object { [string][char]0x2022 + '  ' + $_ }) -join "`r`n") } else { 'Kies wat je gaat posten. Dan zie je hier wat Kliplab voor je regelt.' })
        $lblWeet.Top = $yy; $lblW.Top = $yy + 18
        $yy = $lblW.Top + $lblW.GetPreferredSize((New-Object System.Drawing.Size(($W - 72), 0))).Height + 6
        $metLink = [bool]($k.Onderwerp -and $k.Doel -ne 'familie')
        $lnk.Visible = $metLink; $lnk.Top = $yy
        if ($metLink) { $yy += 22 }
        $card.Height = $yy + 14
        $ok.Top = $card.Bottom + 14; $ann.Top = $ok.Top
        $lblFout.Top = $ok.Top + 4   # tussen Annuleren en Opslaan
        $d.ClientSize = New-Object System.Drawing.Size($W, ($ok.Bottom + 16))
    }
    foreach ($c in @($cmbO, $cmbB, $cmbD)) {
        $c.Add_SelectedIndexChanged({
            # Zolang je zelf geen kleur kiest, volgt de kleur de groep van het onderwerp.
            if (-not $script:ksKleurZelf -and $cmbO.SelectedIndex -ge 0) { & $zetKleur $GroepKleur[$KanaalOnderwerpen[$cmbO.SelectedIndex].Groep] }
            if ($cmbB.SelectedIndex -ge 0 -and @($KanaalBronnen.Keys)[$cmbB.SelectedIndex] -eq 'ai' -and -not $script:ksAiGezet) { $chkAi.Checked = $true; $script:ksAiGezet = $true }
            $lblFout.Text = ''
            & $herschik
        })
    }
    $script:ksAiGezet = [bool]($cfg -and [string]$cfg.Bron -eq 'ai')
    foreach ($c in @($chkKids, $chkAi)) { $c.Add_CheckedChanged({ & $herschik }) }
    $script:ksKeuze = $null
    $ok.Add_Click({
        $k = & $keuze
        if (-not $k.Onderwerp -or -not $k.Bron -or -not $k.Doel) { $lblFout.Text = 'Beantwoord eerst alle drie de vragen.'; return }
        if ($MetNaam) {
            $nm = $tbNaam.Text.Trim()
            if (-not (Get-KanaalSlug $nm)) { $lblFout.Text = 'Kies een naam met letters of cijfers.'; return }
            if (Test-KanaalBestaat (Get-KanaalSlug $nm)) { $lblFout.Text = 'Er is al een kanaal met deze naam.'; return }
            $k.Naam = $nm
        }
        $script:ksKeuze = $k
        $d.DialogResult = 'OK'; $d.Close()
    })
    $ann.Add_Click({ $d.Close() })
    $d.Add_FormClosed({ $anim.Stop() })
    $ok.BackColor = $script:ksA1; $ok.FlatAppearance.MouseOverBackColor = (Get-Lighter $script:ksA1 22); $lnk.LinkColor = $script:ksA1
    & $herschik
    # Voor de schermafbeeldingen van de test: een voorbeeldkeuze invullen, de overgang laten lopen, vastleggen.
    if ($env:KLIPLAB_SOORT_SCHERM) {
        $sc = New-Object System.Windows.Forms.Timer; $sc.Interval = 1100
        $sc.Add_Tick({ $sc.Stop(); try { Save-Shot $d $env:KLIPLAB_SOORT_SCHERM } catch { }; $d.Close() })
        $d.Add_Shown({
            if ($MetNaam) { $tbNaam.Text = 'PowNews Uitgelegd' }
            $cmbO.SelectedIndex = [array]::IndexOf(@($KanaalOnderwerpen | ForEach-Object { $_.Code }), 'nieuws')
            $cmbB.SelectedIndex = [array]::IndexOf(@($KanaalBronnen.Keys), 'ai'); $cmbD.SelectedIndex = 0
            $sc.Start()
        })
    }
    [void]$d.ShowDialog($form)
    $anim.Dispose()
    return $script:ksKeuze
}

# ---------------------------------------------------------------- instellingen (venster)
function Show-Settings([bool]$eerste) {
    $prof = Get-KanaalProfiel
    # Games en om en om posten horen bij gamen. Bij een ander soort kanaal blijven die velden weg (wat er stond blijft bewaard).
    $toonGames = [bool]($prof.Games -or @(@($script:Cfg.Games) | Where-Object { $_ -and $_.Naam }).Count)
    $d = New-Object System.Windows.Forms.Form
    if (Get-Command Kliplab-DonkereTitel -ErrorAction SilentlyContinue) { Kliplab-DonkereTitel $d }
    $d.Text = ('Instellingen - ' + $Merk + '')
    if ($script:KanaalSlug) { $d.Text = ('Instellingen voor ' + (Get-KanaalTekst) + ' - ' + $Merk) }
    $d.ClientSize = New-Object System.Drawing.Size(660, 700)
    $d.StartPosition = 'CenterParent'; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.BackColor = $Kleur.Bg; $d.ForeColor = $Kleur.Text; $d.Font = $Letter.Body
    $card = New-Card $d 16 16 628 608
    $y = 16
    if ($eerste) {
        $w = New-Lbl $card ('Welkom! Stel ' + $MerkDe + ' in voor jouw kanaal. Je kunt dit later altijd aanpassen.') 20 $y $Letter.Head $Kleur.Text
        $y += 34
    }
    function Add-Field([string]$label, [string]$hint, [string]$value, [int]$h, $ouder = $card) {
        $null = New-Lbl $ouder $label 20 $script:fy $Letter.Badge $Kleur.Muted
        $tb = New-Object System.Windows.Forms.TextBox
        $tb.Location = New-Object System.Drawing.Point(20, ($script:fy + 20)); $tb.Size = New-Object System.Drawing.Size(588, $(if ($h) { $h } else { 28 }))
        if ($h) { $tb.Multiline = $true; $tb.ScrollBars = 'Vertical' }
        Set-Input $tb; $tb.Text = $value
        $ouder.Controls.Add($tb)
        $script:fy += 20 + $(if ($h) { $h } else { 28 }) + 2
        if ($hint) { $null = New-Lbl $ouder $hint 20 $script:fy $Letter.Small $Kleur.Muted; $script:fy += 20 }
        $script:fy += 8
        return $tb
    }
    $script:fy = $y
    # Soort kanaal: wat je post. Wijzigen opent het venster met de drie vragen en wordt meteen bewaard.
    $null = New-Lbl $card 'SOORT KANAAL' 20 $script:fy $Letter.Badge $Kleur.Muted
    $stip = New-Object System.Windows.Forms.Panel
    $stip.Location = New-Object System.Drawing.Point(20, ($script:fy + 24)); $stip.Size = New-Object System.Drawing.Size(14, 14); $stip.BackColor = $Kleur.Card
    $stip.Add_Paint({ param($s, $e) $e.Graphics.SmoothingMode = 'AntiAlias'; $e.Graphics.FillEllipse((Get-Brush ([System.Drawing.ColorTranslator]::FromHtml((Get-KanaalProfiel).A1))), 0, 0, 13, 13) })
    $card.Controls.Add($stip)
    $lblSoort = New-Lbl $card (Get-KanaalSoortTekst $prof) 40 ($script:fy + 20) $Letter.Body $Kleur.Text
    $lblSoort.AutoSize = $false; $lblSoort.AutoEllipsis = $true; $lblSoort.Size = New-Object System.Drawing.Size(460, 24)
    $btnSoort = New-Btn $card 'Wijzigen' 508 ($script:fy + 16) 100 30 $Kleur.Input $null
    $btnSoort.Add_Click({
        $k = Show-KanaalSoort $script:Cfg
        if (-not $k) { return }
        Reload-Cfg; Set-KanaalSoort $script:Cfg $k; Save-Cfg
        $lblSoort.Text = Get-KanaalSoortTekst; $stip.Invalidate()
        if ($null -ne $k.Regel) { $tbRegel.Text = [string]$k.Regel }
        Write-Log ('Soort kanaal: ' + (Get-KanaalSoortTekst))
    })
    $script:fy += 54
    $tbKanaal = Add-Field 'NAAM VAN JE KANAAL' 'Alleen voor meldingen. Het kanaal zelf kies je bij "YouTube koppelen".' ([string]$script:Cfg.KanaalNaam) 0
    $tbRegel = Add-Field 'REGEL ONDER ELKE POST' 'Bijvoorbeeld je Twitch-link, of je website en openingstijden  (leeg = geen regel)' ([string]$script:Cfg.TwitchRegel) 0
    $mapNu = if ($script:Cfg.ClipsMap) { [string]$script:Cfg.ClipsMap } else { $SocialsDir }
    $tbMap = Add-Field $(if ($prof.Clips) { 'MAP MET CLIPS' } else { 'MAP MET VIDEO''S' }) 'Hierin komen de mappen "Vandaag posten", "Gepost" en "Muziek".' $mapNu 0
    $tbMap.Width = 480
    $btnBrowse = New-Btn $card 'Bladeren' 508 ($tbMap.Top - 1) 100 30 $Kleur.Input $null
    $btnBrowse.Add_Click({
        $fb = New-Object System.Windows.Forms.FolderBrowserDialog
        $fb.SelectedPath = $tbMap.Text
        if ($fb.ShowDialog() -eq 'OK') { $tbMap.Text = $fb.SelectedPath }
    })
    $tbTijden = Add-Field 'POSTTIJDEN VOOR AUTOMATISCH POSTEN' 'Bijvoorbeeld: 12:07, 16:04, 19:06, 21:03  (net niet op het hele uur is rustiger bij YouTube)' (@($script:Cfg.Tijden) -join ', ') 0
    # Alles voor gamen in een eigen vak, dat bij andere soorten kanalen verborgen blijft.
    $pnlG = New-Object System.Windows.Forms.Panel
    $pnlG.Location = New-Object System.Drawing.Point(0, $script:fy); $pnlG.Size = New-Object System.Drawing.Size(628, 10); $pnlG.BackColor = $Kleur.Card
    $card.Controls.Add($pnlG)
    $fyVoor = $script:fy; $script:fy = 0
    $gamesTxt = (@($script:Cfg.Games) | Where-Object { $_ -and $_.Naam } | ForEach-Object { '{0}: {1}' -f $_.Naam, ((@($_.Tags) | ForEach-Object { ([string]$_).TrimStart('#') }) -join ', ') }) -join "`r`n"
    $tbGames = Add-Field 'GAMES  (een per regel:  Naam: hashtag, hashtag)' 'Voorbeeld:  Minecraft: minecraft, mc   -   de game wordt herkend aan de hashtags in je tekst.' $gamesTxt 64 $pnlG
    $tbRot = Add-Field 'OM EN OM POSTEN  (games, gescheiden door komma''s)' 'Leeg = alle games hierboven om en om. Andere games komen er af en toe tussen.' ((@($script:Cfg.Rotatie) | Where-Object { $_ }) -join ', ') 0 $pnlG
    $chkGame = New-Object System.Windows.Forms.CheckBox
    $chkGame.Text = 'Clips zonder herkende game overslaan'; $chkGame.Checked = [bool]$script:Cfg.GameVerplicht
    $chkGame.Location = New-Object System.Drawing.Point(20, $script:fy); $chkGame.AutoSize = $true; $chkGame.ForeColor = $Kleur.Text
    $pnlG.Controls.Add($chkGame); $script:fy += 28
    $chkOrig = New-Object System.Windows.Forms.CheckBox
    $chkOrig.Text = 'Regel "Origineel: Kliplab ..." verplicht (tegen dubbel posten van OBS-replays)'; $chkOrig.Checked = [bool]$script:Cfg.OrigineelVerplicht
    $chkOrig.Location = New-Object System.Drawing.Point(20, $script:fy); $chkOrig.AutoSize = $true; $chkOrig.ForeColor = $Kleur.Text
    $pnlG.Controls.Add($chkOrig); $script:fy += 28
    $pnlG.Height = $script:fy
    $pnlG.Visible = $toonGames
    $script:fy = $fyVoor + $(if ($toonGames) { $pnlG.Height } else { 0 })
    $card.Height = $script:fy + 10
    $ok = New-Btn $d 'Opslaan' 404 ($card.Bottom + 12) 240 46 $Kleur.Accent $Letter.Head
    $cancel = New-Btn $d 'Annuleren' 16 ($card.Bottom + 12) 160 46 $Kleur.Card $null
    $d.ClientSize = New-Object System.Drawing.Size(660, ($ok.Bottom + 16))
    $ok.Add_Click({
        $tijden = @(($tbTijden.Text -split '[,;\s]+') | Where-Object { $_ })
        foreach ($t in $tijden) {
            $tmp = [datetime]::MinValue
            if (-not [datetime]::TryParseExact($t, [string[]]@('HH:mm', 'H:mm'), [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$tmp)) {
                [System.Windows.Forms.MessageBox]::Show(('"{0}" is geen geldige tijd. Gebruik bijvoorbeeld 12:07.' -f $t), 'Instellingen') | Out-Null; return
            }
        }
        if (-not $tijden.Count) { [System.Windows.Forms.MessageBox]::Show('Vul minstens een posttijd in.', 'Instellingen') | Out-Null; return }
        $games = New-Object System.Collections.Generic.List[object]
        foreach ($l in ($tbGames.Text -split "`r?`n")) {
            if (-not $l.Trim()) { continue }
            $naam = $l; $tags = @()
            if ($l -match '^(.*):(.*)$') { $naam = $Matches[1]; $tags = @(($Matches[2] -split '[,;\s]+') | ForEach-Object { ($_.Trim().TrimStart('#').ToLower()) -replace '[^\w]', '' } | Where-Object { $_ }) }
            $naam = $naam.Trim()
            if (-not $tags.Count) { $tags = @(($naam -replace '[^a-zA-Z0-9]', '').ToLower()) }
            if ($naam) { $games.Add([pscustomobject]@{ Naam = $naam; Tags = $tags }) }
        }
        $onbekend = @(($tbRot.Text -split ',') | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Where-Object { $n = $_; -not @($games | Where-Object { $_.Naam -ieq $n }).Count })
        if ($onbekend.Count) { [System.Windows.Forms.MessageBox]::Show(('Bij "om en om posten" staat een game die niet in de lijst met games staat: {0}' -f ($onbekend -join ', ')), 'Instellingen') | Out-Null; return }
        $map = $tbMap.Text.Trim().Trim('"').Trim()
        if (-not $map) { $map = $(if ($script:KanaalSlug) { Get-StandaardKanaalmap $script:KanaalSlug } else { Get-StandaardClipsmap }) }
        if (-not [IO.Path]::IsPathRooted($map)) { [System.Windows.Forms.MessageBox]::Show('Kies een volledig pad voor de map met clips, bijvoorbeeld C:\Users\jij\Videos\Clips (of gebruik Bladeren).', 'Instellingen') | Out-Null; return }
        $map = [IO.Path]::GetFullPath($map).TrimEnd('\')
        # Elk kanaal een eigen map: anders kan een kanaal de clips van een ander kanaal posten.
        $anderMap = Get-AnderKanaalMetMap $map
        if ($anderMap) { [System.Windows.Forms.MessageBox]::Show(('Deze map gebruikt het kanaal "{0}" al. Kies voor elk kanaal een eigen map met clips.' -f $anderMap), 'Instellingen') | Out-Null; return }
        try { if (-not (Test-Path -LiteralPath $map)) { New-Item -ItemType Directory -Path $map -Force | Out-Null } }
        catch { [System.Windows.Forms.MessageBox]::Show(('De map "{0}" kan niet worden gemaakt.' -f $map), 'Instellingen') | Out-Null; return }
        Reload-Cfg
        $oudeTijden = (@($script:Cfg.Tijden) -join ',')
        $script:Cfg.KanaalNaam = $tbKanaal.Text.Trim()
        $script:Cfg.TwitchRegel = $tbRegel.Text.Trim()
        $script:Cfg.ClipsMap = $(if (-not $script:KanaalSlug -and $map -eq (Get-StandaardClipsmap)) { '' } else { $map })
        $script:Cfg.Games = $games.ToArray()
        $script:Cfg.Rotatie = @(($tbRot.Text -split ',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        $script:Cfg.Tijden = $tijden
        $script:Cfg.GameVerplicht = $chkGame.Checked
        $script:Cfg.OrigineelVerplicht = $chkOrig.Checked
        $script:Cfg.Ingesteld = $true
        Save-Cfg; Set-Folders
        foreach ($sub in @($VandaagDir, $GepostDir, $MuziekDir)) { if (-not (Test-Path -LiteralPath $sub)) { New-Item -ItemType Directory -Path $sub -Force | Out-Null } }
        # Andere posttijden? Dan de Windows-taak bijwerken.
        if ((Get-AutoTask) -and $oudeTijden -ne ($tijden -join ',')) {
            try { Set-AutoTask $true -HoudPauze }
            catch { [System.Windows.Forms.MessageBox]::Show(('De nieuwe posttijden konden niet in de Windows-taak worden gezet: {0}' -f $_.Exception.Message), 'Instellingen') | Out-Null }
        }
        $d.DialogResult = 'OK'; $d.Close()
    })
    $cancel.Add_Click({ $d.Close() })
    if ($env:CLIPPOSTER_SCREENSHOT_SETTINGS) {
        $st = New-Object System.Windows.Forms.Timer; $st.Interval = 1200
        $st.Add_Tick({ $st.Stop(); Save-Shot $d $env:CLIPPOSTER_SCREENSHOT_SETTINGS; $d.Close() })
        $d.Add_Shown({ $st.Start() })
    }
    return ($d.ShowDialog($form) -eq 'OK')
}

# ---------------------------------------------------------------- TikTok en Instagram (vensters)
# Voorbeeldbeeld van een clip (eerste seconde), als ffmpeg er is. Anders $null.
function Get-Voorbeeld([string]$path) {
    $ff = Find-Ffmpeg
    if (-not $ff) { return $null }
    $jpg = Join-Path $env:TEMP ('kliplab-voorbeeld-{0}.jpg' -f [guid]::NewGuid().ToString('N'))
    try {
        [void](Invoke-Native $ff @('-v', 'error', '-y', '-ss', '1', '-i', $path, '-frames:v', '1', '-vf', 'scale=432:-2', '-q:v', '4', $jpg))
        if (-not (Test-Path -LiteralPath $jpg)) { return $null }
        $ms = New-Object IO.MemoryStream(, [IO.File]::ReadAllBytes($jpg))
        return [System.Drawing.Image]::FromStream($ms)
    } catch { return $null } finally { Remove-Item -LiteralPath $jpg -ErrorAction SilentlyContinue }
}
# Lengte van een video in seconden (ffprobe, anders de gegevens die Windows zelf bijhoudt). 0 = onbekend.
function Get-VideoSeconden([string]$path) {
    $ff = Find-Ffmpeg
    if ($ff) { try { $d = Get-MediaDuration $ff $path; if ($d -gt 0) { return $d } } catch { } }
    try {
        $sh = New-Object -ComObject Shell.Application
        $it = $sh.Namespace((Split-Path -Parent $path)).ParseName((Split-Path -Leaf $path))
        $v = $it.ExtendedProperty('System.Media.Duration')
        if ($v) { return ([double]$v / 10000000) }
    } catch { }
    return 0
}
function New-Voorbeeld($parent, [string]$path, [int]$x, [int]$y) {
    $pb = New-Object System.Windows.Forms.PictureBox
    $pb.Location = New-Object System.Drawing.Point($x, $y); $pb.Size = New-Object System.Drawing.Size(216, 384)
    $pb.SizeMode = 'Zoom'; $pb.BackColor = $Kleur.Input
    $parent.Controls.Add($pb)
    $img = Get-Voorbeeld $path
    if ($img) { $pb.Image = $img } else {
        $l = New-Lbl $pb "Geen voorbeeldbeeld`n(ffmpeg ontbreekt).`nKlik op Video bekijken." 12 160 $Letter.Small $Kleur.Muted
    }
    $b = New-Btn $parent 'Video bekijken' $x ($y + 392) 216 36 $Kleur.Input $null
    $b.Tag = $path
    $b.Add_Click({ param($s, $e) Start-Process ([string]$s.Tag) })
    return $pb
}
function New-Vink($parent, [string]$text, [int]$x, [int]$y) {
    $c = New-Object System.Windows.Forms.CheckBox
    $c.Text = $text; $c.Location = New-Object System.Drawing.Point($x, $y); $c.AutoSize = $true; $c.ForeColor = $Kleur.Text; $c.BackColor = [System.Drawing.Color]::Transparent
    $parent.Controls.Add($c); return $c
}

# Postvenster voor TikTok. Volgt de eisen van TikTok voor Direct Post (Content Sharing Guidelines):
# vers opgehaalde accountgegevens, zichtbaarheid zonder standaardkeuze, interacties standaard uit,
# bekendmaking van reclame, toestemmingstekst met links, voorbeeld, pas uploaden na de klik op Posten.
function Send-TikTokInbox($c) {
    $r = Send-TikTokInboxStil $c { [System.Windows.Forms.Application]::DoEvents() }
    if ($r.Ok) { Set-Status $r.Tekst } else { [void][System.Windows.Forms.MessageBox]::Show($r.Tekst, 'TikTok') }
    return [bool]$r.Ok
}
function Show-TikTokPost($c) {
    # Is deze clip al eens gestuurd zonder dat het antwoord aankwam? Eerst nakijken, anders staat hij er dubbel op.
    switch (Get-TikTokVorige $c) {
        'gepost' {
            [void][System.Windows.Forms.MessageBox]::Show('Deze clip staat al op TikTok: de vorige keer is toch gelukt. Kliplab heeft dat nu genoteerd.', 'TikTok')
            return $true
        }
        'inbox' {
            if ([System.Windows.Forms.MessageBox]::Show('Deze clip staat al in je TikTok-inbox. Maak hem af in de TikTok-app. Toch nog een keer sturen?', 'TikTok', 'YesNo', 'Question', 'Button2') -ne 'Yes') { return $true }
        }
        'bezig' {
            $sinds = [string](Get-State $c.Key).ttTijd
            if ([System.Windows.Forms.MessageBox]::Show(('Deze clip is op {0} al naar TikTok gestuurd, maar TikTok heeft nog niet bevestigd dat hij erop staat. Kijk eerst op je TikTok-profiel. Toch nog een keer plaatsen?' -f $sinds), 'TikTok', 'YesNo', 'Warning', 'Button2') -ne 'Yes') { return $false }
        }
    }
    if ((Get-TikTokModus) -eq 'inbox') { return (Send-TikTokInbox $c) }
    try { $info = Get-TikTokCreator }
    catch {
        $f = [string]$_.Exception.Message; $u = Get-TikTokUitleg $f
        [System.Windows.Forms.MessageBox]::Show(('Posten naar TikTok kan nu niet.' + "`n`n" + $(if ($u) { $u } else { $f })), 'TikTok') | Out-Null
        return $false
    }
    $k = Get-Koppeling $TikTokFile
    $goedgekeurd = [bool]$k.Goedgekeurd
    $script:ttGepost = $false; $script:ttJob = $null; $script:ttPublish = ''; $script:ttStart = $null; $script:ttLaatst = $null
    $opties = @(@($info.privacy_level_options) | ForEach-Object { [string]$_ })
    $maxSec = [int]$info.max_video_post_duration_sec
    $lengte = Get-VideoSeconden $c.Mp4

    $d = New-Object System.Windows.Forms.Form
    if (Get-Command Kliplab-DonkereTitel -ErrorAction SilentlyContinue) { Kliplab-DonkereTitel $d }
    $d.Text = 'Posten naar TikTok - Kliplab'
    $d.ClientSize = New-Object System.Drawing.Size(830, 720)
    $d.StartPosition = 'CenterParent'; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.BackColor = $Kleur.Bg; $d.ForeColor = $Kleur.Text; $d.Font = $Letter.Body
    $tipD = New-Object System.Windows.Forms.ToolTip
    $card = New-Card $d 16 16 798 628
    [void](New-Voorbeeld $card $c.Mp4 20 20)
    $x = 256; $w = 522
    $null = New-Lbl $card 'Posten naar TikTok' $x 16 $Letter.App $Kleur.Text
    $av = New-Object System.Windows.Forms.PictureBox
    $av.Location = New-Object System.Drawing.Point($x, 58); $av.Size = New-Object System.Drawing.Size(28, 28); $av.SizeMode = 'Zoom'
    $card.Controls.Add($av)
    try { if ($info.creator_avatar_url) { $av.LoadAsync([string]$info.creator_avatar_url) } } catch { }
    $null = New-Lbl $card ('Account:  {0}  (@{1})' -f (Repair-Utf8 ([string]$info.creator_nickname)), [string]$info.creator_username) ($x + 36) 62 $Letter.Head $Kleur.Text
    $y = 96
    # Opmerkingen bovenaan: app nog niet goedgekeurd, en wat de soort kanaal vraagt. TikTok wil dat bekendmaken
    # standaard uit staat en dat je zelf kiest wie de video ziet: Kliplab zegt het dus alleen.
    $prof = Get-KanaalProfiel
    $notities = @()
    if (-not $goedgekeurd) { $notities += 'Je TikTok-app is nog niet goedgekeurd door TikTok. Tot dan kun je alleen posten met "Alleen ik" en moet je account op privé staan.' }
    if ($c.Reclame) { $notities += ('Deze video is reclame' + $(if ($c.Merk) { ' voor ' + $c.Merk } else { '' }) + ': zet "Inhoud bekendmaken" aan en kies Merkcontent of je eigen merk.') }
    elseif ($prof.EigenMerk) { $notities += 'Promoot je hier je eigen bedrijf? Zet dan "Inhoud bekendmaken" aan en kies "Je eigen merk".' }
    if ($prof.NietOpenbaar) { $notities += 'Dit kanaal is voor familie en vrienden: kies bij zichtbaarheid "Vrienden" of "Alleen ik".' }
    $tekstHoog = 96
    if ($notities.Count) {
        # Het tekstvak wordt lager zodat het venster even hoog blijft (ook op een klein scherm).
        $nh = @(34, 52, 70)[[math]::Min(3, $notities.Count) - 1]
        $n = New-Lbl $card ($notities -join ' ') $x $y $Letter.Small $Kleur.Amber
        $n.AutoSize = $false; $n.Size = New-Object System.Drawing.Size($w, $nh); $y += $nh + 4
        $tekstHoog = 96 - ($nh - 34)
    }
    $null = New-Lbl $card 'TITEL EN HASHTAGS  (je kunt alles aanpassen)' $x $y $Letter.Badge $Kleur.Muted
    $tbT = New-Object System.Windows.Forms.TextBox
    $tbT.Multiline = $true; $tbT.ScrollBars = 'Vertical'; $tbT.MaxLength = 2200
    $tbT.Location = New-Object System.Drawing.Point($x, ($y + 20)); $tbT.Size = New-Object System.Drawing.Size($w, $tekstHoog)
    Set-Input $tbT; $tbT.Text = (Get-TikTokTekst $c); $card.Controls.Add($tbT)
    $y += $tekstHoog + 30
    $null = New-Lbl $card 'WIE MAG DEZE VIDEO ZIEN?' $x $y $Letter.Badge $Kleur.Muted
    $cmb = New-RondeKeuze
    $cmb.DropDownStyle = 'DropDownList'; $cmb.FlatStyle = 'Flat'; $cmb.BackColor = $Kleur.Input; $cmb.ForeColor = $Kleur.Text
    $cmb.DrawMode = 'OwnerDrawFixed'; $cmb.ItemHeight = 22
    $cmb.Location = New-Object System.Drawing.Point($x, ($y + 20)); $cmb.Size = New-Object System.Drawing.Size(320, 28)
    foreach ($o in $opties) { [void]$cmb.Items.Add($o) }
    $card.Controls.Add($cmb)
    $y += 58
    $null = New-Lbl $card 'TOESTAAN  (staat standaard uit)' $x $y $Letter.Badge $Kleur.Muted
    $chkR = New-Vink $card 'Reacties' $x ($y + 20)
    $chkD = New-Vink $card 'Duet' ($x + 120) ($y + 20)
    $chkS = New-Vink $card 'Stitch' ($x + 220) ($y + 20)
    foreach ($p in @(@($chkR, [bool]$info.comment_disabled, 'Reacties'), @($chkD, [bool]$info.duet_disabled, 'Duet'), @($chkS, [bool]$info.stitch_disabled, 'Stitch'))) {
        if ($p[1]) { $p[0].Enabled = $false; $p[0].ForeColor = $Kleur.Muted; $tipD.SetToolTip($p[0], ('{0} staat uit in je TikTok-instellingen.' -f $p[2])) }
    }
    # AI-label (is_aigc): staat aan bij een kanaal met echt ogende AI-beelden of een nagemaakte stem.
    $null = New-Lbl $card 'LABEL' ($x + 330) $y $Letter.Badge $Kleur.Muted
    $chkAi = New-Vink $card 'AI-gemaakt' ($x + 330) ($y + 20)
    $chkAi.Checked = [bool]$prof.AiLabel
    $tipD.SetToolTip($chkAi, 'TikTok zet er dan een label bij dat de video met AI gemaakt is.')
    $y += 56
    $chkB = New-Vink $card 'Inhoud bekendmaken: deze video promoot een merk, product of dienst' $x $y
    $pnlB = New-Object System.Windows.Forms.Panel
    $pnlB.Location = New-Object System.Drawing.Point(($x + 20), ($y + 26)); $pnlB.Size = New-Object System.Drawing.Size(($w - 20), 108); $pnlB.BackColor = $Kleur.Card; $pnlB.Visible = $false
    $card.Controls.Add($pnlB)
    $chkEigen = New-Vink $pnlB 'Je eigen merk' 0 0
    $null = New-Lbl $pnlB 'Je promoot jezelf of je eigen bedrijf.' 18 22 $Letter.Small $Kleur.Muted
    $chkMerk = New-Vink $pnlB 'Merkcontent' 0 44
    $lblMerk = New-Lbl $pnlB 'Je promoot een ander merk of een derde partij.' 18 66 $Letter.Small $Kleur.Muted
    $lblLabel = New-Lbl $pnlB '' 0 88 $Letter.Small $Kleur.Amber
    $y += 140
    $lnk = New-Object System.Windows.Forms.LinkLabel
    $lnk.Location = New-Object System.Drawing.Point($x, $y); $lnk.Size = New-Object System.Drawing.Size($w, 40)
    $lnk.LinkColor = $Kleur.Accent; $lnk.ActiveLinkColor = $Kleur.Accent2; $lnk.ForeColor = $Kleur.Text; $lnk.BackColor = $Kleur.Card
    $lnk.Add_LinkClicked({ param($s, $e) Start-Process ([string]$e.Link.LinkData) })
    $card.Controls.Add($lnk)
    $y += 42
    $null = New-Lbl $card 'Na het posten kan het een paar minuten duren voordat de video op je profiel staat.' $x $y $Letter.Small $Kleur.Muted
    $lblVoort = New-Lbl $card '' $x ($y + 26) $Letter.Head $Kleur.Text
    $lblVoort.AutoSize = $false; $lblVoort.Size = New-Object System.Drawing.Size($w, 44)

    $lblReden = New-Lbl $d '' 16 662 $Letter.Small $Kleur.Amber
    $lblReden.AutoSize = $false; $lblReden.Size = New-Object System.Drawing.Size(360, 40)
    $btnPost = New-Btn $d 'Posten naar TikTok' 574 656 240 48 $Kleur.Black $Letter.Head
    $btnAnn = New-Btn $d 'Annuleren' 400 656 160 48 $Kleur.Card $null

    $script:ttVorige = -1
    $cmb.Add_DrawItem({
        param($s, $e)
        if ($e.Index -lt 0) { return }
        $code = [string]$s.Items[$e.Index]
        $naam = if ($TikTokPrivacyNaam.Contains($code)) { $TikTokPrivacyNaam[$code] } else { $code }
        $uit = ($code -eq 'SELF_ONLY' -and $chkMerk.Checked)
        if ($uit) { $naam += '  (kan niet bij merkcontent)' }
        $sel = ($e.State -band [System.Windows.Forms.DrawItemState]::Selected) -ne 0
        $e.Graphics.FillRectangle((Get-Brush $(if ($sel -and -not $uit) { $Kleur.Accent2 } else { $Kleur.Input })), $e.Bounds)
        [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $naam, $Letter.Body, $e.Bounds, $(if ($uit) { $Kleur.Muted } else { $Kleur.Text }), [System.Windows.Forms.TextFormatFlags]'VerticalCenter,Left')
    })
    $update = {
        $code = if ($cmb.SelectedIndex -ge 0) { [string]$cmb.SelectedItem } else { '' }
        $pnlB.Visible = $chkB.Checked
        if (-not $chkB.Checked) { $chkEigen.Checked = $false; $chkMerk.Checked = $false }
        # Merkcontent kan niet privé: bij "Alleen ik" gaat Merkcontent uit, met uitleg.
        if ($code -eq 'SELF_ONLY') {
            $chkMerk.Checked = $false; $chkMerk.Enabled = $false
            $lblMerk.Text = 'Kan niet bij "Alleen ik": merkcontent moet zichtbaar zijn voor anderen.'
        } else { $chkMerk.Enabled = $true; $lblMerk.Text = 'Je promoot een ander merk of een derde partij.' }
        $lblLabel.Text = $(if ($chkMerk.Checked) { 'Je video krijgt het label "Paid partnership" (betaalde samenwerking).' } elseif ($chkEigen.Checked) { 'Je video krijgt het label "Promotional content" (promotie).' } else { '' })
        $lnk.Links.Clear()
        if ($chkMerk.Checked) {
            $lnk.Text = 'Door te posten ga je akkoord met de Branded Content Policy en de Music Usage Confirmation van TikTok.'
            $i1 = $lnk.Text.IndexOf('Branded Content Policy'); [void]$lnk.Links.Add($i1, 22, 'https://www.tiktok.com/legal/page/global/bc-policy/en')
        } else {
            $lnk.Text = 'Door te posten ga je akkoord met de Music Usage Confirmation van TikTok.'
        }
        $i2 = $lnk.Text.IndexOf('Music Usage Confirmation'); [void]$lnk.Links.Add($i2, 24, 'https://www.tiktok.com/legal/page/global/music-usage-confirmation/en')
        $reden = ''
        if ($maxSec -gt 0 -and $lengte -gt $maxSec) { $reden = ('Deze video duurt {0} seconden; jouw account mag maximaal {1} seconden posten.' -f [int][math]::Ceiling($lengte), $maxSec) }
        elseif (-not $code) { $reden = 'Kies eerst wie de video mag zien.' }
        elseif ($chkB.Checked -and -not ($chkEigen.Checked -or $chkMerk.Checked)) { $reden = 'Kies "Je eigen merk", "Merkcontent" of allebei (of zet bekendmaken uit).' }
        elseif ($c.Reclame -and -not ($chkB.Checked -and ($chkEigen.Checked -or $chkMerk.Checked))) { $reden = 'Deze video is reclame: zet "Inhoud bekendmaken" aan en kies Merkcontent of je eigen merk.' }
        elseif (-not $goedgekeurd -and $code -ne 'SELF_ONLY') { $reden = 'Zolang je TikTok-app niet is goedgekeurd, kan alleen "Alleen ik".' }
        $lblReden.Text = $reden
        $btnPost.Enabled = (-not $reden) -and (-not $script:ttJob) -and (-not $script:ttGepost)
        $tipD.SetToolTip($lblReden, $reden)
        $cmb.Invalidate()
    }
    $cmb.Add_SelectedIndexChanged({
        if ($cmb.SelectedIndex -ge 0 -and [string]$cmb.SelectedItem -eq 'SELF_ONLY' -and $chkMerk.Checked) {
            $cmb.SelectedIndex = $script:ttVorige
            $lblReden.Text = 'Merkcontent kan niet op "Alleen ik" staan. Kies een andere zichtbaarheid.'
            return
        }
        $script:ttVorige = $cmb.SelectedIndex
        & $update
    })
    foreach ($ch in @($chkB, $chkEigen, $chkMerk)) { $ch.Add_CheckedChanged({ & $update }) }
    $tbT.Add_TextChanged({ & $update })

    $ttTimer = New-Object System.Windows.Forms.Timer; $ttTimer.Interval = 1000
    $ttTimer.Add_Tick({
        if ($script:ttJob) {
            if ($script:ttJob.State -in 'Running', 'NotStarted') { $lblVoort.Text = ('Uploaden naar TikTok... ({0} sec)' -f [int]((Get-Date) - $script:ttStart).TotalSeconds); return }
            $out = [string](Receive-Job $script:ttJob | Select-Object -Last 1)
            Remove-Job $script:ttJob -Force; $script:ttJob = $null
            if ($out -notmatch '^(OK|ONZEKER)\|') {
                $ttTimer.Stop()
                $f = $out -replace '^FOUT\|', ''; $u = Get-TikTokUitleg $f
                $lblVoort.ForeColor = $Kleur.Amber; $lblVoort.Text = 'Mislukt: ' + $(if ($u) { $u } else { $f })
                Write-Log ('TikTok mislukt: ' + $f)
                foreach ($ctl in @(@($tbT, $cmb, $chkB, $pnlB) + $script:ttVinken)) { $ctl.Enabled = $true }
                & $update; return
            }
            $script:ttPublish = $out.Split('|')[1]
            Set-TikTokBezig $c.Key $script:ttPublish
            Write-Log ('TikTok: ' + $(if ($out -like 'ONZEKER|*') { 'verstuurd, maar geen antwoord' } else { 'geüpload' }) + ', publish_id ' + $script:ttPublish)
            $script:ttLaatst = [datetime]::MinValue
        }
        if (-not $script:ttPublish) { $ttTimer.Stop(); return }
        if (((Get-Date) - $script:ttLaatst).TotalSeconds -lt 4) { return }
        $script:ttLaatst = Get-Date
        try { $st = Get-TikTokStatus $script:ttPublish } catch { $lblVoort.Text = 'Status ophalen lukte even niet, opnieuw... (sluiten mag: Kliplab kijkt het later na)'; return }
        switch ([string]$st.status) {
            'PUBLISH_COMPLETE' {
                $ttTimer.Stop(); $script:ttPublish = ''
                Set-TikTokGepost $c
                $script:ttGepost = $true
                $lblVoort.ForeColor = $Kleur.Green; $lblVoort.Text = 'Gepost op TikTok! Het kan een paar minuten duren voordat hij op je profiel staat.'
                Write-Log ('Op TikTok gezet: ' + $c.Title)
                Send-Phone 'Kliplab: op TikTok' ('[{0}] {1}' -f $c.Game, $c.Title) 'low'
                $btnAnn.Text = 'Sluiten'; $btnPost.Enabled = $false
            }
            'FAILED' {
                $ttTimer.Stop(); $script:ttPublish = ''
                Set-TikTokBezig $c.Key ''
                $u = Get-TikTokUitleg ([string]$st.fail_reason)
                $lblVoort.ForeColor = $Kleur.Amber; $lblVoort.Text = 'TikTok heeft de post niet geplaatst: ' + $(if ($u) { $u } else { [string]$st.fail_reason })
                Write-Log ('TikTok mislukt: ' + [string]$st.fail_reason)
                foreach ($ctl in @(@($tbT, $cmb, $chkB, $pnlB) + $script:ttVinken)) { $ctl.Enabled = $true }
                & $update
            }
            default {
                $lblVoort.Text = ('TikTok verwerkt je video... ({0} sec)' -f [int]((Get-Date) - $script:ttStart).TotalSeconds)
                if (((Get-Date) - $script:ttStart).TotalMinutes -gt 15) {
                    $ttTimer.Stop(); $script:ttPublish = ''
                    $lblVoort.Text = 'TikTok is nog bezig met verwerken. Kijk over een tijdje op je TikTok-profiel. Kliplab onthoudt dit en kijkt het na voordat deze clip nog een keer gaat.'
                }
            }
        }
    })
    $btnPost.Add_Click({
        & $update
        if (-not $btnPost.Enabled) { return }
        try { $token = Get-TikTokToken } catch { $lblVoort.ForeColor = $Kleur.Amber; $lblVoort.Text = $_.Exception.Message; return }
        $post = @{
            title = $tbT.Text.Trim(); privacy_level = [string]$cmb.SelectedItem
            disable_comment = (-not $chkR.Checked); disable_duet = (-not $chkD.Checked); disable_stitch = (-not $chkS.Checked)
            brand_content_toggle = [bool]$chkMerk.Checked; brand_organic_toggle = [bool]$chkEigen.Checked
            video_cover_timestamp_ms = 1000; is_aigc = [bool]$chkAi.Checked
        }
        $script:ttVinken = @(@($chkR, $chkD, $chkS, $chkAi) | Where-Object { $_.Enabled })
        foreach ($ctl in @($tbT, $cmb, $chkB, $pnlB, $chkR, $chkD, $chkS, $chkAi)) { $ctl.Enabled = $false }
        $btnPost.Enabled = $false; $lblVoort.ForeColor = $Kleur.Text
        $script:ttStart = Get-Date
        Write-Log ('TikTok: uploaden ' + (Split-Path $c.Mp4 -Leaf) + ' (' + $post.privacy_level + ')')
        $script:ttJob = Start-Job -ScriptBlock $TikTokJob -ArgumentList $token, $c.Mp4, ($post | ConvertTo-Json -Compress), 'direct'
        $ttTimer.Start()
    })
    $btnAnn.Add_Click({ $d.Close() })
    $d.Add_FormClosing({
        param($s, $e)
        if ($script:ttJob) {
            [System.Windows.Forms.MessageBox]::Show('De upload naar TikTok loopt nog. Wacht even tot hij klaar is.', 'TikTok') | Out-Null
            $e.Cancel = $true
        }
    })
    & $update
    [void]$d.ShowDialog($form)
    $ttTimer.Stop(); $ttTimer.Dispose()
    return $script:ttGepost
}

# Postvenster voor Instagram (Reel).
function Show-InstaPost($c) {
    $k = Get-Koppeling $InstaFile
    if (-not (Test-InstaGekoppeld)) { [System.Windows.Forms.MessageBox]::Show('Koppel eerst Instagram (Instellingen > Koppelingen > Instagram en TikTok koppelen).', 'Instagram') | Out-Null; return $false }
    $script:igGepost = $false; $script:igJob = $null; $script:igStart = $null
    $d = New-Object System.Windows.Forms.Form
    if (Get-Command Kliplab-DonkereTitel -ErrorAction SilentlyContinue) { Kliplab-DonkereTitel $d }
    $d.Text = 'Posten naar Instagram - Kliplab'
    $d.ClientSize = New-Object System.Drawing.Size(830, 560)
    $d.StartPosition = 'CenterParent'; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.BackColor = $Kleur.Bg; $d.ForeColor = $Kleur.Text; $d.Font = $Letter.Body
    $card = New-Card $d 16 16 798 468
    [void](New-Voorbeeld $card $c.Mp4 20 20)
    $x = 256; $w = 522
    $null = New-Lbl $card 'Posten naar Instagram (Reel)' $x 16 $Letter.App $Kleur.Text
    $null = New-Lbl $card ('Account:  @{0}' -f [string]$k.IgNaam) $x 62 $Letter.Head $Kleur.Text
    $null = New-Lbl $card 'BIJSCHRIFT MET HASHTAGS  (je kunt alles aanpassen)' $x 100 $Letter.Badge $Kleur.Muted
    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Multiline = $true; $tb.ScrollBars = 'Vertical'; $tb.MaxLength = 2200
    $tb.Location = New-Object System.Drawing.Point($x, 120); $tb.Size = New-Object System.Drawing.Size($w, 150)
    Set-Input $tb; $tb.Text = Get-InstaCaption $c; $card.Controls.Add($tb)
    $chkFeed = New-Vink $card 'Ook in je feed tonen (niet alleen bij Reels)' $x 284
    $chkFeed.Checked = $true
    $null = New-Lbl $card 'Instagram verwerkt de video na het uploaden. Dat duurt meestal 1 tot 3 minuten.' $x 318 $Letter.Small $Kleur.Muted
    $lblVoort = New-Lbl $card '' $x 350 $Letter.Head $Kleur.Text
    $lblVoort.AutoSize = $false; $lblVoort.Size = New-Object System.Drawing.Size($w, 60)
    if ((Get-KanaalProfiel).NietOpenbaar) {
        $nf = New-Lbl $card 'Let op: dit kanaal is voor familie en vrienden, maar een Instagram-account dat via Kliplab post is zakelijk of creator, en dus altijd openbaar.' $x 414 $Letter.Small $Kleur.Amber
        $nf.AutoSize = $false; $nf.Size = New-Object System.Drawing.Size($w, 40)
    }
    $btnPost = New-Btn $d 'Posten naar Instagram' 574 496 240 48 $Kleur.Accent $Letter.Head
    $btnAnn = New-Btn $d 'Annuleren' 400 496 160 48 $Kleur.Card $null
    $igTimer = New-Object System.Windows.Forms.Timer; $igTimer.Interval = 1000
    $igTimer.Add_Tick({
        if (-not $script:igJob) { $igTimer.Stop(); return }
        $sec = [int]((Get-Date) - $script:igStart).TotalSeconds
        if ($script:igJob.State -in 'Running', 'NotStarted') { $lblVoort.Text = ('Uploaden en verwerken bij Instagram... ({0} sec)' -f $sec); return }
        $igTimer.Stop()
        $out = [string](Receive-Job $script:igJob | Select-Object -Last 1)
        Remove-Job $script:igJob -Force; $script:igJob = $null
        $msg = Complete-Insta $c $out
        if ($out -like 'OK|*') {
            $script:igGepost = $true
            $lblVoort.ForeColor = $Kleur.Green; $lblVoort.Text = $msg
            $btnAnn.Text = 'Sluiten'
        } else {
            $lblVoort.ForeColor = $Kleur.Amber; $lblVoort.Text = $msg
            $tb.Enabled = $true; $chkFeed.Enabled = $true; $btnPost.Enabled = $true
        }
    })
    $btnPost.Add_Click({
        $tok = Get-InstaToken
        if (-not $tok) { $lblVoort.Text = 'Instagram moet opnieuw gekoppeld worden (Instellingen > Koppelingen > Instagram en TikTok koppelen).'; return }
        $tb.Enabled = $false; $chkFeed.Enabled = $false; $btnPost.Enabled = $false
        $lblVoort.ForeColor = $Kleur.Text
        $script:igStart = Get-Date
        Write-Log ('Instagram: uploaden ' + (Split-Path $c.Mp4 -Leaf))
        $script:igJob = Start-Job -ScriptBlock $InstaJob -ArgumentList $tok, ([string]$k.IgId), $c.Mp4, $tb.Text.Trim(), ([bool]$chkFeed.Checked), $MetaVersie, (Get-InstaBasis $k), 5, (Get-InstaBezig $c.Key), $false, ([string](Find-Ffmpeg))
        $igTimer.Start()
    })
    $btnAnn.Add_Click({ $d.Close() })
    $d.Add_FormClosing({
        param($s, $e)
        if ($script:igJob) { [System.Windows.Forms.MessageBox]::Show('De upload naar Instagram loopt nog. Wacht even tot hij klaar is.', 'Instagram') | Out-Null; $e.Cancel = $true }
    })
    [void]$d.ShowDialog($form)
    $igTimer.Stop(); $igTimer.Dispose()
    return $script:igGepost
}

# Venster "Socials koppelen": TikTok en Instagram koppelen, ontkoppelen en instellen.
function Show-Socials {
    $d = New-Object System.Windows.Forms.Form
    if (Get-Command Kliplab-DonkereTitel -ErrorAction SilentlyContinue) { Kliplab-DonkereTitel $d }
    $d.Text = 'Socials koppelen - Kliplab'
    if ($script:KanaalSlug) { $d.Text = 'Socials koppelen voor ' + (Get-KanaalTekst) + ' - Kliplab' }
    $d.ClientSize = New-Object System.Drawing.Size(700, 750)
    $d.StartPosition = 'CenterParent'; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.BackColor = $Kleur.Bg; $d.ForeColor = $Kleur.Text; $d.Font = $Letter.Body

    function New-Sectie([string]$titel, [int]$y, [int]$h) {
        $cd = New-Card $d 16 $y 668 $h
        $null = New-Lbl $cd $titel 20 14 $Letter.Big $Kleur.Text
        return $cd
    }
    $script:EigenCtl = New-Object System.Collections.ArrayList
    function New-Invoer($parent, [string]$label, [int]$x, [int]$y, [int]$w, [bool]$geheim) {
        [void]$script:EigenCtl.Add((New-Lbl $parent $label $x $y $Letter.Badge $Kleur.Muted))
        $t = New-Object System.Windows.Forms.TextBox
        $t.Location = New-Object System.Drawing.Point($x, ($y + 18)); $t.Size = New-Object System.Drawing.Size($w, 28)
        Set-Input $t; if ($geheim) { $t.UseSystemPasswordChar = $true }
        $parent.Controls.Add($t); [void]$script:EigenCtl.Add($t); return $t
    }
    function New-Redirect($parent, [string]$tekst, [string]$uri, [int]$y) {
        [void]$script:EigenCtl.Add((New-Lbl $parent $tekst 20 $y $Letter.Small $Kleur.Muted))
        $t = New-Object System.Windows.Forms.TextBox
        $t.Location = New-Object System.Drawing.Point(20, ($y + 20)); $t.Size = New-Object System.Drawing.Size(500, 28); $t.ReadOnly = $true
        Set-Input $t; $t.Text = $uri; $parent.Controls.Add($t)
        $b = New-Btn $parent 'Kopiëren' 528 ($y + 19) 120 30 $Kleur.Input $null
        $b.Tag = $uri; $b.Add_Click({ param($s, $e) $s.Text = $(if (Zet-Klembord ([string]$s.Tag)) { 'Gekopieerd' } else { 'Lukt niet' }) })
        [void]$script:EigenCtl.Add($t); [void]$script:EigenCtl.Add($b)
    }

    # --- TikTok
    $tt = New-Sectie 'TikTok' 16 330
    $lblTt = New-Lbl $tt '' 20 50 $Letter.Body $Kleur.Muted
    $tbKey = New-Invoer $tt 'CLIENT KEY  (uit je app op developers.tiktok.com)' 20 80 300 $false
    $tbSec = New-Invoer $tt 'CLIENT SECRET' 340 80 308 $true
    New-Redirect $tt 'Zet deze Redirect URI bij Login Kit > Desktop in je TikTok-app:' $TikTokRedirect 136
    $chkOk = New-Vink $tt 'Mijn TikTok-app is goedgekeurd door TikTok (audit gehaald): openbaar posten mag' 20 196
    [void]$script:EigenCtl.Add($chkOk)
    $btnTtK = New-Btn $tt 'TikTok koppelen' 20 236 200 40 $Kleur.Black $null
    $btnTtU = New-Btn $tt 'Ontkoppelen' 228 236 140 40 $Kleur.Input $null
    $lnkTt = New-Object System.Windows.Forms.LinkLabel
    $lnkTt.Text = 'Uitleg: zo maak je een TikTok-app en vraag je de goedkeuring aan'; $lnkTt.AutoSize = $true
    $lnkTt.Location = New-Object System.Drawing.Point(20, 290); $lnkTt.LinkColor = $Kleur.Accent; $lnkTt.BackColor = $Kleur.Card
    $lnkTt.Add_LinkClicked({ Start-Process ($HandleidingUrl + '#tiktok') }); $tt.Controls.Add($lnkTt)

    # --- Instagram
    $ig = New-Sectie 'Instagram' 362 300
    $lblIg = New-Lbl $ig '' 20 50 $Letter.Body $Kleur.Muted
    $tbApp = New-Invoer $ig 'APP-ID  (uit je app op developers.facebook.com)' 20 80 300 $false
    $tbAppS = New-Invoer $ig 'APP-GEHEIM' 340 80 308 $true
    New-Redirect $ig 'Zet deze URI bij Facebook Login > Instellingen > Geldige OAuth-omleidings-URI''s:' $InstaRedirect 136
    $chkAuto = New-Vink $ig 'Automatisch posten zet clips ook op Instagram' 20 196
    $btnIgK = New-Btn $ig 'Instagram koppelen' 20 230 200 40 $Kleur.Accent $null
    $btnIgU = New-Btn $ig 'Ontkoppelen' 228 230 140 40 $Kleur.Input $null
    $lnkIg = New-Object System.Windows.Forms.LinkLabel
    $lnkIg.Text = 'Uitleg: Instagram koppelen'; $lnkIg.AutoSize = $true
    $lnkIg.Location = New-Object System.Drawing.Point(20, 278); $lnkIg.LinkColor = $Kleur.Accent; $lnkIg.BackColor = $Kleur.Card
    $lnkIg.Add_LinkClicked({ Start-Process ($HandleidingUrl + '#instagram') }); $ig.Controls.Add($lnkIg)

    # Standaard koppelt Kliplab via de centrale Kliplab-apps (alleen inloggen). Eigen app-sleutels zijn voor ontwikkelaars.
    $kt0 = Get-Koppeling $TikTokFile; $ki0 = Get-Koppeling $InstaFile
    # Extra kanaal dat nog niets gekoppeld heeft: kijk naar de app-sleutels van het hoofdkanaal.
    if (-not $kt0) { $kt0 = Get-HoofdKoppeling 'tiktok.json' }
    if (-not $ki0) { $ki0 = Get-HoofdKoppeling 'instagram.json' }
    $heeftEigen = [bool](($kt0 -and $kt0.ClientKey -and -not $kt0.Centraal) -or ($ki0 -and $ki0.AppId -and [string]$ki0.Soort -ne 'instagram'))
    $centraalOk = (Test-Centraal 'tiktok_client_key') -or (Test-Centraal 'instagram_app_id')
    $chkEigen = New-Vink $d 'Eigen app-sleutels gebruiken (voor ontwikkelaars)' 20 672
    $chkEigen.Checked = ($heeftEigen -or -not $centraalOk)
    $toonEigen = { foreach ($ctl in $script:EigenCtl) { $ctl.Visible = [bool]$chkEigen.Checked } }
    $chkEigen.Add_Click({ & $toonEigen })
    & $toonEigen
    $lblSt = New-Lbl $d '' 16 706 $Letter.Small $Kleur.Text
    $lblSt.AutoSize = $false; $lblSt.Size = New-Object System.Drawing.Size(500, 36)
    $btnKlaar = New-Btn $d 'Klaar' 544 702 140 40 $Kleur.Card $null
    $btnKlaar.Add_Click({ $d.Close() })

    $ververs = {
        $kt = Get-Koppeling $TikTokFile
        if (Test-TikTokGekoppeld) {
            $lblTt.Text = 'Gekoppeld: ' + [string]$kt.Naam; $lblTt.ForeColor = $Kleur.Green
            $btnTtK.Text = 'Opnieuw koppelen'; $btnTtU.Enabled = $true
        } else { $lblTt.Text = 'Niet gekoppeld. TikTok gaat dan zoals eerst: video klaarzetten en zelf uploaden.'; $lblTt.ForeColor = $Kleur.Muted; $btnTtK.Text = 'TikTok koppelen'; $btnTtU.Enabled = [bool]$kt }
        if ($kt) { $tbKey.Text = [string]$kt.ClientKey; $chkOk.Checked = [bool]$kt.Goedgekeurd }
        else { $hk = Get-HoofdKoppeling 'tiktok.json'; if ($hk -and -not $hk.Centraal) { $tbKey.Text = [string]$hk.ClientKey } }
        $tbSec.Text = ''; $tbSec.Tag = $(if ($kt) { 'bewaard' } else { '' })
        $ki = Get-Koppeling $InstaFile
        if (Test-InstaGekoppeld) {
            $lblIg.Text = $(if ($ki.Pagina) { 'Gekoppeld: @{0} (pagina "{1}")' -f [string]$ki.IgNaam, [string]$ki.Pagina } else { 'Gekoppeld: @' + [string]$ki.IgNaam }); $lblIg.ForeColor = $Kleur.Green
            $btnIgK.Text = 'Opnieuw koppelen'; $btnIgU.Enabled = $true
        } else { $lblIg.Text = 'Niet gekoppeld.'; $lblIg.ForeColor = $Kleur.Muted; $btnIgK.Text = 'Instagram koppelen'; $btnIgU.Enabled = [bool]$ki }
        if ($ki) { $tbApp.Text = [string]$ki.AppId; $chkAuto.Checked = [bool]$ki.Auto }
        else { $hk = Get-HoofdKoppeling 'instagram.json'; if ($hk -and [string]$hk.Soort -ne 'instagram') { $tbApp.Text = [string]$hk.AppId } }
        $tbAppS.Text = ''
        $chkAuto.Enabled = (Test-InstaGekoppeld); $chkOk.Enabled = [bool]$kt
    }
    $btnTtK.Add_Click({
        $sec = $tbSec.Text
        if (-not $sec) { $sec = Get-Geheim (Get-Koppeling $TikTokFile) 'Secret' }
        if (-not $sec) { $sec = Get-Geheim (Get-HoofdKoppeling 'tiktok.json') 'Secret' }
        # De goedgekeurde Kliplab-app gaat voor een oude eigen app die TikTok niet heeft goedgekeurd (die kan alleen prive
        # posten). Zelf net een sleutel ingevuld? Dan die.
        $eigen = $chkEigen.Checked -and ($tbSec.Text -or $chkOk.Checked -or -not (Test-Centraal 'tiktok_client_key'))
        if (-not $eigen) { $sec = '' }
        $key = $(if ($eigen) { $tbKey.Text } else { '' })
        try { $lblSt.Text = 'Log in bij TikTok in je browser en geef toestemming...'; [void](Connect-TikTok $key $sec); $lblSt.Text = 'TikTok is gekoppeld.' }
        catch { $lblSt.ForeColor = $Kleur.Amber; $lblSt.Text = $_.Exception.Message }
        & $ververs
    })
    $btnTtU.Add_Click({
        if ([System.Windows.Forms.MessageBox]::Show('TikTok ontkoppelen? De sleutels worden van deze pc verwijderd. Toegang intrekken doe je in de TikTok-app bij Instellingen > Beveiliging > Apps en services.', 'TikTok', 'YesNo') -ne 'Yes') { return }
        Remove-Item -LiteralPath $TikTokFile -ErrorAction SilentlyContinue; Write-Log 'TikTok ontkoppeld.'; & $ververs
    })
    $chkOk.Add_Click({
        $kt = Get-Koppeling $TikTokFile
        if ($kt) { Set-Prop $kt 'Goedgekeurd' ([bool]$chkOk.Checked); Save-Koppeling $TikTokFile $kt }
    })
    $btnIgK.Add_Click({
        $sec = $tbAppS.Text
        if (-not $sec) { $sec = Get-Geheim (Get-Koppeling $InstaFile) 'Secret' }
        if (-not $sec) { $sec = Get-Geheim (Get-HoofdKoppeling 'instagram.json') 'Secret' }
        try {
            if ($chkEigen.Checked) { $lblSt.Text = 'Log in bij Facebook in je browser, kies je pagina en Instagram-account en geef toestemming...'; [void](Connect-Instagram $tbApp.Text $sec) }
            else { $lblSt.Text = 'Log in bij Instagram in je browser en geef toestemming...'; [void](Connect-InstagramCentraal) }
            # Hetzelfde Instagram-account bij twee kanalen zou clips op het verkeerde account zetten: dan niet koppelen.
            $ander = Get-AnderKanaalMetInsta
            if ($ander) {
                $ig = [string](Get-Koppeling $InstaFile).IgNaam
                Remove-Item -LiteralPath $InstaFile -ErrorAction SilentlyContinue
                Write-Log ('Instagram niet gekoppeld: @' + $ig + ' hoort al bij het kanaal "' + $ander + '".')
                throw ('Niet gekoppeld: @{0} hoort al bij het kanaal "{1}". Koppel opnieuw en kies het Instagram-account van {2}.' -f $ig, $ander, (Get-KanaalTekst))
            }
            $lblSt.Text = 'Instagram is gekoppeld.' }
        catch { $lblSt.ForeColor = $Kleur.Amber; $lblSt.Text = $_.Exception.Message }
        & $ververs
    })
    $btnIgU.Add_Click({
        if ([System.Windows.Forms.MessageBox]::Show('Instagram ontkoppelen? De sleutels worden van deze pc verwijderd. Toegang intrekken doe je op Facebook bij Instellingen > Bedrijfsintegraties.', 'Instagram', 'YesNo') -ne 'Yes') { return }
        Remove-Item -LiteralPath $InstaFile -ErrorAction SilentlyContinue; Write-Log 'Instagram ontkoppeld.'; & $ververs
    })
    $chkAuto.Add_Click({
        $ki = Get-Koppeling $InstaFile
        if ($ki) { Set-Prop $ki 'Auto' ([bool]$chkAuto.Checked); Save-Koppeling $InstaFile $ki }
    })
    & $ververs
    [void]$d.ShowDialog($form)
}

# ---------------------------------------------------------------- knoppen (ook gebruikt door Kliplab)
# Geeft een zin terug over waar de tekst staat: op het klembord, of (als dat niet lukte) in het tekstbestand.
function Prepare-TikTok($c) {
    $kb = Zet-Klembord (Get-TikTokTekst $c)
    Start-Process explorer.exe -ArgumentList ('/select,"{0}"' -f $c.Mp4)
    Start-Process 'https://www.tiktok.com/tiktokstudio/upload'
    if ($kb) { return 'De tekst staat op je klembord: plak hem met Ctrl+V.' }
    return 'De tekst kopiëren lukte niet: open het tekstbestand naast de video en kopieer hem daar.'
}
# Deze functies verwachten dat het venster Set-Status, Refresh-List en Get-Selected heeft (de Clip-poster
# zelf, of de pagina Posten in Kliplab).
$HandleidingUrl = 'https://freddydenhaan.com/clip-poster/handleiding.html'
# Zelf posten van een clip waar iets van je privélijst in zit (of in de titel of tekst die je net typte): eerst vragen.
function Vraag-Prive($c, [string]$extra = '') {
    $r = $(if ($c.Prive -and $c.Nakijken) { [string]$c.Nakijken } elseif ($c.Prive -eq 'gevonden') { 'eerst zelf nakijken: iets van je privélijst' } elseif ($c.Prive) { 'nog niet beluisterd voor je privélijst' } else { '' })
    if (-not $r -and $extra) { $o = @(Prive-Zoek (Prive-Lees $script:TelefoonMap) $extra); if ($o.Count) { $r = 'in de titel of tekst staat iets van je privélijst' + $(if ($o[0]) { ' (' + ((@($o) | Where-Object { $_ }) -join ', ') + ')' } else { '' }) } }
    if (-not $r) { return $true }
    return ([System.Windows.Forms.MessageBox]::Show(('Let op: ' + $r + '. Toch posten?'), 'Privélijst', 'YesNo', 'Warning') -eq 'Yes')
}
function Invoke-PostTikTok {
    $c = Get-Selected; if (-not $c) { return }
    if (-not (Vraag-Prive $c)) { return }
    if (Test-TikTokGekoppeld) {
        if (Show-TikTokPost $c) {
            if (-not $c.TikTok) { Set-Status 'Staat in je TikTok-inbox. Maak hem af in de TikTok-app; Kliplab vinkt hem daarna zelf af.' }
            elseif ($c.Gepost) { try { Move-ToGepost $c; Set-Status ('Op TikTok gezet. Klaar en verplaatst naar ' + $GepostDir) } catch { Set-Status 'Op TikTok gezet.' } } else { Set-Status 'Op TikTok gezet. Nog niet op YouTube, dus hij blijft in de wachtrij.' }
        }
        Refresh-List; return
    }
    $waar = Prepare-TikTok $c; Set-Status ('De video is geselecteerd in Verkenner: sleep hem naar TikTok. ' + $waar)
}
function Invoke-PostInsta { $c = Get-Selected; if ($c -and (Vraag-Prive $c)) { [void](Show-InstaPost $c); Refresh-List } }
function Invoke-Socials { Show-Socials; Refresh-List }
function Invoke-TikTokKlaar {
    $c = Get-Selected; if (-not $c) { return }
    Reload-State; $s = Get-State $c.Key; $s.tiktok = $true; Save-Status
    $c.Gepost = [bool]([string]$s.youtube)
    if ($c.Gepost) { Move-ToGepost $c; Set-Status ('Klaar en verplaatst naar ' + $GepostDir) } else { Set-Status 'Gemarkeerd als op TikTok. Nog niet op YouTube, dus hij blijft in de wachtrij.' }
    Refresh-List
}
# TikTok-ronde: alle clips die al op YouTube staan maar nog niet op TikTok, een voor een.
function Invoke-TikTokRonde {
    Refresh-List
    $todo = @(Get-TikTokBeste $script:All | ForEach-Object { $_.Clip })
    if (-not $todo.Count) { Set-Status 'Er hoeft niets naar TikTok.'; return }
    $i = 0
    foreach ($c in $todo) {
        $i++
        if (Test-TikTokGekoppeld) {
            if (Show-TikTokPost $c) { if ($c.TikTok) { try { Move-ToGepost $c } catch { Set-Status ('Verplaatsen mislukt (bestand in gebruik?): ' + $_.Exception.Message) } } }
            elseif ($i -lt $todo.Count -and [System.Windows.Forms.MessageBox]::Show('Doorgaan met de volgende clip?', 'TikTok-ronde', 'YesNo') -ne 'Yes') { break }
            continue
        }
        $waar = Prepare-TikTok $c
        $slot = Get-NextTikTokSlot
        $plan = if ($slot) { ("Plan hem in TikTok in op: {0}  (bij 'Inplannen' onderaan de uploadpagina)." -f $slot.ToString('dddd d MMMM HH:mm', [Globalization.CultureInfo]'nl-NL')) } else { 'TikTok kan maar 10 dagen vooruit plannen: post deze gewoon meteen.' }
        $vraag = ("Clip {0} van {1}: {2}`n`nDe video is geselecteerd in Verkenner: sleep hem naar TikTok.`n{4}`n{3}`n`nJa = staat op TikTok, door naar de volgende`nNee = deze overslaan`nAnnuleren = stoppen" -f $i, $todo.Count, $c.Title, $plan, $waar)
        $a = [System.Windows.Forms.MessageBox]::Show($vraag, 'TikTok-ronde', 'YesNoCancel')
        if ($a -eq 'Cancel') { break }
        if ($a -eq 'Yes') {
            Reload-State; (Get-State $c.Key).tiktok = $true; Save-Status
            if ($slot) { Reload-Cfg; $script:Cfg.TikTokLaatsteSlot = $slot.ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture); Save-Cfg }
            try { Move-ToGepost $c } catch { Set-Status ('Verplaatsen mislukt (bestand in gebruik?): ' + $_.Exception.Message) }
        }
    }
    Refresh-List
    Set-Status 'TikTok-ronde klaar. Wat op TikTok staat is verplaatst naar de map Gepost.'
}
function Invoke-Opruimen {
    $n = 0
    foreach ($c in @($script:All | Where-Object { $_.Gepost -and $_.TikTok })) { Move-ToGepost $c; $n++ }
    Set-Status ('{0} clips verplaatst naar {1}' -f $n, $GepostDir); Refresh-List
}
function Invoke-AutoKnop {
    try {
        if (Get-AutoTask) { Set-AutoTask $false; Set-Status 'Automatisch posten staat uit.' }
        else {
            if (-not (Test-Path -LiteralPath $TokenFile)) { Set-Status 'Koppel eerst YouTube (Instellingen > Koppelingen > YouTube koppelen).'; return }
            Set-AutoTask $true
            if ((Test-InstaGekoppeld) -and -not (Test-InstaAuto) -and $script:HasGui) {
                if ([System.Windows.Forms.MessageBox]::Show('Ook automatisch op Instagram posten (als Reel), direct na YouTube?', $Merk, 'YesNo') -eq 'Yes') { Set-InstaAuto $true }
            }
            Set-Status ('Automatisch posten staat aan ({0}). Elke dag om {1} gaat de volgende clip online, ook als dit venster dicht is (de pc moet aan staan). TikTok kan niet automatisch (regel van TikTok): die clips verschijnen bij "Nog naar TikTok".' -f (Get-AutoPlatforms), (@($script:Cfg.Tijden) -join ', '))
        }
    } catch { Set-Status ('Automatisch posten instellen mislukt: ' + $_.Exception.Message) }
    Refresh-List
}
function Invoke-MuziekKnop {
    try {
        $todo = @($script:All | Where-Object { $_.MuziekNodig -and -not $_.Gepost -and -not $_.Probleem }).Count
        if (-not $todo) { Set-Status 'Er zijn geen clips die nog muziek nodig hebben. (Dat stel je per stream in met EchoDatums in config.json.)'; return }
        $ff = Find-Ffmpeg
        if (-not $ff) {
            $a = [System.Windows.Forms.MessageBox]::Show("Voor muziek onder de clips is het gratis programma ffmpeg nodig.`n`nNu installeren via winget (de officiële Windows-pakketbron, pakket Gyan.FFmpeg, ongeveer 100 MB)?", 'ffmpeg installeren', 'YesNo')
            if ($a -ne 'Yes') { return }
            Set-Status 'ffmpeg wordt geïnstalleerd... (dit kan een paar minuten duren)'
            $ff = Install-Ffmpeg
        }
        $a = [System.Windows.Forms.MessageBox]::Show(("Muziek zetten onder {0} clips?`n`nDe muziek komt uit de map:`n{1}`n`nDe nieuwe versies komen in 'Vandaag posten' en gaan daarna vanzelf in de wachtrij. De originelen blijven staan." -f $todo, $MuziekDir), 'Muziek eronder', 'YesNo')
        if ($a -ne 'Yes') { return }
        $n = Invoke-MusicBatch $todo
        Set-Status ('{0} clips hebben nu muziek en staan in de wachtrij.' -f $n)
    } catch { Set-Status ('Muziek toevoegen mislukt: ' + $_.Exception.Message) }
    Refresh-List
}
function Show-Cijfers {
    try {
        Set-Status 'Cijfers ophalen bij YouTube...'
        $rows = @(Get-YouTubeStats)
        Set-Status 'Kijken hoe lang en wie er kijkt...'
        Update-KijkLijnen $rows
        [void](Update-Geleerd $rows (Get-Publiek))
        [void](Update-BesteTijd $rows)
        $gb = Lees-GeleerdBestand; $td = ''
        if ($gb -and $gb.trends) { $td = @($gb.trends.PSObject.Properties | ForEach-Object { [string]$_.Value.datum } | Sort-Object)[0] }
        if (-not $td -or $td -lt (Get-Date).AddDays(-7).ToString('yyyy-MM-dd')) { Set-Status 'Populaire Shorts van jouw games bekijken...'; try { [void](Update-Trends $rows) } catch { } }
        Reload-Cfg; Set-Prop $script:Cfg 'CijfersDatum' (Get-Date -Format 'yyyy-MM-dd'); Save-Cfg
        $txtS = Format-Stats $rows
        # Doel geld: hoe ver is het kanaal richting het partnerprogramma?
        if ((Get-KanaalProfiel).Doel -eq 'geld') {
            Set-Status 'Stand richting het partnerprogramma bekijken...'
            try { $txtS += "`r`n" + ((Format-YppVoortgang (Get-YppVoortgang (Get-AccessToken))) -join "`r`n") } catch { }
        }
        Set-Status ''; [System.Windows.Forms.MessageBox]::Show($txtS, 'Cijfers') | Out-Null
    }
    catch { Set-Status ('Cijfers ophalen mislukt: ' + $_.Exception.Message + ' (log eventueel opnieuw in via Instellingen > Koppelingen > YouTube koppelen.)') }
}
# Venster "Twitch-clips": koppelen, ontkoppelen, vanzelf aan/uit en nu meteen clips maken.
function Show-Twitch {
    $d = New-Object System.Windows.Forms.Form
    if (Get-Command Kliplab-DonkereTitel -ErrorAction SilentlyContinue) { Kliplab-DonkereTitel $d }
    $d.Text = 'Twitch-clips - Kliplab'
    if ($script:KanaalSlug) { $d.Text = 'Twitch-clips voor ' + (Get-KanaalTekst) + ' - Kliplab' }
    $d.ClientSize = New-Object System.Drawing.Size(620, 420)
    $d.StartPosition = 'CenterParent'; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.BackColor = $Kleur.Bg; $d.ForeColor = $Kleur.Text; $d.Font = $Letter.Body
    $cd = New-Card $d 16 16 588 330
    $null = New-Lbl $cd 'Twitch-clips' 20 14 $Letter.Big $Kleur.Text
    # Teksten zo hoog als ze nodig hebben (ook met grotere letters in Windows); alles eronder schuift mee.
    $uitleg = New-Lbl $cd ('Twitch laat apps geen video''s uploaden. Kliplab maakt daarom van elk moment een Twitch-clip uit je ' +
        'opgeslagen uitzending (tot 60 seconden), met dezelfde titel als op YouTube. Dat gebeurt bij elke beurt van ' +
        'Automatisch posten, zolang de uitzending nog op Twitch staat (meestal 7 dagen). Zwakke en afgekeurde clips, en ' +
        'clips die je eerst zelf moet nakijken, slaat Kliplab over.') 20 52 $Letter.Body $Kleur.Muted
    $uitleg.MaximumSize = New-Object System.Drawing.Size(548, 0); $uitleg.AutoSize = $true
    $y = $uitleg.Bottom + 14
    $lblTw = New-Lbl $cd '' 20 $y $Letter.Body $Kleur.Muted
    $y += $lblTw.Height + 12
    $chkTw = New-Vink $cd 'Vanzelf Twitch-clips maken' 20 $y
    $y += $chkTw.Height + 14
    $btnK = New-Btn $cd 'Twitch koppelen' 20 $y 190 40 $Kleur.Accent $null
    $btnU = New-Btn $cd 'Ontkoppelen' 218 $y 140 40 $Kleur.Input $null
    $btnNu = New-Btn $cd 'Nu clips maken' 366 $y 190 40 $Kleur.Input $null
    $tip = New-Lbl $cd $TwitchClipsUitleg 20 ($y + 56) $Letter.Small $Kleur.Muted
    $tip.MaximumSize = New-Object System.Drawing.Size(548, 0); $tip.AutoSize = $true
    # Kijklink: zo ziet Kliplab welke clips mensen naar je stream brengen.
    $y = $tip.Bottom + 18
    $kop = New-Lbl $cd 'Kijklink voor in je bio' 20 $y $Letter.Body $Kleur.Text
    $klt = New-Lbl $cd ('Zet deze link in je profiel in plaats van je gewone Twitch-link. Hij gaat naar je Twitch-kanaal, en Kliplab ' +
        'telt hoeveel mensen er klikken. Kopieer voor elk platform de eigen link.') 20 ($kop.Bottom + 4) $Letter.Small $Kleur.Muted
    $klt.MaximumSize = New-Object System.Drawing.Size(548, 0); $klt.AutoSize = $true
    $y = $klt.Bottom + 10; $btnKl = @()
    foreach ($pl in @(@('Instagram', 20, 'instagram'), @('TikTok', 202, 'tiktok'), @('YouTube', 384, 'youtube'))) { $bk = New-Btn $cd $pl[0] $pl[1] $y 172 40 $Kleur.Input $null; $bk.Tag = $pl[2]; $btnKl += $bk }
    $cd.Height = $y + 60
    $lblSt = New-Lbl $d '' 16 ($cd.Bottom + 14) $Letter.Small $Kleur.Text
    $lblSt.AutoSize = $false; $lblSt.Size = New-Object System.Drawing.Size(430, 48)
    $btnKlaar = New-Btn $d 'Klaar' 464 ($cd.Bottom + 18) 140 40 $Kleur.Card $null
    $d.ClientSize = New-Object System.Drawing.Size(620, ($cd.Bottom + 76))
    $btnKlaar.Add_Click({ $d.Close() })
    $ververs = {
        $k = Get-Koppeling $TwitchFile
        if (Test-TwitchGekoppeld) {
            $lblTw.Text = 'Gekoppeld: ' + [string]$k.Naam; $lblTw.ForeColor = $Kleur.Green
            $btnK.Text = 'Opnieuw koppelen'
        } elseif ($k) { $lblTw.Text = 'Koppeling verlopen. Klik op Opnieuw koppelen.'; $lblTw.ForeColor = $Kleur.Amber; $btnK.Text = 'Opnieuw koppelen' }
        else { $lblTw.Text = 'Niet gekoppeld.'; $lblTw.ForeColor = $Kleur.Muted; $btnK.Text = 'Twitch koppelen' }
        $btnU.Enabled = [bool]$k; $btnNu.Enabled = (Test-TwitchGekoppeld)
        foreach ($bk in $btnKl) { $bk.Enabled = (Test-TwitchGekoppeld) }
        $chkTw.Enabled = (Test-TwitchGekoppeld); $chkTw.Checked = [bool]($k -and $k.Auto)
    }
    $btnK.Add_Click({
        $lblSt.ForeColor = $Kleur.Text
        try { $lblSt.Text = 'Log in bij Twitch in je browser en klik op Toestaan...'; [void](Connect-Twitch); $lblSt.Text = 'Twitch is gekoppeld.' }
        catch { $lblSt.ForeColor = $Kleur.Amber; $lblSt.Text = $_.Exception.Message }
        & $ververs
    })
    $btnU.Add_Click({
        if ([System.Windows.Forms.MessageBox]::Show('Twitch ontkoppelen? De sleutels worden van deze pc verwijderd. Toegang intrekken doe je op Twitch bij Instellingen > Connecties.', 'Twitch', 'YesNo') -ne 'Yes') { return }
        Remove-Item -LiteralPath $TwitchFile -ErrorAction SilentlyContinue; Write-Log 'Twitch ontkoppeld.'; $lblSt.Text = 'Twitch is ontkoppeld.'; & $ververs
    })
    $chkTw.Add_Click({ Set-TwitchAuto ([bool]$chkTw.Checked) })
    foreach ($bk in $btnKl) {
        $bk.Add_Click({
            param($knop)
            $lblSt.ForeColor = $Kleur.Text; $lblSt.Text = 'Link ophalen...'; $d.Refresh()
            $kl = Get-Kijklink; $u = ''; if ($kl -and $kl.links) { $u = [string]$kl.links.([string]$knop.Tag) }
            if (-not $u) { $lblSt.ForeColor = $Kleur.Amber; $lblSt.Text = 'De kijklink ophalen lukt nu niet. Probeer het later nog eens.' }
            elseif (Zet-Klembord $u) { $lblSt.Text = 'Gekopieerd: ' + $u + '. Plak hem in je bio op ' + $knop.Text + '.' }
            else { $lblSt.ForeColor = $Kleur.Amber; $lblSt.Text = 'Kopiëren lukte niet. Je link: ' + $u }
        })
    }
    $btnNu.Add_Click({
        $lblSt.ForeColor = $Kleur.Text; $lblSt.Text = 'Bezig met Twitch-clips maken...'; $d.Refresh()
        try {
            $n = Invoke-TwitchClips 10
            $lblSt.Text = $(if ($n) { '{0} Twitch-clip(s) gemaakt. Ze staan op Twitch bij je kanaal onder Clips.' -f $n } else { 'Geen nieuwe Twitch-clips: alle momenten hebben er al een, zijn zwak of afgekeurd, of hun uitzending staat (nog) niet op Twitch.' })
        } catch { $lblSt.ForeColor = $Kleur.Amber; $lblSt.Text = $_.Exception.Message }
        & $ververs
    })
    & $ververs
    [void]$d.ShowDialog($form)
}

# Clips keuren op je telefoon: aanzetten, en de link (met QR-code) naar de webapp op de Kliplab-server.
function Get-TelefoonStand {
    $t = Telefoon-Lees $script:TelefoonMap
    $tel = @{ nieuw = 0; keuren = 0; goed = 0; afgekeurd = 0; bezig = 0 }
    foreach ($p in $t.Clips.PSObject.Properties) { $st = [string]$p.Value.Status; if ($tel.ContainsKey($st)) { $tel[$st]++ } }
    return [pscustomobject]@{ T = $t; Tel = $tel; Ingelogd = [bool](Telefoon-Sessie $script:TelefoonMap) }
}
function Get-TelefoonTekst {
    $s = Get-TelefoonStand
    if (-not $s.T.Aan) { return 'uit' }
    $w = $(if ($s.T.VoorPosten) { 'posten na goedkeuring' } else { 'posten gaat door, afgekeurde clips niet' })
    return ('aan ({0}; {1} te keuren, {2} goedgekeurd)' -f $w, ($s.Tel.keuren + $s.Tel.nieuw), $s.Tel.goed)
}
function Show-TelefoonKeuren {
    $link = $KliplabServer + '/app'
    $d = New-Object System.Windows.Forms.Form
    if (Get-Command Kliplab-DonkereTitel -ErrorAction SilentlyContinue) { Kliplab-DonkereTitel $d }
    $d.Text = 'Clips keuren op je telefoon - Kliplab'
    $d.StartPosition = 'CenterParent'; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.BackColor = $Kleur.Bg; $d.ForeColor = $Kleur.Text; $d.Font = $Letter.Body
    $cd = New-Card $d 16 16 668 420
    $null = New-Lbl $cd 'Clips keuren op je telefoon' 20 14 $Letter.Big $Kleur.Text
    $uitleg = New-Lbl $cd ('Kliplab stuurt elke nieuwe clip naar de Kliplab-app op je telefoon (Android en iPhone). Daar kies je: Goed, ' +
        'Afkeuren, Hook wisselen, Effecten minder of Opnieuw maken (zo vaak als je wilt), en een duim omhoog of omlaag. ' +
        'Je pc maakt de nieuwe versie en Kliplab onthoudt wat je kiest. Je logt in met je Kliplab-account.') 20 52 $Letter.Body $Kleur.Muted
    $uitleg.MaximumSize = New-Object System.Drawing.Size(400, 0); $uitleg.AutoSize = $true
    $y = [Math]::Max($uitleg.Bottom + 14, 200)
    $qr = New-Object System.Windows.Forms.PictureBox; $qr.Location = New-Object System.Drawing.Point(440, 52); $qr.Size = New-Object System.Drawing.Size(208, 208); $qr.SizeMode = 'CenterImage'; $qr.BackColor = [System.Drawing.Color]::White
    $cd.Controls.Add($qr)
    $qrTekst = New-Lbl $cd 'Scan met je telefoon' 440 266 $Letter.Small $Kleur.Muted
    $y = [Math]::Max($y, 300)
    $chkAan = New-Vink $cd 'Clips naar mijn telefoon sturen om te keuren' 20 $y
    $y += $chkAan.Height + 8
    $chkVoor = New-Vink $cd 'Pas posten nadat ik een clip heb goedgekeurd' 20 $y
    $y += $chkVoor.Height + 12
    $lblLink = New-Lbl $cd $link 20 $y $Letter.Body $Kleur.Accent
    $y += $lblLink.Height + 10
    $btnKopie = New-Btn $cd 'Link kopiëren' 20 $y 170 40 $Kleur.Input $null
    $btnStuur = New-Btn $cd 'Link naar mijn telefoon sturen' 198 $y 270 40 $Kleur.Input $null
    $btnOpen = New-Btn $cd 'Openen' 476 $y 120 40 $Kleur.Input $null
    $y += 52
    $lblStand = New-Lbl $cd '' 20 $y $Letter.Small $Kleur.Muted
    $lblStand.MaximumSize = New-Object System.Drawing.Size(628, 0); $lblStand.AutoSize = $true
    $cd.Height = $y + 104   # plaats voor zes regels uitleg
    $lblSt = New-Lbl $d '' 16 ($cd.Bottom + 14) $Letter.Small $Kleur.Text
    $lblSt.AutoSize = $false; $lblSt.Size = New-Object System.Drawing.Size(500, 48)
    $btnKlaar = New-Btn $d 'Klaar' 544 ($cd.Bottom + 18) 140 40 $Kleur.Card $null
    $d.ClientSize = New-Object System.Drawing.Size(700, ($cd.Bottom + 76))
    $btnKlaar.Add_Click({ $d.Close() })
    # QR-code van de link (de server maakt hem; zonder internet alleen de link).
    try {
        if (Get-Command Maak-QrBeeld -ErrorAction SilentlyContinue) {
            $q = Invoke-RestMethod -Uri ($KliplabServer + '/app/qr') -TimeoutSec 8
            # De server zegt op welk adres de app staat (het eigen domein): dezelfde link als in de QR-code.
            if ([string]$q.url -match '^https://') { $link = [string]$q.url; $lblLink.Text = $link }
            $rijen = @($q.qr | ForEach-Object { [string]$_ })
            if ($rijen.Count) { $px = [Math]::Max(2, [Math]::Floor(200 / ($rijen.Count + 8))); $qr.Image = Maak-QrBeeld $rijen $px }
        }
    } catch { }
    if (-not $qr.Image) { $qr.Visible = $false; $qrTekst.Visible = $false }
    $ververs = {
        $s = Get-TelefoonStand
        $chkAan.Checked = [bool]$s.T.Aan
        $chkVoor.Checked = [bool]$s.T.VoorPosten; $chkVoor.Enabled = [bool]$s.T.Aan
        $btnStuur.Enabled = [bool]$script:Cfg.NtfyTopic
        $regels = @()
        if (-not $s.Ingelogd) { $regels += 'Let op: log in Kliplab in met je Kliplab-account (dat vraagt Kliplab bij het openen). Zonder account kan je pc geen clips naar je telefoon sturen.' }
        elseif ($s.T.Aan) { $w = Telefoon-Waarom $script:TelefoonMap $s.T $true; if ($w) { $regels += ('Let op: ' + $w) } }
        if ($s.T.Aan) { $regels += ('Nu: {0} te keuren, {1} goedgekeurd, {2} afgekeurd, {3} in de maak. Nieuwe clips gaan elke minuut mee met de clip-hulp (die moet dus aan staan).' -f ($s.Tel.keuren + $s.Tel.nieuw), $s.Tel.goed, $s.Tel.afgekeurd, $s.Tel.bezig) }
        if (-not $script:Cfg.NtfyTopic) { $regels += 'Tip: zet ook Meldingen op je telefoon aan, dan krijg je een melding als er clips klaarstaan om te keuren.' }
        $lblStand.Text = ($regels -join "`r`n")
    }
    $bewaar = {
        $slot = Telefoon-SlotOp
        try {
            $t = Telefoon-Lees $script:TelefoonMap
            $t.Aan = [bool]$chkAan.Checked; $t.VoorPosten = [bool]$chkVoor.Checked
            if (-not [string]$t.Map) { $t.Map = $SocialsDir }
            Telefoon-Bewaar $script:TelefoonMap $t
        } finally { Telefoon-SlotAf $slot }
        Write-Log ('Clips keuren op je telefoon: ' + $(if ($t.Aan) { 'aan' } else { 'uit' }) + $(if ($t.Aan -and $t.VoorPosten) { ', posten na goedkeuring' } else { '' }) + '.')
    }
    $chkAan.Add_Click({
        & $bewaar; & $ververs
        $lblSt.ForeColor = $Kleur.Text
        $lblSt.Text = $(if ($chkAan.Checked) { 'Aan. Je pc stuurt de clips uit de wachtrij binnen een paar minuten naar je telefoon.' } else { 'Uit. Clips gaan weer zonder keuring de wachtrij in; wat je afkeurde blijft eruit. Binnen een paar minuten zijn ze van je telefoon weg.' })
    })
    $chkVoor.Add_Click({ & $bewaar; & $ververs })
    $btnKopie.Add_Click({ $lblSt.Text = $(if (Zet-Klembord $link) { 'De link staat op je klembord.' } else { 'Kopiëren lukte niet. De link is: ' + $link }) })
    $btnOpen.Add_Click({ try { Start-Process $link } catch { } })
    $btnStuur.Add_Click({
        $ok = $false
        if (-not $env:CLIPPOSTER_TESTROOT -and $script:Cfg.NtfyTopic) {
            try {
                Invoke-RestMethod -TimeoutSec 15 -Method Post -Uri ('https://ntfy.sh/' + $script:Cfg.NtfyTopic) -Body ([Text.Encoding]::UTF8.GetBytes('Tik hier om de Kliplab-app te openen. Zet hem daarna op je beginscherm.')) `
                    -Headers @{ Title = 'Kliplab op je telefoon'; Tags = 'clapper'; Click = $link } -ContentType 'text/plain; charset=utf-8' | Out-Null
                $ok = $true
            } catch { }
        } elseif ($env:CLIPPOSTER_TESTROOT) { $ok = $true }
        $lblSt.Text = $(if ($ok) { 'Verstuurd: tik op de melding op je telefoon.' } else { 'Versturen lukte niet. Is er internet?' })
    })
    & $ververs
    [void]$d.ShowDialog($form)
}
# Je privélijst invullen. Staat alleen op deze pc (prive-woorden.txt), dus niet bij de andere instellingen.
function Show-Privelijst {
    $d = New-Object System.Windows.Forms.Form
    if (Get-Command Kliplab-DonkereTitel -ErrorAction SilentlyContinue) { Kliplab-DonkereTitel $d }
    $d.Text = 'Privélijst - Kliplab'
    $d.StartPosition = 'CenterParent'; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.BackColor = $Kleur.Bg; $d.ForeColor = $Kleur.Text; $d.Font = $Letter.Body
    $cd = New-Card $d 16 16 668 480
    $null = New-Lbl $cd 'Wat niet vanzelf online mag' 20 14 $Letter.Big $Kleur.Text
    $u = New-Lbl $cd ('Zet hier namen, woorden en onderwerpen neer. Hoort of leest Kliplab er een in een clip, titel of hooktekst, dan gaat die clip niet ' +
        'vanzelf online en staat hij bij Clips > Te keuren. Per regel een woord, of een onderwerp met woorden erachter:' + "`r`n" +
        'Vakantie: camping, tent, caravan*' + "`r`n" +
        'Met een * telt ook alles mee wat ervoor of erachter vastzit (caravan* vindt ook caravanpark).' + "`r`n" +
        'De lijst blijft op deze pc. Ben je live? Open dit venster dan niet in beeld.') 20 52 $Letter.Body $Kleur.Muted
    $u.MaximumSize = New-Object System.Drawing.Size(628, 0); $u.AutoSize = $true
    $y = $u.Bottom + 14
    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Multiline = $true; $tb.ScrollBars = 'Vertical'; $tb.AcceptsReturn = $true
    $tb.Location = New-Object System.Drawing.Point(20, $y); $tb.Size = New-Object System.Drawing.Size(628, 230)
    $tb.BackColor = $Kleur.Input; $tb.ForeColor = $Kleur.Text; $tb.BorderStyle = 'FixedSingle'; $tb.Font = $Letter.Body
    $tb.Text = ((Prive-LeesTekst $script:TelefoonMap) -replace "`r?`n", "`r`n")
    $cd.Controls.Add($tb)
    $cd.Height = $tb.Bottom + 20
    $btnBewaar = New-Btn $d 'Bewaren' 384 ($cd.Bottom + 16) 140 40 $Kleur.Accent $null
    $btnDicht = New-Btn $d 'Annuleren' 544 ($cd.Bottom + 16) 140 40 $Kleur.Card $null
    $d.ClientSize = New-Object System.Drawing.Size(700, ($cd.Bottom + 72))
    $btnDicht.Add_Click({ $d.Close() })
    $btnBewaar.Add_Click({
        try {
            if (Prive-Bewaar $script:TelefoonMap $tb.Text) { Write-Log ('Privélijst bewaard: ' + (Get-PriveTekst)) }
            $d.Close()
        } catch { [System.Windows.Forms.MessageBox]::Show(('Bewaren lukte niet: ' + $_.Exception.Message), 'Privélijst') | Out-Null }
    })
    $tb.Select(0, 0)
    [void]$d.ShowDialog($form)
}
function Get-PriveTekst {
    $n = [int](Prive-Lees $script:TelefoonMap).Aantal
    if (-not $n) { return 'staat uit (nog niets ingevuld)' }
    return ('aan, {0} {1}' -f $n, $(if ($n -eq 1) { 'woord' } else { 'woorden' }))
}
function Show-Telefoon {
    $topic = [string]$script:Cfg.NtfyTopic
    $msg = "Meldingen op je telefoon:`n`n1. Installeer de gratis app 'ntfy' (Play Store / App Store).`n2. Tik op + en abonneer je op dit onderwerp:`n`n      $topic`n`n3. Klik hierna op OK: dan stuurt $($MerkDe) een testmelding.`n`nJe krijgt een melding bij elke post, als iets mislukt, als posten op pauze gaat en als de wachtrij leeg is.`n($(if (Zet-Klembord $topic) { 'Het onderwerp staat ook op je klembord. ' })Houd het geheim: iedereen die het kent kan je meldingen lezen.)"
    [System.Windows.Forms.MessageBox]::Show($msg, 'Telefoon') | Out-Null
    if (Send-PhoneCore ($Merk + ': testmelding') ('Het werkt! Vanaf nu krijg je hier meldingen van ' + $MerkDe + '.')) {
        Set-Prop $script:Cfg 'TelefoonIngesteld' $true; Save-Cfg
        Set-Status ('Testmelding verstuurd naar onderwerp ' + $topic)
    }
    else { Set-Status 'Testmelding versturen lukte niet. Is er internet?' }
}
# Verhaal op Instagram: aan of uit, je starttijd, hoe laat het verhaal geplaatst wordt, en de map met eigen foto's.
function Show-Verhaal {
    $c = Verhaal-Lees $script:TelefoonMap
    $d = New-Object System.Windows.Forms.Form
    if (Get-Command Kliplab-DonkereTitel -ErrorAction SilentlyContinue) { Kliplab-DonkereTitel $d }
    $d.Text = 'Verhaal op Instagram - Kliplab'
    $d.ClientSize = New-Object System.Drawing.Size(620, 460)
    $d.StartPosition = 'CenterParent'; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.BackColor = $Kleur.Bg; $d.ForeColor = $Kleur.Text; $d.Font = $Letter.Body
    $cd = New-Card $d 16 16 588 360
    $null = New-Lbl $cd 'Verhaal op Instagram' 20 14 $Letter.Big $Kleur.Text
    $uitleg = New-Lbl $cd ('Kliplab maakt een verhaal als je gaat streamen, met een eigen foto of een beeld uit je sterkste clip. ' +
        'Op het tijdstip dat jij kiest zet hij er vanzelf een op Instagram. Instagram laat een app geen linksticker plaatsen, dus dat verhaal heeft geen link. ' +
        'Ga je live, dan krijg je een tweede verhaal als plaatje op je telefoon: dat deel je zelf, met de linksticker naar je kanaal erop.') 20 52 $Letter.Body $Kleur.Muted
    $uitleg.MaximumSize = New-Object System.Drawing.Size(548, 0); $uitleg.AutoSize = $true
    $y = $uitleg.Bottom + 14
    $chkAan = New-Vink $cd 'Verhaal maken als ik ga streamen' 20 $y
    $y += $chkAan.Height + 10
    $null = New-Lbl $cd 'Ik start meestal om' 20 ($y + 6) $Letter.Body $Kleur.Text
    $txtTijd = New-Object System.Windows.Forms.TextBox
    $txtTijd.Location = New-Object System.Drawing.Point(20, $y); $txtTijd.Size = New-Object System.Drawing.Size(80, 28); $txtTijd.MaxLength = 5
    $cd.Controls.Add($txtTijd); Set-Input $txtTijd
    $y += 44
    $chkVooraf = New-Vink $cd 'Verhaal vanzelf op Instagram zetten om' 20 ($y + 4)
    $txtPlaats = New-Object System.Windows.Forms.TextBox
    $txtPlaats.Location = New-Object System.Drawing.Point((20 + $chkVooraf.PreferredSize.Width + 14), $y); $txtPlaats.Size = New-Object System.Drawing.Size(80, 28); $txtPlaats.MaxLength = 5
    $cd.Controls.Add($txtPlaats); Set-Input $txtPlaats
    $txtTijd.Left = $txtPlaats.Left       # de twee tijden recht onder elkaar
    $y += 44
    $chkLive = New-Vink $cd 'Bij live gaan een verhaal naar mijn telefoon sturen (zelf delen, met link)' 20 $y
    $y += $chkLive.Height + 14
    $btnMap = New-Btn $cd "Map met eigen foto's openen" 20 $y 280 40 $Kleur.Input $null
    $tip = New-Lbl $cd ("Zet hier foto's in (jpg of png). Kliplab wisselt ze af met een beeld uit je clips. Zonder foto's gebruikt hij alleen clipbeelden. " +
        'Voor het verhaal op je telefoon moeten Meldingen op je telefoon aan staan. Vanzelf plaatsen werkt alleen met een zakelijk Instagram-account.') 20 ($y + 52) $Letter.Small $Kleur.Muted
    $tip.MaximumSize = New-Object System.Drawing.Size(548, 0); $tip.AutoSize = $true
    $cd.Height = $tip.Bottom + 20
    $lblSt = New-Lbl $d '' 16 ($cd.Bottom + 14) $Letter.Small $Kleur.Text
    $lblSt.AutoSize = $false; $lblSt.Size = New-Object System.Drawing.Size(290, 48)
    $btnOk = New-Btn $d 'Opslaan' 318 ($cd.Bottom + 18) 140 40 $Kleur.Accent $null
    $btnKlaar = New-Btn $d 'Sluiten' 464 ($cd.Bottom + 18) 140 40 $Kleur.Card $null
    $d.ClientSize = New-Object System.Drawing.Size(620, ($cd.Bottom + 76))
    $chkAan.Checked = [bool]$c.Aan; $chkVooraf.Checked = [bool]$c.Vooraf; $chkLive.Checked = [bool]$c.Live
    $txtTijd.Text = $(if (Verhaal-TijdTekst ([string]$c.Starttijd)) { Verhaal-TijdTekst ([string]$c.Starttijd) } else { '21:00' })
    $txtPlaats.Text = $(if (Verhaal-PlaatsTijd $c) { Verhaal-PlaatsTijd $c } else { '20:00' })
    $btnKlaar.Add_Click({ $d.Close() })
    $btnMap.Add_Click({
        try {
            $m = Verhaal-FotoMap (Verhaal-Lees $script:TelefoonMap)
            if (-not (Test-Path -LiteralPath $m)) { New-Item -ItemType Directory -Force -Path $m | Out-Null }
            Start-Process explorer.exe -ArgumentList ('"{0}"' -f $m)
        } catch { $lblSt.ForeColor = $Kleur.Amber; $lblSt.Text = $_.Exception.Message }
    })
    $btnOk.Add_Click({
        if (-not (Verhaal-TijdTekst $txtTijd.Text)) { $lblSt.ForeColor = $Kleur.Amber; $lblSt.Text = 'Vul de starttijd in als 21:00.'; return }
        $min = Verhaal-MinutenVooraf $txtPlaats.Text $txtTijd.Text
        if ($chkVooraf.Checked -and $null -eq $min) {
            $lblSt.ForeColor = $Kleur.Amber
            $lblSt.Text = $(if (Verhaal-TijdTekst $txtPlaats.Text) { 'Kies voor het verhaal een tijd van 15 minuten tot 18 uur voor je start.' } else { 'Vul de tijd van het verhaal in als 20:00.' })
            return
        }
        $n = Verhaal-Lees $script:TelefoonMap
        $n.Aan = [bool]$chkAan.Checked; $n.Vooraf = [bool]$chkVooraf.Checked; $n.Live = [bool]$chkLive.Checked; $n.Starttijd = (Verhaal-TijdTekst $txtTijd.Text)
        if ($null -ne $min) { $n.MinutenVooraf = [int]$min }
        try {
            Verhaal-Bewaar $script:TelefoonMap $n
            Write-Log ('Verhaal op Instagram: ' + (Get-VerhaalTekst))
            $lblSt.ForeColor = $Kleur.Text
            $extra = ''; $wanneer = Verhaal-Volgende $n (Verhaal-LeesStand $script:TelefoonMap) (Get-Date)
            if ($wanneer) { $extra = ' ' + $wanneer }
            if ($n.Aan -and $n.Vooraf -and -not (Test-InstaGekoppeld)) { $extra = ' Instagram is nog niet gekoppeld.' }
            elseif ($n.Aan -and $n.Live -and -not $script:Cfg.TelefoonIngesteld) { $extra += ' Meldingen op je telefoon staan nog niet aan.' }
            $lblSt.Text = 'Opgeslagen.' + $extra
        } catch { $lblSt.ForeColor = $Kleur.Amber; $lblSt.Text = 'Opslaan lukte niet: ' + $_.Exception.Message }
    })
    [void]$d.ShowDialog($form)
}
function Show-Controle { [System.Windows.Forms.MessageBox]::Show(((Get-Checks $script:All) -join "`n`n"), 'Controle') | Out-Null }
function Open-Logboek { if (Test-Path -LiteralPath $LogFile) { Start-Process notepad.exe -ArgumentList ('"{0}"' -f $LogFile) } else { Set-Status 'Het logboek is nog leeg.' } }
function Open-Clipsmap {
    foreach ($sub in @($SocialsDir, $VandaagDir)) { if (-not (Test-Path -LiteralPath $sub)) { New-Item -ItemType Directory -Path $sub -Force | Out-Null } }
    Start-Process explorer.exe -ArgumentList ('"{0}"' -f $SocialsDir)
}
function Invoke-InstellingenKnop { if (Show-Settings $false) { Set-Status 'Instellingen opgeslagen.'; Refresh-List } }
function Connect-YouTube {
    # Geen eigen Google-project nodig: dan logt de klant direct in via de centrale Kliplab-koppeling.
    # Ook met een bestaand eigen client_secret.json (oude installaties) alleen nog inloggen, geen uitleg over Google Cloud.
    if ((Test-Path -LiteralPath (Get-SecretPad)) -or (Test-Centraal 'google_client_id')) {
        $msg = "Je browser opent zo.`n`nLog in bij Google, kies {0} en laat alle vinkjes aan staan." -f (Get-KanaalKeuze)
        if ([System.Windows.Forms.MessageBox]::Show($msg, 'YouTube koppelen', 'OKCancel') -ne 'OK') { return }
    } else {
        $msg = "YouTube koppelen (eenmalig, ongeveer 10 minuten):`n`n1. Maak in Google Cloud een gratis project met de YouTube Data API v3.`n2. Maak een OAuth-client van het type 'Desktop-app' en download het bestand client_secret.json.`n3. Kies dat bestand zo meteen hier.`n4. Log in bij Google en kies {0}.`n`nStap voor stap met plaatjes: Ja = handleiding openen in je browser.`nNee = ik heb client_secret.json al, verder." -f (Get-KanaalKeuze)
        $a = [System.Windows.Forms.MessageBox]::Show($msg, 'YouTube koppelen', 'YesNoCancel')
        if ($a -eq 'Cancel') { return }
        if ($a -eq 'Yes') { Start-Process $HandleidingUrl; return }
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Filter = 'client_secret (*.json)|*.json'
        if ($dlg.ShowDialog() -ne 'OK') { return }
        Copy-Item -LiteralPath $dlg.FileName -Destination $SecretFile -Force
    }
    Remove-Item -LiteralPath $TokenFile -ErrorAction SilentlyContinue
    try {
        $tok = Get-AccessToken -ZonderKanaalCheck
        Reload-Cfg
        $kan = $null
        try { $kan = @((Invoke-RestMethod -TimeoutSec 20 -Uri 'https://www.googleapis.com/youtube/v3/channels?part=snippet&mine=true' -Headers @{ Authorization = "Bearer $tok" }).items) | Select-Object -First 1 } catch { }
        if ($kan) {
            $naam = [string]$kan.snippet.title
            # Dit YouTube-kanaal hoort al bij een ander kanaal in Kliplab: niet koppelen.
            $ander = Get-AnderKanaalMetYouTube ([string]$kan.id)
            if ($ander) {
                Remove-Item -LiteralPath $TokenFile -ErrorAction SilentlyContinue
                Set-Status ('Niet gekoppeld: het YouTube-kanaal "{0}" hoort al bij het kanaal "{1}". Klik opnieuw op YouTube koppelen en kies het YouTube-kanaal van {2}.' -f $naam, $ander, (Get-KanaalTekst))
                Refresh-List; return
            }
            if ($script:Cfg.KanaalId -and $script:Cfg.KanaalId -ne $kan.id) {
                $a = [System.Windows.Forms.MessageBox]::Show(("Je bent ingelogd op het kanaal ""{0}"".`n`nTot nu toe postte $($MerkDe) naar ""{1}"".`n`nVoortaan naar ""{0}"" posten?" -f $naam, (Get-KanaalTekst)), 'Ander kanaal', 'YesNo')
                # Deze inlog hoort bij het verkeerde kanaal: weggooien, zodat er niet per ongeluk naartoe geüpload wordt.
                if ($a -ne 'Yes') { Remove-Item -LiteralPath $TokenFile -ErrorAction SilentlyContinue; Set-Status 'Niets veranderd. Klik opnieuw op YouTube koppelen en kies het goede kanaal.'; Refresh-List; return }
            }
            $script:Cfg.KanaalId = [string]$kan.id; $script:Cfg.KanaalNaam = $naam
        }
        $script:Cfg.AutoGepauzeerd = $false; $script:Cfg.AutoReden = ''; Save-Cfg
        if ($kan) { Set-Status ('YouTube is gekoppeld aan het kanaal "{0}". Uploads naar een ander kanaal worden voortaan tegengehouden.' -f $naam) }
        else { Set-Status ('YouTube is gekoppeld. Bij de eerste upload onthoudt ' + $MerkDe + ' op welk kanaal hij komt.') }
    } catch { Set-Status ('Koppelen mislukt: ' + $_.Exception.Message) }
    Refresh-List
}

# Als onderdeel van Kliplab: alleen de functies en vensters laden, niet het eigen hoofdvenster.
if ($AlsModule) { return }

$form = New-Object System.Windows.Forms.Form
$form.Text = $Merk
Kliplab-TaakbalkVenster $form
$form.ClientSize = New-Object System.Drawing.Size(1180, 770)
$form.MinimumSize = New-Object System.Drawing.Size(980, 730)
$form.StartPosition = 'CenterScreen'
$form.BackColor = $Kleur.Bg; $form.ForeColor = $Kleur.Text
$form.Font = $Letter.Body

# --- kop
$head = New-Object System.Windows.Forms.Panel
$head.Dock = 'Top'; $head.Height = 76; $head.BackColor = $Kleur.Card
$form.Controls.Add($head)
$logo = New-Object System.Windows.Forms.Panel
$logo.Location = New-Object System.Drawing.Point(20, 18); $logo.Size = New-Object System.Drawing.Size(40, 40); $logo.BackColor = $Kleur.Accent
$head.Controls.Add($logo); Set-Round $logo 10
$logo.Add_Paint({
    param($s, $e)
    $e.Graphics.SmoothingMode = 'AntiAlias'
    $pts = [System.Drawing.Point[]]@((New-Object System.Drawing.Point(15, 11)), (New-Object System.Drawing.Point(29, 20)), (New-Object System.Drawing.Point(15, 29)))
    $e.Graphics.FillPolygon((Get-Brush ([System.Drawing.Color]::White)), $pts)
})
$lblApp = New-Lbl $head $Merk 70 12 $Letter.App $Kleur.Text
$lblSub = New-Lbl $head '' 73 46 $Letter.Small $Kleur.Muted
$pill = New-Object System.Windows.Forms.Label
$pill.AutoSize = $false; $pill.Size = New-Object System.Drawing.Size(270, 34); $pill.TextAlign = 'MiddleCenter'
$pill.Font = $Letter.Btn; $pill.ForeColor = [System.Drawing.Color]::White; $pill.Anchor = 'Top,Right'
$pill.Location = New-Object System.Drawing.Point(($form.ClientSize.Width - 290), 21)
$head.Controls.Add($pill); Set-Round $pill 17

# --- lijst met clips (links)
$cardL = New-Card $form 16 92 540 596
$cardL.Anchor = 'Top,Bottom,Left'
$script:View = 0
$viewBtns = @()
$vx = 12
foreach ($v in @('Wachtrij', 'Nog naar TikTok', 'Overgeslagen', 'Alles')) {
    $w = [System.Windows.Forms.TextRenderer]::MeasureText($v, $Letter.Btn).Width + 26
    $b = New-Btn $cardL $v $vx 12 $w 32 $Kleur.Input $Letter.Btn
    $viewBtns += $b; $vx += $w + 6
}
$lst = New-Object System.Windows.Forms.ListBox
$lst.Location = New-Object System.Drawing.Point(8, 54); $lst.Size = New-Object System.Drawing.Size(524, 534)
$lst.Anchor = 'Top,Bottom,Left,Right'
$lst.BorderStyle = 'None'; $lst.BackColor = $Kleur.Card; $lst.ForeColor = $Kleur.Text
$lst.DrawMode = 'OwnerDrawFixed'; $lst.ItemHeight = 58; $lst.IntegralHeight = $false
$cardL.Controls.Add($lst)
$lblEmpty = New-Lbl $cardL '' 24 80 $Letter.Body $Kleur.Muted
$lblEmpty.AutoSize = $false; $lblEmpty.Size = New-Object System.Drawing.Size(490, 120); $lblEmpty.BackColor = $Kleur.Card

$lst.Add_DrawItem({
    param($s, $e)
    if ($e.Index -lt 0 -or $e.Index -ge @($script:Shown).Count) { return }
    $c = @($script:Shown)[$e.Index]
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
    $r = $e.Bounds
    $sel = ($e.State -band [System.Windows.Forms.DrawItemState]::Selected) -ne 0
    $g.FillRectangle((Get-Brush $Kleur.Card), $r)
    $inner = New-Object System.Drawing.Rectangle(($r.X + 2), ($r.Y + 3), ($r.Width - 6), ($r.Height - 6))
    if ($sel) { $g.FillPath((Get-Brush $Kleur.Sel), (New-RoundPath $inner 8)) }
    $x = $r.X + 12
    if ($script:View -eq 0) {
        [System.Windows.Forms.TextRenderer]::DrawText($g, [string]($e.Index + 1), $Letter.Head, (New-Object System.Drawing.Rectangle($x, $r.Y, 28, $r.Height)), $Kleur.Muted, [System.Windows.Forms.TextFormatFlags]'VerticalCenter,Right')
        $x += 36
    }
    # game-label
    $gname = if ($c.Game) { [string]$c.Game } else { 'Overig' }
    $gw = [System.Windows.Forms.TextRenderer]::MeasureText($gname, $Letter.Badge).Width + 12
    $br = New-Object System.Drawing.Rectangle($x, ($r.Y + 9), $gw, 19)
    $g.FillPath((Get-Brush (Get-GameColor ([string]$c.Game))), (New-RoundPath $br 9))
    [System.Windows.Forms.TextRenderer]::DrawText($g, $gname, $Letter.Badge, $br, [System.Drawing.Color]::White, [System.Windows.Forms.TextFormatFlags]'HorizontalCenter,VerticalCenter,NoPrefix,SingleLine')
    # YT / TT
    $chipX = $r.Right - 122
    foreach ($ch in @(@('YT', $c.Gepost, $Kleur.Red), @('TT', $c.TikTok, $Kleur.Black), @('IG', $c.Instagram, $Kleur.Accent2))) {
        $cr = New-Object System.Drawing.Rectangle($chipX, ($r.Y + 18), 32, 22)
        $fill = if ($ch[1]) { $ch[2] } else { $Kleur.Input }
        $g.FillPath((Get-Brush $fill), (New-RoundPath $cr 6))
        $fc = if ($ch[1]) { [System.Drawing.Color]::White } else { $Kleur.Muted }
        [System.Windows.Forms.TextRenderer]::DrawText($g, $ch[0], $Letter.Badge, $cr, $fc, [System.Windows.Forms.TextFormatFlags]'HorizontalCenter,VerticalCenter')
        $chipX += 38
    }
    # titel en tweede regel
    $tx = $x + $gw + 8
    $titleRect = New-Object System.Drawing.Rectangle($tx, ($r.Y + 7), ($chipX - 114 - $tx - 8), 22)
    [System.Windows.Forms.TextRenderer]::DrawText($g, [string]$c.Title, $Letter.Head, $titleRect, $Kleur.Text, [System.Windows.Forms.TextFormatFlags]'EndEllipsis,NoPrefix,SingleLine,VerticalCenter')
    $sub = Split-Path $c.Mp4 -Leaf; $subColor = $Kleur.Muted
    if ($c.Score -ge 0) { $sub = ('Viraal-score {0} ({1})  -  ' -f $c.Score, $c.Label) + $sub }
    if ($c.MuziekNodig) { $sub = 'Muziek nodig  -  ' + $sub; $subColor = $Kleur.Amber }
    elseif ($c.Probleem) { $sub = $c.Probleem; $subColor = $Kleur.Amber }
    elseif ($c.Zwak -and -not $c.Gepost) { $sub = ('Zwakke clip (viraal-score {0}{1}): gaat niet vanzelf online' -f $c.Score, $(if ($c.ZwakReden) { ', ' + $c.ZwakReden } else { '' })); $subColor = $Kleur.Amber }
    $subRect = New-Object System.Drawing.Rectangle($x, ($r.Y + 32), ($chipX - 114 - $x - 8), 18)
    [System.Windows.Forms.TextRenderer]::DrawText($g, $sub, $Letter.Small, $subRect, $subColor, [System.Windows.Forms.TextFormatFlags]'EndEllipsis,NoPrefix,SingleLine')
    $g.FillRectangle((Get-Brush $Kleur.Line), ($r.X + 12), ($r.Bottom - 1), ($r.Width - 24), 1)
})

# --- details en knoppen (rechts)
$cardR = New-Card $form 572 92 592 596
$cardR.Anchor = 'Top,Bottom,Left,Right'
$null = New-Lbl $cardR 'TITEL  (YouTube, max. 100 tekens)' 20 16 $Letter.Badge $Kleur.Muted
$txtTitle = New-Object System.Windows.Forms.TextBox
$txtTitle.Location = New-Object System.Drawing.Point(20, 36); $txtTitle.Size = New-Object System.Drawing.Size(552, 28); $txtTitle.MaxLength = 100
$txtTitle.Anchor = 'Top,Left,Right'; Set-Input $txtTitle
$cardR.Controls.Add($txtTitle)
$null = New-Lbl $cardR 'TEKST MET HASHTAGS  (beschrijving op YouTube, gekopieerd voor TikTok)' 20 74 $Letter.Badge $Kleur.Muted
$txt = New-Object System.Windows.Forms.TextBox
$txt.Multiline = $true; $txt.ScrollBars = 'Vertical'
$txt.Location = New-Object System.Drawing.Point(20, 94); $txt.Size = New-Object System.Drawing.Size(552, 118)
$txt.Anchor = 'Top,Left,Right'; Set-Input $txt
$cardR.Controls.Add($txt)
$lblPriv = New-Lbl $cardR 'ZICHTBAARHEID' 20 224 $Letter.Badge $Kleur.Muted
$cmbPrivacy = New-RondeKeuze
$cmbPrivacy.DropDownStyle = 'DropDownList'; $cmbPrivacy.FlatStyle = 'Flat'
$cmbPrivacy.BackColor = $Kleur.Input; $cmbPrivacy.ForeColor = $Kleur.Text
$cmbPrivacy.DrawMode = 'OwnerDrawFixed'; $cmbPrivacy.ItemHeight = 22
$cmbPrivacy.Add_DrawItem({
    param($s, $e)
    if ($e.Index -lt 0) { return }
    $sel = ($e.State -band [System.Windows.Forms.DrawItemState]::Selected) -ne 0
    $e.Graphics.FillRectangle((Get-Brush $(if ($sel) { $Kleur.Accent2 } else { $Kleur.Input })), $e.Bounds)
    [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, [string]$s.Items[$e.Index], $Letter.Body, $e.Bounds, $Kleur.Text, [System.Windows.Forms.TextFormatFlags]'VerticalCenter,Left')
})
[void]$cmbPrivacy.Items.AddRange(@('openbaar', 'verborgen (unlisted)', 'privé'))
$cmbPrivacy.Location = New-Object System.Drawing.Point(130, 220); $cmbPrivacy.Size = New-Object System.Drawing.Size(200, 28)
$privacyMap = @{ 'openbaar' = 'public'; 'verborgen (unlisted)' = 'unlisted'; 'privé' = 'private' }
$cmbPrivacy.SelectedIndex = [array]::IndexOf(@('public', 'unlisted', 'private'), [string]$script:Cfg.Privacy)
if ($cmbPrivacy.SelectedIndex -lt 0) { $cmbPrivacy.SelectedIndex = 0 }
$cardR.Controls.Add($cmbPrivacy)

$btnNext   = New-Btn $cardR 'Post volgende clip' 20 262 552 58 $Kleur.Accent $Letter.Big
$btnNext.Anchor = 'Top,Left,Right'
$lblNext = New-Lbl $cardR '' 22 324 $Letter.Small $Kleur.Muted
$lblNext.AutoSize = $false; $lblNext.Size = New-Object System.Drawing.Size(552, 18); $lblNext.AutoEllipsis = $true
$btnYt     = New-Btn $cardR 'Alleen YouTube' 20 348 272 40 $Kleur.Red
$btnTt     = New-Btn $cardR 'TikTok klaarzetten' 300 348 272 40 $Kleur.Black
$btnTtDone = New-Btn $cardR 'Staat op TikTok' 20 394 272 40 $Kleur.Green
$btnRonde  = New-Btn $cardR 'TikTok-ronde' 300 394 272 40 $Kleur.Black
$btnIg     = New-Btn $cardR 'Post op Instagram' 20 440 272 40 $Kleur.Accent2
$btnAuto   = New-Btn $cardR '' 20 440 552 44 $Kleur.Blue
$btnAuto.Anchor = 'Top,Left,Right'
# Knoppen rechts schalen mee met de breedte van het venster.
function Set-RightLayout {
    $w = $cardR.ClientSize.Width - 40
    $half = [int](($w - 8) / 2)
    # Het tekstvak krimpt op kleine schermen, zodat de statusregel onderaan altijd zichtbaar blijft.
    $h = [math]::Max(50, [math]::Min(150, $cardR.ClientSize.Height - 508))
    $txt.Height = $h
    $y = 94 + $h + 12
    $lblPriv.Top = $y; $cmbPrivacy.Top = $y - 4
    $y += 38; $btnNext.Top = $y
    $y += 62; $lblNext.Top = $y; $lblNext.Width = $w
    $y += 24
    foreach ($row in @(@($btnYt, $btnTt), @($btnIg, $btnTtDone), @($btnRonde, $null))) {
        if (-not $row[1]) { $row[0].SetBounds(20, $y, $w, 40); $y += 46; continue }
        $row[0].SetBounds(20, $y, $half, 40); $row[1].SetBounds((28 + $half), $y, ($w - $half - 8), 40); $y += 46
    }
    $btnAuto.Top = $y; $y += 56
    $statusBox.SetBounds(20, $y, $w, [math]::Max(40, $cardR.ClientSize.Height - $y - 14))
}
$statusBox = New-Object System.Windows.Forms.Panel
$statusBox.Location = New-Object System.Drawing.Point(20, 496); $statusBox.Size = New-Object System.Drawing.Size(552, 86); $statusBox.BackColor = $Kleur.Input
$statusBox.MinimumSize = New-Object System.Drawing.Size(100, 36)
$statusBox.Anchor = 'Top,Left'
$cardR.Controls.Add($statusBox); Set-Round $statusBox 8
$status = New-Object System.Windows.Forms.Label
$status.Dock = 'Fill'; $status.Padding = New-Object System.Windows.Forms.Padding(12, 8, 12, 8)
$status.Font = $Letter.Small; $status.ForeColor = $Kleur.Text; $status.BackColor = $Kleur.Input
$statusBox.Controls.Add($status)
$cardR.Add_Resize({ Set-RightLayout })
Set-RightLayout

# --- onderbalk
$bar = New-Object System.Windows.Forms.Panel
$bar.Dock = 'Bottom'; $bar.Height = 66; $bar.BackColor = $Kleur.Bg
$form.Controls.Add($bar)
$bx = 16
$tools = @{}
$tip = New-Object System.Windows.Forms.ToolTip
foreach ($t in @('Instellingen', 'YouTube koppelen', 'Socials koppelen', 'Clipsmap', 'Controle', 'Muziek', 'Cijfers', 'Telefoon', 'Opruimen', 'Logboek')) {
    $w = [System.Windows.Forms.TextRenderer]::MeasureText($t, $Letter.Btn).Width + 24
    $tools[$t] = New-Btn $bar $t $bx 14 $w 36 $Kleur.Card $Letter.Btn
    $bx += $w + 6
}
$btnSettings = $tools['Instellingen']; $btnSetup = $tools['YouTube koppelen']; $btnFolder = $tools['Clipsmap']
$btnCheck = $tools['Controle']; $btnMusic = $tools['Muziek']; $btnStats = $tools['Cijfers']
$tip.SetToolTip($btnFolder, 'De map met je clips openen in Verkenner')
$btnSocials = $tools['Socials koppelen']
$tip.SetToolTip($btnSocials, 'TikTok en Instagram koppelen')
$btnPhone = $tools['Telefoon']; $btnClean = $tools['Opruimen']; $btnLog = $tools['Logboek']
$tip.SetToolTip($btnClean, 'Clips die op YouTube en TikTok staan naar de map Gepost verplaatsen')
$tip.SetToolTip($btnMusic, 'Muziek onder clips zetten die dat nodig hebben (mp3-bestanden in de map Muziek)')
$tip.SetToolTip($btnPhone, 'Meldingen op je telefoon met de gratis app ntfy')
$tip.SetToolTip($btnCheck, 'Controleer volgorde, dubbele clips en ontbrekende teksten')

function Set-Status([string]$t) {
    $status.Text = $t
    $status.ForeColor = $(if ($t -match '^LET OP|mislukt|Fout|lukt niet') { $Kleur.Amber } else { $Kleur.Text })
    [System.Windows.Forms.Application]::DoEvents()
}

$script:All = @(); $script:Queue = @(); $script:Shown = @()
function Update-AutoButton {
    $t = Get-AutoTask
    $tijden = (@($script:Cfg.Tijden) -join ', ')
    if ($t -and $script:Cfg.AutoGepauzeerd) {
        $btnAuto.Text = 'Automatisch posten staat op PAUZE  -  klik om uit te zetten'
        $pill.Text = 'Automatisch: op pauze'; $pill.BackColor = $Kleur.Amber
    } elseif ($t) {
        $btnAuto.Text = ('Automatisch posten staat AAN ({0}, {1})  -  klik om uit te zetten' -f (Get-AutoPlatforms), $tijden)
        $pill.Text = 'Automatisch posten: aan'; $pill.BackColor = $Kleur.Green
    } else {
        $btnAuto.Text = ('Automatisch posten aanzetten  ({0})' -f $tijden)
        $pill.Text = 'Automatisch posten: uit'; $pill.BackColor = $Kleur.Hover
    }
    $btnAuto.BackColor = $(if ($t) { $Kleur.Hover } else { $Kleur.Blue })
    $btnAuto.FlatAppearance.MouseOverBackColor = (Get-Lighter $btnAuto.BackColor 22)
}
function Update-ViewButtons {
    $x = 12
    for ($i = 0; $i -lt $viewBtns.Count; $i++) {
        $w = [System.Windows.Forms.TextRenderer]::MeasureText($viewBtns[$i].Text, $Letter.Btn).Width + 26
        $viewBtns[$i].SetBounds($x, 12, $w, 32); $x += $w + 6
        $col = if ($i -eq $script:View) { $Kleur.Accent2 } else { $Kleur.Input }
        $viewBtns[$i].BackColor = $col; $viewBtns[$i].FlatAppearance.MouseOverBackColor = (Get-Lighter $col 22)
    }
}
function Refresh-List {
    $script:All = @(Get-AllClips)
    $script:Queue = @(Get-Queue $script:All)
    $sel = $lst.SelectedIndex
    switch ($script:View) {
        0 { $script:Shown = $script:Queue }
        1 { $script:Shown = @(Get-TikTokBeste $script:All | ForEach-Object { $_.Clip }) }
        2 { $script:Shown = @($script:All | Where-Object { -not $_.Gepost -and ($_.MuziekNodig -or $_.Probleem -or $_.Zwak) } | Sort-Object { Get-SortKey $_ }) }
        default { $script:Shown = @($script:All | Sort-Object { Get-SortKey $_ }) }
    }
    $lst.BeginUpdate(); $lst.Items.Clear()
    foreach ($c in $script:Shown) { [void]$lst.Items.Add([string]$c.Title) }
    $lst.EndUpdate()
    if ($lst.Items.Count -gt 0) { $lst.SelectedIndex = [math]::Min([math]::Max($sel, 0), $lst.Items.Count - 1); $lblEmpty.Visible = $false }
    else {
        $txt.Text = ''; $txtTitle.Text = ''
        $lblEmpty.Text = switch ($script:View) {
            0 { "Geen clips in de wachtrij.`n`nZet een video met een .txt-bestand (zelfde naam, met de tekst en hashtags) in:`n" + $VandaagDir }
            1 { 'Alles wat op YouTube staat, staat ook op TikTok.' }
            2 { 'Er worden geen clips overgeslagen.' }
            default { "Nog geen clips gevonden in:`n" + $SocialsDir }
        }
        $lblEmpty.Visible = $true; $lblEmpty.BringToFront()
    }
    $tiktok = @(Get-TikTokBeste $script:All).Count
    $skip = @($script:All | Where-Object { -not $_.Gepost -and ($_.MuziekNodig -or $_.Probleem -or $_.Zwak) }).Count
    $kanaal = if ($script:Cfg.KanaalNaam) { [string]$script:Cfg.KanaalNaam + '   ' } else { '' }
    $lblSub.Text = ('{0}{1} in de wachtrij   {2} nog naar TikTok   {3} overgeslagen' -f $kanaal, $script:Queue.Count, $tiktok, $skip)
    $lblNext.Text = $(if ($script:Queue.Count) { 'Volgende: ' + $script:Queue[0].Title } else { 'De wachtrij is leeg.' })
    $btnTt.Text = $(if (Test-TikTokGekoppeld) { 'Post op TikTok' } else { 'TikTok klaarzetten' })
    $btnIg.Enabled = (Test-InstaGekoppeld)
    $viewBtns[1].Text = $(if ($tiktok) { 'Nog naar TikTok (' + $tiktok + ')' } else { 'Nog naar TikTok' })
    $viewBtns[2].Text = $(if ($skip) { 'Overgeslagen (' + $skip + ')' } else { 'Overgeslagen' })
    Update-AutoButton; Update-ViewButtons
    if ($script:Cfg.AutoGepauzeerd) { Set-Status ('LET OP: ' + $script:Cfg.AutoReden) }
    elseif (-not $status.Text -and (Test-Path -LiteralPath $LogFile)) { Set-Status ('Laatste melding: ' + [string](Get-Content -LiteralPath $LogFile -Tail 1 -Encoding UTF8)) }
    $lst.Invalidate()
}
function Set-View([int]$i) { $script:View = $i; $lst.SelectedIndex = -1; Refresh-List }
$viewBtns[0].Add_Click({ Set-View 0 }); $viewBtns[1].Add_Click({ Set-View 1 }); $viewBtns[2].Add_Click({ Set-View 2 }); $viewBtns[3].Add_Click({ Set-View 3 })

function Get-Selected {
    if ($lst.SelectedIndex -lt 0 -or $lst.SelectedIndex -ge @($script:Shown).Count) { [System.Windows.Forms.MessageBox]::Show('Kies eerst een clip in de lijst.') | Out-Null; return $null }
    return @($script:Shown)[$lst.SelectedIndex]
}

$lst.Add_SelectedIndexChanged({
    $lst.Invalidate()
    if ($lst.SelectedIndex -lt 0 -or $lst.SelectedIndex -ge @($script:Shown).Count) { return }
    $c = @($script:Shown)[$lst.SelectedIndex]
    $txtTitle.Text = $c.Title
    $txt.Text = $c.Text
    if ($c.Gepost -and $c.YouTubeId -ne 'al eerder gepost') { Set-Status ('Al op YouTube: https://youtube.com/shorts/{0}' -f $c.YouTubeId) }
    elseif (-not $script:Cfg.AutoGepauzeerd) { Set-Status ('Bestand: ' + $c.Mp4) }
})

# ---------------------------------------------------------------- uploaden vanuit het venster
$script:Job = $null; $script:JobClip = $null; $script:JobThenTikTok = $false
$timer = New-Object System.Windows.Forms.Timer; $timer.Interval = 1000
$timer.Add_Tick({
    if (-not $script:Job) { $timer.Stop(); return }
    if ($script:Job.State -eq 'Running' -or $script:Job.State -eq 'NotStarted') { Set-Status ("Uploaden naar YouTube... ({0} sec)" -f [int]((Get-Date) - $script:Job.PSBeginTime).TotalSeconds); return }
    $timer.Stop()
    $out = [string](Receive-Job $script:Job | Select-Object -Last 1)
    Remove-Job $script:Job -Force; $script:Job = $null
    $btnYt.Enabled = $true; $btnNext.Enabled = $true
    Exit-UploadLock
    $c = $script:JobClip
    $msg = Complete-Upload $c.Key $c.Game $out ([string]$script:Cfg.Privacy)
    Set-Status $msg
    if ($out -like 'OK|*' -and $msg -notlike 'LET OP*' -and $script:JobThenTikTok) {
        if (Test-TikTokGekoppeld) { if (Show-TikTokPost $c) { $msg += "`nOok op TikTok gezet." } }
        else { $waar = Prepare-TikTok $c; $msg += "`n`nTikTok staat klaar: sleep de video naar de uploadpagina. $waar Daarna: 'Staat op TikTok'." }
        Reload-State
        if ((Test-InstaGekoppeld) -and -not [string](Get-State $c.Key).instagram) { if (Show-InstaPost $c) { $msg += "`nOok op Instagram gezet." } }
        if ($c.TikTok -and (Test-Path -LiteralPath $c.Mp4)) { try { Move-ToGepost $c } catch { } }
        Set-Status $msg
    }
    Refresh-List
})

function Start-YouTube($c, [bool]$thenTikTok) {
    if ($script:Job) { Set-Status 'Er loopt al een upload.'; return }
    # Vers inlezen: misschien heeft de automatische taak deze clip net gepost.
    Reload-State; Reload-Cfg
    $c.Gepost = [bool]([string](Get-State $c.Key).youtube)
    if ($script:Cfg.AutoGepauzeerd) {
        $a = [System.Windows.Forms.MessageBox]::Show(("Posten staat op pauze:`n`n{0}`n`nToch uploaden?" -f $script:Cfg.AutoReden), 'Let op', 'YesNo')
        if ($a -ne 'Yes') { return }
    }
    if ($c.Gepost) {
        $a = [System.Windows.Forms.MessageBox]::Show('Deze clip staat al op YouTube. Nog een keer uploaden?', 'Let op', 'YesNo')
        if ($a -ne 'Yes') { return }
    }
    if ($c.MuziekNodig -or $c.Probleem -or $c.Zwak) {
        $why = if ($c.MuziekNodig) { 'stream met slecht geluid, er moet nog muziek onder' } elseif ($c.Probleem) { $c.Probleem } else { 'zwakke clip, viraal-score ' + $c.Score + $(if ($c.ZwakReden) { ': ' + $c.ZwakReden } else { '' }) }
        if ([System.Windows.Forms.MessageBox]::Show(('Deze clip wordt normaal overgeslagen ({0}). Toch uploaden?' -f $why), 'Let op', 'YesNo') -ne 'Yes') { return }
    }
    if (-not $txtTitle.Text.Trim()) { [System.Windows.Forms.MessageBox]::Show('Vul een titel in.') | Out-Null; return }
    try { $token = Get-AccessToken } catch { Set-Status ('Inloggen mislukt: ' + $_.Exception.Message); return }
    if (-not $c.Prive -and -not (Vraag-Prive $c ($txtTitle.Text + "`n" + $txt.Text))) { return }
    $privacy = $privacyMap[[string]$cmbPrivacy.SelectedItem]
    $script:Cfg.Privacy = $privacy; Save-Cfg
    $meta = New-UploadMeta $txtTitle.Text $txt.Text $privacy $c
    $c.Title = $txtTitle.Text.Trim(); $c.Text = $txt.Text
    if (-not (Enter-UploadLock)) { Set-Status 'Er loopt al een upload (misschien de automatische taak). Probeer het over een paar minuten opnieuw.'; return }
    $btnYt.Enabled = $false; $btnNext.Enabled = $false
    $script:JobClip = $c; $script:JobThenTikTok = $thenTikTok
    $script:Job = Start-Job -ScriptBlock $UploadJob -ArgumentList (Get-UploadArgs $c $token $meta)
    $timer.Start()
}


$btnNext.Add_Click({
    Set-View 0
    if (-not $script:Queue.Count) { Set-Status 'De wachtrij is leeg.'; return }
    $lst.SelectedIndex = 0
    Start-YouTube $script:Queue[0] $true
})
$btnYt.Add_Click({ $c = Get-Selected; if ($c) { Start-YouTube $c $false } })
$btnTt.Add_Click({ Invoke-PostTikTok })
$btnIg.Add_Click({ Invoke-PostInsta })
$btnSocials.Add_Click({ Invoke-Socials })
$btnTtDone.Add_Click({ Invoke-TikTokKlaar })
$btnRonde.Add_Click({ Invoke-TikTokRonde })
$btnClean.Add_Click({ Invoke-Opruimen })
$btnAuto.Add_Click({ Invoke-AutoKnop })
$btnMusic.Add_Click({ Invoke-MuziekKnop })
$btnStats.Add_Click({ Show-Cijfers })
$btnPhone.Add_Click({ Show-Telefoon })
$btnCheck.Add_Click({ Show-Controle })
$btnLog.Add_Click({ Open-Logboek })
$btnFolder.Add_Click({ Open-Clipsmap })
$btnSettings.Add_Click({ Invoke-InstellingenKnop })
$btnSetup.Add_Click({ Connect-YouTube })

# Past het venster niet op het scherm (bijv. een laptop), dan zo groot als het scherm.
$wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
# (Behalve bij een schermafbeelding voor de website: die wordt op volle grootte getekend.)
if (($form.Width -gt $wa.Width -or $form.Height -gt $wa.Height) -and -not ($env:CLIPPOSTER_SCREENSHOT -and -not $env:CLIPPOSTER_SHOT_SCREEN)) { $form.Size = New-Object System.Drawing.Size([math]::Min($form.Width, $wa.Width), [math]::Min($form.Height, $wa.Height)) }
$form.Add_Shown({
    Refresh-List
    if (-not $script:Cfg.Ingesteld -and -not $env:CLIPPOSTER_SCREENSHOT) {
        if (Show-Settings $true) { Set-Status "Klaar! Zet je clips (video + .txt met dezelfde naam) in de map 'Vandaag posten' en klik daarna op 'YouTube koppelen'."; Refresh-List }
    }
    if ($env:CLIPPOSTER_SCREENSHOT) {
        if ($lst.Items.Count -gt 1) { $lst.SelectedIndex = 1 }
        Set-Status 'Op YouTube gezet (public) op kanaal "jouwkanaal": https://youtube.com/shorts/...   Ook op TikTok en Instagram gezet.'
        $script:ShotTimer = New-Object System.Windows.Forms.Timer; $script:ShotTimer.Interval = 1500
        $script:ShotTimer.Add_Tick({
            $script:ShotTimer.Stop()
            Save-Shot $form $env:CLIPPOSTER_SCREENSHOT
            if ($env:CLIPPOSTER_SCREENSHOT_SETTINGS) { [void](Show-Settings $false) }
            $form.Close()
        })
        $script:ShotTimer.Start()
    }
})
$form.Add_FormClosing({ if ($script:Job) { Stop-Job $script:Job -ErrorAction SilentlyContinue } })
[void]$form.ShowDialog()
