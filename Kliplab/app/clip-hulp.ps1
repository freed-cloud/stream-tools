# Kliplab clip-hulp (draait op de achtergrond)
# 1. Haalt het geluid uit hele stream-opnames.
# 2. Zoekt de leukste momenten en knipt ze uit de grote opname.
# 3. Zet clips in een eigen map: AI-clips (door de bot gekozen) en F9-clips (zelf gemaakt met F9).
# 4. Maakt clips van het stuk voor je spraakcommando "Kliplab, clip dat" (spraak.ps1).
# 5. Maakt staande 9:16-clips met tekst in Clips voor socials (maak-staand.ps1).
# Opnames en clips worden nooit veranderd of verwijderd; clips worden alleen verplaatst.

# Mappen uit de Kliplab-instellingen (%APPDATA%\Kliplab\instellingen.json), anders de standaard
. (Join-Path $PSScriptRoot 'onderdelen.ps1')
. (Join-Path $PSScriptRoot 'kliplab-namen.ps1')     # clips heten "Kliplab ..." (oude kniplijsten: "Replay ...")
. (Join-Path $PSScriptRoot 'game-herkenning.ps1')   # game per stream aanvullen bij clips zonder game
. (Join-Path $PSScriptRoot 'game-tekst.ps1')        # game herkennen aan de tekst in beeld (zonder Claude)
. (Join-Path $PSScriptRoot 'telefoon.ps1')          # clips keuren op je telefoon (webapp op de Kliplab-server)
. (Join-Path $PSScriptRoot 'bijwerken.ps1')         # kijken of er een nieuwe Kliplab is
. (Join-Path $PSScriptRoot 'storingen.ps1')         # waar het op vastloopt: te zien in Kliplab en op je telefoon
. (Join-Path $PSScriptRoot 'verhaal.ps1')           # verhaal op Instagram als je gaat streamen
. (Join-Path $PSScriptRoot 'obs-koppeling.ps1')     # draait OBS, en waar staan zijn instellingen
. (Join-Path $PSScriptRoot 'chat.ps1')              # de chat meelezen als je live bent (voor de chat-hook)
. (Join-Path $PSScriptRoot 'spraak.ps1')            # spraakcommando "Kliplab, clip dat"
. (Join-Path $PSScriptRoot 'leren.ps1')             # welke soort momenten bij jouw kijkers werkt
$std = Kliplab-Standaardmappen
$cfg = $null
try { $cfg = Get-Content -LiteralPath (Join-Path $env:APPDATA 'Kliplab\instellingen.json') -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
function Uit-Cfg([string]$naam, [string]$standaard) { if ($cfg -and [string]$cfg.$naam) { return [string]$cfg.$naam } else { return $standaard } }
$videos  = Uit-Cfg 'OpnameMap' $std.OpnameMap
$root    = Uit-Cfg 'DataMap' $std.DataMap
$hulpData = Join-Path $root 'Hulp'
New-Item -ItemType Directory -Force -Path $hulpData | Out-Null
$geluid  = Join-Path $root 'Geluid'
$knippen = Join-Path $root 'Knippen'
$aiMap   = Uit-Cfg 'AiMap' $std.AiMap
$f9Map   = Uit-Cfg 'F9Map' $std.F9Map
$socialsMap = Uit-Cfg 'SocialsMap' $std.SocialsMap
$inv     = [System.Globalization.CultureInfo]::InvariantCulture
$minMinuten = 10                                 # kortere opnames overslaan
$overgeslagen = @{}
$gemeld = @{}
$logboek = Join-Path $hulpData 'clip-hulp-logboek.txt'
$script:laatsteFout = ''
$kortLijst = Join-Path $hulpData 'korte-opnames.txt'   # opnames die te kort zijn (zodat ze niet steeds opnieuw gemeld worden)
$script:laatsteStatus = ''
$script:laatsteTwitch = ''
$zoekScript = Join-Path $PSScriptRoot 'zoek_momenten.py'
$staandScript = Join-Path $PSScriptRoot 'maak-staand.ps1'          # staande 9:16-clips voor socials
$script:gameVolgende = Get-Date
$script:twitchVolgende = Get-Date
$twitchKanaal = Uit-Cfg 'Kanaal' ''
# Staat elke microfoon op een eigen spoor (obs-sporen.ps1), dan gaan die sporen mee in de geknipte clip.
$geluidMap = $(if (Uit-Cfg 'MicSporen' '') { '0:a' } else { '0:a:0' })
$kliplabServer = $(if ($env:KLIPLAB_SERVER) { $env:KLIPLAB_SERVER.TrimEnd('/') } else { 'https://kliplab.freddy-fdh.workers.dev' })
$script:python = $null
$script:pyKlaar = $false
$script:pyVolgende = Get-Date
$pogingen = @{}      # opnames waarbij iets mislukte: hoe vaak, en wanneer de volgende poging is

# Maar 1 clip-hulp tegelijk. Draait hij al, dan stopt dit venster meteen.
$script:slot = New-Object System.Threading.Mutex($false, 'Local\Kliplab-ClipHulp')
$heeftSlot = $false
try { $heeftSlot = $script:slot.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $heeftSlot = $true }
if (-not $heeftSlot) {
    Write-Host ''
    Write-Host 'De clip-hulp draait al in een ander venster. Je hoeft niets te doen: dit venster mag dicht.' -ForegroundColor Yellow
    exit 0
}

# Eerder gevonden korte opnames inlezen
if (Test-Path -LiteralPath $kortLijst) {
    foreach ($r in (Get-Content -LiteralPath $kortLijst)) {
        $d = ([string]$r).Split(';')
        if ($d.Count -ge 2) { $len = 0L; if ([long]::TryParse($d[1], [ref]$len)) { $overgeslagen[$d[0]] = $len } }
    }
}

New-Item -ItemType Directory -Force -Path $geluid, $knippen, $aiMap, $f9Map | Out-Null

# De clip-hulp start (opnieuw): alles wat eerder mislukte krijgt meteen weer een kans, ook als het maken gepauzeerd was.
foreach ($p in 'staand-mislukt.txt', 'staand-pogingen.json') { Remove-Item -LiteralPath (Join-Path $hulpData $p) -Force -ErrorAction SilentlyContinue }

# Mislukt er iets bij een opname, dan proberen we het later opnieuw (na 10 minuten, een uur, en daarna elke 6 uur).
# Vanaf de tweede keer staat het in Kliplab en op de telefoon. Een opname van langer dan 14 dagen terug is geen nieuws meer.
function Mag-Nu([string]$sleutel) { return (-not $pogingen.ContainsKey($sleutel) -or (Get-Date) -ge $pogingen[$sleutel].Volgende) }
function Meld-Storing([string]$sleutel, [string]$tekst, [string]$pad) {
    try { if ($pad -and (Get-Item -LiteralPath $pad -ErrorAction Stop).LastWriteTime -lt (Get-Date).AddDays(-14)) { return } } catch { }
    Storing-Zet $hulpData $sleutel $tekst $pad
}
function Zet-Mislukking([string]$sleutel, [string]$tekst, [string]$pad) {
    $n = 1; if ($pogingen.ContainsKey($sleutel)) { $n = 1 + $pogingen[$sleutel].N }
    $pogingen[$sleutel] = @{ N = $n; Volgende = (Get-Date).AddMinutes((Poging-Minuten $n)) }
    if ($n -ge 2) { Meld-Storing $sleutel ($tekst + (Storing-Schijf $root) + ' Kliplab probeert het later opnieuw.') $pad }
}
function Zet-Gelukt([string]$sleutel) { if ($pogingen.ContainsKey($sleutel)) { $pogingen.Remove($sleutel) }; Storing-Weg $hulpData $sleutel }

function Find-Tool([string]$name) {
    $local = Join-Path $PSScriptRoot ($name + '.exe')
    if (Test-Path -LiteralPath $local) { return $local }
    $cmd = Get-Command $name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}

function Zeg([string]$tekst) {
    Write-Host ((Get-Date).ToString('HH:mm') + '  ' + $tekst)
    Begrens-Log $logboek
    try { Add-Content -LiteralPath $logboek -Value ((Get-Date).ToString('yyyy-MM-dd HH:mm') + '  ' + $tekst) -Encoding UTF8 } catch { }
}

$ffmpeg  = Find-Tool 'ffmpeg'
$ffprobe = Find-Tool 'ffprobe'
if (-not $ffmpeg -or -not $ffprobe) { $ffmpeg = Zoek-Ffmpeg; $ffprobe = Zoek-Ffprobe $ffmpeg }
if (-not $ffmpeg -or -not $ffprobe) {
    Zeg 'ffmpeg is nog niet geïnstalleerd. Open Kliplab > Aan de slag en klik bij Onderdelen op Installeren.'
    exit 1
}

function Get-Duur([string]$pad) {
    $uit = & $ffprobe -v error -show_entries format=duration -of csv=p=0 $pad 2>&1
    $tekst = (($uit | ForEach-Object { [string]$_ }) -join ' ').Trim()
    $d = 0.0
    foreach ($regel in $uit) {
        if ([double]::TryParse(([string]$regel).Trim(), [System.Globalization.NumberStyles]::Float, $inv, [ref]$d)) { return $d }
    }
    if ($tekst.Length -gt 300) { $tekst = $tekst.Substring(0, 300) }
    $script:laatsteFout = $tekst
    return -1.0
}

function Zoek-Beeld($o) {
    # Kijkt alleen naar de sleutelbeelden van de opname (snel) en maakt twee kleine bestanden voor de bot:
    #   <naam>.zwart.txt : wanneer het spelbeeld zwart wordt (bijvoorbeeld als je doodgaat)
    #   <naam>.hud.mp4   : een smal strookje links in beeld, waar het spel laat zien dat een andere speler praat
    $zwart = Join-Path $geluid ($o.BaseName + '.zwart.txt')
    $hud   = Join-Path $geluid ($o.BaseName + '.hud.mp4')
    $hudBezig = Join-Path $geluid ($o.BaseName + '.hud.bezig.mp4')
    if (Test-Path -LiteralPath $zwart) { return }
    Zeg ('Beeld bekijken van ' + $o.Name + ' (zwart beeld en praat-icoon)...')
    $fc = '[0:v]split[a][b];[a]crop=iw*0.5:ih*0.5:iw*0.1:ih*0.3,scale=160:90,blackdetect=d=1.5:pic_th=0.90:pix_th=0.08[z];[b]crop=iw*0.25:ih*0.1:0:ih*0.33,format=gray[h]'
    $b = Draai-Ffmpeg @('-hide_banner', '-nostats', '-loglevel', 'info', '-y', '-discard', 'nokey', '-i', $o.FullName, '-an', '-filter_complex', $fc,
        '-map', '[z]', '-f', 'null', '-', '-map', '[h]', '-fps_mode', 'passthrough', '-c:v', 'libx264', '-crf', '28', '-preset', 'veryfast', $hudBezig)
    $code = $b.Code
    $regels = @()
    foreach ($r in ($b.Fout -split '\r?\n')) {
        $t = [string]$r
        if ($t -match 'black_start:([0-9.]+)\s+black_end:([0-9.]+)') { $regels += ($Matches[1] + ';' + $Matches[2]) }
    }
    if ($code -eq 0 -and (Test-Path -LiteralPath $hudBezig)) {
        Move-Item -LiteralPath $hudBezig -Destination $hud -Force
        Set-Content -LiteralPath $zwart -Value (@('# start;eind van zwart beeld, in seconden') + $regels) -Encoding ASCII
        Zeg ('Beeld bekeken: ' + $regels.Count + ' keer zwart beeld gevonden.')
    } else {
        Remove-Item -LiteralPath $hudBezig -ErrorAction SilentlyContinue
        Set-Content -LiteralPath $zwart -Value '# beeld bekijken is mislukt' -Encoding ASCII
        Zeg ('Beeld bekijken is mislukt bij ' + $o.Name + '. De bot werkt dan alleen met het geluid.')
    }
}

function Wordt-Opgenomen($o) {
    # Probeert de opname even alleen te openen. Lukt dat niet, dan schrijft OBS er nog in.
    try {
        $fs = [System.IO.File]::Open($o.FullName, 'Open', 'Read', 'None')
        $fs.Close()
        return $false
    } catch {
        return $true
    }
}

function Haal-Geluid {
    $opnames = Get-ChildItem -LiteralPath $videos -File |
        Where-Object { $_.Name -match '^\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}\.(mp4|mkv|mov|flv|ts)$' }
    foreach ($o in $opnames) {
        $doel = Join-Path $geluid ($o.BaseName + '.m4a')
        if (Test-Path -LiteralPath $doel) { Zoek-Beeld $o; continue }
        # Overgeslagen opnames alleen opnieuw bekijken als het bestand intussen groter is geworden
        if ($overgeslagen.ContainsKey($o.Name) -and $overgeslagen[$o.Name] -eq $o.Length) { continue }
        if (-not (Mag-Nu ('geluid:' + $o.BaseName))) { continue }
        if ($o.LastWriteTime -gt (Get-Date).AddMinutes(-2)) { continue }   # wordt nog opgenomen
        if (Wordt-Opgenomen $o) { continue }                                # OBS heeft het bestand nog open
        $duur = Get-Duur $o.FullName
        if ($duur -lt 0) {                                                  # nog niet leesbaar
            if (-not $gemeld.ContainsKey($o.Name)) {
                $gemeld[$o.Name] = $true
                Zeg ('De lengte van ' + $o.Name + ' is niet te lezen. Melding van ffprobe: ' + $script:laatsteFout)
            }
            Zet-Mislukking ('geluid:' + $o.BaseName) ('Geen clips uit de opname ' + $o.Name + ': het bestand is niet te lezen, waarschijnlijk is het beschadigd (bijvoorbeeld omdat OBS of de pc uitviel).') $o.FullName
            continue
        }
        if ($duur -lt ($minMinuten * 60)) {
            $overgeslagen[$o.Name] = $o.Length
            try { Add-Content -LiteralPath $kortLijst -Value ($o.Name + ';' + $o.Length) -Encoding ASCII } catch { }
            Zeg ('Overgeslagen (korter dan ' + $minMinuten + ' minuten): ' + $o.Name)
            continue
        }
        Zeg ('Geluid halen uit ' + $o.Name + ' (' + [math]::Round($duur / 60) + ' minuten)...')
        $tijdelijk = Join-Path $geluid ($o.BaseName + '.bezig.m4a')
        $g = Draai-Ffmpeg @('-hide_banner', '-loglevel', 'error', '-y', '-i', $o.FullName, '-vn', '-map', '0:a:0', '-ac', '1', '-ar', '16000', '-c:a', 'aac', '-b:a', '32k', $tijdelijk)
        if ($g.Code -eq 0 -and (Test-Path -LiteralPath $tijdelijk)) {
            Zoek-Beeld $o
            Move-Item -LiteralPath $tijdelijk -Destination $doel -Force
            Zet-Gelukt ('geluid:' + $o.BaseName)
            Zeg ('Klaar. Nu worden de momenten gezocht.')
        } else {
            Remove-Item -LiteralPath $tijdelijk -ErrorAction SilentlyContinue
            $geenGeluid = $g.Fout -match 'matches no streams'
            Zeg ('Mislukt bij ' + $o.Name + '. Ik probeer het later opnieuw. ' + $(if ($geenGeluid) { 'Er zit geen geluid in deze opname.' } else { [string](@($g.Fout.Trim() -split '\r?\n') | Select-Object -Last 1) }))
            Zet-Mislukking ('geluid:' + $o.BaseName) ('Geen clips uit de opname ' + $o.Name + ': ' + $(if ($geenGeluid) { 'er zit geen geluid in. Kijk in OBS of het geluid wordt opgenomen.' } else { 'het geluid eruit halen lukt niet.' })) $o.FullName
        }
    }
}

function Knip-Momenten {
    $lijsten = Get-ChildItem -LiteralPath $knippen -File -Filter '*.txt' |
        Where-Object { $_.Name -notlike '*.gedaan.txt' }
    foreach ($l in $lijsten) {
        $sleutel = 'knip:' + $l.BaseName
        if (-not (Mag-Nu $sleutel)) { continue }
        $opname = Get-ChildItem -LiteralPath $videos -File |
            Where-Object { $_.BaseName -eq $l.BaseName -and $_.Extension -match '^\.(mp4|mkv|mov|flv|ts)$' } |
            Select-Object -First 1
        if (-not $opname) {
            if (-not $overgeslagen.ContainsKey($l.Name)) {
                Zeg ('De opname bij ' + $l.Name + ' is niet meer te vinden. Knippen kan niet.')
                $overgeslagen[$l.Name] = $true
                Meld-Storing $sleutel ('Geen clips uit de stream ' + $l.BaseName + ': de opname staat niet meer in je opnamemap. Zet hem terug, dan knipt Kliplab hem alsnog.') $l.FullName
            }
            continue
        }
        $allesGoed = $true
        foreach ($regel in (Get-Content -LiteralPath $l.FullName)) {
            $regel = $regel.Trim()
            if ($regel -eq '' -or $regel.StartsWith('#')) { continue }
            $delen = $regel.Split(';')
            if ($delen.Count -lt 3) { continue }
            $start = 0.0; $duur = 0.0
            if (-not [double]::TryParse($delen[0].Trim(), [System.Globalization.NumberStyles]::Float, $inv, [ref]$start)) { continue }
            if (-not [double]::TryParse($delen[1].Trim(), [System.Globalization.NumberStyles]::Float, $inv, [ref]$duur)) { continue }
            $naam = Kliplab-Clipnaam $delen[2].Trim()
            if ($naam -notmatch '^Kliplab [A-Za-z0-9 \-]+\.mp4$') { continue }   # alleen veilige namen
            if ($duur -le 0 -or $duur -gt 180) { continue }
            $doel = Join-Path $aiMap $naam
            if (Test-Path -LiteralPath $doel) { continue }
            if (Test-Path -LiteralPath (Join-Path $aiMap ($naam -replace '^Kliplab ', 'Replay '))) { continue }   # oude naam
            if (Test-Path -LiteralPath (Join-Path $videos $naam)) { continue }
            Zeg ('Knippen: ' + $naam)
            $tijdelijk = Join-Path $knippen ($naam + '.bezig.mp4')
            $k = Draai-Ffmpeg @('-hide_banner', '-loglevel', 'error', '-y', '-ss', $start.ToString($inv), '-i', $opname.FullName, '-t', $duur.ToString($inv),
                '-map', '0:v:0', '-map', $geluidMap, '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '21', '-maxrate', '14M', '-bufsize', '28M',
                '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', $tijdelijk) 60
            if ($k.Code -eq 0 -and (Test-Path -LiteralPath $tijdelijk)) {
                Move-Item -LiteralPath $tijdelijk -Destination $doel -Force
            } else {
                Remove-Item -LiteralPath $tijdelijk -ErrorAction SilentlyContinue
                $allesGoed = $false
                Zeg ('Mislukt: ' + $naam + '. ' + [string](@($k.Fout.Trim() -split '\r?\n') | Select-Object -Last 1))
            }
        }
        if ($allesGoed) {
            Move-Item -LiteralPath $l.FullName -Destination (Join-Path $knippen ($l.BaseName + '.gedaan.txt')) -Force
            Zet-Gelukt $sleutel
            Zeg ('Alle momenten uit ' + $l.BaseName + ' zijn geknipt. Ze staan in de map AI-clips.')
        } else {
            Zet-Mislukking $sleutel ('Niet alle momenten uit de stream ' + $l.BaseName + ' konden geknipt worden.') $l.FullName
        }
    }
}

# Clips van je spraakcommando (zie spraak.ps1). Uit de replay van OBS: meteen, zonder opnieuw coderen, dus ook tijdens het
# streamen bijna gratis. Zonder replay: uit de opname, zodra OBS die klaar heeft.
function Knip-Spraak {
    $map = Spraak-Map $hulpData
    if (-not (Test-Path -LiteralPath $map)) { return }
    foreach ($f in @(Get-ChildItem -LiteralPath $map -File -Filter 'opdracht *.json' -ErrorAction SilentlyContinue | Sort-Object Name)) {
        $sleutel = 'spraak:' + $f.BaseName
        if (-not (Mag-Nu $sleutel)) { continue }
        try { $o = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8) | ConvertFrom-Json; $begin = Spraak-Tijd $o.begin } catch { Remove-Item -LiteralPath $f.FullName -Force; continue }
        $opname = $null; if ($null -ne $o.opname_sec) { $opname = Spraak-Opname $videos $begin ([double]$o.opname_sec) }
        $replay = ''; $stuk = $null
        if ([string]$o.replay -and (Test-Path -LiteralPath ([string]$o.replay))) {
            $replay = (Resolve-Path -LiteralPath ([string]$o.replay)).ProviderPath
            $d = Get-Duur $replay; if ($d -gt 0) { $stuk = Spraak-ReplayStuk $o $d }
        }
        $bron = $replay
        if (-not $stuk) {
            if (-not $opname) {
                if ($f.LastWriteTime -gt (Get-Date).AddMinutes(-10)) { continue }      # misschien schrijft OBS nog
                if ($replay) {
                    Zeg ('Spraakcommando van ' + $begin.ToString('HH:mm') + ': de replaybuffer liep nog maar net, dus te kort voor een clip.')
                    Meld-Storing $sleutel ('Geen clip van je spraakcommando om ' + $begin.ToString('HH:mm') + ': de replaybuffer van OBS liep nog maar net. Wat er wel is, staat bij je F9-clips.') ''
                } else {
                    Zeg ('Spraakcommando van ' + $begin.ToString('HH:mm') + ': er is geen replay en geen opname, dus geen clip.')
                    Meld-Storing $sleutel ('Geen clip van je spraakcommando om ' + $begin.ToString('HH:mm') + ': OBS bewaarde niets. Zet in OBS de replaybuffer aan (Instellingen > Uitvoer).') ''
                }
                Remove-Item -LiteralPath $f.FullName -Force; continue
            }
            if ($opname.LastWriteTime -gt (Get-Date).AddMinutes(-2) -or (Wordt-Opgenomen $opname)) { continue }      # na de stream
            $eind = [double]$o.opname_sec - $SpraakVoor; $van = [Math]::Max(0.0, $eind - $SpraakSec)
            if ($eind - $van -lt 5) {
                $waar = $(if ($replay) { ' Wat er wel is, staat bij je F9-clips.' } else { '' })
                Zeg ('Spraakcommando van ' + $begin.ToString('HH:mm') + ': de opname liep nog maar net, dus te kort voor een clip.')
                Meld-Storing $sleutel ('Geen clip van je spraakcommando om ' + $begin.ToString('HH:mm') + ': de opname liep nog maar net.' + $waar) ''
                Remove-Item -LiteralPath $f.FullName -Force; continue
            }
            $stuk = @($van, $eind); $bron = $opname.FullName
        }
        $stream = $(if ($opname) { $opname.BaseName } else { '' })
        $regels = @(Spraak-Regels $hulpData)
        $naam = Spraak-Naam $stream $begin $regels @($aiMap)
        $doelMap = $(if ($naam -like 'Kliplab *') { $aiMap } else { $f9Map })
        $doel = Join-Path $doelMap ($naam + '.mp4'); $tijdelijk = Join-Path $map ($naam + '.bezig.mp4')
        $duur = [double]$stuk[1] - [double]$stuk[0]
        Zeg ('Spraakcommando van ' + $begin.ToString('HH:mm') + ': clip van ' + [Math]::Round($duur) + ' seconden maken...')
        $codeer = $(if ($bron -eq $replay) { @('-c', 'copy') } else { @('-c:v', 'libx264', '-preset', 'veryfast', '-crf', '21', '-maxrate', '14M', '-bufsize', '28M', '-c:a', 'aac', '-b:a', '192k') })
        $alles = @('-hide_banner', '-loglevel', 'error', '-y', '-ss', ([double]$stuk[0]).ToString('0.###', $inv), '-i', $bron, '-t', $duur.ToString('0.###', $inv), '-map', '0:v:0', '-map', $geluidMap) + $codeer + @('-movflags', '+faststart', $tijdelijk)
        & $ffmpeg @alles
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $tijdelijk) -or (Get-Duur $tijdelijk) -lt 5) {
            Remove-Item -LiteralPath $tijdelijk -Force -ErrorAction SilentlyContinue
            # Drie keer mislukt: de replay loslaten. Hij gaat dan naar de F9-clips, met alles wat er op staat.
            if ($bron -eq $replay -and $pogingen.ContainsKey($sleutel) -and $pogingen[$sleutel].N -ge 2) {
                Zeg 'Dat lukte weer niet. De hele replay gaat naar je F9-clips.'
                Zet-Gelukt $sleutel
                Meld-Storing $sleutel ('De clip van je spraakcommando om ' + $begin.ToString('HH:mm') + ' kon niet geknipt worden. De hele replay staat bij je F9-clips.') ''
                Remove-Item -LiteralPath $f.FullName -Force; continue
            }
            Zeg 'Dat lukte niet. Ik probeer het later opnieuw.'
            Zet-Mislukking $sleutel ('De clip van je spraakcommando om ' + $begin.ToString('HH:mm') + ' kon niet geknipt worden.') $f.FullName
            continue
        }
        if ($stream -and $naam -like 'Kliplab *') {
            # Zelfde regel als in een kniplijst: begin in de opname, lengte, naam, soort, waar het moment zit, score.
            $start = [Math]::Max(0.0, [double]$o.opname_sec - $SpraakVoor - $duur)
            $r = (@($start.ToString('0.0', $inv), $duur.ToString('0.0', $inv), ($naam + '.mp4'), 'spraakcommando', ([Math]::Max(0.0, $duur - 20)).ToString('0.0', $inv), ([Math]::Max(1.0, $duur - 2)).ToString('0.0', $inv), '1.000') -join ';')
            [IO.File]::AppendAllText((Spraak-MomentenPad $hulpData), $r + "`r`n")
        }
        Move-Item -LiteralPath $tijdelijk -Destination $doel -Force
        Remove-Item -LiteralPath $f.FullName -Force
        # Deze replay liet Kliplab zelf bewaren, alleen voor deze clip. Blijft hij staan, dan komt er nog een clip van.
        # (Ook als hij te kort was en de clip uit de opname komt: het staat daar allemaal in.)
        if ($replay) { Remove-Item -LiteralPath $replay -Force -ErrorAction SilentlyContinue }
        Zet-Gelukt $sleutel
        Zeg ('Klaar: ' + $naam + '. De staande versie volgt.')
    }
}

