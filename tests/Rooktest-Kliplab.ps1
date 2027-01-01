# Rooktest voor het Kliplab-hoofdvenster (Stream-app.ps1) op Windows: opent elke pagina op
# verschillende venstergroottes, eerst als nieuwe gebruiker en daarna met testclips, en faalt bij elke fout.
# Gebruik:  powershell -NoProfile -STA -ExecutionPolicy Bypass -File tests\Rooktest-Kliplab.ps1
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$stream = Join-Path $repo 'Kliplab\app\Stream-app.ps1'
$basis = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-rooktest'
Remove-Item -Recurse -Force $basis -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $basis | Out-Null
$py = if (Get-Command python3 -ErrorAction SilentlyContinue) { 'python3' } else { 'python' }
$testroot = Join-Path $basis 'mappen'
& $py (Join-Path $PSScriptRoot 'maak_testmappen.py') $testroot | Out-Null

function Draai([string]$naam, [string]$appdata, [string]$testRoot, [switch]$Klik) {
    New-Item -ItemType Directory -Force $appdata | Out-Null
    $uit = Join-Path $basis "$naam.txt"
    $env:APPDATA = $appdata
    # Kliktest: elke knop aanklikken en schermafbeeldingen in de map schermafbeeldingen (komen in de branch schermafbeeldingen-pr).
    $env:KLIPLAB_KLIKTEST = $(if ($Klik) { Join-Path $PSScriptRoot 'Kliktest-Kliplab.ps1' } else { '' })
    $env:KLIPLAB_SCHERMDIR = $(if ($Klik) { Join-Path $repo 'schermafbeeldingen' } else { '' })
    $env:KLIPLAB_ROOKTEST = $uit
    $env:KLIPLAB_GEEN_UPDATECHECK = '1'
    # Sinds de Kliplab-server accounts aanbiedt, vraagt Kliplab eerst om in te loggen. De test slaat dat over.
    $env:KLIPLAB_TESTROOT = $basis; $env:KLIPLAB_GEEN_ACCOUNT = '1'
    $env:CLIPPOSTER_TESTROOT = $testRoot
    $p = Start-Process powershell.exe -ArgumentList @('-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', $stream) -PassThru -NoNewWindow -RedirectStandardError (Join-Path $basis "$naam-stderr.txt")
    $null = $p.Handle
    if (-not $p.WaitForExit(600000)) {
        Write-Host "[$naam] Kliplab bleef hangen (misschien een melding die op een klik wacht)."
        # Wat stond er open? Titels en tekst van de vensters van Kliplab, en een foto van het scherm.
        try {
            Add-Type -Namespace RookTest -Name Hang -ErrorAction Stop -MemberDefinition @'
public delegate bool Cb(IntPtr h, IntPtr l);
[DllImport("user32.dll")] public static extern bool EnumWindows(Cb f, IntPtr l);
[DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p, Cb f, IntPtr l);
[DllImport("user32.dll")] public static extern int GetWindowThreadProcessId(IntPtr h, out int pid);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int n);
'@
            $pidK = $p.Id
            [RookTest.Hang]::EnumWindows({ param($h, $l)
                $id = 0; [void][RookTest.Hang]::GetWindowThreadProcessId($h, [ref]$id)
                if ($id -eq $pidK -and [RookTest.Hang]::IsWindowVisible($h)) {
                    $sb = New-Object System.Text.StringBuilder 512; [void][RookTest.Hang]::GetWindowText($h, $sb, 512)
                    $kids = New-Object System.Collections.Generic.List[string]
                    [void][RookTest.Hang]::EnumChildWindows($h, { param($c, $l2) $s2 = New-Object System.Text.StringBuilder 512; [void][RookTest.Hang]::GetWindowText($c, $s2, 512); if ($s2.Length) { $kids.Add($s2.ToString()) }; $true }, [IntPtr]::Zero)
                    Write-Host ("[$naam] open venster: '" + $sb.ToString() + "' met tekst: " + ($kids -join ' | '))
                }
                $true }, [IntPtr]::Zero) | Out-Null
        } catch { Write-Host "[$naam] vensters opsommen lukte niet: $_" }
        try {
            Add-Type -AssemblyName System.Windows.Forms, System.Drawing
            $sb = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
            $bmp = New-Object System.Drawing.Bitmap($sb.Width, $sb.Height); $gr = [System.Drawing.Graphics]::FromImage($bmp)
            $gr.CopyFromScreen($sb.Location, [System.Drawing.Point]::Empty, $sb.Size); $gr.Dispose()
            New-Item -ItemType Directory -Force (Join-Path $repo 'schermafbeeldingen') | Out-Null
            $bmp.Save((Join-Path $repo "schermafbeeldingen\hang-$naam.png")); $bmp.Dispose()
        } catch { }
        $p.Kill()
        $err = Get-Content (Join-Path $basis "$naam-stderr.txt") -Raw -ErrorAction SilentlyContinue
        if ($err) { Write-Host "[$naam] stderr: $err" }
        $vg = $uit + '.voortgang'
        if (Test-Path $vg) { Write-Host "[$naam] voortgang (laatste regels):"; Get-Content $vg -Tail 12 | ForEach-Object { Write-Host "  $_" } }
        $fl = Join-Path $appdata 'Kliplab\kliplab-fout.txt'
        if (Test-Path $fl) { Write-Host "[$naam] kliplab-fout.txt:"; Get-Content $fl -Tail 30 | ForEach-Object { Write-Host "  $_" } }
        return $false
    }
    $tekst = Get-Content $uit -Raw -ErrorAction SilentlyContinue
    $err = Get-Content (Join-Path $basis "$naam-stderr.txt") -Raw -ErrorAction SilentlyContinue
    Write-Host "[$naam] exitcode $($p.ExitCode)"; Write-Host $tekst
    if ($err) { Write-Host "[$naam] stderr: $err" }
    return ($p.ExitCode -eq 0 -and $tekst -match '(?m)^OK\s*$' -and $tekst -notmatch '(?m)^(KLIK )?FOUT')
}

