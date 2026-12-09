# Kliktest voor het inlogvenster van Kliplab (account.ps1) op Windows PowerShell 5.1, tegen een lokale
# Kliplab-server met een nep-database (server/test/lokale-server.mjs, Node 22 nodig).
# Doorloopt als een echte gebruiker: account maken, authenticator-code invullen, herstelcodes, opnieuw openen,
# uitloggen, inloggen, foute invoer, een nooit afgemaakt account en annuleren. Maakt schermafbeeldingen per stap.
# Gebruik:  powershell -NoProfile -STA -ExecutionPolicy Bypass -File tests\Kliktest-Account.ps1
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$script:schermDir = Join-Path $repo 'schermafbeeldingen'
New-Item -ItemType Directory -Force $script:schermDir | Out-Null
Add-Type -AssemblyName System.Windows.Forms, System.Drawing

$script:fails = 0
function Check([bool]$ok, [string]$wat) { if ($ok) { Write-Host "OK    $wat" } else { Write-Host "FOUT  $wat"; $script:fails++ } }

# ---------------------------------------------------------------- lokale server
$poort = 18787
$node = Start-Process node -ArgumentList @((Join-Path $repo 'server\test\lokale-server.mjs'), $poort) -PassThru -NoNewWindow `
    -RedirectStandardOutput (Join-Path $env:TEMP 'kliplab-server-uit.txt') -RedirectStandardError (Join-Path $env:TEMP 'kliplab-server-fout.txt')
$server = "http://127.0.0.1:$poort"
$klaar = $false
for ($i = 0; $i -lt 60 -and -not $klaar; $i++) {
    Start-Sleep -Milliseconds 250
    try { $klaar = ((Invoke-WebRequest "$server/account/status" -UseBasicParsing -TimeoutSec 2).StatusCode -eq 200) } catch { }
}
if (-not $klaar) { Write-Host 'FOUT  lokale server start niet'; Get-Content (Join-Path $env:TEMP 'kliplab-server-fout.txt') -ErrorAction SilentlyContinue; exit 1 }

$oudAppData = $env:APPDATA
$env:APPDATA = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-kliktest-account'
Remove-Item -Recurse -Force $env:APPDATA -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $env:APPDATA | Out-Null
$env:KLIPLAB_SERVER = $server
. (Join-Path $repo 'Kliplab\app\account.ps1')

# ---------------------------------------------------------------- hulpjes
function Totp([string]$geheim, [int]$delta = 0) {
    $a = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'; $bits = 0; $v = 0; $bytes = New-Object System.Collections.Generic.List[byte]
    foreach ($c in ($geheim -replace '\s', '').ToUpper().ToCharArray()) {
        $v = (($v -shl 5) -bor $a.IndexOf($c)) -band 0xFFFF; $bits += 5
        if ($bits -ge 8) { $bytes.Add([byte](($v -shr ($bits - 8)) -band 255)); $bits -= 8 }
    }
    $stap = [long][math]::Floor([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() / 30) + $delta
    $teller = [BitConverter]::GetBytes($stap); [Array]::Reverse($teller)
    $h = (New-Object System.Security.Cryptography.HMACSHA1(, $bytes.ToArray())).ComputeHash($teller)
    $o = [int]$h[19] -band 0xf
    $n = (([int]$h[$o] -band 0x7f) -shl 24) -bor ([int]$h[$o + 1] -shl 16) -bor ([int]$h[$o + 2] -shl 8) -bor [int]$h[$o + 3]
    return ($n % 1000000).ToString('000000')
}
function Venster { foreach ($f in [System.Windows.Forms.Application]::OpenForms) { if ($f.Text -eq 'Kliplab - inloggen') { return $f } }; return $null }
function Zichtbaar($f, [type]$t) { @($f.Controls | Where-Object { $_.Visible -and $_ -is $t -and $_.GetType() -eq $t } | Sort-Object Top, Left) }
function Velden($f) { @(Zichtbaar $f ([System.Windows.Forms.TextBox]) | Where-Object { -not $_.ReadOnly }) }
function Kop($f) { (@($f.Controls | Where-Object { $_ -is [System.Windows.Forms.Label] -and $_.Font.Size -ge 15 }))[0].Text }
function Melding($f) { $rood = [System.Drawing.ColorTranslator]::FromHtml('#FF8A7A'); (@($f.Controls | Where-Object { $_ -is [System.Windows.Forms.Label] -and $_.ForeColor.ToArgb() -eq $rood.ToArgb() }))[0].Text }
function HoofdKnop($f) { (@(Zichtbaar $f ([System.Windows.Forms.Button]) | Where-Object { $_.Width -gt 300 }))[0] }
function TLink($f, [string]$deel) { (@(Zichtbaar $f ([System.Windows.Forms.LinkLabel]) | Where-Object { $_.Text -like "*$deel*" }))[0] }
function KlikLink($l) {
    $m = $l.GetType().GetMethod('OnLinkClicked', [Reflection.BindingFlags]'Instance,NonPublic')
    $e = [System.Windows.Forms.LinkLabelLinkClickedEventArgs]::new($l.Links[0])
    [void]$m.Invoke($l, [object[]]@($e.psobject.BaseObject))
}
function Foto($f, [string]$naam) {
    $bmp = New-Object System.Drawing.Bitmap($f.Width, $f.Height)
    $f.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $f.Width, $f.Height)))
    $bmp.Save((Join-Path $script:schermDir "account-$naam.png"), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}
# Overlap-controle: zichtbare elementen mogen elkaar niet bedekken en moeten binnen het venster vallen.
function CheckLayout($f, [string]$stap) {
    $els = @($f.Controls | Where-Object { $_.Visible -and ($_.Text -ne '' -or $_ -is [System.Windows.Forms.TextBox] -or $_ -is [System.Windows.Forms.PictureBox]) })
    $mis = @()
    # Tekst in vaste labels moet helemaal passen (niet afgeknipt).
    foreach ($e in $els) {
        if ($e -is [System.Windows.Forms.Label] -and -not $e.AutoSize -and $e.Text) {
            $nodig = [System.Windows.Forms.TextRenderer]::MeasureText($e.Text, $e.Font, (New-Object System.Drawing.Size($e.Width, 10000)), [System.Windows.Forms.TextFormatFlags]'WordBreak')
            if ($nodig.Height -gt $e.Height) { $mis += "tekst '$($e.Text.Substring(0, [math]::Min(30, $e.Text.Length)))...' past niet ($($nodig.Height) px nodig, $($e.Height) px ruimte)" }
        }
    }
    foreach ($e in $els) { if ($e.Right -gt $f.ClientSize.Width -or $e.Bottom -gt $f.ClientSize.Height) { $mis += "$($e.GetType().Name) '$($e.Text)' valt buiten het venster" } }
    for ($i = 0; $i -lt $els.Count; $i++) { for ($j = $i + 1; $j -lt $els.Count; $j++) {
        $x = [System.Drawing.Rectangle]::Intersect($els[$i].Bounds, $els[$j].Bounds)
        if ($x.Width -gt 3 -and $x.Height -gt 3) { $mis += "'$($els[$i].Text)' overlapt '$($els[$j].Text)'" } } }
    Check ($mis.Count -eq 0) "[$stap] niets overlapt of valt buiten het venster $(if ($mis) { '- ' + ($mis -join '; ') })"
}

# Draait Kliplab-AccountPoort; $acties is een lijst scriptblocks die om de beurt op het inlogvenster worden uitgevoerd.
# Elke actie krijgt het venster ($f); een actie die $false teruggeeft wacht en wordt de volgende tik opnieuw geprobeerd.
function Draai-Poort([object[]]$acties, [int]$maxSec = 60) {
    $script:acties = $acties; $script:actieNr = 0; $script:tikFout = ''; $script:vensterGezien = $false; $script:inActie = $false; $script:start = Get-Date
    $t = New-Object System.Windows.Forms.Timer; $t.Interval = 250
    $t.Add_Tick({
        $f = Venster
        if (((Get-Date) - $script:start).TotalSeconds -gt $script:maxSec) { $script:tikFout = 'te lang gewacht bij actie ' + $script:actieNr; if ($f) { $f.Close() }; return }
        if (-not $f -or -not $f.Visible) { return }
        $script:vensterGezien = $true
        if ($script:actieNr -ge $script:acties.Count) { return }
        # Kliplab roept tijdens een serververzoek DoEvents aan; dan kan deze timer opnieuw afgaan.
        # Niet aan een volgende actie beginnen zolang de vorige nog loopt.
        if ($script:inActie) { return }
        $script:inActie = $true
        try {
            $voor = $Error.Count
            $r = & $script:acties[$script:actieNr] $f
            # Fouten die in het venster zelf optraden (bijv. in een klik) komen in $Error; laten zien voor de diagnose.
            if ($Error.Count -gt $voor) { for ($k = 0; $k -lt ($Error.Count - $voor); $k++) { Write-Host ("      (melding in PowerShell: " + $Error[$k].ToString() + ")") } }
            if ($r -ne $false) { $script:actieNr++ }
        } catch { $script:tikFout = "actie $($script:actieNr): $($_.Exception.Message) (regel $($_.InvocationInfo.ScriptLineNumber))"; $f.Close() }
        finally { $script:inActie = $false }
    })
    $script:maxSec = $maxSec
    $t.Start()
    try { $uit = Kliplab-AccountPoort } finally { $t.Stop(); $t.Dispose() }
    if ($script:tikFout) { Check $false "geen fout tijdens het klikken: $script:tikFout" }
    return @{ Open = [bool]$uit; Venster = $script:vensterGezien; Klaar = ($script:actieNr -ge $acties.Count) }
}

$email = 'streamer@voorbeeld.nl'; $ww = 'GeheimWachtwoord!7'
$script:geheim = ''

# ---------------------------------------------------------------- 1. nieuwe gebruiker maakt een account
'1. Account maken'
$r = Draai-Poort @(
    { param($f) Check ((Kop $f) -eq 'Kliplab-account maken') 'eerste keer: venster opent bij "Kliplab-account maken"'; CheckLayout $f 'registreer'; Foto $f '1-account-maken' },
    { param($f) $v = Velden $f; $v[0].Text = $email; $v[1].Text = 'kort'; $v[2].Text = 'kort'; (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Melding $f) -match 'minstens 10 tekens') "te kort wachtwoord: melding van de server ('$(Melding $f)')"; Foto $f '1b-melding-kort-wachtwoord' },
    { param($f) $v = Velden $f; $v[1].Text = $ww; $v[2].Text = 'AndersWachtwoord!'; (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Melding $f) -match 'niet gelijk') 'twee verschillende wachtwoorden: melding' },
    { param($f) $v = Velden $f; $v[2].Text = $ww; (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Kop $f) -eq 'Koppel je authenticator-app') 'na Verder: stap "Koppel je authenticator-app"'
        $qr = (Zichtbaar $f ([System.Windows.Forms.PictureBox]))[0]; Check ($null -ne $qr.Image) 'QR-code zichtbaar'
        $script:geheim = (@(Zichtbaar $f ([System.Windows.Forms.TextBox]) | Where-Object { $_.ReadOnly }))[0].Text
        Check ($script:geheim -match '^[A-Z2-7 ]{20,}$') "sleutel om over te typen zichtbaar ($script:geheim)"
        CheckLayout $f 'koppel'; Foto $f '2-koppel-app' },
    { param($f) (Velden $f)[0].Text = '000000'; (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Melding $f) -match 'De code klopt niet') "verkeerde code: duidelijke melding van de server ('$(Melding $f)')"; Foto $f '2b-melding-verkeerde-code' },
    { param($f) (Velden $f)[0].Text = (Totp $script:geheim); (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Kop $f) -eq 'Bewaar je herstelcodes') 'goede code: stap "Bewaar je herstelcodes"'
        $codes = (@(Zichtbaar $f ([System.Windows.Forms.TextBox]) | Where-Object { $_.Multiline }))[0].Lines | Where-Object { $_ }
        Check (@($codes).Count -eq 10) "10 herstelcodes ($(@($codes).Count))"
        Check (-not (HoofdKnop $f).Enabled) 'Klaar pas na het vinkje'
        CheckLayout $f 'herstel'; Foto $f '3-herstelcodes' },
    { param($f) (Zichtbaar $f ([System.Windows.Forms.CheckBox]))[0].Checked = $true; Check ((HoofdKnop $f).Enabled) 'vinkje zet Klaar aan'; (HoofdKnop $f).PerformClick() }
)
Check ($r.Venster -and $r.Klaar) 'alle stappen van account maken doorlopen'
Check $r.Open 'na account maken gaat Kliplab open'
Check ((Kliplab-AccountEmail) -eq $email) 'ingelogd e-mailadres bewaard'

# ---------------------------------------------------------------- 2. opnieuw openen: geen venster
'2. Opnieuw openen met geldige sessie'
$r = Draai-Poort @() 8
Check ($r.Open -and -not $r.Venster) 'Kliplab gaat meteen open zonder inlogvenster'

# ---------------------------------------------------------------- 3. uitloggen en weer inloggen
'3. Uitloggen en inloggen'
Kliplab-Uitloggen
$r = Draai-Poort @(
    { param($f) Check ((Kop $f) -eq 'Inloggen bij Kliplab') 'na uitloggen: "Inloggen bij Kliplab"'; Check ((Velden $f)[0].Text -eq $email) 'e-mailadres al ingevuld'; CheckLayout $f 'login'; Foto $f '4-inloggen' },
    { param($f) (Velden $f)[1].Text = 'FoutWachtwoord!9'; (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Melding $f) -match 'klopt niet') "verkeerd wachtwoord: melding ('$(Melding $f)')"; Foto $f '4b-melding-verkeerd-wachtwoord' },
    { param($f) (Velden $f)[1].Text = $ww; (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Kop $f) -eq 'Code invullen') 'goed wachtwoord: stap "Code invullen"'; CheckLayout $f 'code'; Foto $f '5-code-invullen' },
    { param($f) (Velden $f)[0].Text = '123456'; (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Melding $f) -match 'klopt niet') "verkeerde code bij inloggen: melding ('$(Melding $f)')" },
    # de code van het bevestigen is al gebruikt; de volgende (30 s later) wordt ook geaccepteerd
    { param($f) (Velden $f)[0].Text = (Totp $script:geheim 1); (HoofdKnop $f).PerformClick() }
)
Check ($r.Klaar -and $r.Open) 'inloggen met wachtwoord + code: Kliplab gaat open'

# ---------------------------------------------------------------- 4. inloggen met een herstelcode (telefoon kwijt)
'4. Herstelcode'
Kliplab-Uitloggen
$script:herstel = ''
$r = Draai-Poort @(
    { param($f) (Velden $f)[1].Text = $ww; (HoofdKnop $f).PerformClick() },
    { param($f) KlikLink (TLink $f 'herstelcode') },
    { param($f) Check ((TLink $f 'Toch de code') -ne $null) 'link wisselt naar herstelcode'; Foto $f '6-herstelcode' },
    { param($f) (Velden $f)[0].Text = 'abcde-fghjk'; (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Melding $f) -match 'herstelcode klopt niet') "verkeerde herstelcode: melding ('$(Melding $f)')"; $f.Close() }
)
Check (-not $r.Open) 'venster sluiten (kruisje) = Kliplab gaat niet open'

# ---------------------------------------------------------------- 5. account dat nooit is afgemaakt
'5. Nooit afgemaakt account (app nooit gekoppeld)'
$email2 = 'half@voorbeeld.nl'
$b = [Text.Encoding]::UTF8.GetBytes((@{ email = $email2; wachtwoord = $ww } | ConvertTo-Json -Compress))
[void](Invoke-WebRequest "$server/account/registreer" -Method Post -Body $b -ContentType 'application/json' -UseBasicParsing)
Bewaar-Account $email2 '' 0
$r = Draai-Poort @(
    { param($f) Check ((Kop $f) -eq 'Inloggen bij Kliplab') 'inloggen met half account' },
    { param($f) (Velden $f)[1].Text = $ww; (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Kop $f) -eq 'Koppel je authenticator-app') "half account: Kliplab laat de app alsnog koppelen (kop: '$(Kop $f)', melding: '$(Melding $f)')"
        $script:geheim2 = (@(Zichtbaar $f ([System.Windows.Forms.TextBox]) | Where-Object { $_.ReadOnly }))[0].Text },
    { param($f) (Velden $f)[0].Text = (Totp $script:geheim2); (HoofdKnop $f).PerformClick() },
    { param($f) (Zichtbaar $f ([System.Windows.Forms.CheckBox]))[0].Checked = $true; (HoofdKnop $f).PerformClick() }
)
Check ($r.Klaar -and $r.Open -and (Kliplab-AccountEmail) -eq $email2) 'half account afgemaakt en ingelogd'

# ---------------------------------------------------------------- 6. account maken met een bestaand e-mailadres
'6. Bestaand e-mailadres bij account maken'
Remove-Item -LiteralPath $script:AccountPad
$r = Draai-Poort @(
    { param($f) $v = Velden $f; $v[0].Text = $email; $v[1].Text = 'NogEenWachtwoord!1'; $v[2].Text = 'NogEenWachtwoord!1'; (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Kop $f) -eq 'Inloggen bij Kliplab' -and (Melding $f) -match 'Log in') "bestaand e-mailadres: Kliplab gaat naar inloggen met melding ('$(Melding $f)')"
        $lbl = @($f.Controls | Where-Object { $_.Visible -and $_ -is [System.Windows.Forms.Label] -and $_ -isnot [System.Windows.Forms.LinkLabel] -and $_.Text -like 'Wachtwoord*' })
        Check ($lbl.Count -eq 1 -and $lbl[0].Text -eq 'Wachtwoord') "bij inloggen heet het veld gewoon 'Wachtwoord' ('$($lbl.Text -join ', ')')"; Foto $f '7-bestaat-al' },
    { param($f) KlikLink (TLink $f 'Nog geen account') },
    { param($f) Check ((Kop $f) -eq 'Kliplab-account maken') 'link "Nog geen account" werkt'; KlikLink (TLink $f 'Heb je al') },
    { param($f) Check ((Kop $f) -eq 'Inloggen bij Kliplab') 'link "Heb je al een account" werkt'; $f.Close() }
)
Check (-not $r.Open) 'annuleren: Kliplab gaat niet open'

# ---------------------------------------------------------------- 7. wachtwoord vergeten
'7. Wachtwoord vergeten'
Bewaar-Account $email '' 0
$nieuwWw = 'NieuwWachtwoord!9'
$r = Draai-Poort @(
    { param($f) Check ((Kop $f) -eq 'Inloggen bij Kliplab') 'inlogvenster'; KlikLink (TLink $f 'Wachtwoord vergeten') },
    { param($f) Check ((Kop $f) -eq 'Wachtwoord vergeten' -and (Velden $f)[0].Text -eq $email) 'link "Wachtwoord vergeten?" opent de stap, e-mailadres al ingevuld'; CheckLayout $f 'vergeten'; Foto $f '8-wachtwoord-vergeten' },
    { param($f) (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Kop $f) -eq 'Nieuw wachtwoord kiezen') "na Stuur code: stap 'Nieuw wachtwoord kiezen' (melding: '$(Melding $f)')"; CheckLayout $f 'nieuwww'; Foto $f '9-nieuw-wachtwoord'
        $m = @((Invoke-WebRequest "$server/test/mails" -UseBasicParsing).Content | ConvertFrom-Json) | Where-Object { $_.subject -like '*nieuw Kliplab-wachtwoord*' } | Select-Object -Last 1
        $script:mailcode = [regex]::Match([string]$m.text, '\b[A-Z2-9]{4}-[A-Z2-9]{4}\b').Value
        Check ($script:mailcode -and $m.to[0] -eq $email) "mail met code naar $email ($script:mailcode)" },
    { param($f) $v = Velden $f; $v[0].Text = 'AAAA-AAAA'; $v[1].Text = $nieuwWw; $v[2].Text = $nieuwWw; (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Melding $f) -match 'code klopt niet') "verkeerde code: melding ('$(Melding $f)')" },
    { param($f) $v = Velden $f; $v[0].Text = $script:mailcode; $v[2].Text = 'AndersWachtwoord!'; (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Melding $f) -match 'niet gelijk') 'twee verschillende nieuwe wachtwoorden: melding' },
    { param($f) $v = Velden $f; $v[2].Text = $nieuwWw; (HoofdKnop $f).PerformClick() },
    { param($f) $ok = @($f.Controls | Where-Object { $_.Visible -and $_ -is [System.Windows.Forms.Label] -and $_.Text -like '*wachtwoord is gewijzigd*' })
        Check ((Kop $f) -eq 'Inloggen bij Kliplab' -and $ok.Count -eq 1) 'opgeslagen: terug bij inloggen met de melding dat het gelukt is'; Foto $f '9b-wachtwoord-gewijzigd' },
    { param($f) (Velden $f)[1].Text = $ww; (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Melding $f) -match 'klopt niet') 'het oude wachtwoord werkt niet meer' },
    { param($f) (Velden $f)[1].Text = $nieuwWw; (HoofdKnop $f).PerformClick() },
    { param($f) Check ((Kop $f) -eq 'Code invullen') 'het nieuwe wachtwoord werkt (daarna de code uit de app)'; $f.Close() }
)
Check $r.Klaar 'wachtwoord vergeten helemaal doorlopen'

# ---------------------------------------------------------------- 8. server onbereikbaar met bewaarde sessie
'8. Server onbereikbaar'
$env:KLIPLAB_SERVER = 'http://127.0.0.1:9'; $script:KliplabServer = 'http://127.0.0.1:9'
Bewaar-Account $email 'sessie-x' ((Nu-Ms) + 86400000)
$r = Draai-Poort @() 30
Check ($r.Open -and -not $r.Venster) 'geldige sessie en geen internet: Kliplab gaat toch open'

try { $node.Kill() } catch { }
Remove-Item -Recurse -Force $env:APPDATA -ErrorAction SilentlyContinue
$env:APPDATA = $oudAppData
""
if ($script:fails) { "MISLUKT: $script:fails controle(s)"; exit 1 } else { 'INLOGVENSTER: ALLE CONTROLES GESLAAGD'; exit 0 }