# Luistert er iets naar je spraakcommando? Zo niet, en OBS staat open: starten. Het stopt zelf als OBS dichtgaat of het
# vinkje uitgaat. De eerste keer worden de onderdelen opgehaald.
$script:spraakVolgende = Get-Date; $script:spraakPoging = 0; $script:spraakFoutSinds = $null
$script:spraakProces = $null         # het programma dat luistert
$script:spraakStil = $null           # sinds wanneer dat draait zonder een teken te geven
$script:spraakStuk = 0               # zo vaak stopte het zonder te zeggen waarom
$script:spraakHersteld = $false      # de onderdelen al een keer opnieuw opgehaald?
function Volg-Spraak {
    if (-not (Spraak-Aan $chatCfgPad)) { Storing-Weg $hulpData 'spraak'; return }
    if ((Get-Date) -lt $script:spraakVolgende) { return }
    if (-not (Python-Klaar)) { return }
    if (-not (Spraak-Klaar)) {
        Zeg 'Spraakcommando: onderdelen ophalen (ongeveer 55 MB)...'
        $fout = Installeer-Spraak $script:python
        if ($fout) {
            $script:spraakPoging++; $script:spraakVolgende = (Get-Date).AddMinutes((Poging-Minuten $script:spraakPoging))
            Zeg ('Spraakcommando: dat lukte niet (' + $fout + ').')
            Storing-Zet $hulpData 'spraak' ('Het spraakcommando werkt nog niet: ' + $fout + '. Kliplab probeert het later opnieuw.')
            return
        }
        $script:spraakPoging = 0; Storing-Weg $hulpData 'spraak'; Zeg 'Spraakcommando: klaar voor gebruik.'
    }
    $code = 0; $loopt = $false
    if ($script:spraakProces) {
        if ($script:spraakProces.HasExited) { $code = [int]$script:spraakProces.ExitCode; $script:spraakProces = $null } else { $loopt = $true }
    }
    if (-not (Obs-Draait)) { $script:spraakFoutSinds = $null; $script:spraakStil = $null; return }
    $s = Spraak-Status $hulpData
    # Gestopt met een foutcode, maar zonder reden: dan zag niemand dat het spraakcommando niet werkte.
    $stuk = ($code -eq 5)
    if ($code -ne 0 -and -not ($s -and ($s.NetFout -or (@(2, 3, 4, 5) -contains $code -and [string]$s.toestand -eq 'fout')))) {
        $script:spraakStuk++; if ($script:spraakStuk -ge 2) { $stuk = $true }
        Zeg ('Spraakcommando: het luisteren stopte onverwacht (code ' + $code + ').')
        Spraak-ZetFout $hulpData 'Het luisteren stopte onverwacht.'; $s = Spraak-Status $hulpData
    }
    # Ligt het aan de onderdelen (Python bijgewerkt, bestand weg of kapot), dan een keer opnieuw ophalen.
    if ($stuk -and -not $script:spraakHersteld) {
        $script:spraakHersteld = $true; $script:spraakStuk = 0
        Zeg 'Spraakcommando: de onderdelen werken niet. Kliplab haalt ze opnieuw op.'
        Remove-Item -LiteralPath (Spraak-KlaarPad) -Force -ErrorAction SilentlyContinue
        return
    }
    # Draait het nog, maar geeft het al 3 minuten geen teken (een microfoon die blijft hangen)? Stoppen en opnieuw beginnen.
    if ($loopt -and -not ($s -and $s.Leeft)) {
        if (-not $script:spraakStil) { $script:spraakStil = Get-Date }
        if (((Get-Date) - $script:spraakStil).TotalMinutes -lt 3) { return }
        try { $script:spraakProces.Kill(); [void]$script:spraakProces.WaitForExit(5000) } catch { }
        $script:spraakProces = $null
        Zeg 'Spraakcommando: het luisteren liep vast. Kliplab begint opnieuw.'
        Spraak-ZetFout $hulpData 'Het luisteren loopt vast, misschien door een microfoon die niet reageert.'; $s = Spraak-Status $hulpData
    }
    $script:spraakStil = $null
    # Werkt het luisteren niet, dan merk je dat pas als er geen clip komt. Daarom na 2 minuten een melding.
    if ($s -and $s.NetFout) {
        if (-not $script:spraakFoutSinds) { $script:spraakFoutSinds = Get-Date }
        elseif (((Get-Date) - $script:spraakFoutSinds).TotalMinutes -ge 2) { Storing-Zet $hulpData 'spraak' ('Het spraakcommando werkt nu niet. ' + [string]$s.tekst) }
    } elseif ($s -and $s.Leeft) { $script:spraakFoutSinds = $null; Storing-Weg $hulpData 'spraak' }
    if ($s -and $s.Leeft) { return }
    $map = Spraak-Map $hulpData; New-Item -ItemType Directory -Force -Path $map | Out-Null
    $a = '-E -P "{0}" --lib "{1}" --model "{2}" --map "{3}" --instellingen "{4}" --obs "{5}"' -f (Join-Path $PSScriptRoot 'spraak.py'), (Join-Path $KliplabSpraakLib 'lib'), (Join-Path $KliplabSpraakLib 'model'), $map, $chatCfgPad, (Obs-WebsocketBestand)
    $p = Start-Process -FilePath $script:python -ArgumentList $a -WindowStyle Hidden -PassThru
    $null = $p.Handle                # anders is de foutcode straks niet te lezen
    $script:spraakProces = $p
    # Iets boven gewoon: het is heel weinig werk, maar het moet wel doorgaan als een game alles vraagt.
    try { $p.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::AboveNormal } catch { }
}