$ok1 = Draai 'nieuwe-gebruiker' (Join-Path $basis 'appdata1') ''
# Bestaande gebruiker: instellingen met de testmappen en een ingevulde Clip-poster.
$ad2 = Join-Path $basis 'appdata2'
New-Item -ItemType Directory -Force (Join-Path $ad2 'Kliplab'), (Join-Path $ad2 'ClipPoster') | Out-Null
@{ Namen = 'Test'; Kanaal = 'playingparentsnl'; OpnameMap = (Join-Path $testroot 'Videos'); DataMap = (Join-Path $basis 'data')
   AiMap = (Join-Path $testroot 'Videos\AI-clips'); Games = @('Arma Reforger', 'GTA 6', 'Fall Guys')
   SocialsMap = (Join-Path $testroot 'Desktop\Clips voor socials'); OpnieuwGevraagd = '1.6' } | ConvertTo-Json | Set-Content (Join-Path $ad2 'Kliplab\instellingen.json') -Encoding UTF8
'{"Versie":4,"Privacy":"public","KanaalId":"UCtest","KanaalNaam":"playingparentsnl"}' | Set-Content (Join-Path $ad2 'ClipPoster\config.json') -Encoding UTF8
$instPad = Join-Path $ad2 'Kliplab\instellingen.json'
$voorOpslaan = (Get-Item $instPad).LastWriteTimeUtc
$ok2 = Draai 'met-clips' $ad2 $testroot -Klik
# De kliktest klikt als laatste op Opslaan: dan moeten de instellingen opnieuw geschreven zijn, met dezelfde waarden.
$na = Get-Content $instPad -Raw | ConvertFrom-Json
if ((Get-Item $instPad).LastWriteTimeUtc -le $voorOpslaan -or $na.Kanaal -ne 'playingparentsnl' -or $na.AiMap -notlike '*AI-clips' -or $na.Animaties -ne $true) { Write-Host 'FOUT: Opslaan op Instellingen heeft de instellingen niet goed bewaard.'; $ok2 = $false }
else { Write-Host 'Opslaan op Instellingen: instellingen bewaard.' }
# De kliktest koos vlak voor Opslaan de clipstijl Chaos en zette het vinkje "Dode stukken eruit" uit: dat moet bewaard zijn.
if ([string]$na.ClipStijl -ne 'chaos' -or $na.StiltesKnippen -ne $false) { Write-Host ('FOUT: Opslaan heeft de clipstijl of "Dode stukken eruit" niet bewaard (ClipStijl=' + $na.ClipStijl + ', StiltesKnippen=' + $na.StiltesKnippen + ').'); $ok2 = $false }
else { Write-Host 'Opslaan op Instellingen: clipstijl (chaos) en "Dode stukken eruit" (uit) bewaard.' }
# En de langste clip op 45 seconden.
if ([int]$na.LangsteClip -ne 45) { Write-Host ('FOUT: Opslaan heeft de langste clip niet bewaard (LangsteClip=' + $na.LangsteClip + ').'); $ok2 = $false }
else { Write-Host 'Opslaan op Instellingen: langste clip (45 seconden) bewaard.' }
# En het vinkje Pro-bewerking aan.
if ($na.ProBewerking -ne $true) { Write-Host ('FOUT: Opslaan heeft het vinkje Pro-bewerking niet bewaard (ProBewerking=' + $na.ProBewerking + ').'); $ok2 = $false }
else { Write-Host 'Opslaan op Instellingen: Pro-bewerking (aan) bewaard.' }
# En het vinkje Chatbericht in beeld uit: ging dat verloren, dan las Kliplab de chat toch weer mee.
if ($na.ChatHook -ne $false) { Write-Host ('FOUT: Opslaan heeft het vinkje Chatbericht in beeld niet bewaard (ChatHook=' + $na.ChatHook + ').'); $ok2 = $false }
else { Write-Host 'Opslaan op Instellingen: Chatbericht in beeld (uit) bewaard.' }
# De namenlijst voor de ondertitels, precies zoals getypt.
if ([string]$na.OndertitelNamen -ne 'Tadek, Tarek = Tadek') { Write-Host ('FOUT: Opslaan heeft "Namen in ondertitels" niet bewaard (OndertitelNamen=' + $na.OndertitelNamen + ').'); $ok2 = $false }
else { Write-Host 'Opslaan op Instellingen: namen in ondertitels bewaard.' }
# Vanzelf bijwerken (1.31.0): het vinkje staat aan, en Opslaan laat het staan (de clip-hulp leest het uit dit bestand).
if ($na.VanzelfBijwerken -ne $true) { Write-Host ('FOUT: Opslaan heeft "Kliplab vanzelf bijwerken" niet bewaard (VanzelfBijwerken=' + $na.VanzelfBijwerken + ').'); $ok2 = $false }
else { Write-Host 'Opslaan op Instellingen: vanzelf bijwerken (aan) bewaard.' }
# Het spraakcommando: de kliktest zette het aan, en Opslaan moet het laten staan.
if ($na.SpraakClip -ne $true) { Write-Host ('FOUT: Opslaan heeft het vinkje Spraakcommando niet bewaard (SpraakClip=' + $na.SpraakClip + ').'); $ok2 = $false }
else { Write-Host 'Opslaan op Instellingen: spraakcommando (aan) bewaard.' }
$verslag = Get-Content (Join-Path $basis 'met-clips.txt') -ErrorAction SilentlyContinue
if (-not @($verslag | Where-Object { $_ -like 'KLIK *' }).Count) { Write-Host 'FOUT: de kliktest heeft niets aangeklikt.'; $ok2 = $false }
if (@($verslag | Where-Object { $_ -like 'KLIK FOUT*' }).Count) { $ok2 = $false }
if (-not @($verslag | Where-Object { $_ -like 'BIJWERKEN vinkje*' }).Count) { Write-Host 'FOUT: het vinkje "Kliplab vanzelf bijwerken" is niet nagekeken.'; $ok2 = $false }
if (Test-Path (Join-Path $repo 'schermafbeeldingen')) { Copy-Item (Join-Path $basis 'met-clips.txt') (Join-Path $repo 'schermafbeeldingen\kliktest-verslag.txt') }
# Schermafbeelding van het Live-check-venster dat de knop Check alles opende (om de vormgeving na te kijken).
if (Test-Path (Join-Path $repo 'schermafbeeldingen')) {
    try {
        Add-Type -Namespace RookTest -Name Venster -ErrorAction Stop -MemberDefinition @'
public struct RECT { public int L, T, R, B; }
[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
[DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint f);
'@
        Add-Type -AssemblyName System.Drawing
        $lc = $null
        for ($i = 0; $i -lt 30 -and -not $lc; $i++) {
            $lc = Get-Process powershell -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like 'Live-check*' } | Select-Object -First 1
            if (-not $lc) { Start-Sleep -Milliseconds 500 }
        }
        if ($lc) {
            [void][RookTest.Venster]::SetForegroundWindow($lc.MainWindowHandle); Start-Sleep -Milliseconds 800
            $r = New-Object RookTest.Venster+RECT; [void][RookTest.Venster]::GetWindowRect($lc.MainWindowHandle, [ref]$r)
            $bmp = New-Object System.Drawing.Bitmap(($r.R - $r.L), ($r.B - $r.T))
            # PrintWindow tekent het venster zelf, ook als er een ander venster (bijvoorbeeld Kladblok) overheen staat.
            $g = [System.Drawing.Graphics]::FromImage($bmp); $hdc = $g.GetHdc(); [void][RookTest.Venster]::PrintWindow($lc.MainWindowHandle, $hdc, 2); $g.ReleaseHdc($hdc); $g.Dispose()
            $bmp.Save((Join-Path $repo 'schermafbeeldingen\kliplab-live-check-venster.png'), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
            Write-Host ('Live-check-venster vastgelegd: ' + $lc.MainWindowTitle)
        } else { Write-Host 'Live-check-venster niet gevonden (geen schermafbeelding).' }
    } catch { Write-Host ('Schermafbeelding Live-check mislukt: ' + $_.Exception.Message) }
}
# Wat de knoppen hebben gestart (Live-check, clip-hulp) weer stoppen.
Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -match 'StreamCheck\.ps1|clip-hulp\.ps1' } | ForEach-Object {
    Write-Host ('Gestart door een knop en nu gestopt: ' + ($_.CommandLine -replace '.*\\', ''))
    Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
}

if ($ok1 -and $ok2) { Write-Host 'Kliplab: alle pagina''s openen zonder fouten.'; exit 0 } else { Write-Host 'Kliplab-rooktest mislukt.'; exit 1 }
