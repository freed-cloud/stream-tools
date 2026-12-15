# Kliplab-account: inloggen met e-mail, wachtwoord en een code uit een authenticator-app (tweestapsverificatie).
# Wordt geladen door Stream-app.ps1. Kliplab-AccountPoort laat de app pas open gaan na het inloggen.
# De sessie (30 dagen) staat versleuteld met Windows (DPAPI) in %APPDATA%\Kliplab\account.json.
# Automatisch posten (ClipPoster.ps1 -Auto) gaat niet via dit venster en blijft gewoon werken.

try { Add-Type -AssemblyName System.Windows.Forms, System.Drawing -ErrorAction Stop } catch { }   # (ontbreekt alleen buiten Windows, bij de tests)
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }

if (-not (Get-Variable KliplabServer -Scope Script -ErrorAction SilentlyContinue) -or -not $script:KliplabServer) {
    $script:KliplabServer = if ($env:KLIPLAB_SERVER) { $env:KLIPLAB_SERVER.TrimEnd('/') } else { 'https://kliplab.freddy-fdh.workers.dev' }
}
$script:AccountPad = Join-Path (Join-Path $env:APPDATA 'Kliplab') 'account.json'

# ---------------------------------------------------------------- opslag
function Lees-Account {
    if (-not (Test-Path -LiteralPath $script:AccountPad)) { return $null }
    try { return (Get-Content -LiteralPath $script:AccountPad -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
}
function Bewaar-Account([string]$email, [string]$sessie, [double]$verloopt) {
    New-Item -ItemType Directory -Force -Path (Split-Path $script:AccountPad) | Out-Null
    $enc = if ($sessie) { ConvertTo-SecureString $sessie -AsPlainText -Force | ConvertFrom-SecureString } else { '' }
    [pscustomobject]@{ Email = $email; Sessie = $enc; Verloopt = $verloopt } | ConvertTo-Json | Set-Content -LiteralPath $script:AccountPad -Encoding UTF8
}
function Account-Sessie($a) {
    if (-not $a -or -not [string]$a.Sessie) { return '' }
    try {
        $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR((ConvertTo-SecureString ([string]$a.Sessie)))
        try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
    } catch { return '' }
}
function Nu-Ms { return [double]([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()) }

# ---------------------------------------------------------------- server
# Geeft @{ Ok; Status; Data } terug; Status 0 = server niet bereikbaar.
function Invoke-KliplabAccount([string]$methode, [string]$pad, $body, [string]$token) {
    $p = @{ Method = $methode; Uri = ($script:KliplabServer + $pad); TimeoutSec = 20; UseBasicParsing = $true }
    if ($token) { $p.Headers = @{ Authorization = ('Bearer ' + $token) } }
    if ($null -ne $body) { $p.ContentType = 'application/json; charset=utf-8'; $p.Body = [Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json -Compress)) }
    try {
        $r = Invoke-WebRequest @p
        return @{ Ok = $true; Status = [int]$r.StatusCode; Data = ($r.Content | ConvertFrom-Json) }
    } catch {
        $status = 0
        try { $status = [int]$_.Exception.Response.StatusCode } catch { }
        $data = $null
        try { if ($_.ErrorDetails -and $_.ErrorDetails.Message) { $data = $_.ErrorDetails.Message | ConvertFrom-Json } } catch { }
        # Windows PowerShell 5.1 vult ErrorDetails niet altijd: dan het antwoord van de server zelf lezen,
        # anders ziet de gebruiker alleen "code 401" in plaats van wat er echt mis is.
        if (-not $data) {
            try {
                $rs = $_.Exception.Response.GetResponseStream()
                if ($rs.CanSeek) { $rs.Position = 0 }
                $tekst = (New-Object IO.StreamReader($rs, [Text.Encoding]::UTF8)).ReadToEnd()
                if ($tekst) { $data = $tekst | ConvertFrom-Json }
            } catch { }
        }
        return @{ Ok = $false; Status = $status; Data = $data }
    }
}
function Account-Foutmelding($r) {
    if ($r.Data -and $r.Data.error_description) { return [string]$r.Data.error_description }
    if ($r.Status -eq 0) { return 'De Kliplab-server is niet bereikbaar. Controleer je internet en probeer het opnieuw.' }
    return ('Er ging iets mis (code ' + $r.Status + '). Probeer het opnieuw.')
}

# ---------------------------------------------------------------- toegang bij het openen
# $true = de app mag open. Regels:
#  - Geldige sessie: server bevestigt, of server tijdelijk onbereikbaar en de sessie is nog niet verlopen.
#  - Nog nooit een account op deze pc en de server biedt nog geen accounts aan: open (accounts komen later).
#  - Anders: inlogvenster. Annuleren = app gaat niet open.
function Kliplab-AccountPoort {
    if ($env:KLIPLAB_TESTROOT -and $env:KLIPLAB_GEEN_ACCOUNT -eq '1') { return $true }   # alleen voor de tests
    $a = Lees-Account
    $sessie = Account-Sessie $a
    if ($sessie) {
        $r = Invoke-KliplabAccount 'GET' '/account/ik' $null $sessie
        if ($r.Ok) { return $true }
        if (($r.Status -eq 0 -or $r.Status -ge 500) -and [double]$a.Verloopt -gt (Nu-Ms)) { return $true }
        Bewaar-Account ([string]$a.Email) '' 0
    }
    if (-not $a) {
        $st = Invoke-KliplabAccount 'GET' '/account/status' $null ''
        if (-not $st.Ok) { return $true }
    }
    return (Toon-AccountVenster $(if ($a) { [string]$a.Email } else { '' }))
}
function Kliplab-Uitloggen {
    $a = Lees-Account
    $s = Account-Sessie $a
    if ($s) { [void](Invoke-KliplabAccount 'POST' '/account/uitloggen' @{} $s) }
    if ($a) { Bewaar-Account ([string]$a.Email) '' 0 }
}
function Kliplab-AccountEmail { $a = Lees-Account; if ($a -and (Account-Sessie $a)) { return [string]$a.Email } else { return '' } }

# ---------------------------------------------------------------- QR-code tekenen
function Maak-QrBeeld([string[]]$rijen, [int]$pixel) {
    $n = $rijen.Count; $rand = 4
    $maat = ($n + 2 * $rand) * $pixel
    $bmp = New-Object System.Drawing.Bitmap($maat, $maat)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::White)
    for ($y = 0; $y -lt $n; $y++) {
        $rij = $rijen[$y]
        for ($x = 0; $x -lt $rij.Length; $x++) {
            if ($rij[$x] -eq '1') { $g.FillRectangle([System.Drawing.Brushes]::Black, ($x + $rand) * $pixel, ($y + $rand) * $pixel, $pixel, $pixel) }
        }
    }
    $g.Dispose()
    return $bmp
}

# ---------------------------------------------------------------- venster
function Toon-AccountVenster([string]$bekendEmail) {
    $K = @{
        Achter = [System.Drawing.ColorTranslator]::FromHtml('#05060C'); Kaart = [System.Drawing.ColorTranslator]::FromHtml('#11131E')
        Rand = [System.Drawing.ColorTranslator]::FromHtml('#2A2F45'); Tekst = [System.Drawing.ColorTranslator]::FromHtml('#F1F3FA')
        Zacht = [System.Drawing.ColorTranslator]::FromHtml('#B4BAD4'); Accent = [System.Drawing.ColorTranslator]::FromHtml('#C8F560')
        Rood = [System.Drawing.ColorTranslator]::FromHtml('#FF8A7A')
    }
    $fBasis = New-Object System.Drawing.Font('Segoe UI', 10)
    $fVet = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
    $fKop = New-Object System.Drawing.Font('Segoe UI Semibold', 16)
    $fCode = New-Object System.Drawing.Font('Consolas', 13)

    $st = @{ Klaar = $false; Email = $bekendEmail; LoginToken = ''; SetupToken = ''; Herstel = $false }

    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'Kliplab - inloggen'; $f.StartPosition = 'CenterScreen'; $f.FormBorderStyle = 'FixedDialog'
    $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.ClientSize = New-Object System.Drawing.Size(460, 600)
    $f.BackColor = $K.Achter; $f.ForeColor = $K.Tekst; $f.Font = $fBasis; $f.ShowInTaskbar = $true; $f.TopMost = $false
    try { $ico = Join-Path $PSScriptRoot 'Kliplab.ico'; if (Test-Path -LiteralPath $ico) { $f.Icon = New-Object System.Drawing.Icon($ico) } } catch { }
    if (Get-Command Kliplab-TaakbalkVenster -ErrorAction SilentlyContinue) { Kliplab-TaakbalkVenster $f }   # taakbalk: Kliplab

    $kop = New-Object System.Windows.Forms.Label; $kop.Font = $fKop; $kop.AutoSize = $false; $kop.Location = '28,24'; $kop.Size = '404,34'
    # Kop in de letter van Kliplab (Unbounded, meegeleverd); lukt dat niet, dan gewoon Segoe UI.
    try {
        if (-not $script:accountLetters) {
            $script:accountLetters = New-Object System.Drawing.Text.PrivateFontCollection
            $script:accountLetters.AddFontFile((Join-Path $PSScriptRoot 'Unbounded-SemiBold.ttf'))
        }
        $kop.Font = New-Object System.Drawing.Font($script:accountLetters.Families[0], 15); $kop.UseCompatibleTextRendering = $true
    } catch { }
    $uitleg = New-Object System.Windows.Forms.Label; $uitleg.ForeColor = $K.Zacht; $uitleg.AutoSize = $false; $uitleg.Location = '28,62'; $uitleg.Size = '404,62'
    $melding = New-Object System.Windows.Forms.Label; $melding.ForeColor = $K.Rood; $melding.AutoSize = $false; $melding.Location = '28,500'; $melding.Size = '404,44'
    $f.Controls.AddRange(@($kop, $uitleg, $melding))

    # Invoervak zonder harde vierkante rand: het venster tekent er een afgerond vak omheen (glad, met anti-aliasing).
    $velden = New-Object System.Collections.Generic.List[object]
    function Mooi-Veld($t) {
        $t.BorderStyle = 'None'; $t.Left += 10; $t.Width -= 20; $t.Top += 6
        $velden.Add($t)
        $t.Add_GotFocus({ param($s, $e) $s.Parent.Invalidate() }); $t.Add_LostFocus({ param($s, $e) $s.Parent.Invalidate() })
        $t.Add_VisibleChanged({ param($s, $e) if ($s.Parent) { $s.Parent.Invalidate() } })
    }
    $rand = $K.Rand; $accent = $K.Accent
    $f.Add_Paint({
        param($s, $e)
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
        foreach ($t in $velden) {
            if (-not $t.Visible) { continue }
            $x = [single]($t.Left - 9.5); $y = [single]($t.Top - 5.5); $w = [single]($t.Width + 19); $h = [single]($t.Height + 11); $d = [single]16
            $p = New-Object System.Drawing.Drawing2D.GraphicsPath
            $p.AddArc($x, $y, $d, $d, 180, 90); $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
            $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90); $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90); $p.CloseFigure()
            $b = New-Object System.Drawing.SolidBrush($t.BackColor); $g.FillPath($b, $p); $b.Dispose()
            $pen = New-Object System.Drawing.Pen($(if ($t.Focused) { $accent } else { $rand }), 1); $g.DrawPath($pen, $p); $pen.Dispose(); $p.Dispose()
        }
    }.GetNewClosure())
    function Veld([string]$label, [int]$y, [bool]$geheim) {
        $l = New-Object System.Windows.Forms.Label; $l.Text = $label; $l.ForeColor = $K.Zacht; $l.AutoSize = $true; $l.Location = New-Object System.Drawing.Point(28, $y)
        $t = New-Object System.Windows.Forms.TextBox; $t.Location = New-Object System.Drawing.Point(28, ($y + 22)); $t.Width = 404
        $t.BackColor = $K.Kaart; $t.ForeColor = $K.Tekst; $t.UseSystemPasswordChar = $geheim
        $f.Controls.AddRange(@($l, $t)); Mooi-Veld $t
        return @($l, $t)
    }
    function Knop([string]$tekst, [int]$x, [int]$y, [int]$w, [bool]$hoofd) {
        $b = New-Object System.Windows.Forms.Button; $b.Text = $tekst; $b.FlatStyle = 'Flat'; $b.Font = $fVet; $b.Cursor = 'Hand'
        $b.Location = New-Object System.Drawing.Point($x, $y); $b.Size = New-Object System.Drawing.Size($w, 40)
        if ($hoofd) { $b.BackColor = $K.Accent; $b.ForeColor = $K.Achter; $b.FlatAppearance.BorderSize = 0 }
        else { $b.BackColor = $K.Kaart; $b.ForeColor = $K.Tekst; $b.FlatAppearance.BorderColor = $K.Rand }
        # Ronde knop (pil), zoals in Kliplab: zelf getekend met gladde randen (geen kartelrand).
        $r = 20
        $teken = {
            param($s, $e)
            $g = $e.Graphics; $w = $s.Width; $h = $s.Height
            if ($w -lt 4 -or $h -lt 4) { return }
            $o = $s.Parent; while ($o -and $o.BackColor.A -lt 255) { $o = $o.Parent }
            $b = New-Object System.Drawing.SolidBrush($(if ($o) { $o.BackColor } else { $s.BackColor })); $g.FillRectangle($b, 0, 0, $w, $h); $b.Dispose()
            $g.SmoothingMode = 'AntiAlias'
            $rr = [single][Math]::Min(($h - 1) / 2.0, $r); $d = 2 * $rr
            $p = New-Object System.Drawing.Drawing2D.GraphicsPath
            $p.AddArc([single]0.5, [single]0.5, $d, $d, 180, 90); $p.AddArc([single]($w - 0.5 - $d), [single]0.5, $d, $d, 270, 90)
            $p.AddArc([single]($w - 0.5 - $d), [single]($h - 0.5 - $d), $d, $d, 0, 90); $p.AddArc([single]0.5, [single]($h - 0.5 - $d), $d, $d, 90, 90); $p.CloseFigure()
            $kl = $s.BackColor; $tk = $s.ForeColor
            if (-not $s.Enabled) { $kl = [System.Drawing.Color]::FromArgb(0x1A, 0x1D, 0x2B); $tk = [System.Drawing.Color]::FromArgb(0x6B, 0x71, 0x90) }
            elseif ($s.ClientRectangle.Contains($s.PointToClient([System.Windows.Forms.Cursor]::Position))) {
                $kl = [System.Drawing.Color]::FromArgb([int]($kl.R + (255 - $kl.R) * 0.14), [int]($kl.G + (255 - $kl.G) * 0.14), [int]($kl.B + (255 - $kl.B) * 0.14))
            }
            $b = New-Object System.Drawing.SolidBrush($kl); $g.FillPath($b, $p); $b.Dispose()
            if ($s.FlatAppearance.BorderSize -gt 0) { $pen = New-Object System.Drawing.Pen($s.FlatAppearance.BorderColor, 1); $g.DrawPath($pen, $p); $pen.Dispose() }
            $p.Dispose()
            [System.Windows.Forms.TextRenderer]::DrawText($g, $s.Text, $s.Font, $s.ClientRectangle, $tk, [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, SingleLine, NoPrefix, EndEllipsis')
        }.GetNewClosure()
        $b.Add_Paint($teken)
        $b.Add_MouseEnter({ param($s, $e) $s.Invalidate() }); $b.Add_MouseLeave({ param($s, $e) $s.Invalidate() })
        $b.Add_EnabledChanged({ param($s, $e) $s.Invalidate() })
        $f.Controls.Add($b)
        return $b
    }
    function Link([string]$tekst, [int]$y) {
        $l = New-Object System.Windows.Forms.LinkLabel; $l.Text = $tekst; $l.AutoSize = $true; $l.Location = New-Object System.Drawing.Point(28, $y)
        $l.LinkColor = $K.Accent; $l.ActiveLinkColor = $K.Accent; $l.VisitedLinkColor = $K.Accent; $l.LinkBehavior = 'HoverUnderline'
        $f.Controls.Add($l)
        return $l
    }

    # Velden en knoppen voor alle stappen; per stap wordt getoond wat nodig is.
    $vEmail = Veld 'E-mailadres' 140 $false
    $vWw = Veld 'Wachtwoord' 200 $true
    $vWw2 = Veld 'Wachtwoord nog een keer' 260 $true
    $vCode = Veld 'Code uit je authenticator-app (6 cijfers)' 140 $false
    $vCode[1].Font = $fCode; $vCode[1].MaxLength = 12
    $qr = New-Object System.Windows.Forms.PictureBox; $qr.Location = '116,124'; $qr.Size = '228,228'; $qr.SizeMode = 'CenterImage'; $f.Controls.Add($qr)
    $geheimTekst = New-Object System.Windows.Forms.TextBox; $geheimTekst.ReadOnly = $true; $geheimTekst.Location = '28,378'; $geheimTekst.Width = 404
    $geheimTekst.BackColor = $K.Kaart; $geheimTekst.ForeColor = $K.Tekst; $geheimTekst.Font = $fCode; $f.Controls.Add($geheimTekst); Mooi-Veld $geheimTekst
    $geheimLabel = New-Object System.Windows.Forms.Label; $geheimLabel.Text = 'Lukt scannen niet? Typ deze sleutel over in de app:'; $geheimLabel.ForeColor = $K.Zacht
    $geheimLabel.AutoSize = $true; $geheimLabel.Location = '28,356'; $f.Controls.Add($geheimLabel)
    $codes = New-Object System.Windows.Forms.TextBox; $codes.Multiline = $true; $codes.ReadOnly = $true; $codes.Location = '28,132'; $codes.Size = '404,230'
    $codes.BackColor = $K.Kaart; $codes.ForeColor = $K.Tekst; $codes.Font = $fCode; $f.Controls.Add($codes); Mooi-Veld $codes; $codes.Height -= 12
    $bewaard = New-Object System.Windows.Forms.CheckBox; $bewaard.Text = 'Ik heb deze herstelcodes veilig bewaard'; $bewaard.AutoSize = $true; $bewaard.Location = '28,424'; $f.Controls.Add($bewaard)

    $bHoofd = Knop 'Inloggen' 28 444 404 $true
    $bKopie = Knop ('Kopi' + [char]0xEB + 'ren') 28 374 196 $false
    $bOpslaan = Knop 'Opslaan als bestand' 236 374 196 $false
    $lWissel = Link 'Nog geen account? Maak er gratis een' 330
    $lHerstel = Link 'Telefoon kwijt? Gebruik een herstelcode' 200
    $lVergeten = Link 'Wachtwoord vergeten?' 298

    $alles = @($vEmail + $vWw + $vWw2 + $vCode + @($qr, $geheimTekst, $geheimLabel, $codes, $bewaard, $bKopie, $bOpslaan, $lWissel, $lHerstel, $lVergeten))
    function Toon-Stap([string]$stap) {
        foreach ($c in $alles) { $c.Visible = $false }
        $melding.Text = ''; $melding.ForeColor = $K.Rood; $bHoofd.Enabled = $true
        $st.Stap = $stap
        switch ($stap) {
            'login' {
                $kop.Text = 'Inloggen bij Kliplab'
                $uitleg.Text = 'Log in met je e-mailadres en wachtwoord. Daarna vraagt Kliplab de code uit je authenticator-app.'
                foreach ($c in $vEmail + $vWw) { $c.Visible = $true }
                $vWw[0].Text = 'Wachtwoord'
                $lWissel.Text = 'Nog geen account? Maak er gratis een'; $lWissel.Top = 270; $lWissel.Visible = $true
                $lVergeten.Visible = $true
                $bHoofd.Text = 'Verder'; $bHoofd.Top = 444
                if ($st.Email) { $vEmail[1].Text = $st.Email; $f.ActiveControl = $vWw[1] } else { $f.ActiveControl = $vEmail[1] }
            }
            'registreer' {
                $kop.Text = 'Kliplab-account maken'
                $uitleg.Text = 'Gratis. Je account is altijd beveiligd met tweestapsverificatie: naast je wachtwoord heb je een code van je telefoon nodig.'
                foreach ($c in $vEmail + $vWw + $vWw2) { $c.Visible = $true }
                $vWw[0].Text = 'Wachtwoord (minstens 10 tekens)'; $vWw2[0].Text = 'Wachtwoord nog een keer'
                $lWissel.Text = 'Heb je al een account? Log in'; $lWissel.Top = 330; $lWissel.Visible = $true
                $bHoofd.Text = 'Verder'; $bHoofd.Top = 444
                $f.ActiveControl = $vEmail[1]
            }
            'vergeten' {
                $kop.Text = 'Wachtwoord vergeten'
                $uitleg.Text = 'Vul het e-mailadres van je Kliplab-account in. Je krijgt een e-mail met een code om een nieuw wachtwoord te kiezen.'
                foreach ($c in $vEmail) { $c.Visible = $true }
                $lWissel.Text = 'Terug naar inloggen'; $lWissel.Top = 210; $lWissel.Visible = $true
                $bHoofd.Text = 'Stuur code'; $bHoofd.Top = 444
                if ($st.Email) { $vEmail[1].Text = $st.Email }
                $f.ActiveControl = $vEmail[1]
            }
            'nieuwww' {
                $kop.Text = 'Nieuw wachtwoord kiezen'
                $uitleg.Text = 'Hoort er een Kliplab-account bij ' + $st.Email + ', dan staat er nu een code in je mail. Vul die hier in met je nieuwe wachtwoord.'
                $vCode[0].Text = 'Code uit de e-mail (bijvoorbeeld ABCD-EFGH)'; $vCode[0].Top = 140; $vCode[1].Top = 162; $vCode[1].Text = ''
                foreach ($c in $vCode + $vWw + $vWw2) { $c.Visible = $true }
                $vWw[0].Text = 'Nieuw wachtwoord (minstens 10 tekens)'; $vWw2[0].Text = 'Nieuw wachtwoord nog een keer'
                $vWw[1].Text = ''; $vWw2[1].Text = ''
                $lWissel.Text = 'Terug naar inloggen'; $lWissel.Top = 330; $lWissel.Visible = $true
                $bHoofd.Text = 'Opslaan'; $bHoofd.Top = 444; $melding.Top = 500
                $f.ActiveControl = $vCode[1]
            }
            'koppel' {
                $kop.Text = 'Koppel je authenticator-app'
                $uitleg.Text = 'Open een authenticator-app op je telefoon (bijvoorbeeld Microsoft Authenticator, Google Authenticator of 2FAS), kies "Account toevoegen" en scan deze QR-code.'
                $qr.Visible = $true; $geheimTekst.Visible = $true; $geheimLabel.Visible = $true
                $vCode[0].Top = 414; $vCode[1].Top = 436; $vCode[1].Text = ''; foreach ($c in $vCode) { $c.Visible = $true }
                $bHoofd.Text = 'Bevestigen'; $bHoofd.Top = 474
                $melding.Top = 520
                $f.ActiveControl = $vCode[1]
            }
            'herstel' {
                $kop.Text = 'Bewaar je herstelcodes'
                $uitleg.Text = 'Ben je je telefoon kwijt? Dan kun je met een van deze codes inloggen. Elke code werkt een keer. Bewaar ze op een veilige plek, niet alleen op deze pc.'
                $codes.Visible = $true; $bKopie.Visible = $true; $bOpslaan.Visible = $true; $bewaard.Visible = $true; $bewaard.Checked = $false
                $bHoofd.Text = 'Klaar'; $bHoofd.Top = 458; $bHoofd.Enabled = $false
            }
            'code' {
                $kop.Text = 'Code invullen'
                $st.Herstel = $false
                $uitleg.Text = 'Open je authenticator-app en vul de code van 6 cijfers voor Kliplab in.'
                $vCode[0].Text = 'Code uit je authenticator-app (6 cijfers)'; $vCode[0].Top = 140; $vCode[1].Top = 162; $vCode[1].Text = ''
                foreach ($c in $vCode) { $c.Visible = $true }
                $lHerstel.Text = 'Telefoon kwijt? Gebruik een herstelcode'; $lHerstel.Visible = $true
                $bHoofd.Text = 'Inloggen'; $bHoofd.Top = 444; $melding.Top = 500
                $f.ActiveControl = $vCode[1]
            }
        }
    }

    $bewaard.Add_CheckedChanged({ $bHoofd.Enabled = $bewaard.Checked })
    $bKopie.Add_Click({ try { [System.Windows.Forms.Clipboard]::SetText($codes.Text) } catch { } })
    $bOpslaan.Add_Click({
        $d = New-Object System.Windows.Forms.SaveFileDialog
        $d.FileName = 'Kliplab-herstelcodes.txt'; $d.Filter = 'Tekstbestand (*.txt)|*.txt'
        if ($d.ShowDialog($f) -eq 'OK') { Set-Content -LiteralPath $d.FileName -Value ("Kliplab-herstelcodes voor " + $st.Email + "`r`n`r`n" + $codes.Text) -Encoding UTF8 }
    })
    $lWissel.Add_LinkClicked({ if ($st.Stap -eq 'login') { Toon-Stap 'registreer' } else { Toon-Stap 'login' } })
    $lVergeten.Add_LinkClicked({ $st.Email = $vEmail[1].Text.Trim(); Toon-Stap 'vergeten' })
    $lHerstel.Add_LinkClicked({
        $st.Herstel = -not $st.Herstel
        if ($st.Herstel) { $vCode[0].Text = 'Herstelcode (bijvoorbeeld abcde-fghjk)'; $lHerstel.Text = 'Toch de code uit de app gebruiken' }
        else { $vCode[0].Text = 'Code uit je authenticator-app (6 cijfers)'; $lHerstel.Text = 'Telefoon kwijt? Gebruik een herstelcode' }
        $vCode[1].Text = ''; $f.ActiveControl = $vCode[1]
    })

    function Bezig([bool]$aan) { $f.UseWaitCursor = $aan; $bHoofd.Enabled = -not $aan; [System.Windows.Forms.Application]::DoEvents() }
    # Vraagt een nieuw account (of een nieuwe QR-code voor een account dat nooit af is gemaakt) en toont de QR-code.
    function Start-Koppelen([string]$wachtwoord) {
        Bezig $true; $r = Invoke-KliplabAccount 'POST' '/account/registreer' @{ email = $st.Email; wachtwoord = $wachtwoord } ''; Bezig $false
        if (-not $r.Ok) {
            if ($r.Status -eq 409 -and $r.Data.error -eq 'bestaat_al') { Toon-Stap 'login'; $melding.Text = Account-Foutmelding $r; return }
            $melding.Text = Account-Foutmelding $r; return
        }
        $vWw[1].Text = ''; $vWw2[1].Text = ''
        $st.SetupToken = [string]$r.Data.setup_token
        $rijen = @($r.Data.qr | ForEach-Object { [string]$_ })
        $px = [math]::Max(2, [math]::Floor(228 / ($rijen.Count + 8)))
        $qr.Image = Maak-QrBeeld $rijen $px
        $g = [string]$r.Data.geheim
        $geheimTekst.Text = (($g -split '(.{4})' | Where-Object { $_ }) -join ' ')
        Toon-Stap 'koppel'
    }
    function Ingelogd($data) {
        Bewaar-Account $st.Email ([string]$data.sessie) ([double]$data.verloopt)
    }

    $bHoofd.Add_Click({
        $melding.Text = ''; $melding.ForeColor = $K.Rood
        switch ($st.Stap) {
            'login' {
                $st.Email = $vEmail[1].Text.Trim()
                Bezig $true; $r = Invoke-KliplabAccount 'POST' '/account/login' @{ email = $st.Email; wachtwoord = $vWw[1].Text } ''; Bezig $false
                # Account bestaat, maar de authenticator-app is bij het aanmaken nooit gekoppeld: dat nu alsnog doen.
                if (-not $r.Ok -and $r.Status -eq 409 -and $r.Data.error -eq 'niet_afgemaakt') { Start-Koppelen $vWw[1].Text; return }
                if (-not $r.Ok) { $melding.Text = Account-Foutmelding $r; return }
                $vWw[1].Text = ''; $st.LoginToken = [string]$r.Data.login_token; Toon-Stap 'code'
            }
            'registreer' {
                if ($vWw[1].Text -ne $vWw2[1].Text) { $melding.Text = 'De twee wachtwoorden zijn niet gelijk.'; return }
                $st.Email = $vEmail[1].Text.Trim()
                Start-Koppelen $vWw[1].Text
            }
            'koppel' {
                Bezig $true; $r = Invoke-KliplabAccount 'POST' '/account/registreer/bevestig' @{ setup_token = $st.SetupToken; code = $vCode[1].Text.Trim() } ''; Bezig $false
                if (-not $r.Ok) {
                    $melding.Text = Account-Foutmelding $r
                    if ($r.Status -eq 401 -and $r.Data.error -eq 'verlopen') { Toon-Stap 'registreer'; $melding.Text = Account-Foutmelding $r }
                    return
                }
                Ingelogd $r.Data
                $codes.Text = (@($r.Data.herstelcodes) -join "`r`n")
                $qr.Image = $null; $geheimTekst.Text = ''
                Toon-Stap 'herstel'
            }
            'herstel' { $st.Klaar = $true; $f.Close() }
            'vergeten' {
                $st.Email = $vEmail[1].Text.Trim()
                Bezig $true; $r = Invoke-KliplabAccount 'POST' '/account/wachtwoord/vergeten' @{ email = $st.Email } ''; Bezig $false
                if (-not $r.Ok) { $melding.Text = Account-Foutmelding $r; return }
                Toon-Stap 'nieuwww'
            }
            'nieuwww' {
                if ($vWw[1].Text -ne $vWw2[1].Text) { $melding.Text = 'De twee wachtwoorden zijn niet gelijk.'; return }
                Bezig $true; $r = Invoke-KliplabAccount 'POST' '/account/wachtwoord/nieuw' @{ email = $st.Email; code = $vCode[1].Text.Trim(); wachtwoord = $vWw[1].Text } ''; Bezig $false
                if (-not $r.Ok) { $melding.Text = Account-Foutmelding $r; return }
                $vWw[1].Text = ''; $vWw2[1].Text = ''
                Toon-Stap 'login'
                $melding.ForeColor = $K.Accent; $melding.Text = 'Je wachtwoord is gewijzigd. Log nu in met je nieuwe wachtwoord.'
            }
            'code' {
                $b = @{ login_token = $st.LoginToken }
                if ($st.Herstel) { $b.herstelcode = $vCode[1].Text.Trim() } else { $b.code = $vCode[1].Text.Trim() }
                Bezig $true; $r = Invoke-KliplabAccount 'POST' '/account/login/code' $b ''; Bezig $false
                if (-not $r.Ok) {
                    if ($r.Status -eq 401 -and $r.Data.error -eq 'verlopen') { Toon-Stap 'login'; $melding.Text = Account-Foutmelding $r; return }
                    $melding.Text = Account-Foutmelding $r; $vCode[1].SelectAll(); return
                }
                Ingelogd $r.Data
                $over = [int]$r.Data.herstelcodes_over
                if ($st.Herstel -and $over -le 3) {
                    [System.Windows.Forms.MessageBox]::Show($f, ('Je hebt nog ' + $over + ' herstelcodes over. Koppel je authenticator-app opnieuw zodra je weer een telefoon hebt.'), 'Kliplab') | Out-Null
                }
                $st.Klaar = $true; $f.Close()
            }
        }
    })
    $f.AcceptButton = $bHoofd

    if ($bekendEmail) { Toon-Stap 'login' } else { Toon-Stap 'registreer' }
    [void]$f.ShowDialog()
    $f.Dispose()
    return [bool]$st.Klaar
}