function Sorteer-Clips {
    $clips = Get-ChildItem -LiteralPath $videos -File |
        Where-Object { $_.Name -match '^Replay .+\.mp4$' }   # OBS-replays houden hun OBS-naam ("Replay ...")
    # Wacht er nog een spraakcommando op deze replay, dan blijft hij staan: anders komt er een clip met het commando erin.
    $bezet = @(Spraak-Replays $hulpData)
    foreach ($c in $clips) {
        if ($bezet -contains $c.Name) { continue }
        if ($c.LastWriteTime -gt (Get-Date).AddMinutes(-2)) { continue }    # wordt nog geschreven
        if ($c.Name -match ' moment \d{2}\.mp4$') { $map = $aiMap; $soort = 'AI-clips' } else { $map = $f9Map; $soort = 'F9-clips' }
        $doel = Join-Path $map $c.Name
        if (Test-Path -LiteralPath $doel) { continue }                      # nooit iets overschrijven
        try {
            Move-Item -LiteralPath $c.FullName -Destination $doel -ErrorAction Stop
            Zeg ('Verplaatst naar ' + $soort + ': ' + (Split-Path -Leaf $doel))
        } catch {
            if (-not $gemeld.ContainsKey('verplaats ' + $c.Name)) {
                $gemeld['verplaats ' + $c.Name] = $true
                Zeg ('Verplaatsen lukt nu niet: ' + $c.Name + ' (' + $_.Exception.Message + ')')
            }
        }
    }
}

