# Kliplab - alles heet Kliplab.
# Wat Kliplab maakt of bewerkt heet "Kliplab ...": AI-clips ("Kliplab 2026-11-16 15-14-01 moment 01.mp4"), staande
# clips ("... - staand.mp4") en hun teksten. Vroeger was dat "Replay ...", de naam die OBS-replays krijgen.
# Wat OBS zelf maakt houdt zijn OBS-naam: hele opnames en F9-clips ("Replay ..."). Zo zie je het verschil.
# Instellingen staan in %APPDATA%\Kliplab (vroeger %APPDATA%\ClipPoster en %APPDATA%\StreamCheck).
# De Windows-taak heet "Kliplab automatisch posten" (vroeger "Clip-poster automatisch").
# Oude namen worden een keer omgezet. Er wordt niets verwijderd en niets overschreven.

$KliplabVoorvoegsel = 'Kliplab'
$KliplabTaaknaam    = 'Kliplab automatisch posten'
$KliplabOudeTaaknaam = 'Clip-poster automatisch'

# Is dit een clipnaam van Kliplab (nieuw) of nog een oude/OBS-naam ("Replay ...")?
function Is-Clipnaam([string]$n) { return ($n -match '^(Kliplab|Replay) ') }
# Zelfde naam, met het Kliplab-voorvoegsel.
function Kliplab-Clipnaam([string]$n) { return ($n -replace '^Replay ', 'Kliplab ') }
# Namen van clips die in een tekst staan (bijv. "Origineel: Replay 2026-...") omzetten.
function Kliplab-Tekst([string]$t) { return ($t -replace 'Replay (\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2})', 'Kliplab $1') }

# Logboeken niet eindeloos laten groeien: groter dan $maxMB, dan wordt het "<naam>.oud.txt" (de vorige .oud
# gaat weg) en begint er een nieuw. Wordt bij het schrijven aangeroepen, maar kijkt maar 1 op de 50 keer.
function Begrens-Log([string]$pad, [int]$maxMB = 2) {
    $script:logTeller = 1 + [int]$script:logTeller
    if (($script:logTeller % 50) -ne 1) { return }
    try {
        $i = Get-Item -LiteralPath $pad -ErrorAction Stop
        if ($i.Length -gt $maxMB * 1MB) {
            $oud = [IO.Path]::ChangeExtension($pad, '.oud' + [IO.Path]::GetExtension($pad))
            Move-Item -LiteralPath $pad -Destination $oud -Force -ErrorAction Stop
        }
    } catch { }
}

# Map in %APPDATA%\Kliplab. Bestaat de oude map nog en de nieuwe niet, dan wordt de oude verplaatst.
# $Basis is alleen voor testen (anders %APPDATA%).
function Kliplab-Gegevensmap([string]$Deel, [string]$OudeNaam, [string]$Basis = $env:APPDATA) {
    $nieuw = Join-Path (Join-Path $Basis 'Kliplab') $Deel
    $oud = Join-Path $Basis $OudeNaam
    if (-not (Test-Path -LiteralPath $nieuw) -and (Test-Path -LiteralPath $oud)) {
        try {
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $nieuw) | Out-Null
            [IO.Directory]::Move($oud, $nieuw)
        } catch { return $oud }   # lukt het nu niet (bestand open), dan gewoon de oude map gebruiken
    }
    return $nieuw
}

# Een tekstbestand bijwerken als er oude clipnamen in staan (met dezelfde codering terugschrijven).
function Zet-TekstOm([string]$pad) {
    try {
        $bytes = [IO.File]::ReadAllBytes($pad)
        $bom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
        $t = [Text.Encoding]::UTF8.GetString($bytes)
        if ($bom) { $t = $t.Substring(1) }
        $n = Kliplab-Tekst $t
        if ($n -ceq $t) { return $false }
        [IO.File]::WriteAllText($pad, $n, (New-Object Text.UTF8Encoding($bom)))
        return $true
    } catch { return $false }
}

# Alle clips en hun teksten in deze mappen (met submappen) een Kliplab-naam geven.
# Geeft het aantal hernoemde bestanden. Bestaat de nieuwe naam al, dan blijft het bestand zoals het is.
function Zet-ClipnamenOm([string[]]$Mappen) {
    $aantal = 0
    foreach ($m in @($Mappen | Where-Object { $_ } | Select-Object -Unique)) {
        if (-not (Test-Path -LiteralPath $m)) { continue }
        # Eerst de inhoud van tekstbestanden ("Origineel: Replay ...", verwerkt.txt, kniplijsten)
        foreach ($f in @(Get-ChildItem -LiteralPath $m -File -Recurse -Include '*.txt', '*.json' -ErrorAction SilentlyContinue)) { [void](Zet-TekstOm $f.FullName) }
        foreach ($f in @(Get-ChildItem -LiteralPath $m -File -Recurse -Filter 'Replay *' -ErrorAction SilentlyContinue)) {
            if ($f.Name -notmatch '^Replay \d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}') { continue }
            $doel = Join-Path $f.DirectoryName (Kliplab-Clipnaam $f.Name)
            if (Test-Path -LiteralPath $doel) { continue }
            try { [IO.File]::Move($f.FullName, $doel); $aantal++ } catch { }   # open in een speler: volgende keer
        }
    }
    return $aantal
}

# De Windows-taak voor automatisch posten een Kliplab-naam geven (zelfde tijden en instellingen).
function Zet-TaakOm {
    try { $oud = Get-ScheduledTask -TaskName $KliplabOudeTaaknaam -ErrorAction Stop } catch { return $false }
    try {
        if (-not (Get-ScheduledTask -TaskName $KliplabTaaknaam -ErrorAction SilentlyContinue)) {
            $xml = Export-ScheduledTask -TaskName $KliplabOudeTaaknaam -TaskPath $oud.TaskPath -ErrorAction Stop
            Register-ScheduledTask -TaskName $KliplabTaaknaam -Xml $xml -ErrorAction Stop | Out-Null
        }
        Unregister-ScheduledTask -TaskName $KliplabOudeTaaknaam -TaskPath $oud.TaskPath -Confirm:$false -ErrorAction Stop
        return $true
    } catch { return $false }
}
