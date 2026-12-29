# Kliplab - storingen: waar het maken van clips op vastloopt, in gewone taal.
# De clip-hulp draait onzichtbaar. Lukt er iets niet (een kapotte clip, geen geluid uit een opname, een volle schijf),
# dan stond dat alleen in het logboek. Nu staat het in Hulp\storingen.json. Kliplab laat het zien op Overzicht
# (Waar staat het systeem?) en bij Controle van de wachtrij, en de clip-hulp stuurt er een melding over.
# Alleen de clip-hulp (met maak-staand.ps1) schrijft dit bestand; het venster leest het.
# Opgelost, of het bestand waar het om ging is weg? Dan verdwijnt de regel vanzelf.

$StoringDagen = 7        # zo lang blijft een storing staan die zich niet herhaalt

function Storing-Pad([string]$hulp) { return (Join-Path $hulp 'storingen.json') }
function Storing-Tijd([string]$t) {
    $d = [datetime]::MinValue
    [void][datetime]::TryParseExact($t, 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d)
    return $d
}
# Elke storing: Sleutel, Tekst, Pad (bestand waar het om gaat), Sinds, Laatst, Gemeld. Niet te lezen = geen storingen.
function Storing-Lees([string]$hulp) {
    try {
        $p = Storing-Pad $hulp
        if (-not (Test-Path -LiteralPath $p)) { return @() }
        $j = [IO.File]::ReadAllText($p) | ConvertFrom-Json
        return @($j.Storingen | Where-Object { $_ -and [string]$_.Sleutel -and [string]$_.Tekst })
    } catch { return @() }
}
# Eerst een tijdelijk bestand, dan wisselen: het venster leest zo nooit een half bestand.
function Storing-Bewaar([string]$hulp, $lijst) {
    $p = Storing-Pad $hulp; $t = $p + '.bezig'
    try {
        [IO.File]::WriteAllText($t, (@{ Storingen = @($lijst) } | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding($false)))
        Move-Item -LiteralPath $t -Destination $p -Force -ErrorAction Stop
    } catch { }
}
function Storing-Zet([string]$hulp, [string]$sleutel, [string]$tekst, [string]$pad = '', [datetime]$nu = (Get-Date)) {
    $l = @(Storing-Lees $hulp); $s = $nu.ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)
    $oud = @($l | Where-Object { $_.Sleutel -eq $sleutel }) | Select-Object -First 1
    # Elke minuut dezelfde melding: niet steeds het bestand opnieuw schrijven.
    if ($oud -and [string]$oud.Tekst -eq $tekst -and ($nu - (Storing-Tijd ([string]$oud.Laatst))).TotalMinutes -lt 60) { return }
    $nieuw = [pscustomobject]@{ Sleutel = $sleutel; Tekst = $tekst; Pad = $pad; Sinds = $(if ($oud) { [string]$oud.Sinds } else { $s }); Laatst = $s; Gemeld = [bool]($oud -and $oud.Gemeld) }
    Storing-Bewaar $hulp (@($l | Where-Object { $_.Sleutel -ne $sleutel }) + $nieuw)
}
function Storing-Weg([string]$hulp, [string]$sleutel) {
    $l = @(Storing-Lees $hulp); $over = @($l | Where-Object { $_.Sleutel -ne $sleutel })
    if ($over.Count -ne $l.Count) { Storing-Bewaar $hulp $over }
}
# Wat er nu nog speelt: niet te oud, en het bestand waar het om gaat is er nog.
function Storing-Nu([string]$hulp, [datetime]$nu = (Get-Date)) {
    return @(Storing-Lees $hulp | Where-Object {
        ($nu - (Storing-Tijd ([string]$_.Laatst))).TotalDays -lt $StoringDagen -and (-not [string]$_.Pad -or (Test-Path -LiteralPath ([string]$_.Pad)))
    })
}
function Storing-Opruimen([string]$hulp, [datetime]$nu = (Get-Date)) {
    $l = @(Storing-Lees $hulp); $over = @(Storing-Nu $hulp $nu)
    if ($over.Count -ne $l.Count) { Storing-Bewaar $hulp $over }
}
# De melding voor je telefoon over wat nog niet gemeld is ('' = niets nieuws). Daarna Storing-Gemeld aanroepen.
function Storing-Melding($storingen) {
    $n = @($storingen | Where-Object { $_ -and -not $_.Gemeld })
    if (-not $n.Count) { return '' }
    $t = (@($n | Select-Object -First 3 | ForEach-Object { [string]$_.Tekst }) -join "`n")
    if ($n.Count -gt 3) { $t += "`n" + ('En nog {0}. Kijk in Kliplab op Overzicht.' -f ($n.Count - 3)) }
    # Geen mappen van je pc in de melding (die gaat via ntfy.sh): alleen de naam van het bestand.
    return ($t -replace '[A-Za-z]:\\(?:[^\\/:*?"<>|\r\n]+\\)*', '')
}
function Storing-Gemeld([string]$hulp, $storingen) {
    $s = @($storingen | ForEach-Object { [string]$_.Sleutel }); $l = @(Storing-Lees $hulp)
    foreach ($x in $l) { if ($s -contains [string]$x.Sleutel) { $x.Gemeld = $true } }
    Storing-Bewaar $hulp $l
}
# Is de schijf bijna vol? Dan is dat meestal de oorzaak. '' = genoeg ruimte, of niet te zien.
function Storing-Schijf([string]$pad, [double]$grensGB = 2) {
    try {
        $d = New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($pad)); $vrij = $d.AvailableFreeSpace / 1GB
        if ($vrij -lt $grensGB) { return (' De schijf is bijna vol: nog {0} GB vrij. Maak eerst ruimte.' -f [Math]::Round($vrij, 1).ToString([Globalization.CultureInfo]::GetCultureInfo('nl-NL'))) }
    } catch { }
    return ''
}