function Python-Klaar {
    if ($script:pyKlaar) { return $true }
    if ((Get-Date) -lt $script:pyVolgende) { return $false }       # niet vaker dan elke 10 minuten opnieuw kijken
    $script:pyVolgende = (Get-Date).AddMinutes(10)
    foreach ($kand in (Python-Kandidaten)) {
        try {
            $pr = Start-Process -FilePath $kand -ArgumentList '-E -P -c "import faster_whisper.vad, numpy"' -WindowStyle Hidden -Wait -PassThru -ErrorAction Stop
            if ($pr.ExitCode -eq 0) {
                $script:python = $kand; $script:pyKlaar = $true
                Zeg ('Momenten-zoeker klaar (' + $kand + ').')
                return $true
            }
        } catch { }
    }
    if (-not $gemeld.ContainsKey('python')) {
        $gemeld['python'] = $true
        Zeg 'De momenten-zoeker is nog niet geïnstalleerd. Open Kliplab > Aan de slag en klik bij Onderdelen op Installeren.'
    }
    return $false
}

# Start een programma en wacht tot het klaar is. Dat duurt soms lang: intussen kijkt Kliplab gewoon door of je live bent, en
# met lage prioriteit hebben je game en je stream er geen last van. Geeft Code (-1 = niet gestart of gestopt), Uit en Fout.
function Draai-Programma([string]$exe, [string]$arg, [double]$maxMin, [int]$stapSec = 15) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exe; $psi.Arguments = $arg; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    try { $p = [System.Diagnostics.Process]::Start($psi) } catch { return [pscustomobject]@{ Code = -1; Uit = ''; Fout = $_.Exception.GetBaseException().Message } }
    try { $p.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch { }
    $uit = $p.StandardOutput.ReadToEndAsync(); $fout = $p.StandardError.ReadToEndAsync()
    $eind = (Get-Date).AddMinutes($maxMin)
    while (-not $p.WaitForExit($stapSec * 1000)) {
        if ((Get-Date) -ge $eind) {
            try { $p.Kill(); [void]$p.WaitForExit(10000) } catch { }      # eerst echt weg, anders is zijn bestand nog bezet
            return [pscustomobject]@{ Code = -1; Uit = ''; Fout = ('gestopt: duurde langer dan ' + $maxMin + ' minuten') }
        }
        $null = Kijk-Live
    }
    $p.WaitForExit()
    return [pscustomobject]@{ Code = $p.ExitCode; Uit = [string]$uit.Result; Fout = [string]$fout.Result }
}

