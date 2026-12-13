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
    'Post volgende clip'   = 'zou echt naar YouTube uploaden (inloggen in de browser)'
    'Post op alle socials' = 'zou echt naar YouTube uploaden (inloggen in de browser)'
    'YouTube'              = 'zou echt naar YouTube uploaden (inloggen in de browser)'
    'Cijfers van YouTube'  = 'haalt cijfers op bij YouTube (inloggen in de browser)'
    'Installeren'          = 'downloadt ongeveer 300 MB'
    'Opnieuw installeren'  = 'downloadt ongeveer 300 MB'
    'Opslaan'              = 'sluit Kliplab; wordt als allerlaatste aangeklikt'
    'Uitloggen'            = 'sluit Kliplab'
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

# Clips: eerst een clip kiezen, dan doen de knoppen echt iets.
$volgorde = @('Overzicht', 'Clips', 'Posten', 'Instellingen', 'Opslag', 'Logboek', 'Aan de slag')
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
    elseif ($knopPostNu.BackColor.ToArgb() -ne (Kleur '#FFA24C').ToArgb()) { $script:klikFouten.Add('Posten: de hoofdknop kreeg de kleur van het kanaal niet') }
    else { $script:klikRegels.Add('KLEUR      nieuwskanaal: oranje, ook de hoofdknop') }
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
Toon-Pagina 'Overzicht'
$script:klikSluiter.Stop()
