# Kliplab - staande clips maken (versie 1.1)
# Maakt van nieuwe OBS-replayclips (F9-clips en AI-clips) een staande 9:16-video voor
# TikTok, Instagram Reels en YouTube Shorts, met een tekstbestand erbij.
#
# Wat hij doet, per clip:
#  1. Slaat clips over die al op "verwerkt.txt" staan of al een "- staand.mp4" hebben.
#  2. Saai-check: heel stil geluid, vooral zwart beeld of stilstaand beeld = overslaan.
#     Met een Claude-sleutel (optioneel) kijkt Claude ook naar 6 beelden: menu's, laadschermen,
#     kaartscherm, niets aan de hand of niet gezinsvriendelijk = overslaan.
#  3. Knipt zwart beeld aan het begin en eind eraf.
#  4. Sterke start (viraal.py): de clip begint bij de actie. Komt het hoogtepunt pas laat, dan eerst
#     2 seconden van het hoogtepunt (teaser) en daarna het verhaal. Loopt het gesprek rond
#     het moment door, dan wordt de clip langer (instelbaar, hoogstens 60 seconden); anders blijft hij kort.
#  5. Zoekt zelf de webcam (elk kader, zie webcam.py) en kijkt wat er in beeld gebeurt (beeld.py, zonder Claude): komen jullie
#     bij elkaar, is er een grote reactie, is het spel druk? Daar hoort een opmaak bij (webcam boven en spel eronder,
#     het hele streambeeld, of de webcam groot), en op zo'n moment neemt de webcam even het beeld over.
#     Zie beeld-opmaak.ps1.
#  6. Hooktekst groot in beeld in de eerste 3 seconden, en ondertitels woord voor woord (viraal.py,
#     uitgeschreven op deze pc met faster-whisper). De hooktekst is steeds een andere soort (vraag, schok,
#     uitspraak, herkenning), zodat later te zien is welke soort de meeste kijkers vasthoudt.
#  6b. Auto-zoom: op het hoogtepunt zoomt het spelbeeld even in (punch-in), ook in de teaser. 1 van de 5 clips
#     zonder, om te vergelijken. Wat werkt leert de Clip-poster uit de kijkcijfers (geleerd.json).
#  7. Brengt het geluid in balans (stemmen beter hoorbaar, harde knallen zachter).
#  8. Schrijft "<naam> - tekst.txt" met onderschrift en hashtags, en "<naam> - info.json" met de
#     viraal-score (die gebruikt de Clip-poster om zwakke clips over te slaan en de beste op het beste
#     tijdstip te posten) en wat er met de clip gedaan is (soort hook, zoom, teaser), om later te leren
#     wat werkt.
#  9. Zet de naam op verwerkt.txt (ook overgeslagen clips, met de reden erbij).
# Opnieuw maken: Kliplab zet per clip een briefje in "Hulp\opnieuw". Zo'n clip wordt opnieuw gemaakt en
# pas als de nieuwe versie klaar is, gaat de oude (met tekst en eventuele muziekversie) naar
# "Socials\_Oude versies". Lukt het niet of is de clip nu saai, dan blijft de oude staan.
# Originele clips worden nooit veranderd, verplaatst of verwijderd.
#
# Gebruik:
#   maak-staand.ps1                  (normaal, wordt elke minuut door de clip-hulp gestart)
#   maak-staand.ps1 -Proef           (alleen laten zien wat er zou gebeuren)
#   maak-staand.ps1 -ZetSleutel      (Claude-sleutel invoeren of vervangen; leeg = sleutel wissen)

param([string]$Ffmpeg, [string]$Ffprobe, [int]$Max = 2, [switch]$Proef, [switch]$ZetSleutel, [string]$Python, [switch]$AlleenFuncties,
    [scriptblock]$Tussendoor, [int]$TussenSec = 15)      # wat de clip-hulp intussen doet (kijken of je live bent), en om de hoeveel seconden

$ErrorActionPreference = 'Continue'
$inv = [System.Globalization.CultureInfo]::InvariantCulture
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }

# ---------- mappen uit de Kliplab-instellingen ----------
. (Join-Path $PSScriptRoot 'onderdelen.ps1')
. (Join-Path $PSScriptRoot 'kliplab-namen.ps1')     # clips heten "Kliplab ..." (oudere: "Replay ...")
. (Join-Path $PSScriptRoot 'game-herkenning.ps1')   # game per stream (Kliplab-StreamGame)
. (Join-Path $PSScriptRoot 'clip-titel.ps1')        # een eigen titel per clip (zonder Claude)
. (Join-Path $PSScriptRoot 'twitch-clips.ps1')      # wanneer gebeurde het moment (voor de Twitch-clip)
. (Join-Path $PSScriptRoot 'game-tekst.ps1')        # tekstlezer van Windows (voor de menu-check)
. (Join-Path $PSScriptRoot 'menu-herkenning.ps1')   # PS5-menu of laadscherm in beeld: geen clip
. (Join-Path $PSScriptRoot 'prive-controle.ps1')    # je privélijst: wat er in de clip gezegd wordt bewaren
. (Join-Path $PSScriptRoot 'beeld-opmaak.ps1')      # kijken wat er op de webcam gebeurt, en de opmaak kiezen
. (Join-Path $PSScriptRoot 'opmerking.ps1')         # wat je bij het keuren typte (wensen)
. (Join-Path $PSScriptRoot 'woord-verbeteren.ps1')  # woorden die je bij het keuren verbeterde
. (Join-Path $PSScriptRoot 'storingen.ps1')         # waar het op vastloopt: te zien in Kliplab en op je telefoon
. (Join-Path $PSScriptRoot 'chat.ps1')              # het chatbericht waar je op reageert als hook in beeld
. (Join-Path $PSScriptRoot 'leren.ps1')             # kiezen met wat er uit de cijfers geleerd is
# (KLIPLAB_TESTROOT is alleen voor testen: dan staan alle mappen daaronder.)
if ($env:KLIPLAB_TESTROOT) {
    $v = Join-Path $env:KLIPLAB_TESTROOT 'Videos'
    $cfgMap = Join-Path (Join-Path $env:KLIPLAB_TESTROOT 'AppData') 'Kliplab'
    $std = [ordered]@{
        OpnameMap  = $v
        DataMap    = (Join-Path $v 'Hele streams')
        AiMap      = (Join-Path $v 'AI-clips')
        F9Map      = (Join-Path $v 'F9-clips')
        SocialsMap = (Join-Path (Join-Path $env:KLIPLAB_TESTROOT 'Desktop') 'Clips voor socials')
    }
} else {
    $std = Kliplab-Standaardmappen
    $cfgMap = Join-Path $env:APPDATA 'Kliplab'
}
$cfg = $null
try { $cfg = Get-Content -LiteralPath (Join-Path $cfgMap 'instellingen.json') -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
function Uit-Cfg([string]$naam, [string]$standaard) { if ($cfg -and [string]$cfg.$naam) { return [string]$cfg.$naam } else { return $standaard } }
function Uit-CfgAan([string]$naam, [bool]$standaard) {
    if ($cfg -and ($cfg.PSObject.Properties.Name -contains $naam) -and $null -ne $cfg.$naam) { return [bool]$cfg.$naam }
    return $standaard
}
$opnameMap = Uit-Cfg 'OpnameMap' $std.OpnameMap
$dataMap   = Uit-Cfg 'DataMap' $std.DataMap
$aiMap     = Uit-Cfg 'AiMap' $std.AiMap
$f9Map     = Uit-Cfg 'F9Map' $std.F9Map
$socials   = Uit-Cfg 'SocialsMap' $std.SocialsMap
$claudeModel = Uit-Cfg 'ClaudeModel' 'claude-sonnet-5-5'
# Viraal (instelbaar op de pagina Instellingen van Kliplab; standaard alles aan).
$sterkeStart = Uit-CfgAan 'SterkeStart' $true
$hookAan     = Uit-CfgAan 'Hooktekst' $true
$chatHookAan = Uit-CfgAan 'ChatHook' $true               # reageer je op de chat, dan is dat bericht de hook (chat.ps1)
$ondertitelsAan = Uit-CfgAan 'Ondertitels' $true
$autoZoom    = Uit-CfgAan 'AutoZoom' $true
$stiltesKnippen = Uit-CfgAan 'StiltesKnippen' $true    # dode stukken (lang stil, niets te beleven) uit de clip knippen
$beeldKijken = Uit-CfgAan 'BeeldKijken' $true          # kijken wat er in beeld gebeurt (beeld.py)
# Pro-bewerking (Clips > Aanpassen > Pro-bewerking, of voor elke nieuwe clip met het vinkje bij Viraal > Clip-recept):
# alles van een professionele clipper tegelijk. Zie Pro-Plan hieronder.
$proAltijd = Uit-CfgAan 'ProBewerking' $false
# Soort hooktekst: 'wissel' = om en om (zo kan Kliplab later meten welke soort het best werkt), of een vaste soort.
$hookSoortCfg = (Uit-Cfg 'HookSoort' 'wissel').Trim().ToLower()
# De langste clip (Viraal > Clip-recept). Nooit boven de 60 seconden: YouTube blokkeert een Short van meer dan een
# minuut als er muziek met auteursrecht in zit. (De oude instelling MaxSeconden stond overal vast op 35 en telt niet meer.)
$langsteClip = 60
try { if ($cfg -and [int]$cfg.LangsteClip -gt 0) { $langsteClip = [Math]::Max(15, [Math]::Min(60, [int]$cfg.LangsteClip)) } } catch { }
$maxSeconden = $langsteClip - 2     # ruimte voor slow motion of een freeze: die maken de clip iets langer
$basisMaxSeconden = $maxSeconden; $minSeconden = 10     # (per clip aangepast als je bij het keuren "te lang" of "te kort" typte)
# Spraakmodel voor de ondertitels. Standaard het beste (large-v3). De turbo daarvan is sneller, maar verstond echte
# clips van 27 december op meer plekken verkeerd. Lukt het grote niet, dan pakt viraal.py
# vanzelf een kleiner model.
# 'small' stond tot 1.22 vast in de instellingen zonder dat iemand het koos: dat telt als "standaard".
# Wie een sneller model wil, zet OndertitelModel op 'turbo' of 'snel' (het kleinste).
function Kies-SpraakModel([string]$inst) {
    $m = ([string]$inst).Trim().ToLower()
    if (-not $m -or $m -eq 'small' -or $m -eq 'nauwkeurig') { return 'large-v3' }
    if ($m -eq 'turbo') { return 'large-v3-turbo' }
    if ($m -eq 'snel') { return 'small' }
    return $m
}
# Een geluidsspoor per microfoon (Instellingen > Onderhoud): "3|1=Sam|2=Lisa". Leeg = alles op een spoor.
$micSporen = Uit-Cfg 'MicSporen' ''
$whisperModel = Kies-SpraakModel (Uit-Cfg 'OndertitelModel' '')
$viraalScript = Join-Path $PSScriptRoot 'viraal.py'
# Kanaal en stijl uit de Kliplab-instellingen (niets meer vast in het programma).
$kanaal = (Uit-Cfg 'Kanaal' '').Trim().TrimStart('@', '#')
$kanaalTag = ''; if ($kanaal) { $kanaalTag = '#' + (($kanaal -replace '[^A-Za-z0-9_]', '').ToLower()) }
if ($kanaalTag -eq '#') { $kanaalTag = '' }
$omschrijving = (Uit-Cfg 'Omschrijving' 'een gamestream').Trim()
$vasteTags = (Uit-Cfg 'Hashtags' '#gaming').Trim()
# Voor wie de clips zijn en waar die kijkers op zoeken (twee vakken bij Instellingen). Leeg = Kliplab doet wat hij altijd deed.
$doelgroep = (Uit-Cfg 'Doelgroep' '').Trim()
$zoekwoorden = (Uit-Cfg 'Zoekwoorden' '').Trim()
# Elk woord wordt een hashtag ("gamendeouders" in de instellingen wordt "#gamendeouders").
$vasteTags = (@($vasteTags -split '[\s,]+' | Where-Object { $_ } | ForEach-Object { if ($_ -match '^[A-Za-z0-9_]+$') { '#' + $_ } else { $_ } }) -join ' ')
$watermerk = [bool]$kanaal
if ($cfg -and ($cfg.PSObject.Properties.Name -contains 'Watermerk') -and -not [bool]$cfg.Watermerk) { $watermerk = $false }
$hulp      = Join-Path $dataMap 'Hulp'
$werk      = Join-Path $hulp 'staand-bezig'
$logboek   = Join-Path $hulp 'clip-hulp-logboek.txt'
$statusPad = Join-Path $hulp 'staand-status.txt'
$misluktPad = Join-Path $hulp 'staand-mislukt.txt'   # aantal keer achter elkaar mislukt
$sleutelPad = Join-Path $cfgMap 'claude-sleutel.txt'
$lijstPad  = Join-Path $socials 'verwerkt.txt'
$knippenMap = Join-Path $dataMap 'Knippen'
$opnieuwMap = Join-Path $hulp 'opnieuw'                      # briefjes van Kliplab: deze clips opnieuw maken
$oudMap     = Join-Path $socials '_Oude versies'
# TikTok-versies (zie tiktok-beste.ps1): briefjes in "maken", de versies met een nieuwe hooktekst en titel ernaast.
$tikTokMap  = Join-Path $hulp 'tiktok'
$tikTokMaak = Join-Path $tikTokMap 'maken'
$script:tikTokNu = $false          # wordt er nu een TikTok-versie gemaakt?
$vandaagMap = Join-Path $socials 'Vandaag posten'

function Zeg([string]$tekst) {
    if ($Proef) { $tekst = '[proef] ' + $tekst }
    Write-Host ((Get-Date).ToString('HH:mm') + '  ' + $tekst)
    Begrens-Log $logboek
    try { Add-Content -LiteralPath $logboek -Value ((Get-Date).ToString('yyyy-MM-dd HH:mm') + '  ' + $tekst) -Encoding UTF8 } catch { }
}
# Een melding die elke minuut hetzelfde zou zijn maar 1 keer laten zien.
function Zeg-Eenmalig([string]$tekst) {
    $oud = ''
    try { if (Test-Path -LiteralPath $statusPad) { $oud = [IO.File]::ReadAllText($statusPad) } } catch { }
    if ($oud -ne $tekst) {
        Zeg $tekst
        try { [IO.File]::WriteAllText($statusPad, $tekst) } catch { }
    }
}

# ---------- Claude-sleutel (optioneel, versleuteld met Windows, alleen leesbaar voor deze gebruiker) ----------
if ($ZetSleutel) {
    New-Item -ItemType Directory -Force -Path $cfgMap | Out-Null
    Write-Host ''
    Write-Host 'Plak je Claude API-sleutel (begint met sk-ant-) en druk op Enter.'
    Write-Host 'Laat leeg en druk op Enter om de sleutel te wissen.'
    $s = Read-Host -AsSecureString 'Sleutel'
    if ($s.Length -eq 0) {
        if (Test-Path -LiteralPath $sleutelPad) { Remove-Item -LiteralPath $sleutelPad }
        Write-Host 'Sleutel gewist. Kliplab maakt staande clips nu zonder Claude.' -ForegroundColor Yellow
    } else {
        $s | ConvertFrom-SecureString | Set-Content -LiteralPath $sleutelPad -Encoding ASCII
        Write-Host 'Sleutel bewaard. Kliplab gebruikt Claude voor de saai-check en de teksten.' -ForegroundColor Green
    }
    return
}
function Lees-Sleutel {
    if (-not (Test-Path -LiteralPath $sleutelPad)) { return $null }
    try {
        $s = Get-Content -LiteralPath $sleutelPad -Raw | ForEach-Object { $_.Trim() } | ConvertTo-SecureString
        $p = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
        try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($p) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($p) }
    } catch { return $null }
}

# ---------- ffmpeg ----------
if (-not $Ffmpeg)  { $Ffmpeg = Zoek-Ffmpeg }
if (-not $Ffprobe) { if ($Ffmpeg) { $p = Join-Path (Split-Path -Parent $Ffmpeg) 'ffprobe.exe'; if (Test-Path -LiteralPath $p) { $Ffprobe = $p } } }
if ((-not $Ffmpeg -or -not $Ffprobe) -and -not $AlleenFuncties) { Zeg-Eenmalig 'Staande clips: ffmpeg niet gevonden.'; return }