# ffmpeg op dezelfde manier. Aanhalingstekens alleen waar het nodig is (zelfde regels als Q in maak-staand.ps1).
function Draai-Ffmpeg([string[]]$argumenten, [double]$maxMin = 180) {
    $a = @('-nostdin') + $argumenten | ForEach-Object {
        if ($_ -eq '') { '""' } elseif ($_ -notmatch '[\s"]') { $_ } else { '"' + (($_ -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"' }
    }
    return (Draai-Programma $ffmpeg ($a -join ' ') $maxMin)
}

# De momenten-zoeker. Geeft Uit (de JSON of $null) en Fout (waarom niet).
function Draai-Zoeker([string]$arg, [double]$maxMin, [int]$stapSec = 15) {
    $r = Draai-Programma $script:python $arg $maxMin $stapSec
    if ($r.Code -eq -1) { return [pscustomobject]@{ Uit = $null; Fout = $r.Fout } }
    $j = $null
    if ($r.Code -eq 0) { try { $j = $r.Uit | ConvertFrom-Json } catch { $j = $null } }
    $laatste = [string](@($r.Fout.Trim() -split "`n")[-1]).Trim()
    if (-not $j -and -not $laatste) { $laatste = 'de zoeker stopte zonder melding (code ' + $r.Code + ')' }
    return [pscustomobject]@{ Uit = $j; Fout = $laatste }
}

$script:luisterLuktNiet = $false
function Zoek-Momenten {
    # Zoekt zelf de leukste momenten in nieuwe streams en schrijft de kniplijst. Alles op deze pc.
    $nieuw = @(Get-ChildItem -LiteralPath $geluid -File -Filter '*.m4a' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike '*.bezig.m4a' -and (Mag-Nu ('zoek:' + $_.BaseName)) } |
        Where-Object { -not (Test-Path -LiteralPath (Join-Path $knippen ($_.BaseName + '.txt'))) -and
                       -not (Test-Path -LiteralPath (Join-Path $knippen ($_.BaseName + '.gedaan.txt'))) } |
        Sort-Object Name)
    if ($nieuw.Count -eq 0) { return }
    if (-not (Test-Path -LiteralPath $zoekScript)) { return }
    if (-not (Python-Klaar)) { return }
    $ffDir = Split-Path -Parent $ffmpeg
    if (($env:PATH -split ';') -notcontains $ffDir) { $env:PATH = $ffDir + ';' + $env:PATH }
    foreach ($g in $nieuw) {
        $naam = $g.BaseName
        $zwart = Join-Path $geluid ($naam + '.zwart.txt')
        $hud   = Join-Path $geluid ($naam + '.hud.mp4')
        $arg = '-E -P "' + $zoekScript + '" "' + $g.FullName + '"'
        $beeld = $true
        if (Test-Path -LiteralPath $zwart) { $arg += ' --zwart "' + $zwart + '"' } else { $beeld = $false }
        if (Test-Path -LiteralPath $hud)   { $arg += ' --hud "' + $hud + '"' } else { $beeld = $false }
        $arg += ' --top 10'
        # Ook luisteren wat er geroepen wordt (hoogstens een kwartier extra). In instellingen.json uit te zetten met
        # MomentenLuisteren = false.
        $luister = (-not $script:luisterLuktNiet -and -not ($cfg -and $cfg.PSObject.Properties.Name -contains 'MomentenLuisteren' -and $cfg.MomentenLuisteren -eq $false))
        # Wat bij jouw kijkers meer weergaven haalt, krijgt meer plek (geleerd.json, zie leren.ps1).
        $vk = ''
        try { $vk = Leer-Voorkeur (Get-Content -LiteralPath (Join-Path (Join-Path $env:APPDATA 'Kliplab') 'geleerd.json') -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json).slim } catch { }
        if ($vk) { $arg += ' --voorkeur "' + $vk + '"'; Zeg ('Geleerd van je weergaven: ' + $vk + '.') }
        Zeg ('Momenten zoeken in ' + $naam + '... (dit duurt een paar minuten' + $(if ($luister) { ', met luisteren erbij hoogstens een kwartier langer' } else { '' }) + ')')
        $r = Draai-Zoeker ($arg + $(if ($luister) { ' --luister' } else { '' })) $(if ($luister) { 60 } else { 120 })
        # Loopt het vast of stopt het ermee terwijl er geluisterd wordt (te weinig geheugen, downloaden blijft hangen), dan
        # meteen nog een keer zonder luisteren: anders kwamen er van die stream helemaal geen clips.
        if (-not $r.Uit -and $luister) {
            Zeg ('Zoeken met luisteren naar uitroepen lukte niet (' + $r.Fout + '). Kliplab zoekt nu op het geluid alleen.')
            $r = Draai-Zoeker $arg 120
            if ($r.Uit) { $script:luisterLuktNiet = $true }      # tot de clip-hulp opnieuw start niet meer proberen
        }
        $j = $r.Uit
        if (-not $j) {
            Zeg ('Momenten zoeken is mislukt bij ' + $naam + '. ' + $r.Fout)
            Zet-Mislukking ('zoek:' + $naam) ('Geen clips uit de stream ' + $naam + ': het zoeken naar leuke momenten lukt niet. Helpt het niet vanzelf, installeer dan de onderdelen opnieuw via Instellingen > Onderhoud.') $g.FullName
            continue
        }
        $regels = @()
        $spraak = 100.0
        if ($j.spraak_procent -ne $null) { $spraak = [double]$j.spraak_procent }
        $ms = @()
        if ($j.momenten) { $ms = @($j.momenten | Sort-Object { [double]$_.start }) }
        # Riep je bij dit moment zelf "Kliplab, clip dat", dan is die clip er al.
        $sr = @(Spraak-Regels $hulpData); $gevonden = $ms.Count
        if ($sr.Count) { $ms = @($ms | Where-Object { -not (Spraak-Dubbel $sr $naam ([double]$_.moment_begin) ([double]$_.moment_eind)) }) }
        if (-not $j.fout -and $gevonden -gt 0 -and $ms.Count -eq 0) {
            $regels = @('# alle momenten zijn al clips van je spraakcommando')
            Zeg ('Alle momenten in ' + $naam + ' had je zelf al geclipt met je stem.')
        } elseif ($j.fout -or $spraak -lt 3 -or $ms.Count -eq 0) {
            $regels = @('# geen momenten gevonden')
            # Zonder stemmen is er iets met de microfoon. Zijn er wel stemmen, dan was er gewoon geen moment dat eruit sprong.
            $waarom = $(if ($j.fout -or $spraak -lt 3) { 'Er zijn bijna geen stemmen te horen. Kijk in OBS of je microfoon wordt opgenomen.' } else { 'Er sprong geen moment uit.' })
            Zeg ('Geen momenten gevonden in ' + $naam + '. ' + $waarom)
            Meld-Storing ('leeg:' + $naam) ('Geen clips uit de stream ' + $naam + '. ' + $waarom) $g.FullName
        } else {
            $i = 1
            foreach ($m in $ms) {
                $duur = [math]::Min([double]$m.duur, 180.0)
                # Na de naam: soort moment, waar het moment in de clip zit (seconden) en de score van de zoeker.
                # (Het knippen gebruikt alleen de eerste drie; de staande clips gebruiken de rest voor de sterke start.)
                $van = [math]::Max(0.0, [double]$m.moment_begin - [double]$m.start)
                $tot = [math]::Max($van, [double]$m.moment_eind - [double]$m.start)
                $soortM = ([string]$m.soort -replace '[^A-Za-z ]', '').Trim()
                $regels += (([double]$m.start).ToString('0.0', $inv) + ';' + $duur.ToString('0.0', $inv) + ';Kliplab ' + $naam + ' moment ' + $i.ToString('00') + '.mp4' +
                    ';' + $soortM + ';' + $van.ToString('0.0', $inv) + ';' + $tot.ToString('0.0', $inv) + ';' + ([double]$m.score).ToString('0.000', $inv))
                $i++
            }
            $extra = ''
            if (-not $beeld) { $extra = ' (alleen op geluid gezocht, beeld ontbrak)' }
            $roepers = @($ms | Where-Object { $_.uitroepen -and @($_.uitroepen).Count }).Count
            if ([int]$j.geluisterd -gt 0) { $extra += (' (' + [string][int]$j.geluisterd + ' stukken beluisterd, in ' + $roepers + ' gekozen momenten wordt iets geroepen)') }
            elseif ($j.luister_fout) { Zeg ('Luisteren naar uitroepen lukte niet, gekozen op geluid: ' + [string]$j.luister_fout) }
            Zeg ([string]$ms.Count + ' momenten gevonden in ' + $naam + $extra + '. Ze worden nu geknipt.')
        }
        $lijst = Join-Path $knippen ($naam + '.txt')
        $tijdelijk = $lijst + '.bezig'
        Set-Content -LiteralPath $tijdelijk -Value $regels -Encoding ASCII
        Move-Item -LiteralPath $tijdelijk -Destination $lijst -Force
        Zet-Gelukt ('zoek:' + $naam)
    }
}

# Je bent live: de chat van je kanaal meelezen (chat-luisteraar.ps1), zodat een clip waarin je op de chat reageert
# dat bericht in beeld krijgt. Elke 5 minuten een teken dat je nog live bent. Is de clip-hulp langer bezig, dan kijkt het
# meelezen zelf of je nog live bent; ben je dat niet, dan stopt het vanzelf.
$chatCfgPad = Join-Path $env:APPDATA 'Kliplab\instellingen.json'
$script:chatGemeld = $false
function Volg-Chat {
    $k = Chat-Kanaal $twitchKanaal
    if (-not $k -or -not (Chat-Aan $chatCfgPad)) { return }
    $map = Chat-Map $hulpData
    New-Item -ItemType Directory -Force -Path $map | Out-Null
    [IO.File]::WriteAllText((Chat-HartslagPad $map), (Get-Date).ToString('yyyy-MM-dd HH:mm:ss', $inv))
    $draait = $false
    try { $m = $null; $draait = [System.Threading.Mutex]::TryOpenExisting('Local\Kliplab-Chat', [ref]$m); if ($m) { $m.Dispose() } } catch { }
    if ($draait) { return }
    $ls = Join-Path $PSScriptRoot 'chat-luisteraar.ps1'
    if (-not (Test-Path -LiteralPath $ls)) { return }
    Start-Process -FilePath 'powershell.exe' -ArgumentList ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Kanaal "{1}" -Map "{2}" -HulpPid {3} -Opnames "{4}" -Instellingen "{5}" -KliplabServer "{6}"' -f $ls, $k, $map, $PID, ([string]$videos).TrimEnd('\'), $chatCfgPad, $kliplabServer) -WindowStyle Hidden
    if (-not $script:chatGemeld) { $script:chatGemeld = $true; Zeg 'Chat: ik lees de chat van je stream mee, voor clips waarin je op een bericht reageert.' }
}

# Elke minuut, ook als je niet streamt: het vinkje uitgezet, dan stopt het meelezen meteen. En een keer per dag gaan
# berichten ouder dan 30 dagen weg, ook als je niet meer live gaat of de chat-hook uit staat.
$script:chatOpruimen = Get-Date
function Bewaak-Chat {
    $map = Chat-Map $hulpData
    if (-not (Test-Path -LiteralPath $map)) { return }
    if (-not (Chat-Aan $chatCfgPad)) { Chat-Stop $map }
    if ((Get-Date) -ge $script:chatOpruimen) { $script:chatOpruimen = (Get-Date).AddDays(1); Chat-Opruimen $map }
}

function Volg-Twitch {
    # Tijdens het opnemen: elke 5 minuten de Twitch-categorie bewaren, zodat clips vanzelf de juiste game krijgen.
    if ((Get-Date) -lt $script:twitchVolgende -or -not $twitchKanaal) { return }
    if (-not (Chat-Opname $videos)) { $script:twitchVolgende = (Get-Date).AddMinutes(1); return }
    $script:twitchVolgende = (Get-Date).AddMinutes(5)
    $g = Kliplab-VolgTwitch $hulpData $kliplabServer $twitchKanaal
    if ($g) { try { Volg-Chat } catch { Zeg ('Fout bij het meelezen van de chat: ' + $_.Exception.Message) } }
    $s = $(if ($null -eq $g) { 'Twitch: game ophalen lukt nu niet.' } elseif (-not $g) { 'Twitch: je bent niet live.' } else { 'Twitch: je speelt ' + $g + '.' })
    if ($s -ne $script:laatsteTwitch) { $script:laatsteTwitch = $s; Zeg $s }
}

# Tussen de stappen door kijken of je live bent: het geluid uit een lange opname halen of clips maken duurt soms lang, en
# dan begon het meelezen van de chat pas als alles klaar was. Volg-Twitch kijkt zelf hooguit een keer per minuut.
function Kijk-Live {
    try { Volg-Twitch } catch { Zeg ('Fout bij Twitch: ' + $_.Exception.Message) }
    try { Volg-Spraak } catch { Zeg ('Fout bij het spraakcommando: ' + $_.Exception.Message) }
}

# Clips keuren op je telefoon: keuzes ophalen, nieuwe clips sturen (zie telefoon.ps1). Alleen als het aan staat.
$script:laatsteTelefoon = ''
function Volg-Telefoon {
    $cfgMap = Join-Path $env:APPDATA 'Kliplab'
    # Melding op de telefoon (ntfy, als die is ingesteld) met een tik naar de app.
    $melding = {
        param([int]$aantal)
        $pc = Join-Path (Kliplab-Gegevensmap 'Posten' 'ClipPoster') 'config.json'
        $topic = ''; try { $topic = [string]((Get-Content -LiteralPath $pc -Raw -Encoding UTF8 | ConvertFrom-Json).NtfyTopic) } catch { }
        if (-not $topic) { return }
        # Het adres van de app zoals de server het noemt (eigen domein): daar ben je op je telefoon al ingelogd.
        $app = $kliplabServer + '/app'
        try { $u = [string](Invoke-RestMethod -TimeoutSec 8 -Uri ($kliplabServer + '/app/qr')).url; if ($u -match '^https://') { $app = $u } } catch { }
        $tekst = $(if ($aantal -eq 1) { '1 nieuwe clip staat klaar om te keuren.' } else { [string]$aantal + ' nieuwe clips staan klaar om te keuren.' })
        Invoke-RestMethod -TimeoutSec 15 -Method Post -Uri ('https://ntfy.sh/' + $topic) -Body ([Text.Encoding]::UTF8.GetBytes($tekst)) `
            -Headers @{ Title = 'Kliplab: clips keuren'; Tags = 'clapper'; Click = $app } -ContentType 'text/plain; charset=utf-8' | Out-Null
    }
    $s = Telefoon-Sync -CfgMap $cfgMap -SocialsMap $socialsMap -HulpMap $hulpData -Server $kliplabServer -Ffmpeg $ffmpeg -Melding $melding -Gepost (GameHerkenning-Gepost '')
    # Dezelfde melding (bijv. "log opnieuw in") niet elke minuut in het logboek.
    if ($s -and $s -ne $script:laatsteTelefoon) { Zeg $s }
    $script:laatsteTelefoon = $s
}

# Verhaal op Instagram als je gaat streamen (zie verhaal.ps1). Op het gekozen tijdstip zet Kliplab er zelf een op
# Instagram (via ClipPoster.ps1 -Verhaal, daar staat de koppeling); ga je live, dan gaat het plaatje naar je telefoon.
# Staat uit tot je het aanzet bij Instellingen > Koppelingen > Verhaal op Instagram.
function Volg-Verhaal {
    $cfgMap = Join-Path $env:APPDATA 'Kliplab'
    $storing = { param([string]$sleutel, [string]$tekst) if ($tekst) { Storing-Zet $hulpData $sleutel $tekst } else { Storing-Weg $hulpData $sleutel } }
    if (-not (Verhaal-Lees $cfgMap).Aan) { foreach ($k in 'vooraf', 'live', 'basis') { & $storing ('verhaal:' + $k) '' }; return }
    $topic = ''
    try { $topic = [string]((Get-Content -LiteralPath (Join-Path (Kliplab-Gegevensmap 'Posten' 'ClipPoster') 'config.json') -Raw -Encoding UTF8 | ConvertFrom-Json).NtfyTopic) } catch { }
    $poster = Join-Path $PSScriptRoot 'ClipPoster.ps1'
    $plaats = {
        param([string]$mp4)
        $uitslag = $mp4 + '.uitslag.txt'
        Remove-Item -LiteralPath $uitslag -Force -ErrorAction SilentlyContinue
        $p = Start-Process -FilePath 'powershell.exe' -ArgumentList ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Verhaal "{1}"' -f $poster, $mp4) -WindowStyle Hidden -PassThru
        if (-not $p.WaitForExit(480000)) { try { $p.Kill() } catch { }; return 'FOUT|plaatsen duurde langer dan 8 minuten' }
        $uit = 'FOUT|het post-onderdeel gaf geen uitslag (kijk in het logboek van Posten)'
        try { if (Test-Path -LiteralPath $uitslag) { $uit = ([IO.File]::ReadAllText($uitslag)).Trim() } } catch { }
        Remove-Item -LiteralPath $uitslag -Force -ErrorAction SilentlyContinue
        return $uit
    }
    $stuur = { param([string]$jpg, [string]$titel, [string]$tekst) return (Verhaal-StuurTelefoon $topic $jpg $titel $tekst) }
    $isLive = { return (Verhaal-IsLive $kliplabServer $twitchKanaal) }
    $opname = [bool]@(Get-ChildItem -LiteralPath $videos -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}\.(mp4|mkv|mov|flv|ts)$' -and $_.LastWriteTime -gt (Get-Date).AddMinutes(-3) }).Count
    $s = Verhaal-Ronde -CfgMap $cfgMap -SocialsMap $socialsMap -ClipMappen @($aiMap, $f9Map) -Kanaal $twitchKanaal -Ffmpeg $ffmpeg -Ffprobe $ffprobe `
        -Plaats $plaats -Stuur $stuur -IsLive $isLive -Storing $storing -Opname $opname
    if ($s) { Zeg $s }
}

# Een nieuwe Kliplab? Het venster vraagt het bij de start, maar vaak draait alleen de clip-hulp (met Windows mee).
# Die werkt Kliplab dan zelf bij, op een moment dat je er geen last van hebt (zie Mag-VanzelfBijwerken in bijwerken.ps1).
# Staat dat uit, of lukt het 3 keer niet, dan komt er een melding op je telefoon en een regel in het logboek.
$script:updateLaatst = [datetime]::MinValue; $script:updateMislukt = $false
$script:updateWacht = $null; $script:updateWachtTijd = [datetime]::MinValue; $script:updateWaarom = ''
$vanzelfStand = Join-Path (Join-Path $env:APPDATA 'Kliplab') 'update-vanzelf.txt'
$updateWachtPad = Join-Path (Join-Path $env:APPDATA 'Kliplab') 'update-wacht.txt'
$script:updateWachtBegin = [datetime]::MinValue
# Bijwerken moet wachten. Duurt dat langer dan een dag, dan staat het op Overzicht en krijg je een keer een melding.
function Zet-UpdateWacht([string]$versie, [string]$waarom) {
    $nu = Get-Date
    if ($script:updateWachtBegin -eq [datetime]::MinValue) { $script:updateWachtBegin = $nu }
    $sinds = Lees-WachtSinds $(try { if (Test-Path -LiteralPath $updateWachtPad) { [IO.File]::ReadAllText($updateWachtPad) } else { '' } } catch { '' })
    if ($sinds -eq [datetime]::MinValue) { try { [IO.File]::WriteAllText($updateWachtPad, $nu.ToString('yyyy-MM-dd HH:mm', $inv)) } catch { }; return }
    if (Is-WachtTeLang $sinds ($nu - $script:updateWachtBegin).TotalMinutes $nu) { Storing-Zet $hulpData 'bijwerken' (Get-WachtTekst $versie $sinds $waarom) }
}
# Bijwerken wacht niet meer: het begint nu, je bent al bij, of het vinkje staat uit.
function Wis-UpdateWacht {
    $script:updateWachtBegin = [datetime]::MinValue
    try { if (Test-Path -LiteralPath $updateWachtPad) { Remove-Item -LiteralPath $updateWachtPad -Force } } catch { }
    Storing-Weg $hulpData 'bijwerken'
}
function Stuur-UpdateMelding([string]$titel, [string]$tekst) {
    $topic = ''
    try { $topic = [string]((Get-Content -LiteralPath (Join-Path (Kliplab-Gegevensmap 'Posten' 'ClipPoster') 'config.json') -Raw -Encoding UTF8 | ConvertFrom-Json).NtfyTopic) } catch { }
    if (-not $topic) { return }
    Invoke-RestMethod -TimeoutSec 15 -Method Post -Uri ('https://ntfy.sh/' + $topic) -Body ([Text.Encoding]::UTF8.GetBytes($tekst)) `
        -Headers @{ Title = $titel; Tags = 'arrow_up' } -ContentType 'text/plain; charset=utf-8' | Out-Null
}
# Staat vanzelf bijwerken aan? (Instellingen > Deze pc. Elke keer opnieuw gelezen: het vinkje werkt dan meteen.)
function Vanzelf-Aan {
    try { $j = Get-Content -LiteralPath (Join-Path $env:APPDATA 'Kliplab\instellingen.json') -Raw -Encoding UTF8 | ConvertFrom-Json; if ($j.PSObject.Properties.Name -contains 'VanzelfBijwerken' -and $j.VanzelfBijwerken -eq $false) { return $false } } catch { }
    return $true
}
# Wat er nu op de pc gebeurt, voor Mag-VanzelfBijwerken.
function Kliplab-Toestand {
    $venster = $false; $m = $null
    try { if ([System.Threading.Mutex]::TryOpenExisting('Local\Kliplab-venster', [ref]$m)) { $m.Dispose(); $venster = $true } } catch { }
    $obs = [bool]@(Get-Process -Name 'obs64', 'obs32', 'obs' -ErrorAction SilentlyContinue).Count
    $opname = [bool]@(Get-ChildItem -LiteralPath $videos -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -match '^\.(mp4|mkv|mov|flv|ts)$' -and $_.LastWriteTime -gt (Get-Date).AddMinutes(-3) }).Count
    $live = $false
    if ($twitchKanaal) { try { $l = Verhaal-IsLive $kliplabServer $twitchKanaal; $live = [bool]($l -and $l.Live) } catch { } }
    $posten = $false; $maken = $false
    try {
        $ps = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe' OR Name='ffmpeg.exe'" -ErrorAction Stop | Where-Object { $_.ProcessId -ne $PID })
        $posten = [bool]@($ps | Where-Object { $_.CommandLine -like '*ClipPoster.ps1*' }).Count
        $maken = [bool]@($ps | Where-Object { $_.CommandLine -like '*maak-staand.ps1*' -or $_.Name -eq 'ffmpeg.exe' }).Count
    } catch { $posten = $true }      # niet te zien wat er draait: dan liever niet
    return [pscustomobject]@{ Aan = (Vanzelf-Aan); Venster = $venster; Obs = $obs; Opname = $opname; Live = $live; Posten = $posten; Maken = $maken }
}
# Bijwerken zonder dat je iets hoeft te doen. $true = de installatie is gestart (dan stopt deze clip-hulp vanzelf).
function Werk-VanzelfBij($u, [string]$huidig) {
    $waarom = Mag-VanzelfBijwerken (Kliplab-Toestand)
    if ($waarom) {
        if ($waarom -ne $script:updateWaarom) { Zeg ('Kliplab ' + $u.Versie + ' staat klaar. Bijwerken wacht even: ' + $waarom + '.') }
        $script:updateWaarom = $waarom
        Zet-UpdateWacht ([string]$u.Versie) $waarom
        return $false
    }
    $script:updateWaarom = ''
    $st = Lees-VanzelfStand $(try { [IO.File]::ReadAllText($vanzelfStand) } catch { '' })
    $poging = 1 + $(if ($st.Versie -eq [string]$u.Versie) { $st.Pogingen } else { 0 })
    try { [IO.File]::WriteAllText($vanzelfStand, (Maak-VanzelfStand ([string]$u.Versie) $poging)) } catch { }
    $script:updateWacht = $null
    Zeg ('Kliplab ' + $u.Versie + ' staat klaar (je hebt nu ' + $huidig + '). Kliplab werkt zichzelf nu bij.')
    $setup = $null
    try { $setup = Download-KliplabUpdate $u } catch { Zeg ('Vanzelf bijwerken lukte niet: ' + $_.Exception.Message); return $false }
    # Het downloaden duurt even: ben je intussen begonnen met streamen, dan niet nu.
    $waarom = Mag-VanzelfBijwerken (Kliplab-Toestand)
    if ($waarom) { Zeg ('Bijwerken uitgesteld: ' + $waarom + '.'); $script:updateWacht = $u; Zet-UpdateWacht ([string]$u.Versie) $waarom; try { [IO.File]::WriteAllText($vanzelfStand, (Maak-VanzelfStand ([string]$u.Versie) ($poging - 1) (Get-Date).AddHours(-6))) } catch { }; return $false }
    Wis-UpdateWacht
    try { Start-StilleInstallatie $setup } catch { Zeg ('Vanzelf bijwerken lukte niet: ' + $_.Exception.Message); return $false }
    # De installatie stopt deze clip-hulp en start de nieuwe. Gebeurt dat niet binnen 10 minuten, dan gewoon doorwerken.
    for ($i = 0; $i -lt 120; $i++) { Start-Sleep -Seconds 5 }
    Zeg 'Vanzelf bijwerken lukte niet: de installatie was na 10 minuten niet klaar. Kliplab probeert het later nog een keer.'
    return $false
}
# Bij de start: is Kliplab net vanzelf bijgewerkt, dan dat een keer zeggen (logboek en telefoon).
function Meld-Bijgewerkt {
    $nu = Lees-KliplabVersie $PSScriptRoot
    $vorige = ''; try { if (Test-Path -LiteralPath $vanzelfStand) { $vorige = [IO.File]::ReadAllText($vanzelfStand) } } catch { }
    if (-not (Is-NetBijgewerkt $vorige $nu)) { return }
    try { [IO.File]::WriteAllText($vanzelfStand, (Maak-VanzelfStand $nu (Lees-VanzelfStand $vorige).Pogingen (Get-Date) $true)) } catch { }
    $tekst = 'Kliplab is vanzelf bijgewerkt naar ' + $nu + '. Je hoeft niets te doen.'
    Zeg $tekst
    Stuur-UpdateMelding 'Kliplab: bijgewerkt' $tekst
}
function Volg-Update {
    if ($env:KLIPLAB_GEEN_UPDATECHECK) { return }
    $nu = Lees-KliplabVersie $PSScriptRoot
    if (-not $nu) { return }
    # Stond er al een nieuwe versie klaar die moest wachten (stream, opname, posten)? Dan elke 10 minuten opnieuw kijken
    # of het nu kan, zonder GitHub opnieuw te vragen.
    if ($script:updateWacht -and ((Get-Date) - $script:updateWachtTijd).TotalMinutes -ge 10) {
        $script:updateWachtTijd = Get-Date
        if (Vanzelf-Aan) { [void](Werk-VanzelfBij $script:updateWacht $nu) } else { $script:updateWacht = $null; Wis-UpdateWacht }
    }
    if (-not (Is-UpdateTijd $script:updateLaatst $script:updateMislukt)) { return }
    $script:updateLaatst = Get-Date; $script:updateMislukt = $true
    $u = $null
    try { $u = Zoek-KliplabUpdate $nu } catch { return }          # geen internet: over een uur weer
    $script:updateMislukt = $false
    $script:updateWacht = $null
    if (-not $u -or -not (Vanzelf-Aan)) { Wis-UpdateWacht }
    if ($u -and (Vanzelf-Aan)) {
        $vorigeV = ''; try { if (Test-Path -LiteralPath $vanzelfStand) { $vorigeV = [IO.File]::ReadAllText($vanzelfStand) } } catch { }
        if (Moet-VanzelfProberen $u $vorigeV) {
            $script:updateWacht = $u; $script:updateWachtTijd = Get-Date
            [void](Werk-VanzelfBij $u $nu)
            return
        }
        # Net geprobeerd (minder dan 6 uur geleden) en nog geen 3 keer: nog geen melding, de volgende poging komt vanzelf.
        if ((Lees-VanzelfStand $vorigeV).Pogingen -lt $VanzelfMaxPogingen) { return }
    }
    $bestand = Join-Path (Join-Path $env:APPDATA 'Kliplab') 'update-gemeld.txt'
    $vorige = ''; try { if (Test-Path -LiteralPath $bestand) { $vorige = [IO.File]::ReadAllText($bestand) } } catch { }
    if (-not (Moet-UpdateMelden $u $vorige)) { return }
    $tekst = 'Kliplab ' + $u.Versie + ' staat klaar (je hebt nu ' + $nu + '). Open Kliplab op je pc om bij te werken.'
    Zeg $tekst
    try { [IO.File]::WriteAllText($bestand, ([string]$u.Versie + ';' + (Get-Date).ToString('yyyy-MM-dd', $inv))) } catch { }
    Stuur-UpdateMelding 'Kliplab: nieuwe versie' $tekst
}

# TikTok-clips kiezen in de telefoonapp: koos je net iets, dan meteen uitvoeren; anders elk uur de lijst bijwerken met de
# best bekeken Reels. Volg-Telefoon zet je keuzes in $script:TelefoonTikTok.
$script:tikTokVolgende = (Get-Date).AddMinutes(2); $script:tikTokGezien = @{}
function Volg-TikTok {
    if (-not (Telefoon-Lees (Join-Path $env:APPDATA 'Kliplab')).Aan -and -not (Test-Path -LiteralPath (Join-Path (Kliplab-Gegevensmap 'Posten' 'ClipPoster') 'tiktok-telefoon.json'))) { return }
    $nieuw = @($script:TelefoonTikTok | Where-Object { -not $script:tikTokGezien.ContainsKey($_) })
    # Een TikTok-versie die net klaar is (maak-staand.ps1) gaat ook meteen naar je telefoon.
    $nieuw += @(Get-ChildItem -LiteralPath (Join-Path $hulpData 'tiktok') -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match ' - (tiktok\.mp4|niet\.txt)$' } |
        ForEach-Object { $_.Name + '|' + $_.LastWriteTimeUtc.Ticks } | Where-Object { -not $script:tikTokGezien.ContainsKey($_) })
    if (-not $nieuw.Count -and (Get-Date) -lt $script:tikTokVolgende) { return }
    if (-not (Test-Path -LiteralPath (Join-Path (Kliplab-Gegevensmap 'Posten' 'ClipPoster') 'config.json'))) { return }      # posten is nog niet ingesteld
    # Loopt de vorige ronde nog (uploaden kan even duren), dan de volgende minuut.
    if ($script:tikTokProces -and -not $script:tikTokProces.HasExited) { return }
    foreach ($n in $nieuw) { $script:tikTokGezien[$n] = $true }
    $script:tikTokVolgende = (Get-Date).AddMinutes(60)
    $script:tikTokProces = Start-Process -FilePath 'powershell.exe' -ArgumentList ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -TikTokTelefoon' -f (Join-Path $PSScriptRoot 'ClipPoster.ps1')) -WindowStyle Hidden -PassThru
}

# Staat het posten stil? ClipPoster.ps1 -Bewaak kijkt dat na en stuurt hooguit een keer per dag een melding. De clip-hulp
# start hem, want als de Windows-taak zelf niet meer draait, zegt die ook niets. Pas een uur na het opstarten (of nadat de
# pc uit de slaapstand komt): dan heeft de taak eerst de kans gehad om een gemiste posttijd in te halen.
$script:bewaakVolgende = (Get-Date).AddMinutes(60); $script:bewaakRonde = Get-Date
function Volg-Stilstand {
    $nu = Get-Date
    if (($nu - $script:bewaakRonde).TotalMinutes -gt 30 -and $script:bewaakVolgende -lt $nu.AddMinutes(60)) { $script:bewaakVolgende = $nu.AddMinutes(60) }
    $script:bewaakRonde = $nu
    if ($nu -lt $script:bewaakVolgende) { return }
    $script:bewaakVolgende = $nu.AddMinutes(60)
    $poster = Join-Path $PSScriptRoot 'ClipPoster.ps1'
    $basis = Kliplab-Gegevensmap 'Posten' 'ClipPoster'
    if (-not (Test-Path -LiteralPath (Join-Path $basis 'config.json'))) { return }      # posten is nog niet ingesteld
    $kanalen = @('') + @(Get-ChildItem -LiteralPath (Join-Path $basis 'Kanalen') -Directory -ErrorAction SilentlyContinue |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'config.json') } | ForEach-Object { $_.Name })
    foreach ($k in $kanalen) {
        $a = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Bewaak' -f $poster
        if ($k) { $a += ' -Kanaal "' + $k + '"' }
        Start-Process -FilePath 'powershell.exe' -ArgumentList $a -WindowStyle Hidden
    }
}

# Loopt er iets vast (zie storingen.ps1)? Een keer een melding op je telefoon, als die is ingesteld.
$script:storingVolgende = Get-Date
function Volg-Storingen {
    Storing-Opruimen $hulpData
    if ((Get-Date) -lt $script:storingVolgende) { return }
    $st = @(Storing-Nu $hulpData); $tekst = Storing-Melding $st
    if (-not $tekst) { return }
    $script:storingVolgende = (Get-Date).AddMinutes(10)       # geen internet: over 10 minuten weer
    $topic = ''
    try { $topic = [string]((Get-Content -LiteralPath (Join-Path (Kliplab-Gegevensmap 'Posten' 'ClipPoster') 'config.json') -Raw -Encoding UTF8 | ConvertFrom-Json).NtfyTopic) } catch { }
    if (-not $topic) { return }
    Invoke-RestMethod -TimeoutSec 15 -Method Post -Uri ('https://ntfy.sh/' + $topic) -Body ([Text.Encoding]::UTF8.GetBytes($tekst)) `
        -Headers @{ Title = 'Kliplab: er lukt iets niet'; Tags = 'warning' } -ContentType 'text/plain; charset=utf-8' | Out-Null
    Storing-Gemeld $hulpData $st
}

# Zelf kijken welke game het is: de tekst in beeld lezen (game-tekst.ps1). Niet tijdens een opname, dan heeft de stream
# voorrang. Met -AlleenNieuw alleen nieuwe streams: dat gebeurt voor er staande clips van gemaakt worden, want de naam van
# de game komt ook in de hooktekst.
function Lees-Games([switch]$AlleenNieuw) {
    while ($true) {
        $bezig = @(Get-ChildItem -LiteralPath $videos -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -match '^\.(mp4|mkv|mov|flv|ts)$' } |
            Sort-Object LastWriteTime -Descending | Select-Object -First 3 | Where-Object { Wordt-Opgenomen $_ }).Count
        if ($bezig) { return }
        $k = $null
        try { $k = Kliplab-LeesVolgendeGame -Socials $socialsMap -Hulp $hulpData -OpnameMap $videos -ClipMappen @($aiMap, $f9Map) -Ffmpeg $ffmpeg -Ffprobe $ffprobe -AlleenNieuw:$AlleenNieuw -Tussen { Kijk-Live } }
        catch { Zeg ('Game herkennen lukte niet: ' + $_.Exception.Message); return }
        if (-not $k) { return }
        if ($k.Game) { Zeg ('Game herkend aan de tekst in beeld: ' + $k.Stream + ' is ' + $k.Game + ' (' + $k.Tel[$k.Game] + ' van ' + $k.Beelden + ' beelden).') }
        else { Zeg ('Game niet duidelijk aan de tekst in beeld: ' + $k.Stream + ' (' + $k.Beelden + ' beelden bekeken).') }
        if ($k.Anders) { Meld-AndereGame $k }
    }
}
# Er stond een verkeerde game bij clips die al klaarstonden: zeggen wat er veranderd is, en clips opnieuw laten maken waar
# de verkeerde naam ook in de video staat.
function Meld-AndereGame($k) {
    $cfgG = GameHerkenning-Games
    $n = Kliplab-VraagOpnieuw $hulpData @(Kliplab-VerkeerdeHook -Socials $socialsMap -Games $cfgG.Games -Stream $k.Stream -Oud $k.Anders.Oud)
    $kent = [bool]@($cfgG.Games | Where-Object { $_.Naam -eq $k.Game }).Count
    $m = 'Bij ' + $k.Anders.Aantal + ' clip(s) van de stream ' + $k.Stream + ' stond ' + $k.Anders.Oud + ', maar in beeld is het ' + $k.Game + '. ' +
        $(if ($kent) { 'Kliplab heeft de game en de hashtag verbeterd.' } else { 'De verkeerde hashtag is weg.' })
    if ($n) { $m += ' ' + $n + ' clip(s) worden opnieuw gemaakt, want daar stond de verkeerde game ook in beeld.' }
    $m += ' Klopt het niet? Kies dan zelf bij Clips > Aanpassen > Game kiezen.'
    Zeg $m
    if (-not $cfgG.Ntfy) { return }
    try {
        Invoke-RestMethod -TimeoutSec 15 -Method Post -Uri ('https://ntfy.sh/' + $cfgG.Ntfy) -Body ([Text.Encoding]::UTF8.GetBytes($m)) `
            -Headers @{ Title = 'Kliplab: andere game dan op Twitch'; Priority = 'default'; Tags = 'video_game' } -ContentType 'text/plain; charset=utf-8' | Out-Null
    } catch { }
}

function Herken-Games {
    # Clips zonder game (geen #gta6 enz. in de tekst) worden niet gepost. Kliplab vult de game per stream aan
    # (game-herkenning.ps1). Weet hij de game van een stream niet, dan een keer een melding op de telefoon.
    if ((Get-Date) -lt $script:gameVolgende) { return }
    $script:gameVolgende = (Get-Date).AddMinutes(5)
    Lees-Games
    $r = Kliplab-HerkenGames -Socials $socialsMap -Hulp $hulpData
    if (-not $r) { return }
    if ($r.Gezet) {
        $per = @($r.PerGame.Keys | Sort-Object | ForEach-Object { [string]$r.PerGame[$_] + ' ' + $_ })
        Zeg ('Game aangevuld (zelfde game als de rest van de stream): ' + ($per -join ', ') + '. Deze clips gaan nu mee in de wachtrij.')
    }
    foreach ($v in @($r.Vragen | Where-Object { -not $_.Gevraagd })) {
        # Pas vragen als de stream klaar is met knippen (anders komt er na een paar minuten weer een melding).
        if ((Get-ChildItem -LiteralPath $knippen -Filter ($v.Stream + '.txt') -File -ErrorAction SilentlyContinue)) { continue }
        $wanneer = $v.Stream
        try { $wanneer = ([datetime]::ParseExact($v.Stream, 'yyyy-MM-dd HH-mm-ss', $inv)).ToString('d MMM HH:mm', [Globalization.CultureInfo]::GetCultureInfo('nl-NL')) } catch { }
        $m = GameHerkenning-Vraag $v $wanneer ([bool]$r.Verplicht)
        Zeg $m
        if ($r.Ntfy) {
            try {
                Invoke-RestMethod -TimeoutSec 15 -Method Post -Uri ('https://ntfy.sh/' + $r.Ntfy) -Body ([Text.Encoding]::UTF8.GetBytes($m)) `
                    -Headers @{ Title = 'Kliplab: welke game?'; Priority = 'default'; Tags = 'video_game' } -ContentType 'text/plain; charset=utf-8' | Out-Null
            } catch { }
        }
        $sg = Lees-StreamGames $hulpData
        $sg.Gevraagd[$v.Stream] = (Get-Date).ToString('yyyy-MM-dd HH:mm')
        try { Bewaar-StreamGames $hulpData $sg } catch { }
    }
}

