# Kliplab - zelf bijwerken. Kijkt bij de start of er op GitHub een nieuwere Kliplab-release is,
# downloadt de installer, controleert de SHA256-code uit SHA256.txt en start pas daarna de installatie.
# Wordt gebruikt door Stream-app.ps1; de functies zonder netwerk worden getest in tests\Run-Tests.ps1.

$KliplabReleasesApi = 'https://api.github.com/repos/freed-cloud/stream-tools/releases?per_page=30'

# Uit een lijst GitHub-releases de nieuwste Kliplab-versie kiezen die nieuwer is dan $huidig.
# Alleen tags kliplab-vX.Y.Z, geen concepten of testversies, en alleen als de installer en SHA256.txt erbij staan.
# Geeft een object (Versie, SetupNaam, SetupUrl, ShaUrl, Pagina) of $null.
function Kies-KliplabUpdate($releases, [string]$huidig) {
    $nu = [version]$huidig
    $beste = $null
    foreach ($r in @($releases)) {
        if (-not $r -or $r.draft -or $r.prerelease) { continue }
        $m = [regex]::Match([string]$r.tag_name, '^kliplab-v(\d+\.\d+\.\d+)$')
        if (-not $m.Success) { continue }
        $v = [version]$m.Groups[1].Value
        if ($v -le $nu -or ($beste -and $v -le [version]$beste.Versie)) { continue }
        $setup = @($r.assets | Where-Object { [string]$_.name -eq ('Kliplab-Setup-' + $m.Groups[1].Value + '.exe') }) | Select-Object -First 1
        $sha = @($r.assets | Where-Object { [string]$_.name -eq 'SHA256.txt' }) | Select-Object -First 1
        if (-not $setup -or -not $sha) { continue }
        $beste = [pscustomobject]@{
            Versie = $m.Groups[1].Value; SetupNaam = [string]$setup.name
            SetupUrl = [string]$setup.browser_download_url; ShaUrl = [string]$sha.browser_download_url
            Pagina = [string]$r.html_url
        }
    }
    return $beste
}

# Moet Kliplab nu met een vraag in beeld komen? Alleen bij de start, en niet voor een versie waar je al Nee op zei.
# Later op de dag nooit: een melding midden in een stream stoort. Dan staat de nieuwe versie alleen bovenin.
function Moet-UpdateVragen($update, [string]$overgeslagen, [bool]$bijStart) {
    return [bool]($bijStart -and $update -and [string]$update.Versie -and [string]$update.Versie -ne $overgeslagen)
}
# Is het tijd om weer te kijken? Kliplab staat vaak dagen open. Na een mislukte poging al na een uur.
function Is-UpdateTijd([datetime]$laatst, [bool]$mislukt, [datetime]$nu = (Get-Date)) {
    return (($nu - $laatst).TotalHours -ge $(if ($mislukt) { 1 } else { 6 }))
}
# Welke Kliplab is dit? Staat in Stream-app.ps1 naast dit bestand. Leeg = niet te lezen.
function Lees-KliplabVersie([string]$appMap) {
    try { foreach ($r in [IO.File]::ReadLines((Join-Path $appMap 'Stream-app.ps1'))) { if ($r -match "^\`$KliplabVersie\s*=\s*'(\d+\.\d+\.\d+)'") { return $Matches[1] } } } catch { }
    return ''
}
# Moet de clip-hulp dit melden? $vorige = wat er de laatste keer gemeld is ("1.25.0;2026-12-22"). Een nieuwe versie
# meteen, dezelfde versie pas weer na 3 dagen.
function Moet-UpdateMelden($update, [string]$vorige, [datetime]$nu = (Get-Date)) {
    if (-not $update -or -not [string]$update.Versie) { return $false }
    $d = @($vorige.Trim() -split ';'); $dag = [datetime]::MinValue
    if ($d.Count -lt 2 -or $d[0] -ne [string]$update.Versie) { return $true }
    if (-not [datetime]::TryParseExact($d[1], 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$dag)) { return $true }
    return (($nu.Date - $dag).TotalDays -ge 3)
}
# Regel voor Controle van de wachtrij. Leeg = je hebt de nieuwste versie (of het is niet bekend).
function Get-UpdateRegel($update, [string]$huidig) {
    if (-not $update -or -not [string]$update.Versie) { return '' }
    return ('Je gebruikt Kliplab {0}, maar {1} staat klaar. Werkt iets niet zoals je verwacht, werk dan eerst bij: Instellingen > Onderhoud > Nieuwe versie zoeken.' -f $huidig, $update.Versie)
}

# De SHA256-code voor $bestand uit de tekst van SHA256.txt (regels "<hash>  <naam>"). Geeft $null als hij er niet in staat.
# Inhoud van een download als tekst: bytes (Windows PowerShell 5.1 bij octet-stream) of al tekst.
function Lees-Tekst($inhoud) {
    if ($inhoud -is [byte[]]) { return [System.Text.Encoding]::UTF8.GetString($inhoud).TrimStart([char]0xFEFF) }
    return [string]$inhoud
}

function Lees-Sha256([string]$tekst, [string]$bestand) {
    foreach ($regel in ($tekst -split "`r?`n")) {
        $m = [regex]::Match($regel.Trim(), '^([0-9a-fA-F]{64})\s+\*?(.+)$')
        if ($m.Success -and $m.Groups[2].Value.Trim() -eq $bestand) { return $m.Groups[1].Value.ToLower() }
    }
    return $null
}

# Vraagt GitHub naar de releases. Gooit een fout bij geen internet; de aanroeper vangt die op.
function Zoek-KliplabUpdate([string]$huidig) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $r = Invoke-RestMethod -Uri $KliplabReleasesApi -Headers @{ 'User-Agent' = 'Kliplab'; 'Accept' = 'application/vnd.github+json' } -TimeoutSec 15
    return (Kies-KliplabUpdate $r $huidig)
}

# Downloadt de installer naar %TEMP%\Kliplab-update en controleert de SHA256-code.
# Geeft het pad van de gecontroleerde installer; gooit een fout als de code niet klopt (bestand wordt dan gewist).
function Download-KliplabUpdate($update) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $map = Join-Path $env:TEMP 'Kliplab-update'
    New-Item -ItemType Directory -Force -Path $map | Out-Null
    $doel = Join-Path $map $update.SetupNaam
    $kop = @{ 'User-Agent' = 'Kliplab' }
    # GitHub levert release-bestanden als application/octet-stream: Windows PowerShell 5.1 geeft dan bytes terug,
    # en [string] van bytes is een rij getallen. Daarom zelf als tekst lezen.
    $shaTekst = Lees-Tekst (Invoke-WebRequest -Uri $update.ShaUrl -Headers $kop -UseBasicParsing -TimeoutSec 30).Content
    $verwacht = Lees-Sha256 $shaTekst $update.SetupNaam
    if (-not $verwacht) { throw 'In SHA256.txt staat geen controlecode voor de installer.' }
    Invoke-WebRequest -Uri $update.SetupUrl -Headers $kop -OutFile $doel -UseBasicParsing -TimeoutSec 600
    $echt = (Get-FileHash -LiteralPath $doel -Algorithm SHA256).Hash.ToLower()
    if ($echt -ne $verwacht) {
        Remove-Item -LiteralPath $doel -Force -ErrorAction SilentlyContinue
        throw 'De gedownloade installer klopt niet met de controlecode. Hij is gewist en niet gestart.'
    }
    return $doel
}