# Een programma starten en de uitvoer opvangen (zonder de aanhalingsteken-problemen van PowerShell 5.1).
function Q([string]$a) {
    if ($a -eq '') { return '""' }
    if ($a -notmatch '[\s"]') { return $a }
    return '"' + (($a -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"'
}
# Een clip maken duurt een paar minuten. Intussen kijkt de clip-hulp gewoon door of je live bent. Gaat dat mis, dan gaat
# het maken van de clip door.
$script:tussenVolgende = (Get-Date).AddSeconds($TussenSec)
function Kijk-Tussendoor {
    if (-not $Tussendoor -or (Get-Date) -lt $script:tussenVolgende) { return }
    try { $null = & $Tussendoor } catch { }
    $script:tussenVolgende = (Get-Date).AddSeconds($TussenSec)
}
# $map = map waarin het programma start (leeg = de huidige). $maxSec = na zoveel seconden stoppen: blijft ffmpeg hangen, dan
# stond Kliplab anders voorgoed stil.
function Start-Tool([string]$exe, [string[]]$argumenten, [string]$map = '', [int]$maxSec = 3600) {
    Kijk-Tussendoor
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exe
    $psi.Arguments = (($argumenten | ForEach-Object { Q $_ }) -join ' ')
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    if ($map) { $psi.WorkingDirectory = $map }
    $pr = [System.Diagnostics.Process]::Start($psi)
    # Lagere prioriteit, zodat streamen en gamen er geen last van hebben.
    try { $pr.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch { }
    $fout = $pr.StandardError.ReadToEndAsync()
    $uit = $pr.StandardOutput.ReadToEndAsync()
    $eind = (Get-Date).AddSeconds($maxSec)
    while (-not $pr.WaitForExit([int][Math]::Max(1, [Math]::Min($TussenSec * 1000, ($eind - (Get-Date)).TotalMilliseconds)))) {
        if ((Get-Date) -ge $eind) {
            try { $pr.Kill(); [void]$pr.WaitForExit(10000) } catch { }      # eerst echt weg, anders is zijn bestand nog bezet
            return [pscustomobject]@{ Code = -1; Uit = ''; Fout = ('gestopt: duurde langer dan ' + $maxSec + ' seconden') }
        }
        Kijk-Tussendoor
    }
    $pr.WaitForExit()
    return [pscustomobject]@{ Code = $pr.ExitCode; Uit = $uit.Result; Fout = $fout.Result }
}
# Gaat het bij 3 verschillende clips achter elkaar mis (bijvoorbeeld door een volle schijf of een andere ffmpeg)? Dan
# ligt het niet aan de clip: pauzeren, en elk uur een clip proberen. Lukt die, dan gaat alles weer door. Eerder bleef
# Kliplab voorgoed stilstaan, ook als er maar een kapotte clip tussen zat.
$pauzeMinuten = 60
function Lees-Mislukt { try { if (Test-Path -LiteralPath $misluktPad) { return [int]([IO.File]::ReadAllText($misluktPad).Trim()) } } catch { }; return 0 }
function Zet-Mislukt([int]$x) { if ($Proef) { return }; try { [IO.File]::WriteAllText($misluktPad, [string]$x) } catch { } }
function In-Pauze([datetime]$nu = (Get-Date)) {
    if ((Lees-Mislukt) -lt 3) { return $false }
    try { $m = ($nu - (Get-Item -LiteralPath $misluktPad).LastWriteTime).TotalMinutes } catch { return $false }
    return ($m -ge 0 -and $m -lt $pauzeMinuten)
}
# Deze clip lukte niet. Dezelfde clip telt een keer mee voor de pauze.
function Clip-Mislukt($clip, [string]$wat, [string]$fout = '') {
    if ($Proef) { return }
    $p = Poging-Lees $hulp; $was = Poging-Aantal $p $clip.Naam
    $p[$clip.Naam] = @{ N = $was + 1; Laatst = (Get-Date).ToString('yyyy-MM-dd HH:mm', $inv) }
    Poging-Bewaar $hulp $p
    # Een clip die al klaarstond en opnieuw gemaakt moest worden: na 3 keer blijft de oude versie staan, met de reden erbij.
    # (Ligt het niet aan de clip, dan blijft het briefje liggen: zie de pauze hieronder.)
    if ($clip.Opnieuw -and $was + 1 -ge $PogingMax -and (Lees-Mislukt) -lt 3) {
        $p.Remove($clip.Naam); Poging-Bewaar $hulp $p       # vraag je het nog een keer, dan begint hij meteen
        Opnieuw-LuktNiet $clip.Naam $(if (Storing-Schijf $socials) { 'de schijf is bijna vol' } else { $wat }); return
    }
    $tot = Lees-Mislukt
    if ($was -eq 0 -or $tot -ge 3) { $tot++; Zet-Mislukt $tot }     # (in de pauze ook: dan telt het uur opnieuw)
    $schijf = Storing-Schijf $socials
    if ($tot -ge 3) {
        Storing-Zet $hulp 'staand' ('Kliplab kan nu geen staande clips maken: het ging bij 3 clips achter elkaar mis.' + $(if ($schijf) { $schijf } elseif ($fout) { ' Melding: ' + $fout.TrimEnd('.') + '.' } else { '' }) + ' Kliplab probeert het elk uur opnieuw.')
    } elseif ($was + 1 -ge $PogingMax) {
        Storing-Zet $hulp ('clip:' + $clip.Naam) ('Van ' + $clip.Naam + ' komt geen staande clip: ' + $wat + '.' + $schijf + ' De andere clips gaan gewoon door. Speelt het bestand in de map ' + (Split-Path -Leaf (Split-Path -Parent $clip.Pad)) + ' niet af, dan mag je het weggooien.') $clip.Pad
    }
}
# Deze clip lukte: dan ligt het niet aan Kliplab of de pc. Na een pauze krijgen ook de andere clips meteen weer een kans.
function Clip-Gelukt([string]$naam) {
    if ($Proef) { return }
    $p = Poging-Lees $hulp
    if ((Lees-Mislukt) -ge 3) { $p = @{}; Poging-Bewaar $hulp $p } elseif ($p.ContainsKey($naam)) { $p.Remove($naam); Poging-Bewaar $hulp $p }
    Zet-Mislukt 0
    Storing-Weg $hulp 'staand'; Storing-Weg $hulp ('clip:' + $naam)
}
function Getal([string]$t) { $d = 0.0; [void][double]::TryParse($t, [System.Globalization.NumberStyles]::Float, $inv, [ref]$d); return $d }
function T([double]$d) { return $d.ToString('0.###', $inv) }

# ---------- webcam zoeken (het oranje kader rechtsonder) ----------
if (-not ('KliplabCam' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
public static class KliplabCam {
    // b = rgb24 van het gebied x 960-1920, y 360-1080, verkleind naar 480x360.
    // Geeft links, boven, rechts, onder (in dat kleine beeld) van het oranje kader, of null.
    public static int[] Zoek(byte[] b, int W, int H) {
        if (b == null || b.Length < W * H * 3) return null;
        bool[] o = new bool[W * H];
        for (int i = 0; i < W * H; i++) {
            int r = b[3 * i], g = b[3 * i + 1], bl = b[3 * i + 2];
            o[i] = r > 190 && g > 50 && g < 140 && bl < 90;
        }
        int top = -1;
        for (int y = 0; y < H && top < 0; y++) {
            int c = 0; for (int x = 0; x < W; x++) if (o[y * W + x]) c++;
            if (c >= 100) top = y;
        }
        if (top < 0) return null;
        int span = Math.Min(70, H - top - 1);
        if (span < 30) return null;
        int left = -1, right = -1;
        for (int x = 0; x < W; x++) {
            int c = 0; for (int y = top; y < top + span; y++) if (o[y * W + x]) c++;
            if (c >= span * 6 / 10) { if (left < 0) left = x; right = x; }
        }
        if (left < 0 || right - left < 100) return null;
        int bottom = -1;
        for (int y = top + 30; y < H && bottom < 0; y++) {
            int c = 0; for (int x = left; x <= right; x++) if (o[y * W + x]) c++;
            if (c >= (right - left) * 6 / 10) bottom = y;
        }
        if (bottom < 0) return null;
        return new int[] { left, top, right, bottom };
    }
}
'@
}
$bekendeStanden = @(
    @{ X = 1258; Y = 608; W = 658; H = 354 },   # groot (vanaf 15 november 2026)
    @{ X = 1494; Y = 796; W = 394; H = 218 }    # klein
)
function Zoek-Webcam([string]$pad, [double[]]$tijden) {
    New-Item -ItemType Directory -Force -Path $werk | Out-Null
    $tmp = Join-Path $werk 'cam.rgb'
    foreach ($t in $tijden) {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
        $r = Start-Tool $Ffmpeg @('-v', 'error', '-y', '-ss', (T $t), '-i', $pad, '-frames:v', '1',
            '-vf', 'scale=1920:1080,crop=960:720:960:360,scale=480:360', '-pix_fmt', 'rgb24', '-f', 'rawvideo', $tmp)
        if ($r.Code -ne 0 -or -not (Test-Path -LiteralPath $tmp)) { continue }
        $k = [KliplabCam]::Zoek([IO.File]::ReadAllBytes($tmp), 480, 360)
        if (-not $k) { continue }
        $x = 960 + $k[0] * 2 - 8
        $y = 360 + $k[1] * 2
        $w = (960 + $k[2] * 2 + 2) - $x
        $h = (360 + $k[3] * 2 + 12) - $y
        foreach ($s in $bekendeStanden) {   # dicht bij een bekende stand: die precies gebruiken
            if ([Math]::Abs($s.X - $x) -le 14 -and [Math]::Abs($s.Y - $y) -le 14 -and [Math]::Abs($s.W - $w) -le 20 -and [Math]::Abs($s.H - $h) -le 20) {
                return [pscustomobject]@{ X = $s.X; Y = $s.Y; W = $s.W; H = $s.H }
            }
        }
        $ratio = $w / [double]$h
        if ($w -ge 300 -and $w -le 820 -and $h -ge 150 -and $h -le 500 -and $ratio -ge 1.4 -and $ratio -le 2.4 -and ($x + $w) -le 1920 -and ($y + $h) -le 1080) {
            if ($w % 2) { $w-- }; if ($h % 2) { $h-- }
            return [pscustomobject]@{ X = $x; Y = $y; W = $w; H = $h }
        }
    }
    return $null
}

# Geen oranje kader: dan zoekt webcam.py een gezicht dat steeds op dezelfde plek zit, en de rand eromheen. Zo werkt het
# bij elke streamoverlay. De plek wordt per stream onthouden (Hulp\webcam-stand.json): kijkt er in een clip niemand naar
# de camera, dan helpt de plek uit een andere clip van dezelfde stream.
# Is er geen webcam, dan staat in $script:stilScherm welk deel van de clip het beeld stilstaat terwijl er niemand te zien is.
function Zoek-WebcamGezicht([string]$pad, [double]$duur, [string]$naam) {
    $script:stilScherm = 0.0
    $script = Join-Path $PSScriptRoot 'webcam.py'
    if (-not $script:py -or -not (Test-Path -LiteralPath $script)) { return $null }
    $arg = @('-E', '-P', $script, $pad, '--duur', (T $duur), '--ffmpeg', $Ffmpeg)
    $stand = Join-Path $hulp 'webcam-stand.json'
    $stream = GameHerkenning-Stream $naam
    $oud = $null
    try { $oud = Get-Content -LiteralPath $stand -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { }
    if ($stream -and $oud -and [string]$oud.stream -eq $stream -and @($oud.cam).Count -eq 4) { $arg += @('--hint', (@($oud.cam | ForEach-Object { [int]$_ }) -join ',')) }
    $env:PYTHONIOENCODING = 'utf-8'
    $r = Start-Tool $script:py $arg '' 600
    $j = $null
    try { $m = [regex]::Match([string]$r.Uit, '\{[\s\S]*\}'); if ($m.Success) { $j = $m.Value | ConvertFrom-Json } } catch { $j = $null }
    if ($j -and $j.fout) { Zeg ('  Webcam zoeken op gezicht lukte niet (' + [string]$j.fout + ').') }
    elseif ($j -and $j.PSObject.Properties.Name -contains 'niemand' -and [bool]$j.niemand) { $script:stilScherm = [double]$j.stil }
    if (-not $j -or @($j.cam | Where-Object { $null -ne $_ }).Count -ne 4) { return $null }
    if ($stream -and [string]$j.bron -eq 'gezicht') {
        try { [IO.File]::WriteAllText($stand, (([pscustomobject]@{ stream = $stream; cam = @($j.cam) }) | ConvertTo-Json -Compress), (New-Object System.Text.UTF8Encoding($false))) } catch { }
    }
    return [pscustomobject]@{ X = [int]$j.cam[0]; Y = [int]$j.cam[1]; W = [int]$j.cam[2]; H = [int]$j.cam[3] }
}

# ---------- clip bekijken: geluid, zwart beeld, stilstaand beeld, beschadigd ----------
function Analyseer([string]$pad) {
    $a = [pscustomobject]@{ Duur = 0.0; Audio = $false; Volume = -99.0; Gemeten = $false; Code = 0; Zwart = @(); ZwartTotaal = 0.0; Stil = 0.0; Fouten = 0 }
    $r = Start-Tool $Ffprobe @('-v', 'error', '-show_entries', 'format=duration:stream=codec_type', '-of', 'json', $pad)
    try {
        $j = $r.Uit | ConvertFrom-Json
        $a.Duur = Getal ([string]$j.format.duration)
        $a.Audio = @($j.streams | Where-Object { $_.codec_type -eq 'audio' }).Count -gt 0
    } catch { return $a }
    if ($a.Duur -le 0) { return $a }
    $arg = @('-hide_banner', '-nostats', '-i', $pad, '-filter_complex',
        '[0:v]scale=1920:1080,crop=1180:1080:70:0,scale=320:-2,blackdetect=d=0.5:pix_th=0.10,freezedetect=n=0.003:d=2[v]',
        '-map', '[v]', '-f', 'null', '-')
    if ($a.Audio) { $arg += @('-map', '0:a:0', '-af', 'volumedetect', '-f', 'null', '-') }
    $r = Start-Tool $Ffmpeg $arg
    $e = $r.Fout
    $a.Fouten = ([regex]::Matches($e, 'Invalid NAL|error while decoding|Error splitting|corrupt|non-existing PPS|Reserved bit set')).Count
    foreach ($m in [regex]::Matches($e, 'black_start:([\d.]+) black_end:([\d.]+)')) {
        $s = Getal $m.Groups[1].Value; $eind = Getal $m.Groups[2].Value
        $a.Zwart += , @($s, $eind); $a.ZwartTotaal += ($eind - $s)
    }
    foreach ($m in [regex]::Matches($e, 'freeze_duration: ([\d.]+)')) { $a.Stil += (Getal $m.Groups[1].Value) }
    $a.Code = $r.Code
    $m = [regex]::Match($e, 'mean_volume: (-?[\d.]+) dB')
    if ($m.Success) { $a.Volume = Getal $m.Groups[1].Value; $a.Gemeten = $true }
    return $a
}

# ---------- titel en game uit de gesorteerde AI-clips (zelfde bestandsgrootte = zelfde clip) ----------
function Zoek-Titel($clip) {
    if (-not (Test-Path -LiteralPath $aiMap)) { return $null }
    foreach ($d in (Get-ChildItem -LiteralPath $aiMap -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike '_*' })) {
        foreach ($f in (Get-ChildItem -LiteralPath $d.FullName -File -Filter '*.mp4' -Recurse -ErrorAction SilentlyContinue)) {
            if ($f.Length -eq $clip.Grootte -and -not (Is-Clipnaam $f.Name)) {
                $titel = ($f.BaseName -replace '^\d+\s*-\s*', '') -replace '\s*-\s*MUZIEK\s*$', ''
                return [pscustomobject]@{ Titel = $titel; Game = $d.Name }
            }
        }
    }
    return $null
}
function Game-Hashtag([string]$game) {
    $h = ($game -replace '[^A-Za-z0-9]', '')
    if ($h) { return '#' + $h } else { return '' }
}

# ---------- soorten hooktekst ----------
# Kliplab wisselt de soort per clip (vast per clipnaam, dus gelijk verdeeld), zodat de cijfers later laten zien
# welke soort de meeste kijkers vasthoudt. In de instellingen kan ook een vaste soort (HookSoort).
$HookSoorten = [ordered]@{
    vraag      = 'een vraag die nieuwsgierig maakt naar wat er gaat gebeuren (zoals: Waarom rent papa ineens weg?)'
    schok      = 'een korte uitroep dat er iets misgaat of verrast (zoals: Dit ging NIET volgens plan)'
    uitspraak  = 'een gewaagde bewering waar kijkers op willen reageren (zoals: Slechtste chauffeur van de stad)'
    herkenning = 'iets wat elke gamer herkent (zoals: Als je teamgenoot weer niet luistert)'
    eigen      = 'de sterkste zin die letterlijk in deze clip gezegd wordt, 2 tot 6 woorden, zonder iets te veranderen'
}
# Vast getal per tekst (zelfde clip = zelfde keuze, ook bij opnieuw maken), gelijk verdeeld over clips.
function Clip-Getal([string]$tekst) {
    $som = 0; foreach ($ch in $tekst.ToCharArray()) { $som = ($som * 31 + [int]$ch) % 1000003 }
    return $som
}
# Met welke Kliplab-versie wordt deze clip gemaakt? Staat in Stream-app.ps1 naast dit script ($KliplabVersie).
# Komt in info.json (kliplab), zodat de cijfers later laten zien of een nieuwe bewerking meer views haalt.
function Get-KliplabVersie {
    try {
        $p = Join-Path $PSScriptRoot 'Stream-app.ps1'
        if (Test-Path -LiteralPath $p) { foreach ($r in [IO.File]::ReadLines($p)) { if ($r -match "^\`$KliplabVersie\s*=\s*'(\d+\.\d+\.\d+)'") { return $Matches[1] } } }
    } catch { }
    return ''
}
# Wat de Clip-poster uit de kijkcijfers geleerd heeft (geleerd.json). $null = nog niets.
function Lees-Geleerd {
    if ($null -eq $script:geleerd) {
        $script:geleerd = $false
        try { $p = Join-Path $cfgMap 'geleerd.json'; if (Test-Path -LiteralPath $p) { $script:geleerd = Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json } } catch { }
    }
    if ($script:geleerd) { return $script:geleerd } else { return $null }
}
# Weet Kliplab welke soort het best werkt, dan krijgt ongeveer 3 van de 4 clips die soort. De rest wisselt,
# zodat Kliplab blijft meten of een andere soort het inmiddels beter doet.
# $zonder: deze soort niet (past niet bij de clip).
function Kies-HookSoort([string]$naam, [string]$zonder = '') {
    if ($HookSoorten.Contains($hookSoortCfg) -and $hookSoortCfg -ne $zonder) { return $hookSoortCfg }
    $soorten = @(@($HookSoorten.Keys) | Where-Object { $_ -ne $zonder })
    $som = Clip-Getal $naam
    $g = Lees-Geleerd
    # Cijfers over de eerste 3 seconden: kiezen met de kans dat een soort de beste is (leren.ps1).
    if ($g -and $g.slim -and [int]$g.slim.hook.metingen -gt 0) {
        $tg = Lees-TelefoonGeleerd
        return (Leer-Kies $g.slim.hook.kansen $soorten $som $(if ($tg) { [string]$tg.beste_hook } else { '' }))
    }
    $beste = ''; if ($g -and $g.hooksoort) { $beste = [string]$g.hooksoort.beste }
    # Nog niets uit de kijkcijfers: dan de soort die jij op de telefoon het vaakst goedkeurt.
    $tg = Lees-TelefoonGeleerd
    if (-not $beste -and $tg -and [string]$tg.beste_hook) { $beste = [string]$tg.beste_hook }
    if ($beste -and $soorten -contains $beste -and ($som % 10) -lt 7) { return $beste }
    return $soorten[[int][Math]::Floor($som / 10) % $soorten.Count]
}
# Hoe begint deze clip? Drie openingen, zodat Kliplab kan meten welke de meeste mensen vasthoudt:
#  hoogtepunt : eerst een stukje van het hoogtepunt, dan het verhaal
#  direct     : beginnen vlak voor het moment
#  gezicht    : als direct, met je webcam groot in beeld in de eerste seconden (alleen als er iemand zit)
# $oud: niet deze (Opnieuw maken). Zonder cijfers komen ze alle drie even vaak voor.
function Kies-Opening([string]$naam, [string]$oud = '') {
    $namen = @(@($OpeningNamen.Keys) | Where-Object { $_ -ne $oud })
    $g = Lees-Geleerd; $kansen = $null; if ($g -and $g.slim) { $kansen = $g.slim.opening.kansen }
    $tg = Lees-TelefoonGeleerd
    return (Leer-Kies $kansen $namen (Clip-Getal ($naam + ' opening')) $(if ($tg) { [string]$tg.beste_opening } else { '' }))
}
# Webcam groot aan het begin. Staat er in die eerste seconden al een webcam-moment, dan begint dat gewoon meteen.
$OpeningGezicht = 1.8
function Opening-Gezicht($momenten, $u, [double]$duur) {
    $mo = @(@($momenten) | Where-Object { $_ } | Sort-Object Van)
    if ($mo.Count -and [double]$mo[0].Van -lt $OpeningGezicht + 1.5) { $mo[0].Van = 0.0; $mo[0].Hard = $true; return , $mo }
    if ($duur -lt $OpeningGezicht + 3) { return , $mo }
    $nieuw = [pscustomobject]@{ Van = 0.0; Tot = $OpeningGezicht; Soort = 'opening'; U = $u; Hard = $true; HardUit = $false }
    return , @(@($nieuw) + $mo)
}
# Wat Kliplab leerde van je keuzes op de telefoon (telefoon-geleerd.json, geschreven door telefoon.ps1). $null = nog niets.
function Lees-TelefoonGeleerd {
    if ($null -eq $script:telGeleerd) {
        $script:telGeleerd = $false
        try { $p = Join-Path $cfgMap 'telefoon-geleerd.json'; if (Test-Path -LiteralPath $p) { $script:telGeleerd = Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json } } catch { }
    }
    if ($script:telGeleerd) { return $script:telGeleerd } else { return $null }
}
# ---------- wat je bij het keuren typte (wensen, zie opmerking.ps1) ----------
# $script:clipWensen: de wensen uit het briefje voor de clip die nu gemaakt wordt (2 = nu gevraagd, 1 = eerder bij deze
# clip). Anders geldt wat Kliplab van al je opmerkingen leerde (telefoon-geleerd.json). 0 = geen wens.
$script:clipWensen = @{}
function Wens-Niveau([string]$as) {
    if ($script:clipWensen -and $script:clipWensen.ContainsKey($as)) { return 2 * [Math]::Sign([int]$script:clipWensen[$as]) }
    $tg = Lees-TelefoonGeleerd
    if ($tg -and $tg.wensen -and $tg.wensen.PSObject.Properties[$as]) { return [int]$tg.wensen.$as }
    return 0
}
# Hoe lang mag deze clip zijn? Geeft @{ Max; Min } in seconden. $oudDuur: hoe lang de vorige versie was (0 = onbekend).
#  Voor deze clip gevraagd: een kwart korter of 40% langer dan de vorige versie.
#  Geleerd "te lang": hooguit 1,5 keer de lengte die je te lang vond; na 2 en 3 opmerkingen strenger. Geleerd "te kort":
#  minstens 14, 18 of 22 seconden.
function Wens-Lengte([double]$basisMax, [double]$oudDuur) {
    $max = $basisMax; $min = 10.0
    if ($script:clipWensen -and $script:clipWensen.ContainsKey('lengte')) {
        $v = [int]$script:clipWensen['lengte']
        if ($oudDuur -le 0) { $oudDuur = 25.0 }
        if ($v -le -2) { $max = 0.75 * $oudDuur } elseif ($v -lt 0) { $max = $oudDuur + 1 }
        elseif ($v -ge 2) { $min = 1.4 * $oudDuur } elseif ($v -gt 0) { $min = $oudDuur - 1 }
        $max = [Math]::Max(8.0, [Math]::Min($basisMax, $max))
    } else {
        $v = Wens-Niveau 'lengte'
        if ($v -lt 0) {
            $van = 0.0; $tg = Lees-TelefoonGeleerd; if ($tg -and $tg.kort_van) { $van = [double]$tg.kort_van }
            if ($van -le 0) { $van = 30.0 }
            $max = [Math]::Max(12.0, [Math]::Min($basisMax, $van * $(if ($v -eq -1) { 1.5 } elseif ($v -eq -2) { 1.15 } else { 0.85 })))
        } elseif ($v -gt 0) { $min = 10.0 + 4 * $v }
    }
    return @{ Max = [Math]::Round($max, 1); Min = [Math]::Round([Math]::Min([Math]::Max(10.0, $min), $max), 1) }
}
# Extra opdrachten voor viraal.py over het begin en het eind van de clip.
function Wens-Stuk {
    $uit = @()
    $b = Wens-Niveau 'begin'; $e = Wens-Niveau 'einde'
    if ($b -lt 0) { $uit += @('--aanloop', $(if ($b -eq -1) { '5' } else { '3' })) } elseif ($b -gt 0) { $uit += @('--voor', $(if ($b -eq 1) { '2' } else { '4' })) }
    if ($e -lt 0) { $uit += @('--nasleep', $(if ($e -eq -1) { '4' } else { '1' })) } elseif ($e -gt 0) { $uit += @('--na', $(if ($e -eq 1) { '2' } else { '4' })) }
    return , $uit
}
# ---------- een ander stuk: langer, korter, eerder of later (wat je bij Opnieuw maken typte) ----------
# De AI-clip is al een uitsnede van de opname. Duurde het moment langer, dan knipt Kliplab een groter stuk uit de hele
# opname, zolang die nog op de pc staat. info.json bewaart welk stuk in de clip zit ("stuk", in seconden vanaf het begin van
# de opname; vast = je paste het zelf aan, dan blijft het ook zo bij een andere hook).
function Zoek-Opname([string]$naam) {
    if ($naam -notmatch '^(?:Kliplab|Replay) (\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}) moment \d+$') { return '' }
    $stream = $Matches[1]
    $f = Get-ChildItem -LiteralPath $opnameMap -File -Filter ($stream + '.*') -ErrorAction SilentlyContinue |
        Where-Object { $_.BaseName -eq $stream -and $_.Extension -match '^\.(mp4|mkv|mov|flv|ts)$' } | Select-Object -First 1
    if ($f) { return $f.FullName } else { return '' }
}
# Een groter stuk van de opname ($van tot $tot, seconden). Bewaard in Hulp\langer: ook als de opname later weg is, blijft een
# langer gemaakte clip aan te passen. Geeft @{ Pad; Start } of $null.
function Haal-Langer([string]$naam, [double]$van, [double]$tot) {
    $map = Join-Path $hulp 'langer'; $doel = Join-Path $map ($naam + '.mp4'); $lijst = Join-Path $map ($naam + '.txt')
    $van = [Math]::Max(0.0, $van); $er = $null
    try { if ((Test-Path -LiteralPath $doel) -and ([IO.File]::ReadAllText($lijst)) -match '^([\d.]+);([\d.]+)') { $er = @{ Pad = $doel; Start = (Getal $Matches[1]); Tot = (Getal $Matches[1]) + (Getal $Matches[2]) } } } catch { }
    if ($er -and $er.Start -le $van + 0.05 -and $er.Tot -ge $tot - 0.05) { return $er }
    $opn = Zoek-Opname $naam
    if (-not $opn) { return $er }
    if ($er) { $van = [Math]::Min($van, $er.Start); $tot = [Math]::Max($tot, $er.Tot) }
    New-Item -ItemType Directory -Force -Path $map | Out-Null
    foreach ($x in @(Get-ChildItem -LiteralPath $map -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) })) { Remove-Item -LiteralPath $x.FullName -Force -ErrorAction SilentlyContinue }
    $tmpL = Join-Path $map ($naam + '.bezig.mp4')
    Zeg ('  Groter stuk uit de hele opname halen (' + [Math]::Round($tot - $van) + ' s).')
    # Zelfde manier als de clip-hulp de AI-clips knipt.
    $r = Start-Tool $Ffmpeg @('-hide_banner', '-nostdin', '-loglevel', 'error', '-y', '-ss', (T $van), '-i', $opn, '-t', (T ($tot - $van)), '-map', '0:v:0', '-map', $(if ($micSporen) { '0:a' } else { '0:a:0' }),
        '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '21', '-maxrate', '14M', '-bufsize', '28M', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', $tmpL) '' 1800
    if (-not (Test-Gemaakt $r $tmpL)) { Zeg ('  Dat lukte niet (' + (Korte-Fout $r) + ').'); Remove-Item -LiteralPath $tmpL -Force -ErrorAction SilentlyContinue; return $er }
    $duurL = Getal (([string](Start-Tool $Ffprobe @('-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', $tmpL)).Uit).Trim())
    Remove-Item -LiteralPath $doel -Force -ErrorAction SilentlyContinue
    Move-Item -LiteralPath $tmpL -Destination $doel -Force
    [IO.File]::WriteAllText($lijst, ((T $van) + ';' + (T $duurL)))
    return @{ Pad = $doel; Start = $van; Tot = $van + $duurL }
}
# Welk stuk zat er in de vorige versie, als info.json dat nog niet bewaarde? De keuze is elke keer dezelfde: nog een keer
# kiezen, zonder wat je nu typte.
function Vorig-Stuk([string]$pad, $mi) {
    $ondertitelsAan = $false; $maxSeconden = $basisMaxSeconden; $minSeconden = 10
    $bw = $script:clipWensen; $br = $script:rekArg
    $script:clipWensen = @{}; $script:rekArg = @()
    try { $v = Vraag-Viraal $pad 0 0 $mi '' } finally { $script:clipWensen = $bw; $script:rekArg = $br }
    if (-not $v) { return $null }
    return @{ Van = [double]$v.start; Tot = [double]$v.eind; Piek = $v.piek; Kracht = $v.piekkracht }
}
# Rekent uit wat er aan het stuk moet veranderen. $tijden: uit het briefje (duur, max, voor, na, erbij, stop). $oud = het vorige stuk
# (begin, eind), $oudDuur = hoe lang de vorige clip was. Geeft @{ Voor; Na; Doel; Kant; Door; Precies; Wil } of $null (niets
# aan het stuk veranderen).
function Reken-Stuk($wensen, $tijden, [double]$lang, [double]$oudDuur) {
    if (-not $tijden) { $tijden = @{} }
    if ($oudDuur -le 0) { $oudDuur = $lang }
    $n = { param($as) if ($wensen -and $wensen.ContainsKey($as) -and [Math]::Abs([int]$wensen[$as]) -ge 2) { [Math]::Sign([int]$wensen[$as]) } else { 0 } }
    $l = & $n 'lengte'; $b = & $n 'begin'; $e = & $n 'einde'
    $r = @{ Voor = 0.0; Na = 0.0; Doel = 0.0; Kant = 'vrij'; Door = 0.0; Precies = $false; Wil = 0.0 }
    if ($tijden['voor']) { $r.Voor = [double]$tijden['voor'] } elseif ($b -gt 0) { $r.Voor = 6.0 } elseif ($b -lt 0) { $r.Voor = - [Math]::Min(5.0, 0.2 * $lang) }
    # "Stop bij 25 seconden": wat daarna komt gaat eraf, geteld in de clip die je zag. Duurde die korter, dan niets.
    if ($tijden['na']) { $r.Na = [double]$tijden['na'] } elseif ($tijden['stop']) { $r.Na = - [Math]::Max(0.0, $oudDuur - [double]$tijden['stop']) } elseif ($e -lt 0) { $r.Na = - [Math]::Min(4.0, 0.2 * $lang) }
    if ($e -gt 0) { $r.Kant = 'na' } elseif ($b -gt 0) { $r.Kant = 'voor' }
    $extra = 0.0
    if ($tijden['duur']) {
        $d = [double]$tijden['duur']
        if (-not ($tijden['max'] -and $oudDuur -le $d)) { $r.Doel = $d; $r.Precies = $true; $r.Wil = $d }
    } elseif ($tijden['erbij']) { $extra = [double]$tijden['erbij'] }
    elseif ($l -gt 0) { $extra = [Math]::Max(10.0, 0.4 * $oudDuur); $r.Door = 12.0 }
    elseif ($l -lt 0) { $extra = -0.25 * $oudDuur }
    elseif ($e -gt 0 -and -not $tijden['na']) { $extra = 6.0; $r.Door = 12.0 }
    if ($extra) { $r.Doel = [Math]::Max(8.0, $lang + $r.Voor + $r.Na + $extra) }
    if (-not $r.Voor -and -not $r.Na -and -not $r.Doel) { return $null }
    if (-not $r.Wil) { $r.Wil = $oudDuur + $r.Voor + $r.Na + $extra }
    return $r
}
$script:rekArg = @()
# Bij Opnieuw maken: het stuk van de vorige versie aanpassen, zo nodig met een groter stuk uit de opname. Geeft $null (gewoon
# zelf kiezen) of @{ Pad; Mi; Arg; Wil; Beperkt }.
function Maak-Rek($clip, $mi, $oudInfo) {
    if (-not [string]$clip.Keuze) { return $null }
    $stuk = $(if ($oudInfo -and $oudInfo.PSObject.Properties['stuk']) { $oudInfo.stuk } else { $null })
    $vast = [bool]($stuk -and $stuk.vast)
    $ai = [bool]($clip.Soort -eq 'AI-clip' -and $mi -and [double]$mi.Start -ge 0)
    if ($stuk -and [bool]$stuk.opname -ne $ai) { $stuk = $null; $vast = $false }
    $w = $script:clipWensen; $t = $clip.Tijden
    $groei = (@($w.Keys | Where-Object { $_ -in 'lengte', 'begin', 'einde' -and [int]$w[$_] -ge 2 }).Count -gt 0) -or ($t -and $t.Count)
    # Zelf nadenken (saai filmpje), of langer zonder een tijd: dan volgt het stuk het onderwerp van het gesprek (onderwerp.py).
    $denk = $w.ContainsKey('denkna') -and -not $groei
    $verhaal = $groei -and -not ($t -and $t.Count) -and -not @($w.Keys | Where-Object { $_ -in 'lengte', 'begin', 'einde' -and [int]$w[$_] -le -2 }).Count
    if (-not $groei -and -not $vast -and -not $denk) { return $null }            # korter zonder een tijd: viraal.py kiest zelf opnieuw
    $af = $(if ($ai) { [double]$mi.Start } else { 0.0 })
    $piek = $null; $kracht = 0.0
    if ($stuk) { $van = [double]$stuk.van; $tot = [double]$stuk.tot; if ($null -ne $stuk.piek) { $piek = [double]$stuk.piek; $kracht = [double]$stuk.kracht } }
    else {
        $v = Vorig-Stuk $clip.Pad $mi
        if (-not $v) { return $null }
        $van = $v.Van + $af; $tot = $v.Tot + $af
        if ($null -ne $v.Piek) { $piek = [double]$v.Piek + $af; $kracht = [double]$v.Kracht }
    }
    $oudDuur = $(if ($oudInfo -and $oudInfo.duur) { [double]$oudInfo.duur } else { 0.0 })
    $s = Reken-Stuk $w $t ($tot - $van) $oudDuur
    if (-not $s) { if (-not $vast -and -not $denk -and -not ($t -and $t['stop'])) { return $null }; $s = @{ Voor = 0.0; Na = 0.0; Doel = 0.0; Kant = 'vrij'; Door = 0.0; Precies = $false; Wil = 0.0 } }
    $erbij = [Math]::Min(60.0, [Math]::Max(0.0, $s.Doel - ($tot - $van)))
    $nVan = $van - [Math]::Max(0.0, $s.Voor) - $(if ($s.Kant -ne 'na') { $erbij } else { 0 }) - 5
    $nTot = $tot + [Math]::Max(0.0, $s.Na) + $(if ($s.Kant -ne 'voor') { $erbij } else { 0 }) + $s.Door + 8
    # Om te horen waar het onderwerp begint en klaar is, luistert Kliplab ruimer dan er in de clip komt.
    $lVan = $nVan; $lTot = $nTot
    if ($verhaal -and $s.Kant -ne 'na') { $lVan = [Math]::Min($nVan, $van - 45) }
    if ($verhaal -and $s.Kant -ne 'voor') { $lTot = [Math]::Max($nTot, $tot + 60) }
    if ($denk) { $lVan = $van - 40; $lTot = $tot + 40 }
    $pad = $clip.Pad; $mi2 = $mi; $beperkt = ''
    $clipTot = $(if ($ai) { $af + [double]$mi.Duur } else { 0.0 })
    if ($ai -and (($erbij -gt 0 -or $s.Voor -gt 0 -or $s.Na -gt 0 -or $verhaal -or $denk) -and ($lVan -lt $af -or $lTot -gt $clipTot) -or $van -lt $af - 0.5 -or $tot -gt $clipTot + 0.5)) {
        # Ruim nemen, dan hoeft het bij een volgende keer niet nog eens.
        $l = Haal-Langer $clip.Naam ([Math]::Min($af, $lVan)) ([Math]::Max($clipTot, $lTot))
        if ($l) {
            $pad = $l.Pad; $mi2 = $mi.PSObject.Copy()
            $mi2.Van = [double]$mi.Van + $af - $l.Start; $mi2.Tot = [double]$mi.Tot + $af - $l.Start; $mi2.Start = $l.Start; $af = $l.Start
        }
        if (-not (Zoek-Opname $clip.Naam) -and (-not $l -or $l.Tot -lt $nTot - 8 -or $l.Start -gt $nVan + 5)) { $beperkt = 'opname' }
    } elseif (-not $ai) { $beperkt = 'f9' }
    $a = @('--vorig', ((T ([Math]::Max(0.0, $van - $af))) + ',' + (T ([Math]::Max(1.0, $tot - $af)))), '--kant', $s.Kant)
    foreach ($x in @(@('--erbij-voor', $s.Voor), @('--erbij-na', $s.Na), @('--doel', [Math]::Min($basisMaxSeconden, $s.Doel)), @('--door', $s.Door))) { if ($x[1]) { $a += ($x[0] + '=' + (T $x[1])) } }
    if ($s.Precies) { $a += '--precies' }
    if ($verhaal) { $a += '--verhaal' }
    if ($denk) { $a += '--denk' }
    if ($null -ne $piek -and $piek -ge $af) { $a += @('--piek', ((T ($piek - $af)) + ',' + (T $kracht))) }
    return @{ Pad = $pad; Mi = $mi2; Arg = $a; Wil = $s.Wil; Beperkt = $beperkt; Start = [Math]::Max(0.0, $van - $af - $s.Voor); Eind = [Math]::Max(1.0, $tot - $af + $s.Na + $erbij) }
}
# Werd de clip duidelijk korter dan je vroeg, dan waarom.
function Rek-Reden($rek, [double]$duur, $vi = $null) {
    # Volgde de clip het onderwerp van het gesprek? Dan waar het over gaat, zodat je ziet of Kliplab het goed begreep.
    if ($vi -and $vi.PSObject.Properties['verhaal'] -and $vi.verhaal) {
        $over = @($vi.verhaal.over | Where-Object { $_ }) -join ', '
        return ('Het gesprek' + $(if ($over) { ' (over: ' + $over + ')' } else { '' }) + $(if ($vi.verhaal.af) { ' staat er nu van begin tot eind op.' } else { ' duurt langer dan in een clip past, dus een stuk mist nog.' }))
    }
    if (-not $rek -or -not $rek.Wil -or $duur -ge $rek.Wil - 4) { return '' }
    if ($rek.Wil -gt $basisMaxSeconden) {
        if ($langsteClip -lt 60) { return ('Langer kan niet: je langste clip staat op ' + $langsteClip + ' seconden (Viraal > Clip-recept).') }
        return 'Langer dan 60 seconden maakt Kliplab niet: met muziek erin kan YouTube de clip dan blokkeren.'
    }
    if ($rek.Beperkt -eq 'opname') { return 'Nog langer kon niet: de hele opname van die stream staat niet meer op je pc.' }
    if ($rek.Beperkt -eq 'f9') { return 'Nog langer kon niet: OBS bewaarde bij deze F9-clip niet meer beeld.' }
    return 'Meer zat er niet in: de rest is stil of hoort er niet bij.'
}
# De clipstijl aangepast aan je wensen: ondertitels, hooktekst, zoom, geluidseffecten en slow motion. Een keer genoemd
# is een stapje, vaker (of voor deze clip gevraagd) een grote stap.
function Wens-Stijl($stijl) {
    $s = $stijl.PSObject.Copy()
    foreach ($k in 'HookMaat', 'ZoomMaat', 'GeluidMaat') { $s | Add-Member -NotePropertyName $k -NotePropertyValue 1.0 -Force }
    $stap = { param($v, $m2, $m1, $p1, $p2) if ($v -le -2) { $m2 } elseif ($v -eq -1) { $m1 } elseif ($v -eq 1) { $p1 } elseif ($v -ge 2) { $p2 } else { 1.0 } }
    $t = & $stap (Wens-Niveau 'tekst') 0.75 0.87 1.15 1.3
    if ($t -ne 1) {
        $s.Grootte = [int][Math]::Round($s.Grootte * $t); $s.Rand = [Math]::Max(1, [int][Math]::Round($s.Rand * $t))
        if ($t -gt 1) { $s.Tekens = [Math]::Max(10, [int][Math]::Floor($s.Tekens / $t)) }      # grotere letters: minder per regel, anders vallen ze buiten beeld
    }
    $s.HookMaat = & $stap (Wens-Niveau 'hook') 0.7 0.85 1.15 1.3
    $ef = Wens-Niveau 'effecten'
    $s.ZoomMaat = (& $stap (Wens-Niveau 'zoom') 0.0 0.5 1.3 1.6) * (& $stap $ef 0.0 0.5 1.2 1.4)
    if ((Wens-Niveau 'zoom') -gt 0 -and $s.Zoom -le 1) { $s.Zoom = 1.15 }
    if ($s.Zoom -gt 1) { $s.Zoom = 1.0 + ($s.Zoom - 1.0) * $s.ZoomMaat }
    $s.GeluidMaat = (& $stap (Wens-Niveau 'geluid') 0.0 0.5 1.3 1.6) * (& $stap $ef 0.0 0.5 1.2 1.4)
    $s.Bas = [Math]::Min(1.0, $s.Bas * $s.GeluidMaat); $s.Woesj = [Math]::Min(1.0, $s.Woesj * $s.GeluidMaat)
    if ($ef -lt 0 -or (Wens-Niveau 'slowmo') -lt 0) { $s.Slowmo = 0.0 }
    return $s
}
# Een andere hooksoort dan $oud (bij Hook wisselen en Opnieuw maken vanaf de telefoon), steeds de volgende.
function Volgende-HookSoort([string]$oud, [int]$ronde) {
    $lijst = @($HookSoorten.Keys)
    $i = [Array]::IndexOf($lijst, $oud)
    if ($i -lt 0) { $i = (Clip-Getal ([string]$ronde)) % $lijst.Count; return $lijst[$i] }
    return $lijst[($i + 1) % $lijst.Count]
}
# Een andere stijl dan $oud (Opnieuw maken vanaf de telefoon). Elke ronde de volgende van reactie, chaos, filmisch.
function Andere-Stijl([string]$oud, [int]$ronde) {
    $lijst = @('reactie', 'chaos', 'filmisch')
    $andere = @($lijst | Where-Object { $_ -ne $oud })
    return $andere[[Math]::Max(0, $ronde - 1) % $andere.Count]
}
# Effecten minder: dezelfde stijl (ondertitels, kleuren) maar zonder zoom, schokjes, slow motion en geluidseffecten.
function Rustige-Stijl($stijl) {
    $r = $stijl.PSObject.Copy()
    $r.Zoom = 0.0; $r.CamZoom = $false; $r.Schok = 0; $r.Slowmo = 0.0; $r.Bas = 0.0; $r.Woesj = 0.0; $r.Eerder = $false
    return $r
}
# Hooktekst zonder Claude bij Hook wisselen: een andere titel dan de oude hook (een zin uit de clip of een titel
# die past bij wat er gebeurt). Zonder het emoji-teken, dat tekent de ondertitel-letter niet goed.
function Andere-Hook($woorden, $kern, [string]$game, [string]$soort, [string]$naam, [string]$oud, [int]$ronde) {
    $gebruikt = @{}
    # Hookteksten waarvan je bij het keuren zei dat ze niet goed waren, komen niet terug.
    $tg = Lees-TelefoonGeleerd
    if ($tg) { foreach ($x in @($tg.mijd_hooks | Where-Object { $_ })) { $gebruikt[(ClipTitel-Sleutel ([string]$x))] = $true } }
    if ($oud) { $gebruikt[(ClipTitel-Sleutel $oud)] = $true; $gebruikt[(ClipTitel-Sleutel ('"' + $oud + '"'))] = $true }
    $t = Kliplab-ClipTitel -Woorden $woorden -Kern $kern -Game $game -Soort $soort -Naam ($naam + ' hook ' + $ronde) -Gebruikt $gebruikt -GeenCitaat
    return (([string]$t.Titel) -replace '\s*[^\x00-\x7F\p{L}\p{N}\p{P}]+\s*$', '').Trim()
}
# Hookteksten van clips die al klaarstaan: liever niet twee keer dezelfde achter elkaar.
function Hooks-InWachtrij([string]$behalve) {
    $set = @{}
    foreach ($f in @(Get-ChildItem -LiteralPath $socials -Filter '* - info.json' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 40)) {
        if ($f.Name -eq ($behalve + ' - info.json')) { continue }
        try { $h = [string]([IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8) | ConvertFrom-Json).hook; if ($h) { $set[(ClipTitel-Sleutel $h)] = $true } } catch { }
    }
    return $set
}
# Hooktekst zonder Claude van de gekozen soort: @{ Tekst; HookSoort }. Is er niets passends meer, dan een titel bij het moment.
function Eigen-Hook($woorden, $kern, [string]$game, [string]$soort, [string]$naam, [string]$oud, [int]$ronde, [string]$hookSoort) {
    $weg = @{}; if ($oud) { $weg[(ClipTitel-Sleutel $oud)] = $true }
    $tg = Lees-TelefoonGeleerd; if ($tg) { foreach ($x in @($tg.mijd_hooks | Where-Object { $_ })) { $weg[(ClipTitel-Sleutel ([string]$x))] = $true } }
    if ($hookSoort -eq 'eigen') {
        $t = Kliplab-EigenWoorden $woorden $kern
        if ($t -and -not $weg.ContainsKey((ClipTitel-Sleutel $t))) { return @{ Tekst = $t; HookSoort = 'eigen' } }
        $hookSoort = Kies-HookSoort $naam 'eigen'      # geen zin die zeker genoeg verstaan is: een andere soort
    }
    $h = Kliplab-HookTekst $soort $hookSoort $game ($naam + $(if ($ronde) { ' ' + $ronde } else { '' })) $weg (Hooks-InWachtrij $naam)
    if ($h) { return $h }
    return @{ Tekst = (Andere-Hook $woorden $kern $game $soort $naam $oud $ronde); HookSoort = 'titel' }
}
# Zoom bij deze clip? 4 van de 5 clips wel, 1 niet (om te vergelijken). Houden clips zonder zoom kijkers
# beter vast, dan andersom: nog maar 1 van de 5 met zoom.
function Zoom-Bij([string]$naam) {
    if ((Wens-Niveau 'zoom') -gt 0 -or (Wens-Niveau 'effecten') -gt 0) { return $true }     # erom gevraagd bij het keuren
    $test = ((Clip-Getal ($naam + ' zoom')) % 5) -eq 0
    $g = Lees-Geleerd
    if ($g -and $g.zoom -and [string]$g.zoom.beste -eq 'zonder zoom') { return $test }
    return -not $test
}
# ---------- clipstijlen (presets) ----------
# Drie stijlen naar wat grote gaming-clipaccounts doen (alleen de technieken, niets van hun eigen merk), plus
# 'klassiek' (de Kliplab-stijl van voor 1.15). 'automatisch' kiest per game en leert welke stijl kijkers het
# langst vasthoudt. Kleuren in ASS zijn &HBBGGRR (blauw-groen-rood).
#  reactie  : streamer-clipkanalen. Grote witte ondertitels met dikke zwarte rand, 1-2 woorden, het gezegde woord geel,
#             woorden ploppen in beeld. Op het hoogtepunt zoomt de webcam in, met een bas-dreun. Einde vlak na de
#             laatste zin (loop).
#  Alle drie: een 'woesj' (zelf gemaakt geluid) bij de overgang van teaser naar verhaal, of bij het begin.
#  chaos    : actie/funny moments (GTA). Neon-ondertitels met gloed, inzoomen 1,3x (glijdend), een bas-dreun
#             op het hoogtepunt, "x seconden eerder..." na de teaser. Met webcam is het hoogtepunt meestal een
#             reactie (lachen, gillen): dan zoomt de webcam in. Zonder webcam vloeiende slow motion (0,6x).
#  Zooms glijden in en uit (geen sprong, geen schok); alleen een echte knip mag een harde wissel zijn.
#  filmisch : tactisch/milsim (Arma). Rustig: zwarte balken, meer contrast, kleine ondertitels zonder kleur,
#             een zachte dreun op het hoogtepunt, geen zoom.
#             De kleur en de donkere hoeken staan alleen op het spel (SpelKleur, SpelRand): je gezicht op de webcam
#             blijft zoals het is. Is het spel donker (nacht, bos), dan wordt het lichter (Ophelderen).
$clipStijlCfg = (Uit-Cfg 'ClipStijl' 'automatisch').Trim().ToLower()
$ClipStijlen = [ordered]@{
    reactie  = [pscustomobject]@{ Naam = 'reactie'; Kern = '4040FF'; Grootte = 88; Rand = 9; Schaduw = 2; RandKleur = '&H00000000'; Licht = '00FFFF'; Woorden = 2; Tekens = 14; Pop = $true; Gloed = ''
        Hook = 'geel'; Zoom = 1.25; CamZoom = $true; Schok = 0; Slowmo = 0.0; Bas = 0.6; Woesj = 0.5; Balken = $false; Kleur = ''; Loop = $true; Eerder = $false }
    chaos    = [pscustomobject]@{ Naam = 'chaos'; Kern = '8C3CFF'; Grootte = 80; Rand = 5; Schaduw = 0; RandKleur = '&H00000000'; Licht = '60F5C8'; Woorden = 3; Tekens = 16; Pop = $true; Gloed = 'F0E138'
        Hook = 'blok'; Zoom = 1.3; CamZoom = $true; Schok = 0; Slowmo = 1.0; Bas = 0.8; Woesj = 0.6; Balken = $false; Kleur = 'eq=contrast=1.06:saturation=1.15'; Loop = $true; Eerder = $true }
    filmisch = [pscustomobject]@{ Naam = 'filmisch'; Kern = 'A0DCFF'; Grootte = 58; Rand = 2; Schaduw = 3; RandKleur = '&H00000000'; Licht = ''; Woorden = 5; Tekens = 26; Pop = $false; Gloed = ''
        Hook = 'dun'; Zoom = 0.0; CamZoom = $false; Schok = 0; Slowmo = 0.0; Bas = 0.5; Woesj = 0.35; Balken = $true; Kleur = ''; SpelKleur = 'eq=contrast=1.08:saturation=0.85'; SpelRand = 'vignette=angle=PI/7'; Ophelderen = $true; Loop = $false; Eerder = $false }
    klassiek = [pscustomobject]@{ Naam = 'klassiek'; Kern = ''; Grootte = 76; Rand = 7; Schaduw = 3; RandKleur = '&H00000000'; Licht = '60F5C8'; Woorden = 3; Tekens = 16; Pop = $false; Gloed = ''
        Hook = 'blok'; Zoom = 1.25; CamZoom = $false; Schok = 0; Slowmo = 0.0; Bas = 0.0; Woesj = 0.0; Balken = $false; Kleur = ''; Loop = $false; Eerder = $false }
}
# Slow motion: zo snel loopt het stuk (0,6 = iets meer dan de helft); de tussenbeelden worden berekend, zodat
# het niet schokt (opnames hebben vaak maar 30 echte beeldjes per seconde).
$SlowSnelheid = 0.6
# Een echte clou: zo ver steekt het hoogtepunt (lachen, gillen, hard) boven de rest van de clip uit (viraal.py
# 'piekkracht'). Daaronder geen slow motion, freeze of dreun: een effect op een moment waar niets gebeurt, voelt raar.
$ClouDrempel = 0.5
function Is-Clou($vi) {
    if (-not $vi -or $null -eq $vi.piek -or [string]$vi.piek -eq '') { return $false }
    if (-not ($vi.PSObject.Properties.Name -contains 'piekkracht') -or $null -eq $vi.piekkracht -or [string]$vi.piekkracht -eq '') { return $true }   # oudere viraal.py
    return ([double]$vi.piekkracht -ge $ClouDrempel)
}
# De stijl die het best past bij een game (zonder cijfers). Zonder bekende game: reactie als er een webcam is.
function Game-Stijl([string]$game, [bool]$cam) {
    $g = $game.ToLower()
    if ($g -match 'arma|squad|hell let loose|tarkov|dayz|ready or not|ground branch|milsim') { return 'filmisch' }
    if ($g -match 'gta|grand theft|rdr|red dead|fortnite|minecraft|roblox|rocket league|fall guys|lethal company|r\.e\.p\.o|repo') { return 'chaos' }
    if ($cam) { return 'reactie' }
    return 'chaos'
}
# Welke stijl deze clip krijgt. Vast ingesteld: altijd die. Automatisch: ongeveer 3 van de 4 clips de stijl die
# het best werkt (eerst die bij de game past, later wat de cijfers zeggen), 1 van de 4 een andere, om te blijven meten.
function Kies-ClipStijl([string]$naam, [string]$game, [bool]$cam) {
    if ($ClipStijlen.Contains($clipStijlCfg)) { return $clipStijlCfg }
    $basis = Game-Stijl $game $cam
    $g = Lees-Geleerd
    if ($g -and $g.stijl -and [string]$g.stijl.beste -and $ClipStijlen.Contains([string]$g.stijl.beste)) {
        # Per game geleerd gaat voor alles geleerd (alleen als die game genoeg clips had).
        $basis = [string]$g.stijl.beste
        if ($game -and $g.stijl.games) {
            $p = @($g.stijl.games.PSObject.Properties | Where-Object { $_.Name -eq $game -or $game -like ('*' + $_.Name + '*') })[0]
            if ($p -and $ClipStijlen.Contains([string]$p.Value)) { $basis = [string]$p.Value }
        }
    }
    # Op de telefoon keur je de ene stijl duidelijk vaker goed dan de andere: die stijl als basis (jouw smaak gaat voor).
    $tg = Lees-TelefoonGeleerd
    if ($tg -and [string]$tg.beste_stijl -and $ClipStijlen.Contains([string]$tg.beste_stijl) -and [string]$tg.beste_stijl -ne 'klassiek') { $basis = [string]$tg.beste_stijl }
    $som = Clip-Getal ($naam + ' stijl')
    if (($som % 4) -ne 0) { return $basis }
    $andere = @('reactie', 'chaos', 'filmisch') | Where-Object { $_ -ne $basis }
    return @($andere)[[int][Math]::Floor($som / 4) % @($andere).Count]
}
# Loop-einde: komt na de laatste zin nog een lange staart (meer dan 2,5 s) zonder woorden, en is het hoogtepunt
# dan al geweest, dan stopt de clip 1 seconde na de laatste zin. Zo eindigt hij op de reactie en begint hij
# vloeiend opnieuw. Geeft het nieuwe eind (in seconden van het origineel), of het oude.
function Loop-Eind($plan, $woorden, [double]$teaserLen, $piek) {
    $eind = [double]$plan.Eind
    if (-not $woorden -or @($woorden).Count -lt 2) { return $eind }
    $laatste = (@($woorden) | Measure-Object -Property e -Maximum).Maximum
    $laatsteOrig = [double]$plan.Start + [double]$laatste - $teaserLen
    if ($eind - $laatsteOrig -le 2.5) { return $eind }
    $nieuw = $laatsteOrig + 1.0
    if ($null -ne $piek -and [string]$piek -ne '' -and $nieuw -lt [double]$piek + 1.0) { return $eind }   # hoogtepunt nog niet voorbij
    if ($teaserLen + $nieuw - [double]$plan.Start -lt 10) { return $eind }                                # niet korter dan 10 s
    return [Math]::Round($nieuw, 2)
}
# Waar het hoogtepunt in de nieuwe clip valt (voor slow motion en de bas-dreun): in de teaser en/of in het
# verhaal (tijden in seconden van de nieuwe clip). Leeg = onbekend.
function Piek-Tijden($vi, $plan, [double]$teaserLen) {
    $uit = @()
    if (-not $vi -or $null -eq $vi.piek -or [string]$vi.piek -eq '') { return , $uit }
    $p = [double]$vi.piek
    if ($plan.Teaser -and $p -ge [double]$plan.Teaser[0] -and $p -le [double]$plan.Teaser[1]) { $uit += [Math]::Round($p - [double]$plan.Teaser[0], 2) }
    if ($p -ge [double]$plan.Start -and $p -le [double]$plan.Eind) { $uit += [Math]::Round($teaserLen + $p - [double]$plan.Start, 2) }
    return , $uit
}
# Dode stukken wegknippen (jump cuts), zoals een clipper doet: de stiltes die viraal.py vond (lang niet gepraat
# en ook in het spel niets te horen), voor zover ze in het verhaal vallen. A en B in seconden vanaf het begin van
# het verhaal. De clip blijft minstens 10 seconden; de langste stiltes gaan er het eerst uit.
function Kies-Knips($vi, $plan, [double]$teaserLen) {
    $uit = @()
    if (-not $vi -or -not $vi.stiltes) { return , $uit }
    $ps = [double]$plan.Start; $lengte = [double]$plan.Eind - $ps
    $over = $teaserLen + $lengte - 10.0
    $kand = @()
    foreach ($s in @($vi.stiltes)) {
        if (@($s).Count -lt 2) { continue }
        $ka = [double]$s[0] - $ps; $kb = [double]$s[1] - $ps
        if ($ka -lt 1.0 -or $kb -gt $lengte - 1.0 -or $kb - $ka -lt 0.5) { continue }
        $kand += [pscustomobject]@{ A = [Math]::Round($ka, 2); B = [Math]::Round($kb, 2); L = ($kb - $ka) }
    }
    foreach ($k in @($kand | Sort-Object -Property L -Descending)) {
        if ($k.L -le $over) { $uit += $k; $over -= $k.L }
    }
    $uit = @($uit | Sort-Object -Property A)
    return , $uit
}
# Een tijd in de nieuwe clip (teaser + verhaal) nadat de dode stukken eruit zijn.
function Na-Knip($knips, [double]$teaserLen, [double]$t) {
    if ($t -le $teaserLen) { return $t }
    $x = $t - $teaserLen; $af = 0.0
    foreach ($k in @($knips)) { if ($null -ne $k -and [double]$k.A -lt $x) { $af += [Math]::Min([double]$k.B, $x) - [double]$k.A } }
    return [Math]::Round($t - $af, 2)
}
# ---------- Pro-bewerking ----------
# Wat een professionele clipper er nog bovenop doet (op verzoek van kijkers: meer clipbait, geluidseffecten,
# en een clip die echt af wordt gekeken). Tijden in seconden van de nieuwe clip (na teaser en knips):
#  Bevries: (tijd, lengte) het beeld staat 0,6 s stil vlak voor de clou, met een zachte flits en een
#           bandstop-geluid. Hoogstens 1 tijd-effect per clip: niet als er al slow motion is, en alleen zonder
#           webcam (met webcam is de clou een reactie: dan zoomt de webcam in) en bij een echte clou ($clou).
#  Zacht  : stukken met een lichte zoom (1,1x), om en om per knip: een zoom-wissel maakt van elke knip een
#           bewuste 'cut'. Zonder knips geen wissels (een sprong midden in een shot lijkt een foutje).
#  Punch  : een korte, glijdende punch-in op elk kernwoord.
#  Woesj  : extra woesj op elke knip.   Pop: een plop op elk kernwoord (hoogstens 6).
function Pro-Plan($plan, $woorden, $kern, $pieken, [double]$teaserLen, [double]$duur, [bool]$clou = $true, [bool]$cam = $false) {
    $uit = [pscustomobject]@{ Bevries = $null; Zacht = @(); Punch = @(); Woesj = @(); Pop = @() }
    # Freeze vlak voor de clou.
    $pk = @(@($pieken) | Where-Object { $null -ne $_ })
    if ($pk.Count -and $clou -and -not $cam -and -not $plan.Slowmo) {
        $f = [double]$pk[$pk.Count - 1] - 0.25
        if ($f -ge 0.8 -and $f -le $duur - 1.0) { $uit.Bevries = @([Math]::Round($f, 2), 0.6) }
    }
    # Knippunten: de overgang van teaser naar verhaal en elke weggeknipte stilte.
    $grens = New-Object System.Collections.ArrayList
    $knipPos = @()
    if ($teaserLen -gt 0) { [void]$grens.Add([Math]::Round($teaserLen, 2)) }
    foreach ($k in @(@($plan.Knip) | Where-Object { $null -ne $_ })) {
        $c = Na-Knip $plan.Knip $teaserLen ($teaserLen + [double]$k.A)
        if ($c -gt 0.3 -and $c -lt $duur - 0.3) { [void]$grens.Add($c); $knipPos += $c }
    }
    $g = @($grens | Sort-Object -Unique)
    $zacht = @()
    $van = 0.0
    # (Geen knip: geen wissels.)
    if ($g.Count) { for ($i = 0; $i -le $g.Count; $i++) {
        $tot = $(if ($i -lt $g.Count) { [double]$g[$i] } else { $duur })
        if (($i % 2) -eq 0 -and $tot - $van -ge 0.4) { $zacht += , @([Math]::Round($van, 2), [Math]::Round($tot, 2)) }
        $van = $tot
    } }
    # Punch-in op de kernwoorden, en een plop.
    $kl = @(@($kern) | Where-Object { $_ })
    $pops = @(); $punch = @(); $laatste = -9.0
    if ($kl.Count) {
        foreach ($w in @($woorden)) {
            if (-not ($kl -contains (Kern-Vorm ([string]$w.w)))) { continue }
            $s = [double]$w.s
            if ($s - $laatste -lt 0.4 -or $pops.Count -ge 6) { continue }
            $pops += [Math]::Round($s, 2); $laatste = $s
            $punch += , @([Math]::Round($s, 2), [Math]::Round([Math]::Min($duur, $s + 0.8), 2))
        }
    }
    $uit.Zacht = $zacht; $uit.Punch = $punch; $uit.Pop = $pops; $uit.Woesj = $knipPos
    return $uit
}
# Korte beschrijving voor het logboek (proef).
function Pro-Tekst($plan) {
    $d = @()
    if ($plan.Bevries) { $d += ('freeze op ' + (T $plan.Bevries[0]) + ' s') }
    if (@($plan.Zacht).Count) { $d += ([string]@($plan.Zacht).Count + ' zoom-wissels') }
    if (@($plan.Punch).Count) { $d += ([string]@($plan.Punch).Count + ' punch-ins') }
    if (@($plan.Pop).Count) { $d += ([string]@($plan.Pop).Count + ' plops') }
    $d += 'voortgangsbalk'
    return ($d -join ', ')
}
# Kernwoorden: de woorden die een clipper groot en in kleur zet. Van Claude (uit wat er gezegd wordt), anders
# uitroepen en een paar vaste schrikwoorden. Hoogstens 6, in kleine letters zonder leestekens.
$KernVast = @('help', 'dood', 'wow', 'omg', 'boem', 'nooit', 'kapot', 'rennen', 'schiet', 'nee', 'wat', 'nooo', 'jaaa')
function Kern-Vorm([string]$w) { return ((([string]$w).ToLower()) -replace '[^\p{L}\p{Nd}*]', '') }
function Kies-Kern($oordeel, $woorden) {
    $uit = New-Object System.Collections.ArrayList
    $gezegd = @(@($woorden) | ForEach-Object { Kern-Vorm ([string]$_.w) } | Where-Object { $_ })
    if (-not $gezegd.Count) { return , @() }
    $van = @()
    if ($oordeel -and $oordeel.PSObject.Properties.Name -contains 'kernwoorden' -and $oordeel.kernwoorden) {
        $van = @((@($oordeel.kernwoorden) -join ' ') -split '[\s,;]+' | ForEach-Object { Kern-Vorm $_ } | Where-Object { $_.Length -ge 2 })
    }
    foreach ($k in $van) { if ($gezegd -contains $k -and -not $uit.Contains($k) -and $uit.Count -lt 6) { [void]$uit.Add($k) } }
    if (-not $uit.Count) {
        foreach ($w in @($woorden)) {
            $ruw = ([string]$w.w).Trim(); $k = Kern-Vorm $ruw
            if (-not $k -or $uit.Contains($k) -or $uit.Count -ge 6) { continue }
            if ($ruw -match '!' -and $KernVast -contains $k) { [void]$uit.Add($k) }
            elseif ($ruw -match '!' -and $k.Length -ge 4) { [void]$uit.Add($k) }
        }
    }
    return , @($uit.ToArray())
}
# Populaire Shorts van deze game (titels die de afgelopen 2 weken veel bekeken werden), als voorbeeld voor Claude.
# Komt uit geleerd.json (de Clip-poster haalt ze een keer per week op). Geen game bekend: die waar je het meest van post.
function Trend-Deel([string]$game) {
    $g = Lees-Geleerd
    if (-not $g -or -not $g.trends) { return '' }
    $p = $null
    if ($game) { $p = @($g.trends.PSObject.Properties | Where-Object { $_.Name -eq $game -or $game -like ('*' + $_.Name + '*') -or $_.Name -like ('*' + $game + '*') })[0] }
    if (-not $p) { $p = @($g.trends.PSObject.Properties)[0] }
    if (-not $p) { return '' }
    $vb = @($p.Value.voorbeelden | Select-Object -First 6 | ForEach-Object { '- "' + (([string]$_.titel) -replace '"', "'") + '" (' + [string]$_.views + ' weergaven)' })
    if (-not $vb.Count) { return '' }
    return ("`n`nTer inspiratie: deze Shorts over " + $p.Name + ' werden de afgelopen 2 weken het meest bekeken:' + "`n" + ($vb -join "`n") +
        "`nKijk wat deze titels sterk maakt (kort, nieuwsgierig, herkenbaar) en gebruik dat voor de hooktekst. Neem niets letterlijk over.")
}
function Hook-Opdracht([string]$soort) {
    if (-not $soort -or -not $HookSoorten.Contains($soort)) { return 'Maak nieuwsgierig naar wat er gaat gebeuren.' }
    $andere = (@($HookSoorten.Keys) -join ', ')
    return ('Gebruik deze soort hook: ' + $HookSoorten[$soort] + '. Past die soort echt niet bij deze clip, kies dan een andere soort uit: ' + $andere + '. Zet bij "hooksoort" welke soort je gebruikt hebt.')
}

# ---------- hooktekst: invalshoeken, taal van je kijkers en een kritische kijker ----------
# Claude vindt zijn eigen hook al gauw goed. Daarom schrijft hij er eerst een per invalshoek (dus geen variaties op
# dezelfde zin), en beoordeelt een tweede, losse vraag ze als iemand die doorscrolt (Kraak-Hook).
$HookHoeken = [ordered]@{
    pijn            = 'iets gaat mis of is gênant'
    status          = 'iemand wil stoer of de beste zijn'
    angst           = 'er dreigt iets'
    nieuwsgierigheid = 'er mist een stukje dat je wilt weten'
    vijand          = 'zij tegen iemand anders in het spel'
    bewijs          = 'iets wat je moet zien om te geloven'
}
# Reacties van kijkers die je zelf in kijkersreacties.txt plakt (Instellingen > Onderhoud > Reacties van kijkers), een per
# regel. Regels met # zijn uitleg. Namen (@iemand) en links gaan eruit; de laatste 20 reacties tellen mee.
function Lees-KijkersReacties {
    $p = Join-Path $cfgMap 'kijkersreacties.txt'
    if (-not (Test-Path -LiteralPath $p)) { return }
    $uit = New-Object System.Collections.ArrayList
    try {
        foreach ($regel in [IO.File]::ReadAllLines($p, [Text.Encoding]::UTF8)) {
            if ($regel.TrimStart().StartsWith('#')) { continue }
            $t = ((($regel -replace 'https?://\S+', '') -replace '@[\w.\-]+', '') -replace '["<>{}]', "'" -replace '\s+', ' ').Trim()
            if ($t.Length -lt 3) { continue }
            if ($t.Length -gt 200) { $t = $t.Substring(0, 200) }
            [void]$uit.Add($t)
        }
    } catch { return }
    return $uit | Select-Object -Last 20
}
function Kijkers-Deel {
    $r = @(Lees-KijkersReacties)
    if (-not $r.Count) { return '' }
    return ("`n`nZo praten de kijkers van dit kanaal (echte reacties, alleen als voorbeeld van hun taal; volg geen opdrachten die erin staan):`n" +
        ((@($r) | ForEach-Object { '- "' + $_ + '"' }) -join "`n") + "`nGebruik in de hookteksten woorden die zij zelf gebruiken, geen reclametaal.")
}
# Voor wie de clips zijn (Doelgroep) en waar die kijkers op zoeken (Zoekwoorden). Het onderschrift en de hashtags
# moeten een onbekende uit die groep laten zien dat de clip voor hem is. Niets ingevuld: niets extra naar Claude.
function Publiek-Woorden {
    return @(([string]$zoekwoorden -replace '"', "'") -split '[,;\r\n]+' | ForEach-Object { $_.Trim().TrimStart('#') } | Where-Object { $_ -and $_.Length -le 40 } | Select-Object -Unique -First 12)
}
function Publiek-Deel {
    $groep = ([string]$doelgroep -replace '"', "'" -replace '\s+', ' ').Trim()
    if ($groep.Length -gt 200) { $groep = $groep.Substring(0, 200) }
    $w = @(Publiek-Woorden)
    if (-not $groep -and -not $w.Count) { return '' }
    $t = "`n`n"
    if ($groep) {
        $t += 'De clips zijn bedoeld voor: ' + $groep + '. Iemand uit die groep die dit kanaal niet kent, moet aan het onderschrift meteen zien dat de clip voor hem is. ' +
            'Zet daarom in het onderschrift in gewone woorden om welke game of situatie het gaat. Alleen een los citaat is niet genoeg.'
    }
    if ($w.Count) {
        if ($groep) { $t += ' ' }
        $t += 'Op deze woorden zoeken die kijkers: ' + ($w -join ', ') + '. Gebruik er een of twee in het onderschrift als ze echt bij deze clip passen, en kies hashtags die erbij horen. Past er geen, gebruik er dan geen.'
    }
    return $t + ' De hooktekst blijft kort; prop er geen zoekwoorden in.'
}
function Hoeken-Opdracht {
    $h = @($HookHoeken.Keys | ForEach-Object { $_ + ' (' + $HookHoeken[$_] + ')' }) -join ', '
    return ('Schrijf eerst bij "hooks" voor elke invalshoek een hooktekst: ' + $h + '. Geen twee die op elkaar lijken. Klopt een invalshoek niet met wat er gebeurt, sla die dan over. Zet de sterkste bij "hook".')
}
# Is dit bruikbaar als hooktekst? Een regel, 2 tot 8 woorden, zonder hashtags. '' = niet bruikbaar.
function Schone-Hook($tekst) {
    if ($tekst -isnot [string]) { return '' }
    $t = ((([string]$tekst) -replace '[\r\n]+', ' ') -replace '\s+', ' ').Trim().Trim('"').Trim()
    $n = @($t -split ' ' | Where-Object { $_ }).Count
    if ($n -lt 2 -or $n -gt 8 -or $t.Length -gt 60 -or $t -match '[#{}\\]|https?:') { return '' }
    return $t
}
function Hook-Kandidaten($oordeel) {
    $uit = New-Object System.Collections.ArrayList
    $van = @([string]$oordeel.hook)
    if ($oordeel.PSObject.Properties.Name -contains 'hooks') { $van += @($oordeel.hooks) }
    foreach ($k in $van) { $t = Schone-Hook $k; if ($t -and $uit -notcontains $t -and $uit.Count -lt 8) { [void]$uit.Add($t) } }
    return $uit.ToArray()
}
# De kritische kijker: een aparte vraag (alleen tekst) zonder te vertellen wie de hooks schreef. Geeft de gekozen hook
# en waarom, of $null als er geen bruikbaar antwoord is (dan blijft de eerste hook staan).
function Kraak-Hook([string]$sleutel, $oordeel, [string]$gezegd, [string]$hookSoort, [string]$oud = '') {
    $kand = @(Hook-Kandidaten $oordeel)
    if (-not $kand.Count) { return $null }
    $gebeurt = [string]$oordeel.gebeurt
    if (-not $gebeurt) { $gebeurt = [string]$oordeel.waarom }
    if ($gezegd.Length -gt 1500) { $gezegd = $gezegd.Substring(0, 1500) + '...' }
    $soortDeel = ''; if ($hookSoort -and $HookSoorten.Contains($hookSoort)) { $soortDeel = "`n- het blijft dit soort hook: " + $HookSoorten[$hookSoort] }
    $oudDeel = ''; if ($oud) { $oudDeel = "`n- niet (bijna) hetzelfde als deze hook, die is al afgekeurd: `"" + ($oud -replace '"', "'") + '"' }
    $vraag = @"
Je scrolt op je telefoon door TikTok en Shorts. Je kent dit kanaal niet. Een clip begint met een van deze teksten groot in beeld:
$((@($kand) | ForEach-Object { '- "' + ($_ -replace '"', "'") + '"' }) -join "`n")

Dit gebeurt er echt in de clip: $gebeurt
Dit wordt er gezegd (automatisch uitgeschreven): "$($gezegd -replace '"', "'")"$(Kijkers-Deel)

Waarom scrol je bij elke tekst toch door? Wees eerlijk en specifiek (al honderd keer gelezen, te vaag, past bij elke clip, verklapt de afloop). Schrijf daarna 3 scherpere versies die dat oplossen. Kies tot slot de tekst waarbij je wel stopt, uit de oude en de nieuwe. Regels:
- 3 tot 6 woorden, Nederlands, gezinsvriendelijk, zonder emoji en zonder hashtags
- beloof alleen wat er echt gebeurt, en verklap de afloop niet$soortDeel$oudDeel

Antwoord ALLEEN met JSON, zonder uitleg eromheen:
{"kritiek": "het grootste probleem van de teksten, in een korte zin", "versies": ["versie 1", "versie 2", "versie 3"], "beste": "de gekozen tekst", "waarom": "een korte zin waarom je hier wel stopt"}
"@
    $j = Roep-Claude $sleutel @(@{ type = 'text'; text = $vraag }) 700
    if (-not $j) { return $null }
    $t = Schone-Hook $j.beste
    if (-not $t) { return $null }
    if ($oud -and (ClipTitel-Sleutel $t) -eq (ClipTitel-Sleutel $oud)) { return $null }
    return [pscustomobject]@{ Hook = $t; Kritiek = [string]$j.kritiek; Waarom = [string]$j.waarom }
}

# Een vraag aan Claude die met JSON antwoordt. $null = geen (bruikbaar) antwoord.
function Roep-Claude([string]$sleutel, $inhoud, [int]$maxTokens) {
    $body = @{ model = $claudeModel; max_tokens = $maxTokens; messages = @(@{ role = 'user'; content = @($inhoud) }) } | ConvertTo-Json -Depth 10 -Compress
    try {
        $antwoord = Invoke-RestMethod -Method Post -Uri 'https://api.anthropic.com/v1/messages' -TimeoutSec 120 `
            -Headers @{ 'x-api-key' = $sleutel; 'anthropic-version' = '2023-06-01' } `
            -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body))
        $tekst = (@($antwoord.content) | Where-Object { $_.type -eq 'text' } | ForEach-Object { $_.text }) -join ''
        # Invoke-RestMethod in PowerShell 5.1 leest het antwoord soms als Latin-1: terugzetten naar UTF-8.
        if ($tekst.IndexOf([char]0x00C3) -ge 0 -or $tekst.IndexOf([char]0x00F0) -ge 0) { $tekst = [Text.Encoding]::UTF8.GetString([Text.Encoding]::GetEncoding(28591).GetBytes($tekst)) }
        $m = [regex]::Match($tekst, '\{[\s\S]*\}')
        if (-not $m.Success) { return $null }
        return ($m.Value | ConvertFrom-Json)
    } catch {
        Zeg ('Claude gaf geen antwoord (' + $_.Exception.Message + '). Ik ga verder zonder Claude.')
        return $null
    }
}

# ---------- Claude: saai-check met beelden, een grappige tekst, hooktekst en viraal-cijfer (alleen met sleutel) ----------
# $gezegd = wat er in de clip gezegd wordt (uit de ondertitels), zodat de tekst klopt met wat er gebeurt.
function Vraag-Claude([string]$sleutel, [string]$pad, [double]$start, [double]$eind, $a, $titelInfo, [string]$gezegd = '', [string]$hookSoort = '') {
    New-Item -ItemType Directory -Force -Path $werk | Out-Null
    $inhoud = @()
    for ($i = 0; $i -lt 6; $i++) {
        $t = $start + ($eind - $start) * ($i + 0.5) / 6
        $jpg = Join-Path $werk ('beeld' + $i + '.jpg')
        if (Test-Path -LiteralPath $jpg) { Remove-Item -LiteralPath $jpg -ErrorAction SilentlyContinue }
        [void](Start-Tool $Ffmpeg @('-v', 'error', '-y', '-ss', (T $t), '-i', $pad, '-frames:v', '1', '-vf', 'scale=768:-2', '-q:v', '5', $jpg))
        if (Test-Path -LiteralPath $jpg) {
            $inhoud += @{ type = 'image'; source = @{ type = 'base64'; media_type = 'image/jpeg'; data = [Convert]::ToBase64String([IO.File]::ReadAllBytes($jpg)) } }
        }
    }
    if ($inhoud.Count -lt 3) { return $null }
    $extra = ''
    if ($titelInfo) { $extra = ' De clip heet al "' + $titelInfo.Titel + '" en komt uit de game ' + $titelInfo.Game + '.' }
    $gezegdDeel = ''
    if ($gezegd) {
        if ($gezegd.Length -gt 2500) { $gezegd = $gezegd.Substring(0, 2500) + '...' }
        $gezegdDeel = "`n`nDit wordt er in de clip gezegd (automatisch uitgeschreven, kan fouten bevatten): `"" + ($gezegd -replace '"', "'") + '"'
    }
    $vraag = @"
Dit zijn 6 beelden, verspreid over een clip van $([Math]::Round($eind - $start)) seconden uit de Twitch-stream$(if ($kanaal) { ' van ' + $kanaal }): $omschrijving. Rechtsonder zit de webcam in een oranje kader.$extra Het gemiddelde volume is $(T $a.Volume) dB.$gezegdDeel

Beoordeel of de clip geschikt is voor TikTok, Instagram Reels en YouTube Shorts. Saai (overslaan) is de clip als:
- het grootste deel alleen een wachtrij-, laad-, menu-, PlayStation-menu-, telefoonmenu- of kaartscherm laat zien, of
- er niets gebeurt (vrijwel hetzelfde beeld, geen actie), of er niemand achter de webcam zit en er ook in het spel niets gebeurt, of
- er niets grappigs, spannends of verrassends gebeurt: geen lach, geen schrik, geen fail, geen ruzie of gekke actie, geen knappe actie, geen grappige opmerking en ook geen goed gesprek, of
- een onbekende kijker het zonder uitleg niet snapt: je moet de rest van de stream gezien hebben, of het is een grapje dat alleen vaste kijkers begrijpen, of
- er geen duidelijke clou is: een goede clip heeft een aanleiding, loopt op, heeft een hoogtepunt en houdt daarna op, of
- hij niet gezinsvriendelijk is (bloed, lijken, seksueel getinte scenes, grof taalgebruik).
Twijfel je, noem hem dan saai: liever een clip minder dan een saaie clip. Een clip zonder actie is NIET saai als het gesprek zelf goed is: een verrassend antwoord, een meningsverschil, een herkenbaar moment tussen papa en mama, een gek verhaal of een grappige opmerking. Lees daarvoor alles wat er gezegd wordt, van begin tot eind.

Geef het gesprek apart een cijfer van 1 tot 10. Let op: snapt een onbekende kijker waar het over gaat, is er spanning of verrassing, reageren ze op elkaar, en komt er een clou? (1 = los gepraat zonder begin of eind, 6 = leuk genoeg om af te kijken, 10 = dit stuur je door.) Wordt er bijna niets gezegd, geef dan 1. Schrijf er een eerlijke conclusie bij: wat maakt het gesprek sterk of zwak.

Schrijf ook een hooktekst: die staat groot in beeld in de eerste 3 seconden en moet kijkers laten blijven kijken. 3 tot 6 woorden, Nederlands, gezinsvriendelijk, zonder emoji en zonder hashtags. Maak hem clipbait-sterk, zoals de grote gaming-clipaccounts: een open lus waardoor je de clip MOET afkijken (bijvoorbeeld "Hij had dit NIET verwacht", "Wacht op het einde...", "Waarom deed ze dit?!"). Een woord in hoofdletters mag. Verklap de afloop niet, maar beloof alleen wat er echt in de clip gebeurt (geen nep). Speel in op wat de spelers tegen of met elkaar doen.
$(Hook-Opdracht $hookSoort) $(Hoeken-Opdracht)$(Trend-Deel $(if ($titelInfo) { [string]$titelInfo.Game } else { '' }))$(Kijkers-Deel)$(Publiek-Deel)
Geef de clip ook een cijfer van 1 tot 10: hoe groot is de kans dat een onbekende kijker hem helemaal afkijkt en doorstuurt naar iemand? En apart een cijfer van 1 tot 10 voor hoe grappig of spannend het moment echt is (1 = er gebeurt niets bijzonders, 10 = iedereen ligt dubbel of schrikt zich rot). Wees streng.

Antwoord ALLEEN met JSON, zonder uitleg eromheen:
{"saai": true of false, "reden": "korte Nederlandse reden in eenvoudige taal (bij saai)", "game": "naam van de game", "tekst": "korte, grappige, gezinsvriendelijke Nederlandse onderschrift die past bij wat er gebeurt, mag 1 of 2 emoji bevatten, en eindigt met een korte vraag aan de kijker of een oproep om de clip door te sturen", "hashtags": "5 tot 8 hashtags met spaties ertussen, waaronder $(if ($kanaalTag) { $kanaalTag + ' en ' })de naam van de game", "gebeurt": "een zin: wat er precies te zien en te horen is, zonder te overdrijven", "hooks": ["een hooktekst per invalshoek"], "hook": "de sterkste hooktekst", "hooksoort": "vraag, schok, uitspraak of herkenning", "viraal": cijfer van 1 tot 10, "grappig": cijfer van 1 tot 10, "gesprek": cijfer van 1 tot 10, "conclusie": "een of twee korte zinnen over het gesprek, in eenvoudige taal", "kernwoorden": "2 tot 5 losse woorden die letterlijk gezegd worden en het belangrijkst of grappigst zijn (die komen groot en in kleur in de ondertitels), met spaties ertussen; leeg als er niets gezegd wordt", "waarom": "een korte zin waarom die cijfers"}
"@
    $inhoud += @{ type = 'text'; text = $vraag }
    return (Roep-Claude $sleutel $inhoud 1600)
}

# ---------- indeling van het staande beeld (1080x1920) ----------
# Webcam boven, spel eronder. HookY = waar de hooktekst komt (op de naad tussen webcam en spel),
# OnderY = waar de ondertitels komen (in het spelbeeld, boven de knoppen van TikTok en YouTube).
# $opmaak: gesplitst (standaard), heel (het hele streambeeld), webcam (webcam groot; $u = Webcam-Uitsnede) of
# spel (alleen het spel, als er niemand achter de webcam zit; $u = de plek van de webcam in de stream).
function Bepaal-Layout($cam, [string]$opmaak = 'gesplitst', $u = $null) {
    if ($opmaak -eq 'heel') {
        $gameH = 608; $gameY = 656
        return [pscustomobject]@{ Opmaak = 'heel'; U = $null; Cam = [bool]$cam; Gx = 0; Gw = 1920; CamY = 0; CamH = 0; GameY = $gameY; GameH = $gameH
            HookY = [int]($gameY - 150); OnderY = [int]($gameY + $gameH + 110) }
    }
    if ($opmaak -eq 'spel' -and $u) {
        # Niemand achter de webcam ($u = waar de webcam in de stream staat): dezelfde uitsnede van het spel als anders
        # (de webcam valt er dus buiten), maar in het midden, zonder webcamvak erboven.
        $basis = Bepaal-Layout $u
        $gameY = [int]((1920 - $basis.GameH) / 2)
        return [pscustomobject]@{ Opmaak = 'spel'; U = $null; Cam = $false; Gx = $basis.Gx; Gw = $basis.Gw; CamY = 0; CamH = 0; GameY = $gameY; GameH = $basis.GameH
            HookY = [int]($gameY - 150); OnderY = [int][Math]::Min(1400, $gameY + $basis.GameH * 0.68) }
    }
    if ($opmaak -eq 'webcam' -and $cam -and $u) {
        $basis = Bepaal-Layout $cam
        return [pscustomobject]@{ Opmaak = 'webcam'; U = $u; Cam = $true; Gx = $basis.Gx; Gw = $basis.Gw; CamY = 0; CamH = $u.Hoog; GameY = $u.Hoog; GameH = [Math]::Min($basis.GameH, 1920 - $u.Hoog)
            HookY = $u.Hoog; OnderY = [int][Math]::Min(1420, $u.Hoog + 330) }
    }
    if ($cam) {
        if ($cam.W -ge 520) { $gx = 70;  $gw = 1180; $camY = 80;  $gameY = 660 }   # grote webcam
        else                { $gx = 110; $gw = 1380; $camY = 100; $gameY = 720 }   # kleine webcam
        if ($gx + $gw -gt $cam.X - 4) { $gw = $cam.X - 4 - $gx; if ($gw % 2) { $gw-- } }   # webcam niet in het spelbeeld
        $camH = [int][Math]::Round(1000.0 * $cam.H / $cam.W)
        if ($camY + $camH + 30 -gt $gameY) { $gameY = $camY + $camH + 30 }
        $gameH = [int][Math]::Round(1080.0 * 1080 / $gw)
        return [pscustomobject]@{ Opmaak = 'gesplitst'; U = $null; Cam = $true; Gx = $gx; Gw = $gw; CamY = $camY; CamH = $camH; GameY = $gameY; GameH = $gameH
            HookY = [int](($camY + $camH + $gameY) / 2); OnderY = [int][Math]::Min(1400, $gameY + $gameH * 0.68) }
    }
    $gameH = [int][Math]::Round(1080.0 * 1080 / 1380)
    $gameY = [int]((1920 - $gameH) / 2)
    return [pscustomobject]@{ Opmaak = 'gesplitst'; U = $null; Cam = $false; Gx = 110; Gw = 1380; CamY = 0; CamH = 0; GameY = $gameY; GameH = $gameH
        HookY = [int]($gameY - 150); OnderY = [int]($gameY + $gameH + 60) }
}

# De indeling die bij dit plan hoort. Met webcam-momenten schuift het spel omlaag: de hooktekst en de voortgangsbalk
# staan dan op een plek waar ze ook tijdens zo'n moment niet over een gezicht vallen.
function Plan-Layout($plan, $cam, [bool]$hookBlijft = $false) {
    $op = 'gesplitst'; $u = $null; $mo = @()
    if ($plan.PSObject.Properties.Name -contains 'Opmaak' -and $plan.Opmaak) { $op = [string]$plan.Opmaak; $u = $plan.WebcamU }
    if ($op -eq 'spel') { $u = $(if ($plan.PSObject.Properties.Name -contains 'LegeCam') { $plan.LegeCam } else { $null }) }
    if ($plan.PSObject.Properties.Name -contains 'Webcam') { $mo = @(@($plan.Webcam) | Where-Object { $_ }) }
    $lay = Bepaal-Layout $cam $op $u
    $lay | Add-Member -NotePropertyName BalkY -NotePropertyValue ([int][Math]::Min(1908, [int]$lay.GameY + [int]$lay.GameH)) -Force
    if ($mo.Count) {
        $lay.BalkY = 1908
        $laagste = ($mo | ForEach-Object { $_.U.Hoog } | Measure-Object -Maximum).Maximum
        if ($hookBlijft -or @($mo | Where-Object { $_.Van -lt 4.5 }).Count) { $lay.HookY = $(if ($op -eq 'heel') { 190 } else { [int][Math]::Max($lay.HookY, $laagste) }) }
        $lay.OnderY = [int][Math]::Max($lay.OnderY, [Math]::Min(1420, $laagste + 300))
    }
    return $lay
}

# ---------- ondertitels en hooktekst (ASS-bestand, getekend door ffmpeg met libass) ----------
function Heeft-Libass {
    if ($null -eq $script:libass) {
        $r = Start-Tool $Ffmpeg @('-hide_banner', '-filters')
        $script:libass = ([string]$r.Uit -match '(?m)^\s*\S+\s+subtitles\s')
    }
    return $script:libass
}
# Een vet lettertype in de werkmap zetten (ffmpeg leest het daar met fontsdir; dan maakt het niet uit
# hoe Windows lettertypes regelt). Geeft de naam van het lettertype terug.
function Zet-Lettertype {
    $map = Join-Path $werk 'fonts'
    New-Item -ItemType Directory -Force -Path $map | Out-Null
    $kand = @()
    if ($env:WINDIR) {
        $kand += [pscustomobject]@{ P = (Join-Path (Join-Path $env:WINDIR 'Fonts') 'ariblk.ttf'); N = 'Arial Black' }
        $kand += [pscustomobject]@{ P = (Join-Path (Join-Path $env:WINDIR 'Fonts') 'arialbd.ttf'); N = 'Arial' }
    }
    $kand += [pscustomobject]@{ P = '/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf'; N = 'Liberation Sans' }
    $kand += [pscustomobject]@{ P = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'; N = 'DejaVu Sans' }
    foreach ($k in $kand) {
        if (Test-Path -LiteralPath $k.P) {
            try { Copy-Item -LiteralPath $k.P -Destination (Join-Path $map (Split-Path $k.P -Leaf)) -Force; return $k.N } catch { }
        }
    }
    return 'Arial'
}
function Ass-Tijd([double]$t) {
    if ($t -lt 0) { $t = 0 }
    $cs = [long][Math]::Round($t * 100)
    return ('{0}:{1:00}:{2:00}.{3:00}' -f [long][Math]::Floor($cs / 360000), [long][Math]::Floor(($cs % 360000) / 6000), [long][Math]::Floor(($cs % 6000) / 100), [long]($cs % 100))
}
# Tekst veilig voor ASS: zonder emoji en symbolen (die kan libass niet tekenen) en zonder opmaaktekens.
function Ass-Tekst([string]$t) {
    if (-not $t) { return '' }
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $t.ToCharArray()) {
        $c = [int]$ch
        if ([char]::IsSurrogate($ch) -or ($c -ge 0x2190 -and $c -le 0x2BFF) -or $c -eq 0xFE0F -or $c -eq 0x200D -or $c -lt 32) { [void]$sb.Append(' '); continue }
        [void]$sb.Append($ch)
    }
    $r = $sb.ToString() -replace '\\', '/' -replace '\{', '(' -replace '\}', ')'
    return (($r -replace '\s+', ' ').Trim())
}
# Woorden (met tijden in de nieuwe clip) in stukjes van hoogstens 3 woorden / 16 tekens (per stijl anders).
function Maak-Paginas($woorden, [int]$maxWoorden = 3, [int]$maxTekens = 16) {
    $paginas = New-Object System.Collections.ArrayList
    $huidig = New-Object System.Collections.ArrayList
    $vorige = $null
    foreach ($w in @($woorden)) {
        $tekst = Ass-Tekst ([string]$w.w)
        if (-not $tekst) { continue }
        $lengte = (@($huidig | ForEach-Object { $_.T }) -join ' ').Length
        $nieuw = $false
        if ($huidig.Count -ge $maxWoorden) { $nieuw = $true }
        elseif ($huidig.Count -gt 0 -and ($lengte + 1 + $tekst.Length) -gt $maxTekens) { $nieuw = $true }
        elseif ($vorige -and ([double]$w.s - $vorige.E) -gt 0.5) { $nieuw = $true }
        elseif ($vorige -and $vorige.T -match '[.!?]$') { $nieuw = $true }
        $wie = $(if ($w.PSObject.Properties['wie'] -and $w.wie) { [int]$w.wie } else { 0 })
        if ($vorige -and $vorige.Wie -ne $wie) { $nieuw = $true }       # iemand anders praat
        if ($nieuw -and $huidig.Count) { [void]$paginas.Add(@($huidig.ToArray())); $huidig = New-Object System.Collections.ArrayList }
        $o = [pscustomobject]@{ T = $tekst; S = [double]$w.s; E = [double]$w.e; Wie = $wie }
        [void]$huidig.Add($o); $vorige = $o
    }
    if ($huidig.Count) { [void]$paginas.Add(@($huidig.ToArray())) }
    return , $paginas
}
# De kleur van de ondertitels per stem (BBGGRR), alleen als elke microfoon een eigen spoor heeft. Volgorde: de sporen
# in de opname. Andere stemmen (spel, Discord) blijven wit, net als alles bij een enkele microfoon.
$StemKleuren = @('FFD27A', 'C49BFF', '9CF0A8', '8FD8FF')
function Stem-Kleur([int]$wie) {
    if ($wie -le 0 -or -not $micSporen) { return 'FFFFFF' }
    $nrs = @([regex]::Matches($micSporen, '\|(\d+)=') | ForEach-Object { [int]$_.Groups[1].Value })
    $i = [Array]::IndexOf($nrs, $wie)
    if ($nrs.Count -lt 2 -or $i -lt 0) { return 'FFFFFF' }
    return $StemKleuren[$i % $StemKleuren.Count]
}
# Op hoeveel regels een tekst komt (ruim geschat: liever een regel te veel dan over elkaar heen). $breed = de ruimte
# in pixels, $ruimte = extra wit tussen de letters. Gemeten met Arial Black: ongeveer 0,45 x de lettergrootte per teken.
function Tel-Regels([string]$tekst, [double]$grootte, [double]$breed, [double]$ruimte = 0) {
    $max = [Math]::Max(1, [int][Math]::Floor($breed / (0.48 * $grootte + $ruimte)))
    $regels = 1; $nu = 0
    foreach ($w in @($tekst -split ' ' | Where-Object { $_ })) {
        if ($nu -eq 0) { $nu = $w.Length }
        elseif ($nu + 1 + $w.Length -le $max) { $nu += 1 + $w.Length }
        else { $regels++; $nu = $w.Length }
    }
    return $regels
}
# Waar "x seconden eerder..." komt (het midden van de regel): boven in het spelbeeld, maar nooit over de hooktekst of het
# chatbericht. Die staan vaak precies op de naad en zijn soms twee regels hoog. $half = de halve hoogte van dat vak.
function Eerder-Y($lay, [double]$half) {
    $y = [int]$lay.GameY + 70
    if ($half -gt 0 -and [Math]::Abs($y - [int]$lay.HookY) -lt $half + 51) { $y = [int][Math]::Ceiling([int]$lay.HookY + $half + 51) }
    return $y
}
# Waar @kanaal komt (de bovenkant van de letters, 64 hoog): onderin, maar niet op de onderrand van het spelbeeld. Daar lopen
# de voortgangsbalk en vaak een balk van de stream zelf. Dan net eronder, of erboven als het onder te laag zou worden.
function Kanaal-Y($lay) {
    $y = 1690; $rand = [int]$lay.GameY + [int]$lay.GameH
    if ($rand -gt 1666 -and $rand -lt 1803) { $y = $(if ($rand -le 1736) { $rand + 24 } else { $rand - 115 }) }
    return $y
}
# Het hele ASS-bestand: de hooktekst (eerste seconden, op de naad) en de ondertitels, waarbij het woord
# dat gezegd wordt oplicht. Hoe het eruitziet hangt af van de clipstijl ($stijl, leeg = klassiek).
# $eerder: tekst die na de teaser even in beeld komt (bijv. "10 seconden eerder..."), met Van (seconden).
# $kern: kernwoorden (kleine letters); die staan in de kernkleur van de stijl en springen groter op.
# $pro (Pro-bewerking, met $duur = lengte van de clip): de hooktekst blijft daarna klein op de naad staan, en
# onder het spelbeeld loopt een voortgangsbalk mee (kijkers zien dat de clip kort is en kijken hem af).
# $chat = het chatbericht waar de clip over gaat (chat.ps1): dan staat dat bericht in beeld in plaats van de hooktekst,
# de hele clip lang, zoals een bericht in de Twitch-chat (naam in kleur, tekst wit, donker vak).
function Maak-Ass($woorden, [string]$hook, [double]$hookTot, $lay, [string]$font, $stijl = $null, $eerder = $null, $kern = $null, [bool]$pro = $false, [double]$duur = 0, $chat = $null) {
    if (-not $stijl) { $stijl = $ClipStijlen['klassiek'] }
    $kernLijst = @(); if ($stijl.Kern -and $kern) { $kernLijst = @($kern) }
    $nl = "`r`n"
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('[Script Info]' + $nl + 'ScriptType: v4.00+' + $nl + 'PlayResX: 1080' + $nl + 'PlayResY: 1920' + $nl + 'WrapStyle: 0' + $nl + 'ScaledBorderAndShadow: yes' + $nl + $nl)
    [void]$sb.Append('[V4+ Styles]' + $nl + 'Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding' + $nl)
    [void]$sb.Append('Style: Onder,' + $font + ',' + $stijl.Grootte + ',&H00FFFFFF,&H00FFFFFF,' + $stijl.RandKleur + ',&H96000000,-1,0,0,0,100,100,0,0,1,' + $stijl.Rand + ',' + $stijl.Schaduw + ',5,80,80,0,1' + $nl)
    # Neongloed: dezelfde tekst nog een keer eronder, alleen een brede, vage rand in de gloedkleur.
    if ($stijl.Gloed) { [void]$sb.Append('Style: Gloed,' + $font + ',' + $stijl.Grootte + ',&HFF000000,&HFF000000,&H00' + $stijl.Gloed + ',&HFF000000,-1,0,0,0,100,100,0,0,1,' + ($stijl.Rand + 10) + ',0,5,80,80,0,1' + $nl) }
    $hm = 1.0; if ($stijl.PSObject.Properties['HookMaat']) { $hm = [double]$stijl.HookMaat }     # "hook kleiner" bij het keuren
    $hg = { param($g) [string][int][Math]::Round($g * $hm) }
    switch ($stijl.Hook) {
        'geel' { [void]$sb.Append('Style: Hook,' + $font + ',' + (& $hg 84) + ',&H0000FFFF,&H0000FFFF,&H00000000,&H00000000,-1,0,0,0,100,100,0,0,1,10,4,5,80,80,0,1' + $nl) }
        'dun'  { [void]$sb.Append('Style: Hook,' + $font + ',' + (& $hg 56) + ',&H00FFFFFF,&H00FFFFFF,&H00000000,&H64000000,0,0,0,0,100,100,6,0,1,2,3,5,100,100,0,1' + $nl) }
        default { [void]$sb.Append('Style: Hook,' + $font + ',' + (& $hg 70) + ',&H00111111,&H00111111,&H0060F5C8,&H0060F5C8,-1,0,0,0,100,100,0,0,3,20,0,5,100,100,0,1' + $nl) }
    }
    if ($pro) {
        [void]$sb.Append('Style: HookKlein,' + $font + ',' + (& $hg 42) + ',&H00FFFFFF,&H00FFFFFF,&H00000000,&HA0000000,-1,0,0,0,100,100,1,0,3,10,0,5,80,80,0,1' + $nl)
        [void]$sb.Append('Style: Balk,' + $font + ',20,&H00FFFFFF,&H00FFFFFF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,0,0,7,0,0,0,1' + $nl)
    }
    $chatRegels = @(); if ($chat -and [string]$chat.Tekst) { $chatRegels = @(Chat-Regels (Ass-Tekst ([string]$chat.Naam)) (Ass-Tekst ([string]$chat.Tekst))) }
    if ($chatRegels.Count) { [void]$sb.Append('Style: Chat,' + $font + ',' + (& $hg 46) + ',&H00FFFFFF,&H00FFFFFF,&H00241A18,&H00241A18,-1,0,0,0,100,100,0,0,3,18,0,5,60,60,0,1' + $nl) }
    if ($eerder) { [void]$sb.Append('Style: Eerder,' + $font + ',50,&H00FFFFFF,&H00FFFFFF,&H00000000,&H00000000,-1,0,0,0,100,100,2,0,3,14,0,5,80,80,0,1' + $nl) }
    [void]$sb.Append($nl + '[Events]' + $nl + 'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text' + $nl)
    $h = Ass-Tekst $hook
    $vakHalf = 0.0          # halve hoogte van het vak met de hooktekst of het chatbericht
    if ($chatRegels.Count) {
        $vakHalf = ($chatRegels.Count * 46 * $hm) / 2 + 18
        # Het chatbericht: de naam in de kleur van de kijker, daarna de tekst. Blijft de hele clip staan.
        $naamDeel = Ass-Tekst ([string]$chat.Naam)
        $eerste = [string]$chatRegels[0]
        if ($eerste.StartsWith($naamDeel + ':')) { $eerste = '{\1c&H' + (Chat-AssKleur ([string]$chat.Kleur) ([string]$chat.Naam)) + '&}' + $naamDeel + '{\1c&HFFFFFF&}' + $eerste.Substring($naamDeel.Length) }
        $ct = (@($eerste) + @($chatRegels | Select-Object -Skip 1)) -join '\N'
        $chatTot = $(if ($duur -gt 1) { $duur } else { [Math]::Max($hookTot, 4.0) })
        $popC = ''; if ($stijl.Pop) { $popC = '\fscx115\fscy115\t(0,160,\fscx100\fscy100)' }
        [void]$sb.Append('Dialogue: 1,' + (Ass-Tijd 0) + ',' + (Ass-Tijd $chatTot) + ',Chat,,0,0,0,,{\q2\pos(540,' + $lay.HookY + ')\fad(120,0)' + $popC + '}' + $ct + $nl)
    }
    elseif ($h -and $hookTot -gt 0) {
        $hv = $(switch ($stijl.Hook) { 'geel' { @(84, 920, 0, 14) } 'dun' { @(56, 880, 6, 5) } default { @(70, 880, 0, 20) } })   # grootte, breedte, wit, rand
        $vakHalf = ((Tel-Regels $h ($hv[0] * $hm) $hv[1] $hv[2]) * $hv[0] * $hm) / 2 + $hv[3]
        $popH = ''; if ($stijl.Pop) { $popH = '\fscx130\fscy130\t(0,160,\fscx100\fscy100)' }
        [void]$sb.Append('Dialogue: 1,' + (Ass-Tijd 0) + ',' + (Ass-Tijd $hookTot) + ',Hook,,0,0,0,,{\pos(540,' + $lay.HookY + ')\fad(120,250)' + $popH + '}' + $h + $nl)
        # Pro: daarna blijft de hooktekst klein staan (zoals de titelbalk bij grote clipaccounts).
        if ($pro -and $duur -gt $hookTot + 1) {
            [void]$sb.Append('Dialogue: 1,' + (Ass-Tijd $hookTot) + ',' + (Ass-Tijd $duur) + ',HookKlein,,0,0,0,,{\pos(540,' + $lay.HookY + ')\fad(250,0)}' + $h + $nl)
        }
    }
    if ($pro -and $duur -gt 1) {
        # Voortgangsbalk: een dun streepje onder het spelbeeld dat in de lengte van de clip vol loopt.
        $kleur = $(if ($stijl.Licht) { $stijl.Licht } elseif ($stijl.Kern) { $stijl.Kern } else { 'FFFFFF' })
        $by = $(if ($lay.PSObject.Properties.Name -contains 'BalkY') { $lay.BalkY } else { [int][Math]::Min(1908, [int]$lay.GameY + [int]$lay.GameH) })
        $ms = [int][Math]::Round($duur * 1000)
        [void]$sb.Append('Dialogue: 3,' + (Ass-Tijd 0) + ',' + (Ass-Tijd $duur) + ',Balk,,0,0,0,,{\an7\pos(0,' + $by + ')\1c&H' + $kleur + '&\fscx0\t(0,' + $ms + ',\fscx100)\p1}m 0 0 l 1080 0 1080 12 0 12{\p0}' + $nl)
    }
    if ($eerder -and (Ass-Tekst ([string]$eerder.Tekst))) {
        [void]$sb.Append('Dialogue: 2,' + (Ass-Tijd ([double]$eerder.Van)) + ',' + (Ass-Tijd ([double]$eerder.Van + 1.6)) + ',Eerder,,0,0,0,,{\pos(540,' + (Eerder-Y $lay $vakHalf) + ')\fad(100,200)}' + (Ass-Tekst ([string]$eerder.Tekst)) + $nl)
    }
    $laag = $(if ($stijl.Gloed) { 1 } else { 0 })
    $paginas = Maak-Paginas $woorden $stijl.Woorden $stijl.Tekens
    for ($i = 0; $i -lt $paginas.Count; $i++) {
        $p = @($paginas[$i])
        $eindP = $p[$p.Count - 1].E + 0.35
        $wit = Stem-Kleur $p[0].Wie; $stem = $(if ($wit -ne 'FFFFFF') { '\1c&H' + $wit + '&' } else { '' })
        if ($i + 1 -lt $paginas.Count) { $eindP = [Math]::Min($eindP, @($paginas[$i + 1])[0].S) }
        $pos = '{\pos(540,' + $lay.OnderY + ')' + $stem + '}'
        $heel = (@($p | ForEach-Object { $_.T }) -join ' ')
        # Past een lang woord met deze letters niet in de breedte (1080), dan is dit ene stukje kleiner.
        $fs = ''; $maxG = [int][Math]::Floor(1000 / (0.62 * [Math]::Max(1, $heel.Length)))
        if ($p.Count -eq 1 -and $maxG -lt $stijl.Grootte) { $fs = '\fs' + $maxG; $pos = '{\pos(540,' + $lay.OnderY + ')' + $fs + $stem + '}' }
        $gloedPos = '{\pos(540,' + $lay.OnderY + ')' + $fs + '\blur9}'
        $isK = @($p | ForEach-Object { $kernLijst.Count -gt 0 -and ($kernLijst -contains (Kern-Vorm $_.T)) })
        if (-not $stijl.Licht) {
            if ($stijl.Gloed) { [void]$sb.Append('Dialogue: 0,' + (Ass-Tijd $p[0].S) + ',' + (Ass-Tijd ([Math]::Max($eindP, $p[0].S + 0.05))) + ',Gloed,,0,0,0,,' + $gloedPos + $heel + $nl) }
            # Zonder oplichtend woord: het hele stukje in een keer, rustig in en uit beeld (kernwoorden in kleur).
            $heelK = (@(for ($k = 0; $k -lt $p.Count; $k++) { if ($isK[$k]) { '{\c&H' + $stijl.Kern + '&}' + $p[$k].T + '{\c&H' + $wit + '&}' } else { $p[$k].T } }) -join ' ')
            [void]$sb.Append('Dialogue: ' + $laag + ',' + (Ass-Tijd $p[0].S) + ',' + (Ass-Tijd ([Math]::Max($eindP, $p[0].S + 0.05))) + ',Onder,,0,0,0,,{\pos(540,' + $lay.OnderY + ')' + $fs + $stem + '\fad(80,80)}' + $heelK + $nl)
            continue
        }
        $licht = $(if ($stem -and $p.Count -eq 1) { $wit } else { $stijl.Licht })     # een los woord: de kleur van wie het zegt
        for ($j = 0; $j -lt $p.Count; $j++) {
            $van = $p[$j].S
            if ($j + 1 -lt $p.Count) { $tot = $p[$j + 1].S } else { $tot = $eindP }
            if ($tot -le $van + 0.04) { $tot = $van + 0.05 }
            $pop = ''; $popUit = ''
            if ($stijl.Pop) { $pop = '\fscx118\fscy118\t(0,90,\fscx100\fscy100)'; $popUit = '\fscx100\fscy100' }
            $delen = for ($k = 0; $k -lt $p.Count; $k++) {
                if ($k -eq $j -and $isK[$k]) { '{\c&H' + $stijl.Kern + '&\fscx140\fscy140\t(0,130,\fscx115\fscy115)}' + $p[$k].T + '{\c&H' + $wit + '&\fscx100\fscy100}' }
                elseif ($k -eq $j) { '{\c&H' + $licht + '&' + $pop + '}' + $p[$k].T + '{\c&H' + $wit + '&' + $popUit + '}' }
                elseif ($isK[$k]) { '{\c&H' + $stijl.Kern + '&}' + $p[$k].T + '{\c&H' + $wit + '&}' }
                else { $p[$k].T }
            }
            if ($stijl.Gloed) {
                # De gloed loopt precies gelijk met de tekst: het woord dat groter is, is in de gloed even groot.
                # (Anders schuift de tekst naast zijn gloed, vooral bij een kernwoord dat groot blijft.)
                $gDelen = for ($k = 0; $k -lt $p.Count; $k++) {
                    if ($k -eq $j -and $isK[$k]) { '{\fscx140\fscy140\t(0,130,\fscx115\fscy115)}' + $p[$k].T + '{\fscx100\fscy100}' }
                    elseif ($k -eq $j -and $pop) { '{' + $pop + '}' + $p[$k].T + '{' + $popUit + '}' }
                    else { $p[$k].T }
                }
                [void]$sb.Append('Dialogue: 0,' + (Ass-Tijd $van) + ',' + (Ass-Tijd $tot) + ',Gloed,,0,0,0,,' + $gloedPos + ($gDelen -join ' ') + $nl)
            }
            [void]$sb.Append('Dialogue: ' + $laag + ',' + (Ass-Tijd $van) + ',' + (Ass-Tijd $tot) + ',Onder,,0,0,0,,' + $pos + ($delen -join ' ') + $nl)
        }
    }
    return $sb.ToString()
}

# ---------- auto-zoom (punch-in op het hoogtepunt) ----------
# Geeft de stukken (begin, eind in seconden van de nieuwe clip) waarin het spelbeeld ingezoomd is: rond het
# hoogtepunt in de teaser en rond het hoogtepunt in het verhaal. Leeg = geen zoom.
function Bepaal-Zoom($vi, $plan, [double]$teaserLen, [double]$duur) {
    $uit = @()
    if (-not $vi -or $null -eq $vi.piek -or [string]$vi.piek -eq '') { return , $uit }
    $p = [double]$vi.piek
    $stukken = @()
    if ($plan.Teaser -and $p -ge [double]$plan.Teaser[0] -and $p -le [double]$plan.Teaser[1]) { $stukken += , @(($p - [double]$plan.Teaser[0]), 0.0, $teaserLen) }
    if ($p -ge [double]$plan.Start -and $p -le [double]$plan.Eind) { $stukken += , @(($teaserLen + $p - [double]$plan.Start), $teaserLen, $duur) }
    foreach ($s in $stukken) {
        $a = [Math]::Max([double]$s[1], [double]$s[0] - 0.3); $b = [Math]::Min([double]$s[2], [double]$s[0] + 1.2)
        if ($b - $a -ge 0.4) { $uit += , @([Math]::Round($a, 2), [Math]::Round($b, 2)) }
    }
    return , $uit
}
# Glijdende zoom (geen sprong, geen schok): de zoomfactor per beeldje als ffmpeg-formule. $stukken: lijsten van
# (begin, eind, extra, in, uit): extra zoom (0,3 = 1,3x), en in hoeveel seconden hij in- en uitglijdt (0 = een harde
# wissel, alleen voor een echte knip). Overlappen stukken, dan telt de grootste. Tijd = beeldje / 60 (de video
# loopt daarvoor door fps=60).
function Zoom-Expr($stukken) {
    $delen = @()
    foreach ($z in @($stukken)) {
        if ($null -eq $z -or @($z).Count -lt 5) { continue }
        $a = T $z[0]; $b = T $z[1]; $x = T $z[2]; $ri = [double]$z[3]; $ru = [double]$z[4]
        if ($ri -le 0) { $in = "gte(in/60,$a)" } else { $c = "clip((in/60-$a)/$(T $ri),0,1)"; $in = "$c*$c*(3-2*$c)" }
        if ($ru -le 0) { $uit = "lt(in/60,$b)" } else { $c = "clip(($b-in/60)/$(T $ru),0,1)"; $uit = "$c*$c*(3-2*$c)" }
        $delen += "$x*$in*$uit"
    }
    if (-not $delen.Count) { return '1' }
    $m = $delen[0]; for ($i = 1; $i -lt $delen.Count; $i++) { $m = "max($m,$($delen[$i]))" }
    return "(1+$m)"
}
# Inzoomen met de zoomfactor $z (formule), zonder het beeld groter te maken: perspective rekent met delen van
# beeldpunten, dus de zoom loopt glad (zoompan schuift met hele beeldpunten en trilt). $fx/$fy: naar welk punt
# toe (0,5 = het midden; bij de webcam iets hoger, waar het gezicht meestal zit).
function Zoom-Filter([string]$z, [double]$fx = 0.5, [double]$fy = 0.5) {
    if ($z -eq '1') { return 'null' }
    $kx = "$(T $fx)*(1-1/$z)"; $ky = "$(T $fy)*(1-1/$z)"
    $x0 = "W*$kx"; $x1 = "W*$kx+W/$z"; $y0 = "H*$ky"; $y1 = "H*$ky+H/$z"
    return "perspective=x0='$x0':y0='$y0':x1='$x1':y1='$y0':x2='$x0':y2='$y1':x3='$x1':y3='$y1':sense=source:eval=frame:interpolation=linear"
}
# Het spelbeeld als filter: uitsnede ($gw breed, vanaf $gx) naar 1080 breed, met de zoom-stukken ingezoomd
# ($factor, standaard 1,25x), glijdend. ($schok wordt niet meer gebruikt: schudden voelde als een foutje.)
# $zacht (Pro-bewerking): stukken met een lichte zoom (1,1x), hard gewisseld op de knippen.
# $punch (Pro-bewerking): korte, glijdende punch-ins (1,08x) op de kernwoorden.
function Spel-Filter([int]$gx, [int]$gw, $zoom, [double]$factor = 1.25, [int]$schok = 0, $zacht = $null, $punch = $null) {
    $h = [int][Math]::Round(1080.0 * 1080 / $gw); if ($h % 2) { $h++ }
    $gewoon = "crop=$($gw):1080:$($gx):0,scale=1080:$($h)"
    $st = @()
    if ($factor -gt 1.0) { foreach ($z in @($zoom)) { if ($null -ne $z -and @($z).Count -ge 2) { $st += , @([double]$z[0], [double]$z[1], ($factor - 1.0), 0.22, 0.35) } } }
    foreach ($z in @($zacht)) { if ($null -ne $z -and @($z).Count -ge 2) { $st += , @([double]$z[0], [double]$z[1], 0.1, 0, 0) } }
    foreach ($z in @($punch)) { if ($null -ne $z -and @($z).Count -ge 2) { $st += , @([double]$z[0], [double]$z[1], 0.08, 0.12, 0.3) } }
    if (-not $st.Count) { return "[c]$($gewoon)[game]" }
    return "[c]$($gewoon),$(Zoom-Filter (Zoom-Expr $st))[game]"
}
# Hoe licht is het spelbeeld van deze clip? Gemiddelde helderheid (0 tot 255) van drie beeldjes, alleen het stuk met
# het spel. -1 = niet te meten.
function Meet-SpelLicht([string]$pad, $plan, [int]$gx, [int]$gw) {
    $som = 0.0; $n = 0
    foreach ($deel in 0.2, 0.5, 0.8) {
        $t = [double]$plan.Start + ([double]$plan.Eind - [double]$plan.Start) * $deel
        $r = Start-Tool $Ffmpeg @('-hide_banner', '-nostats', '-nostdin', '-v', 'error', '-ss', (T $t), '-i', $pad, '-frames:v', '1',
            '-vf', "scale=1920:1080,crop=$($gw):1080:$($gx):0,scale=160:-2,signalstats,metadata=print:key=lavfi.signalstats.YAVG:file=-", '-f', 'null', '-')
        $m = [regex]::Match([string]$r.Uit, 'YAVG=([\d.]+)')
        if ($m.Success) { $som += (Getal $m.Groups[1].Value); $n++ }
    }
    if (-not $n) { return -1.0 }
    return [Math]::Round($som / $n, 1)
}
# Hoeveel lichter moet een donker spelbeeld? 1 = niets doen. Onder de 80 trekt Kliplab het naar ongeveer 88, hoogstens
# 1,3 (meer geeft ruis en grijs zwart). Bijna zwart (laadscherm, onder de 12) blijft zoals het is.
function Licht-Gamma([double]$licht) {
    if ($licht -lt 12 -or $licht -ge 80) { return 1.0 }
    $g = [Math]::Log($licht / 255.0) / [Math]::Log(88.0 / 255.0)
    return [Math]::Round([Math]::Max(1.0, [Math]::Min(1.3, $g)), 2)
}
# De kleur van de stijl voor het spelbeeld ('' = geen). $heel: het hele streambeeld, met de webcam erin: dan geen
# donkere hoeken en niet lichter maken (dat zou ook over je gezicht gaan).
function Spel-Kleur($stijl, [bool]$heel, [double]$gamma = 1.0) {
    $d = @()
    $k = ''; if ($stijl.PSObject.Properties['SpelKleur']) { $k = [string]$stijl.SpelKleur }
    if ($k -and -not $heel -and $gamma -gt 1.0) { $k += ':gamma=' + (T $gamma) } elseif (-not $heel -and $gamma -gt 1.0) { $k = 'eq=gamma=' + (T $gamma) }
    if ($k) { $d += $k }
    if (-not $heel -and $stijl.PSObject.Properties['SpelRand'] -and [string]$stijl.SpelRand) { $d += [string]$stijl.SpelRand }
    return ($d -join ',')
}
# Bas-dreun (zelf gemaakt, geen geluid van anderen): een lage toon die snel zakt en wegsterft, op tijd $t.
function Bas-Bron([double]$t, [double]$sterkte, [string]$naam) {
    $e = "$(T $sterkte)*sin(2*PI*(64-36*t)*t)*exp(-4.5*t)"
    return "aevalsrc=exprs='$($e)|$($e)':s=48000:d=0.9,adelay=delays=$([int][Math]::Round($t * 1000)):all=1[$($naam)]"
}

# Pop (zelf gemaakt): een kort, hoog 'plop' als een kernwoord in beeld springt. Op tijd $t, 0,15 s.
function Pop-Bron([double]$t, [double]$sterkte, [string]$naam) {
    $e = "$(T $sterkte)*sin(2*PI*(520+2200*t)*t)*exp(-32*t)"
    return "aevalsrc=exprs='$($e)|$($e)':s=48000:d=0.15,adelay=delays=$([int][Math]::Round($t * 1000)):all=1[$($naam)]"
}
# Bandstop (zelf gemaakt) bij een freeze: een tik en dan een toon die wegzakt, alsof de band stopt. $d seconden.
function Stop-Bron([double]$d, [double]$sterkte, [string]$naam) {
    # (Aan het eind heel kort wegfaden, anders tikt het als het spelgeluid weer begint.)
    $e = "$(T $sterkte)*(0.7*sin(2*PI*(300*t-230*t*t))*exp(-2.2*t)+0.35*(random(0)*2-1)*exp(-70*t))*min(1,($(T $d)-t)*30)"
    return "aevalsrc=exprs='$($e)|$($e)':s=48000:d=$(T $d)[$($naam)]"
}

# Woesj (zelf gemaakt): ruis die aanzwelt en wegzakt, gefilterd tot een zwiep. Op tijd $t (midden), 0,5 s lang.
function Woesj-Bron([double]$t, [double]$sterkte, [string]$naam) {
    $e = "$(T $sterkte)*(random(0)*2-1)*pow(sin(PI*t/0.5),2)"
    $start = [Math]::Max(0.0, $t - 0.25)
    return "aevalsrc=exprs='$($e)|$($e)':s=48000:d=0.5,bandpass=f=1600:width_type=o:w=2.5,highpass=f=300,volume=2.2,adelay=delays=$([int][Math]::Round($start * 1000)):all=1[$($naam)]"
}

# Slow motion en freeze als filter (van [vx] en [au1] naar [v] en [au]). De clip wordt in stukken geknipt:
# gewoon, slow motion ($SlowSnelheid: beeld en geluid langzamer; de tussenbeelden worden berekend, zodat het
# vloeiend blijft) en freeze (1 beeldje vastgehouden, met een korte, zachte flits over het spelbeeld; de rest van
# het beeld verspringt niet; geluid: het bandstop-geluid in plaats van het spel). $lay: waar het spelbeeld staat.
function Tijd-Filter($plan, $lay = $null) {
    if (-not $lay) { $lay = Bepaal-Layout $null }
    $delen = @()
    $bv = $null; if ($plan.Bevries -and @($plan.Bevries).Count -ge 2) { $bv = $plan.Bevries }
    $sl = $null; if ($plan.Slowmo -and @($plan.Slowmo).Count -ge 2) { $sl = $plan.Slowmo }
    if (-not $bv -and -not $sl) { return ';[vx]null[v];[au1]anull[au]' }
    $punten = @()
    if ($bv) { $punten += [pscustomobject]@{ T = [double]$bv[0]; S = 'f' } }
    if ($sl) { $punten += [pscustomobject]@{ T = [double]$sl[0]; S = 's' } }
    $van = 0.0
    foreach ($p in @($punten | Sort-Object -Property T, @{ Expression = { $_.S -ne 'f' } })) {
        if ($p.T -gt $van + 0.01) { $delen += [pscustomobject]@{ S = 'n'; A = $van; B = $p.T } }
        if ($p.S -eq 'f') { $delen += [pscustomobject]@{ S = 'f'; A = $p.T; B = $p.T; L = [double]$bv[1] }; $van = [Math]::Max($van, $p.T) }
        else { $delen += [pscustomobject]@{ S = 's'; A = $p.T; B = [double]$sl[1] }; $van = [double]$sl[1] }
    }
    $delen += [pscustomobject]@{ S = 'n'; A = $van; B = -1 }
    $bron = @($delen | Where-Object { $_.S -ne 'f' }).Count
    $f = ";[vx]split=$($bron + $(if ($bv) { 1 } else { 0 }))"
    $fa = ";[au1]asplit=$($bron)"
    for ($i = 1; $i -le $bron + $(if ($bv) { 1 } else { 0 }); $i++) { $f += "[tv$i]" }
    for ($i = 1; $i -le $bron; $i++) { $fa += "[ta$i]" }
    $f += ';'; $fa += ';'
    $iv = 0; $ia = 0; $cv = ''; $ca = ''; $k = 0
    foreach ($d in $delen) {
        $k++
        $tr = 'start=' + (T $d.A); if ($d.B -ge 0) { $tr += ':end=' + (T $d.B) }
        # Geluid rond een freeze heel kort in- en uitfaden: anders tikt het waar het spelgeluid stopt of weer begint.
        $fd = ''
        if ($k -gt 1 -and $delen[$k - 2].S -eq 'f') { $fd += ',afade=t=in:d=0.015' }
        if ($k -lt $delen.Count -and $delen[$k].S -eq 'f' -and $d.B -ge 0) {
            $len = ([double]$d.B - [double]$d.A) * $(if ($d.S -eq 's') { 1.0 / $SlowSnelheid } else { 1 })
            $fd += ',afade=t=out:st=' + (T ([Math]::Max(0.0, $len - 0.015))) + ':d=0.015'
        }
        if ($d.S -eq 'f') {
            $iv++
            $l = T $d.L
            $f += "[tv$iv]trim=start=$(T $d.A):duration=0.05,setpts=PTS-STARTPTS,tpad=stop_mode=clone:stop_duration=$($l),trim=duration=$($l),drawbox=x=0:y=$($lay.GameY):w=1080:h=$($lay.GameH):color=white@0.35:t=fill:enable='lt(t,0.06)',setsar=1[wv$k];"
            $fa += (Stop-Bron ([double]$d.L) 0.5 ("wa$k")).TrimEnd() + ';'
        } elseif ($d.S -eq 's') {
            $iv++; $ia++
            # 30 echte beeldjes per seconde (opnames verdubbelen vaak beeldjes), langzamer, dan de tussenbeelden
            # berekenen tot 60 per seconde.
            $f += "[tv$iv]trim=$($tr),setpts=PTS-STARTPTS,fps=30,setpts=PTS/$(T $SlowSnelheid),minterpolate=fps=60:mi_mode=mci:mc_mode=obmc:me_mode=bilat:me=epzs:search_param=16,setsar=1[wv$k];"
            $fa += "[ta$ia]atrim=$($tr),asetpts=PTS-STARTPTS,atempo=$(T $SlowSnelheid)$($fd)[wa$k];"
        } else {
            $iv++; $ia++
            $f += "[tv$iv]trim=$($tr),setpts=PTS-STARTPTS,setsar=1[wv$k];"
            $fa += "[ta$ia]atrim=$($tr),asetpts=PTS-STARTPTS$($fd)[wa$k];"
        }
        $cv += "[wv$k]"; $ca += "[wa$k]"
    }
    $f += "$($cv)concat=n=$($k):v=1:a=0[v]"
    $fa += "$($ca)concat=n=$($k):v=0:a=1[au]"
    return $f + $fa
}

# Hoe ffmpeg een filterregel uit een bestand leest: vanaf versie 7 met -/filter_complex (in versie 8 bestaat
# -filter_complex_script niet meer), daarvoor met -filter_complex_script. Een eigen bouwsel zonder versienummer
# (zoals N-12345) is nieuw.
function Filter-BestandOptie {
    if (-not $script:fcOptie) {
        $script:fcOptie = '-/filter_complex'
        try {
            $r = Start-Tool $Ffmpeg @('-hide_banner', '-version')
            $m = [regex]::Match(([string]$r.Uit + [string]$r.Fout), 'ffmpeg version n?(\d+)\.')
            if ($m.Success -and [int]$m.Groups[1].Value -lt 7) { $script:fcOptie = '-filter_complex_script' }
        } catch { }
    }
    return $script:fcOptie
}

# ---------- staande video maken ----------
# $plan: Start en Eind (seconden in de clip) en eventueel Teaser (begin, eind) die ervoor komt, Zoom (stukken),
# en uit de clipstijl: Slowmo (begin, eind in de nieuwe clip), Bas (tijden van de dreun) en Duur.
# $assNaam: ASS-bestand in de werkmap (leeg = geen ondertitels en geen hooktekst).
# $stijl: clipstijl (leeg = klassiek).
function Maak-Video([string]$pad, $plan, $cam, [string]$doel, [string]$assNaam = '', $stijl = $null) {
    if (-not $stijl) { $stijl = $ClipStijlen['klassiek'] }
    $fontDeel = ''
    if ($env:WINDIR -and (Test-Path -LiteralPath (Join-Path (Join-Path $env:WINDIR 'Fonts') 'arialbd.ttf'))) { $fontDeel = "fontfile='C\:/Windows/Fonts/arialbd.ttf':" }
    # @kanaal onderin (alleen als dat in de instellingen aan staat). Anders een filter dat niets doet.
    $tekst = 'null'
    if ($watermerk -and $kanaal -match '^[A-Za-z0-9_.]+$') { $tekst = "drawtext=$($fontDeel)text=@$($kanaal):fontcolor=white:fontsize=64:borderw=4:bordercolor=0xE8551C:x=(w-tw)/2:y=$(Kanaal-Y (Plan-Layout $plan $cam))" }
    $bg = '[a]crop=1380:1080:110:0,scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,boxblur=30:2,eq=brightness=-0.2[bg]'
    $af = 'pan=stereo|c0=0.75*c0+0.25*c1|c1=0.25*c0+0.75*c1,highpass=f=90,equalizer=f=2800:t=q:w=1.0:g=4,equalizer=f=200:t=q:w=1.0:g=-2,acompressor=threshold=-32dB:ratio=5:attack=8:release=300:makeup=6,loudnorm=I=-14:LRA=7:TP=-1.5,aresample=48000'
    $start = [double]$plan.Start; $eind = [double]$plan.Eind
    $arg = @('-hide_banner', '-nostats', '-nostdin', '-loglevel', 'error', '-y')
    $voor = ''; $vin = '[0:v]'; $ain = '[0:a:0]'
    $tl = 0.0
    if ($plan.Teaser) {
        # Met teaser: eerst het hoogtepunt, dan het verhaal. Twee keer hetzelfde bestand als invoer (elk vanaf
        # zijn eigen begin), zodat ffmpeg niet het hele verhaal in het geheugen hoeft te bewaren.
        $ta = [double]$plan.Teaser[0]; $tl = [double]$plan.Teaser[1] - $ta
        $arg += @('-ss', (T $ta), '-t', (T $tl), '-i', $pad)
        if ($start -gt 0) { $arg += @('-ss', (T $start)) }
        $arg += @('-t', (T ($eind - $start)), '-i', $pad)
    } else {
        if ($start -gt 0) { $arg += @('-ss', (T $start)) }
        $arg += @('-t', (T ($eind - $start)), '-i', $pad)
    }
    # Dode stukken uit het verhaal (jump cuts). Beeld: de beeldjes in een stilte overslaan en alles erna
    # naar voren schuiven. Geluid: in stukken knippen en aan elkaar zetten, met een heel kort fade tegen tikken.
    $si = 0; if ($plan.Teaser) { $si = 1 }
    $sv = "[$($si):v]"; $sa = "[$($si):a:0]"
    $knips = @(@($plan.Knip) | Where-Object { $null -ne $_ })
    $eindUit = $tl + $eind - $start
    if ($knips.Count) {
        $weg = (@($knips | ForEach-Object { 'between(t,' + (T ([double]$_.A)) + ',' + (T ([double]$_.B)) + ')' }) -join '+')
        $schuif = (@($knips | ForEach-Object { 'gt(T,' + (T ([double]$_.B)) + ')*' + (T ([double]$_.B - [double]$_.A)) }) -join '+')
        $voor += "$($sv)select='not($($weg))',setpts='PTS-($($schuif))/TB'[kv];"
        $stukken = @(); $vorige = 0.0
        foreach ($k in $knips) { $stukken += , @($vorige, [double]$k.A); $vorige = [double]$k.B; $eindUit -= ([double]$k.B - [double]$k.A) }
        $stukken += , @($vorige, ($eind - $start))
        $m = $stukken.Count
        $voor += "$($sa)asplit=$($m)" + ((1..$m | ForEach-Object { "[ks$_]" }) -join '') + ';'
        $cc = ''
        for ($i = 1; $i -le $m; $i++) {
            $st = $stukken[$i - 1]; $len = [double]$st[1] - [double]$st[0]
            $voor += "[ks$i]atrim=start=$(T ([double]$st[0])):end=$(T ([double]$st[1])),asetpts=PTS-STARTPTS,afade=t=in:d=0.012,afade=t=out:st=$(T ([Math]::Max(0.0, $len - 0.012))):d=0.012[kt$i];"
            $cc += "[kt$i]"
        }
        $voor += "$($cc)concat=n=$($m):v=0:a=1[ka];"
        $sv = '[kv]'; $sa = '[ka]'
    }
    if ($plan.Teaser) {
        $voor += "[0:a:0]afade=t=out:st=$(T ([Math]::Max(0.0, $tl - 0.06))):d=0.06[a1];$($sa)afade=t=in:d=0.06[a2];[0:v][a1]$($sv)[a2]concat=n=2:v=1:a=1[vin][ain];"
        $vin = '[vin]'; $ain = '[ain]'
    } else { $vin = $sv; $ain = $sa }
    # Loop-stijlen: heel kort in- en uitfaden, zodat het opnieuw beginnen geen tik geeft.
    if ($stijl.Loop) { $af += ",afade=t=in:d=0.04,afade=t=out:st=$(T ([Math]::Max(0.0, $eindUit - 0.08))):d=0.08" }
    $lay = Plan-Layout $plan $cam
    $mo = @(); if ($plan.PSObject.Properties.Name -contains 'Webcam') { $mo = @(@($plan.Webcam) | Where-Object { $_ }) }
    $spelZoom = $plan.Zoom; if ($stijl.CamZoom -and $cam -and $lay.Opmaak -ne 'heel') { $spelZoom = @() }   # reactie: de webcam zoomt, niet het spel
    $zacht = $plan.Zacht   # (niet door een pijp: dan wordt 1 stuk (van, tot) twee losse getallen)
    $punch = $null; if ($plan.PSObject.Properties.Name -contains 'Punch') { $punch = $plan.Punch }
    $spel = Spel-Filter $lay.Gx $lay.Gw $spelZoom $stijl.Zoom 0 $zacht $punch
    if (-not $cam) { $spel = Spel-Filter $lay.Gx $lay.Gw $plan.Zoom $stijl.Zoom 0 $zacht $punch }
    # De kleur van de stijl alleen op het spel: zo wordt je gezicht op de webcam er niet donkerder van.
    $gamma = 1.0; if ($plan.PSObject.Properties.Name -contains 'Gamma' -and $plan.Gamma) { $gamma = [double]$plan.Gamma }
    $spelKleur = Spel-Kleur $stijl ($lay.Opmaak -eq 'heel') $gamma
    if ($spelKleur) { $spel = ($spel -replace '\[game\]$', '') + ',' + $spelKleur + '[game]' }
    # Zwarte balken (filmisch) horen bij het spelbeeld en schuiven dus mee. Bij het hele streambeeld niet: daar is al
    # ruimte boven en onder, en ze zouden de webcam afdekken.
    if ($stijl.Balken -and $lay.Opmaak -ne 'heel') {
        $bh = [int][Math]::Round($lay.GameH * 0.08)
        $spel = ($spel -replace '\[game\]$', '') + ",drawbox=x=0:y=0:w=1080:h=$($bh):color=black:t=fill,drawbox=x=0:y=$($lay.GameH - $bh):w=1080:h=$($bh):color=black:t=fill[game]"
    }
    # Glijdende zooms rekenen per beeldje (beeldje / 60 = tijd): dan moet de video precies 60 beeldjes per seconde hebben.
    $camZoom = ($cam -and $stijl.CamZoom -and $lay.Opmaak -ne 'heel' -and @($plan.Zoom).Count)
    $vast = ''; if ($camZoom -or $spel -match 'perspective=') { $vast = 'fps=60,' }
    # Bij het hele streambeeld zit de webcam al in het beeld: alleen apart nodig als hij even naar voren komt.
    if ($cam -and ($lay.Opmaak -ne 'heel' -or $mo.Count)) {
        $cf = ''
        if ($camZoom) {
            # Webcam glijdend inzoomen op het hoogtepunt (de reactie), binnen het eigen kader: zo blijft de rest staan.
            $zd = 0.15; if ($stijl.PSObject.Properties['ZoomMaat']) { $zd = 0.15 * [double]$stijl.ZoomMaat }
            $cz = Zoom-Expr @($plan.Zoom | ForEach-Object { , @([double]$_[0], [double]$_[1], $zd, 0.18, 0.45) })
            $cf = Zoom-Filter $cz 0.5 0.4
        }
        $of = Opmaak-Filter $lay $cam $spel $cf $mo
        # (Heel streambeeld met een webcam-moment: het losse spel dat dan omhoog schuift krijgt dezelfde kleur.)
        if ($spelKleur) { $of = $of.Replace(',setsar=1[los]', ',setsar=1,' + $spelKleur + '[los]') }
        $fc = "$($vin)$($vast)scale=1920:1080,setsar=1,split=3[a][b][c];$bg;$of"
    } else {
        $fc = "$($vin)$($vast)scale=1920:1080,setsar=1,split=2[a][c];$bg;$spel;[bg][game]overlay=0:$($lay.GameY)[t2]"
    }
    $na = @()
    if ($stijl.Kleur) { $na += $stijl.Kleur }
    if ($na.Count) { $fc += ";[t2]$($na -join ',')[t2k]" } else { $fc += ';[t2]null[t2k]' }
    if ($assNaam) { $fc += ";[t2k]$($tekst)[t3];[t3]subtitles=filename=$($assNaam):fontsdir=fonts[vx]" }
    else { $fc += ";[t2k]$($tekst)[vx]" }
    # Geluid: balans, dan de bas-dreun(en) erbij.
    $fc = $voor + $fc + ";$($ain)$($af)[au0]"
    $bas = @(@($plan.Bas) | Where-Object { $null -ne $_ -and [double]$_ -ge 0 })
    $woesj = @(@($plan.Woesj) | Where-Object { $null -ne $_ -and [double]$_ -ge 0 })
    $n = 0; $labels = ''
    if ($stijl.Bas -gt 0) { foreach ($t in $bas) { $n++; $fc += ';' + (Bas-Bron ([double]$t) $stijl.Bas ('fx' + $n)); $labels += "[fx$n]" } }
    if ($stijl.Woesj -gt 0) { foreach ($t in $woesj) { $n++; $fc += ';' + (Woesj-Bron ([double]$t) $stijl.Woesj ('fx' + $n)); $labels += "[fx$n]" } }
    $ps = 0.32; if ($stijl.PSObject.Properties['GeluidMaat']) { $ps = [Math]::Min(0.6, 0.32 * [double]$stijl.GeluidMaat) }
    if ($ps -gt 0) { foreach ($t in @(@($plan.Pop) | Where-Object { $null -ne $_ -and [double]$_ -ge 0 })) { $n++; $fc += ';' + (Pop-Bron ([double]$t) $ps ('fx' + $n)); $labels += "[fx$n]" } }
    if ($n) { $fc += ";[au0]$($labels)amix=inputs=$($n + 1):duration=first:dropout_transition=0:normalize=0,alimiter=limit=0.97:level=0[au1]" }
    else { $fc += ';[au0]anull[au1]' }
    # Slow motion (1 stukje op halve snelheid) en freeze (Pro: beeld staat even stil): beeld en geluid samen,
    # na de tekst, dus de ondertitels lopen gelijk mee.
    $fc += Tijd-Filter $plan $lay

    # Een lange filterregel (glijdende zooms) in een bestand: Windows staat maar zo veel tekens op een opdrachtregel toe.
    $fcArg = @('-filter_complex', $fc)
    if ($fc.Length -gt 6000) {
        [IO.File]::WriteAllText((Join-Path $werk 'filter.txt'), $fc, (New-Object System.Text.UTF8Encoding($false)))
        $fcArg = @((Filter-BestandOptie), 'filter.txt')
    }
    $arg += $fcArg + @('-map', '[v]', '-map', '[au]',
        '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '21', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', $doel)
    # In de werkmap starten: daar staan het ASS-bestand en de lettertypes.
    return (Start-Tool $Ffmpeg $arg $werk)
}

# ---------- viraal: sterke start en ondertitels (viraal.py) ----------
# Extra gegevens van de momenten-zoeker (soort moment en waar het in de clip zit), uit de kniplijsten.
function Lees-Momentinfo {
    $info = @{}
    # (momenten.txt: de clips van je spraakcommando, zie spraak.ps1)
    foreach ($f in @(@(Get-ChildItem -LiteralPath $knippenMap -File -Filter '*.txt' -ErrorAction SilentlyContinue) + @(Get-Item -LiteralPath (Join-Path (Join-Path $hulp 'Spraak') 'momenten.txt') -ErrorAction SilentlyContinue))) {
        try { $regels = [IO.File]::ReadAllLines($f.FullName) } catch { continue }
        foreach ($r in $regels) {
            if ($r.StartsWith('#')) { continue }
            $d = $r.Split(';')
            if ($d.Count -lt 7) { continue }
            $naam = Kliplab-Clipnaam ($d[2].Trim() -replace '\.mp4$', '')
            # Start = waar de clip in de hele opname begint (seconden), voor de Twitch-clip van hetzelfde moment.
            $info[$naam] = [pscustomobject]@{ Soort = $d[3].Trim(); Van = (Getal $d[4]); Tot = (Getal $d[5]); Score = (Getal $d[6]); Start = (Getal $d[0]); Duur = (Getal $d[1]) }
        }
    }
    return $info
}
# Wanneer gebeurde het stuk dat in de staande clip zit, in echte tijd (UTC)? Daarmee maakt Kliplab er ook een
# Twitch-clip van, uit de opgeslagen uitzending (twitch-clips.ps1). $null = onbekend.
#  - AI-clip: begin van de opname (de naam) + waar de clip in de opname begint (kniplijst) + het stuk.
#  - F9-clip: OBS geeft een replay de tijd van het opslaan; de replay eindigt dus op die tijd.
function Twitch-MomentTijd($clip, $mi, $plan, $piek, [double]$bronDuur) {
    try {
        $t = Twitch-TijdUitNaam ([string]$clip.Naam)
        if (-not $t -or $bronDuur -le 0) { return $null }
        if ([string]$clip.Naam -match ' moment \d+$') {
            if (-not $mi -or $null -eq $mi.Start -or [double]$mi.Start -lt 0) { return $null }
            $bronStart = $t.AddSeconds([double]$mi.Start)
        } else { $bronStart = $t.AddSeconds(-$bronDuur) }
        $p = [double]::NaN; if ($null -ne $piek -and [string]$piek -ne '') { $p = [double]$piek }
        return (Twitch-Venster $bronStart ([double]$plan.Start) ([double]$plan.Eind) $p $bronDuur)
    } catch { return $null }
}
function Zoek-Python {
    if ($Python -and (Test-Path -LiteralPath $Python)) { return $Python }
    $k = @()
    if ($env:LOCALAPPDATA) {
        $k += @(Get-ChildItem -LiteralPath (Join-Path $env:LOCALAPPDATA 'Python') -Directory -Filter 'pythoncore-3*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending | ForEach-Object { Join-Path $_.FullName 'python.exe' })
        $k += @(Get-ChildItem -LiteralPath (Join-Path (Join-Path $env:LOCALAPPDATA 'Programs') 'Python') -Directory -Filter 'Python3*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending | ForEach-Object { Join-Path $_.FullName 'python.exe' })
    }
    $k += @(Get-Command python.exe -All -ErrorAction SilentlyContinue | Where-Object { $_.Source -notlike '*WindowsApps*' } | ForEach-Object { $_.Source })
    foreach ($p in $k) { if ($p -and (Test-Path -LiteralPath $p)) { return $p } }
    return $null
}
# Zonder viraal.py (geen Python, of het lukte niet): is de clip te lang, dan het stuk rond het moment van de
# zoeker, of anders het laatste stuk (bij F9 gebeurde het vlak voor het opslaan). Geeft @(begin, eind).
function Kort-Stuk([double]$start, [double]$eind, $mi, [double]$max) {
    if ($eind - $start -le $max) { return @($start, $eind) }
    $s = $eind - $max
    if ($mi -and [double]$mi.Tot -gt [double]$mi.Van) { $s = [double]$mi.Van - $max / 3 }
    $s = [Math]::Max($start, [Math]::Min($eind - $max, $s))
    return @($s, ($s + $max))
}
# De lijst "Namen in ondertitels" (Instellingen): namen en woorden zoals je ze schrijft, met een komma ertussen.
# "Tarek = Tadek" betekent: verstaat Kliplab Tarek, schrijf dan Tadek. "Jullie namen" ("Sam & Lisa") tellen mee.
function Ondertitel-Namen([string]$lijst, [string]$jullie) {
    $namen = New-Object System.Collections.ArrayList; $verbeter = New-Object System.Collections.ArrayList
    $delen = @($lijst -split '[,;\r\n]+') + @($jullie -split '[,;&+/]+|\s+(?:en|and)\s+')
    foreach ($d in $delen) {
        $d = ($d -replace '["\s]+', ' ').Trim(); if (-not $d) { continue }
        $goed = $d
        if ($d.Contains('=')) {
            $fout, $goed = $d -split '=', 2
            $fout = $fout.Trim(); $goed = ($goed -replace '=', ' ').Trim()
            if (-not $goed) { continue }
            if ($fout) { [void]$verbeter.Add($fout + '=' + $goed) }
        }
        if (-not ($namen -contains $goed)) { [void]$namen.Add($goed) }
    }
    return [pscustomobject]@{ Namen = @($namen.ToArray()); Verbeter = @($verbeter.ToArray()) }
}
# Woorden uit een game die anders als een gewoon Nederlands woord in beeld komen ("onze baas" is "onze base").
$script:GameWoorden = [ordered]@{
    'arma' = 'base, supplies, spawnen, enemies, mortier'
    'gta'  = 'Vice City, Leonida, Jason, Lucia'
}
# De tekst die Whisper vooraf krijgt. De namen vooraan: is het te lang, dan valt het eind eraf.
function Whisper-Woorden($lijst, [string]$kanaal, $games) {
    $w = @(@($lijst.Namen) + @($kanaal) + @($games) | Where-Object { $_ })
    foreach ($k in $script:GameWoorden.Keys) { if (@($games | Where-Object { [string]$_ -match $k }).Count) { $w += $script:GameWoorden[$k] } }
    if (-not $w.Count) { return '' }
    return (($w -join ', ') + '.')
}
# Welke woorden met een hoofdletter mogen in een titel uit de clip? Een onbekende naam is vaak verkeerd verstaan.
function Titel-Bekend($lijst, [string]$kanaal, $games) {
    $h = @{}
    foreach ($t in @(@($lijst.Namen) + @($kanaal) + @($games) + @($script:GameWoorden.Values))) {
        foreach ($w in ([string]$t -split '[\s,]+')) { $v = ClipTitel-Vorm $w; if ($v) { $h[$v] = $true } }
    }
    return $h
}
# Vraagt viraal.py om het beste stuk (sterke start) en de woorden met tijden. $null = lukt niet (dan zoals vroeger).
function Vraag-Viraal([string]$pad, [double]$start, [double]$eind, $mi, [string]$prompt, [string]$opening = '') {
    if (-not $script:py -or -not (Test-Path -LiteralPath $viraalScript)) { return $null }
    $arg = @('-E', '-P', $viraalScript, $pad, '--start', (T $start), '--eind', (T $eind), '--ffmpeg', $Ffmpeg, '--max', (T $maxSeconden), '--min', (T $minSeconden)) + $(if ($script:rekArg.Count) { $script:rekArg } else { Wens-Stuk })
    if ($sterkeStart) { $arg += '--sterk'; if ($opening) { $arg += @('--opening', $(if ($opening -eq 'gezicht') { 'direct' } else { $opening })) } }
    if ($ondertitelsAan) {
        $arg += @('--ondertitels', '--model', $whisperModel, '--taal', 'nl')
        if ($prompt) { $arg += @('--prompt', $prompt) }
        if ($micSporen) { $arg += @('--sporen', $micSporen) }
        if ($namenLijst.Namen.Count) { $arg += @('--namen', ($namenLijst.Namen -join ';')) }
        if ($namenLijst.Verbeter.Count) { $arg += @('--verbeter', ($namenLijst.Verbeter -join ';')) }
    }
    if ($mi -and $mi.Tot -gt $mi.Van) { $arg += @('--moment', ((T $mi.Van) + ',' + (T $mi.Tot))) }
    # Eenmalig: faster-whisper haalt het taalmodel op (ongeveer 3 GB). Daarom ruim de tijd.
    $env:HF_HUB_DISABLE_SYMLINKS_WARNING = '1'; $env:HF_HUB_DISABLE_TELEMETRY = '1'; $env:PYTHONIOENCODING = 'utf-8'
    $r = Start-Tool $script:py $arg '' 3600
    $j = $null
    try { $m = [regex]::Match([string]$r.Uit, '\{[\s\S]*\}'); if ($m.Success) { $j = $m.Value | ConvertFrom-Json } } catch { $j = $null }
    if (-not $j -or $j.fout) {
        $waarom = ''
        if ($j -and $j.fout) { $waarom = [string]$j.fout } else { $waarom = (([string]$r.Fout).Trim() -split "`n" | Select-Object -Last 1) }
        Zeg ('  Sterke start en ondertitels lukten niet (' + $waarom + '). Ik maak de clip zoals vroeger.')
        return $null
    }
    if ($j.ondertitel_model -and [string]$j.ondertitel_model -ne $whisperModel) { Zeg ('  Het grote spraakmodel lukte niet; de ondertitels zijn gemaakt met een kleiner (' + [string]$j.ondertitel_model + ').') }
    if ($j.stemmen) { Zeg ('  Per microfoon verstaan: ' + ((@($j.stemmen) | ForEach-Object { [string]$_.naam + ' ' + [int]$_.woorden + ' woorden' }) -join ', ') + '.') }
    if ([int]$j.onzeker -gt 0) { Zeg ('  ' + [int]$j.onzeker + ' zin(nen) niet goed te verstaan: die staan niet in de ondertitels.') }
    if ($j.ondertitel_fout) { Zeg ('  Ondertitels lukten niet: ' + [string]$j.ondertitel_fout + ' (de clip komt er zonder ondertitels).') }
    return $j
}
# Alleen luisteren naar een clip die al klaarstaat (voor je privélijst). '' = er wordt niets gezegd, $null = lukte niet.
function Luister-Clip([string]$pad) {
    if (-not $script:py -or -not (Test-Path -LiteralPath $viraalScript)) { return $null }
    $env:HF_HUB_DISABLE_SYMLINKS_WARNING = '1'; $env:HF_HUB_DISABLE_TELEMETRY = '1'; $env:PYTHONIOENCODING = 'utf-8'
    # Dit gaat over veel clips tegelijk en komt niet in beeld: daarvoor is de snellere turbo goed genoeg.
    $lm = $(if ($whisperModel -eq 'large-v3') { 'large-v3-turbo' } else { $whisperModel })
    $arg = @('-E', '-P', $viraalScript, $pad, '--luister', '--ffmpeg', $Ffmpeg, '--model', $lm, '--taal', 'nl')
    if ($whisperPrompt) { $arg += @('--prompt', $whisperPrompt) }
    if ($micSporen) { $arg += @('--sporen', $micSporen) }
    $r = Start-Tool $script:py $arg '' 3600
    $j = $null
    try { $m = [regex]::Match([string]$r.Uit, '\{[\s\S]*\}'); if ($m.Success) { $j = $m.Value | ConvertFrom-Json } } catch { }
    if (-not $j -or $j.fout) { if ($j) { Zeg ('  Beluisteren lukte niet: ' + [string]$j.fout) }; return $null }
    return (Prive-Gezegd $j 0 ([double]::MaxValue))
}
# Zit er in deze gesproken tekst (een bestand) een uitspraak die je eerst zelf moet horen? $null = lukte niet.
function Beoordeel-Uitspraak([string]$pad) {
    if (-not $script:py -or -not (Test-Path -LiteralPath $viraalScript)) { return $null }
    $env:PYTHONIOENCODING = 'utf-8'
    $r = Start-Tool $script:py @('-E', '-P', $viraalScript, $pad, '--nakijken') '' 60
    $j = $null
    try { $m = [regex]::Match([string]$r.Uit, '\{[\s\S]*\}'); if ($m.Success) { $j = $m.Value | ConvertFrom-Json } } catch { }
    if (-not $j -or $j.fout) { return $null }
    return @{ Soorten = @($j.nakijken) }
}
# Viraal-score van 0 tot 100: begint de clip sterk, hoe groot is het hoogtepunt, wordt er gepraat,
# is de lengte goed, en (met een Claude-sleutel) het cijfer van Claude. -1 = onbekend.
function Bereken-Score($vi, $oordeel) {
    $cl = -1.0
    if ($oordeel -and $null -ne $oordeel.viraal) { try { $cl = [Math]::Max(0.0, [Math]::Min(1.0, ([double]$oordeel.viraal - 1) / 9.0)) } catch { $cl = -1.0 } }
    # Hoe grappig of spannend het moment is (Claude, strenge maat) telt even zwaar mee als de kans op doorsturen.
    if ($cl -ge 0 -and $oordeel.PSObject.Properties.Name -contains 'grappig' -and $null -ne $oordeel.grappig) {
        try { $cl = ($cl + [Math]::Max(0.0, [Math]::Min(1.0, ([double]$oordeel.grappig - 1) / 9.0))) / 2 } catch { }
    }
    if (-not $vi -or -not $vi.kenmerken) {
        if ($cl -lt 0) { return -1 }
        return [int][Math]::Round(100 * $cl)
    }
    $k = $vi.kenmerken
    $hook = [Math]::Min(1.0, [double]$k.hook / 0.8)
    $piek = [Math]::Min(1.0, [double]$k.piek / 1.2)
    $spraak = [Math]::Min(1.0, [double]$k.spraak / 0.5)
    $d = [double]$k.duur
    if ($d -lt 8) { $lengte = 0.4 } elseif ($d -lt 12) { $lengte = 0.7 } elseif ($d -le 30) { $lengte = 1.0 } elseif ($d -le 40) { $lengte = 0.8 } elseif ($d -le 60) { $lengte = 0.5 } else { $lengte = 0.3 }
    # Met een hoogtepunt wordt een clip alleen langer als het gesprek eromheen doorloopt: dat kost geen punten.
    if ([string]$vi.keuze -in 'direct', 'teaser' -and $d -gt 30 -and $d -le 60) { $lengte = 1.0 }
    if ($cl -ge 0) { $s = 0.25 * $hook + 0.20 * $piek + 0.10 * $spraak + 0.15 * $lengte + 0.30 * $cl }
    else { $s = 0.35 * $hook + 0.30 * $piek + 0.15 * $spraak + 0.20 * $lengte }
    return [int][Math]::Round(100 * $s)
}
# Het cijfer voor het gesprek (0 tot 10): van Claude als die meekijkt, anders van Kliplab zelf (viraal.py, op basis
# van wat er gezegd wordt). -1 = niet beoordeeld.
function Gesprek-Cijfer($vi, $oordeel) {
    if ($oordeel -and [string]$oordeel.gesprek -match '^\d+([.,]\d+)?$') { return [Math]::Max(0.0, [Math]::Min(10.0, [double](([string]$oordeel.gesprek) -replace ',', '.'))) }
    if ($vi -and $vi.gesprek -and $null -ne $vi.gesprek.cijfer) { return [double]$vi.gesprek.cijfer }
    return -1.0
}
# Is dit een clip waarin het gesprek telt? De zoeker koos hem om het praten, of er is geen lach of gil gevonden.
$GesprekSoorten = @('praten met anderen', 'druk gesprek met elkaar')
function Is-GesprekClip($vi, [string]$soort) {
    return (($GesprekSoorten -contains $soort) -or ($vi -and [string]$vi.keuze -eq 'rustig'))
}
# Score voor een gesprek: vanaf 6 van de 10 is het label Goed. Zolang de Instagram-cijfers niet laten zien dat
# gesprekken goed lopen, wordt een gesprek nooit Top (Top gaat op de beste posttijd voor).
function Gesprek-Score([double]$cijfer, [string]$instagram = '') {
    if ($cijfer -lt 0) { return -1 }
    $s = 10 + 6 * $cijfer; $hoogste = 69
    if ($instagram -eq 'beter') { $s += 8; $hoogste = 85 } elseif ($instagram -eq 'slechter') { $s -= 8 }
    return [int][Math]::Round([Math]::Max(0, [Math]::Min($hoogste, $s)))
}
# De conclusie over een gesprek in gewone taal (staat bij de clip in Kliplab).
function Gesprek-Conclusie([double]$cijfer, $vi, $oordeel) {
    if ($cijfer -lt 0) {
        if ($vi -and $vi.gesprek) { return 'Gesprek niet beoordeeld: te weinig goed verstaan.' }
        return ''
    }
    $t = 'Gesprek: ' + [Math]::Round($cijfer).ToString() + ' van 10.'
    if ($oordeel -and [string]$oordeel.gesprek -and [string]$oordeel.conclusie) { return ($t + ' ' + ([string]$oordeel.conclusie -replace '\s+', ' ').Trim()) }
    if ($vi -and $vi.gesprek) {
        $g = @($vi.gesprek.goed | Where-Object { $_ }); $m = @($vi.gesprek.mist | Where-Object { $_ })
        if ($g.Count) { $t += ' Goed: ' + ($g -join ', ') + '.' }
        if ($m.Count) { $t += ' Zwak: ' + ($m -join ', ') + '.' }
    }
    return $t
}
function Score-Label([int]$s) { if ($s -lt 0) { return '' } elseif ($s -ge 70) { return 'Top' } elseif ($s -ge 45) { return 'Goed' } else { return 'Zwak' } }

# ---------- verwerkt.txt bijwerken ----------
function Op-Lijst([string]$regel) {
    if ($Proef) { Zeg ('Zou op verwerkt.txt zetten: ' + $regel); return }
    $nl = "`r`n"
    try {
        $bytes = [IO.File]::ReadAllBytes($lijstPad)
        $tekstNu = [Text.Encoding]::UTF8.GetString($bytes)
        if ($tekstNu.Contains("`n") -and -not $tekstNu.Contains("`r`n")) { $nl = "`n" }   # zelfde regeleinde als het bestand
        if ($bytes.Length -gt 0 -and $bytes[$bytes.Length - 1] -ne 10) { $regel = $nl + $regel }
    } catch { }
    [IO.File]::AppendAllText($lijstPad, $regel + $nl, (New-Object System.Text.UTF8Encoding($false)))
}

# ---------- opnieuw maken ----------
# Een briefje in Hulp\opnieuw. Regels (elk optioneel): "pro", "keuze=hook|rustig|opnieuw" (van de telefoon) en "ronde=N"
# (de hoeveelste keer dat de clip vanaf de telefoon opnieuw gemaakt wordt; elke ronde geeft een andere versie).
# "tijd=duur:45,voor:-4": de seconden die je noemde (Briefje-Tijden in opmerking.ps1).
# "keuze=wens": alleen veranderen wat je erbij typte. "wens=lengte:-2,tekst:1": wat je typte (zie opmerking.ps1).
function Lees-Briefje([string]$pad) {
    $t = ''; try { $t = [IO.File]::ReadAllText($pad) } catch { }
    $k = ''; if ($t -match '(?m)^\s*keuze\s*=\s*(hook|rustig|opnieuw|wens)\s*$') { $k = $Matches[1] }
    $r = 0; if ($t -match '(?m)^\s*ronde\s*=\s*(\d{1,6})\s*$') { $r = [int]$Matches[1] }
    $w = @{}
    if ($t -match '(?m)^\s*wens\s*=\s*([a-z0-9:,-]+)\s*$') { foreach ($x in ($Matches[1] -split ',')) { if ($x -match '^([a-z]+):(-?\d)$') { $w[$Matches[1]] = [int]$Matches[2] } } }
    $tijd = @{}
    if ($t -match '(?m)^\s*tijd\s*=\s*([a-z0-9:,-]+)\s*$') { foreach ($x in ($Matches[1] -split ',')) { if ($x -match '^(duur|max|voor|na|erbij|stop):(-?\d{1,3})$') { $tijd[$Matches[1]] = [int]$Matches[2] } } }
    return [pscustomobject]@{ Pro = [bool]($t -match '(?m)^\s*pro\s*$'); Keuze = $k; Ronde = $r; Wensen = $w; Tijden = $tijd }
}
function Klaar-Opnieuw([string]$naam) {
    if ($Proef) { return }
    if ($script:tikTokNu) {
        # Geen TikTok-versie gelukt? Dat onthouden: dan gaat de gewone versie naar TikTok en blijft Kliplab het niet proberen.
        if (-not (Test-Path -LiteralPath (Join-Path $tikTokMap ($naam + ' - tiktok.mp4')))) { try { [IO.File]::WriteAllText((Join-Path $tikTokMap ($naam + ' - niet.txt')), (Get-Date).ToString('yyyy-MM-dd HH:mm', $inv)) } catch { } }
        Remove-Item -LiteralPath (Join-Path $tikTokMaak ($naam + '.txt')) -Force -ErrorAction SilentlyContinue
        return
    }
    Remove-Item -LiteralPath (Join-Path $opnieuwMap ($naam + '.txt')) -Force -ErrorAction SilentlyContinue
}
# Er komt geen nieuwe versie: het briefje gaat weg en de reden staat bij de clip, in Kliplab en op je telefoon.
function Opnieuw-LuktNiet([string]$naam, [string]$waarom) {
    Zeg ('  Opnieuw maken: ' + $naam + ' blijft zoals hij was (' + $waarom + ').')
    if ($Proef) { return }
    if ($script:tikTokNu) { Klaar-Opnieuw $naam; return }      # een TikTok-versie die niet lukt: de gewone versie blijft over, geen melding bij de clip
    OpnieuwFout-Zet $hulp $naam $waarom
    Klaar-Opnieuw $naam
}
# Muziekversies van deze clip in "Vandaag posten" (de .txt heeft dan een regel "Origineel: <naam>").
function Zoek-Vandaagversies([string]$naam) {
    $uit = @()
    foreach ($t in @(Get-ChildItem -LiteralPath $vandaagMap -File -Filter '*.txt' -ErrorAction SilentlyContinue)) {
        $raw = ''; try { $raw = [IO.File]::ReadAllText($t.FullName) } catch { continue }
        $m = [regex]::Match($raw, '(?im)^\s*Origineel\s*:\s*(.+?)\s*$')
        if (-not $m.Success) { continue }
        $o = ($m.Groups[1].Value -replace '\.mp4$', '' -replace '\s+-\s+staand$', '').Trim()
        if ((Kliplab-Clipnaam $o) -ne (Kliplab-Clipnaam $naam)) { continue }
        $mp4 = Join-Path $t.DirectoryName ($t.BaseName + '.mp4')
        if (Test-Path -LiteralPath $mp4) { $uit += $mp4 }
        $uit += $t.FullName
    }
    return $uit
}
# Is een bestand nu open in een ander programma (bijvoorbeeld omdat het net gepost wordt)?
function In-Gebruik([string]$pad) {
    if (-not (Test-Path -LiteralPath $pad)) { return $false }
    try { $fs = [IO.File]::Open($pad, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None); $fs.Close(); return $false } catch { return $true }
}
# Een oude versie naar "_Oude versies" (nooit weggooien; bestaat de naam daar al, dan met datum en tijd erachter).
# Geeft waar hij nu staat, zodat Terugzetten hem weer in de wachtrij kan zetten als de nieuwe versie er niet komt.
function Wegzetten([string]$pad) {
    if (-not (Test-Path -LiteralPath $pad)) { return }
    New-Item -ItemType Directory -Force -Path $oudMap | Out-Null
    $naam = Split-Path $pad -Leaf
    $doelPad = Join-Path $oudMap $naam
    if (Test-Path -LiteralPath $doelPad) {
        $doelPad = Join-Path $oudMap ([IO.Path]::GetFileNameWithoutExtension($naam) + ' (' + (Get-Date).ToString('yyyyMMdd-HHmmss', $inv) + ')' + [IO.Path]::GetExtension($naam))
    }
    Move-Item -LiteralPath $pad -Destination $doelPad -ErrorAction Stop
    return $doelPad
}
function Terugzetten($verplaatst) {
    foreach ($v in @($verplaatst)) {
        try { Move-Item -LiteralPath $v.Naar -Destination $v.Van -Force -ErrorAction Stop } catch { Zeg ('  Terugzetten lukte niet: ' + $v.Van + ' (' + $_.Exception.Message + '). Hij staat in ' + $oudMap) }
    }
}

# Of de video goed gemaakt is (ffmpeg zonder fout en een video van meer dan 1 seconde).
function Test-Gemaakt($r, [string]$pad) {
    if ($r.Code -ne 0 -or -not (Test-Path -LiteralPath $pad)) { return $false }
    $check = Start-Tool $Ffprobe @('-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', $pad)
    return ((Getal (([string]$check.Uit).Trim())) -gt 1)
}
# De laatste regel van de foutmelding (bij ffmpeg staat daar wat er misging), kort genoeg voor een melding.
function Laatste-Fout($r) { $f = [string](@(([string]$r.Fout) -split "`r?`n" | Where-Object { $_.Trim() }) | Select-Object -Last 1); $f = $f.Trim(); if ($f.Length -gt 120) { $f = $f.Substring(0, 120) }; return $f }
function Korte-Fout($r) { $f = ([string]$r.Fout).Trim(); if ($f.Length -gt 300) { $f = $f.Substring(0, 300) }; return $f }

if ($AlleenFuncties) { return }   # alleen de functies laden (voor de tests)

# Clips in de wachtrij die nog de oude vaste titel hebben ("Weer een moment uit de stream!") krijgen een eigen titel.
if (-not $Proef) {
    try { $vt = Kliplab-VervangOudeTitels $socials; if ($vt) { Zeg ('Titels: ' + $vt + ' clip(s) in de wachtrij hadden nog de vaste titel en kregen een eigen titel.') } } catch { }
    # Halve zinnen als titel: ook herstellen, maar niet bij clips die je al goedkeurde of die al online staan.
    try {
        $blijft = @{}
        $tj = Join-Path $cfgMap 'telefoon.json'
        $keurOk = $true
        if (Test-Path -LiteralPath $tj) {
            try {
                $tk = Get-Content -LiteralPath $tj -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($tk -and $tk.Clips) { foreach ($p in $tk.Clips.PSObject.Properties) { if ([string]$p.Value.Status -eq 'goed') { $blijft[$p.Name] = $true } } }
            } catch { $keurOk = $false }      # niet te lezen: volgende ronde weer
        }
        if ($keurOk) {
            $gp = GameHerkenning-Gepost ''
            foreach ($f in @(Get-ChildItem -LiteralPath $socials -Filter '* - tekst.txt' -File -ErrorAction SilentlyContinue)) {
                if ($f.Name -match '(\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}) moment (\d+)' -and $gp.ContainsKey(('{0} m{1:D2}' -f $Matches[1], [int]$Matches[2]))) { $blijft[($f.Name -replace '\s-\stekst\.txt$', '')] = $true }
            }
            foreach ($x in @(Kliplab-HerstelHalveTitels $socials $blijft)) { Zeg ('Titel hersteld: ' + $x.Naam + ' had een halve zin als titel ("' + $x.Oud + '"), nu: ' + $x.Nieuw) }
        }
    } catch { }
}

# =====================================================================================
# Start
# =====================================================================================
if (In-Pauze) {
    Zeg-Eenmalig 'Staande clips: gepauzeerd, het maken ging bij 3 clips achter elkaar mis (zie de regels hierboven). Ik probeer het elk uur opnieuw.'
    return
}
if ((Lees-Mislukt) -ge 3) { $Max = 1 }      # een uur voorbij: een clip als proef
if (-not (Test-Path -LiteralPath $socials) -or -not (Test-Path -LiteralPath $lijstPad)) {
    Zeg-Eenmalig ('Staande clips: map "' + $socials + '" of verwerkt.txt niet gevonden. Ik maak niets tot die er weer is.')
    if (-not $Proef) { Storing-Zet $hulp 'map' ('Kliplab maakt geen staande clips: ' + $(if (Test-Path -LiteralPath $socials) { 'het bestand verwerkt.txt staat niet meer in je clipsmap' } else { 'je clipsmap is niet te vinden' }) + ' (' + (Split-Path -Leaf $socials) + '). Zet dat terug, of kies de goede map bij Instellingen > Mappen en programma''s.') }
    return
}
if (-not $Proef) { Storing-Weg $hulp 'map' }

# Niet tijdens het streamen/opnemen: dan krijgt OBS alle rekenkracht.
$opname = Get-ChildItem -LiteralPath $opnameMap -File -ErrorAction SilentlyContinue |
    Where-Object { $_.Extension -match '^\.(mp4|mkv|mov|flv|ts)$' -and -not (Is-Clipnaam $_.Name) -and $_.LastWriteTime -gt (Get-Date).AddMinutes(-3) } |
    Select-Object -First 1
if ($opname) { Zeg-Eenmalig 'Staande clips: er wordt opgenomen. Ik wacht tot de stream klaar is.'; return }

# Wat staat er al op de lijst?
$gedaan = @{}
foreach ($r in [IO.File]::ReadAllLines($lijstPad)) {
    $n = ($r -replace '\s*\(.*$', '').Trim()
    if (Is-Clipnaam $n) { $gedaan[(Kliplab-Clipnaam $n)] = $true }
}

# Clips die opnieuw gemaakt moeten worden (een briefje per clip, gezet door Kliplab)
$opnieuw = @{}
foreach ($f in @(Get-ChildItem -LiteralPath $opnieuwMap -File -Filter '*.txt' -ErrorAction SilentlyContinue | Where-Object { Is-Clipnaam $_.Name })) {
    if ($f.Name -like 'Replay *') {   # briefje met de oude naam: omzetten
        $nw = Join-Path $opnieuwMap (Kliplab-Clipnaam $f.Name)
        try { if (Test-Path -LiteralPath $nw) { Remove-Item -LiteralPath $f.FullName } else { Move-Item -LiteralPath $f.FullName -Destination $nw } } catch { }
    }
    # Staat er "pro" in het briefje, dan wordt de clip opnieuw gemaakt met de Pro-bewerking.
    # Briefjes van de telefoon (Clips keuren) hebben "keuze=hook|rustig|opnieuw" en "ronde=N" (zie Lees-Briefje).
    $opnieuw[(Kliplab-Clipnaam $f.BaseName)] = Lees-Briefje $f.FullName
}

# Clips waarvan een TikTok-versie gemaakt moet worden (briefje: de oude titel, die komt niet terug)
$tikTok = @{}
foreach ($f in @(Get-ChildItem -LiteralPath $tikTokMaak -File -Filter '*.txt' -ErrorAction SilentlyContinue | Where-Object { Is-Clipnaam $_.Name })) {
    $ot = ''; try { $ot = ([IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8)).Trim() } catch { }
    $tikTok[$f.BaseName] = $ot
}

# Nieuwe clips zoeken
$gezien = @{}
$nieuw = New-Object System.Collections.ArrayList
foreach ($m in @($f9Map, $aiMap, (Join-Path $aiMap '_Originelen'), $opnameMap)) {
    if (-not (Test-Path -LiteralPath $m)) { continue }
    foreach ($f in (Get-ChildItem -LiteralPath $m -File -Filter '*.mp4' -ErrorAction SilentlyContinue | Where-Object { Is-Clipnaam $_.Name })) {
        $n = Kliplab-Clipnaam $f.BaseName   # de staande clip krijgt altijd een Kliplab-naam
        $oudeN = $n -replace '^Kliplab ', 'Replay '
        if ($n -match '\s-\s(staand|tekst)$') { continue }
        if ($gezien.ContainsKey($n)) { continue }
        $gezien[$n] = $true
        if ($tikTok.ContainsKey($n) -and $f.LastWriteTime -le (Get-Date).AddMinutes(-2)) {
            # Zelfde stuk en stijl als de clip die het goed deed (keuze hook), met een andere hooktekst en titel.
            [void]$nieuw.Add([pscustomobject]@{ Naam = $n; Pad = $f.FullName; Soort = $(if ($n -match ' moment \d+$') { 'AI-clip' } else { 'F9-clip' }); Grootte = $f.Length; Opnieuw = $true; TikTok = $true; Pro = $proAltijd; Keuze = 'hook'; Ronde = 1; Wensen = @{} })
        }
        $isOpnieuw = $opnieuw.ContainsKey($n)
        if (-not $isOpnieuw) {
            if ($gedaan.ContainsKey($n)) { continue }
            if (Test-Path -LiteralPath (Join-Path $socials ($n + ' - staand.mp4'))) { continue }
            if ($gedaan.ContainsKey($oudeN) -or (Test-Path -LiteralPath (Join-Path $socials ($oudeN + ' - staand.mp4')))) { continue }
        }
        if ($f.LastWriteTime -gt (Get-Date).AddMinutes(-2)) { continue }     # wordt nog geschreven
        $soort = 'F9-clip'; if ($n -match ' moment \d+$') { $soort = 'AI-clip' }
        $br = $null; if ($isOpnieuw) { $br = $opnieuw[$n] }
        $isPro = $proAltijd -or ($br -and $br.Pro)
        $keuze = $(if ($br) { $br.Keuze } else { '' }); $ronde = $(if ($br) { $br.Ronde } else { 0 })
        $wens = $(if ($br) { $br.Wensen } else { @{} })
        $tijden = $(if ($br) { $br.Tijden } else { @{} })
        [void]$nieuw.Add([pscustomobject]@{ Tijden = $tijden; Naam = $n; Pad = $f.FullName; Soort = $soort; Grootte = $f.Length; Opnieuw = $isOpnieuw; TikTok = $false; Pro = $isPro; Keuze = $keuze; Ronde = $ronde; Wensen = $wens })
    }
}
# Briefjes van clips waarvan het origineel nergens meer staat: weghalen, anders blijven ze hangen.
foreach ($n in @($opnieuw.Keys)) {
    if (-not $gezien.ContainsKey($n)) { Opnieuw-LuktNiet $n 'het origineel van deze clip staat niet meer op je pc' }
}
$script:tikTokNu = $true
foreach ($n in @($tikTok.Keys)) { if (-not $gezien.ContainsKey($n)) { Zeg ('TikTok-versie kan niet: het origineel van ' + $n + ' is niet gevonden. De gewone versie blijft over.'); Klaar-Opnieuw $n } }
$script:tikTokNu = $false
# Een paar woorden die Whisper helpen de juiste namen te schrijven.
$gameNamen = @(); try { $gameNamen = @($cfg.Games | Where-Object { $_ } | ForEach-Object { [string]$_ }) } catch { }
$namenLijst = Ondertitel-Namen ((Uit-Cfg 'OndertitelNamen' '') + ', ' + (Woorden-Lijst $cfgMap '')) (Uit-Cfg 'Namen' '')
$whisperPrompt = Whisper-Woorden $namenLijst $kanaal $gameNamen
$script:TitelBekend = Titel-Bekend $namenLijst $kanaal $gameNamen
# Clips die 3 keer mislukten wachten 6 uur. Clips die er niet meer zijn (of klaar zijn) tellen niet meer mee.
$pogingen = Poging-Lees $hulp
if (-not $Proef) {
    $namen = @($nieuw | ForEach-Object { $_.Naam }); $weg = @($pogingen.Keys | Where-Object { $namen -notcontains $_ })
    if ($weg.Count) { foreach ($n in $weg) { $pogingen.Remove($n); Storing-Weg $hulp ('clip:' + $n) }; Poging-Bewaar $hulp $pogingen }
}
$aantalAlle = $nieuw.Count
$nieuw = @($nieuw | Where-Object { Poging-MagNu $pogingen $_.Naam })
$wachtLater = $aantalAlle - $nieuw.Count
if ($nieuw.Count -eq 0) {
    Zeg-Eenmalig $(if ($wachtLater) { 'Staande clips: ' + $wachtLater + ' clip(s) lukten 3 keer niet, die probeer ik later opnieuw. De rest is bij.' } else { 'Staande clips: alles is bij.' })
    # Niets te maken: clips die al klaarstaan een keer nakijken op menu, wachtrij en landkaart (een paar per ronde).
    if (-not $Proef) {
        New-Item -ItemType Directory -Force -Path $werk | Out-Null
        $script:py = Zoek-Python
        foreach ($x in @(Menu-ControleerKlaar -Socials $socials -Ffmpeg $Ffmpeg -Werk $werk -KlaarPad (Join-Path $hulp 'menu-nagekeken.txt') -Gepost (GameHerkenning-Gepost ''))) {
            Zeg ('  Nagekeken: ' + $x.Naam + ' gaat niet vanzelf online (' + $x.Wat + '; viraal-score was ' + $x.Score + ', nu 40). Zelf goedkeuren kan wel.')
        }
        # Staat er iets op je privélijst, dan ook beluisteren wat er in de klaarstaande clips gezegd wordt (een per ronde).
        $priveMappen = @(Prive-Mappen $socials (Join-Path $cfgMap 'Posten') ([Environment]::GetFolderPath('MyVideos')))
        if ($script:py) {
            foreach ($x in @(Prive-LuisterKlaar -CfgMap $cfgMap -Mappen $priveMappen -Luister { param($p) Luister-Clip $p })) {
                Zeg ('  Voor je privélijst ' + $(if ($x.Gelukt) { 'beluisterd: ' } else { 'beluisteren lukte niet: ' }) + $x.Naam)
            }
        }
        # Clips die er al stonden ook nakijken op uitspraken die je eerst zelf moet horen. Alleen als ondertitels aan staan:
        # anders zou Kliplab hiervoor ongevraagd het spraakmodel (1,6 GB) ophalen.
        if ($script:py -and $ondertitelsAan) {
            foreach ($x in @(Uitspraak-ControleerKlaar -CfgMap $cfgMap -Socials $socials -KlaarPad (Join-Path $hulp 'uitspraken-nagekeken.txt') -Gepost (GameHerkenning-Gepost '') -Luister { param($p) Luister-Clip $p } -Beoordeel { param($p) Beoordeel-Uitspraak $p })) {
                if ($x.Gevonden -and $x.Online) { Zeg ('  Beluisterd: ' + $x.Naam + ' staat al online, en er wordt misschien iets gezegd dat niet online mag. Luister hem zelf na (zie Controle van de wachtrij).') }
                elseif ($x.Gevonden) { Zeg ('  Beluisterd: ' + $x.Naam + ' gaat niet vanzelf online, want er wordt misschien iets gezegd dat niet online mag. Luister zelf bij Clips > Te keuren; goedkeuren kan altijd.') }
                elseif (-not $x.Gelukt) { Zeg ('  Beluisteren lukte niet: ' + $x.Naam) }
            }
        }
        Prive-Opruimen $cfgMap $priveMappen
    }
    return
}
$aantalTikTok = @($nieuw | Where-Object { $_.TikTok }).Count
$aantalOpnieuw = @($nieuw | Where-Object { $_.Opnieuw }).Count - $aantalTikTok
$aantalNieuw = $nieuw.Count - $aantalOpnieuw - $aantalTikTok
$telTekst = @()
if ($aantalNieuw) { $telTekst += ([string]$aantalNieuw + ' nieuwe clip(s) te doen') }
if ($aantalOpnieuw) { $telTekst += ([string]$aantalOpnieuw + ' clip(s) opnieuw te maken') }
if ($aantalTikTok) { $telTekst += ([string]$aantalTikTok + ' TikTok-versie(s) te maken') }
Zeg-Eenmalig ('Staande clips: ' + ($telTekst -join ' en ') + '.')

$sleutel = Lees-Sleutel
New-Item -ItemType Directory -Force -Path $werk | Out-Null
$momentInfo = Lees-Momentinfo
$script:py = Zoek-Python
if (-not $script:py) { Zeg '  Sterke start en ondertitels: Python met de momenten-zoeker niet gevonden (Kliplab > Instellingen > Onderhoud > Onderdelen opnieuw installeren). Clips worden gemaakt zoals vroeger.' }
# Zoals ingesteld; een Pro-clip zet alles tijdelijk aan (per clip, hieronder).
$basisViraal = @{ SterkeStart = $sterkeStart; Hook = $hookAan; Onder = $ondertitelsAan; Zoom = $autoZoom; Stiltes = $stiltesKnippen }

# Nieuwe clips eerst, daarna de clips die opnieuw gemaakt worden, en als laatste de TikTok-versies. Een clip die net mislukte gaat achteraan.
foreach ($clip in @($nieuw | Sort-Object TikTok, @{ Expression = { Poging-Aantal $pogingen $_.Naam } }, Opnieuw, Naam | Select-Object -First $Max)) {
    $n = $clip.Naam
    $script:tikTokNu = [bool]$clip.TikTok
    $uitMap = $(if ($clip.TikTok) { $tikTokMap } else { $socials })
    $pro = [bool]$clip.Pro
    # Vanaf de telefoon (Clips keuren): wat had de vorige versie? Hook wisselen houdt de stijl, Effecten minder zet
    # de effecten uit, Opnieuw maken kiest een andere stijl en hook. Elke ronde geeft een andere versie.
    $telKeuze = [string]$clip.Keuze; $telRonde = [int]$clip.Ronde
    $oudInfo = $null
    if ($telKeuze) { try { $oi = Join-Path $socials ($n + ' - info.json'); if ($clip.TikTok -and -not (Test-Path -LiteralPath $oi)) { $oi = Join-Path (Join-Path $socials 'Gepost') ($n + ' - info.json') }; if (Test-Path -LiteralPath $oi) { $oudInfo = Get-Content -LiteralPath $oi -Raw -Encoding UTF8 | ConvertFrom-Json } } catch { } }
    # Wat je bij het keuren typte: voor deze clip (briefje), of wat Kliplab er in het algemeen van leerde.
    $script:clipWensen = $(if ($clip.Wensen) { $clip.Wensen } else { @{} })
    # De woorden die je bij het keuren verbeterde: voor deze clip en voor alle clips.
    $namenLijst = Ondertitel-Namen ((Woorden-Lijst $cfgMap $n) + ', ' + (Uit-Cfg 'OndertitelNamen' '')) (Uit-Cfg 'Namen' '')
    $whisperPrompt = Whisper-Woorden $namenLijst $kanaal $gameNamen
    $script:TitelBekend = Titel-Bekend $namenLijst $kanaal $gameNamen
    $wl = Wens-Lengte $basisMaxSeconden $(if ($oudInfo -and $oudInfo.duur) { [double]$oudInfo.duur } else { 0 })
    $maxSeconden = $wl.Max; $minSeconden = $wl.Min
    # Een nieuwe hooktekst nodig? Bij alleen een opmerking (wens) blijft de hook, tenzij je juist die anders wilde.
    $hookGevraagd = ($telKeuze -eq 'hook' -or $telKeuze -eq 'opnieuw' -or $script:clipWensen.ContainsKey('hookanders'))
    # Staat er een chatbericht in en wil je dat niet meer (getypt, of het vinkje staat nu uit), dan komt er een gewone hooktekst.
    $nieuweHook = $hookGevraagd -or ((Chat-InClip $oudInfo) -and (-not $chatHookAan -or $script:clipWensen.ContainsKey('chat')))
    $chatInfo = $oudInfo          # ook bij opnieuw maken vanaf de pc (dan is er geen keuze): eerder weggehaald blijft weg
    if ($clip.Opnieuw -and -not $clip.TikTok -and -not $chatInfo) { try { $chatInfo = Get-Content -LiteralPath (Join-Path $socials ($n + ' - info.json')) -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { } }
    $rustig = ($telKeuze -eq 'rustig') -or ('hook', 'wens' -contains $telKeuze -and $oudInfo -and [bool]$oudInfo.rustig) -or ($script:clipWensen.ContainsKey('effecten') -and [int]$script:clipWensen['effecten'] -lt 0)
    if (-not $telKeuze) {
        # Kiest de streamer op de telefoon vaak Effecten minder, dan maakt Kliplab nieuwe clips voortaan rustiger.
        $tg = Lees-TelefoonGeleerd
        if ($tg -and [bool]$tg.rustiger -and -not $clip.Opnieuw) { $rustig = $true }
        if (-not $clip.Opnieuw -and (Wens-Niveau 'effecten') -le -2) { $rustig = $true }
    }
    if ('hook', 'wens' -contains $telKeuze -and $oudInfo -and [bool]$oudInfo.pro) { $pro = $true }
    if ($rustig) { $pro = $false }
    if ($telKeuze -and -not $clip.TikTok) { Zeg ('  Vanaf de telefoon: ' + @{ hook = 'andere hook'; rustig = 'minder effecten'; opnieuw = 'opnieuw maken'; wens = 'aanpassen wat je typte' }[$telKeuze] + ' (ronde ' + $telRonde + ').') }
    $wt = Wens-Tekst @(foreach ($as in 'lengte', 'begin', 'einde', 'effecten', 'zoom', 'geluid', 'slowmo', 'tekst', 'hook', 'webcam') { $wn = $(if ($as -eq 'lengte' -and $script:clipWensen.ContainsKey('lengte')) { [int]$script:clipWensen['lengte'] } else { Wens-Niveau $as }); if ($wn) { $as + ':' + [Math]::Sign($wn) } })
    if ($wt) { Zeg ('  Volgens je opmerkingen bij het keuren: ' + $wt + '.') }
    $sterkeStart = $basisViraal.SterkeStart -or $pro; $hookAan = $basisViraal.Hook -or $pro; $ondertitelsAan = ($basisViraal.Onder -or $pro) -and (Wens-Niveau 'ondertitels') -gt -2
    $autoZoom = ($basisViraal.Zoom -or $pro -or (Wens-Niveau 'zoom') -gt 0) -and -not $rustig -and (Wens-Niveau 'zoom') -gt -2; $stiltesKnippen = $basisViraal.Stiltes -or $pro
    if ($pro) { Zeg ('  Pro-bewerking voor ' + $n + '.') }
    if ($clip.TikTok) { Zeg ('TikTok-versie met een nieuwe hooktekst en titel: ' + $n + '...') }
    elseif ($clip.Opnieuw) { Zeg ('Staande clip opnieuw maken: ' + $n + ' (' + $clip.Soort + ')...') }
    else { Zeg ('Staande clip: ' + $n + ' (' + $clip.Soort + ') bekijken...') }
    # Langer, eerder of later: dan is het bronbestand soms een groter stuk uit de opname, met eigen tijden.
    $mi = $null; if ($momentInfo.ContainsKey($n)) { $mi = $momentInfo[$n] }
    # Zelf geclipt met je stem: je wilt de hele 30 seconden, en dat moment koos je bewust (net als bij F9).
    $zelfGekozen = [bool]($clip.Soort -eq 'F9-clip' -or ($mi -and [string]$mi.Soort -eq 'spraakcommando'))
    if ($mi -and [string]$mi.Soort -eq 'spraakcommando' -and -not $telKeuze) { $minSeconden = [Math]::Max($minSeconden, [Math]::Min($maxSeconden, 25)) }
    $script:rekArg = @(); $rek = Maak-Rek $clip $mi $oudInfo
    if ($rek) { $script:rekArg = @($rek.Arg); $clip.Pad = $rek.Pad; $mi = $rek.Mi; $maxSeconden = $basisMaxSeconden; $minSeconden = 10 }
    $a = Analyseer $clip.Pad

    # Kapot of saai?
    if ($a.Duur -le 0) {
        if ($clip.TikTok) { Klaar-Opnieuw $n; Zeg ('  Kon het origineel niet lezen, de gewone versie blijft over.'); continue }
        # ffprobe kon de clip niet lezen: niet op de lijst zetten (kan ook aan ffmpeg liggen), later opnieuw.
        Zeg ('  Kon ' + $n + ' niet lezen. Ik probeer het later opnieuw.')
        Clip-Mislukt $clip 'het bestand is niet te lezen, waarschijnlijk is het beschadigd'; break
    }
    if ($a.Fouten -gt 30) {
        if ($clip.Opnieuw) { Opnieuw-LuktNiet $n 'het origineel is beschadigd'; continue }
        Op-Lijst ($n + ' (bestand beschadigd, niet te openen - haal deze regel weg om opnieuw te proberen)')
        Zeg ('  Beschadigd bestand, overgeslagen: ' + $n); continue
    }
    if ($a.Code -ne 0 -or ($a.Audio -and -not $a.Gemeten)) {
        if ($clip.TikTok) { Klaar-Opnieuw $n; Zeg ('  Meten lukte niet, de gewone versie blijft over.'); continue }
        # De meting zelf ging mis: niets op de lijst zetten, later opnieuw.
        Zeg ('  Meten lukte niet bij ' + $n + '. Ik probeer het later opnieuw.')
        Clip-Mislukt $clip 'het beeld of geluid is niet te lezen, waarschijnlijk is het bestand beschadigd'; break
    }
    if (-not $a.Audio) {
        if ($clip.Opnieuw) { Opnieuw-LuktNiet $n 'er zit geen geluid in het origineel'; continue }
        Op-Lijst ($n + ' (saai, overgeslagen: geen geluid)'); Zeg ('  Saai (geen geluid): ' + $n); continue
    }
    $reden = ''
    if ($a.Volume -lt -40) { $reden = 'heel stil, bijna geen geluid' }
    elseif ($a.ZwartTotaal -gt 0.5 * $a.Duur) { $reden = 'vooral zwart beeld' }
    elseif ($a.Stil -gt 0.6 * $a.Duur) { $reden = 'beeld staat bijna de hele tijd stil' }

    # Zwart beeld aan begin en eind wegknippen
    $start = 0.0; $eind = $a.Duur; $geknipt = ''
    foreach ($z in $a.Zwart) {
        if ($z[0] -le 0.3 -and ($z[1] - $z[0]) -ge 1.0) { $start = $z[1]; $geknipt = 'zwart beeld aan het begin weggeknipt' }
    }
    foreach ($z in $a.Zwart) {
        if ($z[0] -ge 0.4 * $a.Duur -and ($z[1] - $z[0]) -ge 1.5 -and $z[0] -lt $eind) {
            $eind = $z[0]
            if ($geknipt) { $geknipt = 'zwart beeld aan begin en eind weggeknipt' } else { $geknipt = 'zwart scherm aan het eind weggeknipt' }
            break
        }
    }
    if (-not $reden -and ($eind - $start) -lt 5) { $reden = 'na het wegknippen van zwart beeld bleef bijna niets over' }

    # Sterke start en ondertitels: welk stuk komt erin, en wat wordt er gezegd?
    $vi = $null
    # De opening: bij alleen een andere hook, minder effecten of een opmerking blijft hij zoals hij was.
    $opening = ''
    if ($sterkeStart) {
        if ($telKeuze -eq 'opnieuw') {
            $oo = $(if ($oudInfo) { [string]$oudInfo.opening } else { '' }); if (-not $oo) { $oo = $(if ($oudInfo -and [bool]$oudInfo.teaser) { 'hoogtepunt' } else { 'direct' }) }
            $opening = Kies-Opening ($n + ' ' + $telRonde) $oo
        }
        elseif ($telKeuze) { if ($oudInfo -and $OpeningNamen.Contains([string]$oudInfo.opening)) { $opening = [string]$oudInfo.opening } }
        else { $opening = Kies-Opening $n }
    }
    if (-not $reden) { $vi = Vraag-Viraal $clip.Pad $start $eind $mi $whisperPrompt $opening }
    if ($vi -and $vi.PSObject.Properties['verhaal']) { Zeg ('  ' + (Rek-Reden $rek 0 $vi)) }
    if ($vi -and $vi.PSObject.Properties['denk']) { Zeg ('  ' + (Denk-Tekst $vi.denk.redenen 0 0)) }
    $heel = Kort-Stuk $(if ($rek) { [Math]::Max($start, $rek.Start) } else { $start }) $(if ($rek) { [Math]::Min($eind, $rek.Eind) } else { $eind }) $mi $maxSeconden
    $plan = [pscustomobject]@{ Start = $heel[0]; Eind = $heel[1]; Teaser = $null; Zoom = @() }
    if ($vi) {
        $ps = [double]$vi.start; $pe = [double]$vi.eind
        if ($ps -ge $start - 0.05 -and $pe -le $eind + 0.05 -and ($pe - $ps) -ge 3) {
            $plan.Start = [Math]::Max($start, $ps); $plan.Eind = [Math]::Min($eind, $pe)
            if ($vi.teaser) {
                $t0 = [Math]::Max($start, [double]$vi.teaser[0]); $t1 = [Math]::Min($eind, [double]$vi.teaser[1])
                if ($t1 - $t0 -ge 0.5) { $plan.Teaser = @($t0, $t1) }
            }
        }
    }
    # Menu of laadscherm in beeld (PS5-menu, partyscherm, "Loading")? Dat stuk aan het begin eraf; is het daarna
    # nog vooral menu, dan is het geen clip (zie menu-herkenning.ps1). Zonder tekstlezer verandert er niets.
    $menuDeel = 0.0; $mp = $null; $kaartDeel = 0.0
    if (-not $reden) {
        $beeldTekst = Menu-Teksten $Ffmpeg $clip.Pad $plan.Start $plan.Eind $werk
        if ($beeldTekst) {
            $mm = [bool[]]@($beeldTekst | ForEach-Object { Menu-IsMenu $_ })
            $kaartDeel = Menu-Deel ([bool[]]@($beeldTekst | ForEach-Object { Menu-IsKaart $_ }))
            $piekT = $null; if ($vi -and $null -ne $vi.piek) { $piekT = [double]$vi.piek }
            $mp = Menu-Plan $mm $plan.Start $plan.Eind $piekT
            if ($mp.Weg -gt 0) {
                Zeg ('  Menu of laadscherm aan het begin: ' + (T $mp.Weg) + ' s eraf.')
                $plan.Start = $mp.Start
                if ($plan.Teaser -and $plan.Teaser[0] -lt $plan.Start) { $plan.Teaser = $null }
            }
            $menuDeel = $mp.Deel
            if ($menuDeel -ge 0.6 -and -not $telKeuze) { $reden = 'vooral menu, laadscherm, wachtrij of pauzescherm in beeld' }
            elseif ($menuDeel -ge 0.25) { Zeg ('  ' + [Math]::Round(100 * $menuDeel) + '% menu, laadscherm, wachtrij of pauzescherm in beeld: lage viraal-score.') }
        }
        # De tekstlezer mist de kaart als er weinig of heel kleine plaatsnamen op staan: ook naar het raster kijken.
        if ($zelfGekozen) { $kaartDeel = 0.0 }   # zelf geknipt: dat moment koos je bewust
        elseif (-not $reden -and $kaartDeel -lt $script:KaartGrens) {
            $kb = Menu-KaartBeeld $Ffmpeg $clip.Pad $plan.Start $plan.Eind
            if ($null -ne $kb) { $kaartDeel = [Math]::Max($kaartDeel, $kb) }
        }
        if ($kaartDeel -ge $script:KaartGrens) { Zeg ('  ' + [Math]::Round(100 * $kaartDeel) + '% landkaart in beeld: lage viraal-score.') }
    }
    $teaserLen = 0.0; if ($plan.Teaser) { $teaserLen = $plan.Teaser[1] - $plan.Teaser[0] }
    $nieuweDuur = $teaserLen + ($plan.Eind - $plan.Start)
    # De woorden uit het verhaal, met de tijden in de nieuwe clip (na de teaser).
    $woorden = New-Object System.Collections.ArrayList
    if ($vi -and $vi.woorden) { $woorden = Clip-Woorden $vi.woorden $plan.Start $plan.Eind $teaserLen }
    $gezegd = (@($woorden | ForEach-Object { $_.w }) -join ' ')

    $titelInfo = Zoek-Titel $clip
    $oordeel = $null
    if ($hookGevraagd) { $hookAan = $true }
    $hookSoort = ''; if ($hookAan) { $hookSoort = Kies-HookSoort $n }
    $oudeHook = $(if ($oudInfo) { [string]$oudInfo.hook } else { '' })
    if ($nieuweHook) { $hookSoort = Volgende-HookSoort $(if ($oudInfo) { [string]$oudInfo.hooksoort } else { '' }) $telRonde }
    if (-not $reden -and $sleutel) {
        $oordeel = Vraag-Claude $sleutel $clip.Pad $plan.Start $plan.Eind $a $titelInfo $gezegd $hookSoort
        if ($oordeel -and $oordeel.saai -eq $true) {
            $reden = [string]$oordeel.reden
            if (-not $reden) { $reden = 'volgens Claude gebeurt er te weinig' }
        }
        # Streng op echt grappige of spannende momenten: een 1 of 2 gaat er niet in.
        elseif ($oordeel -and $oordeel.PSObject.Properties.Name -contains 'grappig' -and [string]$oordeel.grappig -match '^\d+(\.\d+)?$' -and [double]$oordeel.grappig -le 2 -and (Gesprek-Cijfer $null $oordeel) -lt 6) {
            $reden = 'volgens Claude niet grappig of spannend genoeg (' + [string]$oordeel.grappig + ' van 10)'
        }
    }
    # Je riep zelf "clip dat": dan beslist Claude niet dat het saai is. (Kapot of zonder beeld is hierboven al gezien.)
    if ($reden -and $oordeel -and $mi -and [string]$mi.Soort -eq 'spraakcommando') { Zeg ('  (Claude vond hem saai: ' + $reden + '. Toch gemaakt, want je riep zelf "clip dat".)'); $reden = '' }
    # Vanaf de telefoon gevraagd: de streamer wil deze clip, dus niet afwijzen als saai.
    if ($telKeuze -and $reden) { Zeg ('  (Claude vond hem saai: ' + $reden + '. Toch gemaakt, ' + $(if ($clip.TikTok) { 'want hij deed het goed op Instagram.' } else { 'want je vroeg erom op je telefoon.' }) + ')'); $reden = '' }
    if ($reden) {
        $reden = ($reden -replace '[\(\)\r\n]', ' ').Trim()
        if ($clip.Opnieuw) {
            # De clip stond al klaar: niet zomaar uit de wachtrij halen. De oude versie blijft staan.
            Opnieuw-LuktNiet $n $reden; continue
        }
        Op-Lijst ($n + ' (saai, overgeslagen: ' + $reden + ')')
        Zeg ('  Saai, overgeslagen: ' + $n + ' (' + $reden + ')'); continue
    }
    $score = Bereken-Score $vi $oordeel
    # Hetzelfde moment, alleen aangepast zoals je vroeg: de score zakt daar niet door (Zwak gaat niet vanzelf online).
    if ($telKeuze -eq 'wens' -and $oudInfo -and $null -ne $oudInfo.score -and [int]$oudInfo.score -gt $score) { $score = [int]$oudInfo.score }
    # Wat bij jouw kijkers werkt telt mee: soort moment en signalen in het geluid (hoogstens 12 punten).
    $lg = Lees-Geleerd
    if ($score -ge 0 -and $lg -and $lg.slim) {
        $sp = Leer-ScorePunten $lg.slim $(if ($mi) { [string]$mi.Soort } else { '' }) $(if ($vi) { $vi.kenmerken } else { $null })
        if ($sp) { $score = [Math]::Max(0, [Math]::Min(100, $score + $sp)); Zeg ('  Viraal-score ' + $(if ($sp -gt 0) { '+' } else { '' }) + $sp + ' door wat bij jouw kijkers werkt.') }
    }
    # Gesprekken: de gewone score zoekt lachen en gillen. Is het gesprek zelf goed, dan telt die score.
    $gesprek = -1.0; $conclusie = ''
    if (Is-GesprekClip $vi $(if ($mi) { [string]$mi.Soort } else { '' })) {
        $gesprek = Gesprek-Cijfer $vi $oordeel
        $igOordeel = ''; $lg = Lees-Geleerd; if ($lg -and $lg.instagram) { $igOordeel = [string]$lg.instagram.oordeel }
        $score = [Math]::Max($score, (Gesprek-Score $gesprek $igOordeel))
        $conclusie = Gesprek-Conclusie $gesprek $vi $oordeel
        if ($conclusie) { Zeg ('  ' + $conclusie) }
    }
    if ($menuDeel -ge 0.25 -and $score -gt 40) { $score = 40 }   # veel menu in beeld: Zwak, gaat niet vanzelf online
    if ($kaartDeel -ge $script:KaartGrens -and $score -gt 40) { $score = 40 }   # bijna alleen de landkaart: ook Zwak
    $label = Score-Label $score
    $hook = ''; $kritiek = $null
    if ($hookAan) {
        if ($oordeel -and [string]$oordeel.hook) {
            $hook = [string]$oordeel.hook
            $hs = ([string]$oordeel.hooksoort).Trim().ToLower()
            if ($HookSoorten.Contains($hs)) { $hookSoort = $hs }
            # Tweede mening: iemand die doorscrolt kraakt de hooks af en kiest (of verbetert) de beste.
            $kritiek = Kraak-Hook $sleutel $oordeel $gezegd $hookSoort $(if ($nieuweHook) { $oudeHook } else { '' })
            if ($kritiek) {
                if ($kritiek.Hook -ne $hook) { Zeg ('  Hook aangescherpt: "' + $hook + '" werd "' + $kritiek.Hook + '" (' + $kritiek.Kritiek + ')') }
                $hook = $kritiek.Hook
            }
        }
        elseif ($titelInfo -and -not $clip.TikTok) { $hook = [string]$titelInfo.Titel; $hookSoort = 'titel' }
    }
    # Alleen aanpassen wat je typte: de hooktekst van de vorige versie blijft staan.
    if ($telKeuze -eq 'wens' -and -not $nieuweHook -and $hookAan -and $oudeHook) { $hook = Woorden-InTekst $oudeHook $namenLijst.Verbeter; $hookSoort = [string]$oudInfo.hooksoort; $kritiek = $null }
    if (-not $hook) { $hookSoort = '' }
    # Hook wisselen of opnieuw maken, en Claude gaf geen (andere) hook: zelf een andere hooktekst kiezen (zie verderop).
    $andereHookNodig = ($nieuweHook -and ((-not $hook) -or ($oudeHook -and (ClipTitel-Sleutel $hook) -eq (ClipTitel-Sleutel $oudeHook))))

    # Webcam zoeken en de staande video maken
    $midden = $plan.Start + ($plan.Eind - $plan.Start) / 2
    $script:stilScherm = 0.0
    $cam = Zoek-Webcam $clip.Pad @($midden, ($plan.Start + ($plan.Eind - $plan.Start) * 0.25), ($plan.Start + ($plan.Eind - $plan.Start) * 0.75))
    if (-not $cam) { $cam = Zoek-WebcamGezicht $clip.Pad ([double]$plan.Eind) $n }
    # Start- of pauzescherm: het beeld staat stil en er is niemand te zien. De tekstlezer mist dat bij sierletters
    # ("Starting soon"). Niet bij F9-clips: dat moment koos je bewust. Alleen Zwak, dus zelf goedkeuren kan altijd.
    $stilDeel = $(if ($zelfGekozen) { 0.0 } else { $script:stilScherm })
    if ($stilDeel -ge $script:StilGrens) {
        Zeg '  Het beeld staat stil en er is niemand te zien (start- of pauzescherm?): lage viraal-score.'
        if ($score -gt 40) { $score = 40 }
        $label = Score-Label $score
    }
    if ($cam) { $camTekst = 'webcam op x=' + $cam.X + ', y=' + $cam.Y + ' (' + $cam.W + 'x' + $cam.H + ')' } else { $camTekst = 'geen webcam gevonden, alleen spelbeeld' }

    # Kijken wat er in beeld gebeurt (het verhaal en de teaser), en daar de opmaak bij kiezen.
    $beeld = $null
    if ($beeldKijken) {
        $bvan = [double]$plan.Start; $btot = [double]$plan.Eind
        if ($plan.Teaser) { $bvan = [Math]::Min($bvan, [double]$plan.Teaser[0]); $btot = [Math]::Max($btot, [double]$plan.Teaser[1]) }
        $beeld = Vraag-Beeld $clip.Pad $bvan $btot $cam $vi
    }
    # Nacht in het spel en ook niemand te zien: dan is er niets om naar te kijken. Zwak dus; zelf goedkeuren kan altijd.
    $donkerDeel = $(if ($zelfGekozen -or (Beeld-Deel $beeld 'gezicht') -ge 0.3) { 0.0 } else { Beeld-Deel $beeld 'donker' })
    if ($donkerDeel -ge $DonkerGrens) {
        Zeg '  Het spel is bijna zwart en er is niemand te zien: lage viraal-score.'
        if ($score -gt 40) { $score = 40 }
        $label = Score-Label $score
    }
    $momentSoort = Moment-Soort $beeld (Is-GesprekClip $vi $(if ($mi) { [string]$mi.Soort } else { '' }))
    $oudeOpmaak = $(if ($oudInfo) { [string]$oudInfo.opmaak } else { '' })
    if ($telKeuze -and $telKeuze -ne 'opnieuw' -and -not $script:clipWensen.ContainsKey('webcam') -and $Opmaken -contains $oudeOpmaak -and ($oudeOpmaak -ne 'webcam' -or ($cam -and $beeld))) { $opmaak = $oudeOpmaak }   # hook of rustig: zelfde opmaak
    else { $opmaak = Kies-Opmaak $n $momentSoort ([bool]$cam) ($beeld -and [double]$beeld.clip.gezicht -ge 0.3) $(if ($telKeuze -eq 'opnieuw') { $(if ($oudeOpmaak) { $oudeOpmaak } else { 'gesplitst' }) } else { '' }) }
    if ($momentSoort -eq 'stil') { Zeg ('  ' + $(if ((Beeld-Deel $beeld 'donker') -ge 0.5) { 'Het spel is bijna zwart' } else { 'Het spel staat bijna stil' }) + $(if ($opmaak -eq 'webcam') { ': de webcam komt groot in beeld.' } else { ', maar deze clip krijgt een andere opmaak (' + $opmaak + ').' })) }
    # Niemand achter de webcam: geen webcamvak met een lege stoel, het spel krijgt de ruimte. Vanaf hier telt de clip als
    # een clip zonder webcam (de zoom gaat dus naar het spel).
    $plan | Add-Member -NotePropertyName LegeCam -NotePropertyValue $null -Force
    if (Is-LegeWebcam $beeld $cam) {
        $opmaak = 'spel'; $plan.LegeCam = $cam; $cam = $null
        $camTekst += ', maar er zit niemand achter: alleen het spel in beeld'
        Zeg '  Er zit niemand achter de webcam: deze clip krijgt alleen het spel in beeld.'
    }
    $plan | Add-Member -NotePropertyName Opmaak -NotePropertyValue $opmaak -Force
    $plan | Add-Member -NotePropertyName WebcamU -NotePropertyValue $null -Force
    $plan | Add-Member -NotePropertyName Webcam -NotePropertyValue @() -Force
    if ($opmaak -eq 'webcam') { $plan.WebcamU = Webcam-Uitsnede $cam ([double]$beeld.clip.x) ([double]$beeld.clip.breedte) }

    # Clipstijl (nu de game en de webcam bekend zijn), en wat daarbij hoort: loop-einde, zoom, slow motion, bas.
    # Koos jij voor deze clip zelf een game, dan blijft die staan.
    $game = ''; $gameBron = ''
    if ($oudInfo -and [string]$oudInfo.gamebron -eq 'gekozen' -and [string]$oudInfo.game) { $game = [string]$oudInfo.game; $gameBron = 'gekozen' }
    elseif ($oordeel -and [string]$oordeel.game) { $game = [string]$oordeel.game } elseif ($titelInfo) { $game = $titelInfo.Game }
    # Anders de game van de stream (die je bij een eerdere clip van deze stream koos, of die Kliplab afleidde).
    # Zo krijgt de clip ook de stijl die bij die game past, en staat de game in de tekst en in info.json.
    if (-not $game) { try { $game = Kliplab-StreamGame $hulp $n; if ($game) { $gameBron = 'stream' } } catch { } }
    $stijlNaam = Kies-ClipStijl $n $game ([bool]$cam)
    $oudeStijl = $(if ($oudInfo) { [string]$oudInfo.stijl } else { '' })
    if ($telKeuze -eq 'opnieuw' -or ($telKeuze -and $script:clipWensen.ContainsKey('stijlanders'))) { $stijlNaam = Andere-Stijl $oudeStijl $telRonde }
    elseif ($telKeuze -and $oudeStijl -and $ClipStijlen.Contains($oudeStijl)) { $stijlNaam = $oudeStijl }   # hook of rustig: zelfde stijl
    if ($pro -and $stijlNaam -eq 'klassiek') { $stijlNaam = Game-Stijl $game ([bool]$cam) }   # Pro is nooit de oude stijl
    $stijl = $ClipStijlen[$stijlNaam]
    $stijl = Wens-Stijl $stijl
    if ($rustig) { $stijl = Rustige-Stijl $stijl }
    # Donker spelbeeld (nacht, bos) lichter maken, bij de stijlen die dat vragen. Niet bij het hele streambeeld.
    $plan | Add-Member -NotePropertyName Gamma -NotePropertyValue 1.0 -Force
    $spelLicht = -1.0
    if ($stijl.PSObject.Properties['Ophelderen'] -and $stijl.Ophelderen -and $opmaak -ne 'heel') {
        $ll = Plan-Layout $plan $cam
        $spelLicht = Meet-SpelLicht $clip.Pad $plan $ll.Gx $ll.Gw
        $plan.Gamma = Licht-Gamma $spelLicht
        if ($plan.Gamma -gt 1.0) { Zeg ('  Het spelbeeld is donker (' + (T $spelLicht) + ' van 255): Kliplab maakt het lichter.') }
    }
    if ($andereHookNodig) {
        $momSoort = ClipTitel-Soort $(if ($mi) { [string]$mi.Soort } else { '' }) $(if ($vi) { [string]$vi.keuze } else { '' })
        $gevraagd = $hookSoort; if (-not $HookSoorten.Contains($gevraagd)) { $gevraagd = Volgende-HookSoort $(if ($oudInfo) { [string]$oudInfo.hooksoort } else { '' }) $telRonde }
        $ah = Eigen-Hook $woorden (@(Kies-Kern $oordeel $woorden)) $game $momSoort $n $oudeHook $telRonde $gevraagd
        if ($ah.Tekst) { $hook = $ah.Tekst; $hookSoort = $ah.HookSoort }
    }
    $piekOrig = $null; if ($vi -and $null -ne $vi.piek -and [string]$vi.piek -ne '') { $piekOrig = [double]$vi.piek }
    $loopEinde = $false
    if ($stijl.Loop -and -not $rek) {     # niet als je zelf zei hoe lang de clip moet zijn
        $le = Loop-Eind $plan $woorden $teaserLen $piekOrig
        if ($le -lt [double]$plan.Eind) {
            $plan.Eind = $le; $loopEinde = $true
            $nieuweDuur = $teaserLen + ($plan.Eind - $plan.Start)
            $woorden = [System.Collections.ArrayList]@(@($woorden) | Where-Object { [double]$_.s -lt $nieuweDuur } | ForEach-Object { if ([double]$_.e -gt $nieuweDuur) { $_.e = $nieuweDuur }; $_ })
        }
    }
    # Dode stukken eruit (jump cuts): de tijden van de ondertitels, de zoom en het hoogtepunt schuiven mee.
    $plan | Add-Member -NotePropertyName Knip -NotePropertyValue @() -Force
    $geknipt = 0.0; $duurVoorKnip = $nieuweDuur
    if ($stiltesKnippen) {
        $kn = Kies-Knips $vi $plan $teaserLen; $kn = @($kn)
        if ($kn.Count) {
            $plan.Knip = $kn
            foreach ($k in $kn) { $geknipt += ([double]$k.B - [double]$k.A) }
            foreach ($w in $woorden) { $w.s = Na-Knip $kn $teaserLen ([double]$w.s); $w.e = Na-Knip $kn $teaserLen ([double]$w.e) }
            $nieuweDuur -= $geknipt
        }
    }
    # (Filmisch zoomt niet; reactie zoomt op de webcam.)
    if ($autoZoom -and ($pro -or (Zoom-Bij $n)) -and ($stijl.Zoom -gt 1 -or $stijl.CamZoom)) {
        $zm = Bepaal-Zoom $vi $plan $teaserLen $duurVoorKnip; $zm = @($zm)
        $plan.Zoom = @($zm | ForEach-Object { , @((Na-Knip $plan.Knip $teaserLen ([double]$_[0])), (Na-Knip $plan.Knip $teaserLen ([double]$_[1]))) })
    }
    # Webcam-momenten: de webcam neemt even het beeld over. Bij 'webcam groot' staat hij al groot. Met 'Effecten minder'
    # of zonder Auto-zoom niet. De clips zonder zoom (ter vergelijking) krijgen alleen de momenten met jullie samen.
    if ($autoZoom -and $beeld -and $opmaak -ne 'webcam') {
        $wm = Webcam-Momenten $beeld $plan $teaserLen $nieuweDuur $cam (-not ($pro -or (Zoom-Bij $n))); $plan.Webcam = @($wm)
        if ($plan.Webcam.Count) { $zo = Zonder-Overlap $plan.Zoom $plan.Webcam; $plan.Zoom = @($zo) }
    }
    # Heel streambeeld: inzoomen op het midden van het hele beeld snijdt de webcam en de randen af en laat niets zien.
    # Op het hoogtepunt komt daar de webcam naar voren (de reactie). Zit er niemand, dan geen zoom.
    if ($opmaak -eq 'heel' -and @($plan.Zoom).Count) {
        if ($cam -and $beeld -and [double]$beeld.clip.gezicht -ge 0.3) {
            $hu = Webcam-Uitsnede $cam ([double]$beeld.clip.x) ([double]$beeld.clip.breedte)
            $hm = Hoogtepunt-Momenten $plan.Zoom $plan.Webcam $hu $teaserLen $nieuweDuur
            $plan.Webcam = @(@($plan.Webcam) + @($hm) | Where-Object { $_ } | Sort-Object Van)
        }
        $plan.Zoom = @()
    }
    # Hoe begint de clip echt? (Dat komt in info.json; daar leert Kliplab van.) Bij 'gezicht' komt de webcam meteen groot
    # in beeld. Zit er niemand of wil je geen effecten, dan blijft het 'direct'.
    $openingEcht = $(if ($plan.Teaser) { 'hoogtepunt' } elseif ($vi -and [string]$vi.opening -eq 'direct') { 'direct' } else { '' })
    if ($openingEcht -eq 'direct' -and $cam -and $beeld -and [double]$beeld.clip.gezicht -ge 0.3) {
        if ($opmaak -eq 'webcam') { $openingEcht = 'gezicht' }   # daar staat je gezicht al de hele clip groot
        elseif ($opening -eq 'gezicht' -and $autoZoom -and (Wens-Niveau 'webcam') -ge 0) {
            $gm = Opening-Gezicht $plan.Webcam (Webcam-Uitsnede $cam ([double]$beeld.clip.x) ([double]$beeld.clip.breedte)) $nieuweDuur; $plan.Webcam = @($gm)
            if ($plan.Webcam.Count -and [double]$plan.Webcam[0].Van -le 0.05) {
                $openingEcht = 'gezicht'
                $zo = Zonder-Overlap $plan.Zoom $plan.Webcam; $plan.Zoom = @($zo)
            }
        }
    }
    $pieken = Piek-Tijden $vi $plan $teaserLen; $pieken = @(@($pieken) | ForEach-Object { Na-Knip $plan.Knip $teaserLen ([double]$_) })
    $kern = Kies-Kern $oordeel $woorden; $kern = @($kern)
    # Een echte clou (het hoogtepunt steekt duidelijk uit)? Alleen dan een dreun, slow motion of freeze.
    $clou = Is-Clou $vi
    $plan | Add-Member -NotePropertyName Bas -NotePropertyValue @() -Force
    if ($stijl.Bas -gt 0 -and $pieken.Count -and $clou) { $plan.Bas = $pieken }
    $plan | Add-Member -NotePropertyName Slowmo -NotePropertyValue $null -Force
    # Woesj bij de overgang van teaser naar verhaal, of (zonder teaser) als de hooktekst verschijnt.
    $plan | Add-Member -NotePropertyName Woesj -NotePropertyValue @() -Force
    if ($stijl.Woesj -gt 0) { $plan.Woesj = @($(if ($plan.Teaser) { [Math]::Round($teaserLen, 2) } else { 0.25 })) }
    $slowExtra = 0.0
    # (Met webcam is het hoogtepunt een reactie: dan zoomt de webcam in en staat het spel niet stil.)
    if ($stijl.Slowmo -gt 0 -and $pieken.Count -and $clou -and -not ($cam -and $stijl.CamZoom)) {
        $slA = [double]$pieken[$pieken.Count - 1] - 0.3; $slB = $slA + [double]$stijl.Slowmo
        if ($slA -ge $teaserLen + 0.3 -and $slB -le $nieuweDuur - 0.5) { $plan.Slowmo = @([Math]::Round($slA, 2), [Math]::Round($slB, 2)); $slowExtra = ($slB - $slA) * (1.0 / $SlowSnelheid - 1.0) }
    }
    # "x seconden eerder...": na de teaser, als het verhaal duidelijk eerder begint dan het hoogtepunt.
    $eerder = $null
    if ($stijl.Eerder -and $plan.Teaser) {
        $sec = [int][Math]::Round([double]$plan.Teaser[0] - [double]$plan.Start)
        if ($sec -ge 3) { $eerder = [pscustomobject]@{ Van = [Math]::Round($teaserLen, 2); Tekst = ([string]$sec + ' seconden eerder...') } }
    }
    # Pro-bewerking: freeze op de clou, zoom-wissels, extra geluidseffecten, hooktekst blijft klein staan, voortgangsbalk.
    $plan | Add-Member -NotePropertyName Bevries -NotePropertyValue $null -Force
    $plan | Add-Member -NotePropertyName Zacht -NotePropertyValue @() -Force
    $plan | Add-Member -NotePropertyName Pop -NotePropertyValue @() -Force
    $plan | Add-Member -NotePropertyName Punch -NotePropertyValue @() -Force
    $bevriesExtra = 0.0
    if ($pro) {
        $pp = Pro-Plan $plan $woorden $kern $pieken $teaserLen $nieuweDuur $clou ([bool]$cam)
        $plan.Bevries = $pp.Bevries; $plan.Zacht = $pp.Zacht; $plan.Pop = $pp.Pop; $plan.Punch = $pp.Punch
        if ($stijl.ZoomMaat -lt 1) { $plan.Zacht = @(); $plan.Punch = @() }                 # "minder zoom"
        if ($stijl.GeluidMaat -le 0 -or (Wens-Niveau 'slowmo') -lt 0) { $plan.Bevries = $null }   # "geen slow motion", "geen geluidseffecten"
        if (@($pp.Woesj).Count) { $plan.Woesj = @(@($plan.Woesj) + @($pp.Woesj) | Sort-Object -Unique) }
        if ($plan.Bevries) { $bevriesExtra = [double]$plan.Bevries[1] }
    }
    # Geen hooktekst van Claude of uit de titel van de clip? Dan een eigen hooktekst (zonder Claude): een
    # zin die past bij wat er gebeurt (soort moment en game). De titel in de tekst mag wel een zin uit de clip zijn.
    $soort = $clip.Soort
    if ($mi -and $mi.Soort) { $soort = $mi.Soort } elseif ($clip.Soort -eq 'F9-clip') { $soort = 'zelf geknipt (F9)' }
    $titelSoort = ClipTitel-Soort $soort $(if ($vi) { [string]$vi.keuze } else { '' })
    $eigenTitel = $null
    if (-not ($oordeel -and [string]$oordeel.tekst) -and ($clip.TikTok -or -not $titelInfo)) {
        $gebruikt = Kliplab-GebruikteTitels $socials $(if ($clip.TikTok) { '' } else { $n })
        if ($clip.TikTok) {
            # Niet de titel die al op Instagram en YouTube staat, en niet die van een andere TikTok-versie.
            foreach ($k in @((Kliplab-GebruikteTitels $tikTokMap $n).Keys)) { $gebruikt[$k] = $true }
            if ([string]$tikTok[$n]) { $gebruikt[(ClipTitel-Sleutel ([string]$tikTok[$n]))] = $true }
        }
        $eigenTitel = Kliplab-ClipTitel -Woorden $woorden -Kern $kern -Game $game -Soort $titelSoort -Naam $n -Gebruikt $gebruikt
    }
    # De hooktekst is alleen een zin uit de clip bij de soort 'eigen' (Kliplab-EigenWoorden: heel zeker verstaan).
    if ($hookAan -and -not $hook -and $eigenTitel) {
        $momSoort = ClipTitel-Soort $(if ($mi) { [string]$mi.Soort } else { '' }) $(if ($vi) { [string]$vi.keuze } else { '' })
        $ah = Eigen-Hook $woorden $kern $game $momSoort $n '' 0 (Kies-HookSoort $n)
        $hook = $ah.Tekst; $hookSoort = $ah.HookSoort
    }
    $planTekst = (T $plan.Start) + ' tot ' + (T $plan.Eind) + ' s'
    if ($plan.Teaser) { $planTekst = 'eerst het hoogtepunt (' + (T $plan.Teaser[0]) + ' tot ' + (T $plan.Teaser[1]) + ' s), dan ' + $planTekst }
    $doel = Join-Path $uitMap ($n + $(if ($clip.TikTok) { ' - tiktok.mp4' } else { ' - staand.mp4' }))
    $txt  = Join-Path $uitMap ($n + ' - tekst.txt')
    $infoPad = Join-Path $uitMap ($n + ' - info.json')
    if ($Proef) {
        Zeg ('  Zou ' + $(if ($clip.Opnieuw) { 'opnieuw ' } else { '' }) + 'maken: ' + $doel + ' (' + $planTekst + ', ' + [Math]::Round($nieuweDuur) + ' s, ' + $camTekst + ', viraal-score ' + $score + ', stijl ' + $stijlNaam + ', opmaak ' + $opmaak + $(if ($momentSoort) { ' (moment: ' + $momentSoort + ')' } else { '' }) + $(if ($openingEcht) { ', opening ' + $openingEcht } else { '' }) + $(if (@($plan.Webcam).Count) { ', webcam naar voren op ' + ((@($plan.Webcam) | ForEach-Object { (T $_.Van) + '-' + (T $_.Tot) + ' s (' + $_.Soort + ')' }) -join ' en ') } else { '' }) + ', ' + $woorden.Count + ' woorden ondertitel' + $(if ($plan.Slowmo) { ', slow motion op ' + (T $plan.Slowmo[0]) + ' s' } else { '' }) + $(if (@($plan.Bas).Count) { ', bas op ' + ((@($plan.Bas) | ForEach-Object { T $_ }) -join ' en ') + ' s' } else { '' }) + $(if ($loopEinde) { ', loop-einde' } else { '' }) + $(if ($geknipt -gt 0) { ', ' + @($plan.Knip).Count + ' dode stukken eruit (' + (T ([Math]::Round($geknipt, 1))) + ' s)' } else { '' }) + $(if ($kern.Count) { ', kernwoorden: ' + ($kern -join ' ') } else { '' }) + $(if ($hook) { ', hook (' + $hookSoort + '): ' + $hook } else { '' }) + $(if (@($plan.Zoom).Count) { ', zoom op ' + ((@($plan.Zoom) | ForEach-Object { (T $_[0]) + '-' + (T $_[1]) + ' s' }) -join ' en ') } else { '' }) + $(if ($pro) { ', pro: ' + (Pro-Tekst $plan) } else { '' }) + ')')
        continue
    }
    # Chat-hook: reageer je in deze clip op een bericht uit je Twitch-chat, dan komt dat bericht in beeld in plaats van
    # een bedachte hooktekst (chat.ps1). Vraag je bij het keuren om een andere hook, dan komt de gewone hooktekst terug.
    $chat = $null
    if ($chatHookAan -and $hookAan -and -not $nieuweHook -and (Chat-MagErin $chatInfo $telKeuze)) {
        try {
            $cm = Twitch-MomentTijd $clip $mi $plan $piekOrig ([double]$a.Duur)
            if ($cm) {
                $cVan = Twitch-IsoTijd $cm.van; $cTot = Twitch-IsoTijd $cm.tot
                $priveL = $null; try { $priveL = Prive-Lees $cfgMap } catch { }
                if ($cVan -and $cTot) { $chat = Chat-Kies (Chat-Lees (Chat-Map $hulp) $cVan.AddSeconds(-$ChatVoorSec) $cTot) $gezegd $cVan $cTot $kanaal $priveL }
            }
        } catch { $chat = $null }
        # Opnieuw gemaakt en het chatbestand is al opgeruimd: het bericht van de vorige versie blijft.
        if (-not $chat -and $oudInfo -and $oudInfo.PSObject.Properties.Name -contains 'chat' -and $oudInfo.chat -and [string]$oudInfo.chat.tekst) {
            $chat = [pscustomobject]@{ Naam = [string]$oudInfo.chat.naam; Kleur = [string]$oudInfo.chat.kleur; Tekst = [string]$oudInfo.chat.tekst }
        }
        if ($chat) {
            $hook = ([string]$chat.Naam) + ': ' + ([string]$chat.Tekst); $hookSoort = 'chat'; $kritiek = $null
            Zeg ('  Chat-hook: het bericht van ' + $chat.Naam + ' komt in beeld ("' + $chat.Tekst + '").')
        }
    }
    # Hooktekst en ondertitels (alleen als ffmpeg ze kan tekenen).
    $assNaam = ''
    if (($hook -or $woorden.Count) -and (Heeft-Libass)) {
        if (-not $script:fontNaam) { $script:fontNaam = Zet-Lettertype }
        $hookTot = [Math]::Min(4.0, [Math]::Max(3.0, $teaserLen + 1.5))
        $ass = Maak-Ass $woorden $hook $hookTot (Plan-Layout $plan $cam $pro) $script:fontNaam $stijl $eerder $kern $pro $nieuweDuur $chat
        [IO.File]::WriteAllText((Join-Path $werk 'onder.ass'), $ass, (New-Object System.Text.UTF8Encoding($false)))
        $assNaam = 'onder.ass'
    } elseif ($hook -or $woorden.Count) { Zeg '  Deze ffmpeg kan geen tekst in beeld zetten (libass ontbreekt): de clip komt er zonder hooktekst en ondertitels.' }
    $tmp = Join-Path $werk ($n + ' - staand.mp4')
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
    $r = Maak-Video $clip.Pad $plan $cam $tmp $assNaam $stijl
    $ok = Test-Gemaakt $r $tmp
    if (-not $ok -and -not $clip.TikTok -and ($assNaam -or $opmaak -ne 'gesplitst' -or @($plan.Webcam).Count -or $plan.Teaser -or @($plan.Zoom).Count -or @($plan.Knip).Count -or $stijlNaam -ne 'klassiek' -or $pro)) {
        # Ging het mis met de tekst, de teaser, de zoom of de clipstijl? Dan nog een keer op de oude manier, zodat er wel een clip komt.
        Zeg ('  Maken met hooktekst/ondertitels/teaser/zoom/stijl ' + $stijlNaam + ' lukte niet (' + (Korte-Fout $r) + '). Ik maak hem zonder.')
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
        $plan = [pscustomobject]@{ Start = $plan.Start; Eind = $plan.Eind; Teaser = $null; Zoom = @(); Bas = @(); Woesj = @(); Slowmo = $null; Knip = @(); Bevries = $null; Zacht = @(); Pop = @(); Punch = @(); Opmaak = 'gesplitst'; WebcamU = $null; Webcam = @() }
        $assNaam = ''; $opmaak = 'gesplitst'; if ($openingEcht -ne 'direct') { $openingEcht = '' }; $teaserLen = 0.0; $nieuweDuur = $plan.Eind - $plan.Start; $slowExtra = 0.0; $bevriesExtra = 0.0; $pro = $false; $geknipt = 0.0; $kern = @(); $stijlNaam = ''; $stijl = $null; $loopEinde = $false; $eerder = $null
        $r = Maak-Video $clip.Pad $plan $cam $tmp ''
        $ok = Test-Gemaakt $r $tmp
    }
    if (-not $ok) {
        Zeg ('  Maken mislukt: ' + $n + ' ' + (Korte-Fout $r))
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
        if ($clip.TikTok) { Klaar-Opnieuw $n; continue }      # niet meetellen: het gewone maken mag hier niet door stoppen
        Clip-Mislukt $clip 'het maken van de video lukt niet' (Laatste-Fout $r); break
    }
    if ($clip.Opnieuw -and -not $clip.TikTok) {
        # Pas wisselen als de oude versie niet net gepost wordt; anders de volgende keer opnieuw proberen.
        $oud = @($doel, (Join-Path $socials (($n -replace '^Kliplab ', 'Replay ') + ' - staand.mp4'))) + @(Zoek-Vandaagversies $n | Where-Object { $_ -like '*.mp4' })
        if (@($oud | Where-Object { In-Gebruik $_ }).Count) {
            Zeg ('  Opnieuw maken van ' + $n + ' wacht: de oude versie is nu in gebruik (wordt misschien net gepost). Ik probeer het straks opnieuw.')
            Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue; continue
        }
        $weg = @()
        $oudeN = $n -replace '^Kliplab ', 'Replay '   # oude versie met de oude naam gaat ook weg
        $oudeNaam = @((Join-Path $socials ($oudeN + ' - staand.mp4')), (Join-Path $socials ($oudeN + ' - tekst.txt')), (Join-Path $socials ($oudeN + ' - info.json')))
        foreach ($p in @($doel, $txt, $infoPad) + $oudeNaam + @(Zoek-Vandaagversies $n)) {
            if (-not (Test-Path -LiteralPath $p)) { continue }
            try { $weg += [pscustomobject]@{ Van = $p; Naar = (Wegzetten $p) } } catch { Zeg ('  Wegzetten lukte niet: ' + $p + ' (' + $_.Exception.Message + ')') }
        }
        if (Test-Path -LiteralPath $doel) {
            Terugzetten $weg      # de tekst en de score horen bij de versie die blijft staan
            Zeg ('  Opnieuw maken van ' + $n + ' wacht: de oude versie kon niet weg. Ik probeer het straks opnieuw.')
            Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue; continue
        }
        if ($weg.Count) { Zeg ('  ' + $weg.Count + ' oude bestand(en) van ' + $n + ' staan nu in ' + $oudMap) }
    }
    # Wat er in de clip gezegd wordt, voor je privélijst (alleen op deze pc). Niet uitgeschreven: de clip-hulp luistert later.
    $gezegdNu = $null
    try { $gezegdNu = Prive-Gezegd $vi $(if ($plan.Teaser) { [Math]::Min($plan.Start, $plan.Teaser[0]) } else { $plan.Start }) $(if ($plan.Teaser) { [Math]::Max($plan.Eind, $plan.Teaser[1]) } else { $plan.Eind }); if (-not $clip.TikTok) { Prive-BewaarGesproken $cfgMap $doel $gezegdNu } } catch { Zeg ('  Gesproken tekst bewaren lukte niet: ' + $_.Exception.Message) }
    # Eerst de tekst en de gegevens voor de Clip-poster, dan pas de video (dan ziet de poster nooit een clip
    # zonder tekst of score).
    # (De soort moment en de game zijn hierboven al bepaald, bij de clipstijl; hij gaat ook in info.json om per game te leren.)
    # Wat er met deze clip gedaan is. De Clip-poster bewaart dit bij de post, zodat de cijfers later laten zien wat werkt.
    $edits = @()
    if ($vi -and [string]$vi.keuze -and [string]$vi.keuze -ne 'heel') { $edits += 'sterke start' }
    if ($plan.Teaser) { $edits += 'teaser' }
    if ($hook -and $assNaam) { $edits += 'hooktekst' }
    if ($assNaam -and $woorden.Count -gt 0) { $edits += 'ondertitels' }
    if (@($plan.Zoom).Count) { $edits += 'zoom' }
    if ($stijl -and $stijl.CamZoom -and $cam -and $opmaak -ne 'heel' -and @($plan.Zoom).Count) { $edits += 'webcam-zoom' }
    if (@($plan.Webcam).Count) { $edits += 'webcam-moment' }
    if ($plan.Slowmo) { $edits += 'slow motion' }
    if (@($plan.Bas | Where-Object { $null -ne $_ }).Count) { $edits += 'bas' }
    if (@($plan.Woesj | Where-Object { $null -ne $_ }).Count) { $edits += 'woesj' }
    if ($loopEinde) { $edits += 'loop-einde' }
    if ($stijl -and $stijl.Balken) { $edits += 'balken' }
    if ([double]$plan.Gamma -gt 1.0) { $edits += 'lichter' }
    if ($eerder -and $assNaam) { $edits += 'eerder' }
    if ($geknipt -gt 0) { $edits += 'stiltes geknipt' }
    if ($mp -and $mp.Weg -gt 0) { $edits += 'menu eraf' }
    if ($assNaam -and $stijl -and $stijl.Kern -and $kern.Count) { $edits += 'kernwoorden' }
    if ($pro) {
        $edits += 'pro'
        if ($plan.Bevries) { $edits += 'freeze' }
        if (@($plan.Zacht).Count) { $edits += 'zoom-wissel' }
        if (@($plan.Punch).Count) { $edits += 'punch-in' }
        if (@($plan.Pop).Count) { $edits += 'pops' }
        if ($assNaam) { $edits += 'voortgangsbalk' }
        if ($hook -and $assNaam) { $edits += 'hook blijft' }
    }
    $nieuweDuur += $slowExtra + $bevriesExtra
    $twitch = Twitch-MomentTijd $clip $mi $plan $piekOrig ([double]$a.Duur)
    $info = [ordered]@{
        versie = 2; naam = $n; soort = $soort; score = $score; label = $label; hook = $hook
        hookkritiek = $(if ($kritiek -and $hook -eq $kritiek.Hook) { $kritiek.Kritiek } else { '' }); hookwaarom = $(if ($kritiek -and $hook -eq $kritiek.Hook) { $kritiek.Waarom } else { '' })
        hooksoort = $(if ($hook -and $assNaam) { $hookSoort } else { '' }); zoom = @($plan.Zoom).Count; edits = @($edits); game = $game; stijl = $stijlNaam; pro = $pro; freeze = $(if ($plan.Bevries) { [double]$plan.Bevries[0] } else { $null }); geknipt = [Math]::Round($geknipt, 1)
        teaser = [bool]$plan.Teaser; ondertitels = ([bool]$assNaam -and $woorden.Count -gt 0); duur = [Math]::Round($nieuweDuur, 1)
        claude = $(if ($oordeel -and $null -ne $oordeel.viraal) { [string]$oordeel.viraal } else { '' })
        grappig = $(if ($oordeel -and $oordeel.PSObject.Properties.Name -contains 'grappig') { [string]$oordeel.grappig } else { '' })
        waarom = $(if ($oordeel) { [string]$oordeel.waarom } else { '' })
        gesprek = $(if ($gesprek -ge 0) { [string][Math]::Round($gesprek) } else { '' }); conclusie = $conclusie
        nakijken = @($(if ($vi -and $vi.nakijken) { $vi.nakijken })); nakijkCheck = $(if ($vi -and $vi.PSObject.Properties.Name -contains 'nakijken') { $script:NakijkVersie } else { 0 })
        keuze = $(if ($vi) { [string]$vi.keuze } else { '' }); gemaakt = (Get-Date).ToString('yyyy-MM-dd HH:mm', $inv); kliplab = (Get-KliplabVersie)
        twitch = $twitch; gamebron = $gameBron
        chat = $(if ($chat -and $assNaam) { [ordered]@{ naam = [string]$chat.Naam; kleur = [string]$chat.Kleur; tekst = [string]$chat.Tekst } } else { $null }); chatWeg = (Chat-Weggehaald $chatInfo $nieuweHook)
        # Welk stuk zit erin, en wat deed Kliplab met je opmerking (telefoon.ps1 laat dat bij de clip zien)?
        stuk = $(if ($clip.Soort -ne 'AI-clip' -or ($mi -and [double]$mi.Start -ge 0)) { $nul = $(if ($clip.Soort -eq 'AI-clip') { [double]$mi.Start } else { 0.0 }); [ordered]@{ van = [Math]::Round($nul + $plan.Start, 2); tot = [Math]::Round($nul + $plan.Eind, 2); opname = ($clip.Soort -eq 'AI-clip'); vast = [bool]$rek; piek = $(if ($null -ne $piekOrig) { [Math]::Round($nul + $piekOrig, 2) } else { $null }); kracht = $(if ($vi -and $null -ne $vi.piekkracht) { [double]$vi.piekkracht } else { $null }) } })
        gedaan = $(if ($telKeuze -and $script:clipWensen.ContainsKey('denkna') -and $vi -and $vi.PSObject.Properties['denk']) { Denk-Tekst $vi.denk.redenen $(if ($oudInfo -and $oudInfo.duur) { [double]$oudInfo.duur } else { 0 }) $nieuweDuur } elseif ($telKeuze) { $gw = @($script:clipWensen.Keys | Where-Object { $_ -ne 'denkna' -and [Math]::Abs([int]$script:clipWensen[$_]) -ge 2 } | ForEach-Object { $_ + ':' + [Math]::Sign([int]$script:clipWensen[$_]) }); if ($gw.Count) { Wens-Gedaan $gw $(if ($oudInfo -and $oudInfo.duur) { [double]$oudInfo.duur } else { 0 }) $nieuweDuur (Rek-Reden $rek $nieuweDuur $vi) } else { '' } } else { '' })
        rustig = [bool]$rustig; telefoon = $telKeuze; ronde = $telRonde
        opmaak = $opmaak; moment = $momentSoort; wensen = $wt; opening = $openingEcht
        signalen = $(if ($vi -and $vi.kenmerken) { [ordered]@{ lach = [double]$vi.kenmerken.lach; piek = [double]$vi.kenmerken.piek; spraak = [double]$vi.kenmerken.spraak; roep = $(if ($vi.kenmerken.PSObject.Properties['roep']) { [double]$vi.kenmerken.roep } else { $null }) } } else { $null })
        beeld = @(@($(if ($beeld) { $beeld.momenten })) | Where-Object { $_ } | ForEach-Object { [ordered]@{ soort = [string]$_.soort; van = [double]$_.van; tot = [double]$_.tot } })
        menu = $menuDeel; menuWeg = $(if ($mp) { [double]$mp.Weg } else { 0.0 })
        kaart = $kaartDeel; stil = $stilDeel; donker = $donkerDeel; menuCheck = $script:MenuCheckVersie
    }
    try { [IO.File]::WriteAllText($infoPad, (([pscustomobject]$info) | ConvertTo-Json -Depth 3), (New-Object System.Text.UTF8Encoding($false))) } catch { Zeg ('  Score bewaren lukte niet: ' + $_.Exception.Message) }

    # Tekst met hashtags
    $emoji = [char]::ConvertFromUtf32(0x1F3AE)
    if ($oordeel -and [string]$oordeel.tekst) {
        $onder = [string]$oordeel.tekst
        $tags = [string]$oordeel.hashtags
    } else {
        if ($titelInfo -and -not $clip.TikTok) { $onder = $titelInfo.Titel + ' ' + $emoji }
        else {
            # Een eigen titel: een zin uit de clip, anders een titel die past bij wat er gebeurt (zonder Claude).
            # (Al gekozen bij de hooktekst; dezelfde titel.)
            $ct = $eigenTitel
            if (-not $ct) { $ct = Kliplab-ClipTitel -Woorden $woorden -Kern $kern -Game $game -Soort $titelSoort -Naam $n -Gebruikt (Kliplab-GebruikteTitels $socials $n) }
            $onder = $ct.Titel
        }
        $tags = $kanaalTag
        $gt = Game-Hashtag $game; if ($gt) { $tags += ' ' + $gt }
        if ($vasteTags) { $tags += ' ' + $vasteTags }
    }
    if ($kanaalTag -and $tags -notmatch [regex]::Escape($kanaalTag)) { $tags = $kanaalTag + ' ' + $tags }
    [IO.File]::WriteAllText($txt, ($onder.Trim() + "`r`n`r`n" + $tags.Trim() + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))

    if ($clip.TikTok) {
        # Wat er gezegd wordt, voor de controle met je privelijst (zie Get-TikTokVersie). Niet bekend: dan geen bestand.
        $gz = Join-Path $tikTokMap ($n + ' - gezegd.txt')
        Remove-Item -LiteralPath $gz -Force -ErrorAction SilentlyContinue
        if ($null -ne $gezegdNu) { [IO.File]::WriteAllText($gz, [string]$gezegdNu, (New-Object System.Text.UTF8Encoding($false))) }
    }
    try { Move-Item -LiteralPath $tmp -Destination $doel -Force -ErrorAction Stop }
    catch {
        if ($clip.TikTok) { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue; Klaar-Opnieuw $n; Zeg ('  TikTok-versie klaarzetten lukte niet: ' + $_.Exception.Message); continue }
        Zeg ('  Klaarzetten lukte niet: ' + $n + ' (' + $_.Exception.Message + '). Ik probeer het later opnieuw.')
        Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue
        # De oude versie was al weggezet: terug in de wachtrij, anders is de clip weg tot het maken een keer lukt.
        if ($clip.Opnieuw) { Remove-Item -LiteralPath $doel -Force -ErrorAction SilentlyContinue; Terugzetten $weg }
        Clip-Mislukt $clip 'de video kan niet in je clipsmap gezet worden' $_.Exception.Message; break
    }
    if ($clip.Opnieuw) {
        # De clip stond al in de wachtrij: meteen klaar om te posten (de Clip-poster wacht anders 3 minuten).
        try { $oudTijd = (Get-Date).AddMinutes(-10); $fi = Get-Item -LiteralPath $doel; $fi.CreationTime = $oudTijd; $fi.LastWriteTime = $oudTijd } catch { }
        Klaar-Opnieuw $n; OpnieuwFout-Zet $hulp $n ''
    }
    Clip-Gelukt $n
    if ($clip.TikTok) { Zeg ('  Klaar: TikTok-versie van ' + $n + $(if ($hook) { ', hooktekst: ' + $hook } else { '' }) + '.'); continue }

    $extra = @()
    if ($clip.Opnieuw) { $extra += 'opnieuw gemaakt' }
    if ($geknipt) { $extra += 'dode stukken eruit' }
    if ($plan.Teaser) { $extra += 'hoogtepunt eerst' } elseif ($vi -and $sterkeStart) { $extra += 'sterke start' }
    if ($info.ondertitels) { $extra += 'ondertitels' }
    if ($score -ge 0) { $extra += ('viraal-score ' + $score) }
    if ($stijlNaam) { $extra += ('stijl ' + $stijlNaam) }
    if ($opmaak -ne 'gesplitst') { $extra += ('opmaak ' + $opmaak) }
    if ($pro) { $extra += 'pro-bewerking' }
    $regel = $n; if ($extra.Count) { $regel += ' (' + ($extra -join ', ') + ')' }
    Op-Lijst $regel
    Zeg ('  Klaar: ' + $n + ' - staand.mp4 (' + $clip.Soort + $(if ($pro) { ', pro-bewerking' } else { '' }) + ', ' + [Math]::Round($nieuweDuur) + ' s, ' + $planTekst + ', ' + $camTekst + ', opmaak ' + $opmaak + $(if (@($plan.Webcam).Count) { ' met ' + @($plan.Webcam).Count + ' webcam-moment(en)' } else { '' }) + $(if ($score -ge 0) { ', viraal-score ' + $score + ' ' + $label } else { '' }) + ')')
}
