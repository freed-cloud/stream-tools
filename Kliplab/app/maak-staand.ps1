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
#     2 seconden van het hoogtepunt (teaser) en daarna het verhaal. Maximaal 35 seconden.
#  5. Zoekt zelf de webcam (het oranje kader) en zet die boven, het spel eronder.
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

param([string]$Ffmpeg, [string]$Ffprobe, [int]$Max = 2, [switch]$Proef, [switch]$ZetSleutel, [string]$Python, [switch]$AlleenFuncties)

$ErrorActionPreference = 'Continue'
$inv = [System.Globalization.CultureInfo]::InvariantCulture
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }

# ---------- mappen uit de Kliplab-instellingen ----------
. (Join-Path $PSScriptRoot 'onderdelen.ps1')
. (Join-Path $PSScriptRoot 'kliplab-namen.ps1')     # clips heten "Kliplab ..." (oudere: "Replay ...")
. (Join-Path $PSScriptRoot 'game-herkenning.ps1')   # game per stream (Kliplab-StreamGame)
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
$ondertitelsAan = Uit-CfgAan 'Ondertitels' $true
$autoZoom    = Uit-CfgAan 'AutoZoom' $true
# Soort hooktekst: 'wissel' = om en om (zo kan Kliplab later meten welke soort het best werkt), of een vaste soort.
$hookSoortCfg = (Uit-Cfg 'HookSoort' 'wissel').Trim().ToLower()
$maxSeconden = 35
try { if ($cfg -and [int]$cfg.MaxSeconden -gt 0) { $maxSeconden = [Math]::Max(15, [Math]::Min(90, [int]$cfg.MaxSeconden)) } } catch { }
$whisperModel = Uit-Cfg 'OndertitelModel' 'small'
$viraalScript = Join-Path $PSScriptRoot 'viraal.py'
# Kanaal en stijl uit de Kliplab-instellingen (niets meer vast in het programma).
$kanaal = (Uit-Cfg 'Kanaal' '').Trim().TrimStart('@', '#')
$kanaalTag = ''; if ($kanaal) { $kanaalTag = '#' + (($kanaal -replace '[^A-Za-z0-9_]', '').ToLower()) }
if ($kanaalTag -eq '#') { $kanaalTag = '' }
$omschrijving = (Uit-Cfg 'Omschrijving' 'een gamestream').Trim()
$vasteTags = (Uit-Cfg 'Hashtags' '#gaming').Trim()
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
# $map = map waarin het programma start (leeg = de huidige). $maxSec = na zoveel seconden stoppen (0 = nooit).
function Start-Tool([string]$exe, [string[]]$argumenten, [string]$map = '', [int]$maxSec = 0) {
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
    if ($maxSec -gt 0) {
        if (-not $pr.WaitForExit($maxSec * 1000)) {
            try { $pr.Kill() } catch { }
            return [pscustomobject]@{ Code = -1; Uit = ''; Fout = ('gestopt: duurde langer dan ' + $maxSec + ' seconden') }
        }
    }
    $pr.WaitForExit()
    return [pscustomobject]@{ Code = $pr.ExitCode; Uit = $uit.Result; Fout = $fout.Result }
}
# Gaat het maken steeds mis (bijvoorbeeld door een andere ffmpeg-versie)? Dan na 3 keer pauzeren,
# zodat er niet ongemerkt clips op de lijst komen. Weer starten: verwijder staand-mislukt.txt in Hele streams\Hulp.
function Lees-Mislukt { try { if (Test-Path -LiteralPath $misluktPad) { return [int]([IO.File]::ReadAllText($misluktPad).Trim()) } } catch { }; return 0 }
function Zet-Mislukt([int]$x) { if ($Proef) { return }; try { [IO.File]::WriteAllText($misluktPad, [string]$x) } catch { } }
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
}
# Vast getal per tekst (zelfde clip = zelfde keuze, ook bij opnieuw maken), gelijk verdeeld over clips.
function Clip-Getal([string]$tekst) {
    $som = 0; foreach ($ch in $tekst.ToCharArray()) { $som = ($som * 31 + [int]$ch) % 1000003 }
    return $som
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
function Kies-HookSoort([string]$naam) {
    if ($HookSoorten.Contains($hookSoortCfg)) { return $hookSoortCfg }
    $som = Clip-Getal $naam
    $g = Lees-Geleerd
    $beste = ''; if ($g -and $g.hooksoort) { $beste = [string]$g.hooksoort.beste }
    if ($beste -and $HookSoorten.Contains($beste) -and ($som % 10) -lt 7) { return $beste }
    return @($HookSoorten.Keys)[[int][Math]::Floor($som / 10) % $HookSoorten.Count]
}
# Zoom bij deze clip? 4 van de 5 clips wel, 1 niet (om te vergelijken). Houden clips zonder zoom kijkers
# beter vast, dan andersom: nog maar 1 van de 5 met zoom.
function Zoom-Bij([string]$naam) {
    $test = ((Clip-Getal ($naam + ' zoom')) % 5) -eq 0
    $g = Lees-Geleerd
    if ($g -and $g.zoom -and [string]$g.zoom.beste -eq 'zonder zoom') { return $test }
    return -not $test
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
        if ($gezegd.Length -gt 700) { $gezegd = $gezegd.Substring(0, 700) + '...' }
        $gezegdDeel = "`n`nDit wordt er in de clip gezegd (automatisch uitgeschreven, kan fouten bevatten): `"" + ($gezegd -replace '"', "'") + '"'
    }
    $vraag = @"
Dit zijn 6 beelden, verspreid over een clip van $([Math]::Round($eind - $start)) seconden uit de Twitch-stream$(if ($kanaal) { ' van ' + $kanaal }): $omschrijving. Rechtsonder zit de webcam in een oranje kader.$extra Het gemiddelde volume is $(T $a.Volume) dB.$gezegdDeel

Beoordeel of de clip geschikt is voor TikTok, Instagram Reels en YouTube Shorts. Saai (overslaan) is de clip als:
- het grootste deel alleen een wachtrij-, laad-, menu-, PlayStation-menu-, telefoonmenu- of kaartscherm laat zien, of
- er niets gebeurt (vrijwel hetzelfde beeld, geen actie), of er niemand achter de webcam zit en er ook in het spel niets gebeurt, of
- hij niet gezinsvriendelijk is (bloed, lijken, seksueel getinte scenes, grof taalgebruik).
Twijfel je, noem hem dan saai: liever een clip minder dan een saaie clip.

Schrijf ook een hooktekst: die staat groot in beeld in de eerste 3 seconden en moet kijkers laten blijven kijken. 3 tot 6 woorden, Nederlands, gezinsvriendelijk, zonder emoji en zonder hashtags. Verklap de afloop niet. Speel in op wat de spelers tegen of met elkaar doen.
$(Hook-Opdracht $hookSoort)$(Trend-Deel $(if ($titelInfo) { [string]$titelInfo.Game } else { '' }))
Geef de clip ook een cijfer van 1 tot 10: hoe groot is de kans dat een onbekende kijker hem helemaal afkijkt en doorstuurt naar iemand?

Antwoord ALLEEN met JSON, zonder uitleg eromheen:
{"saai": true of false, "reden": "korte Nederlandse reden in eenvoudige taal (bij saai)", "game": "naam van de game", "tekst": "korte, grappige, gezinsvriendelijke Nederlandse onderschrift die past bij wat er gebeurt, mag 1 of 2 emoji bevatten, en eindigt met een korte vraag aan de kijker of een oproep om de clip door te sturen", "hashtags": "5 tot 8 hashtags met spaties ertussen, waaronder $(if ($kanaalTag) { $kanaalTag + ' en ' })de naam van de game", "hook": "hooktekst", "hooksoort": "vraag, schok, uitspraak of herkenning", "viraal": cijfer van 1 tot 10, "waarom": "een korte zin waarom dat cijfer"}
"@
    $inhoud += @{ type = 'text'; text = $vraag }
    $body = @{ model = $claudeModel; max_tokens = 700; messages = @(@{ role = 'user'; content = $inhoud }) } | ConvertTo-Json -Depth 10 -Compress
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

# ---------- indeling van het staande beeld (1080x1920) ----------
# Webcam boven, spel eronder. HookY = waar de hooktekst komt (op de naad tussen webcam en spel),
# OnderY = waar de ondertitels komen (in het spelbeeld, boven de knoppen van TikTok en YouTube).
function Bepaal-Layout($cam) {
    if ($cam) {
        if ($cam.W -ge 520) { $gx = 70;  $gw = 1180; $camY = 80;  $gameY = 660 }   # grote webcam
        else                { $gx = 110; $gw = 1380; $camY = 100; $gameY = 720 }   # kleine webcam
        if ($gx + $gw -gt $cam.X - 4) { $gw = $cam.X - 4 - $gx; if ($gw % 2) { $gw-- } }   # webcam niet in het spelbeeld
        $camH = [int][Math]::Round(1000.0 * $cam.H / $cam.W)
        if ($camY + $camH + 30 -gt $gameY) { $gameY = $camY + $camH + 30 }
        $gameH = [int][Math]::Round(1080.0 * 1080 / $gw)
        return [pscustomobject]@{ Cam = $true; Gx = $gx; Gw = $gw; CamY = $camY; CamH = $camH; GameY = $gameY; GameH = $gameH
            HookY = [int](($camY + $camH + $gameY) / 2); OnderY = [int][Math]::Min(1400, $gameY + $gameH * 0.68) }
    }
    $gameH = [int][Math]::Round(1080.0 * 1080 / 1380)
    $gameY = [int]((1920 - $gameH) / 2)
    return [pscustomobject]@{ Cam = $false; Gx = 110; Gw = 1380; CamY = 0; CamH = 0; GameY = $gameY; GameH = $gameH
        HookY = [int]($gameY - 150); OnderY = [int]($gameY + $gameH + 60) }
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
# Woorden (met tijden in de nieuwe clip) in stukjes van hoogstens 3 woorden / 16 tekens.
function Maak-Paginas($woorden) {
    $paginas = New-Object System.Collections.ArrayList
    $huidig = New-Object System.Collections.ArrayList
    $vorige = $null
    foreach ($w in @($woorden)) {
        $tekst = Ass-Tekst ([string]$w.w)
        if (-not $tekst) { continue }
        $lengte = (@($huidig | ForEach-Object { $_.T }) -join ' ').Length
        $nieuw = $false
        if ($huidig.Count -ge 3) { $nieuw = $true }
        elseif ($huidig.Count -gt 0 -and ($lengte + 1 + $tekst.Length) -gt 16) { $nieuw = $true }
        elseif ($vorige -and ([double]$w.s - $vorige.E) -gt 0.5) { $nieuw = $true }
        elseif ($vorige -and $vorige.T -match '[.!?]$') { $nieuw = $true }
        if ($nieuw -and $huidig.Count) { [void]$paginas.Add(@($huidig.ToArray())); $huidig = New-Object System.Collections.ArrayList }
        $o = [pscustomobject]@{ T = $tekst; S = [double]$w.s; E = [double]$w.e }
        [void]$huidig.Add($o); $vorige = $o
    }
    if ($huidig.Count) { [void]$paginas.Add(@($huidig.ToArray())) }
    return , $paginas
}
# Het hele ASS-bestand: de hooktekst (eerste seconden, op de naad) en de ondertitels, waarbij het woord
# dat gezegd wordt oplicht in de Kliplab-kleur.
function Maak-Ass($woorden, [string]$hook, [double]$hookTot, $lay, [string]$font) {
    $nl = "`r`n"
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('[Script Info]' + $nl + 'ScriptType: v4.00+' + $nl + 'PlayResX: 1080' + $nl + 'PlayResY: 1920' + $nl + 'WrapStyle: 0' + $nl + 'ScaledBorderAndShadow: yes' + $nl + $nl)
    [void]$sb.Append('[V4+ Styles]' + $nl + 'Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding' + $nl)
    [void]$sb.Append('Style: Onder,' + $font + ',76,&H00FFFFFF,&H00FFFFFF,&H00000000,&H96000000,-1,0,0,0,100,100,0,0,1,7,3,5,80,80,0,1' + $nl)
    [void]$sb.Append('Style: Hook,' + $font + ',70,&H00111111,&H00111111,&H0060F5C8,&H0060F5C8,-1,0,0,0,100,100,0,0,3,20,0,5,100,100,0,1' + $nl + $nl)
    [void]$sb.Append('[Events]' + $nl + 'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text' + $nl)
    $h = Ass-Tekst $hook
    if ($h -and $hookTot -gt 0) {
        [void]$sb.Append('Dialogue: 1,' + (Ass-Tijd 0) + ',' + (Ass-Tijd $hookTot) + ',Hook,,0,0,0,,{\pos(540,' + $lay.HookY + ')\fad(120,250)}' + $h + $nl)
    }
    $paginas = Maak-Paginas $woorden
    for ($i = 0; $i -lt $paginas.Count; $i++) {
        $p = @($paginas[$i])
        $eindP = $p[$p.Count - 1].E + 0.35
        if ($i + 1 -lt $paginas.Count) { $eindP = [Math]::Min($eindP, @($paginas[$i + 1])[0].S) }
        for ($j = 0; $j -lt $p.Count; $j++) {
            $van = $p[$j].S
            if ($j + 1 -lt $p.Count) { $tot = $p[$j + 1].S } else { $tot = $eindP }
            if ($tot -le $van + 0.04) { $tot = $van + 0.05 }
            $delen = for ($k = 0; $k -lt $p.Count; $k++) {
                if ($k -eq $j) { '{\c&H60F5C8&}' + $p[$k].T + '{\c&HFFFFFF&}' } else { $p[$k].T }
            }
            [void]$sb.Append('Dialogue: 0,' + (Ass-Tijd $van) + ',' + (Ass-Tijd $tot) + ',Onder,,0,0,0,,{\pos(540,' + $lay.OnderY + ')}' + ($delen -join ' ') + $nl)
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
# Het spelbeeld als filter: uitsnede ($gw breed, vanaf $gx) naar 1080 breed, met de zoom-stukken ingezoomd (1,25x).
function Spel-Filter([int]$gx, [int]$gw, $zoom) {
    $h = [int][Math]::Round(1080.0 * 1080 / $gw); if ($h % 2) { $h++ }
    $gewoon = "crop=$($gw):1080:$($gx):0,scale=1080:$($h)"
    if (-not $zoom -or @($zoom).Count -eq 0) { return "[c]$($gewoon)[game]" }
    $zw = [int][Math]::Floor($gw / 1.25); if ($zw % 2) { $zw-- }
    $zh = 864
    $zx = $gx + [int][Math]::Floor(($gw - $zw) / 2); $zy = [int](1080 - $zh) / 2
    $aan = (@($zoom) | ForEach-Object { 'between(t,' + (T $_[0]) + ',' + (T $_[1]) + ')' }) -join '+'
    return "[c]split=2[cn][cz];[cn]$($gewoon)[gn];[cz]crop=$($zw):$($zh):$($zx):$($zy),scale=1080:$($h)[gz];[gn][gz]overlay=0:0:enable='$($aan)'[game]"
}

# ---------- staande video maken ----------
# $plan: Start en Eind (seconden in de clip) en eventueel Teaser (begin, eind) die ervoor komt.
# $assNaam: ASS-bestand in de werkmap (leeg = geen ondertitels en geen hooktekst).
function Maak-Video([string]$pad, $plan, $cam, [string]$doel, [string]$assNaam = '') {
    $fontDeel = ''
    if ($env:WINDIR -and (Test-Path -LiteralPath (Join-Path (Join-Path $env:WINDIR 'Fonts') 'arialbd.ttf'))) { $fontDeel = "fontfile='C\:/Windows/Fonts/arialbd.ttf':" }
    # @kanaal onderin (alleen als dat in de instellingen aan staat). Anders een filter dat niets doet.
    $tekst = 'null'
    if ($watermerk -and $kanaal -match '^[A-Za-z0-9_.]+$') { $tekst = "drawtext=$($fontDeel)text=@$($kanaal):fontcolor=white:fontsize=64:borderw=4:bordercolor=0xE8551C:x=(w-tw)/2:y=h-230" }
    $bg = '[a]crop=1380:1080:110:0,scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,boxblur=30:2,eq=brightness=-0.2[bg]'
    $af = 'pan=stereo|c0=0.75*c0+0.25*c1|c1=0.25*c0+0.75*c1,highpass=f=90,equalizer=f=2800:t=q:w=1.0:g=4,equalizer=f=200:t=q:w=1.0:g=-2,acompressor=threshold=-32dB:ratio=5:attack=8:release=300:makeup=6,loudnorm=I=-14:LRA=7:TP=-1.5,aresample=48000'
    $start = [double]$plan.Start; $eind = [double]$plan.Eind
    $arg = @('-hide_banner', '-nostats', '-nostdin', '-loglevel', 'error', '-y')
    $voor = ''; $vin = '[0:v]'; $ain = '[0:a:0]'
    if ($plan.Teaser) {
        # Met teaser: eerst het hoogtepunt, dan het verhaal. Twee keer hetzelfde bestand als invoer (elk vanaf
        # zijn eigen begin), zodat ffmpeg niet het hele verhaal in het geheugen hoeft te bewaren.
        $ta = [double]$plan.Teaser[0]; $tl = [double]$plan.Teaser[1] - $ta
        $arg += @('-ss', (T $ta), '-t', (T $tl), '-i', $pad)
        if ($start -gt 0) { $arg += @('-ss', (T $start)) }
        $arg += @('-t', (T ($eind - $start)), '-i', $pad)
        $voor = "[0:a:0]afade=t=out:st=$(T ([Math]::Max(0, $tl - 0.06))):d=0.06[a1];[1:a:0]afade=t=in:d=0.06[a2];[0:v][a1][1:v][a2]concat=n=2:v=1:a=1[vin][ain];"
        $vin = '[vin]'; $ain = '[ain]'
    } else {
        if ($start -gt 0) { $arg += @('-ss', (T $start)) }
        $arg += @('-t', (T ($eind - $start)), '-i', $pad)
    }
    $lay = Bepaal-Layout $cam
    if ($cam) {
        $fc = "$($vin)scale=1920:1080,setsar=1,split=3[a][b][c];$bg;[b]crop=$($cam.W):$($cam.H):$($cam.X):$($cam.Y),scale=1000:-2[cam];$(Spel-Filter $lay.Gx $lay.Gw $plan.Zoom);[bg][cam]overlay=(W-w)/2:$($lay.CamY)[t1];[t1][game]overlay=0:$($lay.GameY)[t2]"
    } else {
        $fc = "$($vin)scale=1920:1080,setsar=1,split=2[a][c];$bg;$(Spel-Filter 110 1380 $plan.Zoom);[bg][game]overlay=0:(H-h)/2[t2]"
    }
    if ($assNaam) { $fc += ";[t2]$($tekst)[t3];[t3]subtitles=filename=$($assNaam):fontsdir=fonts[v]" }
    else { $fc += ";[t2]$($tekst)[v]" }
    $fc = $voor + $fc + ";$($ain)$($af)[au]"
    $arg += @('-filter_complex', $fc, '-map', '[v]', '-map', '[au]',
        '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '21', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', $doel)
    # In de werkmap starten: daar staan het ASS-bestand en de lettertypes.
    return (Start-Tool $Ffmpeg $arg $werk)
}

# ---------- viraal: sterke start en ondertitels (viraal.py) ----------
# Extra gegevens van de momenten-zoeker (soort moment en waar het in de clip zit), uit de kniplijsten.
function Lees-Momentinfo {
    $info = @{}
    foreach ($f in @(Get-ChildItem -LiteralPath $knippenMap -File -Filter '*.txt' -ErrorAction SilentlyContinue)) {
        try { $regels = [IO.File]::ReadAllLines($f.FullName) } catch { continue }
        foreach ($r in $regels) {
            if ($r.StartsWith('#')) { continue }
            $d = $r.Split(';')
            if ($d.Count -lt 7) { continue }
            $naam = Kliplab-Clipnaam ($d[2].Trim() -replace '\.mp4$', '')
            $info[$naam] = [pscustomobject]@{ Soort = $d[3].Trim(); Van = (Getal $d[4]); Tot = (Getal $d[5]); Score = (Getal $d[6]) }
        }
    }
    return $info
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
# Vraagt viraal.py om het beste stuk (sterke start) en de woorden met tijden. $null = lukt niet (dan zoals vroeger).
function Vraag-Viraal([string]$pad, [double]$start, [double]$eind, $mi, [string]$prompt) {
    if (-not $script:py -or -not (Test-Path -LiteralPath $viraalScript)) { return $null }
    $arg = @('-E', '-P', $viraalScript, $pad, '--start', (T $start), '--eind', (T $eind), '--ffmpeg', $Ffmpeg, '--max', [string]$maxSeconden)
    if ($sterkeStart) { $arg += '--sterk' }
    if ($ondertitelsAan) {
        $arg += @('--ondertitels', '--model', $whisperModel, '--taal', 'nl')
        if ($prompt) { $arg += @('--prompt', $prompt) }
    }
    if ($mi -and $mi.Tot -gt $mi.Van) { $arg += @('--moment', ((T $mi.Van) + ',' + (T $mi.Tot))) }
    # Eenmalig: faster-whisper haalt het taalmodel op (ongeveer een halve GB). Daarom ruim de tijd.
    $env:HF_HUB_DISABLE_SYMLINKS_WARNING = '1'; $env:HF_HUB_DISABLE_TELEMETRY = '1'; $env:PYTHONIOENCODING = 'utf-8'
    $r = Start-Tool $script:py $arg '' 1500
    $j = $null
    try { $m = [regex]::Match([string]$r.Uit, '\{[\s\S]*\}'); if ($m.Success) { $j = $m.Value | ConvertFrom-Json } } catch { $j = $null }
    if (-not $j -or $j.fout) {
        $waarom = ''
        if ($j -and $j.fout) { $waarom = [string]$j.fout } else { $waarom = (([string]$r.Fout).Trim() -split "`n" | Select-Object -Last 1) }
        Zeg ('  Sterke start en ondertitels lukten niet (' + $waarom + '). Ik maak de clip zoals vroeger.')
        return $null
    }
    if ($j.ondertitel_fout) { Zeg ('  Ondertitels lukten niet: ' + [string]$j.ondertitel_fout + ' (de clip komt er zonder ondertitels).') }
    return $j
}
# Viraal-score van 0 tot 100: begint de clip sterk, hoe groot is het hoogtepunt, wordt er gepraat,
# is de lengte goed, en (met een Claude-sleutel) het cijfer van Claude. -1 = onbekend.
function Bereken-Score($vi, $oordeel) {
    $cl = -1.0
    if ($oordeel -and $null -ne $oordeel.viraal) { try { $cl = [Math]::Max(0.0, [Math]::Min(1.0, ([double]$oordeel.viraal - 1) / 9.0)) } catch { $cl = -1.0 } }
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
    if ($cl -ge 0) { $s = 0.25 * $hook + 0.20 * $piek + 0.10 * $spraak + 0.15 * $lengte + 0.30 * $cl }
    else { $s = 0.35 * $hook + 0.30 * $piek + 0.15 * $spraak + 0.20 * $lengte }
    return [int][Math]::Round(100 * $s)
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
function Klaar-Opnieuw([string]$naam) { Remove-Item -LiteralPath (Join-Path $opnieuwMap ($naam + '.txt')) -Force -ErrorAction SilentlyContinue }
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
function Wegzetten([string]$pad) {
    if (-not (Test-Path -LiteralPath $pad)) { return }
    New-Item -ItemType Directory -Force -Path $oudMap | Out-Null
    $naam = Split-Path $pad -Leaf
    $doelPad = Join-Path $oudMap $naam
    if (Test-Path -LiteralPath $doelPad) {
        $doelPad = Join-Path $oudMap ([IO.Path]::GetFileNameWithoutExtension($naam) + ' (' + (Get-Date).ToString('yyyyMMdd-HHmmss', $inv) + ')' + [IO.Path]::GetExtension($naam))
    }
    Move-Item -LiteralPath $pad -Destination $doelPad -ErrorAction Stop
}

# Of de video goed gemaakt is (ffmpeg zonder fout en een video van meer dan 1 seconde).
function Test-Gemaakt($r, [string]$pad) {
    if ($r.Code -ne 0 -or -not (Test-Path -LiteralPath $pad)) { return $false }
    $check = Start-Tool $Ffprobe @('-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', $pad)
    return ((Getal (([string]$check.Uit).Trim())) -gt 1)
}
function Korte-Fout($r) { $f = ([string]$r.Fout).Trim(); if ($f.Length -gt 300) { $f = $f.Substring(0, 300) }; return $f }

if ($AlleenFuncties) { return }   # alleen de functies laden (voor de tests)

# =====================================================================================
# Start
# =====================================================================================
if ((Lees-Mislukt) -ge 3) {
    Zeg-Eenmalig ('Staande clips: gepauzeerd, het maken ging 3 keer achter elkaar mis (zie de regels hierboven). Verwijder ' + $misluktPad + ' om het opnieuw te proberen.')
    return
}
if (-not (Test-Path -LiteralPath $socials) -or -not (Test-Path -LiteralPath $lijstPad)) {
    Zeg-Eenmalig ('Staande clips: map "' + $socials + '" of verwerkt.txt niet gevonden. Ik maak niets tot die er weer is.')
    return
}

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
    $opnieuw[(Kliplab-Clipnaam $f.BaseName)] = $true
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
        $isOpnieuw = $opnieuw.ContainsKey($n)
        if (-not $isOpnieuw) {
            if ($gedaan.ContainsKey($n)) { continue }
            if (Test-Path -LiteralPath (Join-Path $socials ($n + ' - staand.mp4'))) { continue }
            if ($gedaan.ContainsKey($oudeN) -or (Test-Path -LiteralPath (Join-Path $socials ($oudeN + ' - staand.mp4')))) { continue }
        }
        if ($f.LastWriteTime -gt (Get-Date).AddMinutes(-2)) { continue }     # wordt nog geschreven
        $soort = 'F9-clip'; if ($n -match ' moment \d+$') { $soort = 'AI-clip' }
        [void]$nieuw.Add([pscustomobject]@{ Naam = $n; Pad = $f.FullName; Soort = $soort; Grootte = $f.Length; Opnieuw = $isOpnieuw })
    }
}
# Briefjes van clips waarvan het origineel nergens meer staat: weghalen, anders blijven ze hangen.
foreach ($n in @($opnieuw.Keys)) {
    if (-not $gezien.ContainsKey($n)) { Zeg ('Opnieuw maken kan niet: het origineel van ' + $n + ' is niet gevonden. De clip blijft zoals hij was.'); Klaar-Opnieuw $n }
}
if ($nieuw.Count -eq 0) { Zeg-Eenmalig 'Staande clips: alles is bij.'; return }
$aantalOpnieuw = @($nieuw | Where-Object { $_.Opnieuw }).Count
$aantalNieuw = $nieuw.Count - $aantalOpnieuw
$telTekst = @()
if ($aantalNieuw) { $telTekst += ([string]$aantalNieuw + ' nieuwe clip(s) te doen') }
if ($aantalOpnieuw) { $telTekst += ([string]$aantalOpnieuw + ' clip(s) opnieuw te maken') }
Zeg-Eenmalig ('Staande clips: ' + ($telTekst -join ' en ') + '.')

$sleutel = Lees-Sleutel
New-Item -ItemType Directory -Force -Path $werk | Out-Null
$momentInfo = Lees-Momentinfo
$script:py = Zoek-Python
if (-not $script:py) { Zeg '  Sterke start en ondertitels: Python met de momenten-zoeker niet gevonden (Kliplab > Instellingen > Installeren). Clips worden gemaakt zoals vroeger.' }
# Een paar woorden die Whisper helpen de juiste namen te schrijven.
$whisperPrompt = ''
$gameNamen = @(); try { $gameNamen = @($cfg.Games | Where-Object { $_ } | ForEach-Object { [string]$_ }) } catch { }
if ($kanaal -or $gameNamen.Count) {
    $whisperPrompt = 'Gamestream'
    if ($kanaal) { $whisperPrompt += ' van ' + $kanaal }
    if ($gameNamen.Count) { $whisperPrompt += '. ' + ($gameNamen -join ', ') }
    $whisperPrompt += '.'
}

# Nieuwe clips eerst, daarna pas de clips die opnieuw gemaakt worden.
foreach ($clip in @($nieuw | Sort-Object Opnieuw, Naam | Select-Object -First $Max)) {
    $n = $clip.Naam
    if ($clip.Opnieuw) { Zeg ('Staande clip opnieuw maken: ' + $n + ' (' + $clip.Soort + ')...') }
    else { Zeg ('Staande clip: ' + $n + ' (' + $clip.Soort + ') bekijken...') }
    $a = Analyseer $clip.Pad

    # Kapot of saai?
    if ($a.Duur -le 0) {
        # ffprobe kon de clip niet lezen: niet op de lijst zetten (kan ook aan ffmpeg liggen), later opnieuw.
        Zeg ('  Kon ' + $n + ' niet lezen. Ik probeer het later opnieuw.')
        Zet-Mislukt ((Lees-Mislukt) + 1); break
    }
    if ($a.Fouten -gt 30) {
        if ($clip.Opnieuw) { Klaar-Opnieuw $n; Zeg ('  Origineel beschadigd, ' + $n + ' blijft zoals hij was.'); continue }
        Op-Lijst ($n + ' (bestand beschadigd, niet te openen - haal deze regel weg om opnieuw te proberen)')
        Zeg ('  Beschadigd bestand, overgeslagen: ' + $n); continue
    }
    if ($a.Code -ne 0 -or ($a.Audio -and -not $a.Gemeten)) {
        # De meting zelf ging mis: niets op de lijst zetten, later opnieuw.
        Zeg ('  Meten lukte niet bij ' + $n + '. Ik probeer het later opnieuw.')
        Zet-Mislukt ((Lees-Mislukt) + 1); break
    }
    if (-not $a.Audio) {
        if ($clip.Opnieuw) { Klaar-Opnieuw $n; Zeg ('  Geen geluid, ' + $n + ' blijft zoals hij was.'); continue }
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
    $mi = $null; if ($momentInfo.ContainsKey($n)) { $mi = $momentInfo[$n] }
    $vi = $null
    if (-not $reden) { $vi = Vraag-Viraal $clip.Pad $start $eind $mi $whisperPrompt }
    $plan = [pscustomobject]@{ Start = $start; Eind = $eind; Teaser = $null; Zoom = @() }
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
    $teaserLen = 0.0; if ($plan.Teaser) { $teaserLen = $plan.Teaser[1] - $plan.Teaser[0] }
    $nieuweDuur = $teaserLen + ($plan.Eind - $plan.Start)
    if ($autoZoom -and (Zoom-Bij $n)) { $plan.Zoom = Bepaal-Zoom $vi $plan $teaserLen $nieuweDuur }
    # De woorden uit het verhaal, met de tijden in de nieuwe clip (na de teaser).
    $woorden = New-Object System.Collections.ArrayList
    if ($vi -and $vi.woorden) {
        foreach ($w in @($vi.woorden)) {
            $ws = [double]$w.s; $we = [double]$w.e
            if ($ws -lt $plan.Start - 0.05 -or $ws -ge $plan.Eind) { continue }
            [void]$woorden.Add([pscustomobject]@{ w = [string]$w.w; s = $teaserLen + [Math]::Max(0, $ws - $plan.Start); e = $teaserLen + ([Math]::Min($plan.Eind, $we) - $plan.Start) })
        }
    }
    $gezegd = (@($woorden | ForEach-Object { $_.w }) -join ' ')

    $titelInfo = Zoek-Titel $clip
    $oordeel = $null
    $hookSoort = ''; if ($hookAan) { $hookSoort = Kies-HookSoort $n }
    if (-not $reden -and $sleutel) {
        $oordeel = Vraag-Claude $sleutel $clip.Pad $plan.Start $plan.Eind $a $titelInfo $gezegd $hookSoort
        if ($oordeel -and $oordeel.saai -eq $true) {
            $reden = [string]$oordeel.reden
            if (-not $reden) { $reden = 'volgens Claude gebeurt er te weinig' }
        }
    }
    if ($reden) {
        $reden = ($reden -replace '[\(\)\r\n]', ' ').Trim()
        if ($clip.Opnieuw) {
            # De clip stond al klaar: niet zomaar uit de wachtrij halen. De oude versie blijft staan.
            Klaar-Opnieuw $n
            Zeg ('  Opnieuw maken: ' + $n + ' blijft zoals hij was (' + $reden + ').'); continue
        }
        Op-Lijst ($n + ' (saai, overgeslagen: ' + $reden + ')')
        Zeg ('  Saai, overgeslagen: ' + $n + ' (' + $reden + ')'); continue
    }
    $score = Bereken-Score $vi $oordeel
    $label = Score-Label $score
    $hook = ''
    if ($hookAan) {
        if ($oordeel -and [string]$oordeel.hook) {
            $hook = [string]$oordeel.hook
            $hs = ([string]$oordeel.hooksoort).Trim().ToLower()
            if ($HookSoorten.Contains($hs)) { $hookSoort = $hs }
        }
        elseif ($titelInfo) { $hook = [string]$titelInfo.Titel; $hookSoort = 'titel' }
    }
    if (-not $hook) { $hookSoort = '' }

    # Webcam zoeken en de staande video maken
    $midden = $plan.Start + ($plan.Eind - $plan.Start) / 2
    $cam = Zoek-Webcam $clip.Pad @($midden, ($plan.Start + ($plan.Eind - $plan.Start) * 0.25), ($plan.Start + ($plan.Eind - $plan.Start) * 0.75))
    if ($cam) { $camTekst = 'webcam op x=' + $cam.X + ', y=' + $cam.Y + ' (' + $cam.W + 'x' + $cam.H + ')' } else { $camTekst = 'geen webcam gevonden, alleen spelbeeld' }
    $planTekst = (T $plan.Start) + ' tot ' + (T $plan.Eind) + ' s'
    if ($plan.Teaser) { $planTekst = 'eerst het hoogtepunt (' + (T $plan.Teaser[0]) + ' tot ' + (T $plan.Teaser[1]) + ' s), dan ' + $planTekst }
    $doel = Join-Path $socials ($n + ' - staand.mp4')
    $txt  = Join-Path $socials ($n + ' - tekst.txt')
    $infoPad = Join-Path $socials ($n + ' - info.json')
    if ($Proef) {
        Zeg ('  Zou ' + $(if ($clip.Opnieuw) { 'opnieuw ' } else { '' }) + 'maken: ' + $doel + ' (' + $planTekst + ', ' + [Math]::Round($nieuweDuur) + ' s, ' + $camTekst + ', viraal-score ' + $score + ', ' + $woorden.Count + ' woorden ondertitel' + $(if ($hook) { ', hook (' + $hookSoort + '): ' + $hook } else { '' }) + $(if (@($plan.Zoom).Count) { ', zoom op ' + ((@($plan.Zoom) | ForEach-Object { (T $_[0]) + '-' + (T $_[1]) + ' s' }) -join ' en ') } else { '' }) + ')')
        continue
    }
    # Hooktekst en ondertitels (alleen als ffmpeg ze kan tekenen).
    $assNaam = ''
    if (($hook -or $woorden.Count) -and (Heeft-Libass)) {
        if (-not $script:fontNaam) { $script:fontNaam = Zet-Lettertype }
        $hookTot = [Math]::Min(4.0, [Math]::Max(3.0, $teaserLen + 1.5))
        $ass = Maak-Ass $woorden $hook $hookTot (Bepaal-Layout $cam) $script:fontNaam
        [IO.File]::WriteAllText((Join-Path $werk 'onder.ass'), $ass, (New-Object System.Text.UTF8Encoding($false)))
        $assNaam = 'onder.ass'
    } elseif ($hook -or $woorden.Count) { Zeg '  Deze ffmpeg kan geen tekst in beeld zetten (libass ontbreekt): de clip komt er zonder hooktekst en ondertitels.' }
    $tmp = Join-Path $werk ($n + ' - staand.mp4')
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
    $r = Maak-Video $clip.Pad $plan $cam $tmp $assNaam
    $ok = Test-Gemaakt $r $tmp
    if (-not $ok -and ($assNaam -or $plan.Teaser -or @($plan.Zoom).Count)) {
        # Ging het mis met de tekst, de teaser of de zoom? Dan nog een keer op de oude manier, zodat er wel een clip komt.
        Zeg ('  Maken met hooktekst/ondertitels/teaser/zoom lukte niet (' + (Korte-Fout $r) + '). Ik maak hem zonder.')
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
        $plan = [pscustomobject]@{ Start = $plan.Start; Eind = $plan.Eind; Teaser = $null; Zoom = @() }
        $assNaam = ''; $teaserLen = 0.0; $nieuweDuur = $plan.Eind - $plan.Start
        $r = Maak-Video $clip.Pad $plan $cam $tmp ''
        $ok = Test-Gemaakt $r $tmp
    }
    if (-not $ok) {
        Zeg ('  Maken mislukt: ' + $n + ' ' + (Korte-Fout $r))
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
        if ($clip.Opnieuw) { Klaar-Opnieuw $n; Zeg ('  ' + $n + ' blijft zoals hij was.') }
        Zet-Mislukt ((Lees-Mislukt) + 1); break
    }
    if ($clip.Opnieuw) {
        # Pas wisselen als de oude versie niet net gepost wordt; anders de volgende keer opnieuw proberen.
        $oud = @($doel, (Join-Path $socials (($n -replace '^Kliplab ', 'Replay ') + ' - staand.mp4'))) + @(Zoek-Vandaagversies $n | Where-Object { $_ -like '*.mp4' })
        if (@($oud | Where-Object { In-Gebruik $_ }).Count) {
            Zeg ('  Opnieuw maken van ' + $n + ' wacht: de oude versie is nu in gebruik (wordt misschien net gepost). Ik probeer het straks opnieuw.')
            Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue; continue
        }
        $weg = 0
        $oudeN = $n -replace '^Kliplab ', 'Replay '   # oude versie met de oude naam gaat ook weg
        $oudeNaam = @((Join-Path $socials ($oudeN + ' - staand.mp4')), (Join-Path $socials ($oudeN + ' - tekst.txt')), (Join-Path $socials ($oudeN + ' - info.json')))
        foreach ($p in @($doel, $txt, $infoPad) + $oudeNaam + @(Zoek-Vandaagversies $n)) {
            if (-not (Test-Path -LiteralPath $p)) { continue }
            try { Wegzetten $p; $weg++ } catch { Zeg ('  Wegzetten lukte niet: ' + $p + ' (' + $_.Exception.Message + ')') }
        }
        if (Test-Path -LiteralPath $doel) {
            Zeg ('  Opnieuw maken van ' + $n + ' wacht: de oude versie kon niet weg. Ik probeer het straks opnieuw.')
            Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue; continue
        }
        if ($weg) { Zeg ('  ' + $weg + ' oude bestand(en) van ' + $n + ' staan nu in ' + $oudMap) }
    }
    # Eerst de tekst en de gegevens voor de Clip-poster, dan pas de video (dan ziet de poster nooit een clip
    # zonder tekst of score).
    $soort = $clip.Soort
    if ($mi -and $mi.Soort) { $soort = $mi.Soort } elseif ($clip.Soort -eq 'F9-clip') { $soort = 'zelf geknipt (F9)' }
    # Game hier al bepalen: hij gaat ook in info.json (om later per game te leren wat werkt).
    $game = ''
    if ($oordeel -and [string]$oordeel.game) { $game = [string]$oordeel.game } elseif ($titelInfo) { $game = $titelInfo.Game }
    # Anders de game van de stream (die je bij een eerdere clip van deze stream koos, of die Kliplab afleidde).
    if (-not $game) { try { $game = Kliplab-StreamGame $hulp $n } catch { } }
    # Wat er met deze clip gedaan is. De Clip-poster bewaart dit bij de post, zodat de cijfers later laten zien wat werkt.
    $edits = @()
    if ($vi -and [string]$vi.keuze -and [string]$vi.keuze -ne 'heel') { $edits += 'sterke start' }
    if ($plan.Teaser) { $edits += 'teaser' }
    if ($hook -and $assNaam) { $edits += 'hooktekst' }
    if ($assNaam -and $woorden.Count -gt 0) { $edits += 'ondertitels' }
    if (@($plan.Zoom).Count) { $edits += 'zoom' }
    $info = [ordered]@{
        versie = 2; naam = $n; soort = $soort; score = $score; label = $label; hook = $hook
        hooksoort = $(if ($hook -and $assNaam) { $hookSoort } else { '' }); zoom = @($plan.Zoom).Count; edits = @($edits); game = $game
        teaser = [bool]$plan.Teaser; ondertitels = ([bool]$assNaam -and $woorden.Count -gt 0); duur = [Math]::Round($nieuweDuur, 1)
        claude = $(if ($oordeel -and $null -ne $oordeel.viraal) { [string]$oordeel.viraal } else { '' })
        waarom = $(if ($oordeel) { [string]$oordeel.waarom } else { '' })
        keuze = $(if ($vi) { [string]$vi.keuze } else { '' }); gemaakt = (Get-Date).ToString('yyyy-MM-dd HH:mm', $inv)
    }
    try { [IO.File]::WriteAllText($infoPad, (([pscustomobject]$info) | ConvertTo-Json -Depth 3), (New-Object System.Text.UTF8Encoding($false))) } catch { Zeg ('  Score bewaren lukte niet: ' + $_.Exception.Message) }

    # Tekst met hashtags
    $emoji = [char]::ConvertFromUtf32(0x1F3AE)
    if ($oordeel -and [string]$oordeel.tekst) {
        $onder = [string]$oordeel.tekst
        $tags = [string]$oordeel.hashtags
    } else {
        if ($titelInfo) { $onder = $titelInfo.Titel + ' ' + $emoji } else { $onder = 'Weer een moment uit de stream! ' + $emoji }
        $tags = $kanaalTag
        $gt = Game-Hashtag $game; if ($gt) { $tags += ' ' + $gt }
        if ($vasteTags) { $tags += ' ' + $vasteTags }
    }
    if ($kanaalTag -and $tags -notmatch [regex]::Escape($kanaalTag)) { $tags = $kanaalTag + ' ' + $tags }
    [IO.File]::WriteAllText($txt, ($onder.Trim() + "`r`n`r`n" + $tags.Trim() + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))

    try { Move-Item -LiteralPath $tmp -Destination $doel -Force -ErrorAction Stop }
    catch {
        Zeg ('  Klaarzetten lukte niet: ' + $n + ' (' + $_.Exception.Message + '). Ik probeer het later opnieuw.')
        Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue
        Zet-Mislukt ((Lees-Mislukt) + 1); break
    }
    if ($clip.Opnieuw) {
        # De clip stond al in de wachtrij: meteen klaar om te posten (de Clip-poster wacht anders 3 minuten).
        try { $oudTijd = (Get-Date).AddMinutes(-10); $fi = Get-Item -LiteralPath $doel; $fi.CreationTime = $oudTijd; $fi.LastWriteTime = $oudTijd } catch { }
        Klaar-Opnieuw $n
    }
    Zet-Mislukt 0

    $extra = @()
    if ($clip.Opnieuw) { $extra += 'opnieuw gemaakt' }
    if ($geknipt) { $extra += $geknipt }
    if ($plan.Teaser) { $extra += 'hoogtepunt eerst' } elseif ($vi -and $sterkeStart) { $extra += 'sterke start' }
    if ($info.ondertitels) { $extra += 'ondertitels' }
    if ($score -ge 0) { $extra += ('viraal-score ' + $score) }
    $regel = $n; if ($extra.Count) { $regel += ' (' + ($extra -join ', ') + ')' }
    Op-Lijst $regel
    Zeg ('  Klaar: ' + $n + ' - staand.mp4 (' + $clip.Soort + ', ' + [Math]::Round($nieuweDuur) + ' s, ' + $planTekst + ', ' + $camTekst + $(if ($score -ge 0) { ', viraal-score ' + $score + ' ' + $label } else { '' }) + ')')
}
