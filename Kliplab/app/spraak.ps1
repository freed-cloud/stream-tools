# Kliplab - spraakcommando tijdens de stream: zeg "Kliplab, clip dat" en de laatste 30 seconden worden een clip.
#  1. spraak.py luistert mee met de microfoons die in OBS staan, alleen als OBS streamt of opneemt. Het herkennen
#     gebeurt op deze pc met een heel klein spraakmodel; er wordt geen geluid bewaard of verstuurd.
#  2. Hoort hij het commando, dan laat hij OBS de replaybuffer bewaren en zet hij een opdracht in Hulp\Spraak.
#  3. De clip-hulp knipt met die opdracht de clip (Knip-Spraak): uit de replay, dus meteen. Staat de replaybuffer uit,
#     dan uit de opname zodra die klaar is. Daarna gaat hij dezelfde weg als elke clip: staande versie, keuren, posten.
# Staat uit tot je het aanzet bij Instellingen > Deze pc (SpraakClip). De onderdelen (ongeveer 55 MB) worden dan een keer
# opgehaald, in een eigen map, zodat de momenten-zoeker er geen last van heeft.

$SpraakSec = 30.0            # zo lang wordt de clip (het stuk voor het commando)
$SpraakVoor = 0.3            # zoveel eerder stoppen dan het commando, anders hoor je het begin ervan nog
$SpraakEersteNr = 51         # momenten van de zoeker zijn 01 t/m 10; die van je stem beginnen hier
$KliplabSpraakLib = Join-Path $env:LOCALAPPDATA 'Kliplab\spraak'
$KliplabSpraakOnderdelen = [ordered]@{
    Pip = 'sherpa-onnx==2.0.4 sherpa-onnx-core==2.0.4 sounddevice==0.5.6 cffi==2.1.1'
    ModelUrl = 'https://github.com/k2-fsa/sherpa-onnx/releases/download/kws-models/sherpa-onnx-kws-zipformer-zh-en-3M-2025-12-20.tar.bz2'
    ModelSha = '68447f4fbc67e70eee3a93961f36e81e98f47aef73ce7e7ca00885c6cd3616a6'
}
$SpraakInv = [Globalization.CultureInfo]::InvariantCulture