# Wanneer is dit bestand voor het laatst veranderd? (0 = het is er niet)
function Lees-Wijziging([string]$pad) { $f = Get-Item -LiteralPath $pad -ErrorAction SilentlyContinue; if ($f) { return $f.LastWriteTimeUtc.Ticks }; return 0L }

# Een staande clip maken. Dat duurt een paar minuten; intussen kijkt Kliplab door of je live bent ($tussenSec).
# maak-staand.ps1 draait in een eigen ruimte (module): hij heeft functies en variabelen met dezelfde naam als de clip-hulp
# (Zeg, $cfg, ...), en Kijk-Live moet die van de clip-hulp houden.
$script:staandRuimte = $null
function Maak-StaandeClip([string]$py, [int]$tussenSec = 15) {
    if (-not $script:staandRuimte) { $script:staandRuimte = New-Module -ScriptBlock { } }
    & $script:staandRuimte { param($s, $a) & $s @a } $staandScript @{ Ffmpeg = $ffmpeg; Ffprobe = $ffprobe; Python = $py; Max = 1; Tussendoor = { Kijk-Live }; TussenSec = $tussenSec }
}

function Toon-Status {
    # Laat in het venster zien waar het systeem op wacht (alleen als dat verandert).
    $wachtOpBot = @(Get-ChildItem -LiteralPath $geluid -File -Filter '*.m4a' |
        Where-Object { $_.Name -notlike '*.bezig.m4a' } |
        Where-Object { -not (Test-Path -LiteralPath (Join-Path $knippen ($_.BaseName + '.txt'))) -and
                       -not (Test-Path -LiteralPath (Join-Path $knippen ($_.BaseName + '.gedaan.txt'))) })
    $klaar = @(Get-ChildItem -LiteralPath $knippen -File -Filter '*.gedaan.txt')
    if ($wachtOpBot.Count -gt 0) {
        $s = 'Momenten zoeken voor: ' + (($wachtOpBot | ForEach-Object { $_.BaseName }) -join ', ') + '. Daarna knip ik ze vanzelf.'
        if (-not $script:pyKlaar) { $s += ' (Eerst: Installeer momenten-zoeker.)' }
    } else {
        $laatste = ''
        if ($klaar.Count -gt 0) { $laatste = ' Laatst geknipt: ' + (($klaar | Sort-Object Name | Select-Object -Last 1).Name -replace '\.gedaan\.txt$', '') + '.' }
        $s = 'Alles is bij (' + $klaar.Count + ' streams geknipt).' + $laatste + ' Ik wacht op een nieuwe stream.'
    }
    if ($s -ne $script:laatsteStatus) {
        $script:laatsteStatus = $s
        Write-Host ((Get-Date).ToString('HH:mm') + '  ' + $s) -ForegroundColor Cyan
    }
}