# ---------- hoe vaak is een clip mislukt? (Hulp\staand-pogingen.json) ----------
# Een clip die steeds mislukt schuift achteraan, zodat de andere clips gewoon doorgaan. Na 3 keer nog elke 6 uur.
$PogingMax = 3; $PogingWachtUren = 6
function Poging-Pad([string]$hulp) { return (Join-Path $hulp 'staand-pogingen.json') }
function Poging-Lees([string]$hulp) {
    $uit = @{}
    try {
        $p = Poging-Pad $hulp
        if (Test-Path -LiteralPath $p) { foreach ($x in @(([IO.File]::ReadAllText($p) | ConvertFrom-Json).Clips)) { if ($x -and [string]$x.Naam) { $uit[[string]$x.Naam] = @{ N = [int]$x.N; Laatst = [string]$x.Laatst } } } }
    } catch { }
    return $uit
}
function Poging-Bewaar([string]$hulp, $pogingen) {
    try {
        $l = @($pogingen.Keys | Sort-Object | ForEach-Object { [pscustomobject]@{ Naam = $_; N = $pogingen[$_].N; Laatst = $pogingen[$_].Laatst } })
        [IO.File]::WriteAllText((Poging-Pad $hulp), (@{ Clips = $l } | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding($false)))
    } catch { }
}
function Poging-Aantal($pogingen, [string]$naam) { if ($pogingen.ContainsKey($naam)) { return [int]$pogingen[$naam].N } else { return 0 } }
function Poging-MagNu($pogingen, [string]$naam, [datetime]$nu = (Get-Date)) {
    if ((Poging-Aantal $pogingen $naam) -lt $PogingMax) { return $true }
    $uren = ($nu - (Storing-Tijd $pogingen[$naam].Laatst)).TotalHours
    return ($uren -ge $PogingWachtUren -or $uren -lt 0)
}
# ---------- opnieuw maken lukte niet (Hulp\opnieuw-mislukt.json) ----------
# Vroeg je om een nieuwe versie en kwam die er niet, dan bleef de oude staan zonder dat je zag waarom. Nu staat de reden
# bij de clip (Clips) en op je telefoon. Maak-staand schrijft dit, de rest leest het. Na 14 dagen verdwijnt een reden.
function OpnieuwFout-Pad([string]$hulp) { return (Join-Path $hulp 'opnieuw-mislukt.json') }
function OpnieuwFout-Lees([string]$hulp) {
    try {
        $p = OpnieuwFout-Pad $hulp
        if (-not (Test-Path -LiteralPath $p)) { return @() }
        return @(([IO.File]::ReadAllText($p) | ConvertFrom-Json).Clips | Where-Object { $_ -and [string]$_.Naam -and [string]$_.Reden })
    } catch { return @() }
}
# $reden leeg = weghalen (de nieuwe versie is er).
function OpnieuwFout-Zet([string]$hulp, [string]$naam, [string]$reden, [datetime]$nu = (Get-Date)) {
    $alle = @(OpnieuwFout-Lees $hulp)
    if (-not $reden -and -not @($alle | Where-Object { [string]$_.Naam -eq $naam }).Count) { return }
    $l = @($alle | Where-Object { [string]$_.Naam -ne $naam -and ($nu - (Storing-Tijd ([string]$_.Tijd))).TotalDays -lt 14 })
    if ($reden) { $l += [pscustomobject]@{ Naam = $naam; Reden = $reden; Tijd = $nu.ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture) } }
    $p = OpnieuwFout-Pad $hulp; $t = $p + '.bezig'
    try {
        [IO.File]::WriteAllText($t, (@{ Clips = @($l) } | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding($false)))
        Move-Item -LiteralPath $t -Destination $p -Force -ErrorAction Stop
    } catch { }
}
# De zin voor bij de clip ('' = niets mis, of er loopt al een nieuwe poging).
function OpnieuwFout-Tekst([string]$hulp, [string]$naam, [datetime]$nu = (Get-Date)) {
    if (Test-Path -LiteralPath (Join-Path (Join-Path $hulp 'opnieuw') ($naam + '.txt'))) { return '' }
    $x = @(OpnieuwFout-Lees $hulp | Where-Object { [string]$_.Naam -eq $naam }) | Select-Object -Last 1
    if (-not $x -or ($nu - (Storing-Tijd ([string]$x.Tijd))).TotalDays -ge 14) { return '' }
    return ('Een nieuwe versie maken lukte niet: ' + [string]$x.Reden + '. Je ziet nog de vorige versie.')
}

# Wachttijd in minuten na de zoveelste mislukte poging bij een hele opname (geluid halen, momenten zoeken, knippen).
function Poging-Minuten([int]$n) { if ($n -le 1) { return 10 } elseif ($n -eq 2) { return 60 } else { return 60 * $PogingWachtUren } }
