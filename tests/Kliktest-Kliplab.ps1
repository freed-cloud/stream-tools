# Kliktest voor het Kliplab-hoofdvenster. Wordt tijdens de rooktest (KLIPLAB_ROOKTEST) door Stream-app.ps1
# zelf geladen (dot-source), in het lopende venster. Doet per pagina:
#   - een schermafbeelding (ook naar beneden gescrold als de pagina langer is dan het venster),
#   - de zichtbare knoppen tellen en opschrijven,
#   - elke knop en elk menu-item echt aanklikken. Meldingen en vensters die daarbij opengaan worden meteen
#     gesloten met Annuleren of Nee (zo wordt er nooit iets weggegooid), en hun tekst komt in het verslag.
# Een paar knoppen klikt de test niet aan, omdat ze echt zouden uploaden of 300 MB downloaden; die staan
# met reden in het verslag. Uitkomst: $klikRegels (verslag) en $klikFouten (fouten).

try {
    Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
namespace KliplabTest {
    // Een muisklik als echte Windows-berichten naar een venster (zoals Windows hem stuurt bij een klik).
    public static class Muis {
        [DllImport("user32.dll")] static extern IntPtr SendMessageW(IntPtr h, uint m, IntPtr w, IntPtr l);
        public static bool Klik(IntPtr h, IntPtr punt, bool rechts) {
            SendMessageW(h, 0x0200, IntPtr.Zero, punt);                                   // WM_MOUSEMOVE
            SendMessageW(h, rechts ? 0x0204u : 0x0201u, (IntPtr)(rechts ? 2 : 1), punt); // knop omlaag
            SendMessageW(h, rechts ? 0x0205u : 0x0202u, IntPtr.Zero, punt);               // knop omhoog
            return true;
        }
    }
    public static class Dialogen {
        delegate bool EnumProc(IntPtr h, IntPtr l);
        [DllImport("user32.dll")] static extern bool EnumThreadWindows(uint t, EnumProc f, IntPtr l);
        [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassNameW(IntPtr h, StringBuilder s, int n);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
        [DllImport("user32.dll")] static extern IntPtr GetDlgItem(IntPtr h, int id);
        [DllImport("user32.dll")] static extern bool PostMessageW(IntPtr h, uint m, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
        static string Tekst(IntPtr h) { var b = new StringBuilder(4096); GetWindowTextW(h, b, b.Capacity); return b.ToString(); }
        // Sluit alle zichtbare Windows-dialogen (meldingen, mapkeuze, bestandskeuze) van deze thread:
        // eerst Annuleren (2), dan Nee (7). Geeft "titel: tekst" van elk gesloten dialoog terug.
        public static string[] Sluit() {
            var uit = new List<string>();
            EnumThreadWindows(GetCurrentThreadId(), (h, l) => {
                var c = new StringBuilder(64); GetClassNameW(h, c, 64);
                if (c.ToString() == "#32770" && IsWindowVisible(h)) {
                    IntPtr s = GetDlgItem(h, 0xFFFF);
                    uit.Add(Tekst(h) + ": " + (s != IntPtr.Zero ? Tekst(s) : "(venster)"));
                    PostMessageW(h, 0x0111, (IntPtr)2, IntPtr.Zero);
                    PostMessageW(h, 0x0111, (IntPtr)7, IntPtr.Zero);
                }
                return true;
            }, IntPtr.Zero);
            return uit.ToArray();
        }
    }
}
'@
} catch { }

$script:klikRegels = New-Object System.Collections.Generic.List[string]
$script:klikFouten = New-Object System.Collections.Generic.List[string]
$script:klikGezien = New-Object System.Collections.Generic.List[string]
$schermMap = $env:KLIPLAB_SCHERMDIR
New-Item -ItemType Directory -Force -Path $schermMap | Out-Null

# Sluiter: draait op dezelfde thread, ook tijdens een melding of dialoog (die heeft een eigen berichtenlus).
$script:klikSluiter = New-Object System.Windows.Forms.Timer
$script:klikSluiter.Interval = 300
$script:klikSluiter.Add_Tick({
    try { foreach ($t in [KliplabTest.Dialogen]::Sluit()) { $script:klikGezien.Add(($t -replace '\s+', ' ').Trim()) } } catch { }
    foreach ($f in @([System.Windows.Forms.Application]::OpenForms)) {
        if ($f -ne $form -and $f.Visible -and -not $f.IsDisposed) {
            $script:klikGezien.Add('Venster "' + $f.Text + '"')
            try { $f.DialogResult = 'Cancel'; $f.Close() } catch { }
        }
    }
})
$script:klikSluiter.Start()

function Alle-Knoppen($c) {
    foreach ($k in $c.Controls) {
        if ($k -is [System.Windows.Forms.Button] -and $k.Visible) { $k }
        if ($k.HasChildren) { Alle-Knoppen $k }
    }
}
function Scroll-Panelen($c) {
    foreach ($k in $c.Controls) {
        if ($k -is [System.Windows.Forms.ScrollableControl] -and $k.AutoScroll -and $k.VerticalScroll.Visible) { $k }
        if ($k.HasChildren) { Scroll-Panelen $k }
    }
}
function Bewaar-Scherm([string]$naam) {
    [System.Windows.Forms.Application]::DoEvents()
    $bmp = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
    try {
        $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height)))
        $bmp.Save((Join-Path $schermMap ($naam + '.png')), [System.Drawing.Imaging.ImageFormat]::Png)
    } finally { $bmp.Dispose() }
}
# Zoals het echt op het scherm staat (met titelbalk en echte schuifbalken; DrawToBitmap tekent die anders).
function Bewaar-EchtScherm([string]$naam) {
    try {
        $form.Activate(); [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 400; [System.Windows.Forms.Application]::DoEvents()
        $vak = [System.Drawing.Rectangle]::Intersect($form.Bounds, [System.Windows.Forms.Screen]::FromControl($form).Bounds)
        $bmp = New-Object System.Drawing.Bitmap($vak.Width, $vak.Height)
        $gr = [System.Drawing.Graphics]::FromImage($bmp); $gr.CopyFromScreen($vak.Location, [System.Drawing.Point]::Empty, $vak.Size); $gr.Dispose()
        $bmp.Save((Join-Path $schermMap ($naam + '.png')), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    } catch { }
}
function Bestandsnaam([string]$pagina) { return 'kliplab-' + (($pagina.ToLowerInvariant()) -replace '[^a-z0-9]+', '-').Trim('-') }

# Een klik uitvoeren en opschrijven wat er gebeurde: welke meldingen opengingen en of er een fout was.
function Klik([string]$pagina, [string]$wat, [scriptblock]$actie) {
    $script:klikGezien.Clear()
    # Op Clips en Opslag voor elke klik weer de eerste regel kiezen (een vorige klik kan de clip verplaatst hebben).
    if ($pagina -eq 'Clips' -and $lvClips.Items.Count) { $lvClips.SelectedItems.Clear(); $lvClips.Items[0].Selected = $true }
    if ($pagina -eq 'Opslag' -and $lvOpn.Items.Count -and -not $lvOpn.SelectedItems.Count) { $lvOpn.Items[0].Selected = $true }
    $voor = $global:Error.Count
    $fout = ''
    try { & $actie } catch { $fout = $_.Exception.Message }
    for ($i = 0; $i -lt 4; $i++) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 100 }
    # Fouten die de code zelf al opvangt (ook -ErrorAction SilentlyContinue) komen in $Error: opschrijven om na te lezen.
    $nieuw = $global:Error.Count - $voor
    $intern = ''
    if ($nieuw -gt 0) { $intern = (@($global:Error | Select-Object -First $nieuw | ForEach-Object { [string]$_.Exception.Message } | Select-Object -Unique) -join ' | ') }
    $gezien = (@($script:klikGezien) | Select-Object -Unique) -join ' || '
    if ($gezien.Length -gt 400) { $gezien = $gezien.Substring(0, 400) + '...' }
    $status = ''; try { if ($lPStatus.Text) { $status = ' [status Posten: ' + (($lPStatus.Text -replace '\s+', ' ').Trim()) + ']' } } catch { }
    if ($fout) {
        $script:klikFouten.Add(('{0} > {1}: {2}' -f $pagina, $wat, $fout))
        $script:klikRegels.Add(('KLIK FOUT  {0} > {1}: {2}' -f $pagina, $wat, $fout))
    } else {
        $script:klikRegels.Add(('KLIK ok    {0} > {1}{2}{3}{4}' -f $pagina, $wat, $(if ($gezien) { '  -> ' + $gezien } else { '' }), $status, $(if ($intern) { '  [intern: ' + $intern + ']' } else { '' })))
    }
    try { $lPStatus.Text = '' } catch { }
}

# Knoppen die de test niet aanklikt (met de reden). Hun code is wel geladen en wordt bij Posten getest in Run-Tests.ps1.
$nietKlikken = @{
    'Volgende clip nu posten'   = 'zou echt naar YouTube uploaden (inloggen in de browser)'
    'Nu posten op alle socials' = 'zou echt naar YouTube uploaden (inloggen in de browser)'
    'Alleen YouTube'       = 'zou echt naar YouTube uploaden (inloggen in de browser)'
    'Cijfers nu ophalen'   = 'haalt cijfers op bij YouTube (inloggen in de browser)'
    'Installeren'          = 'downloadt ongeveer 300 MB'
    'Opnieuw installeren'  = 'downloadt ongeveer 300 MB'
    'Onderdelen opnieuw installeren (ongeveer 300 MB)' = 'downloadt ongeveer 300 MB'
    'Opslaan'              = 'sluit Kliplab; wordt als allerlaatste aangeklikt'
    'Uitloggen'            = 'sluit Kliplab'
    'Naar TikTok'          = 'zou echt naar TikTok uploaden; wordt hieronder apart getest met een nep-TikTok'
    'TikTok koppelen'      = 'opent de inlogpagina van TikTok in de browser'
}

function Test-Pagina([string]$pagina) {
    Toon-Pagina $pagina
    [System.Windows.Forms.Application]::DoEvents()
    $pg = $paginas[$pagina]
    if (-not $pg.Visible) { $script:klikFouten.Add($pagina + ': pagina gaat niet open'); return }
    # Schermafbeeldingen: bovenaan, en bij een lange pagina ook verder naar beneden.
    $basis = Bestandsnaam $pagina
    Bewaar-Scherm $basis
    $sp = @(Scroll-Panelen $pg) | Select-Object -First 1
    if ($sp) {
        $n = 2
        while ($n -le 6) {
            $oud = $sp.VerticalScroll.Value
            $sp.AutoScrollPosition = New-Object System.Drawing.Point(0, ($oud + [int]($sp.ClientSize.Height * 0.85)))
            [System.Windows.Forms.Application]::DoEvents()
            if ($sp.VerticalScroll.Value -eq $oud) { break }
            Bewaar-Scherm ($basis + '-' + $n); $n++
        }
        $sp.AutoScrollPosition = New-Object System.Drawing.Point(0, 0)
    }
    $knoppen = @(Alle-Knoppen $pg)
    $script:klikRegels.Add(('KNOPPEN    {0}: {1} zichtbaar: {2}' -f $pagina, $knoppen.Count, ((@($knoppen | ForEach-Object { $_.Text.Trim() })) -join ' | ')))
    foreach ($k in $knoppen) {
        $tekst = ($k.Text -replace ([string][char]0x25BE), '').Trim()
        if ($nietKlikken.ContainsKey($tekst)) { $script:klikRegels.Add(('NIET       {0} > {1}: {2}' -f $pagina, $tekst, $nietKlikken[$tekst])); continue }
        if ($k.Tag -is [System.Windows.Forms.ContextMenuStrip]) {
            # Menuknop: het menu openen en dichtdoen, en daarna elk item aanklikken.
            Klik $pagina ($tekst + ' (menu openen)') { $k.PerformClick(); [System.Windows.Forms.Application]::DoEvents(); $k.Tag.Close() }
            Test-Menu $pagina $tekst $k.Tag.Items
            continue
        }
        if (-not $k.Enabled) { $script:klikRegels.Add(('UIT        {0} > {1}: knop staat uit (grijs)' -f $pagina, $tekst)); continue }
        Klik $pagina $tekst { $k.PerformClick() }
        if ($k.Text.Trim() -ne $tekst) { $script:klikRegels.Add(('NA KLIK    {0} > {1}: knop heet nu "{2}"' -f $pagina, $tekst, $k.Text.Trim())) }
        if (-not $paginas[$pagina].Visible) {   # een knop die naar een andere pagina gaat
            $script:klikRegels.Add(('NA KLIK    {0} > {1}: opent pagina {2}' -f $pagina, $tekst, (@($paginas.Keys | Where-Object { $paginas[$_].Visible }) -join ',')))
            Toon-Pagina $pagina
        }
    }
}
function Test-Menu([string]$pagina, [string]$pad, $items) {
    foreach ($mi in @($items)) {
        if ($mi -isnot [System.Windows.Forms.ToolStripMenuItem]) { continue }
        $naam = $pad + ' > ' + $mi.Text
        if ($mi.DropDownItems.Count) { Test-Menu $pagina $naam $mi.DropDownItems; continue }
        if ($nietKlikken.ContainsKey($mi.Text)) { $script:klikRegels.Add(('NIET       {0} > {1}: {2}' -f $pagina, $naam, $nietKlikken[$mi.Text])); continue }
        if (-not $mi.Available) { $script:klikRegels.Add(('VERBORGEN  {0} > {1}' -f $pagina, $naam)); continue }
        if (-not $mi.Enabled) { $script:klikRegels.Add(('UIT        {0} > {1}: staat uit (grijs)' -f $pagina, $naam)); continue }
        Klik $pagina $naam { $mi.PerformClick() }
    }
}

$form.WindowState = 'Normal'; $form.Size = '1240,800'
[System.Windows.Forms.Application]::DoEvents()

# Menu links: elke knop opent zijn pagina.
foreach ($naam in @($navKnoppen.Keys)) {
    $b = $navKnoppen[$naam]
    if (-not $b.Visible) { $script:klikRegels.Add(('MENU       {0}: niet in het menu (alles klaar)' -f $naam)); continue }
    $b.PerformClick(); [System.Windows.Forms.Application]::DoEvents()
    if ($paginas[$naam].Visible) { $script:klikRegels.Add(('MENU ok    ' + $naam)) } else { $script:klikFouten.Add('Menu ' + $naam + ': pagina gaat niet open') }
}
$script:klikRegels.Add('MENU       zichtbaar: ' + ((@($navKnoppen.Keys | Where-Object { $navKnoppen[$_].Visible } | Sort-Object)) -join ', '))

# Nieuwe versie van Kliplab: die moet bovenin te zien zijn (Kliplab staat vaak dagen open) en weer weggaan als je bij bent.
Toon-Pagina 'Overzicht'
Toon-Update ([pscustomobject]@{ Versie = '99.0.0' })
[System.Windows.Forms.Application]::DoEvents()
Bewaar-Scherm 'kliplab-nieuwe-versie'
if ($werk.Visible -and $werk.Text -match 'Bijwerken naar 99\.0\.0' -and $werk.Right -le $zijStatus.Left -and $script:UpdateRegel -match '99\.0\.0') { $script:klikRegels.Add('UPDATE ok  bovenin: ' + $werk.Text) }
else { $script:klikFouten.Add('Nieuwe versie staat niet (goed) bovenin: "' + $werk.Text + '", zichtbaar ' + $werk.Visible) }
Toon-Update $null
if ($werk.Text -match 'Bijwerken' -or $script:UpdateRegel) { $script:klikFouten.Add('De regel over een nieuwe versie blijft staan terwijl je bij bent') }

# Loopt het maken van clips vast, dan staat dat op Overzicht (en niet alleen in het logboek). Daarna weer weg.
New-Item -ItemType Directory -Force -Path $hulp | Out-Null
Storing-Zet $hulp 'clip:kliktest' 'Van Kliplab 2026-12-26 20-00-00 komt geen staande clip: het bestand is niet te lezen, waarschijnlijk is het beschadigd. De andere clips gaan gewoon door. Speelt het bestand in de map F9-clips niet af, dan mag je het weggooien.'
Ververs-Start; [System.Windows.Forms.Application]::DoEvents()
Bewaar-Scherm 'kliplab-storing'
$scrollDeel = $kStatus.Parent; while ($scrollDeel -and -not ($scrollDeel -is [System.Windows.Forms.ScrollableControl] -and $scrollDeel.VerticalScroll.Visible)) { $scrollDeel = $scrollDeel.Parent }
if ($scrollDeel) { $scrollDeel.ScrollControlIntoView($kStatus); [System.Windows.Forms.Application]::DoEvents(); Bewaar-Scherm 'kliplab-storing-onderaan'; $scrollDeel.AutoScrollPosition = New-Object System.Drawing.Point(0, 0) }
if ($lblStatus.Text -match 'Let op: Van Kliplab 2026-12-26' -and $lblStatus.Text -notmatch 'Alles is bij' -and $lblHulp.Text -match 'Let op' -and @($script:StoringRegels).Count -eq 1) { $script:klikRegels.Add('STORING ok op Overzicht: ' + $lblStatus.Text) }
else { $script:klikFouten.Add('Een storing staat niet op Overzicht: "' + $lblStatus.Text + '"') }
Storing-Weg $hulp 'clip:kliktest'; Ververs-Start
if ($lblStatus.Text -match 'Let op: Van' -or $lblHulp.Text -match 'Let op' -or @($script:StoringRegels).Count) { $script:klikFouten.Add('Een opgeloste storing blijft op Overzicht staan') }
# Geen toestemming voor de weergaven van je Reels: ook dat staat op Overzicht. Daarna weer weg.
$imHad = Test-Path -LiteralPath $InstaFile
if (-not $imHad) { Save-Koppeling $InstaFile ([pscustomobject]@{ IgId = '1'; IgNaam = 'test'; Auto = $true }) }
Save-Json (Get-InstaMeetFile) ([pscustomobject]@{ soort = 'toestemming'; gemeld = '2026-12-28' })
Ververs-Start; [System.Windows.Forms.Application]::DoEvents()
if ($lblStatus.Text -match 'Let op: Kliplab ziet de weergaven van je Reels niet' -and $lblHulp.Text -match 'Let op') { $script:klikRegels.Add('INSTAGRAM ok ontbrekende toestemming staat op Overzicht') }
else { $script:klikFouten.Add('Ontbrekende toestemming voor Instagram staat niet op Overzicht: "' + $lblStatus.Text + '"') }
Bewaar-Scherm 'kliplab-instagram-toestemming'
Reset-InstaMeting; if (-not $imHad) { Remove-Item -LiteralPath $InstaFile -Force }
Ververs-Start
if ($lblStatus.Text -match 'weergaven van je Reels') { $script:klikFouten.Add('De melding over Instagram blijft staan na opnieuw koppelen') }

# Beste clip voor TikTok: met nagemaakte weergaven en een nep-TikTok. Knop Naar TikTok, Overslaan, en de kaart zonder koppeling.
try {
    $ttEcht = @{}; foreach ($fn in 'Invoke-TikTokUpload', 'Get-TikTokToken') { $ttEcht[$fn] = (Get-Item ('function:' + $fn)).ScriptBlock }
    $ttBewaard = Get-Content -LiteralPath $StatusFile -Raw -ErrorAction SilentlyContinue
    $ttClips = @(Get-AllClips | Where-Object { $_.Mp4 -and $_.Key -notlike 'onbekend:*' -and -not $_.Gepost } | Select-Object -First 3)
    if ($ttClips.Count -lt 3) { throw 'te weinig testclips' }
    Reload-State; $n = 0
    foreach ($c in $ttClips) { $n++; $s = Get-State $c.Key; $s.youtube = 'nep' + $n; $s.tiktok = $false; $s.datum = '2026-12-20 12:07' }
    Save-Status
    Save-Cijfers @(@($ttClips[0], 80, 90), @($ttClips[1], 236, 1240), @($ttClips[2], 150, 60) | ForEach-Object { [pscustomobject]@{ Key = $_[0].Key; Views = $_[1]; IgViews = $_[2] } })
    Toon-Pagina 'Overzicht'; Ververs-Wachtrij -Nu; [System.Windows.Forms.Application]::DoEvents()
    if (-not $kTikTok.Visible -or $lTtTitel.Text -ne [string]$ttClips[1].Title) { throw ('de best bekeken clip staat er niet: "' + $lTtTitel.Text + '"') }
    if ($knopTt.Text.Trim() -ne 'TikTok koppelen') { throw ('zonder koppeling hoort er TikTok koppelen te staan: ' + $knopTt.Text) }
    Bewaar-Scherm 'kliplab-tiktok-koppelen'
    Save-Koppeling $TikTokFile ([pscustomobject]@{ ClientKey = 'aw'; Centraal = $true; Naam = 'test'; Scope = 'video.upload'; Refresh = (Protect-Text 'r') })
    function script:Get-TikTokToken { return 'nep' }
    $script:ttVerstuurd = @(); function script:Invoke-TikTokUpload([string]$token, [string]$mp4, $w) { $script:ttVerstuurd += $mp4; return 'OK|nep1' }
    Ververs-Wachtrij -Nu; [System.Windows.Forms.Application]::DoEvents()
    if ($knopTt.Text.Trim() -ne 'Naar TikTok') { throw 'met koppeling hoort er Naar TikTok te staan' }
    if ($lTtInfo.Text -notmatch '1240 keer bekeken op Instagram') { throw ('weergaven staan er niet: ' + $lTtInfo.Text) }
    Bewaar-Scherm 'kliplab-tiktok'
    $voor = $script:klikGezien.Count
    $knopTt.PerformClick(); [System.Windows.Forms.Application]::DoEvents()
    if ($script:ttVerstuurd.Count -ne 1 -or $script:ttVerstuurd[0] -ne [string]$ttClips[1].Mp4) { throw 'Naar TikTok stuurde niet precies de beste clip' }
    if ($script:klikGezien.Count -ne $voor) { throw 'er kwam nog een venster tussen: het hoort een klik te zijn' }
    if ($lTtTitel.Text -ne [string]$ttClips[2].Title -and $lTtTitel.Text -ne [string]$ttClips[0].Title) { throw ('de volgende clip staat niet klaar: ' + $lTtTitel.Text) }
    if ($lTtInfo.Text -notmatch 'TikTok-inbox') { throw ('geen bevestiging: ' + $lTtInfo.Text) }
    Bewaar-Scherm 'kliplab-tiktok-verstuurd'
    $t1 = $lTtTitel.Text; $knopTtNee.PerformClick(); [System.Windows.Forms.Application]::DoEvents()
    if ($lTtTitel.Text -eq $t1) { throw 'Overslaan toont niet de volgende clip' }
    $script:klikRegels.Add('TIKTOK ok  beste clip bovenaan, een klik verstuurt zonder extra venster, volgende clip staat klaar, Overslaan werkt')
} catch { $script:klikFouten.Add('TikTok-kaart: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
finally {
    foreach ($fn in $ttEcht.Keys) { Set-Item ('function:script:' + $fn) $ttEcht[$fn] }
    Remove-Item -LiteralPath $TikTokFile, (Get-CijferFile) -Force -ErrorAction SilentlyContinue
    if ($ttBewaard) { [IO.File]::WriteAllText($StatusFile, $ttBewaard) } else { Remove-Item -LiteralPath $StatusFile, ($StatusFile + '.bak') -Force -ErrorAction SilentlyContinue }
    $script:TtMelding = ''; Reload-State; Ververs-Wachtrij -Nu
}

# Clips: eerst een clip kiezen, dan doen de knoppen echt iets.
$volgorde = @('Overzicht', 'Clips', 'Posten', 'Viraal', 'Instellingen', 'Opslag', 'Logboek', 'Aan de slag')
foreach ($pagina in $volgorde) {
    if (-not $paginas.Contains($pagina)) { $script:klikFouten.Add('pagina ontbreekt: ' + $pagina); continue }
    if ($pagina -eq 'Clips') {
        Toon-Pagina 'Clips'; $cmbBron.SelectedIndex = 1; [System.Windows.Forms.Application]::DoEvents()
        if ($lvClips.Items.Count) { $lvClips.Items[0].Selected = $true }
        $script:klikRegels.Add(('CLIPS      {0} clips in de lijst, de eerste is gekozen' -f $lvClips.Items.Count))
        Vul-SpelMenu
    }
    if ($pagina -eq 'Opslag') { Toon-Pagina 'Opslag'; if ($lvOpn.Items.Count) { $lvOpn.Items[0].Selected = $true } }
    Test-Pagina $pagina
}
# Instellingen met het vinkje "Andere mappen zelf kiezen" uit en aan.
Toon-Pagina 'Instellingen'
foreach ($aan in $false, $true) {
    $chkMappen.Checked = $aan; [System.Windows.Forms.Application]::DoEvents()
    $script:klikRegels.Add(('KNOPPEN    Instellingen, andere mappen {0}: {1} zichtbaar' -f $(if ($aan) { 'open' } else { 'dicht' }), @(Alle-Knoppen $paginas['Instellingen']).Count))
}
Bewaar-Scherm 'kliplab-instellingen-alle-mappen'
$chkMappen.Checked = $false
# Wat ga je posten? Het venster met de drie vragen, met een voorbeeldkeuze vastgelegd (het venster sluit zichzelf).
$script:klikSluiter.Stop()
try {
    $env:KLIPLAB_SOORT_SCHERM = Join-Path $schermMap 'kliplab-wat-ga-je-posten.png'
    $kz = Show-KanaalSoort $null -MetNaam -titel 'Kanaal toevoegen'
    if ($kz) { $script:klikFouten.Add('Wat ga je posten: het venster gaf een keuze terug zonder Opslaan') }
    if (-not (Test-Path -LiteralPath $env:KLIPLAB_SOORT_SCHERM)) { $script:klikFouten.Add('Wat ga je posten: geen schermafbeelding van het venster') }
    else { $script:klikRegels.Add('SOORT      venster "Wat ga je posten?" geopend, ingevuld en vastgelegd') }
} catch { $script:klikFouten.Add('Wat ga je posten: ' + $_.Exception.Message) }
finally { $env:KLIPLAB_SOORT_SCHERM = ''; $script:klikSluiter.Start() }
# Twitch-clips: het venster eerst zonder koppeling, daarna met een nep-koppeling en een nep-Twitch (er gaat niets naar
# het echte Twitch). Elke knop behalve "Twitch koppelen" (opent de browser om in te loggen) wordt aangeklikt.
function Zoek-Ctl($c, [string]$tekst) {
    foreach ($k in $c.Controls) {
        if ($k.Text -eq $tekst) { return $k }
        if ($k.HasChildren) { $r = Zoek-Ctl $k $tekst; if ($r) { return $r } }
    }
    return $null
}
function Test-TwitchVenster([string]$naam, [scriptblock]$doe) {
    $script:twFout = ''; $script:twGedaan = $false; $script:twDoe = $doe; $script:twNaam = $naam
    $tm = New-Object System.Windows.Forms.Timer; $tm.Interval = 300
    $tm.Add_Tick({
        $f = @([System.Windows.Forms.Application]::OpenForms | Where-Object { $_.Text -like 'Twitch-clips*' -and $_.Visible }) | Select-Object -First 1
        if (-not $f) { return }
        $this.Stop()
        try { & $script:twDoe $f; Save-Shot $f (Join-Path $schermMap ('kliplab-twitch-' + $script:twNaam + '.png')) } catch { $script:twFout = $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')' }
        $script:twGedaan = $true; $f.Close()
    })
    $tm.Start()
    try { Show-Twitch } finally { $tm.Stop(); $tm.Dispose() }
    if (-not $script:twGedaan) { $script:klikFouten.Add('Twitch-clips (' + $naam + '): venster ging niet open') }
    if ($script:twFout) { $script:klikFouten.Add('Twitch-clips (' + $naam + '): ' + $script:twFout) }
}
$script:klikSluiter.Stop()
$twApiOud = ${function:script:Invoke-TwitchApi}; $twLinkOud = ${function:script:Get-Kijklink}
try {
    Remove-Item -LiteralPath $TwitchFile -ErrorAction SilentlyContinue
    Test-TwitchVenster 'niet-gekoppeld' {
        param($f)
        if ((Zoek-Ctl $f 'Nu clips maken').Enabled) { throw '"Nu clips maken" hoort grijs te zijn zonder koppeling' }
        if ((Zoek-Ctl $f 'Ontkoppelen').Enabled) { throw '"Ontkoppelen" hoort grijs te zijn zonder koppeling' }
        if ((Zoek-Ctl $f 'Instagram').Enabled) { throw 'de kijklink hoort grijs te zijn zonder koppeling' }
        if (-not (Zoek-Ctl $f 'Niet gekoppeld.')) { throw 'tekst "Niet gekoppeld." ontbreekt' }
        if (-not (Zoek-Ctl $f 'Twitch koppelen')) { throw 'knop "Twitch koppelen" ontbreekt' }
        $script:klikRegels.Add('TWITCH     venster zonder koppeling: Nu clips maken en Ontkoppelen grijs, knop Twitch koppelen (niet aangeklikt: opent de browser)')
    }
    # Nep-koppeling (sleutels versleuteld zoals echt) en nep-Twitch: een opgeslagen uitzending die de testclips van november bevat.
    [pscustomobject]@{ ClientId = 'nep-client'; UserId = '4242'; Login = 'playingparentsnl'; Naam = 'playingparentsnl'; Auto = $true
        Access = (Protect-Text 'nep-toegang'); AccessTot = (Get-Date).ToUniversalTime().AddHours(3).ToString('o'); Refresh = (Protect-Text 'nep-ververs') } | ConvertTo-Json | Set-Content -LiteralPath $TwitchFile -Encoding UTF8
    $script:twClips = New-Object System.Collections.Generic.List[object]
    ${function:script:Invoke-TwitchApi} = {
        param([string]$methode, [string]$pad, $query)
        if ($pad -eq '/videos') { return [pscustomobject]@{ data = @([pscustomobject]@{ id = '777'; type = 'archive'; created_at = '2026-11-01T00:00:00Z'; duration = '1000h0m0s' }) } }
        if ($pad -eq '/videos/clips' -and $methode -eq 'Post') { $script:twClips.Add($query); return [pscustomobject]@{ data = @([pscustomobject]@{ id = ('NepClip' + $script:twClips.Count); edit_url = 'https://www.twitch.tv/x/clip/x' }) } }
        throw ('onverwachte Twitch-aanroep ' + $methode + ' ' + $pad)
    }
    ${function:script:Get-Kijklink} = { return [pscustomobject]@{ links = [pscustomobject]@{ instagram = 'https://kliplab.test/live/nep/i'; youtube = 'https://kliplab.test/live/nep/y'; tiktok = 'https://kliplab.test/live/nep/t' } } }
    Test-TwitchVenster 'gekoppeld' {
        param($f)
        foreach ($x in @(@('Instagram', 'i'), @('TikTok', 't'), @('YouTube', 'y'))) {
            (Zoek-Ctl $f $x[0]).PerformClick(); [System.Windows.Forms.Application]::DoEvents()
            $goed = '/live/nep/' + $x[1] + '. Plak hem in je bio op ' + $x[0]
            if (-not @($f.Controls | Where-Object { $_ -is [System.Windows.Forms.Label] -and $_.Text -like ('Gekopieerd:*' + $goed + '.') }).Count) { throw ('kijklink voor ' + $x[0] + ' niet gekopieerd') }
        }
        $script:klikRegels.Add('TWITCH     kijklink voor je bio: Instagram, TikTok en YouTube gekopieerd, elk een eigen link')
        if (-not (Zoek-Ctl $f 'Gekoppeld: playingparentsnl')) { throw 'naam van het gekoppelde account staat er niet' }
        $nu = Zoek-Ctl $f 'Nu clips maken'
        if (-not $nu.Enabled) { throw '"Nu clips maken" staat grijs terwijl Twitch gekoppeld is' }
        $nu.PerformClick(); [System.Windows.Forms.Application]::DoEvents()
        $st = @($f.Controls | Where-Object { $_ -is [System.Windows.Forms.Label] -and $_.Text -like '*Twitch-clip*' }) | Select-Object -First 1
        if ($script:twClips.Count -lt 1) { throw ('"Nu clips maken" maakte geen enkele Twitch-clip (melding: ' + $(if ($st) { $st.Text } else { 'geen' }) + ')') }
        foreach ($q in $script:twClips) {
            if ($q.broadcaster_id -ne '4242' -or $q.editor_id -ne '4242' -or $q.vod_id -ne '777') { throw 'verkeerd kanaal of verkeerde uitzending in de aanvraag' }
            if ([double]$q.duration -lt 5 -or [double]$q.duration -gt 60 -or [int]$q.vod_offset -lt [double]$q.duration) { throw ('lengte of tijd klopt niet: ' + $q.duration + ' s tot ' + $q.vod_offset) }
            if (-not $q.title -or $q.title -match '#') { throw ('titel klopt niet: ' + $q.title) }
        }
        $script:klikRegels.Add(('TWITCH     Nu clips maken: {0} Twitch-clip(s) aangevraagd bij de nep-Twitch, bijv. "{1}" ({2} s); melding: {3}' -f $script:twClips.Count, $script:twClips[0].title, $script:twClips[0].duration, $(if ($st) { $st.Text } else { '' })))
        $n1 = $script:twClips.Count
        $nu.PerformClick(); [System.Windows.Forms.Application]::DoEvents()
        if ($script:twClips.Count -ne $n1) { throw 'nog een keer klikken maakte dezelfde momenten opnieuw' }
        $script:klikRegels.Add('TWITCH     nog een keer Nu clips maken: geen dubbele Twitch-clips')
        $vk = Zoek-Ctl $f 'Vanzelf Twitch-clips maken'
        if (-not $vk.Checked) { throw 'vinkje "Vanzelf Twitch-clips maken" staat niet aan na koppelen' }
        # Klikken zoals Windows het doet bij een muisklik (OnClick zet het vinkje om en roept de klik-code aan).
        # (Een nagemaakte muisklik werkt hier niet: een vinkje kijkt of het echt onder de muis op het scherm staat.)
        $vkKlik = [System.Windows.Forms.CheckBox].GetMethod('OnClick', [Reflection.BindingFlags]'NonPublic,Instance')
        [void]$vkKlik.Invoke($vk, @([EventArgs]::Empty)); [System.Windows.Forms.Application]::DoEvents()
        if ($vk.Checked -or (Get-Koppeling $TwitchFile).Auto) { throw 'vinkje uitzetten werd niet bewaard' }
        [void]$vkKlik.Invoke($vk, @([EventArgs]::Empty)); [System.Windows.Forms.Application]::DoEvents()
        if (-not (Get-Koppeling $TwitchFile).Auto) { throw 'vinkje weer aanzetten werd niet bewaard' }
        $script:klikRegels.Add('TWITCH     vinkje Vanzelf uit en weer aan: bewaard')
        # Ontkoppelen vraagt eerst; de test antwoordt Nee, dan blijft de koppeling.
        $nee = New-Object System.Windows.Forms.Timer; $nee.Interval = 300
        $nee.Add_Tick({ try { foreach ($t in [KliplabTest.Dialogen]::Sluit()) { $script:twVraag = $t } } catch { } })
        $script:twVraag = ''; $nee.Start()
        try { (Zoek-Ctl $f 'Ontkoppelen').PerformClick() } finally { $nee.Stop(); $nee.Dispose() }
        if (-not (Test-TwitchGekoppeld)) { throw 'Ontkoppelen met Nee haalde de koppeling toch weg' }
        $script:klikRegels.Add('TWITCH     Ontkoppelen met Nee: koppeling blijft (vraag: ' + ($script:twVraag -replace '\s+', ' ') + ')')
    }
    Toon-Pagina 'Instellingen'; Ververs-Koppelingen; [System.Windows.Forms.Application]::DoEvents()
    if ($lKoppel.Text -notlike '*Twitch-clips: gekoppeld, clips gaan vanzelf*') { $script:klikFouten.Add('Instellingen: koppelingen tonen Twitch niet als gekoppeld') }
    else { $script:klikRegels.Add('TWITCH     Instellingen > Koppelingen toont: Twitch-clips gekoppeld') }
    $spK = @(Scroll-Panelen $paginas['Instellingen']) | Select-Object -First 1
    if ($spK) { $spK.ScrollControlIntoView($kInstKoppel); [System.Windows.Forms.Application]::DoEvents() }
    Bewaar-Scherm 'kliplab-instellingen-koppelingen-twitch'
    if ($spK) { $spK.AutoScrollPosition = New-Object System.Drawing.Point(0, 0) }
} catch { $script:klikFouten.Add('Twitch-clips: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
finally {
    ${function:script:Invoke-TwitchApi} = $twApiOud; ${function:script:Get-Kijklink} = $twLinkOud
    Remove-Item -LiteralPath $TwitchFile -ErrorAction SilentlyContinue
    try { Ververs-Koppelingen } catch { }
    $script:klikSluiter.Start()
}
# Clips keuren op je telefoon (1.21.0): het venster openen, beide vinkjes aan- en uitklikken (bewaard in telefoon.json),
# link kopieren en naar de telefoon sturen. "Openen" niet (opent de browser).
$script:klikSluiter.Stop()
try {
    $script:tkFout = ''; $script:tkGedaan = $false
    $tm = New-Object System.Windows.Forms.Timer; $tm.Interval = 300
    $tm.Add_Tick({
        $f = @([System.Windows.Forms.Application]::OpenForms | Where-Object { $_.Text -like 'Clips keuren op je telefoon*' -and $_.Visible }) | Select-Object -First 1
        if (-not $f) { return }
        $this.Stop()
        try {
            $klik = [System.Windows.Forms.CheckBox].GetMethod('OnClick', [Reflection.BindingFlags]'NonPublic,Instance')
            $aan = Zoek-Ctl $f 'Clips naar mijn telefoon sturen om te keuren'
            $voor = Zoek-Ctl $f 'Pas posten nadat ik een clip heb goedgekeurd'
            if (-not $aan -or -not $voor) { throw 'vinkjes ontbreken' }
            if ($aan.Checked -or $voor.Enabled) { throw 'standaard hoort keuren uit te staan (en het tweede vinkje grijs)' }
            [void]$klik.Invoke($aan, @([EventArgs]::Empty)); [System.Windows.Forms.Application]::DoEvents()
            $t = Telefoon-Lees $script:TelefoonMap
            if (-not $t.Aan -or $t.VoorPosten -or -not $voor.Enabled -or $voor.Checked) { throw 'aanzetten werd niet bewaard, of "pas posten na goedkeuring" staat niet standaard uit (posten moet gewoon doorgaan)' }
            if ([string]$t.Map -ne $SocialsDir) { throw ('verkeerde clipsmap bewaard: ' + $t.Map) }
            $script:klikRegels.Add('TELEFOON   Clips keuren aan: bewaard, "pas posten na goedkeuring" staat standaard uit, clipsmap ' + $t.Map)
            [void]$klik.Invoke($voor, @([EventArgs]::Empty)); [System.Windows.Forms.Application]::DoEvents()
            if (-not (Telefoon-Lees $script:TelefoonMap).VoorPosten) { throw '"pas posten na goedkeuring" aanzetten werd niet bewaard' }
            [void]$klik.Invoke($voor, @([EventArgs]::Empty)); [System.Windows.Forms.Application]::DoEvents()
            if ((Telefoon-Lees $script:TelefoonMap).VoorPosten) { throw '"pas posten na goedkeuring" weer uitzetten werd niet bewaard' }
            $script:klikRegels.Add('TELEFOON   vinkje "pas posten na goedkeuring" aan en weer uit: bewaard')
            (Zoek-Ctl $f 'Link kopiëren').PerformClick(); [System.Windows.Forms.Application]::DoEvents()
            $kb = ''; try { $kb = [System.Windows.Forms.Clipboard]::GetText() } catch { }
            if ($kb -notmatch '/app$') { throw ('Link kopiëren zette geen app-link op het klembord: ' + $kb) }
            $script:klikRegels.Add('TELEFOON   Link kopiëren: ' + $kb)
            $stuur = Zoek-Ctl $f 'Link naar mijn telefoon sturen'
            if ($stuur.Enabled) { $stuur.PerformClick(); [System.Windows.Forms.Application]::DoEvents(); $script:klikRegels.Add('TELEFOON   Link naar mijn telefoon sturen: aangeklikt (in de test niet echt verstuurd)') }
            else { $script:klikRegels.Add('TELEFOON   Link naar mijn telefoon sturen: grijs, want Meldingen op je telefoon staat niet aan') }
            Save-Shot $f (Join-Path $schermMap 'kliplab-telefoon-keuren.png')
        } catch { $script:tkFout = $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')' }
        $script:tkGedaan = $true; $f.Close()
    })
    $tm.Start()
    try { Show-TelefoonKeuren } finally { $tm.Stop(); $tm.Dispose() }
    if (-not $script:tkGedaan) { $script:klikFouten.Add('Clips keuren op je telefoon: venster ging niet open') }
    if ($script:tkFout) { $script:klikFouten.Add('Clips keuren op je telefoon: ' + $script:tkFout) }
    Ververs-Koppelingen
    if ($lKoppel.Text -notlike '*Clips keuren op je telefoon: aan (posten gaat door, afgekeurde clips niet*') { $script:klikFouten.Add('Instellingen: koppelingen tonen Clips keuren niet als aan: ' + $lKoppel.Text) }
    else { $script:klikRegels.Add('TELEFOON   Instellingen > Koppelingen toont: Clips keuren op je telefoon aan') }
} catch { $script:klikFouten.Add('Clips keuren op je telefoon: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
finally {
    # Weer uit, zodat de rest van de kliktest posten zoals altijd test.
    try { $t = Telefoon-Lees $script:TelefoonMap; $t.Aan = $false; Telefoon-Bewaar $script:TelefoonMap $t } catch { }
    try { Ververs-Koppelingen } catch { }
    $script:klikSluiter.Start()
}
# Verhaal op Instagram: zelf kiezen hoe laat het geplaatst wordt (1.39.0).
$script:klikSluiter.Stop()
$vhVoor = $null; $vhInstaOud = ${function:script:Test-InstaGekoppeld}
try {
    function script:Test-InstaGekoppeld { return $true }      # anders staat er alleen dat Instagram nog niet gekoppeld is
    $vhVoor = Verhaal-Lees $script:TelefoonMap
    $script:vhFout = ''; $script:vhGedaan = $false
    $tm = New-Object System.Windows.Forms.Timer; $tm.Interval = 300
    $tm.Add_Tick({
        $f = @([System.Windows.Forms.Application]::OpenForms | Where-Object { $_.Text -like 'Verhaal op Instagram*' -and $_.Visible }) | Select-Object -First 1
        if (-not $f) { return }
        $this.Stop()
        try {
            $aan = Zoek-Ctl $f 'Verhaal maken als ik ga streamen'; $start = Zoek-Ctl $f '21:00'; $plaats = Zoek-Ctl $f '20:00'; $op = Zoek-Ctl $f 'Opslaan'
            if (-not $aan -or -not $start -or -not $plaats -or -not $op) { throw 'vinkje, starttijd 21:00, tijdstip 20:00 of Opslaan ontbreekt' }
            $vink = Zoek-Ctl $f 'Verhaal vanzelf op Instagram zetten om'
            if (-not $vink -or $vink.Bounds.IntersectsWith($plaats.Bounds) -or $plaats.Right -gt $plaats.Parent.ClientSize.Width) { throw 'het vak voor het tijdstip loopt over de tekst of uit beeld' }
            $aan.Checked = $true; $plaats.Text = '21:30'; $op.PerformClick(); [System.Windows.Forms.Application]::DoEvents()
            if ((Verhaal-Lees $script:TelefoonMap).Aan) { throw 'een tijdstip na de start werd toch bewaard' }
            $plaats.Text = '18:30'; $op.PerformClick(); [System.Windows.Forms.Application]::DoEvents()
            $n = Verhaal-Lees $script:TelefoonMap
            if (-not $n.Aan -or $n.MinutenVooraf -ne 150 -or (Verhaal-PlaatsTijd $n) -ne '18:30') { throw ('tijdstip 18:30 niet goed bewaard: ' + $n.MinutenVooraf) }
            $melding = [string](@($f.Controls | Where-Object { $_ -is [System.Windows.Forms.Label] -and $_.Text -like 'Opgeslagen.*' }) | Select-Object -First 1).Text
            if ($melding -notmatch 'Volgende verhaal: (vandaag|morgen) om 18:30\.|Het verhaal komt er binnen een paar minuten op\.') { throw ('na Opslaan staat er niet wanneer het verhaal komt: ' + $melding) }
            $script:klikRegels.Add('VERHAAL    tijdstip 18:30 bewaard, 21:30 (na de start) geweigerd; melding: ' + $melding)
            Save-Shot $f (Join-Path $schermMap 'kliplab-verhaal.png')
        } catch { $script:vhFout = $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')' }
        $script:vhGedaan = $true; $f.Close()
    })
    $tm.Start()
    try { Show-Verhaal } finally { $tm.Stop(); $tm.Dispose() }
    if (-not $script:vhGedaan) { $script:klikFouten.Add('Verhaal op Instagram: venster ging niet open') }
    if ($script:vhFout) { $script:klikFouten.Add('Verhaal op Instagram: ' + $script:vhFout) }
} catch { $script:klikFouten.Add('Verhaal op Instagram: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
finally {
    ${function:script:Test-InstaGekoppeld} = $vhInstaOud
    if ($vhVoor) { try { Verhaal-Bewaar $script:TelefoonMap $vhVoor } catch { } }
    try { Ververs-Koppelingen } catch { }
    $script:klikSluiter.Start()
}
# Wacht tot een kanaalwissel (kleurovergang en kaartje) klaar is.
function Wacht-Overgang {
    for ($i = 0; $i -lt 60 -and $script:Overgang; $i++) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 50 }
    [System.Windows.Forms.Application]::DoEvents()
}
# Meerdere kanalen: een extra kanaal (nieuws, met AI) maken, ernaar wisselen en weer terug. De kleur loopt mee over.
Toon-Pagina 'Posten'; [System.Windows.Forms.Application]::DoEvents()
try {
    $voorAantal = $lvPost.Items.Count
    $voorKleur = $script:Thema.A1.ToArgb()
    $laatste = [string]$cmbKanaal.Items[$cmbKanaal.Items.Count - 1]
    if ($cmbKanaal.Items.Count -lt 2 -or $laatste -notlike '+ Kanaal toevoegen*') { $script:klikFouten.Add('Posten: de kanaalkeuze mist "+ Kanaal toevoegen..."') }
    $ks = New-Kanaal 'Kliktest kanaal' @{ Onderwerp = 'nieuws'; Bron = 'ai'; Doel = 'geld' }
    Wissel-Kanaal $ks
    # Halverwege de overgang vastleggen (kaartje in beeld), daarna wachten tot hij klaar is.
    for ($i = 0; $i -lt 8; $i++) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 40 }
    Bewaar-Scherm 'kliplab-kanaal-wissel'
    Wacht-Overgang
    $script:klikRegels.Add(('KANAAL     gewisseld naar "{0}": {1} clips in de lijst, keuze toont "{2}", soort "{3}"' -f $ks, $lvPost.Items.Count, $cmbKanaal.Text, $lnkSoort.Text))
    if ($KanaalSlug -ne $ks) { $script:klikFouten.Add('Posten: wisselen naar het extra kanaal lukte niet') }
    if ($lvPost.Items.Count -ne 0) { $script:klikFouten.Add('Posten: het extra kanaal toont clips van het hoofdkanaal') }
    if ($script:Overgang) { $script:klikFouten.Add('Posten: de kleurovergang stopt niet') }
    if ($script:Thema.A1.ToArgb() -ne (Kleur '#FFA24C').ToArgb()) { $script:klikFouten.Add('Posten: het nieuwskanaal heeft niet zijn eigen kleur (oranje)') }
    elseif ($knopClips.BackColor.ToArgb() -ne (Kleur '#FFA24C').ToArgb()) { $script:klikFouten.Add('Overzicht: de hoofdknop kreeg de kleur van het kanaal niet') }
    else { $script:klikRegels.Add('KLEUR      nieuwskanaal: oranje, ook de hoofdknop') }
    if ($global:KliplabTitelHr -eq 0) { $script:klikRegels.Add('TITELBALK  donker gezet (Windows gaf 0 terug)') }
    else { $script:klikFouten.Add(('Titelbalk: donker zetten lukte niet (Windows gaf {0} terug)' -f $global:KliplabTitelHr)) }
    if ($lnkSoort.Text -notlike 'Nieuws en uitleg*') { $script:klikFouten.Add('Posten: de soort van het kanaal staat er niet bij') }
    if ($lvPost.Columns[1].Text -ne 'Datum') { $script:klikFouten.Add('Posten: bij een kanaal zonder games hoort de kolom Datum') }
    Toon-Pagina 'Instellingen'; [System.Windows.Forms.Application]::DoEvents()
    if ($lKoppel.Text -notlike '*Kliktest kanaal*') { $script:klikFouten.Add('Instellingen: koppelingen tonen niet voor welk kanaal ze zijn') }
    Toon-Pagina 'Aan de slag'; [System.Windows.Forms.Application]::DoEvents()
    Bewaar-Scherm 'kliplab-aan-de-slag-met-nieuwskanaal'
    Toon-Pagina 'Posten'; [System.Windows.Forms.Application]::DoEvents()
    Bewaar-Scherm 'kliplab-posten-extra-kanaal'
    Wissel-Kanaal ''; Wacht-Overgang
    if ($KanaalSlug -or $lvPost.Items.Count -ne $voorAantal) { $script:klikFouten.Add(('Posten: terug naar het hoofdkanaal lukte niet ({0} in plaats van {1} clips)' -f $lvPost.Items.Count, $voorAantal)) }
    else { $script:klikRegels.Add(('KANAAL     terug naar het hoofdkanaal: {0} clips in de lijst' -f $lvPost.Items.Count)) }
    if ($script:Thema.A1.ToArgb() -ne $voorKleur) { $script:klikFouten.Add('Posten: terug naar het hoofdkanaal, maar de kleur kwam niet terug') }
    if ($lvPost.Columns[1].Text -ne 'Game') { $script:klikFouten.Add('Posten: bij het gamekanaal hoort de kolom Game') }
} catch { $script:klikFouten.Add('Posten: kanalen: ' + $_.Exception.Message) }
# Overzicht: de volgende clips in de wachtrij. Met een echte testclip (ffmpeg) wordt een voorbeeld gemaakt; onder de muis
# moet de tegel groeien en het voorbeeld afspelen (andere beeldjes), en daarna weer klein en stil worden.
Toon-Pagina 'Overzicht'; [System.Windows.Forms.Application]::DoEvents()
# De eigen onderdelen (C#) moeten gebouwd zijn; anders valt Kliplab stil terug op de gewone Windows-onderdelen.
foreach ($ty in 'Kliplab.Keuze', 'Kliplab.Knoppenrij') { if (-not ($ty -as [type])) { $script:klikFouten.Add('Onderdeel ' + $ty + ' is niet gebouwd (C#-fout)') } }
try {
    try { Ververs-Wachtrij -Nu; [System.Windows.Forms.Application]::DoEvents() } catch { $script:klikFouten.Add('Overzicht: wachtrij verversen: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
    $zicht = @($script:Wacht.Tegels | Where-Object { $_.Visible })
    $script:klikRegels.Add(('WACHTRIJ   {0} clips op Overzicht: {1}' -f $zicht.Count, ((@($zicht | ForEach-Object { [string]$_.Tag.Clip.Title + ' (' + $_.Tag.Melding + ')' })) -join ' | ')))
    if ($script:Queue.Count -and -not $zicht.Count) { $script:klikFouten.Add('Overzicht: de wachtrij heeft clips, maar er staan geen tegels') }
    if ($lblWachtAantal.Text -ne [string]$script:Queue.Count) { $script:klikFouten.Add(('Overzicht: tegel Wachtrij toont {0}, de wachtrij heeft {1} clips' -f $lblWachtAantal.Text, $script:Queue.Count)) }
    $ff = Zoek-Ffmpeg
    if (-not $ff) { $script:klikRegels.Add('WACHTRIJ   ffmpeg niet gevonden: voorbeeld afspelen niet getest') }
    elseif ($zicht.Count) {
        # Testclip: 8 seconden, staand, met bewegend beeld (elk beeldje anders).
        $mp4 = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-wachtrij-test.mp4'
        $p = Start-Process -FilePath $ff -ArgumentList ('-hide_banner -loglevel error -y -f lavfi -i testsrc2=size=360x640:rate=30 -t 8 -pix_fmt yuv420p "' + $mp4 + '"') -WindowStyle Hidden -PassThru -Wait
        $echt = @($zicht | ForEach-Object { $_.Tag.Clip })
        $nep = $echt[0].PSObject.Copy(); $nep.Mp4 = $mp4; $nep.Key = 'wachtrij-test'; $nep.Title = 'Testclip voor het voorbeeld'; $nep.Score = 88
        Vul-WachtTegels (@(@{ Clip = $nep; Label = '' }) + @($echt | Select-Object -Skip 1 | ForEach-Object { @{ Clip = $_; Label = '' } }))
        $t0 = $script:Wacht.Tegels[0]
        $sw = [Diagnostics.Stopwatch]::StartNew()
        # Eerst moet er snel een stilstaand beeld staan (voor het bewegende voorbeeld klaar is).
        while (-not $t0.Tag.Beeld -and $sw.Elapsed.TotalSeconds -lt 20) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 50 }
        if (-not $t0.Tag.Beeld) { $script:klikFouten.Add('Overzicht: na 20 seconden nog geen beeld in de eerste wachtrij-tegel (' + $t0.Tag.Melding + ')') }
        else { $script:klikRegels.Add(('WACHTRIJ   stilstaand beeld na {0:N1} s ({1}x{2})' -f $sw.Elapsed.TotalSeconds, $t0.Tag.Beeld.Width, $t0.Tag.Beeld.Height)) }
        # Dat eerste beeld is de scherpe jpg (2x zo breed als het voorbeeld). Is het al het voorbeeld zelf, dan is de jpg mislukt.
        if ($t0.Tag.Beeld -and $t0.Tag.Beeld.Width -ne ([int]$script:Wacht.Breed * 2)) { $script:klikFouten.Add('Overzicht: het stilstaande beeld is niet gemaakt (eerste beeld is ' + $t0.Tag.Beeld.Width + ' breed)') }
        while (($script:Wacht.Bezig -or $script:Wacht.Banen.Count) -and $sw.Elapsed.TotalSeconds -lt 60) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 100 }
        for ($i = 0; $i -lt 10 -and $script:wachtTimer.Enabled; $i++) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 100 }
        Bewaar-EchtScherm 'kliplab-overzicht-scherm'
        $st = $t0.Tag
        if (-not $st.Gif) { $script:klikFouten.Add(('Overzicht: geen voorbeeld gemaakt van de testclip ({0}, ffmpeg exitcode {1})' -f $st.Melding, $p.ExitCode)) }
        else {
            $gifPad = Wacht-GifPad $nep
            $script:klikRegels.Add(('WACHTRIJ   voorbeeld gemaakt in {0:N1} s: {1} beeldjes, {2}x{3}, {4:N0} kB' -f $sw.Elapsed.TotalSeconds, $st.Beeldjes, $st.Gif.Width, $st.Gif.Height, ((Get-Item -LiteralPath $gifPad).Length / 1KB)))
            if ($st.Beeldjes -lt 40) { $script:klikFouten.Add('Overzicht: het voorbeeld heeft te weinig beeldjes: ' + $st.Beeldjes) }
            $bw = $script:Bw; $aanVoor = $bw.Aan; $bw.Aan = $true; $bw.Stil = $false
            $klein = $t0.Size
            Bewaar-Scherm 'kliplab-wachtrij-rust'
            # Muis erop: 0,5 seconde later is hij groot, 1,5 seconde later speelt hij al een tijdje.
            $tt = 302.0; $bw.TestTijd = $tt; Bw-Tik
            Wacht-Muis $t0 $true
            $pix = @()
            foreach ($d in @(0.1, 0.2, 0.3, 0.5, 1.0, 1.5)) {
                $bw.TestTijd = $tt + $d; Bw-Tik; [System.Windows.Forms.Application]::DoEvents()
                if ($d -eq 0.5 -or $d -eq 1.5) { $pix += $st.Beeld.GetPixel([int]($st.Beeld.Width / 2), [int]($st.Beeld.Height / 3)).ToArgb() }
                if ($d -eq 1.5) { Bewaar-Scherm 'kliplab-wachtrij-muis' }
            }
            $groot = $t0.Size
            $beeldje = $st.Beeldje
            $script:klikRegels.Add(('WACHTRIJ   muis erop: tegel van {0}x{1} naar {2}x{3}, beeldje {4} na 1,5 s' -f $klein.Width, $klein.Height, $groot.Width, $groot.Height, $beeldje))
            if ($groot.Width -le $klein.Width) { $script:klikFouten.Add('Overzicht: de tegel wordt niet groter onder de muis') }
            if ($beeldje -lt 10) { $script:klikFouten.Add('Overzicht: het voorbeeld speelt niet af onder de muis (beeldje ' + $beeldje + ')') }
            if ($pix.Count -eq 2 -and $pix[0] -eq $pix[1]) { $script:klikRegels.Add('WACHTRIJ   let op: hetzelfde beeldpunt na 0,5 en 1,5 s') }
            # Muis eraf: weer klein en terug naar het eerste beeldje.
            Wacht-Muis $t0 $false
            foreach ($d in @(1.6, 1.7, 1.8, 2.0, 2.3)) { $bw.TestTijd = $tt + $d; Bw-Tik; [System.Windows.Forms.Application]::DoEvents() }
            if ($t0.Width -ne $klein.Width -or $st.Beeldje -ne 0) { $script:klikFouten.Add(('Overzicht: na de muis is de tegel {0} breed (was {1}), beeldje {2}' -f $t0.Width, $klein.Width, $st.Beeldje)) }
            else { $script:klikRegels.Add('WACHTRIJ   muis eraf: weer klein en stil') }
            $bw.Aan = $aanVoor; $bw.Stil = $true; $bw.TestTijd = 102.5; Bw-Tik
            Remove-Item -LiteralPath $gifPad -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath ([IO.Path]::ChangeExtension($gifPad, '.jpg')) -Force -ErrorAction SilentlyContinue
        }
        # Geen clips in de wachtrij (of de Clip-poster laadt niet): dan toch de nieuwste clips uit de clipsmap, met een label.
        if (Test-Path -LiteralPath $aiMap) {
            $los = Join-Path $aiMap 'kliplab-losse-testclip.mp4'
            Copy-Item -LiteralPath $mp4 -Destination $los -Force
            (Get-Item -LiteralPath $los).LastWriteTime = (Get-Date).AddYears(1)
            $pg = $script:posterGeladen; $script:posterGeladen = $false
            try {
                Ververs-Wachtrij -Nu; [System.Windows.Forms.Application]::DoEvents()
                $lt = @($script:Wacht.Tegels | Where-Object { $_.Visible -and [string]$_.Tag.Clip.Mp4 -eq $los })
                if (-not $lt.Count -or $lt[0].Tag.Label -ne 'Nieuw') { $script:klikFouten.Add('Overzicht: zonder wachtrij staat de nieuwste clip uit de clipsmap er niet') }
                elseif ($lWachtKop.Text -ne 'Je nieuwste clips') { $script:klikFouten.Add('Overzicht: kop boven de clips zonder wachtrij is "' + $lWachtKop.Text + '"') }
                else {
                    $sw = [Diagnostics.Stopwatch]::StartNew()
                    while (-not $lt[0].Tag.Beeld -and $sw.Elapsed.TotalSeconds -lt 20) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 50 }
                    Bewaar-Scherm 'kliplab-wachtrij-leeg'
                    $script:klikRegels.Add(('WACHTRIJ   zonder wachtrij: {0} nieuwste clips getoond, losse clip met label Nieuw en beeld: {1}' -f @($script:Wacht.Tegels | Where-Object { $_.Visible }).Count, [bool]$lt[0].Tag.Beeld))
                    if (-not $lt[0].Tag.Beeld) { $script:klikFouten.Add('Overzicht: losse clip zonder wachtrij krijgt geen beeld') }
                }
            } finally {
                $script:posterGeladen = $pg
                $sw = [Diagnostics.Stopwatch]::StartNew()
                while (($script:Wacht.Bezig -or $script:Wacht.Banen.Count) -and $sw.Elapsed.TotalSeconds -lt 30) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 100 }
                Remove-Item -LiteralPath $los -Force -ErrorAction SilentlyContinue
            }
        } else { $script:klikRegels.Add('WACHTRIJ   geen AI-clipsmap: test zonder wachtrij overgeslagen') }
        Remove-Item -LiteralPath $mp4 -Force -ErrorAction SilentlyContinue
        # Klikken op een tegel speelt de clip af (elke tegel, met en zonder label); rechtsklik opent Posten met die clip.
        # De klik gaat als echte muisberichten naar de tegel (WM_LBUTTONDOWN/UP via Windows), niet via de functie zelf.
        Ververs-Wachtrij -Nu; [System.Windows.Forms.Application]::DoEvents()
        $tegelsNu = @($script:Wacht.Tegels | Where-Object { $_.Visible -and $_.Tag.Clip })
        $t1 = @($tegelsNu | Where-Object { -not $_.Tag.Label }) | Select-Object -Skip 1 -First 1
        if (-not $t1) { $t1 = $tegelsNu | Select-Object -First 1 }
        if ($t1) {
            $midden = [IntPtr]((($t1.Height / 2) -shl 16) -bor ($t1.Width / 2))
            $script:Afgespeeld = ''
            Wacht-Muis $t1 $true; for ($i = 0; $i -lt 10; $i++) { Bw-Tik; [System.Windows.Forms.Application]::DoEvents() }   # tegel is gegroeid, zoals onder de muis
            [void][KliplabTest.Muis]::Klik($t1.Handle, $midden, $false); [System.Windows.Forms.Application]::DoEvents()
            if ($script:Afgespeeld -ne [string]$t1.Tag.Clip.Mp4) { $script:klikFouten.Add(('Overzicht: klikken op een clip speelt hem niet af (gekozen: "{0}", fout: {1})' -f $script:Afgespeeld, $script:AfspeelFout)) }
            else { $script:klikRegels.Add(('WACHTRIJ   klik op een clip (label "{0}"): speelt {1} af' -f $t1.Tag.Label, (Split-Path -Leaf $script:Afgespeeld))) }
            Wacht-Muis $t1 $false; [System.Windows.Forms.Application]::DoEvents()
            # Een clip met label (gepost, nieuw...) ook.
            $tl = @($tegelsNu | Where-Object { $_.Tag.Label }) | Select-Object -First 1
            if ($tl) {
                $script:Afgespeeld = ''
                [void][KliplabTest.Muis]::Klik($tl.Handle, [IntPtr]((($tl.Height / 2) -shl 16) -bor ($tl.Width / 2)), $false); [System.Windows.Forms.Application]::DoEvents()
                if ($script:Afgespeeld -ne [string]$tl.Tag.Clip.Mp4) { $script:klikFouten.Add('Overzicht: klikken op een clip met label "' + $tl.Tag.Label + '" speelt hem niet af') }
                else { $script:klikRegels.Add(('WACHTRIJ   klik op een clip met label "{0}": speelt hem af' -f $tl.Tag.Label)) }
            }
            # Bestaat de clip niet meer, dan zegt Kliplab dat (en gaat er niets stuk).
            $script:AfspeelFout = ''
            if ((Speel-Clip 'C:\bestaat-niet\weg.mp4') -or -not $script:AfspeelFout) { $script:klikFouten.Add('Overzicht: een verdwenen clip geeft geen duidelijke melding') }
            else { $script:klikRegels.Add('WACHTRIJ   verdwenen clip: melding "' + $script:AfspeelFout + '"') }
            # Rechtsklik: Posten met die clip gekozen (alleen voor een clip uit de wachtrij).
            if (-not $t1.Tag.Label) {
                [void][KliplabTest.Muis]::Klik($t1.Handle, $midden, $true); [System.Windows.Forms.Application]::DoEvents()
                $gekozen = $(if ($lvPost.SelectedIndices.Count) { [string]@($script:Shown)[$lvPost.SelectedIndices[0]].Key } else { '' })
                if (-not $paginas['Posten'].Visible -or $gekozen -ne [string]$t1.Tag.Clip.Key) { $script:klikFouten.Add('Overzicht: rechtsklikken op een clip in de wachtrij opent Posten niet met die clip') }
                else { $script:klikRegels.Add('WACHTRIJ   rechtsklik op een clip: Posten opent met die clip gekozen') }
            }
        } else { $script:klikFouten.Add('Overzicht: geen clip op Overzicht om op te klikken') }
    }
} catch { $script:klikFouten.Add('Overzicht: wachtrij: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
# De tegel Opslag op Overzicht is zelf een knop (opent Opslag).
try {
    Toon-Pagina 'Overzicht'; [System.Windows.Forms.Application]::DoEvents()
    $kOpslag.GetType().GetMethod('OnClick', [Reflection.BindingFlags]'NonPublic,Instance').Invoke($kOpslag, @([EventArgs]::Empty)); [System.Windows.Forms.Application]::DoEvents()
    if ($paginas['Opslag'].Visible) { $script:klikRegels.Add('KLIK ok    Overzicht > tegel Opslag vrij: opent pagina Opslag') } else { $script:klikFouten.Add('Overzicht: de tegel Opslag opent Opslag niet') }
} catch { $script:klikFouten.Add('Overzicht: tegel Opslag: ' + $_.Exception.Message) }
# Posten > Pro-bewerking: de knop vraagt eerst (die vraag sluit de test met Nee). Hier wat er bij Ja gebeurt: een
# briefje met "pro" voor de gekozen clip in Hulp\opnieuw, en de regel onder de knoppen meldt dat. Daarna weer weg.
# (In een eigen blok waarin de clip-hulp niet echt start: die zou het briefje anders meteen gaan verwerken.)
& { function Start-ClipHulp { }
try {
    Toon-Pagina 'Posten'; Refresh-List; [System.Windows.Forms.Application]::DoEvents()
    # Minder knoppen (1.24): Pro-bewerking staat in het menu Aanpassen, dat altijd bij de gekozen clip staat.
    if (-not $knopAanpassen.Visible -or $knopAanpassen.Parent -ne $rijClip -or -not $menuAanpassen.Items.Contains($miPro)) { $script:klikFouten.Add('Clips: Aanpassen > Pro-bewerking staat niet bij de gekozen clip') }
    if ($lvPost.Items.Count) {
        $lvPost.SelectedIndices.Clear(); $lvPost.Items[0].Selected = $true; [System.Windows.Forms.Application]::DoEvents()
        $pc = Get-Selected
        $pBase = Get-OriginalName $pc.Key
        $pBriefje = Join-Path $opnieuwMap ($pBase + '.txt')
        $hadBriefje = Test-Path -LiteralPath $pBriefje
        $pn = Zet-Opnieuw @($pc) $true
        $pInhoud = ''; try { $pInhoud = [IO.File]::ReadAllText($pBriefje) } catch { }
        $pStand = Pro-Stand $pc
        if (-not $hadBriefje) { Remove-Item -LiteralPath $pBriefje -Force -ErrorAction SilentlyContinue }
        if ($pn -ne 1 -or $pInhoud -notmatch '(?m)^pro\s*$' -or $pStand -ne 'Pro-bewerking: wordt nu gemaakt') { $script:klikFouten.Add(('Posten: Pro-bewerking zet geen goed briefje ({0} briefje(s), inhoud "{1}", melding "{2}")' -f $pn, ($pInhoud -replace '\s+', ' ').Trim(), $pStand)) }
        else { $script:klikRegels.Add(('KLIK ok    Posten > Pro-bewerking (Ja): briefje met "pro" voor {0}, melding "{1}"' -f $pBase, $pStand)) }
    } else { $script:klikRegels.Add('NIET       Posten > Pro-bewerking (Ja): geen clips in de lijst') }
} catch { $script:klikFouten.Add('Posten: Pro-bewerking: ' + $_.Exception.Message) }
}
# Clips keuren op de pc (1.23.1): met Clips keuren aan staan bij Posten onder de gekozen clip Goedkeuren, Afkeuren en
# Aanpassen (Hook wisselen, Effecten minder, Opnieuw maken, Toch weer keuren), en bovenaan de lijst "Te keuren".
# Elke knop en elk menu-item wordt aangeklikt. (Ook hier start de clip-hulp niet echt.)
& { function Start-ClipHulp { }
$keurVoor = $null; $keurBriefjes = New-Object System.Collections.Generic.List[string]
try {
    $keurVoor = Telefoon-Lees $script:TelefoonMap
    $tk = Telefoon-Lees $script:TelefoonMap; $tk.Aan = $true; $tk.VoorPosten = $true; $tk.Map = $SocialsDir; $tk.Clips = [pscustomobject]@{}; Telefoon-Bewaar $script:TelefoonMap $tk
    Toon-Pagina 'Posten'; $cmbBeeld.SelectedIndex = 0; Refresh-List; [System.Windows.Forms.Application]::DoEvents()
    # (Clips uit "Vandaag posten" heb je zelf gekozen: die worden niet gekeurd.)
    $inWachtrij = @($script:Shown | Where-Object { $_.Bron -eq 'Socials' }).Count
    # Wacht alles op goedkeuring, dan zegt Overzicht dat er niets gepost wordt, met twee knoppen. (Nep: wachtrij leeg.)
    & { function Get-Queue($all) { return @() }
        Toon-Pagina 'Overzicht'; Ververs-Wachtrij -Nu; [System.Windows.Forms.Application]::DoEvents(); Bewaar-Scherm 'kliplab-wacht-op-keuring'
        if (-not $lKeurWacht.Visible -or -not $rijKeurWacht.Visible -or $lblHeld.Text -ne 'Er wordt niets gepost.') { $script:klikFouten.Add('Overzicht zegt niet dat alles op goedkeuring wacht: ' + $lblHeld.Text) }
        else { $script:klikRegels.Add('KEUREN     Overzicht: ' + $lKeurWacht.Text) }
    }
    # Houdt je privélijst alles tegen, dan staat dat er ook meteen, zonder de keurknoppen. (Nep: wachtrij leeg.)
    & { function Get-Queue($all) { return @() }
        function Get-KeurWacht($all) { return 0 }
        function Get-Stilstand($all, $q, $nu) { return $null }
        function Get-NakijkTekst($all) { return ' 3 clip(s) moet je eerst zelf nakijken (Clips > Te keuren).' }
        Ververs-Wachtrij -Nu; [System.Windows.Forms.Application]::DoEvents(); Bewaar-Scherm 'kliplab-wacht-op-nakijken'
        if (-not $lKeurWacht.Visible -or $rijKeurWacht.Visible -or $lblHeld.Text -ne 'Er wordt niets gepost.' -or $lKeurWacht.Text -notmatch 'eerst zelf nakijken') { $script:klikFouten.Add('Overzicht zegt niet dat alles op nakijken wacht: ' + $lblHeld.Text + ' / ' + $lKeurWacht.Text) }
        else { $script:klikRegels.Add('NAKIJKEN   Overzicht: ' + $lKeurWacht.Text) }
    }
    # Staat het posten om een andere reden al een dag stil, dan staat dat er ook, zonder de keurknoppen. (Nep: posten op pauze.)
    & { function Get-KeurWacht($all) { return 0 }
        function Get-Stilstand($all, $q, $nu) { return [pscustomobject]@{ Uren = 30; Soort = 'pauze'; Tekst = 'Er is sinds 24 december 2026 om 10:50 niets gepost. Posten staat op pauze: test' } }
        Ververs-Wachtrij -Nu; [System.Windows.Forms.Application]::DoEvents(); Bewaar-Scherm 'kliplab-posten-staat-stil'
        if (-not $lKeurWacht.Visible -or $rijKeurWacht.Visible -or $lblHeld.Text -ne 'Er wordt niets gepost.' -or $lKeurWacht.Text -notmatch 'op pauze') { $script:klikFouten.Add('Overzicht zegt niet dat het posten stilstaat: ' + $lblHeld.Text + ' / ' + $lKeurWacht.Text) }
        else { $script:klikRegels.Add('STILSTAND  Overzicht: ' + $lKeurWacht.Text) }
    }
    Ververs-Wachtrij -Nu; [System.Windows.Forms.Application]::DoEvents()
    if ($lKeurWacht.Text -match 'op pauze: test' -and $lKeurWacht.Visible) { $script:klikFouten.Add('Overzicht: de stilstandmelding blijft staan nadat het posten weer loopt') }
    # Net op pauze gezet (nog geen dag stil): Overzicht zegt het meteen, en het menu heeft Verder posten.
    $echtePauze = ${function:Get-PauzeTekst}; $echtStil = ${function:Get-Stilstand}
    try {
        function script:Get-Stilstand($all, $q, $nu) { return $null }
        function script:Get-PauzeTekst { return 'Posten staat op pauze: proef' }
        Ververs-Wachtrij -Nu; [System.Windows.Forms.Application]::DoEvents(); Bewaar-Scherm 'kliplab-op-pauze'
        if (-not $lKeurWacht.Visible -or $lblHeld.Text -ne 'Er wordt niets gepost.' -or $lKeurWacht.Text -notmatch 'op pauze: proef') { $script:klikFouten.Add('Overzicht zegt niet meteen dat posten op pauze staat: ' + $lblHeld.Text + ' / ' + $lKeurWacht.Text) }
        Toon-Pagina 'Posten'; Toon-AutoMenu; [System.Windows.Forms.Application]::DoEvents(); $vp1 = $miAutoVerder.Available; $menuAuto.Close()
        function script:Get-PauzeTekst { return '' }
        Toon-AutoMenu; [System.Windows.Forms.Application]::DoEvents(); $vp2 = $miAutoVerder.Available; $menuAuto.Close()
        if (-not $vp1 -or $vp2) { $script:klikFouten.Add(('Verder posten hoort alleen in het menu te staan bij een pauze (pauze: {0}, anders: {1})' -f $vp1, $vp2)) }
        else { $script:klikRegels.Add('PAUZE      Overzicht meldt het meteen, menu heeft Verder posten') }
        # Een verborgen menu-item reageert niet op PerformClick: even zichtbaar maken.
        $miAutoVerder.Visible = $true; $miAutoVerder.PerformClick(); $miAutoVerder.Visible = $false; [System.Windows.Forms.Application]::DoEvents()
        if ($lPStatus.Text -notmatch 'niet meer op pauze|gaat weer verder|koppel eerst') { $script:klikFouten.Add('Verder posten geeft geen melding: ' + $lPStatus.Text) }
    } finally { Set-Item function:script:Get-PauzeTekst $echtePauze; Set-Item function:script:Get-Stilstand $echtStil; Toon-Pagina 'Overzicht'; Ververs-Wachtrij -Nu }
    Toon-Pagina 'Posten'
    $cmbBeeld.SelectedIndex = 4; [System.Windows.Forms.Application]::DoEvents()
    $nKeur = $lvPost.Items.Count
    $script:klikRegels.Add(('KEUREN     Clips keuren aan: {0} clips uit de clipsmap in de wachtrij, {1} bij Te keuren ({2})' -f $inWachtrij, $nKeur, $lTellers.Text))
    if ($inWachtrij -ne 0) { $script:klikFouten.Add('Posten: met "pas posten na goedkeuring" staan er toch ' + $inWachtrij + ' ongekeurde clips uit de clipsmap in de wachtrij') }
    if ($nKeur -lt 3) { throw ('te weinig clips bij Te keuren om alles te testen: ' + $nKeur) }
    if ($lTellers.Text -notmatch '\d+ te keuren') { $script:klikFouten.Add('Posten: de tellers noemen niet hoeveel clips er te keuren zijn') }
    $kies = { param($i) $lvPost.SelectedIndices.Clear(); $lvPost.Items[$i].Selected = $true; [System.Windows.Forms.Application]::DoEvents(); return (Get-Selected) }
    # Goedkeuren
    $c0 = & $kies 0
    if (-not ($knopGoed.Visible -and $knopAf.Visible -and $knopAanpassen.Visible) -or $knopGoed.Parent -ne $rijClip) { throw 'Goedkeuren, Afkeuren of Aanpassen staat niet bij de gekozen clip' }
    if ($lPStatus.Text -notmatch 'Keuring: wacht op je keuze') { $script:klikFouten.Add('Posten: de keurstand staat niet onder de knoppen: ' + $lPStatus.Text) }
    # Eerst testen op Instagram (1.28): het menu en de labels in de lijst.
    $echtIg = ${function:Test-InstaAuto}
    try {
        function script:Test-InstaAuto { return $true }
        $oudTest = [bool]$script:Cfg.EerstTesten; $script:Cfg.EerstTesten = $true
        Toon-AutoMenu; [System.Windows.Forms.Application]::DoEvents(); $mt1 = $miAutoTest.Text; $me1 = $miAutoTest.Enabled; $menuAuto.Close()
        $miAutoTest.PerformClick(); [System.Windows.Forms.Application]::DoEvents()
        Toon-AutoMenu; [System.Windows.Forms.Application]::DoEvents(); $mt2 = $miAutoTest.Text; $menuAuto.Close()
        if ($mt1 -notmatch ': aan$' -or -not $me1 -or $mt2 -notmatch ': uit$') { $script:klikFouten.Add(('Automatisch posten > Eerst testen op Instagram schakelt niet ("{0}", daarna "{1}")' -f $mt1, $mt2)) }
        else { $script:klikRegels.Add('KLIK ok    Automatisch posten > Eerst testen op Instagram: aan en uit') }
    } finally { Set-Item function:script:Test-InstaAuto $echtIg; Set-EerstTesten $oudTest; Refresh-List; [System.Windows.Forms.Application]::DoEvents() }
    $c0 = & $kies 0
    # Het opmerkingveld (1.27): leeg bij elke clip, blijft staan als de lijst ververst, en gaat mee met de knop.
    if (-not $tbOpm.Visible -or -not $lOpm.Visible -or $tbOpm.Text -ne '' -or $tbOpm.Width -lt 200 -or $tbOpm.Right -gt $kClip.ClientSize.Width) { $script:klikFouten.Add(('Posten: het vak "Wat kan beter?" staat niet goed bij de gekozen clip (zichtbaar {0}, breedte {1})' -f $tbOpm.Visible, $tbOpm.Width)) }
    if ($pClip.Height -lt 64) { $script:klikFouten.Add('Posten: het opmerkingveld duwt de titel uit beeld (nog ' + $pClip.Height + ' hoog)') } else { $script:klikRegels.Add('KEUREN     titelvak naast het opmerkingveld: ' + $pClip.Height + ' hoog') }
    if ($lOpm.PreferredWidth -gt $lOpm.Width -and $lOpm.Height -lt 2 * $lOpm.Font.Height) { $script:klikFouten.Add('Posten: de tekst boven het opmerkingveld is afgekapt') }
    $tbOpm.Text = 'te lang'; Toon-Keuren $c0
    if ($tbOpm.Text -ne 'te lang') { $script:klikFouten.Add('Posten: je opmerking verdwijnt als de lijst ververst') }
    [void](& $kies 1)
    if ($tbOpm.Text -ne '') { $script:klikFouten.Add('Posten: de opmerking van de vorige clip staat bij een andere clip') }
    $c0 = & $kies 0
    $tbOpm.Text = 'te lang, ondertitels groter'; [System.Windows.Forms.Application]::DoEvents()
    Bewaar-Scherm 'kliplab-posten-keuren'
    $knopGoed.PerformClick(); [System.Windows.Forms.Application]::DoEvents()
    $st0 = $lPStatus.Text
    $k0 = @((Telefoon-Lees $script:TelefoonMap).Keuzes)[-1]
    if ($k0.Opmerking -ne 'te lang, ondertitels groter' -or (@($k0.Wensen) -join ',') -ne 'lengte:-1,tekst:1' -or $st0 -notmatch 'Begrepen: kortere clips, grotere ondertitels' -or $tbOpm.Text -ne '') { $script:klikFouten.Add(('Posten: de opmerking bij Goedkeuren werkt niet (bewaard "{0}", melding "{1}")' -f $k0.Opmerking, $st0)) }
    else { $script:klikRegels.Add('KLIK ok    Posten > opmerking + Goedkeuren: bewaard en begrepen ("' + ($st0 -replace '\s+', ' ') + '")') }
    Bewaar-Scherm 'kliplab-posten-opmerking'
    if (-not (Telefoon-IsGoed (Telefoon-Lees $script:TelefoonMap) (Keur-Naam $c0)) -or $lvPost.Items.Count -ne ($nKeur - 1) -or $st0 -notmatch '^Goedgekeurd') { $script:klikFouten.Add(('Posten: Goedkeuren werkt niet ({0} over bij Te keuren, melding "{1}")' -f $lvPost.Items.Count, $st0)) }
    else {
        $cmbBeeld.SelectedIndex = 0; [System.Windows.Forms.Application]::DoEvents()
        if (-not @($script:Shown | Where-Object { [string]$_.Mp4 -eq [string]$c0.Mp4 }).Count) { $script:klikFouten.Add('Posten: een goedgekeurde clip komt niet in de wachtrij') }
        else { $script:klikRegels.Add('KLIK ok    Posten > Goedkeuren: clip staat nu in de wachtrij ("' + $st0 + '")') }
        $cmbBeeld.SelectedIndex = 4; [System.Windows.Forms.Application]::DoEvents()
    }
    # Afkeuren
    $c1 = & $kies 0
    $tbOpm.Text = 'blauwe banaan'
    $knopAf.PerformClick(); [System.Windows.Forms.Application]::DoEvents()
    $st1 = $lPStatus.Text
    if ($st1 -notmatch 'Dit begreep Kliplab niet') { $script:klikFouten.Add('Posten: een opmerking die Kliplab niet begrijpt geeft geen eerlijke uitleg: ' + $st1) }
    $a1 = @(@(Get-AllClips) | Where-Object { [string]$_.Mp4 -eq [string]$c1.Mp4 })[0]
    if ([string](Telefoon-Lees $script:TelefoonMap).Clips.(Keur-Naam $c1).Status -ne 'afgekeurd' -or [string]$a1.Probleem -notmatch 'afgekeurd' -or $st1 -notmatch '^Afgekeurd') { $script:klikFouten.Add('Posten: Afkeuren werkt niet (melding "' + $st1 + '")') }
    else { $script:klikRegels.Add('KLIK ok    Posten > Afkeuren: gaat niet vanzelf online ("' + $st1 + '")') }
    # Toch weer keuren (bij Overgeslagen staat de afgekeurde clip)
    $cmbBeeld.SelectedIndex = 2; [System.Windows.Forms.Application]::DoEvents()
    $ia = -1; for ($i = 0; $i -lt @($script:Shown).Count; $i++) { if ([string]@($script:Shown)[$i].Mp4 -eq [string]$c1.Mp4) { $ia = $i } }
    if ($ia -lt 0) { $script:klikFouten.Add('Posten: de afgekeurde clip staat niet bij Overgeslagen') }
    else {
        [void](& $kies $ia)
        if (-not $miTerug.Enabled -or $knopAf.Enabled) { $script:klikFouten.Add('Posten: bij een afgekeurde clip hoort Toch weer keuren aan en Afkeuren grijs') }
        $miTerug.PerformClick(); [System.Windows.Forms.Application]::DoEvents()
        if ([string](Telefoon-Lees $script:TelefoonMap).Clips.(Keur-Naam $c1).Status -ne 'keuren') { $script:klikFouten.Add('Posten: Aanpassen > Toch weer keuren werkt niet') }
        else { $script:klikRegels.Add('KLIK ok    Posten > Aanpassen > Toch weer keuren: staat weer bij Te keuren ("' + $lPStatus.Text + '")') }
    }
    # Hook wisselen, Effecten minder, Opnieuw maken: elk een briefje voor maak-staand (of een melding als het origineel weg is)
    $cmbBeeld.SelectedIndex = 4; [System.Windows.Forms.Application]::DoEvents()
    $nr = 0
    foreach ($m in @(@($miHook, 'hook'), @($miRustig, 'rustig'), @($miOpnieuwK, 'opnieuw'))) {
        if ($lvPost.Items.Count -le $nr) { $script:klikRegels.Add('NIET       Posten > Aanpassen > ' + $m[0].Text + ': geen clip meer over'); continue }
        $cm = & $kies $nr
        $br = Join-Path $opnieuwMap ((Keur-Naam $cm) + '.txt')
        $had = Test-Path -LiteralPath $br
        $gezien = $script:klikGezien.Count
        $m[0].PerformClick(); [System.Windows.Forms.Application]::DoEvents()
        for ($w = 0; $w -lt 10 -and $script:klikGezien.Count -eq $gezien -and -not (Test-Path -LiteralPath $br); $w++) { Start-Sleep -Milliseconds 100; [System.Windows.Forms.Application]::DoEvents() }
        $inh = ''; try { $inh = [IO.File]::ReadAllText($br) } catch { }
        if (-not $had -and (Test-Path -LiteralPath $br)) { $keurBriefjes.Add($br) }
        $stm = [string](Telefoon-Lees $script:TelefoonMap).Clips.(Keur-Naam $cm).Status
        if ($inh -match ('keuze=' + $m[1]) -and $stm -eq 'bezig') { $script:klikRegels.Add(('KLIK ok    Posten > Aanpassen > {0}: briefje "{1}", clip in de maak' -f $m[0].Text, ($inh -replace '\s+', ' ').Trim())) }
        elseif ($script:klikGezien.Count -gt $gezien -and $script:klikGezien[$script:klikGezien.Count - 1] -match 'origineel') { $script:klikRegels.Add(('KLIK ok    Posten > Aanpassen > {0}: origineel staat niet in de testmap, melding "{1}"' -f $m[0].Text, $script:klikGezien[$script:klikGezien.Count - 1])); $nr++ }
        else { $script:klikFouten.Add(('Posten: Aanpassen > {0} werkt niet (briefje "{1}", status {2})' -f $m[0].Text, $inh, $stm)) }
    }
    # Rechtsklik op een tegel "Te keuren" opent Posten met die clip (bij Te keuren)
    $cmbBeeld.SelectedIndex = 0; [System.Windows.Forms.Application]::DoEvents()
    Ververs-Wachtrij -Nu; [System.Windows.Forms.Application]::DoEvents()
    $tw = @($script:Wacht.Tegels | Where-Object { $_.Visible -and $_.Tag.Clip -and $_.Tag.Label -eq 'Te keuren' }) | Select-Object -First 1
    # (Staan er clips in de wachtrij, dan toont Overzicht die; dan een tegel met een clip die wacht op keuring.)
    if (-not $tw) { $ck = @(@(Get-AllClips) | Where-Object { Is-TeKeuren $_ }) | Select-Object -First 1; if ($ck) { $tw = [pscustomobject]@{ Tag = @{ Clip = $ck } } } }
    if ($tw) {
        Post-WachtClip $tw; [System.Windows.Forms.Application]::DoEvents()
        $gk = $(if ($lvPost.SelectedIndices.Count) { [string]@($script:Shown)[$lvPost.SelectedIndices[0]].Mp4 } else { '' })
        if ($cmbBeeld.SelectedIndex -ne 4 -or $gk -ne [string]$tw.Tag.Clip.Mp4) { $script:klikFouten.Add('Overzicht: rechtsklik op een clip die wacht op keuring opent Posten niet met die clip') }
        else { $script:klikRegels.Add('KLIK ok    Overzicht > rechtsklik op "Te keuren": Posten > Te keuren met die clip gekozen') }
    } else { $script:klikRegels.Add('NIET       Overzicht > rechtsklik op "Te keuren": geen tegel met dat label') }
    # Standaard (1.23.2) gaat posten door: ongekeurde clips staan in de wachtrij en ook bij Te keuren.
    $tk = Telefoon-Lees $script:TelefoonMap; $tk.VoorPosten = $false; Telefoon-Bewaar $script:TelefoonMap $tk
    $cmbBeeld.SelectedIndex = 0; Refresh-List; [System.Windows.Forms.Application]::DoEvents()
    $wq = @($script:Shown | Where-Object { $_.Bron -eq 'Socials' }).Count
    $cmbBeeld.SelectedIndex = 4; [System.Windows.Forms.Application]::DoEvents()
    $wk = $lvPost.Items.Count
    if ($wq -lt 1 -or $wk -lt 1) { $script:klikFouten.Add(('Posten: zonder "pas posten na goedkeuring" horen ongekeurde clips in de wachtrij en bij Te keuren ({0} in de wachtrij, {1} te keuren)' -f $wq, $wk)) }
    else {
        [void](& $kies 0)
        if (-not $knopGoed.Visible) { $script:klikFouten.Add('Posten: zonder "pas posten na goedkeuring" is Goedkeuren weg') }
        else { $script:klikRegels.Add(('KEUREN     posten gaat door: {0} clips uit de clipsmap in de wachtrij, {1} nog te keuren, knoppen staan er' -f $wq, $wk)) }
    }
} catch { $script:klikFouten.Add('Posten: clips keuren op de pc: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
finally {
    foreach ($b in $keurBriefjes) { Remove-Item -LiteralPath $b -Force -ErrorAction SilentlyContinue }
    try { if ($keurVoor) { $keurVoor.Aan = $false; Telefoon-Bewaar $script:TelefoonMap $keurVoor } } catch { }
    try { $cmbBeeld.SelectedIndex = 0; Refresh-List } catch { }
    if ($knopGoed.Visible) { $script:klikFouten.Add('Posten: Goedkeuren blijft staan als Clips keuren uit staat') }
    if ($tbOpm.Visible -or $lOpm.Visible) { $script:klikFouten.Add('Posten: het opmerkingveld blijft staan als Clips keuren uit staat') }
}
}
# Privélijst (1.26): Instellingen > Privélijst aanpassen, een neutraal woord uit een cliptitel erin zetten en bewaren.
# Die clip gaat dan uit de wachtrij naar Te keuren (ook met keuren op de telefoon uit) en na Goedkeuren terug.
& { function Start-ClipHulp { }
$priveTel = $null
$script:klikSluiter.Stop()
try {
    $priveTel = Telefoon-Lees $script:TelefoonMap
    if ([int](Prive-Lees $script:TelefoonMap).Aantal) { throw 'de privélijst hoort leeg te beginnen' }
    Toon-Pagina 'Posten'; $cmbBeeld.SelectedIndex = 0; Refresh-List; [System.Windows.Forms.Application]::DoEvents()
    $pc = $null; $pw = ''
    foreach ($c in @($script:Shown | Where-Object { $_.Bron -eq 'Socials' -and $_.Mp4 })) {
        $pw = [string](@([regex]::Matches([string]$c.Title, '\p{L}{6,}') | ForEach-Object { $_.Value } | Sort-Object Length -Descending) | Select-Object -First 1)
        if ($pw) { $pc = $c; break }
    }
    if (-not $pc) { throw 'geen clip in de wachtrij met een bruikbaar woord in de titel' }
    foreach ($c in @(Get-AllClips)) { if ($c.Mp4) { Prive-BewaarGesproken $script:TelefoonMap $c.Mp4 'gewoon wat gepraat' } }
    # Venster openen, iets typen en op een knop klikken (een timer, want het venster wacht op de gebruiker)
    $doeLijst = { param([string]$tekst, [string]$knop, [string]$foto)
        $script:prFout = ''; $script:prGedaan = $false; $script:prTekst = $tekst; $script:prKnop = $knop; $script:prFoto = $foto
        $tm = New-Object System.Windows.Forms.Timer; $tm.Interval = 300
        $tm.Add_Tick({
            $f = @([System.Windows.Forms.Application]::OpenForms | Where-Object { $_.Text -like 'Privélijst*' -and $_.Visible }) | Select-Object -First 1
            if (-not $f) { return }
            $this.Stop()
            try {
                $tb = @($f.Controls | ForEach-Object { $_.Controls } | Where-Object { $_ -is [System.Windows.Forms.TextBox] })[0]
                if (-not $tb) { throw 'tekstvak ontbreekt' }
                $tb.Text = $script:prTekst; [System.Windows.Forms.Application]::DoEvents()
                if ($script:prFoto) { Save-Shot $f (Join-Path $schermMap $script:prFoto) }
                $k = Zoek-Ctl $f $script:prKnop
                if (-not $k) { throw ('knop ontbreekt: ' + $script:prKnop) }
                $k.PerformClick()
            } catch { $script:prFout = $_.Exception.Message }
            $script:prGedaan = $true
            if ($f.Visible) { $f.Close() }
        })
        Toon-Pagina 'Instellingen'; [System.Windows.Forms.Application]::DoEvents()
        $b = Zoek-Ctl $paginas['Instellingen'] 'Privélijst aanpassen'
        if (-not $b) { throw 'de knop Privélijst aanpassen staat niet bij Instellingen' }
        $tm.Start()
        try { $b.PerformClick() } finally { $tm.Stop(); $tm.Dispose() }
        [System.Windows.Forms.Application]::DoEvents()
        if (-not $script:prGedaan) { throw 'het venster Privélijst ging niet open' }
        if ($script:prFout) { throw $script:prFout }
    }
    if ($lPrive.Text -notlike '*staat uit*') { $script:klikFouten.Add('Instellingen: Privélijst hoort eerst uit te staan: ' + $lPrive.Text) }
    & $doeLijst 'Vakantie: camping' 'Annuleren' ''
    if ([int](Prive-Lees $script:TelefoonMap).Aantal) { $script:klikFouten.Add('Privélijst: Annuleren bewaart toch') } else { $script:klikRegels.Add('KLIK ok    Privélijst > Annuleren: niets bewaard') }
    & $doeLijst ("Vakantie: camping, caravan*`r`nTestwoord: " + $pw) 'Bewaren' 'kliplab-privelijst.png'
    if ($lPrive.Text -notlike '*aan, 3 woorden*' -or $lPrive.Text -match [regex]::Escape($pw)) { $script:klikFouten.Add('Instellingen: Privélijst toont niet "aan, 3 woorden", of toont een woord: ' + $lPrive.Text) }
    else { $script:klikRegels.Add('KLIK ok    Privélijst > Bewaren: Instellingen toont het aantal, niet de woorden') }
    $spP = @(Scroll-Panelen $paginas['Instellingen']) | Select-Object -First 1
    if ($spP) { $spP.ScrollControlIntoView($lPrive); [System.Windows.Forms.Application]::DoEvents() }
    Bewaar-Scherm 'kliplab-instellingen-privelijst'
    Toon-Pagina 'Posten'; $cmbBeeld.SelectedIndex = 0; Refresh-List; [System.Windows.Forms.Application]::DoEvents()
    if (@($script:Shown | Where-Object { [string]$_.Mp4 -eq [string]$pc.Mp4 }).Count) { $script:klikFouten.Add('Privélijst: een clip met een woord van de lijst in de titel staat nog in de wachtrij') }
    $cmbBeeld.SelectedIndex = 4; [System.Windows.Forms.Application]::DoEvents()
    $ip = -1; for ($i = 0; $i -lt @($script:Shown).Count; $i++) { if ([string]@($script:Shown)[$i].Mp4 -eq [string]$pc.Mp4) { $ip = $i } }
    if ($ip -lt 0) { throw 'de clip met een woord van de lijst staat niet bij Te keuren' }
    $lvPost.SelectedIndices.Clear(); $lvPost.Items[$ip].Selected = $true; [System.Windows.Forms.Application]::DoEvents()
    Bewaar-Scherm 'kliplab-te-keuren-privelijst'
    if (-not $knopGoed.Visible) { throw 'Goedkeuren staat niet bij de clip' }
    $rd = [string](Get-Selected).Nakijken
    if ($rd -notlike '*in de titel (Testwoord*') { $script:klikFouten.Add('Privélijst: de reden noemt niet waar het zit: ' + $rd) } else { $script:klikRegels.Add('PRIVE      Te keuren toont: ' + $rd) }
    $knopGoed.PerformClick(); [System.Windows.Forms.Application]::DoEvents()
    $cmbBeeld.SelectedIndex = 0; Refresh-List; [System.Windows.Forms.Application]::DoEvents()
    if (-not @($script:Shown | Where-Object { [string]$_.Mp4 -eq [string]$pc.Mp4 }).Count) { $script:klikFouten.Add('Privélijst: na Goedkeuren komt de clip niet terug in de wachtrij') }
    else { $script:klikRegels.Add('KLIK ok    Privélijst > Goedkeuren: clip staat weer in de wachtrij') }
    & $doeLijst '' 'Bewaren' ''
    if ($lPrive.Text -notlike '*staat uit*') { $script:klikFouten.Add('Privélijst: leegmaken zet de controle niet uit') }
} catch { $script:klikFouten.Add('Privélijst: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
finally {
    try { [void](Prive-Bewaar $script:TelefoonMap '') } catch { }
    Remove-Item -LiteralPath (Join-Path $script:TelefoonMap 'gesproken') -Recurse -Force -ErrorAction SilentlyContinue
    try { if ($priveTel) { Telefoon-Bewaar $script:TelefoonMap $priveTel } } catch { }
    try { $cmbBeeld.SelectedIndex = 0; Refresh-List; Ververs-Prive } catch { }
    $script:klikSluiter.Start()
}
}
# Viraal (1.24): geen eigen lijst met clips meer (de score staat als kolom bij Clips). Wel: wat werkt, het recept
# en de populaire Shorts, met precies 1 knop (Cijfers nu ophalen).
try {
    Toon-Pagina 'Viraal'; [System.Windows.Forms.Application]::DoEvents()
    if (-not $lRecept.Text -or $lRecept.Text -notmatch 'van de 7 viraal-functies staan aan') { $script:klikFouten.Add('Viraal: de regel bovenaan het clip-recept ontbreekt ("' + $lRecept.Text + '")') }
    if (-not $lViraalLeer.Text -or -not $lViraalTrend.Text) { $script:klikFouten.Add('Viraal: Wat werkt of Populaire Shorts is leeg') }
    else { $script:klikRegels.Add('VIRAAL     recept: ' + $lRecept.Text + ' | geleerd: ' + (($lViraalLeer.Text -replace '\s+', ' ').Trim()) + ' | ' + (($lViraalTijd.Text -replace '\s+', ' ').Trim())) }
    $vk = @(Alle-Knoppen $paginas['Viraal'])
    if ($vk.Count -ne 1) { $script:klikFouten.Add(('Viraal: er hoort 1 knop te staan, het zijn er {0}: {1}' -f $vk.Count, ((@($vk | ForEach-Object { $_.Text })) -join ', '))) }
    # De score staat bij Clips: de kolom Score bestaat en dubbelklik speelt de gekozen clip af.
    Toon-Pagina 'Posten'; $cmbBeeld.SelectedIndex = 3; Refresh-List; [System.Windows.Forms.Application]::DoEvents()
    if ($lvPost.Columns[3].Text -ne 'Score') { $script:klikFouten.Add('Clips: de kolom Score ontbreekt') }
    if ($lvPost.Items.Count) {
        $lvPost.SelectedIndices.Clear(); $lvPost.Items[0].Selected = $true; $script:Afgespeeld = ''
        $dk = $lvPost.GetType().GetMethod('OnDoubleClick', [Reflection.BindingFlags]'NonPublic,Instance')
        [void]$dk.Invoke($lvPost, [object[]]@([EventArgs]::Empty)); [System.Windows.Forms.Application]::DoEvents()
        if ([string]$script:Afgespeeld -ne [string](Get-Selected).Mp4) { $script:klikFouten.Add('Clips: dubbelklik speelt niet de gekozen clip af') }
        else { $script:klikRegels.Add('KLIK ok    Clips > dubbelklik: speelt de gekozen clip af (' + (Split-Path -Leaf $script:Afgespeeld) + ')') }
    }
    $cmbBeeld.SelectedIndex = 0; Refresh-List
} catch { $script:klikFouten.Add('Viraal: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
# Viraal > Clip-recept: de keuzelijst Clipstijl en het vinkje "Dode stukken eruit" volgen de instellingen. Daarna
# kiest de test een andere stijl en zet het vinkje uit: Opslaan (de allerlaatste klik, na deze test) moet dat
# bewaren. De rooktest leest het na in instellingen.json.
try {
    Toon-Pagina 'Viraal'; [System.Windows.Forms.Application]::DoEvents()
    $stijlSleutels = @($StijlKeuzes.Keys)
    $wasStijl = [string]$Inst.ClipStijl; $wasStiltes = [bool]$Inst.StiltesKnippen; $wasMappen = [bool]$chkMappen.Checked
    $Inst.ClipStijl = 'filmisch'; $Inst.StiltesKnippen = $false; Vul-Velden
    $gelezen = ($cmbStijl.Items.Count -eq 5 -and $stijlSleutels[$cmbStijl.SelectedIndex] -eq 'filmisch' -and -not $chkStiltes.Checked)
    $Inst.ClipStijl = $wasStijl; $Inst.StiltesKnippen = $wasStiltes; Vul-Velden
    $terug = ($stijlSleutels[$cmbStijl.SelectedIndex] -eq 'automatisch' -and $chkStiltes.Checked)
    $chkMappen.Checked = $wasMappen
    if (-not $gelezen -or -not $terug) { $script:klikFouten.Add('Instellingen: de keuzelijst Clipstijl of het vinkje "Dode stukken eruit" volgt de instellingen niet') }
    else { $script:klikRegels.Add(('INSTELLING Clipstijl ({0} keuzes) en het vinkje "Dode stukken eruit" volgen de instellingen' -f $cmbStijl.Items.Count)) }
    $cmbStijl.SelectedIndex = [array]::IndexOf($stijlSleutels, 'chaos'); $chkStiltes.Checked = $false
    # Langste clip: standaard 60, en de lijst volgt de instelling.
    $wasLengte = $Inst.LangsteClip
    $Inst.LangsteClip = 45; Vul-Velden; $l45 = Gekozen-Lengte
    $Inst.LangsteClip = $wasLengte; Vul-Velden; $lTerug = Gekozen-Lengte
    if ($l45 -ne 45 -or $lTerug -ne 60) { $script:klikFouten.Add("Viraal: de keuzelijst Langste clip volgt de instelling niet ($l45, $lTerug)") }
    else { $script:klikRegels.Add('INSTELLING de keuzelijst Langste clip volgt de instelling (standaard 60 s)') }
    # Pro-bewerking: het vinkje volgt de instelling, en Opslaan moet "aan" bewaren (de rooktest leest het na).
    $wasPro = [bool]$Inst.ProBewerking
    $Inst.ProBewerking = $true; Vul-Velden; $proGelezen = [bool]$chkPro.Checked
    $Inst.ProBewerking = $wasPro; Vul-Velden; $proTerug = ([bool]$chkPro.Checked -eq $wasPro)
    if (-not $proGelezen -or -not $proTerug) { $script:klikFouten.Add('Instellingen: het vinkje Pro-bewerking volgt de instellingen niet') }
    else { $script:klikRegels.Add('INSTELLING het vinkje Pro-bewerking volgt de instellingen') }
    # Chatbericht in beeld: standaard aan, het vinkje volgt de instelling, en uit moet bewaard blijven.
    $wasChat = [bool]$Inst.ChatHook
    $Inst.ChatHook = $false; Vul-Velden; $chatUit = -not $chkChat.Checked
    $Inst.ChatHook = $wasChat; Vul-Velden
    if (-not $wasChat -or -not $chatUit -or -not $chkChat.Checked) { $script:klikFouten.Add('Viraal: het vinkje Chatbericht in beeld volgt de instelling niet') }
    else { $script:klikRegels.Add('INSTELLING het vinkje Chatbericht in beeld volgt de instelling (standaard aan)') }
    $chkChat.Checked = $false
    $cmbStijl.SelectedIndex = [array]::IndexOf($stijlSleutels, 'chaos'); $chkStiltes.Checked = $false; $chkPro.Checked = $true; $cmbLengte.SelectedIndex = 1
    $velden['OndertitelNamen'].Text = 'Tadek, Tarek = Tadek'
    [System.Windows.Forms.Application]::DoEvents()
    $rolInst = @(Scroll-Panelen $paginas['Viraal']) | Select-Object -First 1
    if ($rolInst) {
        $yViraal = $rolInst.PointToClient($kInstViraal.PointToScreen([System.Drawing.Point]::Empty)).Y
        $rolInst.AutoScrollPosition = New-Object System.Drawing.Point(0, [Math]::Max(0, ($rolInst.VerticalScroll.Value + $yViraal - 8)))
        [System.Windows.Forms.Application]::DoEvents()
    }
    Bewaar-Scherm 'kliplab-viraal-recept'
    # Recept opslaan: bewaart meteen (zonder herstart) in instellingen.json en in $Inst; Opslaan bij Instellingen
    # (de allerlaatste klik) bewaart het daarna nog eens, wat de rooktest naleest.
    $wasHerstart = $script:herstart
    $rOk = Bewaar-Recept
    $rJ = Get-Content -LiteralPath $cfgPad -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not $rOk -or [string]$rJ.ClipStijl -ne 'chaos' -or $rJ.StiltesKnippen -ne $false -or $rJ.ChatHook -ne $false -or $rJ.ProBewerking -ne $true -or [int]$rJ.LangsteClip -ne 45 -or [string]$Inst.ClipStijl -ne 'chaos' -or $script:herstart -ne $wasHerstart -or -not $form.Visible) {
        $script:klikFouten.Add(('Viraal: Recept opslaan bewaart het recept niet goed (ClipStijl={0}, StiltesKnippen={1}, ProBewerking={2}, herstart={3}, ChatHook={4})' -f $rJ.ClipStijl, $rJ.StiltesKnippen, $rJ.ProBewerking, $script:herstart, $rJ.ChatHook))
    } else { $script:klikRegels.Add('KLIK ok    Viraal > Recept opslaan: chaos, dode stukken uit en Pro-bewerking aan staan in instellingen.json, Kliplab blijft open') }
    $mWas = $velden['MinScore'].Text; $velden['MinScore'].Text = 'veel'
    $rFout = Bewaar-Recept; $velden['MinScore'].Text = $mWas
    if ($rFout) { $script:klikFouten.Add('Viraal: Recept opslaan bewaart een minimale viraal-score die geen getal is') }
    # Meteen bewaren (1.24, geen Opslaan-knop): een vinkje omzetten op de pagina Viraal staat binnen 2 seconden in instellingen.json.
    $wasZoom = [bool]$chkZoom.Checked
    $chkZoom.Checked = -not $wasZoom
    for ($w = 0; $w -lt 25; $w++) { Start-Sleep -Milliseconds 100; [System.Windows.Forms.Application]::DoEvents() }
    $aJ = Get-Content -LiteralPath $cfgPad -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([bool]$aJ.AutoZoom -ne (-not $wasZoom)) { $script:klikFouten.Add('Viraal: een wijziging in het recept wordt niet vanzelf bewaard') }
    else { $script:klikRegels.Add('VIRAAL     recept wordt vanzelf bewaard: Auto-zoom omgezet staat in instellingen.json ("' + $lReceptKlaar.Text + '")') }
    $chkZoom.Checked = $wasZoom
    for ($w = 0; $w -lt 12; $w++) { Start-Sleep -Milliseconds 100; [System.Windows.Forms.Application]::DoEvents() }
    if ($rolInst) { $rolInst.AutoScrollPosition = New-Object System.Drawing.Point(0, 0) }
    if ($kInstViraal.Parent -ne $viraalRol) { $script:klikFouten.Add('Viraal: het clip-recept staat niet op de pagina Viraal') }
    $script:klikRegels.Add('INSTELLING Clipstijl op Chaos gezet en "Dode stukken eruit" uitgezet: Opslaan moet dat bewaren')
} catch { $script:klikFouten.Add('Instellingen: clipstijl en dode stukken: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
# Spraakcommando (Instellingen > Deze pc): staat uit; het vinkje bewaart meteen, en de regel eronder zegt wat er gebeurt.
# Het blijft aan staan: de rooktest kijkt na of Opslaan het bewaart. Echt luisteren doet alleen de clip-hulp.
try {
    Toon-Pagina 'Instellingen'; [System.Windows.Forms.Application]::DoEvents()
    if ($chkSpraak.Checked -or $lSpraak.Text -notmatch 'blijft op deze pc') { $script:klikFouten.Add('Spraakcommando: staat niet standaard uit, of de uitleg klopt niet: ' + $lSpraak.Text) }
    $klik = $chkSpraak.GetType().GetMethod('OnClick', [Reflection.BindingFlags]'NonPublic,Instance')
    [void]$klik.Invoke($chkSpraak, [object[]]@([EventArgs]::Empty)); [System.Windows.Forms.Application]::DoEvents()
    $aan1 = $chkSpraak.Checked -and [bool](Lees-Instellingen).SpraakClip -and $lSpraak.Text -match 'haalt de onderdelen op|OBS open'
    $rol = $lSpraak.Parent; while ($rol -and -not ($rol -is [System.Windows.Forms.ScrollableControl] -and $rol.AutoScroll)) { $rol = $rol.Parent }
    if ($rol) { $rol.ScrollControlIntoView($lSpraak); [System.Windows.Forms.Application]::DoEvents() }
    if ($chkSpraak.Right -gt $chkSpraak.Parent.ClientSize.Width -or $lSpraak.Right -gt $lSpraak.Parent.ClientSize.Width) { $script:klikFouten.Add('Spraakcommando: de tekst loopt uit de kaart') }
    if ($schermMap) { Save-Shot $form (Join-Path $schermMap 'kliplab-spraakcommando.png') }
    if ($rol) { $rol.AutoScrollPosition = New-Object System.Drawing.Point(0, 0) }
    [void]$klik.Invoke($chkSpraak, [object[]]@([EventArgs]::Empty)); $uit1 = -not $chkSpraak.Checked -and -not [bool](Lees-Instellingen).SpraakClip
    [void]$klik.Invoke($chkSpraak, [object[]]@([EventArgs]::Empty)); $aan2 = [bool](Lees-Instellingen).SpraakClip
    if ($aan1 -and $uit1 -and $aan2) { $script:klikRegels.Add('SPRAAK     vinkje spraakcommando: aan, uit en weer aan wordt meteen bewaard; de uitleg eronder verandert mee') }
    else { $script:klikFouten.Add(('Spraakcommando: vinkje niet goed bewaard (aan {0}, uit {1}, weer aan {2}; {3})' -f $aan1, $uit1, $aan2, $lSpraak.Text)) }
} catch { $script:klikFouten.Add('Spraakcommando: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
# Sneltoetsen (1.24): Ctrl+1 t/m Ctrl+4 openen Overzicht, Clips (de pagina Posten), Viraal en Instellingen; F5 ververst de open pagina.
try {
    $toets = $form.GetType().GetMethod('OnKeyDown', [Reflection.BindingFlags]'NonPublic,Instance')
    $goed = 0
    foreach ($paar in @(@('D2', 'Posten'), @('D3', 'Viraal'), @('D4', 'Instellingen'), @('NumPad2', 'Posten'), @('NumPad3', 'Viraal'), @('NumPad1', 'Overzicht'), @('D1', 'Overzicht'))) {
        $ka = [System.Windows.Forms.KeyEventArgs]::new(([System.Windows.Forms.Keys]::Control -bor [System.Windows.Forms.Keys]$paar[0]))
        [void]$toets.Invoke($form, [object[]]@($ka)); [System.Windows.Forms.Application]::DoEvents()
        if ($paginas[$paar[1]].Visible -and $script:huidigePagina -eq $paar[1]) { $goed++ } else { $script:klikFouten.Add(('Sneltoets Ctrl+{0} opent {1} niet (open: {2})' -f $paar[0], $paar[1], $script:huidigePagina)) }
    }
    $ka = [System.Windows.Forms.KeyEventArgs]::new([System.Windows.Forms.Keys]::F5)
    [void]$toets.Invoke($form, [object[]]@($ka)); [System.Windows.Forms.Application]::DoEvents()
    if ($script:huidigePagina -ne 'Overzicht' -or -not $ka.Handled) { $script:klikFouten.Add('Sneltoets F5 ververst de open pagina niet') } else { $goed++ }
    if ($goed -eq 8) { $script:klikRegels.Add('SNELTOETS  Ctrl+1/2/3/4 (ook op het numerieke deel) openen de juiste pagina, F5 ververst') }
} catch { $script:klikFouten.Add('Sneltoetsen: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
# Venster onthouden (1.18.0): een plek op het scherm wordt teruggelezen, een plek buiten alle schermen of rommel niet.
try {
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $p1 = Lees-VensterPlek ('{0},{1},1100,700,1' -f ($wa.X + 10), ($wa.Y + 10))
    $p2 = Lees-VensterPlek ('{0},{1},1100,700,0' -f ($wa.Right + 5000), ($wa.Y + 10))
    $p3 = Lees-VensterPlek 'onzin'
    $p4 = Lees-VensterPlek ('{0},{1},300,200,0' -f ($wa.X + 10), ($wa.Y + 10))
    if ($p1 -and $p1.Max -and $p1.Vak.Width -eq 1100 -and -not $p2 -and -not $p3 -and -not $p4) { $script:klikRegels.Add('VENSTER    plek en maat worden onthouden; buiten beeld, te klein of onleesbaar: gewoon in het midden') }
    else { $script:klikFouten.Add(('Venster onthouden: plek verkeerd gelezen (op scherm {0}, buiten beeld {1}, onzin {2}, te klein {3})' -f [bool]$p1, [bool]$p2, [bool]$p3, [bool]$p4)) }
} catch { $script:klikFouten.Add('Venster onthouden: ' + $_.Exception.Message) }
# Rust (1.18.0): na het openen van een pagina staat alles stil. Geen lichtje over de lijnen, geen glans over knoppen,
# geen scanlijn bij de clip-hulp en geen bewegende aurora: een stap van de klok zonder muis tekent niets opnieuw.
try {
    $bw = $script:Bw; $wasT = $bw.TestTijd; $wasStil = $bw.Stil; $wasHulp = $script:hulpAan
    $bw.Stil = $true; $bw.Aan = $true; $script:hulpAan = $true
    Toon-Pagina 'Overzicht'; Bw-AllesKlaar; [System.Windows.Forms.Application]::DoEvents()
    $tekent = 0
    foreach ($d in 1..40) {
        $bw.TestTijd = 500.0 + $d * 0.45     # 18 seconden: twee keer de oude golf van 9 seconden
        $bw.Actief = $true
        [void](Bw-Stap 0.45)
        if ($bw.Teken) { $tekent++ }
    }
    $bw.TestTijd = $wasT; $bw.Stil = $wasStil; $script:hulpAan = $wasHulp; Bw-AllesKlaar
    if ($tekent -eq 0) { $script:klikRegels.Add('RUST       18 seconden zonder muis (clip-hulp aan): niets beweegt en niets wordt opnieuw getekend') }
    else { $script:klikFouten.Add(('Rust: zonder muis wordt in {0} van de 40 stappen toch iets opnieuw getekend' -f $tekent)) }
} catch { $script:klikFouten.Add('Rust: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
Toon-Pagina 'Overzicht'
$script:klikSluiter.Stop()