function Spraak-Map([string]$hulp) { return (Join-Path $hulp 'Spraak') }
function Spraak-MomentenPad([string]$hulp) { return (Join-Path (Spraak-Map $hulp) 'momenten.txt') }
# Staat het vinkje aan? Elke keer opnieuw gelezen: het werkt dan meteen.
function Spraak-Aan([string]$cfgPad) {
    try { return [bool]([IO.File]::ReadAllText($cfgPad, [Text.Encoding]::UTF8) | ConvertFrom-Json).SpraakClip } catch { return $false }
}
# De stand van het luisteren (status.json). $null = er luistert nu niets (elke 10 seconden komt er een teken).
function Spraak-Status([string]$hulp, [datetime]$nu = (Get-Date)) {
    try { $j = [IO.File]::ReadAllText((Join-Path (Spraak-Map $hulp) 'status.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json } catch { return $null }
    $oud = ($nu.ToUniversalTime() - (Spraak-Tijd $j.tijd).ToUniversalTime()).TotalSeconds
    $j | Add-Member -NotePropertyName Leeft -NotePropertyValue ($oud -lt 90 -and @('luistert', 'wacht') -contains [string]$j.toestand -or ($oud -lt 45 -and [string]$j.toestand -eq 'fout')) -Force
    # Een fout van net: ook als het luisteren daarna gestopt is (dan komt er geen nieuw teken meer).
    $j | Add-Member -NotePropertyName NetFout -NotePropertyValue ([string]$j.toestand -eq 'fout' -and $oud -lt 180) -Force
    return $j
}
# Stopte het luisteren zonder zelf te zeggen waarom, dan zet de clip-hulp het erbij.
function Spraak-ZetFout([string]$hulp, [string]$tekst, [datetime]$nu = (Get-Date)) {
    $t = [Math]::Round(($nu.ToUniversalTime() - [datetime]::new(1970, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)).TotalSeconds)
    New-Item -ItemType Directory -Force -Path (Spraak-Map $hulp) | Out-Null
    [IO.File]::WriteAllText((Join-Path (Spraak-Map $hulp) 'status.json'), (@{ clips = 0; laatste = ''; tijd = $t; toestand = 'fout'; tekst = $tekst } | ConvertTo-Json), (New-Object Text.UTF8Encoding($false)))
}
function Spraak-Tijd($sec) { return ([datetime]::new(1970, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)).AddSeconds([double]$sec).ToLocalTime() }
# Een regel voor bij het vinkje, in gewone taal.
function Spraak-Tekst([string]$hulp, [bool]$aan, [string]$lib = $KliplabSpraakLib, [datetime]$nu = (Get-Date)) {
    if (-not $aan) { return 'Alles blijft op deze pc: er wordt geen geluid bewaard of verstuurd. De eerste keer haalt Kliplab ongeveer 55 MB op.' }
    if (-not (Spraak-Klaar $lib)) { return 'Kliplab haalt de onderdelen op (ongeveer 55 MB). Dit duurt een paar minuten.' }
    $s = Spraak-Status $hulp $nu
    $t = 'Werkt als OBS open is en je streamt of opneemt.'
    if ($s -and ($s.Leeft -or [string]$s.toestand -eq 'fout') -and [string]$s.tekst) { $t = [string]$s.tekst }
    if ($s -and [string]$s.laatste) { $t += ' Laatste commando: ' + [string]$s.laatste + '.' }
    return $t
}

# ---------- onderdelen ----------
function Spraak-KlaarPad([string]$lib = $KliplabSpraakLib) { return (Join-Path $lib ('klaar-' + $KliplabSpraakOnderdelen.ModelSha.Substring(0, 8) + '-2.0.4.txt')) }
function Spraak-Klaar([string]$lib = $KliplabSpraakLib) { return (Test-Path -LiteralPath (Spraak-KlaarPad $lib)) }
function Spraak-Voer([string]$exe, [string]$argumenten, [int]$sec) {
    $p = Start-Process -FilePath $exe -ArgumentList $argumenten -WindowStyle Hidden -PassThru
    $null = $p.Handle
    if (-not $p.WaitForExit($sec * 1000)) { try { $p.Kill() } catch { }; return 1 }
    return $p.ExitCode
}
# Haalt de onderdelen op. Geeft '' als het gelukt is, anders waarom niet.
function Installeer-Spraak([string]$python, [string]$lib = $KliplabSpraakLib) {
    $zip = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-spraakmodel.tar.bz2'
    try {
        $pip = Join-Path $lib 'lib'; $model = Join-Path $lib 'model'
        foreach ($m in $pip, $model) { if (Test-Path -LiteralPath $m) { Remove-Item -LiteralPath $m -Recurse -Force } }
        New-Item -ItemType Directory -Force -Path $lib | Out-Null
        if ((Spraak-Voer $python ('-E -P -m pip install --disable-pip-version-check --only-binary=:all: --target "' + $pip + '" ' + $KliplabSpraakOnderdelen.Pip) 900) -ne 0) { return 'de spraakherkenner installeren lukte niet' }
        Download-Gecontroleerd $KliplabSpraakOnderdelen.ModelUrl $KliplabSpraakOnderdelen.ModelSha $zip
        if ((Spraak-Voer $python ('-E -P "' + (Join-Path $PSScriptRoot 'spraak.py') + '" --uitpakken "' + $zip + '" --model "' + $model + '"') 120) -ne 0) { return 'het spraakmodel uitpakken lukte niet' }
        [IO.File]::WriteAllText((Spraak-KlaarPad $lib), 'ok')
        return ''
    } catch { return $_.Exception.Message }
    finally { Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue }
}

# ---------- knippen ----------
# Bij welke opname hoort dit commando? De opname die al liep, en waarvan de teller van OBS klopt met de klok (een pauze in
# de opname mag: dan loopt de teller achter). Geeft het bestand of $null.
function Spraak-Opname([string]$videos, [datetime]$begin, [double]$sec) {
    $beste = $null; $verschil = [double]::MaxValue
    foreach ($f in @(Get-ChildItem -LiteralPath $videos -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}\.(mp4|mkv|mov|flv|ts)$' })) {
        $t = [datetime]::ParseExact($f.BaseName, 'yyyy-MM-dd HH-mm-ss', $SpraakInv)
        $v = ($begin - $t).TotalSeconds - $sec
        if ($v -lt -10 -or $v -gt 14400) { continue }
        if ($v -lt $verschil) { $verschil = $v; $beste = $f }
    }
    return $beste
}
# Welk stuk van de replay? OBS bewaart tot het moment van bewaren; het commando zit dus aan het eind en valt eraf.
# Geeft @(begin, eind) in seconden, of $null als er te weinig voor zit.
function Spraak-ReplayStuk($o, [double]$duur) {
    $eind = $duur - ([double]$o.replay_bewaard - [double]$o.begin) - $SpraakVoor
    $eind = [Math]::Min($duur, $eind); $van = [Math]::Max(0.0, $eind - $SpraakSec)
    if ($eind - $van -lt 10) { return $null }
    return @($van, $eind)
}
# De replays (bestandsnamen) waar nog een clip uit moet komen.
function Spraak-Replays([string]$hulp) {
    foreach ($f in @(Get-ChildItem -LiteralPath (Spraak-Map $hulp) -File -Filter 'opdracht *.json' -ErrorAction SilentlyContinue)) {
        try { $r = [string]([IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8) | ConvertFrom-Json).replay; if ($r) { ($r -split '[\\/]')[-1] } } catch { }
    }
}
function Spraak-Regels([string]$hulp) { $p = Spraak-MomentenPad $hulp; if (Test-Path -LiteralPath $p) { return @([IO.File]::ReadAllLines($p) | Where-Object { $_ }) }; return @() }
# De naam van de clip: "Kliplab <stream> moment 51". Zo hoort hij bij de stream, en kan alles wat bij een gevonden moment
# kan ook hier (langer maken uit de opname, Twitch-clip). Zonder opname: "Replay <tijd>", zoals een F9-clip.
function Spraak-Naam([string]$stream, [datetime]$begin, $regels, [string[]]$mappen) {
    if (-not $stream) { return ('Replay ' + $begin.ToString('yyyy-MM-dd HH-mm-ss', $SpraakInv)) }
    for ($i = $SpraakEersteNr; $i -lt 100; $i++) {
        $n = 'Kliplab ' + $stream + ' moment ' + $i
        if (@($regels | Where-Object { $_ -like ('*;' + $n + '.mp4;*') }).Count) { continue }
        if (@($mappen | Where-Object { Test-Path -LiteralPath (Join-Path $_ ($n + '.mp4')) }).Count) { continue }
        return $n
    }
    return ('Replay ' + $begin.ToString('yyyy-MM-dd HH-mm-ss', $SpraakInv))
}
# Zit een gevonden moment (seconden in de opname) al in een clip die je met je stem maakte? Dan niet nog een keer.
function Spraak-Dubbel($regels, [string]$stream, [double]$van, [double]$tot) {
    foreach ($r in $regels) {
        $d = $r.Split(';'); if ($d.Count -lt 3 -or $d[2] -notlike ('Kliplab ' + $stream + ' moment *')) { continue }
        $a = [double]::Parse($d[0], $SpraakInv); $b = $a + [double]::Parse($d[1], $SpraakInv)
        if ($van -lt $b -and $tot -gt $a) { return $true }
    }
    return $false
}