Write-Host ''
Write-Host 'Clip-hulp draait. Laat dit venster open staan (je mag het klein maken).' -ForegroundColor Green
Write-Host 'Stoppen: sluit dit venster.'
Write-Host ''
Zeg ('Gestart. ffmpeg: ' + $ffmpeg + ' - map met opnames: ' + $videos)
try { Meld-Bijgewerkt } catch { Zeg ('Fout bij de melding over bijwerken: ' + $_.Exception.Message) }
while ($true) {
    Kijk-Live
    try { Knip-Spraak; Haal-Geluid; Kijk-Live; Zoek-Momenten; Kijk-Live; Knip-Momenten; Knip-Spraak; Sorteer-Clips; Toon-Status } catch { Zeg ('Fout: ' + $_.Exception.Message) }
    Kijk-Live
    try { Lees-Games -AlleenNieuw } catch { Zeg ('Fout bij game herkennen: ' + $_.Exception.Message) }
    try {
        if (Test-Path -LiteralPath $staandScript) {
            # Python van de momenten-zoeker: daarmee maakt maak-staand de sterke start en de ondertitels.
            $py = ''; if (Python-Klaar) { $py = [string]$script:python }
            # Twee clips per ronde, een voor een: daartussen kijkt Kliplab of je live bent. De tweede alleen als de eerste
            # ook echt iets deed (dan staat er een regel bij op verwerkt.txt).
            $lijst = Join-Path $socialsMap 'verwerkt.txt'
            $voor = Lees-Wijziging $lijst
            Maak-StaandeClip $py
            if ((Lees-Wijziging $lijst) -ne $voor) { Kijk-Live; Maak-StaandeClip $py }
        }
    } catch { Zeg ('Fout bij staande clips: ' + $_.Exception.Message) }
    Kijk-Live
    try { Bewaak-Chat } catch { Zeg ('Fout bij het opruimen van de chat: ' + $_.Exception.Message) }
    try { Volg-Telefoon } catch { Zeg ('Fout bij clips keuren op je telefoon: ' + $_.Exception.Message) }
    try { Volg-TikTok } catch { Zeg ('Fout bij TikTok kiezen op je telefoon: ' + $_.Exception.Message) }
    try { Volg-Verhaal } catch { Zeg ('Fout bij het verhaal op Instagram: ' + $_.Exception.Message) }
    try { Volg-Update } catch { Zeg ('Fout bij zoeken naar een nieuwe versie: ' + $_.Exception.Message) }
    try { Volg-Stilstand } catch { Zeg ('Fout bij kijken of het posten stilstaat: ' + $_.Exception.Message) }
    try { Volg-Storingen } catch { Zeg ('Fout bij melden dat er iets vastloopt: ' + $_.Exception.Message) }
    try { Herken-Games } catch { Zeg ('Fout bij game herkennen: ' + $_.Exception.Message) }
    Start-Sleep -Seconds 60
}
