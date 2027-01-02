# Tests voor Kliplab (posten, wachtrij en clips maken). Draait op Windows PowerShell 5.1, PowerShell 7 en Linux (pwsh).
# Gebruik:  powershell -NoProfile -ExecutionPolicy Bypass -File tests\Run-Tests.ps1
# Exitcode 0 = alles geslaagd, 1 = er is iets mis.
$ErrorActionPreference = 'Stop'
$script:fails = 0
function Check($cond, $msg) { if ($cond) { "  OK   $msg" } else { "  FOUT $msg"; $script:fails++ } }
$repo = Split-Path $PSScriptRoot -Parent
$src = Join-Path $repo 'Kliplab\app\ClipPoster.ps1'
if (-not (Test-Path $src)) { $src = Join-Path $repo 'Kliplab/app/ClipPoster.ps1' }
$py = if (Get-Command python3 -ErrorAction SilentlyContinue) { 'python3' } else { 'python' }
function New-TestRoot([string]$name) {
    $root = Join-Path ([IO.Path]::GetTempPath()) $name
    & $py (Join-Path $PSScriptRoot 'maak_testmappen.py') $root | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'maak_testmappen.py mislukt' }
    # Net als op de stream-pc: een ingestelde installatie (testgegevens van het kanaal waar het mee begon).
    $app = Join-Path $root 'AppData/ClipPoster'
    New-Item -ItemType Directory -Force $app | Out-Null
    [ordered]@{
        Versie = 5; Privacy = 'public'; Ingesteld = $true; KanaalNaam = 'playingparentsnl'
        Rotatie = @('GTA 6', 'Arma Reforger'); EchoDatums = @('2026-11-19'); MuziekGame = 'GTA 6'
        KanaalId = 'UC0EU7Am-oiUnpg_yv9FHJkQ'; TwitchRegel = 'Live op Twitch: https://twitch.tv/playingparentsnl'
        GameVerplicht = $true; OrigineelVerplicht = $true
        Games = @(
            [ordered]@{ Naam = 'Arma Reforger'; Tags = @('armareforger', 'arma') },
            [ordered]@{ Naam = 'GTA 6'; Tags = @('gta6', 'gtavi') },
            [ordered]@{ Naam = 'Fall Guys'; Tags = @('fallguys') }
        )
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $app 'config.json') -Encoding UTF8
    # Momenten die op de stream-pc al als gepost in het statusbestand staan.
    $st = [ordered]@{}
    foreach ($k in '2026-11-08 20-14-16', '2026-11-08 22-14-12', '2026-11-19 16-47-23 m02', '2026-11-19 16-47-23 m04', '2026-11-19 16-47-23 m05', '2026-11-19 16-47-23 m06') {
        $st[$k] = [ordered]@{ youtube = 'al eerder gepost'; kanaal = ''; tiktok = $true; datum = ''; verkeerd = '' }
    }
    $st | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $app 'gepost-v4.json') -Encoding UTF8
    return $root
}
"PowerShell $($PSVersionTable.PSVersion) op $([Environment]::OSVersion.VersionString)"
$t=$null;$e=$null; [void][System.Management.Automation.Language.Parser]::ParseFile($src,[ref]$t,[ref]$e)
Check ($e.Count -eq 0) "syntax ($($e.Count) fouten) $($e | % { $_.Message + ' r' + $_.Extent.StartLineNumber })"

"=================== Wachtrij, titels, status ==================="
$env:CLIPPOSTER_TESTROOT = New-TestRoot 'clipposter-test-1'
. $src -GeenVenster

"== Titels uit tekst"
Get-TitleFromText "Rustig boodschappen doen? Niet bij ons! 🛒💥 Papa neemt de trap`n`n#gta6" 'GTA 6'
Get-TitleFromText "Klein kamertje, grote ruzie 😂`n#gta6" 'GTA 6'
Get-TitleFromText "Nog 9 seconden op de klok en papa ligt nog steeds verstopt. Geduld is ook een skill 😎⏱️" 'Arma Reforger'
Get-TitleFromText "'You are capturing this base!' – papa op z'n buik, mama aan het juichen." 'Arma Reforger'
Check ((Get-MomentKey 'Replay 2026-11-19 16-47-23 moment 15 - staand') -eq '2026-11-19 16-47-23 m15') 'momentsleutel'
Check ((Get-MomentKey 'Replay 2026-11-08 22-14-12 - tekst') -eq '2026-11-08 22-14-12') 'momentsleutel zonder moment'

"== AI-koppeling"
$ai = Get-AiTitleIndex
Check ($ai['2026-11-16 15-14-01 m01'].Title -eq 'Op patrouille door de havenstad') 'Arma 01 exact'
Check ($ai['2026-11-18 22-05-45 m01'].Title -eq 'Wachten onder de tent') 'Arma 30 (klein verschil)'
Check ($ai['2026-11-18 22-05-45 m06'].Title -eq 'Bestorming van de basis') 'Arma 35'
Check ($ai['2026-11-19 16-47-23 m26'].Title -eq 'Jason in de slaapkamer') 'GTA 28 zonder MUZIEK'
Check ($ai['2026-11-19 16-47-23 m08'].Title -eq 'Inbreken bij nacht') 'GTA 10 klein verschil'
Check ($ai['2026-11-18 22-05-45 m07'].Game -eq 'Fall Guys') 'Fall Guys koppeling'
"   gekoppeld: $($ai.Count)"

"== Alle clips"
$all = @(Get-AllClips)
"   totaal: $($all.Count)"
$v = @($all | ? Bron -eq 'Vandaag posten')
Check ($v.Count -eq 5) 'vijf uit Vandaag posten'
Check (@($all | ? Key -eq '2026-11-19 16-47-23 m15').Count -eq 1) 'm15 maar 1 keer (Vandaag wint)'
Check (($all | ? Key -eq '2026-11-19 16-47-23 m15').Bron -eq 'Vandaag posten') 'm15 komt uit Vandaag posten'
Check (($all | ? Key -eq '2026-11-19 16-47-23 m01').MuziekNodig) 'GTA 19 nov zonder muziek overgeslagen'
Check (-not ($all | ? Key -eq '2026-11-21 09-10-44 m01').MuziekNodig) 'GTA 21 nov mag'
Check ((($all | ? Key -eq '2026-11-21 09-10-44 m01').Title) -like '*| GTA 6') 'titel GTA 21 nov'
Check (($all | ? Key -eq '2026-11-23 20-00-00 m01').Probleem) 'clip zonder tekst = probleem'
Check (($all | ? Key -eq '2026-11-08 22-14-12').Gepost) 'veldhospitaal al gepost'
Check (($all | ? Key -eq '2026-11-18 22-05-45 m07').Game -eq 'Fall Guys') 'Fall Guys herkend'
Check ((($all | ? Key -eq '2026-11-16 15-14-01 m01').Title) -like 'Papa sjouwt de radio door de hele stad*| Arma Reforger') 'Arma titel uit eigen tekst'
Check (@($all | ? { $_.Title -match '\.\.$' -and $_.Title -notmatch '\.\.\.$' }).Count -eq 0) 'geen titels met twee puntjes'
Check (@($all | ? { $_.Title -match '(MUZIEK|staand)' }).Count -eq 0) 'geen MUZIEK/staand in titels'
Check ((($all | ? Bron -eq 'Vandaag posten' | ? Nr -eq 11).Title) -eq 'Het gaat mis in het pakhuis | GTA 6') 'Vandaag titel uit txt'
Check (-not (($all | ? Bron -eq 'Vandaag posten' | ? Nr -eq 11).Text -match 'Muziek:|Origineel')) 'voetnoot niet in tekst'
Check (@($all | ? { $_.Title.Length -gt 100 }).Count -eq 0) 'titels max 100'

"== Wachtrij"
$q = @(Get-Queue $all)
$i=0; foreach ($c in $q) { $i++; if ($i -le 14) { '{0,3}. [{1}] {2}   <{3}>' -f $i,$c.Game,$c.Title,$c.Key } }
"   ... totaal in wachtrij: $($q.Count)"
Check ($q[0].Game -eq 'GTA 6' -and $q[1].Game -eq 'Arma Reforger' -and $q[2].Game -ne $q[1].Game) 'om en om'
# Per game: de nieuwste stream eerst, binnen een stream de momenten op volgorde.
function Verwacht-NieuwEerst($rij) { @(@($rij | ? { Get-StreamVanClip $_ } | Sort-Object @{ E = { Get-StreamVanClip $_ }; Descending = $true }, @{ E = { Get-SortKey $_ } }) + @($rij | ? { -not (Get-StreamVanClip $_) } | Sort-Object { Get-SortKey $_ })) }
$gta = @($q | ? Game -eq 'GTA 6'); $sorted = @(Verwacht-NieuwEerst $gta)
Check ((($gta.Key) -join ',') -eq (($sorted.Key) -join ',')) 'GTA: nieuwste stream eerst, momenten op volgorde'
Check (@($gta | % { Get-StreamVanClip $_ } | Select-Object -Unique).Count -ge 2) 'GTA heeft clips van meerdere streams (test zegt iets)'
$arma = @($q | ? Game -eq 'Arma Reforger'); $s2=@(Verwacht-NieuwEerst $arma)
Check ((($arma.Key) -join ',') -eq (($s2.Key) -join ',')) 'Arma: nieuwste stream eerst, momenten op volgorde'
$eersteGta = (Get-StreamVanClip $gta[0]); $laatsteGta = (Get-StreamVanClip ($gta | ? { Get-StreamVanClip $_ } | Select-Object -Last 1))
Check ($eersteGta -gt $laatsteGta) "GTA begint bij de nieuwste stream ($eersteGta voor $laatsteGta)"
$script:Cfg.OudsteEerst = $true
try {
    $qOud = @(Get-Queue $all); $gtaOud = @($qOud | ? Game -eq 'GTA 6')
    Check ((($gtaOud.Key) -join ',') -eq ((@($gtaOud | Sort-Object { Get-SortKey $_ }).Key) -join ',')) 'OudsteEerst: GTA weer oud naar nieuw'
    Check ($qOud.Count -eq $q.Count) 'OudsteEerst: zelfde clips in de rij'
} finally { $script:Cfg.OudsteEerst = $false }
Check ($DefaultCfg.OudsteEerst -eq $false) 'standaard: nieuwste stream eerst'
Check (@($q | ? { $_.MuziekNodig -or $_.Probleem -or $_.Gepost }).Count -eq 0) 'niets overgeslagens in de rij'
Check (@($q.Key | Select-Object -Unique).Count -eq $q.Count) 'geen dubbele in de rij'

"== Staande clips met een onbekende naam: zichtbaar met reden, niet stil weg"
$nieuwe = @(
    @('Kliplab 2026-12-18 20-15-33 moment 03', "Zo snel kan het gaan 😂`n#armareforger"),
    @('Kliplab 2026-12-18 moment 04', "Papa rent de verkeerde kant op`n#armareforger"),
    @('Clip 2026-12-18 20-15-33 moment 05', "Mama heeft de basis`n#armareforger")
)
foreach ($n in $nieuwe) {
    [IO.File]::WriteAllBytes((Join-Path $SocialsDir ($n[0] + ' - staand.mp4')), [byte[]](1..10))
    [IO.File]::WriteAllText((Join-Path $SocialsDir ($n[0] + ' - tekst.txt')), $n[1], [Text.Encoding]::UTF8)
}
try {
    $allN = @(Get-AllClips); $qN = @(Get-Queue $allN)
    $goed = @($allN | ? Key -eq '2026-12-18 20-15-33 m03')
    Check ($goed.Count -eq 1 -and $goed[0].Game -eq 'Arma Reforger' -and -not $goed[0].Probleem) 'nieuwe clip december met #armareforger herkend'
    Check (@($qN | ? Key -eq '2026-12-18 20-15-33 m03').Count -eq 1) 'nieuwe clip december staat in de wachtrij'
    $zonderTijd = @($allN | ? { $_.Mp4 -like '*Kliplab 2026-12-18 moment 04 - staand.mp4' })
    Check ($zonderTijd.Count -eq 1 -and $zonderTijd[0].Probleem -like 'naam niet herkend: tijd na de datum*') "naam zonder tijd: zichtbaar met reden ($($zonderTijd.Probleem))"
    $anders = @($allN | ? { $_.Mp4 -like '*Clip 2026-12-18 20-15-33 moment 05 - staand.mp4' })
    Check ($anders.Count -eq 1 -and $anders[0].Probleem -like '*begint niet met "Kliplab "*') 'naam zonder Kliplab: zichtbaar met reden'
    Check (@($qN | ? { $_.Key -like 'onbekend:*' }).Count -eq 0) 'clips met onbekende naam niet in de wachtrij'
    Check (@($allN | ? { $_.Key -like 'onbekend:*' -and -not $_.Probleem }).Count -eq 0) 'elke onbekende naam heeft een reden'
    $ck = @(Get-Checks $allN)
    $armaN = @($qN | ? Game -eq 'Arma Reforger')
    Check ($armaN[0].Key -eq '2026-12-18 20-15-33 m03') 'nieuwe clip december staat vooraan bij Arma'
    Check (@($ck -match 'staat op plek \d+ van \d+').Count -eq 0) 'nieuwste clip vooraan: geen melding over zijn plek'
    $script:Cfg.OudsteEerst = $true
    try {
        $ckOud = @(Get-Checks $allN)
        Check (@($ckOud -match 'staat op plek \d+ van \d+.*oudste clip eerst').Count -eq 1) 'OudsteEerst: controle zegt op welke plek de nieuwste clip staat'
    } finally { $script:Cfg.OudsteEerst = $false }
    Check (@($ck -match '^Telefoon: .*staat uit').Count -eq 1) 'controle zegt waarom er niets op de telefoon staat (keuren uit)'
    $sdOud = $script:SocialsDir; $script:SocialsDir = Join-Path $sdOud 'bestaat niet'
    try { Check (@((Get-Checks @()) -match 'map met clips bestaat niet').Count -eq 1) 'controle meldt dat de clipsmap niet bestaat' } finally { $script:SocialsDir = $sdOud }
    Check ((Get-ClipnaamProbleem 'Kliplab 2026-12-18 20-15-33 moment 03 - staand' '2026-12-18 20-15-33 m03' @{}) -eq '') 'goede naam: geen probleem'
    Check ((Get-ClipnaamProbleem 'Kliplab 2026-12-18 20-15-33 moment 03 - staand' '2026-12-18 20-15-33 m03' @{ '2026-12-18 20-15-33 m03' = $true }) -like 'dubbel*') 'zelfde moment twee keer: dubbel gemeld'
} finally {
    foreach ($n in $nieuwe) { foreach ($s in ' - staand.mp4', ' - tekst.txt') { Remove-Item -LiteralPath (Join-Path $SocialsDir ($n[0] + $s)) -ErrorAction SilentlyContinue } }
}

"== Bestanden die Kliplab anders stil zou overslaan: lege video, tekst zonder video, afwijkende naam"
$los = @{
    leeg = 'Kliplab 2026-12-21 21-00-00 moment 01'; tekst = 'Kliplab 2026-12-21 21-00-00 moment 02'
    gepost = 'Kliplab 2026-12-21 21-00-00 moment 03'; afwijkend = 'Kliplab 2026-12-21 21-00-00 moment 04 - staand (1).mp4'
}
$losPaden = @(
    (Join-Path $SocialsDir ($los.leeg + ' - staand.mp4')), (Join-Path $SocialsDir ($los.leeg + ' - tekst.txt')),
    (Join-Path $SocialsDir ($los.tekst + ' - tekst.txt')), (Join-Path $SocialsDir ($los.gepost + ' - tekst.txt')),
    (Join-Path $GepostDir ($los.gepost + ' - staand.mp4')), (Join-Path $SocialsDir $los.afwijkend)
)
try {
    if (-not (Test-Path -LiteralPath $GepostDir)) { New-Item -ItemType Directory -Force $GepostDir | Out-Null }
    [IO.File]::WriteAllBytes($losPaden[0], [byte[]]@())
    foreach ($p in $losPaden[1], $losPaden[2], $losPaden[3]) { [IO.File]::WriteAllText($p, "Wat een moment`n#armareforger", [Text.Encoding]::UTF8) }
    [IO.File]::WriteAllBytes($losPaden[4], [byte[]](1..10)); [IO.File]::WriteAllBytes($losPaden[5], [byte[]](1..10))
    $allL = @(Get-AllClips); $qL = @(Get-Queue $allL); $ckL = @(Get-Checks $allL)
    $leeg = @($allL | ? Key -eq '2026-12-21 21-00-00 m01')
    Check ($leeg.Count -eq 1 -and $leeg[0].Probleem -like 'video is leeg*') "lege video: overgeslagen met reden ($($leeg.Probleem))"
    Check (@($qL | ? Key -eq '2026-12-21 21-00-00 m01').Count -eq 0) 'lege video niet in de wachtrij'
    $mt = @($ckL -match 'tekst\(en\) zonder staande video')
    Check ($mt.Count -eq 1 -and $mt[0] -match 'moment 02 - tekst\.txt' -and $mt[0] -notmatch 'moment 03' -and $mt[0] -notmatch 'moment 01') "tekst zonder video gemeld, niet als de video in Gepost of in de map staat ($mt)"
    Check (@($ckL -match 'afwijkende naam: .*moment 04 - staand \(1\)\.mp4').Count -eq 1) 'video met afwijkende naam gemeld'
    Check (@($ckL -match 'afwijkende naam: .* - staand\.mp4\.').Count -eq 0) 'gewone staande clips niet als afwijkend gemeld'
    Check (@(Telefoon-ClipsOpPc $SocialsDir | ? { $_.Length -eq 0 }).Count -eq 0) 'lege video gaat niet naar de telefoon'
    Check (@(Get-LosseBestanden (Join-Path $SocialsDir 'bestaat niet') $GepostDir).Count -eq 0) 'losse bestanden: map bestaat niet geeft geen fout'
} finally {
    foreach ($p in $losPaden) { Remove-Item -LiteralPath $p -ErrorAction SilentlyContinue }
}

"== Volgende na Arma begint met GTA en omgekeerd"
$script:Cfg.LaatsteGame = 'GTA 6'; $q2 = @(Get-Queue $all); Check ($q2[0].Game -eq 'Arma Reforger') 'na GTA komt Arma'
$script:Cfg.LaatsteGame = 'Arma Reforger'; $q3 = @(Get-Queue $all); Check ($q3[0].Game -ne 'Arma Reforger') 'na Arma geen Arma'

"== Upload verwerken (nep-antwoord)"
$c = $q[0]
$msg = Complete-Upload $c.Key $c.Game 'OK|abc123|public|UC0EU7Am-oiUnpg_yv9FHJkQ|playingparentsnl'
$msg
$all2 = @(Get-AllClips); $q4=@(Get-Queue $all2)
Check (($all2 | ? Key -eq $c.Key).Gepost) 'na upload gemarkeerd'
Check (-not ($q4.Key -contains $c.Key)) 'niet meer in de wachtrij'
Check ($q4[0].Game -ne $c.Game) 'volgende is andere game'
Check (-not $script:Cfg.AutoGepauzeerd) 'goed kanaal: geen pauze'
Set-Content -LiteralPath $TokenFile -Value 'nep'
$m2 = Complete-Upload $q4[0].Key $q4[0].Game 'OK|zzz|public|UCandere|Freddy Den Haan'
$m2
Check ($script:Cfg.AutoGepauzeerd) 'verkeerd kanaal: pauze'
Check (-not (Test-Path -LiteralPath $TokenFile)) 'verkeerd kanaal na upload: inlog weggegooid'
$all3 = @(Get-AllClips); $q5 = @(Get-Queue $all3)
Check ($q5.Key -contains $q4[0].Key) 'verkeerd kanaal: clip blijft in de wachtrij'
$script:Cfg.AutoGepauzeerd = $false; $script:Cfg.AutoReden=''; Save-Cfg

"== Kanaal controleren vóór de upload (nep-antwoord van Google)"
Set-Content -LiteralPath $TokenFile -Value 'nep'
function Get-YouTubeKanaal([string]$token) { [pscustomobject]@{ id = 'UCandere'; snippet = [pscustomobject]@{ title = 'Freddy Den Haan' } } }
$fout = ''; try { Assert-YouTubeKanaal 'tok' } catch { $fout = $_.Exception.Message }
Check ($fout -match 'Freddy Den Haan' -and $fout -match 'niets geüpload') 'verkeerd kanaal: upload tegengehouden'
Check (-not (Test-Path -LiteralPath $TokenFile)) 'verkeerd kanaal: inlog weggegooid'
function Get-YouTubeKanaal([string]$token) { [pscustomobject]@{ id = 'UC0EU7Am-oiUnpg_yv9FHJkQ'; snippet = [pscustomobject]@{ title = 'playingparentsnl' } } }
$fout = ''; try { Assert-YouTubeKanaal 'tok' } catch { $fout = $_.Exception.Message }
Check (-not $fout) 'goed kanaal: upload mag'
function Get-YouTubeKanaal([string]$token) { $null }
$fout = ''; try { Assert-YouTubeKanaal 'tok' } catch { $fout = $_.Exception.Message }
Check (-not $fout) 'kanaal niet op te vragen: controle na upload vangt het op'

"== Dubbel posten voorkomen (taak post terwijl venster open is)"
$voor = @(Get-Queue (Get-AllClips))[0]
# de 'taak' schrijft direct in het statusbestand
$st = Get-Content $StatusFile -Raw | ConvertFrom-Json
$st | Add-Member -NotePropertyName $voor.Key -NotePropertyValue ([pscustomobject]@{youtube='taak1';kanaal='UC0EU7Am-oiUnpg_yv9FHJkQ';tiktok=$false;datum='';verkeerd=''}) -Force
$st | ConvertTo-Json -Depth 6 | Set-Content $StatusFile -Encoding UTF8
$na = @(Get-Queue (Get-AllClips))
Check (-not ($na.Key -contains $voor.Key)) 'venster ziet post van de taak'
$null = Complete-Upload $na[0].Key $na[0].Game 'OK|venster1|public|UC0EU7Am-oiUnpg_yv9FHJkQ|playingparentsnl'
$st2 = Get-Content $StatusFile -Raw | ConvertFrom-Json
Check ($st2.($voor.Key).youtube -eq 'taak1' -and $st2.($na[0].Key).youtube -eq 'venster1') 'beide posts bewaard'

"== Slot"
Check (Enter-UploadLock) 'slot pakken'
Check (-not (Enter-UploadLock)) 'tweede keer geweigerd'
Exit-UploadLock
Check (Enter-UploadLock) 'na vrijgeven weer te pakken'
Exit-UploadLock

"== Prive wordt gemeld"
$q6 = @(Get-Queue (Get-AllClips))
$pm = Complete-Upload $q6[0].Key $q6[0].Game 'OK|p1|private|UC0EU7Am-oiUnpg_yv9FHJkQ|playingparentsnl' 'public'
Check ($pm -match 'privé' -and $script:Cfg.AutoGepauzeerd) 'privé gemeld en pauze'
Check ($pm -match 'Automatisch: op pauze en kies Verder posten') 'de melding noemt de knop zoals hij dan heet'
$script:Cfg.AutoGepauzeerd = $false; $script:Cfg.AutoReden=''; Save-Cfg

"== Fall Guys na elke 6 posts, ook als de rij steeds opnieuw wordt gebouwd"
$script:Cfg.SindsExtra = 0; $script:Cfg.LaatsteGame=''; Save-Cfg
$volgorde = @()
for ($k=0; $k -lt 14; $k++) { $qq=@(Get-Queue (Get-AllClips)); $x=$qq[0]; $volgorde += $x.Game; $null = Complete-Upload $x.Key $x.Game ("OK|sim$k|public|UC0EU7Am-oiUnpg_yv9FHJkQ|playingparentsnl") }
"   " + (($volgorde | % { $_.Substring(0,4) }) -join ' ')
Check ($volgorde[6] -eq 'Fall Guys' -and $volgorde[13] -eq 'Fall Guys') 'Fall Guys op plek 7 en 14'
$hoofd = @($volgorde | ? { $_ -ne 'Fall Guys' }); $wissel=$true
for ($k=1;$k -lt $hoofd.Count;$k++){ if ($hoofd[$k] -eq $hoofd[$k-1]) { $wissel=$false } }
Check $wissel 'GTA en Arma wisselen echt af bij echt posten'
"== Titels in de wachtrij"
@(Get-Queue (Get-AllClips)) | % { "   [$($_.Game)] $($_.Title)" }
$m3 = Complete-Upload 'x' 'GTA 6' 'FOUT|quotaExceeded'
Check ($m3 -like 'Upload mislukt*') 'fout wordt gemeld'

"== Controle"
Get-Checks $all2 | % { "   - $_" }

"== Naar Gepost na TikTok"
$cl = $all2 | ? Key -eq $c.Key
(Get-State $c.Key).tiktok = $true; Save-Status
Move-ToGepost $cl
$kluisPad = Join-Path $GepostDir ((Split-Path $cl.Mp4 -Leaf) + '.kliplab')
Check (-not (Test-Path -LiteralPath $cl.Mp4) -and (Test-Path -LiteralPath $kluisPad)) 'video verplaatst naar Gepost, versleuteld in de kluis'
Check (-not (Test-Path -LiteralPath (Join-Path $GepostDir (Split-Path $cl.Mp4 -Leaf)))) 'geen onversleutelde kopie in Gepost'
Check ((Get-NextVandaagNr) -ge 1) 'volgnummer telt ook kluisbestanden'
Check (Test-Path -LiteralPath (Join-Path $GepostDir (Split-Path $cl.Txt -Leaf))) 'tekst verplaatst'

"== Instellingen en status bewaard"
Check (Test-Path $StatusFile) 'statusbestand'
$re = Get-Content $StatusFile -Raw | ConvertFrom-Json
Check ($re.($c.Key).youtube -eq 'abc123') 'status leest terug'
"== Extra controles na review"
$tk = Get-TitleFromText "Even tanken... en dan ineens alles in het rood 🚗⛽😵 Dat was niet de bedoeling, schat!`n#gta6" 'GTA 6'
"   $tk"
Check ($tk -notmatch '[^.]\.\.( |$)') 'geen twee puntjes bij Even tanken'
# Fall Guys gepost: daarna geen twee keer dezelfde hoofdgame
$script:Cfg.LaatsteGame='GTA 6'; Save-Cfg
$fq = @(Get-Queue (Get-AllClips)) | ? Game -eq 'Fall Guys' | Select-Object -First 1
if ($fq) { $null = Complete-Upload $fq.Key $fq.Game 'OK|fg1|public|UC0EU7Am-oiUnpg_yv9FHJkQ|playingparentsnl'; Check ((@(Get-Queue (Get-AllClips))[0]).Game -eq 'Arma Reforger') 'na Fall Guys gaat de rotatie verder (geen 2x GTA)' }
# Vandaag zonder Origineel-regel = overgeslagen
$vt = Get-ChildItem -LiteralPath $VandaagDir -Filter '*.txt' | Select-Object -First 1
$tekst = Get-Content -LiteralPath $vt.FullName -Raw; ($tekst -replace '(?m)^Origineel:.*$','') | Set-Content -LiteralPath $vt.FullName -Encoding UTF8
$vc = @(Get-AllClips) | ? { $_.Txt -eq $vt.FullName }
Check ($vc.Probleem -match 'Origineel') 'Vandaag zonder Origineel wordt overgeslagen'
# mislukt 3x -> overgeslagen
$x = @(Get-Queue (Get-AllClips))[0]
1..3 | % { $null = Complete-Upload $x.Key $x.Game 'FOUT|invalidTitle' }
Check (-not (@(Get-Queue (Get-AllClips)).Key -contains $x.Key)) 'na 3 fouten uit de rij'
$null = Complete-Upload $x.Key $x.Game 'FOUT|quotaExceeded'
# kapot statusbestand -> stoppen, niet alles opnieuw posten
Remove-Item ($StatusFile + '.bak') -ErrorAction SilentlyContinue
'{ kapot' | Set-Content $StatusFile
$gestopt = $false; try { $null = Get-AllClips } catch { $gestopt = $true }
Check $gestopt 'kapot statusbestand: stopt in plaats van alles opnieuw'

"=================== Muziek (ffmpeg), Twitch-regel, TikTok, cijfers ==================="
$env:CLIPPOSTER_TESTROOT = New-TestRoot 'clipposter-test-2'
. $src -GeenVenster
if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) {
    "  (ffmpeg niet gevonden: muziektests overgeslagen)"
} else {
# echte staande video met geluid onder een echo-moment, en een zonder geluid
$D = $SocialsDir
$null = Invoke-Native 'ffmpeg' @('-loglevel','error','-y','-f','lavfi','-i','testsrc=size=540x960:rate=30','-f','lavfi','-i','sine=frequency=440','-t','8','-c:v','libx264','-c:a','aac','-shortest',(Join-Path $D 'Replay 2026-11-19 16-47-23 moment 01 - staand.mp4'))
$null = Invoke-Native 'ffmpeg' @('-loglevel','error','-y','-f','lavfi','-i','testsrc=size=540x960:rate=30','-t','6','-c:v','libx264',(Join-Path $D 'Replay 2026-11-19 16-47-23 moment 03 - staand.mp4'))
$null = Invoke-Native 'ffmpeg' @('-loglevel','error','-y','-f','lavfi','-i','testsrc=size=540x960:rate=30','-f','lavfi','-i','sine=frequency=500','-t','5','-c:v','libx264','-c:a','aac','-shortest',(Join-Path $D 'Replay 2026-11-19 16-47-23 moment 08 - staand.mp4'))
New-Item -ItemType Directory -Force $MuziekDir | Out-Null
$null = Invoke-Native 'ffmpeg' @('-loglevel','error','-y','-f','lavfi','-i','sine=frequency=220','-t','4',(Join-Path $MuziekDir 'Kick It - Anno Domini Beats.mp3'))
$null = Invoke-Native 'ffmpeg' @('-loglevel','error','-y','-f','lavfi','-i','sine=frequency=330','-t','4',(Join-Path $MuziekDir 'Red - Anno Domini Beats.mp3'))
$ff = Find-Ffmpeg; Check ($ff) "ffmpeg gevonden: $ff"
$voor = @(Get-Queue (Get-AllClips) | ? Game -eq 'GTA 6').Count
$n = Invoke-MusicBatch 3
Check ($n -eq 3) "3 clips van muziek voorzien"
Get-ChildItem $VandaagDir | ? Name -match '^(1[5-9]|2\d) ' | % { "   nieuw: $($_.Name)" }
$nieuw = Get-ChildItem $VandaagDir -Filter '*.mp4' | Sort-Object Name | ? { $_.Name -match 'Bellen in Vice City|telefoon|Bellen' } | Select-Object -First 1
$nieuw = Get-ChildItem $VandaagDir -Filter '15 - *.mp4' | Select-Object -First 1
$info = (Invoke-Native (Find-Ffprobe $ff) @('-v','error','-show_entries','stream=codec_type,duration','-of','csv=p=0',$nieuw.FullName)).Out
"   streams: $($info -join ' ; ')"
Check (($info -join ' ') -match 'audio') 'nieuwe video heeft geluid'
$d = (Get-MediaDuration $ff $nieuw.FullName)
Check ($d -gt 7 -and $d -lt 9) "lengte gelijk aan origineel ($d s) ondanks kortere muziek"
$txt = Get-Content ($nieuw.FullName -replace '\.mp4$','.txt') -Raw
Check ($txt -match 'YOUTUBE-TITEL:' -and $txt -match 'Origineel: Kliplab 2026-11-19 16-47-23 moment 01') 'tekstbestand met titel en origineel (Kliplab-naam)'
$zonder = Get-ChildItem $VandaagDir -Filter '16 - *.mp4' | Select-Object -First 1
$i2 = (Invoke-Native (Find-Ffprobe $ff) @('-v','error','-show_entries','stream=codec_type','-of','csv=p=0',$zonder.FullName)).Out
Check (($i2 -join ' ') -match 'audio') 'clip zonder geluid krijgt muziek'
$all = @(Get-AllClips); $q=@(Get-Queue $all)
$na = @($q | ? Game -eq 'GTA 6').Count
Check ($na -eq $voor + 3) "GTA in wachtrij: $voor -> $na"
Check (-not (($all | ? Key -eq '2026-11-19 16-47-23 m01').MuziekNodig)) 'moment 01 heeft nu muziek (Vandaag wint)'
Check (@($all | ? Key -eq '2026-11-19 16-47-23 m01').Count -eq 1) 'geen dubbel moment'
$tr = @(Get-ChildItem $VandaagDir -Filter '*.txt' | ? Name -match '^1[5-7] - ' | Sort-Object Name | % { ((Get-Content $_.FullName -Raw) -split "`n" | ? { $_ -like 'Muziek:*' }) })
"   $($tr -join ' / ')"
Check ($tr[0] -ne $tr[1] -and $tr[0] -eq $tr[2]) 'muziek wisselt per clip'

"== Geen deeltijdbestanden achtergebleven"
Check (@(Get-ChildItem -LiteralPath $SocialsDir -Filter '*.bezig.mp4' -ErrorAction SilentlyContinue).Count -eq 0) 'geen .bezig.mp4'
}
"== Twitch-regel"
$m = New-UploadMeta 'Titel' "Tekst`n#gta6" 'public' | ConvertFrom-Json
Check ($m.snippet.description -match 'twitch\.tv/playingparentsnl') 'Twitch-link in beschrijving'
$m2 = New-UploadMeta 'Titel' "Kijk op twitch.tv/playingparentsnl #gta6" 'public' | ConvertFrom-Json
Check (([regex]::Matches($m2.snippet.description,'twitch\.tv').Count) -eq 1) 'niet dubbel als hij er al staat'
"== TikTok-planning"
$s1 = Get-NextTikTokSlot; "   eerste: $s1"
$script:Cfg.TikTokLaatsteSlot = $s1.ToString('yyyy-MM-dd HH:mm',[Globalization.CultureInfo]::InvariantCulture)
$s2 = Get-NextTikTokSlot; "   tweede: $s2"
Check ($s2 -gt $s1) 'tweede tijd na de eerste'
$script:Cfg.TikTokLaatsteSlot = (Get-Date).AddDays(11).ToString('yyyy-MM-dd HH:mm',[Globalization.CultureInfo]::InvariantCulture)
Check ($null -eq (Get-NextTikTokSlot)) 'niet verder dan 10 dagen'
"== Cijfers (nepdata)"
$rows = 1..9 | % { [pscustomobject]@{Titel="Clip $_";Game=@('GTA 6','Arma Reforger')[$_ % 2];Uur=@(12,16,19)[$_ % 3];Dag='za';Views=$_*10;Likes=1;Id="x$_"} }
Format-Stats $rows
"== Telefoon (niet echt verstuurd in test)"
$null = Complete-Upload 'k' 'GTA 6' 'FOUT|iets'
Check ($script:PhoneLog.Count -ge 1) "melding gemaakt: $($script:PhoneLog[-1])"
Check ($script:Cfg.NtfyTopic -like 'playingparentsnl-*') "onderwerp: $($script:Cfg.NtfyTopic)"

"=================== Nieuwe gebruiker (gedownload, nog niets ingesteld) ==================="
$root3 = Join-Path ([IO.Path]::GetTempPath()) 'clipposter-test-3'
Remove-Item -Recurse -Force $root3 -ErrorAction SilentlyContinue
$env:CLIPPOSTER_TESTROOT = $root3
. $src -GeenVenster
Check (-not $script:Cfg.Ingesteld) 'instelscherm moet nog'
Check (-not $script:Cfg.KanaalId -and -not $script:Cfg.TwitchRegel -and -not @($script:Cfg.Rotatie).Count) 'geen kanaal, Twitch-regel of rotatie van playingparentsnl'
Check ($script:Cfg.NtfyTopic -like 'clipposter-*') "eigen meldingsonderwerp: $($script:Cfg.NtfyTopic)"
New-Item -ItemType Directory -Force $VandaagDir | Out-Null
function Nieuw([string]$naam, [string]$tekst) {
    [IO.File]::WriteAllBytes((Join-Path $VandaagDir ($naam + '.mp4')), [byte[]](1..200))
    [IO.File]::WriteAllText((Join-Path $VandaagDir ($naam + '.txt')), $tekst, (New-Object System.Text.UTF8Encoding($true)))
    $o = (Get-Date).AddMinutes(-30); $f = Get-Item -LiteralPath (Join-Path $VandaagDir ($naam + '.mp4')); $f.CreationTime = $o; $f.LastWriteTime = $o
}
Nieuw '1 - Mijn eerste headshot' "Wat een schot! #valorant #gaming"
Nieuw '2 - Bouwen tot de zon opkomt' "We bouwen een kasteel #minecraft"
Nieuw '3 - Nog een clutch' "Clutch in de laatste ronde #valorant"
Nieuw '4 - Zonder tekst' ''
$all = @(Get-AllClips); $q = @(Get-Queue $all)
Check ($all.Count -eq 4) "vier clips gevonden ($($all.Count))"
Check ($q.Count -eq 3) "drie in de wachtrij, zonder Origineel-regel of games ($($q.Count))"
Check (($all | ? { $_.Mp4 -like '*Zonder tekst*' }).Probleem -eq 'tekst is leeg') 'clip zonder tekst overgeslagen'
Check ($q[0].Title -eq 'Mijn eerste headshot') "titel uit bestandsnaam: $($q[0].Title)"
$m = New-UploadMeta 'T' 'Tekst #valorant' 'public' | ConvertFrom-Json
Check ($m.snippet.description -notmatch 'twitch') 'geen Twitch-regel als die niet is ingesteld'
"== Games instellen: om en om"
$script:Cfg.Games = @([pscustomobject]@{ Naam = 'Valorant'; Tags = @('valorant') }, [pscustomobject]@{ Naam = 'Minecraft'; Tags = @('minecraft', 'mc') })
$script:Cfg.TwitchRegel = 'Live op Twitch: https://twitch.tv/voorbeeld'
$script:Cfg.Ingesteld = $true; Save-Cfg
$q = @(Get-Queue (Get-AllClips))
"   " + (($q | % { $_.Game }) -join ' > ')
Check ($q[0].Game -eq 'Valorant' -and $q[1].Game -eq 'Minecraft' -and $q[2].Game -eq 'Valorant') 'Valorant en Minecraft om en om'
Check ((Get-GameFromName '5 - Titel - Minecraft') -eq 'Minecraft') 'game uit bestandsnaam'
Check ((Get-GameFromText 'leuk #MC') -eq 'Minecraft') 'tweede hashtag werkt ook'
"== Eerste upload onthoudt het kanaal"
$r = Complete-Upload $q[0].Key $q[0].Game 'OK|v1|public|UCnieuw123|Mijn Kanaal'
Check ($script:Cfg.KanaalId -eq 'UCnieuw123' -and $script:Cfg.KanaalNaam -eq 'Mijn Kanaal') 'kanaal onthouden'
Check (-not $script:Cfg.AutoGepauzeerd) 'geen pauze bij eerste upload'
$q = @(Get-Queue (Get-AllClips))
$r = Complete-Upload $q[0].Key $q[0].Game 'OK|v2|public|UCanders|Iemand Anders'
Check ($script:Cfg.AutoGepauzeerd -and $r -match 'Mijn Kanaal') 'daarna wel pauze bij ander kanaal'
$re = Load-Json $ConfigFile $null
Check ($re.Versie -eq 5 -and @($re.Games).Count -eq 2 -and $re.TwitchRegel -like '*voorbeeld') 'instellingen bewaard'

"== Na review: hoofdletters in rotatie, volgorde op nummer, bestandsnamen"
$script:Cfg.AutoGepauzeerd = $false; $script:Cfg.Rotatie = @('minecraft', 'VALORANT'); $script:Cfg.LaatsteGame = 'Minecraft'; Save-Cfg
Nieuw '10 - Nog een kasteel' "Groter kasteel #minecraft"
Nieuw '11 - Nog een ace' "Ace! #valorant"
Nieuw '9 - Tweede blok' "Blokken #minecraft"
$q = @(Get-Queue (Get-AllClips))
"   " + (($q | % { '{0}:{1}' -f $_.Nr, $_.Game }) -join ' > ')
Check (@($q.Key | Select-Object -Unique).Count -eq $q.Count) 'geen dubbele clips bij andere hoofdletters in de rotatie'
Check ($q[0].Game -eq 'Valorant') 'na Minecraft komt Valorant (rotatie ondanks hoofdletters)'
$mc = @($q | ? Game -eq 'Minecraft' | % { $_.Nr })
Check (($mc -join ',') -eq '2,9,10') "volgorde op nummer: 2, 9, 10 ($($mc -join ','))"
Check ((Get-GameFromName 'Karma - Minecraft clip') -eq 'Minecraft' -and -not (Get-GameFromName 'Minecraftig')) 'game alleen op hele woorden in bestandsnaam'
"== Kapotte config.json: reservekopie gebruiken"
Save-Cfg; Save-Cfg   # zorgt voor een .bak
'{ kapot' | Set-Content $ConfigFile
. $src -GeenVenster
Check ($script:Cfg.KanaalId -eq 'UCnieuw123') 'reservekopie gebruikt, kanaalcontrole blijft'
Check ((Load-Json $ConfigFile $null).KanaalId -eq 'UCnieuw123') 'config.json hersteld'

"=================== Meerdere kanalen (extra accounts naast het hoofdkanaal) ==================="
$env:CLIPPOSTER_TESTROOT = New-TestRoot 'clipposter-test-kanalen'
. $src -GeenVenster
$hoofdQ = @(Get-Queue (Get-AllClips)).Count
$hoofdStatus = (Get-Content -LiteralPath $StatusFile -Raw)
"== Namen van kanalen"
Check ((Get-KanaalSlug 'PowNews Uitgelegd!') -eq 'pownews-uitgelegd') 'naam wordt een veilige mapnaam'
Check ((Get-KanaalSlug '..\..\Windows') -eq 'windows') 'geen map buiten de kanalenmap'
Check ((Get-KanaalSlug 'Café Über') -eq 'cafe-uber') 'accenten weg'
Check (-not (Get-KanaalSlug '  !!  ')) 'naam zonder letters of cijfers: leeg'
Check ((Get-KanaalSlug 'CON') -eq 'con-kanaal') 'naam die Windows niet toestaat'
"== Hoofdkanaal blijft zoals het was"
Check (@(Get-Kanalen).Count -eq 1 -and (Get-Kanalen)[0].Naam -eq 'playingparentsnl' -and -not (Get-Kanalen)[0].Slug) 'alleen het hoofdkanaal'
Check ($AppDir -eq $BasisAppDir -and $TaskName -eq 'Kliplab automatisch posten') 'hoofdkanaal: zelfde map en taak als altijd'
Check ((Get-TaakArgumenten 'C:\Kliplab\ClipPoster.ps1') -notmatch 'Kanaal') 'taak van het hoofdkanaal zonder -Kanaal'
"== Kanaal toevoegen"
$slug = New-Kanaal 'PowNews Uitgelegd'
Check ($slug -eq 'pownews-uitgelegd' -and (Test-KanaalBestaat $slug)) 'kanaal gemaakt'
$fout = ''; try { [void](New-Kanaal 'pownews uitgelegd') } catch { $fout = $_.Exception.Message }
Check ($fout -match 'al een kanaal') 'zelfde naam twee keer kan niet'
$fout = ''; try { [void](New-Kanaal '!!!') } catch { $fout = $_.Exception.Message }
Check ($fout -match 'letters') 'naam zonder letters kan niet'
$kc = Load-Json (Join-Path (Join-Path (Get-KanalenMap) $slug) 'config.json') $null
Check ([int]$kc.MinScore -eq 0 -and -not $kc.OrigineelVerplicht -and -not $kc.GameVerplicht -and -not $kc.KanaalId) 'nieuw kanaal: alle video''s mogen mee, nog geen YouTube-kanaal'
Check ($kc.NtfyTopic -eq $script:Cfg.NtfyTopic) 'meldingen naar dezelfde telefoon-app'
Check ((Format-Pad $kc.ClipsMap) -eq (Format-Pad (Get-StandaardKanaalmap $slug)) -and (Test-Path -LiteralPath (Join-Path $kc.ClipsMap 'Vandaag posten'))) 'eigen clipsmap met Vandaag posten'
Check ((@($kc.Tijden) -join ',') -ne (@($script:Cfg.Tijden) -join ',')) 'andere posttijden dan het hoofdkanaal'
"== Wisselen naar het extra kanaal"
Use-Kanaal $slug
Check ($KanaalSlug -eq $slug -and $AppDir -eq (Join-Path (Get-KanalenMap) $slug)) 'eigen gegevensmap'
Check ((Split-Path $ConfigFile) -eq $AppDir -and (Split-Path $StatusFile) -eq $AppDir -and (Split-Path $TokenFile) -eq $AppDir -and (Split-Path $InstaFile) -eq $AppDir -and (Split-Path $TikTokFile) -eq $AppDir -and (Split-Path $LockFile) -eq $AppDir -and (Split-Path $GeleerdFile) -eq $AppDir) 'instellingen, status, inlog, koppelingen, slot en cijfers per kanaal'
Check ($TaskName -eq 'Kliplab automatisch posten (pownews-uitgelegd)') "eigen Windows-taak: $TaskName"
Check ((Get-TaakArgumenten 'C:\Kliplab\ClipPoster.ps1') -match '-Auto -Kanaal "pownews-uitgelegd"$') 'taak start met -Kanaal'
Check ($script:Cfg.KanaalNaam -eq 'PowNews Uitgelegd' -and (Get-KanaalTekst) -eq 'PowNews Uitgelegd') 'eigen instellingen geladen'
Check ((Format-Pad $SocialsDir) -eq (Format-Pad (Get-StandaardKanaalmap $slug))) 'eigen clipsmap'
Check (@(Get-AllClips).Count -eq 0) 'ziet de clips van het hoofdkanaal niet'
Check ((Get-HoofdKoppeling 'tiktok.json') -eq $null) 'nog geen koppelingen van het hoofdkanaal om voor te stellen'
"== Video's van buiten Kliplab (bijv. HeyGen) in de wachtrij"
foreach ($n in '1 - Waarom de minister wegliep', '2 - Hoe zit het met de huurprijs') {
    [IO.File]::WriteAllBytes((Join-Path $VandaagDir ($n + '.mp4')), [byte[]](1..200))
    [IO.File]::WriteAllText((Join-Path $VandaagDir ($n + '.txt')), "Zo zit het echt. #uitleg #nieuws", (New-Object System.Text.UTF8Encoding($true)))
    $o = (Get-Date).AddMinutes(-30); $f = Get-Item -LiteralPath (Join-Path $VandaagDir ($n + '.mp4')); $f.CreationTime = $o; $f.LastWriteTime = $o
}
$kq = @(Get-Queue (Get-AllClips))
Check ($kq.Count -eq 2 -and $kq[0].Title -eq 'Waarom de minister wegliep') "twee video's in de wachtrij ($($kq.Count))"
"== Posten op het extra kanaal raakt het hoofdkanaal niet"
$r = Complete-Upload $kq[0].Key $kq[0].Game 'OK|uitleg1|public|UCuitleg|PowNews Uitgelegd'
Check ($script:Cfg.KanaalId -eq 'UCuitleg' -and -not $script:Cfg.AutoGepauzeerd) 'eerste upload: kanaal onthouden'
Check (@(Get-Queue (Get-AllClips)).Count -eq 1) 'gepost: uit de wachtrij van dit kanaal'
Check ((Get-Content -LiteralPath (Join-Path $BasisAppDir 'gepost-v4.json') -Raw) -eq $hoofdStatus) 'status van het hoofdkanaal onveranderd'
Check ((Get-AnderKanaalMetYouTube 'UC0EU7Am-oiUnpg_yv9FHJkQ') -eq 'playingparentsnl' -and -not (Get-AnderKanaalMetYouTube 'UCuitleg')) 'weet welk YouTube-kanaal bij welk kanaal hoort'
"== Meldingen met de kanaalnaam ervoor"
$script:PhoneLog = @(); Send-Phone 'Kliplab: gepost' 'test'
Check (@($script:PhoneLog)[-1] -like '`[PowNews Uitgelegd`] Kliplab: gepost*') "melding: $(@($script:PhoneLog)[-1])"
"== Nooit op het YouTube-kanaal van een ander kanaal"
$slug2 = New-Kanaal 'Tweede test'
Use-Kanaal $slug2
Set-Content -LiteralPath $TokenFile -Value 'nep'
function Get-YouTubeKanaal([string]$token) { [pscustomobject]@{ id = 'UC0EU7Am-oiUnpg_yv9FHJkQ'; snippet = [pscustomobject]@{ title = 'playingparentsnl' } } }
$fout = ''; try { Assert-YouTubeKanaal 'tok' } catch { $fout = $_.Exception.Message }
Check ($fout -match 'playingparentsnl' -and $fout -match 'niets geüpload') 'inlog van het hoofdkanaal: upload tegengehouden'
Check (-not (Test-Path -LiteralPath $TokenFile)) 'die inlog is weggegooid'
function Get-YouTubeKanaal([string]$token) { [pscustomobject]@{ id = 'UCtweede'; snippet = [pscustomobject]@{ title = 'Tweede' } } }
$fout = ''; try { Assert-YouTubeKanaal 'tok' } catch { $fout = $_.Exception.Message }
Check (-not $fout) 'eigen YouTube-kanaal: upload mag'
New-Item -ItemType Directory -Force $VandaagDir | Out-Null
[IO.File]::WriteAllBytes((Join-Path $VandaagDir '1 - Test.mp4'), [byte[]](1..200)); Set-Content -LiteralPath (Join-Path $VandaagDir '1 - Test.txt') -Value 'Test #test'
$t2 = @(Get-AllClips)[0]
$r = Complete-Upload $t2.Key $t2.Game 'OK|x1|public|UCuitleg|PowNews Uitgelegd'
Check ($script:Cfg.AutoGepauzeerd -and -not $script:Cfg.KanaalId -and -not (@(Get-AllClips)[0].Gepost)) 'upload op het YouTube-kanaal van een ander kanaal: niet gepost, pauze'
"== Elk kanaal een eigen map"
$c2 = Load-Json $ConfigFile $null; $c2.ClipsMap = Get-StandaardClipsmap; Save-Json $ConfigFile $c2
$fout = ''; try { [void](Get-AllClips) } catch { $fout = $_.Exception.Message }
Check ($fout -match 'dezelfde map' -and $fout -match 'playingparentsnl') 'zelfde map als het hoofdkanaal: dit kanaal stopt'
Use-Kanaal ''
$fout = ''; try { $hq = @(Get-Queue (Get-AllClips)).Count } catch { $fout = $_.Exception.Message }
Check (-not $fout -and $hq -eq $hoofdQ) "hoofdkanaal gaat gewoon door ($hq in de wachtrij)"
"== Instagram: elk kanaal een eigen account"
Save-Json (Join-Path $BasisAppDir 'instagram.json') ([pscustomobject]@{ IgId = '1789'; IgNaam = 'playingparentsnl'; AppId = 'app1'; Soort = 'facebook' })
Use-Kanaal $slug
Check ((Get-HoofdKoppeling 'instagram.json').AppId -eq 'app1') 'eigen app-sleutels van het hoofdkanaal worden voorgesteld'
Save-Json $InstaFile ([pscustomobject]@{ IgId = '1789'; IgNaam = 'playingparentsnl' })
Check ((Get-AnderKanaalMetInsta) -eq 'playingparentsnl') 'zelfde Instagram-account als het hoofdkanaal: herkend'
Save-Json $InstaFile ([pscustomobject]@{ IgId = '2468'; IgNaam = 'pownewsuitgelegd' })
Check (-not (Get-AnderKanaalMetInsta)) 'eigen Instagram-account: in orde'
"== Google-project van het hoofdkanaal gebruiken"
Check ((Get-SecretPad) -eq $SecretFile) 'geen client_secret.json: eigen pad (centrale koppeling)'
Set-Content -LiteralPath (Join-Path $BasisAppDir 'client_secret.json') -Value '{"installed":{"client_id":"x"}}'
Check ((Get-SecretPad) -eq (Join-Path $BasisAppDir 'client_secret.json')) 'client_secret.json van het hoofdkanaal'
"== Starten voor een kanaal (Windows-taak)"
. $src -GeenVenster -Kanaal 'PowNews Uitgelegd'
Check ($KanaalSlug -eq 'pownews-uitgelegd' -and $script:Cfg.KanaalId -eq 'UCuitleg') 'start met -Kanaal laadt dat kanaal'
Check (@(Get-Kanalen).Count -eq 3) 'drie kanalen'
$fout = ''; try { . $src -GeenVenster -AlsModule -Kanaal 'bestaat niet' } catch { $fout = $_.Exception.Message }
Check ($fout -match 'bestaat niet') 'onbekend kanaal: niets posten, geen nieuw kanaal'
Check (-not (Test-Path -LiteralPath (Join-Path (Get-KanalenMap) 'bestaat-niet'))) 'geen lege map gemaakt'
. $src -GeenVenster
Check (-not $KanaalSlug -and @(Get-Queue (Get-AllClips)).Count -eq $hoofdQ) 'gewoon starten: hoofdkanaal'
"== Half wisselen kan niet (onleesbare instellingen van een kanaal)"
. $src -GeenVenster -AlsModule
$kapot = New-Kanaal 'Kapot kanaal'
'{ kapot' | Set-Content (Join-Path (Join-Path (Get-KanalenMap) $kapot) 'config.json')
$fout = ''; try { Use-Kanaal $kapot } catch { $fout = $_.Exception.Message }
Check ($fout -match 'onleesbaar') 'wisselen naar een kapot kanaal: duidelijke melding'
Check (-not $KanaalSlug -and $AppDir -eq $BasisAppDir -and $script:Cfg.KanaalNaam -eq 'playingparentsnl' -and $TaskName -eq 'Kliplab automatisch posten') 'helemaal terug naar het vorige kanaal'
Check (@(Get-Queue (Get-AllClips)).Count -eq $hoofdQ) 'hoofdkanaal werkt daarna gewoon'

"=================== Soorten kanalen (wat post je?) ==================="
$env:CLIPPOSTER_TESTROOT = New-TestRoot 'clipposter-test-soorten'
. $src -GeenVenster
function Zet-Video([string]$naam, [string]$tekst, [int]$minutenGeleden) {
    New-Item -ItemType Directory -Force $VandaagDir | Out-Null
    [IO.File]::WriteAllBytes((Join-Path $VandaagDir ($naam + '.mp4')), [byte[]](1..200))
    [IO.File]::WriteAllText((Join-Path $VandaagDir ($naam + '.txt')), $tekst, (New-Object System.Text.UTF8Encoding($true)))
    $o = (Get-Date).AddMinutes(-$minutenGeleden)
    foreach ($x in '.mp4', '.txt') { $f = Get-Item -LiteralPath (Join-Path $VandaagDir ($naam + $x)); $f.CreationTime = $o; $f.LastWriteTime = $o }
}
"== Bestaand kanaal: niets verandert"
$p0 = Get-KanaalProfiel
Check (-not $p0.Ingesteld -and $p0.Onderwerp -eq 'gamen' -and $p0.Bron -eq 'stream' -and $p0.Doel -eq 'geld' -and $p0.Kleur -eq 'limoen') 'nog geen soort gekozen: gamen en streamen, limoen'
$m0 = New-UploadMeta 'T' 'Tekst #gta6' 'public' | ConvertFrom-Json
Check ($m0.snippet.categoryId -eq '20' -and $m0.status.selfDeclaredMadeForKids -eq $false -and $m0.status.PSObject.Properties.Name -notcontains 'containsSyntheticMedia' -and $m0.PSObject.Properties.Name -notcontains 'paidProductPlacementDetails') 'YouTube-gegevens zoals altijd (categorie Gaming)'
"== Wat Kliplab kent"
Check ($KanaalOnderwerpen.Count -eq 24) "24 onderwerpen ($($KanaalOnderwerpen.Count))"
$cats = @('2', '10', '15', '17', '19', '20', '22', '23', '24', '25', '26', '27', '28', '29')
Check (@($KanaalOnderwerpen | Where-Object { $KanaalGroepen.Contains($_.Groep) -and $cats -contains $_.Categorie }).Count -eq 24) 'elk onderwerp: een groep en een YouTube-categorie die je kunt kiezen'
Check ($KanaalBronnen.Count -eq 5 -and $KanaalDoelen.Count -eq 4 -and $KanaalKleuren.Count -eq 7) 'vijf bronnen, vier doelen, zeven kleuren'
Add-Type -AssemblyName System.Drawing
Check (@($KanaalKleuren.Values | Where-Object { ([System.Drawing.ColorTranslator]::FromHtml($_.A1)).GetBrightness() -ge 0.55 }).Count -eq 7) 'alle kanaalkleuren licht genoeg voor donkere tekst op de knoppen'
"== Nieuws en uitleg, gemaakt met AI"
$slug = New-Kanaal 'PowNews Uitgelegd' @{ Onderwerp = 'nieuws'; Bron = 'ai'; Doel = 'geld'; AiEcht = $true }
Use-Kanaal $slug
$p = Get-KanaalProfiel
Check ($p.Ingesteld -and $p.OnderwerpNaam -eq 'Nieuws en uitleg' -and $p.Categorie -eq '25' -and $p.Kleur -eq 'oranje' -and $p.AiLabel -and $p.NieuwsteEerst -and $p.BronVerplicht -and -not $p.Games -and -not $p.Clips) 'profiel: categorie nieuws, oranje, AI-label, nieuwste eerst, bron verplicht'
Check ((Get-KanaalSoortTekst) -match 'Nieuws en uitleg' -and (Get-KanaalSoortTekst) -match 'AI of animatie' -and (Get-KanaalSoortTekst) -match 'Geld via het platform') "soort in gewone taal: $(Get-KanaalSoortTekst)"
Check ([int]$script:Cfg.MinScore -eq 0) 'eigen video''s: geen viraal-score nodig'
Zet-Video '1 - Oud nieuws' "YOUTUBE-TITEL: Oud nieuws`nTEKST:`nZo zit het.`nBron: NOS`n#nieuws #uitleg" 300
Zet-Video '2 - Vers nieuws' "YOUTUBE-TITEL: Vers nieuws`nTEKST:`nDit gebeurde vandaag.`nBron: RTL Nieuws`n#nieuws" 30
Zet-Video '3 - Zonder bron' "Iets zonder bron #nieuws" 20
$all = @(Get-AllClips); $q = @(Get-Queue $all)
Check ($q.Count -eq 2 -and $q[0].Title -eq 'Vers nieuws' -and $q[1].Title -eq 'Oud nieuws') "nieuwste eerst: $(@($q | ForEach-Object { $_.Title }) -join ', ')"
$zb = @($all | Where-Object { $_.Mp4 -like '*Zonder bron*' })[0]
Check ($zb.Probleem -match 'geen bron') "zonder bron: overgeslagen ($($zb.Probleem))"
$mq = New-UploadMeta $q[0].Title $q[0].Text 'public' $q[0] | ConvertFrom-Json
Check ($mq.snippet.categoryId -eq '25' -and $mq.status.containsSyntheticMedia -eq $true -and $mq.status.selfDeclaredMadeForKids -eq $false) 'YouTube: categorie Nieuws en politiek, AI-label aan'
Check ([datetime]$q[0].Toegevoegd -gt (Get-Date).AddHours(-1)) 'weet wanneer een video klaargezet is'
Check (-not ((Get-Checks $all) -match 'langer dan 3 dagen')) 'controle: geen oud nieuws'
"== Regels in de .txt voor Kliplab (DATUM, RECLAME)"
$sp1 = Split-ClipTxt "Kom naar de markt!`nDATUM: 20-12-2026`nRECLAME: Bakkerij Jansen`n#venlo"
Check ($sp1.Tot -eq [datetime]'2026-12-20' -and $sp1.Reclame -eq $true -and $sp1.Merk -eq 'Bakkerij Jansen' -and $sp1.Text -notmatch 'DATUM|RECLAME' -and $sp1.Text -match 'Kom naar de markt') 'DATUM en RECLAME gelezen en uit de posttekst gehaald'
$sp2 = Split-ClipTxt "YOUTUBE-TITEL: Vacature`nTEKST:`nWij zoeken jou!`nTOT: 31 december 2026`n---`nvoetnoot"
Check ($sp2.Tot -eq [datetime]'2026-12-31' -and $sp2.Text -eq 'Wij zoeken jou!' -and $sp2.Title -eq 'Vacature') 'TOT met de maand voluit, in het vaste formaat'
$sp3 = Split-ClipTxt "Tot: morgen!`nGEEN RECLAME"
Check ($null -eq $sp3.Tot -and $sp3.Reclame -eq $false -and $sp3.Text -eq 'Tot: morgen!') 'geen datum: de regel blijft gewone tekst; GEEN RECLAME gelezen'
$sp4 = Split-ClipTxt "Gewone tekst`nmet twee regels #test"
Check ($sp4.Text -eq "Gewone tekst`nmet twee regels #test" -and $null -eq $sp4.Reclame) 'tekst zonder Kliplab-regels blijft precies gelijk'
Check ((ConvertFrom-NlDatum '2026-12-20') -eq [datetime]'2026-12-20' -and (ConvertFrom-NlDatum '20/12/2026') -eq [datetime]'2026-12-20' -and (ConvertFrom-NlDatum '20-12-26') -eq [datetime]'2026-12-20' -and -not (ConvertFrom-NlDatum 'morgen')) 'datums zoals mensen ze typen'
"== Evenementen voor klanten: eerst wat het eerst is, daarna niet meer"
$ev = New-Kanaal 'Markt Venlo' @{ Onderwerp = 'evenementen'; Bron = 'telefoon'; Doel = 'klanten'; Regel = 'www.marktvenlo.nl' }
Use-Kanaal $ev
$inv = [Globalization.CultureInfo]::InvariantCulture
Zet-Video '1 - Kerstmarkt' ("Kerstmarkt!`nDATUM: " + (Get-Date).AddDays(7).ToString('yyyy-MM-dd', $inv)) 60
Zet-Video '2 - Braderie' ("Braderie morgen`nDATUM: " + (Get-Date).AddDays(1).ToString('yyyy-MM-dd', $inv)) 50
Zet-Video '3 - Voorbij' ("Was leuk`nDATUM: " + (Get-Date).AddDays(-1).ToString('yyyy-MM-dd', $inv)) 40
Zet-Video '4 - Zonder datum' "Altijd welkom" 30
$all = @(Get-AllClips); $q = @(Get-Queue $all)
Check ((@($q | ForEach-Object { $_.Title }) -join '|') -eq 'Braderie|Kerstmarkt|Zonder datum') "eerste datum eerst, zonder datum achteraan: $(@($q | ForEach-Object { $_.Title }) -join ', ')"
Check ((@($all | Where-Object { $_.Title -eq 'Voorbij' })[0]).Probleem -match 'datum voorbij') 'datum voorbij: wordt niet meer gepost'
Check ((Get-Checks $all) -match 'zonder datum') 'controle: meldt een video zonder datum'
$mk = New-UploadMeta 'Braderie' ($q[0].Text) 'public' $q[0] | ConvertFrom-Json
Check ($mk.snippet.categoryId -eq '19' -and $mk.snippet.description -match 'www\.marktvenlo\.nl') 'categorie evenementen, website onder de post'
Check ((Get-TikTokTekst $q[0]) -match 'marktvenlo' -and (Get-InstaCaption $q[0]) -match 'marktvenlo') 'klanten: vaste regel ook op TikTok en Instagram'
"== Sponsors: reclame herkenbaar"
$sk = New-Kanaal 'Review kanaal' @{ Onderwerp = 'tech'; Bron = 'telefoon'; Doel = 'sponsors' }
Use-Kanaal $sk
Zet-Video '1 - Met regel' "Deze koptelefoon is top`nRECLAME: Sony" 60
Zet-Video '2 - Kortingscode' "Gebruik mijn kortingscode FREDDY10!" 50
Zet-Video '3 - Al gemeld' "#adv Nieuwe muis getest" 40
Zet-Video '4 - Geen reclame' "Mijn eigen setup, zelf gekocht. Geen sponsor.`nGEEN RECLAME" 30
$all = @(Get-AllClips)
$r1 = @($all | Where-Object { $_.Title -eq 'Met regel' })[0]; $r2 = @($all | Where-Object { $_.Title -eq 'Kortingscode' })[0]
$r3 = @($all | Where-Object { $_.Title -eq 'Al gemeld' })[0]; $r4 = @($all | Where-Object { $_.Title -eq 'Geen reclame' })[0]
Check ($r1.Reclame -and $r1.Text -match '^#adv ' -and -not $r1.Probleem -and $r1.Merk -eq 'Sony') 'RECLAME-regel: #adv vooraan in de tekst'
Check ($r2.Probleem -match 'lijkt reclame') 'kortingscode zonder melding: tegengehouden'
Check ($r3.Reclame -and ([regex]::Matches($r3.Text, '#adv').Count -eq 1)) 'al gemeld: niet dubbel'
Check (-not $r4.Reclame -and -not $r4.Probleem) 'GEEN RECLAME: gewoon posten'
$mr = New-UploadMeta $r1.Title $r1.Text 'public' $r1 | ConvertFrom-Json
Check ($mr.paidProductPlacementDetails.hasPaidProductPlacement -eq $true -and $mr.snippet.categoryId -eq '28') 'YouTube: betaalde productplaatsing gemeld'
Check ((New-UploadMeta 'x' 'y' 'public' $r4 | ConvertFrom-Json).PSObject.Properties.Name -notcontains 'paidProductPlacementDetails') 'geen reclame: geen melding'
Check ((Get-Checks $all) -match 'zijn reclame') 'controle: zegt welke video''s reclame zijn'
"== Familie: kinderen en niet openbaar"
$fam = New-Kanaal 'Onze familie' @{ Onderwerp = 'familievlog'; Bron = 'telefoon'; Doel = 'familie'; VoorKinderen = $true }
Use-Kanaal $fam
$pf = Get-KanaalProfiel
Check ($pf.VoorKinderen -and $pf.NietOpenbaar -and $script:Cfg.Privacy -eq 'unlisted') 'familievlog voor kinderen, YouTube standaard verborgen'
Check ((New-UploadMeta 'x' 'y' 'unlisted' | ConvertFrom-Json).status.selfDeclaredMadeForKids -eq $true) 'YouTube: gemaakt voor kinderen'
Save-Json $InstaFile ([pscustomobject]@{ IgId = '99'; IgNaam = 'familie' })
function Test-InstaGekoppeld { $true }
Set-Prop (Get-Koppeling $InstaFile) 'Auto' $true
$kj = Get-Koppeling $InstaFile; Set-Prop $kj 'Auto' $true; Save-Json $InstaFile $kj
Check (-not (Test-InstaAuto)) 'Instagram gaat niet vanzelf (via Kliplab altijd openbaar)'
$fout = ''; try { Set-InstaAuto $true } catch { $fout = $_.Exception.Message }
Check ($fout -match 'altijd openbaar') 'Instagram automatisch aanzetten kan niet, met uitleg'
Remove-Item function:Test-InstaGekoppeld
Check ((Get-KanaalWaarschuwingen) -match 'ontheffingsplicht' -and -not ((Get-KanaalWaarschuwingen) -match 'cvdm')) 'familie: uitleg ontheffingsplicht, geen registratiecheck'
"== Kinderkanaal en zelf een kleur kiezen"
$kin = New-Kanaal 'Kids' @{ Onderwerp = 'kinderen'; Bron = 'ai'; Doel = 'geld' }
Use-Kanaal $kin
Check ((Get-KanaalProfiel).VoorKinderen -and -not (Get-KanaalProfiel).AiLabel) 'kinderkanaal: altijd voor kinderen; tekenfilm zonder AI-label'
Set-KanaalSoort $script:Cfg @{ Onderwerp = 'kinderen'; Bron = 'ai'; Doel = 'geld'; Kleur = 'paars' }; Save-Cfg
Check ((Get-KanaalProfiel).Kleur -eq 'paars' -and (Get-KanaalProfiel).A1 -eq '#A78BFA') 'eigen kleur gekozen'
"== Goed om te weten"
Check ((Get-KanaalWaarschuwingen (Get-KanaalProfiel ([pscustomobject]@{ Onderwerp = 'geld' }))) -match 'AFM') 'geld en beleggen: regels van de AFM'
Check ((Get-KanaalWaarschuwingen (Get-KanaalProfiel ([pscustomobject]@{ Onderwerp = 'muziek' }))) -match 'claim') 'muziek: kans op een claim'
Check ((Get-KanaalWaarschuwingen (Get-KanaalProfiel ([pscustomobject]@{ Onderwerp = 'vlog'; Doel = 'sponsors' }))) -match 'registratiecheck') 'geld verdienen: registratiecheck van het Commissariaat voor de Media'
"== Leren per soort"
Use-Kanaal $slug
Check ((Get-Lengtegroep 50) -eq '45 tot 60 s' -and (Get-Lengtegroep 20) -eq 'korter dan 30 s' -and (Get-Lengtegroep 100) -eq 'langer dan 90 s') 'lengtegroepen voor uitlegvideo''s'
Check ((@(Get-Hashtags '#Nieuws #shorts #uitleg #adv #nieuws') -join ',') -eq 'nieuws,uitleg') 'hashtags: klein, zonder algemene, zonder dubbele'
$hr = 1..12 | ForEach-Object { [pscustomobject]@{ AnViews = 100; Engaged = $(if ($_ % 2) { 70 } else { 30 }); Views = 100; Hashtags = @('nieuws', $(if ($_ % 2) { 'politiek' } else { 'economie' })); Game = ''; Lengte = ''; Hooksoort = ''; Zoom = ''
    Titel = "Uitleg $_"; Uur = 19; Dag = 'za'; Likes = 0; Id = "u$_"; Procent = 60.0; Delen = 0; Abonnees = 0; IgViews = 0; IgKijk = 0.0; Gekozen = $false; Label = ''; Soort = ''; Start = ''; Ondertitels = ''; Score = -1 } }
$hs = Get-HashtagStand $hr
Check (@($hs.beste)[0] -eq 'politiek' -and $hs.groepen['politiek'].bleef -eq 70 -and $hs.gemiddeld -eq 50) 'hashtag die kijkers vasthoudt: #politiek'
Check (@(Get-TrendGames $hr)[0] -eq '#nieuws') 'populaire Shorts per onderwerp: je meest gebruikte hashtags'
$fg = (@(Format-Geleerd (Update-Geleerd $hr)) -join ' ')
Check ($fg -match '#politiek' -and $fg -notmatch 'Hooktekst' -and $fg -notmatch 'Zoom') "wat Kliplab leert: hashtags, geen hooktekst of zoom bij eigen video's"
Check ($GeleerdFile -like ('*' + $slug + '*geleerd.json') -and (Test-Path -LiteralPath $GeleerdFile)) 'dit kanaal leert apart'
Check ((Format-Stats $hr) -match 'Per hashtag' -and (Format-Stats $hr) -notmatch 'per game') 'cijfers: per hashtag, niet per game'
"== Op weg naar het partnerprogramma"
$d1 = Get-YppDrempels ([datetime]'2026-12-13'); $d2 = Get-YppDrempels ([datetime]'2027-02-01')
Check ($d1.Uren -eq 4000 -and $d1.Shorts -eq 10000000 -and $d2.Uren -eq 8000 -and $d2.Shorts -eq 20000000 -and $d2.Abonnees -eq 1000) 'drempels voor en vanaf 1 februari 2027'
function Invoke-RestMethod { param($Uri, $Headers, $TimeoutSec)
    if ($Uri -like '*channels?*') { return [pscustomobject]@{ items = @([pscustomobject]@{ statistics = [pscustomobject]@{ subscriberCount = '312'; hiddenSubscriberCount = $false } }) } }
    return [pscustomobject]@{ columnHeaders = @([pscustomobject]@{ name = 'creatorContentType' }, [pscustomobject]@{ name = 'views' }, [pscustomobject]@{ name = 'estimatedMinutesWatched' })
        rows = @(@('SHORTS', 1500000, 90000), @('VIDEO_ON_DEMAND', 2000, 6000)) }
}
$v = Get-YppVoortgang 'nep-token'
Remove-Item function:Invoke-RestMethod
Check ($v.Abonnees -eq 312 -and $v.Uren -eq 100 -and $v.Shorts -eq 1500000 -and -not $v.Fout) "stand: abonnees, kijkuren zonder Shorts, Shorts-weergaven ($($v.Abonnees), $($v.Uren), $($v.Shorts))"
$fv = (Format-YppVoortgang $v) -join ' '
Check ($fv -match '312 van 1\.000' -and $fv -match 'schatting' -and $fv -match 'YouTube Studio') "in gewone taal, met de kanttekening"
"== Terug naar het hoofdkanaal"
Use-Kanaal ''
$kl = @(Get-Kanalen)
Check ((Get-KanaalProfiel).Onderwerp -eq 'gamen' -and @($kl | Where-Object { $_.Slug -eq $slug })[0].Profiel.Kleur -eq 'oranje' -and $kl[0].Profiel.Kleur -eq 'limoen') 'hoofdkanaal blijft gamen; de lijst kent de kleur van elk kanaal'

"=================== Viraal: score, beste posttijd en cijfers (Clip-poster) ==================="
$env:CLIPPOSTER_TESTROOT = New-TestRoot 'clipposter-test-4'
. $src -GeenVenster
function Zet-Info([string]$naam, [int]$score, [string]$soort, [bool]$teaser) {
    $o = [ordered]@{ versie = 1; naam = $naam; soort = $soort; score = $score; label = $(if ($score -ge 70) { 'Top' } elseif ($score -ge 45) { 'Goed' } else { 'Zwak' }); hook = 'Hook van ' + $naam; teaser = $teaser; ondertitels = $true; duur = 21.5 }
    [IO.File]::WriteAllText((Join-Path $SocialsDir ($naam + ' - info.json')), (([pscustomobject]$o) | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
}
# Drie Arma-clips met een score: een zwakke, een goede en een top-clip.
Zet-Info 'Replay 2026-11-16 15-14-01 moment 01' 20 'druk gesprek met elkaar' $false
Zet-Info 'Replay 2026-11-16 15-14-01 moment 02' 55 'praten met anderen' $false
Zet-Info 'Replay 2026-11-17 21-23-08 moment 09' 92 'lachen of gillen' $true
$all = @(Get-AllClips); $q = @(Get-Queue $all)
$zwak = $all | ? Key -eq '2026-11-16 15-14-01 m01'
Check ($zwak.Score -eq 20 -and $zwak.Zwak) 'score uit info.json, onder de 30 = zwak'
Check (-not ($q.Key -contains '2026-11-16 15-14-01 m01')) 'zwakke clip niet in de wachtrij'
Check (($all | ? Key -eq '2026-11-17 21-23-08 m09').Hook -eq 'Hook van Replay 2026-11-17 21-23-08 moment 09') 'hooktekst gelezen'
Check (@($all | ? { $_.Score -lt 0 }).Count -gt 10) 'clips zonder info.json: score onbekend, gewoon in de rij'
Check ((Get-Checks $all) -match 'zwakke clips' ) 'controle meldt zwakke clips'
# Een uitspraak die je eerst zelf moet horen: ook een Top-clip gaat dan niet vanzelf online.
$nkPad = Join-Path $SocialsDir 'Replay 2026-11-17 21-23-08 moment 09 - info.json'
$nkOud = [IO.File]::ReadAllText($nkPad)
$nkObj = $nkOud | ConvertFrom-Json
$nkObj | Add-Member -NotePropertyName nakijken -NotePropertyValue @('bedreiging')
[IO.File]::WriteAllText($nkPad, ($nkObj | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
$nkAll = @(Get-AllClips); $nkClip = $nkAll | ? Key -eq '2026-11-17 21-23-08 m09'
Check ($nkClip.Score -eq 92 -and $nkClip.Zwak -and $nkClip.ZwakReden -like 'eerst zelf luisteren*' -and -not (@(Get-Queue $nkAll).Key -contains '2026-11-17 21-23-08 m09')) 'Top-clip met een uitspraak om na te kijken: niet in de wachtrij, met de reden'
[IO.File]::WriteAllText($nkPad, $nkOud, (New-Object System.Text.UTF8Encoding($false)))
# Gevonden toen de clip al online stond: niet vanzelf naar Instagram of TikTok, en Controle van de wachtrij zegt het.
$nkS = Get-State '2026-11-17 21-23-08 m09'; $nkS.youtube = 'nkOnline'; $nkS.datum = (Get-Date).ToString('yyyy-MM-dd HH:mm'); Set-Prop $nkS 'instaPogingen' 1; Save-Status
$nkTt = @(Get-TikTokBeste @(Get-AllClips)).Clip.Key -contains '2026-11-17 21-23-08 m09'; $nkIg = (Get-InstaHerkansing @(Get-AllClips)).Key
$nkObj | Add-Member -NotePropertyName nakijkOnline -NotePropertyValue (Get-Date).ToString('yyyy-MM-dd')
[IO.File]::WriteAllText($nkPad, ($nkObj | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
$nkAll = @(Get-AllClips); $nkClip = $nkAll | ? Key -eq '2026-11-17 21-23-08 m09'
Check ($nkTt -and $nkIg -eq '2026-11-17 21-23-08 m09' -and $nkClip.Gepost -and -not $nkClip.Nakijken -and $nkClip.Uitspraak -match 'bedreiging') 'al online en iets gevonden: de clip onthoudt de reden'
Check (-not (@(Get-TikTokBeste $nkAll).Clip.Key -contains $nkClip.Key) -and $null -eq (Get-InstaHerkansing $nkAll)) 'al online en iets gevonden: niet voorgesteld voor TikTok, niet opnieuw naar Instagram'
Check ((Invoke-TikTokTelKeuze $nkClip).Uitleg -match 'Luister de clip eerst') 'al online en iets gevonden: kiezen op de telefoon stuurt niets'
Check (@((Get-Checks $nkAll) -match '1 clip staat al online terwijl.*moment 09: mogelijk bedreiging').Count -eq 1 -and (Get-UitspraakOnlineTekst $nkAll (Get-Date).AddDays(31)) -eq '') 'al online en iets gevonden: Controle van de wachtrij noemt hem, 30 dagen lang'
$nkObj.PSObject.Properties.Remove('nakijkOnline'); [IO.File]::WriteAllText($nkPad, ($nkObj | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
Check (-not (Get-AllClips | ? Key -eq '2026-11-17 21-23-08 m09').Uitspraak) 'reden van voor het posten: die heb je zelf laten gaan, geen melding'
$nkS = Get-State '2026-11-17 21-23-08 m09'; $nkS.youtube = ''; $nkS.datum = ''; Set-Prop $nkS 'instaPogingen' 0; Save-Status
[IO.File]::WriteAllText($nkPad, $nkOud, (New-Object System.Text.UTF8Encoding($false)))
# Kliplab zegt ook waarom een clip zwak is (uit info.json, ook bij clips die er al stonden).
Check ((Get-ZwakReden ([pscustomobject]@{ keuze = 'rustig'; menu = 0 })) -eq 'geen lach, gil of harde roep gehoord') 'reden zwak: geen hoogtepunt'
Check ((Get-ZwakReden ([pscustomobject]@{ keuze = 'rustig'; menu = 0.4 })) -like 'veel menu*') 'reden zwak: menu in beeld'
Check ((Get-ZwakReden ([pscustomobject]@{ keuze = 'teaser'; menu = 0; kaart = 1 })) -like '*landkaart*' -and (Get-ZwakReden ([pscustomobject]@{ keuze = 'rustig'; menu = 0; kaart = 0.3 })) -like 'geen lach*') 'reden zwak: bijna alleen de landkaart in beeld'
Check ((Get-NakijkReden ([pscustomobject]@{ score = 100; nakijken = @('bedreiging') })) -match 'zelf luisteren.*bedreiging' -and (Get-NakijkReden ([pscustomobject]@{ nakijken = @() })) -eq '' -and (Get-NakijkReden ([pscustomobject]@{ score = 100 })) -eq '' -and (Get-NakijkReden $null) -eq '') 'eerst zelf luisteren: alleen als er iets gevonden is'
Check ((Get-ZwakReden ([pscustomobject]@{ keuze = 'rustig'; gesprek = '4' })) -eq 'gesprek niet sterk genoeg, 4 van 10') 'reden zwak: gesprek'
Check ((Get-ZwakReden ([pscustomobject]@{ keuze = 'direct'; claude = '3' })) -eq 'Claude gaf een 3 van 10') 'reden zwak: laag cijfer van Claude'
Check ((Get-ZwakReden ([pscustomobject]@{ keuze = 'direct'; claude = '10' })) -like 'start en hoogtepunt*' -and (Get-ZwakReden $null) -eq '') 'reden zwak: anders de algemene reden, zonder gegevens leeg'
Check ($zwak.ZwakReden -and -not @($all | ? Key -eq '2026-11-17 21-23-08 m09')[0].ZwakReden -and (@(Get-Checks $all) -match 'zwakke clips.*Waarom: 1 keer ')) 'clip en controle zeggen waarom hij zwak is'
"=================== Privélijst: wat niet vanzelf online mag ==================="
# (Alleen neutrale testwoorden: deze repository is openbaar.)
$pvMap = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-prive-test'
Remove-Item -Recurse -Force $pvMap -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force $pvMap | Out-Null
Check (-not (Prive-Lees $pvMap).Aan) 'privélijst: zonder lijst staat de controle uit'
[void](Prive-Bewaar $pvMap "# uitleg`n`nVakantie: camping, tent, caravan*, *weer`nViktor`nOud huis; Dorpsstraat 12`nVakantie: ijsje")
$pv = Prive-Lees $pvMap
Check ($pv.Aan -and $pv.Aantal -eq 8 -and @($pv.Groepen).Count -eq 2 -and @($pv.Groepen)[0].Naam -eq 'Vakantie') "privélijst: onderwerpen en losse woorden ($($pv.Aantal))"
foreach ($z in 'Wij gaan naar de camping!', 'CAMPINGS', 'de cam ping was vol', 'twee tenten', 'een ijsje', 'bij het caravanpark', 'wat een hondenweer') { Check (@(Prive-Zoek $pv $z) -contains 'Vakantie') "gevonden: $z" }
foreach ($z in 'dat zei Victor net', 'Viktór!', "Viktor' auto", 'in het oude huis', 'ons oudhuis', 'dorpsstraat 12 dus') {
    $h = @(Prive-Zoek $pv $z); $verwacht = ($z -ne 'in het oude huis'); Check (($h.Count -eq 1 -and $h[0] -eq '') -eq $verwacht) "losse woorden, $(if ($verwacht) { 'gevonden' } else { 'andere vorm niet' }): $z"
}
foreach ($z in 'schiet hem neer bij de basis', 'weerstand is zinloos', 'potent', 'dorpsstraat 120', 'de intentie', '', 'pak de auto en rijd weg') { Check (@(Prive-Zoek $pv $z).Count -eq 0) "niet gevonden: $z" }
Check (-not (Prive-Bewaar $pvMap (Prive-LeesTekst $pvMap)) -and (Prive-Lees $pvMap).Stempel -eq $pv.Stempel) 'privélijst: zonder wijziging bewaren verandert niets (goedkeuringen blijven gelden)'
Check ((Prive-Sleutel 'C:/x/Kliplab 2026-12-20 20-06-50 moment 01 - staand.mp4') -eq '2026-12-20 20-06-50 moment 01' -and (Prive-Sleutel '/x/Replay 2026-12-20 20-06-50 - staand.mp4') -eq '2026-12-20 20-06-50') 'gesproken tekst: een naam per moment'

# Beluisteren van clips die klaarstaan: nieuwste eerst, een per ronde, hooguit 3 keer proberen, geen lijst = niets doen.
$pvS = Join-Path $pvMap 'clips'; $pvV = Join-Path $pvS 'Vandaag posten'; New-Item -ItemType Directory -Force $pvV | Out-Null
$i = 0
foreach ($n in 'Kliplab 2026-12-20 20-06-50 moment 01 - staand', 'Kliplab 2026-12-21 20-06-50 moment 02 - staand', 'Vandaag posten/1 - Iets') {
    $f = Join-Path $pvS ($n + '.mp4'); [IO.File]::WriteAllText($f, 'xx'); $i++
    $fi = Get-Item -LiteralPath $f; $fi.LastWriteTime = (Get-Date).AddDays(-10 + $i)
}
$script:pvGehoord = @()
$pvL = { param($p) $script:pvGehoord += (Split-Path $p -Leaf); if ($p -match 'moment 02') { return $null }; if ($p -match 'moment 01') { return 'we stonden op de camping' }; return '' }
$pvM = @(Prive-Mappen $pvS (Join-Path $pvMap 'Posten') '')
$pvR = @(1..6 | ForEach-Object { Prive-LuisterKlaar -CfgMap $pvMap -Mappen $pvM -Luister $pvL })
Check ($script:pvGehoord[0] -eq '1 - Iets.mp4' -and $pvR.Count -eq 5 -and @($pvR | Where-Object { $_.Gelukt }).Count -eq 2 -and @($script:pvGehoord -match 'moment 02').Count -eq 3) "beluisteren: nieuwste eerst, mislukt hooguit 3 keer ($($pvR.Count) keer)"
$pc1 = Prive-Controleer $pvMap $pv (Join-Path $pvS 'Kliplab 2026-12-20 20-06-50 moment 01 - staand.mp4') 'Titel' 'Tekst' ''
$pc2 = Prive-Controleer $pvMap $pv (Join-Path $pvS 'Kliplab 2026-12-21 20-06-50 moment 02 - staand.mp4') 'Titel' 'Tekst' ''
$pc3 = Prive-Controleer $pvMap $pv (Join-Path $pvV '1 - Iets.mp4') 'Titel' 'Tekst' ''
Check ($pc1.Soort -eq 'gevonden' -and $pc1.Reden -match 'gezegd \(Vakantie\)' -and $pc1.Reden -notmatch 'camping') 'gezegd: gevonden, met het onderwerp en zonder het woord'
Check ($pc2.Soort -eq 'onbekend' -and $pc2.Reden -match 'lukte niet' -and $pc3.Soort -eq '') 'niet te beluisteren: zelf nakijken; niets gezegd: in orde'
Check ((Prive-Controleer $pvMap $pv (Join-Path $pvV '1 - Iets.mp4') 'Naar de camping' '' '').Reden -match 'in de titel' -and (Prive-Controleer $pvMap $pv (Join-Path $pvV '1 - Iets.mp4') '' '' 'In de tent').Reden -match 'hooktekst') 'ook in de titel en de hooktekst'
$vi1 = '{"gezegd":[{"s":3,"w":"camping"},{"s":12,"w":"hallo"},{"s":40,"w":"tent"}]}' | ConvertFrom-Json
Check ((Prive-Gezegd $vi1 10 30) -eq 'hallo' -and $null -eq (Prive-Gezegd ('{"woorden":[]}' | ConvertFrom-Json) 0 30) -and (Prive-Gezegd ('{"gezegd":[]}' | ConvertFrom-Json) 0 30) -eq '') 'alleen wat in de clip valt; niet uitgeschreven is niet hetzelfde als stil'
foreach ($f in Get-ChildItem (Join-Path $pvMap 'gesproken')) { $f.LastWriteTime = (Get-Date).AddDays(-40) }
Remove-Item -LiteralPath (Join-Path $pvV '1 - Iets.mp4'); Prive-Opruimen $pvMap $pvM
Check (@(Get-ChildItem (Join-Path $pvMap 'gesproken')).Count -eq 2) 'gesproken tekst van een clip die weg is wordt opgeruimd'
Remove-Item -Recurse -Force $pvMap -ErrorAction SilentlyContinue

# De wachtrij: alle clips onbekend = niets vanzelf; beluisterd en in orde = weer in de wachtrij; gevonden = Te keuren.
$pvQ0 = @(Get-Queue @(Get-AllClips)).Count
Check ($pvQ0 -gt 2) 'privélijst leeg: wachtrij zoals altijd'
[void](Prive-Bewaar $script:TelefoonMap 'Vakantie: camping')
$pvA = @(Get-AllClips)
Check (@(Get-Queue $pvA).Count -eq 0 -and @($pvA | Where-Object { $_.Prive -eq 'onbekend' }).Count -ge $pvQ0 -and (Get-NakijkTekst $pvA) -match 'nog beluisterd') 'nog niet beluisterd: niets gaat vanzelf online'
Check (@(@(Get-Checks $pvA) -match 'wordt nog beluisterd').Count -eq 0) 'Controle: een regel voor alles wat nog beluisterd wordt, niet per clip'
foreach ($c in $pvA) { Prive-BewaarGesproken $script:TelefoonMap $c.Mp4 'gewoon een potje' }
Check (@(Get-Queue @(Get-AllClips)).Count -eq $pvQ0) 'beluisterd en niets gevonden: alles weer in de wachtrij'
$pvC = @(Get-Queue @(Get-AllClips) | Where-Object { $_.Bron -eq 'Socials' })[0]
Prive-BewaarGesproken $script:TelefoonMap $pvC.Mp4 'toen op de camping'
$pvA = @(Get-AllClips); $pvX = $pvA | Where-Object { $_.Key -eq $pvC.Key }
Check ($pvX.Prive -eq 'gevonden' -and $pvX.Probleem -match 'privélijst.*Vakantie' -and $pvX.Nakijken -and -not (@(Get-Queue $pvA).Key -contains $pvC.Key) -and @(Get-Queue $pvA).Count -eq ($pvQ0 - 1)) 'gevonden: niet in de wachtrij, met de reden'
$pvN = (Split-Path $pvC.Mp4 -Leaf) -replace ' - staand\.mp4$', ''
[void](Telefoon-PcKeuze $script:TelefoonMap $SocialsDir $SocialsDir $pvN 'goed')
Check (@(Get-Queue @(Get-AllClips)).Key -contains $pvC.Key) 'zelf goedgekeurd (keuren op de telefoon staat uit): mag online'
Start-Sleep -Milliseconds 50
[void](Prive-Bewaar $script:TelefoonMap "Vakantie: camping`ntent")
Check (-not (@(Get-Queue @(Get-AllClips)).Key -contains $pvC.Key)) 'lijst veranderd na het goedkeuren: Kliplab vraagt het opnieuw'
Reload-State; $pvSt = Get-State $pvC.Key; $pvOud = $pvSt | ConvertTo-Json
Set-Prop $pvSt 'youtube' 'abc'; Set-Prop $pvSt 'instaPogingen' 1; Set-Prop $pvSt 'datum' (Get-Date -Format 'yyyy-MM-dd HH:mm'); Save-Status
Check ($null -eq (Get-InstaHerkansing @(Get-AllClips))) 'staat hij al op YouTube: niet vanzelf nog naar Instagram'
[void](Prive-Bewaar $script:TelefoonMap '')
$pvH = Get-InstaHerkansing @(Get-AllClips)
Check ($pvH -and $pvH.Key -eq $pvC.Key) 'zonder privélijst wel'
Reload-State; $script:Done.Remove($pvC.Key); Save-Status
Check (@(Get-Queue @(Get-AllClips)).Count -eq $pvQ0) 'lijst leeggemaakt: alles zoals het was'
Remove-Item -Recurse -Force (Join-Path $script:TelefoonMap 'gesproken'), (Prive-Pad $script:TelefoonMap), (Telefoon-Pad $script:TelefoonMap) -ErrorAction SilentlyContinue
# Beluisteren lukte 3 keer niet: de clip blijft in de wachtrij, maar Kliplab zegt dat hij niet gecontroleerd is.
$nbP = Prive-GesprokenPad $script:TelefoonMap $pvC.Mp4; New-Item -ItemType Directory -Force (Split-Path $nbP -Parent) | Out-Null
[IO.File]::WriteAllText(($nbP + '.fout'), '2'); $nb2 = @((Get-Checks @(Get-AllClips)) -match 'niet gecontroleerd op uitspraken').Count
[IO.File]::WriteAllText(($nbP + '.fout'), '3'); $nbA = @(Get-AllClips); $nb3 = @((Get-Checks $nbA) -match 'niet gecontroleerd op uitspraken')
Check ($nb2 -eq 0 -and $nb3.Count -eq 1 -and $nb3[0] -match [regex]::Escape($pvN) -and @(Get-Queue $nbA).Key -contains $pvC.Key) 'beluisteren opgegeven: Controle van de wachtrij noemt de clip'
Prive-BewaarGesproken $script:TelefoonMap $pvC.Mp4 'gewoon een potje'
Check (@((Get-Checks @(Get-AllClips)) -match 'niet gecontroleerd op uitspraken').Count -eq 0) 'alsnog beluisterd: de melding is weg'
Remove-Item -Recurse -Force (Join-Path $script:TelefoonMap 'gesproken')
$pvMs = [IO.File]::ReadAllText((Join-Path $repo 'Kliplab/app/maak-staand.ps1'))
Check ($pvMs -match 'Prive-BewaarGesproken \$cfgMap \$doel' -and $pvMs -match 'Prive-LuisterKlaar -CfgMap \$cfgMap') 'maak-staand bewaart wat er gezegd wordt en beluistert clips die klaarstaan'

# Uitspraken in clips die al klaarstonden voordat Kliplab daarop controleerde.
$usMap = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-uitspraak-test'
Remove-Item -Recurse -Force $usMap -ErrorAction SilentlyContinue
$usS = Join-Path $usMap 'clips'; New-Item -ItemType Directory -Force $usS | Out-Null
$usK = Join-Path $usMap 'nagekeken.txt'
function Us-Clip([string]$n, [string]$label, [string]$extra = '') {
    [IO.File]::WriteAllText((Join-Path $usS ($n + ' - staand.mp4')), 'x')
    [IO.File]::WriteAllText((Join-Path $usS ($n + ' - info.json')), ('{"naam":"' + $n + '","score":64,"label":"' + $label + '","edits":["balken"]' + $extra + '}'))
}
function Us-Info([string]$n) { return [IO.File]::ReadAllText((Join-Path $usS ($n + ' - info.json'))) | ConvertFrom-Json }
Us-Clip 'Kliplab 2026-12-27 20-00-00 moment 05' 'Goed'                    # fout, nog niet beluisterd
Us-Clip 'Kliplab 2026-12-27 20-00-00 moment 09' 'Zwak'                    # gaat niet vanzelf online: als laatste
Us-Clip 'Kliplab 2026-12-26 18-30-48 moment 01' 'Top'                     # al beluisterd, niets aan de hand
Us-Clip 'Kliplab 2026-12-26 18-30-48 moment 02' 'Top'                     # al gepost
Us-Clip 'Kliplab 2026-12-26 18-30-48 moment 03' 'Top'                     # zelf goedgekeurd
Us-Clip 'Kliplab 2026-12-26 18-30-48 moment 04' 'Top' ',"nakijken":["bedreiging"],"nakijkCheck":0'   # reden van eerder blijft
Us-Clip 'Kliplab 2026-12-25 12-00-00' 'Top'                               # beluisteren lukt niet
Us-Clip 'Kliplab 2026-12-28 12-00-00' 'Top' (',"nakijken":[],"nakijkCheck":' + $script:NakijkVersie)   # nieuwe clip: al gecontroleerd
[IO.File]::WriteAllText((Join-Path $usMap 'telefoon.json'), '{"Aan":true,"Clips":{"Kliplab 2026-12-26 18-30-48 moment 03":{"Status":"goed"}}}')
foreach ($n in '01', '04') { Prive-BewaarGesproken $usMap (Join-Path $usS "Kliplab 2026-12-26 18-30-48 moment $n - staand.mp4") 'gewoon een potje' }
$script:usGehoord = @()
$usArg = @{ CfgMap = $usMap; Socials = $usS; KlaarPad = $usK; Gepost = @{ '2026-12-26 18-30-48 m02' = $true }
    Luister = { param($p) $script:usGehoord += ((Split-Path $p -Leaf) -replace ' - staand\.mp4$', ''); if ($p -match '12-25') { return $null }; if ($p -match 'moment 05') { return 'dit is niet netjes' }; return '' }
    Beoordeel = { param($p) if ([IO.File]::ReadAllText($p) -match 'niet netjes') { @{ Soorten = @('discriminatie') } } else { @{ Soorten = @() } } } }
$us1 = @(Uitspraak-ControleerKlaar @usArg)
Check ($script:usGehoord.Count -eq 1 -and $script:usGehoord[0] -like '*moment 05' -and @($us1 | Where-Object { $_.Gevonden -and $_.Naam -like '*12-27*moment 05' }).Count -eq 1) 'uitspraken: eerst de nieuwste clip die vanzelf online kan, een per ronde beluisteren'
$usI = Us-Info 'Kliplab 2026-12-27 20-00-00 moment 05'
Check ((Get-NakijkReden $usI) -match 'discriminatie' -and $usI.score -eq 64 -and @($usI.edits)[0] -eq 'balken') 'uitspraken: de clip gaat niet vanzelf online, de rest van de gegevens blijft'
Check ((Us-Info 'Kliplab 2026-12-26 18-30-48 moment 01').nakijkCheck -eq $script:NakijkVersie -and (Get-NakijkReden (Us-Info 'Kliplab 2026-12-26 18-30-48 moment 01')) -eq '' -and (Get-NakijkReden (Us-Info 'Kliplab 2026-12-26 18-30-48 moment 04')) -match 'bedreiging') 'uitspraken: al beluisterd is meteen klaar, een eerdere reden blijft staan'
1..6 | ForEach-Object { $null = @(Uitspraak-ControleerKlaar @usArg) }
Check (@($script:usGehoord -like '*12-25*').Count -eq 3 -and $script:usGehoord[-1] -like '*moment 09' -and $script:usGehoord[-2] -like '*moment 02' -and $script:usGehoord.Count -eq 6) "uitspraken: mislukt hooguit 3 keer, dan wat al online staat, zwak als laatste ($($script:usGehoord -join ', '))"
Check (-not ((Us-Info 'Kliplab 2026-12-26 18-30-48 moment 03').PSObject.Properties.Name -contains 'nakijkCheck')) 'uitspraken: zelf goedgekeurd blijft zoals hij is'
$usO = Us-Info 'Kliplab 2026-12-26 18-30-48 moment 02'
Check ($usO.nakijkCheck -eq $script:NakijkVersie -and -not ($usO.PSObject.Properties.Name -contains 'nakijkOnline') -and $usO.score -eq 64) 'uitspraken: wat al online staat wordt ook beluisterd; niets gevonden, dan geen melding'
# Gevonden in een clip die al online staat: met de dag erbij. Stond de reden er al voor het posten, dan heb je hem zelf laten gaan.
Us-Clip 'Kliplab 2026-12-26 18-30-48 moment 05' 'Top'; Us-Clip 'Kliplab 2026-12-26 18-30-48 moment 06' 'Top' ',"nakijken":["bedreiging"]'
Prive-BewaarGesproken $usMap (Join-Path $usS 'Kliplab 2026-12-26 18-30-48 moment 06 - staand.mp4') 'gewoon een potje'
$usArg.Gepost['2026-12-26 18-30-48 m05'] = $true; $usArg.Gepost['2026-12-26 18-30-48 m06'] = $true
$us5 = @(Uitspraak-ControleerKlaar @usArg)
Check ((Us-Info 'Kliplab 2026-12-26 18-30-48 moment 05').nakijkOnline -match '^\d{4}-\d\d-\d\d$' -and @($us5 | Where-Object { $_.Online -and $_.Gevonden }).Count -eq 1 -and -not ((Us-Info 'Kliplab 2026-12-26 18-30-48 moment 06').PSObject.Properties.Name -contains 'nakijkOnline')) 'uitspraken: gevonden in een clip die al online staat krijgt de datum, een eerdere reden niet'
$null = @(Uitspraak-ControleerKlaar @usArg)
Check (Test-Path -LiteralPath $usK) 'uitspraken: daarna klaar'
Us-Clip 'Kliplab 2026-12-28 13-00-00' 'Top'; $null = @(Uitspraak-ControleerKlaar @usArg)
Check ($script:usGehoord[-1] -like '*12-28 13-00-00') 'uitspraken: komt er een clip bij zonder controle, dan kijkt Kliplab die ook na'
Remove-Item -Recurse -Force $usMap -ErrorAction SilentlyContinue
$usPy = [regex]::Match([IO.File]::ReadAllText((Join-Path $repo 'Kliplab/app/viraal.py')), '(?m)^NAKIJK_VERSIE = (\d+)').Groups[1].Value
Check ($usPy -eq [string]$script:NakijkVersie -and $pvMs -match 'Uitspraak-ControleerKlaar -CfgMap' -and $pvMs -match '\$script:py -and \$ondertitelsAan') 'uitspraken: versie gelijk aan viraal.py, en maak-staand doet de controle alleen met ondertitels aan'

# Twee clips van hetzelfde moment (tijden van echte F9-clips van 22 december: ongeveer 5 seconden overlap).
function Zet-Moment([string]$naam, [int]$score, [string]$van, [string]$tot) {
    [IO.File]::WriteAllText((Join-Path $SocialsDir ($naam + ' - staand.mp4')), 'x'); [IO.File]::WriteAllText((Join-Path $SocialsDir ($naam + ' - tekst.txt')), "Test $naam`n`n#armareforger")
    [IO.File]::WriteAllText((Join-Path $SocialsDir ($naam + ' - info.json')), (@{ score = $score; label = 'Goed'; twitch = @{ van = $van; tot = $tot } } | ConvertTo-Json))
}
$ovN = 'Kliplab 2026-12-22 23-21-29', 'Kliplab 2026-12-22 23-22-02', 'Kliplab 2026-12-22 23-22-18'
Zet-Moment $ovN[0] 90 '2026-12-22T22:20:55.2Z' '2026-12-22T22:21:07.5Z'
Zet-Moment $ovN[1] 60 '2026-12-22T22:21:02.5Z' '2026-12-22T22:21:12.5Z'
Zet-Moment $ovN[2] 50 '2026-12-22T22:21:12.0Z' '2026-12-22T22:21:24.0Z'
$ovA = @(Get-AllClips); $ovQ = @(Get-Queue $ovA).Key
$ov2 = $ovA | ? Key -eq '2026-12-22 23-22-02'
Check ($ovQ -contains '2026-12-22 23-21-29' -and $ovQ -notcontains '2026-12-22 23-22-02' -and $ov2.Probleem -match 'zelfde moment als .*23-21-29') 'overlap: alleen de sterkste in de wachtrij, de andere met reden bij Overgeslagen'
Check ($ovQ -contains '2026-12-22 23-22-18') 'overlap: een halve seconde telt niet, en een overgeslagen clip houdt niets tegen'
Check (@((Get-Checks $ovA) -match 'zelfde moment als').Count -eq 1) 'overlap: Controle van de wachtrij meldt het'
Zet-Moment $ovN[0] 10 '2026-12-22T22:20:55.2Z' '2026-12-22T22:21:07.5Z'
Check ((@(Get-Queue (Get-AllClips)).Key) -contains '2026-12-22 23-22-02') 'overlap: een zwakke clip houdt de andere niet tegen'
Zet-Moment $ovN[0] 90 '2026-12-22T22:20:55.2Z' '2026-12-22T22:21:07.5Z'
$ovT = Telefoon-Lees $script:TelefoonMap; $ovT.Aan = $true; $ovT.Map = $SocialsDir; (Telefoon-Clip $ovT $ovN[1]).Status = 'goed'; Telefoon-Bewaar $script:TelefoonMap $ovT
$ovQ = @(Get-Queue (Get-AllClips)).Key
Check ($ovQ -contains '2026-12-22 23-22-02' -and $ovQ -notcontains '2026-12-22 23-21-29') 'overlap: wat je zelf goedkeurt gaat voor'
$ovT.Clips = [pscustomobject]@{}; Telefoon-Bewaar $script:TelefoonMap $ovT
$script:Cfg.OverlapOverslaan = $false; Save-Cfg
Check (@(@(Get-Queue (Get-AllClips)).Key | ? { $_ -like '2026-12-22 23-2*' }).Count -eq 3) 'overlap: uit te zetten'
$script:Cfg.OverlapOverslaan = $true; Save-Cfg
# "Pas posten na goedkeuring" aan: dan stond Kliplab stil met de melding "zet nieuwe clips klaar".
$ovT.VoorPosten = $true; Telefoon-Bewaar $script:TelefoonMap $ovT
$ovA = @(Get-AllClips); $ovN1 = Get-KeurWacht $ovA; $ovC = @(Get-Checks $ovA)
Check ($ovN1 -gt 3 -and @($ovC -match 'wachten op je goedkeuring').Count -eq 1 -and $ovC[0] -match ('^' + $ovN1 + ' clip')) "keuren verplicht: Controle zegt in een regel dat $ovN1 clips op je goedkeuring wachten"
Set-PostenZonderKeuren
$ovA = @(Get-AllClips)
Check ((Get-KeurWacht $ovA) -eq 0 -and @(Get-Queue $ovA).Key -contains '2026-12-22 23-21-29' -and (Telefoon-Lees $script:TelefoonMap).Aan) 'posten zonder keuren: clips weer in de wachtrij, keuren op de telefoon blijft aan'
$ovT = Telefoon-Lees $script:TelefoonMap; $ovT.Aan = $false; Telefoon-Bewaar $script:TelefoonMap $ovT
foreach ($n in $ovN) { Remove-Item -LiteralPath (Join-Path $SocialsDir ($n + ' - staand.mp4')), (Join-Path $SocialsDir ($n + ' - tekst.txt')), (Join-Path $SocialsDir ($n + ' - info.json')) }
$script:Cfg.MinScore = 0; Save-Cfg
Check ((@(Get-Queue (Get-AllClips)).Key -contains '2026-11-16 15-14-01 m01')) 'minimale score 0 = alles posten'
$script:Cfg.MinScore = 30; Save-Cfg
# Label Zwak (onder 45) gaat ook niet vanzelf online, ook als de score boven de minimale score (30) ligt.
Zet-Info 'Replay 2026-11-16 15-14-01 moment 02' 40 'praten met anderen' $false
$zw40 = @(Get-AllClips) | ? Key -eq '2026-11-16 15-14-01 m02'
Check ($zw40.Score -eq 40 -and $zw40.Label -eq 'Zwak' -and $zw40.Zwak -and -not (@(Get-Queue (Get-AllClips)).Key -contains '2026-11-16 15-14-01 m02')) 'label Zwak (score 40, minimum 30): niet vanzelf online'
$script:Cfg.MinScore = 0; Save-Cfg
Check ((@(Get-Queue (Get-AllClips)).Key -contains '2026-11-16 15-14-01 m02')) 'minimale score 0: ook label Zwak gaat mee'
$script:Cfg.MinScore = 30; Save-Cfg
Zet-Info 'Replay 2026-11-16 15-14-01 moment 02' 55 'praten met anderen' $false
"== Beste posttijd"
Check ((Get-BesteTijd) -eq '19:06') "zonder cijfers: de tijd het dichtst bij 19:00 ($(Get-BesteTijd))"
$script:Cfg.LaatsteGame = 'GTA 6'; Save-Cfg
$q = @(Get-Queue (Get-AllClips))
Check ($q[0].Game -eq 'Arma Reforger' -and $q[0].Key -ne '2026-11-17 21-23-08 m09') 'eerste in de rij is de oudste Arma-clip'
$vandaag = (Get-Date).Date
$s1 = Select-Volgende $q ($vandaag.AddHours(19).AddMinutes(10))
Check ($s1.Key -eq '2026-11-17 21-23-08 m09') "om 19:10: de Arma-clip met de hoogste score ($($s1.Key), score $($s1.Score))"
$s2 = Select-Volgende $q ($vandaag.AddHours(12).AddMinutes(7))
Check ($s2.Key -eq $q[0].Key) 'om 12:07: gewoon de eerste uit de rij'
$s3 = Select-Volgende $q ($vandaag.AddHours(20))
Check ($s3.Key -eq $q[0].Key) 'om 20:00 (meer dan 45 minuten na 19:06): de eerste uit de rij'
$script:Cfg.BesteTijd = '21:03'
Check ((Select-Volgende $q ($vandaag.AddHours(21))).Key -eq '2026-11-17 21-23-08 m09') 'beste tijd uit de cijfers (21:03) wordt gebruikt'
$script:Cfg.BesteTijd = '13:37'
Check ((Get-BesteTijd) -eq '19:06') 'beste tijd die geen posttijd is: terug naar de standaard'
$script:Cfg.BesteTijd = ''; Save-Cfg
"== Score bij de post bewaard en info.json mee naar Gepost"
$top = $all | ? Key -eq '2026-11-17 21-23-08 m09'
$null = Complete-Upload $top.Key $top.Game 'OK|top1|public|UC0EU7Am-oiUnpg_yv9FHJkQ|playingparentsnl'
$st = (Load-Json $StatusFile $null).($top.Key)
Check ($st.score -eq 92 -and $st.soort -eq 'lachen of gillen' -and $st.teaser -eq $true) 'score, soort en teaser in het statusbestand'
(Get-State $top.Key).tiktok = $true; Save-Status
Move-ToGepost $top
Check (Test-Path -LiteralPath (Join-Path $GepostDir 'Replay 2026-11-17 21-23-08 moment 09 - info.json')) 'info.json mee naar Gepost'
Check ((Get-ClipInfo $top.Key).score -eq 92) 'info daarna nog te vinden (in Gepost)'
"== Cijfers met kijkduur (nepdata)"
$rows = 1..12 | % {
    $soort = @('lachen of gillen', 'druk gesprek met elkaar', 'dood met reactie')[$_ % 3]
    [pscustomobject]@{ Titel = "Clip $_"; Game = @('GTA 6', 'Arma Reforger')[$_ % 2]; Uur = @(12, 16, 19, 21)[$_ % 4]; Dag = 'za'; Views = 100 + $_ * 10 + $(if ($_ % 4 -eq 3) { 300 } else { 0 }); Likes = 1; Id = "x$_"
        AnViews = 100 + $_ * 10; Engaged = $(if ($soort -eq 'lachen of gillen') { 80 + $_ * 8 } else { 40 + $_ * 3 }); Procent = 60.0 + $_; Delen = 1; Abonnees = 0
        Soort = $soort; Label = @('Top', 'Goed', 'Zwak')[$_ % 3]; Score = 50; Start = @('hoogtepunt eerst', 'direct bij de actie')[$_ % 2]; Ondertitels = 'met ondertitels' }
}
$tekst = Format-Stats $rows
$tekst -split "`n" | Select-Object -First 30 | % { "   $_" }
Check ($tekst -match 'Bleef kijken: \d+%' -and $tekst -match 'Per soort moment' -and $tekst -match 'lachen of gillen') 'kijkduur, bleef kijken en per soort'
Check ($tekst -match '"lachen of gillen" houdt kijkers het best vast') 'advies: beste soort moment'
$oud = @(1..9 | % { [pscustomobject]@{ Titel = "Clip $_"; Game = 'GTA 6'; Uur = 19; Dag = 'za'; Views = $_ * 10; Likes = 1; Id = "y$_" } })
$script:AnalyticsFout = 'nog geen toestemming. Klik een keer op "YouTube koppelen".'
$t2 = Format-Stats $oud
Check ($t2 -match 'Kijkduur per clip: nog geen toestemming' -and $t2 -match 'rond 19:00') 'zonder kijkcijfers: uitleg wat te doen, en de oude cijfers'
$script:AnalyticsFout = ''
"== Leren wat werkt (nepdata)"
$soorten = @('vraag', 'schok', 'uitspraak', 'herkenning')
$lr = 1..20 | % {
    $hs = $soorten[$_ % 4]; $zm = @('met zoom', 'zonder zoom')[$_ % 2]
    [pscustomobject]@{ Titel = "L$_"; Game = 'GTA 6'; Uur = 19; Dag = 'za'; Views = 200; Likes = 1; Id = "l$_"; AnViews = 200
        Engaged = 80 + $(if ($hs -eq 'vraag') { 60 } else { 0 }) + $(if ($zm -eq 'met zoom') { 20 } else { 0 }); Procent = 70.0; Delen = 0; Abonnees = 0
        Soort = 'lachen of gillen'; Label = 'Goed'; Score = 50; Start = ''; Ondertitels = ''; Hooksoort = $hs; Zoom = $zm; Lengte = @('15 tot 25 s', '25 tot 35 s')[$_ % 2] }
}
$g = Update-Geleerd $lr
Check ($g.hooksoort.beste -eq 'vraag' -and $g.hooksoort.groepen['vraag'].clips -eq 5) "beste soort hooktekst: $($g.hooksoort.beste)"
Check ($g.zoom.beste -eq 'met zoom') "zoom: $($g.zoom.beste)"
$gj = Get-Content -LiteralPath $GeleerdFile -Raw | ConvertFrom-Json
Check ($gj.hooksoort.beste -eq 'vraag' -and $gj.clips -eq 20 -and $GeleerdFile -like '*AppData*Kliplab*geleerd.json') 'geleerd.json staat bij de Kliplab-instellingen'
# Opmaak: bij gesprekken werkt webcam groot, bij actie heel streambeeld (elk 5 clips), met duidelijk verschil: pas dan is er een winnaar.
$or = foreach ($x in @(@('gesprek', 'webcam', 190), @('gesprek', 'gesplitst', 60), @('actie', 'heel', 110), @('actie', 'gesplitst', 50), @('samen', 'gesplitst', 110))) {
    1..5 | % { $r = $lr[0].PSObject.Copy(); $r.Engaged = $x[2]; $r | Add-Member -NotePropertyName Moment -NotePropertyValue $x[0]; $r | Add-Member -NotePropertyName Opmaak -NotePropertyValue $x[1]; $r } }
$go = Update-Geleerd $or
$goj = (Get-Content -LiteralPath $GeleerdFile -Raw | ConvertFrom-Json).opmaak
Check ($goj.beste -eq 'webcam' -and $goj.momenten.gesprek -eq 'webcam' -and $goj.momenten.actie -eq 'heel' -and -not $goj.momenten.samen) 'opmaak: per soort moment geleerd welke het best werkt (samen: nog maar een opmaak, dus nog niets)'
$got = @(Format-Geleerd $go) -join ' '
Check ($got -match 'Opmaak: "webcam groot" houdt kijkers' -and $got -match 'Opmaak bij actie in het spel: "heel streambeeld"') 'en dat staat in gewone taal bij wat Kliplab leert'
Check ((@(Format-Geleerd $g) -join ' ') -match 'Opmaak: Kliplab kijkt per moment welke opmaak past') 'nog geen cijfers per opmaak: uitleg wat nodig is'
$weinig = @($lr | Select-Object -First 9)
$g2 = Update-Geleerd $weinig
Check (-not $g2.hooksoort.beste -and -not $g2.zoom.beste) 'met te weinig clips per groep wordt er nog niets geleerd'
$tl = Format-Stats $lr
Check ($tl -match 'Soort hooktekst:' -and $tl -match 'Zoom op het hoogtepunt:' -and $tl -match 'Lengte van de clip:') 'cijfers: per soort hooktekst, zoom en lengte'
Check ($tl -match 'Wat Kliplab hiervan leert' -and $tl -match 'de soort "vraag" houdt kijkers het best vast' -and $tl -match 'clips met zoom houden kijkers beter vast') 'cijfers: wat Kliplab leert, in gewone taal'
$tw = @(Format-Geleerd $g2) -join ' '
Check ($tw -match 'wisselt nog tussen 4 soorten' -and $tw -match 'nog te weinig clips om te vergelijken') "nog niets geleerd: uitleg wat nodig is"
Check ((Get-Lengtegroep 12) -eq 'korter dan 15 s' -and (Get-Lengtegroep 35) -eq '25 tot 35 s' -and (Get-Lengtegroep 40) -eq '35 tot 45 s' -and (Get-Lengtegroep 58) -eq '45 tot 60 s' -and (Get-Lengtegroep 61) -eq 'langer dan 60 s') 'lengtegroepen: ook voor clips tot 60 seconden'
"== Welke lengte loopt het best (nepdata)"
# Een korte clip wordt vanzelf voor een groter deel bekeken: 10 van de 15 seconden is meer procent dan 20 van de 50.
function Lengte-Rijen([string]$lengte, $views, [int]$sec, [double]$deel, [string]$veld = 'Views', [double]$oud = 10) {
    @($views) | % { $r = [pscustomobject]@{ Titel = "$lengte $_"; Game = 'GTA 6'; Uur = 19; Dag = 'za'; Views = 0; IgViews = 0; IgKijk = 0.0; Likes = 0; Id = 'x'; AnViews = $_; Engaged = [int]($_ * $deel); Procent = 100 * $deel
            KijkSom = [double]$sec * $_; KijkViews = $_; Delen = 0; Abonnees = 0; Soort = ''; Label = ''; Score = 50; Start = ''; Ondertitels = ''; Hooksoort = ''; Zoom = ''; Lengte = $lengte; Oud = $oud }; $r.$veld = $_; $r } }
$kort = 100, 110, 95, 120, 105, 90, 115, 100; $lang = 210, 190, 240, 200, 180, 220, 260, 205
$lenRijen = @(Lengte-Rijen '45 tot 60 s' $lang 20 0.4) + @(Lengte-Rijen 'korter dan 15 s' $kort 10 0.8)
$ls = Get-LengteStand $lenRijen
Check ($ls.beste -eq '45 tot 60 s' -and $ls.groepen['45 tot 60 s'].seconden -eq 20) "lange clips met 2 keer zoveel weergaven winnen, ook al is het bekeken deel kleiner ($($ls.beste))"
Check (@($ls.groepen.Keys)[0] -eq 'korter dan 15 s') 'lengtes staan van kort naar lang'
Check ((Get-LengteStand (@(Lengte-Rijen '45 tot 60 s' $kort 20 0.4) + @(Lengte-Rijen 'korter dan 15 s' $kort 10 0.8))).beste -eq '') 'evenveel weergaven: geen winnaar (eerder won kort dan vanzelf)'
Check ((Get-LengteStand (@(Lengte-Rijen '45 tot 60 s' (90, 100, 95, 110, 105, 100, 98, 5000) 20 0.4) + @(Lengte-Rijen 'korter dan 15 s' $kort 10 0.8))).beste -eq '') 'een uitschieter alleen is geen bewijs'
Check ((Get-LengteStand (@(Lengte-Rijen '45 tot 60 s' ($lang | Select-Object -First 7) 20 0.4) + @(Lengte-Rijen 'korter dan 15 s' $kort 10 0.8))).beste -eq '') 'met 7 clips van een lengte nog geen oordeel'
Check ((Get-LengteStand (@(Lengte-Rijen '45 tot 60 s' $lang 20 0.4 'Views' 1) + @(Lengte-Rijen 'korter dan 15 s' $kort 10 0.8))).vergeleken -eq 1) 'clips van gisteren tellen nog niet mee'
# Instagram geeft hier 10 keer zoveel weergaven: dat mag een lengte die vooral op Instagram staat niet laten winnen.
$mix = @(Lengte-Rijen '45 tot 60 s' $kort 20 0.4) + @(Lengte-Rijen 'korter dan 15 s' $kort 10 0.8) + @(Lengte-Rijen '45 tot 60 s' ($kort | % { $_ * 10 }) 20 0.4 'IgViews')
Check ((Get-LengteStand $mix).beste -eq '') 'alleen op Instagram met meer weergaven per clip: telt niet als betere lengte'
$lt = @(Format-Geleerd (Update-Geleerd $lenRijen)) -join ' '
Check ($lt -match 'Lengte: clips van 45 tot 60 s halen de meeste weergaven, 2,\d keer zoveel als je andere lengtes \(8 clips, gemiddeld 20 s bekeken\)') 'en dat staat in gewone taal bij wat Kliplab leert'
Check ((@(Format-Geleerd (Update-Geleerd $lr)) -join ' ') -match 'Lengte: nog te weinig clips om lengtes te vergelijken \(nodig: 8 per lengte') 'te weinig clips: uitleg wat nodig is'
$ls2 = Format-Stats $lenRijen
Check ($ls2 -match 'korter dan 15 s: gemiddeld 10 s bekeken, middelste clip op YouTube 10\d weergaven \(8 clips\)' -and $ls2 -notmatch '45 tot 60 s: \d+% bleef kijken') 'cijfers per lengte: seconden en weergaven, geen procent dat bleef kijken'
"== Leren van populaire Shorts (nep-YouTube)"
Check ((ConvertFrom-IsoDuur 'PT45S') -eq 45 -and (ConvertFrom-IsoDuur 'PT1M5S') -eq 65 -and (ConvertFrom-IsoDuur 'PT1H') -eq 3600 -and (ConvertFrom-IsoDuur 'onzin') -eq -1) 'lengte uit YouTube (PT1M5S) omrekenen'
$tgRows = @($lr) + @(1..3 | % { [pscustomobject]@{ Game = 'Arma Reforger' } }) + @([pscustomobject]@{ Game = '' })
Check ((@(Get-TrendGames $tgRows) -join '|') -eq 'GTA 6|Arma Reforger') 'games waar je het meest van post, meeste eerst'
$script:nepUrls = New-Object System.Collections.Generic.List[string]
function Invoke-RestMethod { param($Uri, $Headers, $Method, $Body)
    $script:nepUrls.Add([string]$Uri)
    if ($Uri -like '*/search?*') { return [pscustomobject]@{ items = @('a', 'b', 'c', 'd') | % { [pscustomobject]@{ id = [pscustomobject]@{ videoId = $_ } } } } }
    $v = { param($t, $n, $d) [pscustomobject]@{ snippet = [pscustomobject]@{ title = $t; channelTitle = 'Kanaal' }; statistics = [pscustomobject]@{ viewCount = [string]$n }; contentDetails = [pscustomobject]@{ duration = $d } } }
    return [pscustomobject]@{ items = @((& $v 'Niemand zag dit aankomen' 1200000 'PT24S'), (& $v 'Lange video' 9000000 'PT12M'), (& $v 'Wie doet dit nou' 45000 'PT31S'), (& $v 'Ik geloof het niet' 300000 'PT18S')) }
}
[void](Update-Geleerd $lr)
$tr = Update-Trends $tgRows 'nep-token'
Remove-Item function:Invoke-RestMethod
Check ($tr.Count -eq 2 -and $script:nepUrls[0] -match 'q=GTA%206%20%23shorts' -and $script:nepUrls[0] -match 'videoDuration=short' -and $script:nepUrls[0] -match 'order=viewCount' -and $script:nepUrls[1] -match 'id=a,b,c,d') 'zoekt per game de best bekeken Shorts van de afgelopen 2 weken'
$tg = $tr['GTA 6']
Check ($tg.shorts -eq 3 -and $tg.lengte -eq 24 -and $tg.voorbeelden[0].titel -eq 'Niemand zag dit aankomen' -and $tg.voorbeelden[2].titel -eq 'Wie doet dit nou') "alleen echte Shorts (geen video van 12 minuten), meest bekeken eerst, gewone lengte $($tg.lengte) s"
$gj = Get-Content -LiteralPath $GeleerdFile -Raw | ConvertFrom-Json
Check ($gj.trends.'GTA 6'.voorbeelden.Count -eq 3 -and $gj.hooksoort.beste -eq 'vraag') 'populaire Shorts staan in geleerd.json, naast wat Kliplab al geleerd had'
[void](Update-Geleerd $lr)
$gj = Get-Content -LiteralPath $GeleerdFile -Raw | ConvertFrom-Json
Check ($gj.trends.'GTA 6'.lengte -eq 24) 'opnieuw leren uit eigen cijfers laat de populaire Shorts staan'
$ft = @(Format-Trends $gj.trends) -join ' | '
Check ($ft -match 'GTA 6: de best bekeken Shorts van de afgelopen 2 weken zijn meestal 24 seconden' -and $ft -match '"Niemand zag dit aankomen" \(1,2 mln weergaven\)') "in gewone taal: $ft"
Check ((Format-Stats $lr) -match 'Populaire Shorts van jouw games') 'cijfers laten de populaire Shorts zien'
function Invoke-RestMethod { param($Uri, $Headers) throw 'quotaExceeded' }
Check ($null -eq (Update-Trends $tgRows 'nep-token')) 'lukt ophalen niet, dan blijft alles werken'
Remove-Item function:Invoke-RestMethod
$gj = Get-Content -LiteralPath $GeleerdFile -Raw | ConvertFrom-Json
Check ($gj.trends.'GTA 6'.lengte -eq 24) 'en blijven de vorige populaire Shorts bewaard'
"== Instagram-cijfers (nep-Instagram)"
$oudDone = $script:Done
$script:Done = @{ 'k1' = [pscustomobject]@{ instagram = '1801'; duur = 20.0 }; 'k2' = [pscustomobject]@{ instagram = 'FOUT'; duur = 20.0 }; 'k3' = [pscustomobject]@{ youtube = 'y3' } }
$igRows = @('k1', 'k2', 'k3') | % { [pscustomobject]@{ Key = $_; IgViews = 0; IgKijk = 0.0; AnViews = 100; Engaged = 40; Views = 100; Titel = $_; Game = 'GTA 6'; Uur = 19; Dag = 'za'; Likes = 0; Id = $_; Procent = 50.0; Delen = 0; Abonnees = 0; Hooksoort = 'vraag'; Zoom = 'met zoom'; Lengte = '15 tot 25 s'; Soort = ''; Label = ''; Score = 50; Start = ''; Ondertitels = ''; KijkSom = 400.0; KijkViews = 100 } }
function Get-InstaToken { 'nep-insta' }
$script:igUrls = New-Object System.Collections.Generic.List[string]
function Invoke-RestMethod { param($Uri, $Body, $Headers)
    $script:igUrls.Add([string]$Uri + '?' + [string]$Body.metric)
    return [pscustomobject]@{ data = @([pscustomobject]@{ name = 'views'; values = @([pscustomobject]@{ value = 200 }) }, [pscustomobject]@{ name = 'ig_reels_avg_watch_time'; values = @([pscustomobject]@{ value = 10000 }) }) }
}
Add-InstaCijfers $igRows
Check ($script:igUrls.Count -eq 1 -and $script:igUrls[0] -match '/1801/insights\?views,ig_reels_avg_watch_time,shares,reels_skip_rate$') 'alleen clips die op Instagram staan: weergaven en kijktijd van de Reel'
Check ($igRows[0].KijkViews -eq 300 -and (Get-KijkSeconden @($igRows[0])) -eq 8) 'gekeken seconden: YouTube (100 keer 4 s) en Instagram (200 keer 10 s) samen 8 s'
Check ($igRows[0].IgViews -eq 200 -and $igRows[0].IgKijk -eq 10 -and $igRows[0].AnViews -eq 300 -and $igRows[0].Engaged -eq 140) "Instagram telt mee: 200 weergaven, half bekeken = 100 bleven kijken (samen $($igRows[0].Engaged) van $($igRows[0].AnViews))"
Check ($igRows[1].AnViews -eq 100 -and $igRows[2].IgViews -eq 0) 'clips zonder Instagram blijven zoals ze waren'
$ts = Format-Stats $igRows
Check ($ts -match 'YouTube en Instagram samen' -and $ts -match 'Instagram: 200 weergaven op 1 Reels, gemiddeld 10 s bekeken') 'cijfers: Instagram apart vermeld'
function Invoke-RestMethod { param($Uri, $Body) throw '(#10) Application does not have permission for this action' }
$igRows[0].IgViews = 0; $igRows[0].AnViews = 100
Add-InstaCijfers $igRows
Check ($script:InstaFout -match 'nog geen toestemming' -and $igRows[0].AnViews -eq 100 -and (Format-Stats $igRows) -match 'Instagram-cijfers: nog geen toestemming') 'zonder toestemming van Meta: uitleg wat te doen, YouTube-cijfers blijven werken'
# Een Reel die van Instagram is gehaald: overslaan, de rest telt gewoon mee.
$script:Done = @{ 'k1' = [pscustomobject]@{ instagram = '1801'; duur = 20.0; datum = '2026-12-01 10:00' }; 'k2' = [pscustomobject]@{ instagram = '1802'; duur = 20.0; datum = '2026-12-02 10:00' } }
$igRows = @('k1', 'k2') | % { [pscustomobject]@{ Key = $_; IgViews = 0; IgKijk = 0.0; IgDelen = 0; AnViews = 0; Engaged = 0 } }
function Invoke-RestMethod { param($Uri, $Body, $Headers)
    if ($Uri -match '/1802/') { throw 'Object with ID 1802 does not exist' }
    return [pscustomobject]@{ data = @([pscustomobject]@{ name = 'views'; values = @([pscustomobject]@{ value = 200 }) }, [pscustomobject]@{ name = 'shares'; values = @([pscustomobject]@{ value = 7 }) }) }
}
Add-InstaCijfers $igRows
Check ($igRows[0].IgViews -eq 200 -and $igRows[0].IgDelen -eq 7 -and -not $script:InstaFout) 'verwijderde Reel overgeslagen, de andere telt mee (ook doorgestuurd)'
"== Conclusie Instagram: gesprekken of actie"
function Ig-Rijen($views, [string]$soort, [double]$oud = 10) { @($views) | % { [pscustomobject]@{ IgViews = $_; IgKijk = 5.0; IgDelen = 1; Oud = $oud; Soort = $soort; Titel = "$soort $_" } } }
$laagV = 120, 130, 128, 140, 118, 150, 135, 125; $hoogV = 300, 280, 350, 410, 290, 330, 1200, 310
$ic = Get-InstaConclusie (@(Ig-Rijen $hoogV 'praten met anderen') + @(Ig-Rijen $laagV 'lachen of gillen'))
Check ($ic.oordeel -eq 'beter' -and ($ic.conclusie -join ' ') -match 'Ja, met gesprekken pak je views') 'gesprekken duidelijk beter'
Check ((Get-InstaConclusie (@(Ig-Rijen $laagV 'druk gesprek met elkaar') + @(Ig-Rijen $hoogV 'dood met reactie'))).oordeel -eq 'slechter') 'gesprekken duidelijk slechter'
Check ((Get-InstaConclusie (@(Ig-Rijen (120, 130, 128, 140, 118, 150, 135, 1900) 'praten met anderen') + @(Ig-Rijen $laagV 'lachen of gillen'))).oordeel -eq 'gelijk') 'een uitschieter alleen is geen bewijs'
$ic = Get-InstaConclusie (@(Ig-Rijen $hoogV 'praten met anderen') + @(Ig-Rijen (120, 130) 'lachen of gillen') + @(Ig-Rijen (9999, 9999) 'lachen of gillen' 1))
Check ($ic.oordeel -eq '' -and $ic.reels -eq 10 -and ($ic.conclusie -join ' ') -match 'nog geen oordeel.*nu 8 gesprekken en 2 met') 'te weinig Reels: geen oordeel, en Reels van gisteren tellen niet mee'
Check ($null -eq (Get-InstaConclusie @([pscustomobject]@{ IgViews = 0 }))) 'zonder Instagram-cijfers geen conclusie'
"== Leren ook van clips die alleen op Instagram staan (en zonder YouTube)"
$script:Done = @{
    'alleen-insta' = [pscustomobject]@{ instagram = '1901'; duur = 20.0; datum = ''; instaDatum = '2026-12-10 10:00'; hooksoort = 'vraag' }
    'ook-youtube' = [pscustomobject]@{ youtube = 'y9'; instagram = '1902'; duur = 20.0; datum = '2026-12-11 10:00'; hooksoort = 'schok' }
    'oude-post' = [pscustomobject]@{ youtube = 'al eerder gepost'; datum = '' }
}
function Reload-State { }
function Get-AccessToken { throw 'YouTube is niet gekoppeld' }
function Invoke-RestMethod { param($Uri, $Body, $Headers)
    if ($Uri -match 'googleapis') { throw 'YouTube mag hier niet gevraagd worden' }
    return [pscustomobject]@{ data = @([pscustomobject]@{ name = 'views'; values = @([pscustomobject]@{ value = 150 }) }, [pscustomobject]@{ name = 'ig_reels_avg_watch_time'; values = @([pscustomobject]@{ value = 5000 }) }) }
}
$ir = @(Get-YouTubeStats)
Check ($ir.Count -eq 2 -and @($ir | ? Key -eq 'alleen-insta').Count -eq 1) "clip alleen op Instagram krijgt ook een rij ($($ir.Count) rijen)"
$ai = $ir | ? Key -eq 'alleen-insta'
Check ($ai.IgViews -eq 150 -and $ai.AnViews -eq 150 -and $ai.Engaged -eq 38 -and $ai.Hooksoort -eq 'vraag' -and $ai.Oud -gt 3) "Instagram-only: weergaven, wie bleef kijken, hooksoort en leeftijd ($($ai.AnViews)/$($ai.Engaged), $($ai.Hooksoort), $([int]$ai.Oud) dagen)"
$gi = Update-Geleerd $ir
Check ($gi.clips -eq 2) "leren telt de Instagram-clips mee, ook zonder YouTube ($($gi.clips) clips)"
# Oudere posts zonder duur in de status: de lengte komt uit info.json van de clip.
$script:Done = @{ 'zonder-duur' = [pscustomobject]@{ instagram = '1903'; datum = '2026-12-10 10:00' } }
function Get-ClipInfo([string]$key) { [pscustomobject]@{ duur = 20.0; hooksoort = 'uitspraak'; stijl = 'chaos'; gemaakt = '2026-12-09 22:00'; game = 'GTA 6' } }
$ir = @(Get-YouTubeStats)
Check ($ir.Count -eq 1 -and $ir[0].AnViews -eq 150 -and $ir[0].Hooksoort -eq 'uitspraak' -and $ir[0].Stijl -eq 'chaos' -and $ir[0].Game -eq 'GTA 6' -and $ir[0].Lengte) 'oude post zonder duur: lengte, hooksoort, stijl en game uit info.json, telt mee bij leren'
Check ($ir[0].Bewerking -eq 'oud') 'gemaakt voor 20 december: oude bewerking'
Remove-Item function:Get-ClipInfo, function:Reload-State, function:Get-AccessToken
# YouTube werkt niet en er staat niets op Instagram: de fout komt gewoon door (zoals voorheen).
$script:Done = @{ 'yt' = [pscustomobject]@{ youtube = 'y1'; datum = '2026-12-10 10:00' } }
function Reload-State { }
function Get-AccessToken { throw 'YouTube is niet gekoppeld' }
$fout = ''; try { [void](Get-YouTubeStats) } catch { $fout = $_.Exception.Message }
Check ($fout -match 'niet gekoppeld') 'alleen YouTube en dat lukt niet: foutmelding blijft'
Remove-Item function:Reload-State, function:Get-AccessToken

"== Oude tegen nieuwe bewerking"
Check ((Get-Bewerking ([pscustomobject]@{ kliplab = '1.24.0' }) $null) -eq 'nieuw') 'versie 1.24.0: nieuw'
Check ((Get-Bewerking ([pscustomobject]@{ kliplab = '1.21.0'; menuWeg = 0 }) $null) -eq 'oud') 'versie 1.21.0: oud (versie gaat voor)'
Check ((Get-Bewerking ([pscustomobject]@{}) ([pscustomobject]@{ menuWeg = 0.0; gemaakt = '2026-12-20 14:00' })) -eq 'nieuw') 'menuWeg in info.json (1.23 of later): nieuw'
Check ((Get-Bewerking ([pscustomobject]@{ gemaakt = '2026-12-15 10:00' }) $null) -eq 'oud') 'gemaakt voor 20 december: oud'
Check ((Get-Bewerking ([pscustomobject]@{ gemaakt = '2026-12-20 10:00' }) $null) -eq '') 'gemaakt op 20 december zonder versie: niet te zeggen'
function Bw-Rijen($views, [string]$bw, [double]$oud = 10, [int]$yt = 0) { @($views) | % { [pscustomobject]@{ IgViews = $_; Views = $yt; Oud = $oud; Bewerking = $bw } } }
$bv = Get-BewerkingVergelijking (@(Bw-Rijen (100, 110, 120, 130, 140, 150, 160, 900) 'oud') + @(Bw-Rijen (200, 210, 220, 230, 240, 250, 260, 270) 'nieuw'))
Check ($bv.oordeel -eq 'beter' -and ($bv.conclusie -join ' ') -match 'Instagram: de nieuwe bewerking loopt beter: middelste clip 2[34]\d weergaven tegen 1[34]\d') "nieuwe bewerking duidelijk beter ($($bv.conclusie -join ' '))"
$bv = Get-BewerkingVergelijking (@(Bw-Rijen (100, 110, 120, 130, 140, 150, 160, 170) 'oud') + @(Bw-Rijen (200, 210) 'nieuw') + @(Bw-Rijen (5000, 5000) 'nieuw' 1) + @(Bw-Rijen (9000) ''))
Check ($bv.oordeel -eq '' -and ($bv.conclusie -join ' ') -match 'nog geen oordeel.*nu 8 met de oude en 2 met de nieuwe') 'te weinig nieuwe clips: geen oordeel; jonge en onbekende clips tellen niet mee'
$bv = Get-BewerkingVergelijking (@(Bw-Rijen (100, 110, 120, 130, 140, 150, 160, 170) 'oud' 10 50) + @(Bw-Rijen (120, 110, 130, 140, 150, 160, 170, 100) 'nieuw' 10 40))
Check ($bv.platforms.Contains('YouTube') -and $bv.platforms['Instagram'].middelsteNieuw -gt 0 -and ($bv.conclusie -join ' ') -match 'ongeveer gelijk') 'ongeveer gelijk, YouTube apart'
Check ($null -eq (Get-BewerkingVergelijking @([pscustomobject]@{ IgViews = 100; Oud = 10; Bewerking = '' }))) 'zonder bekende bewerking geen vergelijking'
$gb = Update-Geleerd (@(Bw-Rijen (100, 110, 120, 130, 140, 150, 160, 900) 'oud') + @(Bw-Rijen (200, 210, 220, 230, 240, 250, 260, 270) 'nieuw'))
Check ($gb.bewerking.oordeel -eq 'beter' -and (Lees-GeleerdBestand).bewerking.oordeel -eq 'beter') 'vergelijking staat in geleerd.json (voor het tabblad Viraal)'
Check ((Format-Stats (@(Bw-Rijen (100, 110, 120, 130, 140, 150, 160, 900) 'oud') + @(Bw-Rijen (200, 210, 220, 230, 240, 250, 260, 270) 'nieuw'))) -match 'Oude tegen nieuwe bewerking') 'vergelijking staat bij Cijfers'

"== Slimmer leren: het begin van de clip (leren.ps1)"
function Lr-Rij([string]$key, $extra) {
    $r = [ordered]@{ Key = $key; Titel = $key; Id = ''; Oud = 10.0; Duur = 20.0; Views = 0; YtGezien = 0; YtBleef = 0; YtKijk = 0.0; YtNa3 = -1.0; YtEind = -1.0; YtAfhaak = -1.0; IgViews = 0; IgKijk = 0.0; IgWeg = -1.0
        AnViews = 0; Engaged = 0; Game = ''; Opening = ''; Hooksoort = ''; Soort = ''; Signalen = $null }
    foreach ($k in $extra.Keys) { $r[$k] = $extra[$k] }
    return [pscustomobject]$r
}
# Zelfde reeks steeds (geen toeval in de test): de spreiding van echte clips nagebootst.
$ruis = 6, -9, 3, 12, -4, -14, 8, 1, -7, 10, -2, 5, -11, 9, 0, -5, 13, -8, 4, -3
function Lr-Rijen([int]$per, [double]$plus, [string]$wie = 'gezicht') {
    $i = 0
    foreach ($o in @($OpeningNamen.Keys)) { for ($n = 0; $n -lt $per; $n++) { $i++
        Lr-Rij "$o $n" @{ Opening = $o; IgViews = 150; IgKijk = 7.0; IgWeg = 50.0 + $ruis[$i % 20] - $(if ($o -eq $wie) { $plus } else { 0 }); Hooksoort = @('vraag', 'schok', 'uitspraak', 'herkenning')[$i % 4]; Soort = 'lachen of gillen' } } }
}
$sl = Leer-Alles @()
Check ($sl.opening.zeker -eq 'niets' -and @($sl.opening.kansen.Values | ? { [math]::Abs($_ - 1 / 3) -gt 0.01 }).Count -eq 0) 'nog geen cijfers: de drie openingen komen even vaak voor'
$sl = Leer-Alles (@(Lr-Rijen 2 15))
Check ($sl.opening.zeker -eq 'niets' -and $sl.opening.kansen['gezicht'] -gt 0.4 -and $sl.opening.kansen['gezicht'] -lt 0.8) "2 clips per opening: schuift al iets op, maar noemt nog geen winnaar ($($sl.opening.kansen['gezicht']))"
$sl = Leer-Alles (@(Lr-Rijen 12 15))
Check ($sl.opening.beste -eq 'gezicht' -and $sl.opening.zeker -eq 'duidelijk' -and $sl.opening.kansen['gezicht'] -lt 0.85 -and $sl.opening.kansen['direct'] -ge 0.09) "12 per opening, 15% minder wegswipers: duidelijk, en de andere twee blijven meedoen ($($sl.opening.kansen['gezicht']))"
Check ((Leer-Alles (@(Lr-Rijen 12 0))).opening.zeker -ne 'duidelijk') 'geen echt verschil: geen duidelijke winnaar'
$uitsch = @(Lr-Rijen 4 0); $uitsch[0].IgWeg = 1.0
Check ((Leer-Alles $uitsch).opening.zeker -ne 'duidelijk') 'een uitschieter alleen maakt geen winnaar'
$jong = @(Lr-Rijen 12 15); $jong | % { $_.Oud = 1.0 }
Check ((Leer-Alles $jong).opening.metingen -eq 0) 'clips van gisteren tellen nog niet mee (cijfers lopen 2 dagen achter)'
# YouTube en Instagram hebben elk hun eigen gewone waarde: wie alleen op YouTube staat wint daar niet door.
$mix = @(1..10 | % { Lr-Rij "y$_" @{ Opening = 'direct'; YtGezien = 100; YtBleef = 80 + $_ } }) + @(1..10 | % { Lr-Rij "i$_" @{ Opening = 'hoogtepunt'; IgViews = 100; IgWeg = 60.0 + $_ } })
Check ((Leer-Alles $mix).opening.zeker -eq 'niets') 'YouTube (85%) tegen Instagram (35%): geen oordeel, want elk platform telt tegen zijn eigen middelste'
$slj = (Leer-Alles (@(Lr-Rijen 12 15)) | ConvertTo-Json -Depth 8 | ConvertFrom-Json)
$tel = @{}; 1..600 | % { $k = Leer-Kies $slj.opening.kansen @($OpeningNamen.Keys) $_; $tel[$k] = 1 + [int]$tel[$k] }
Check ($tel['gezicht'] -gt 380 -and $tel['direct'] -gt 40 -and $tel['hoogtepunt'] -gt 40) "zo vaak wordt elke opening gekozen op 600 clips: gezicht $($tel['gezicht']), direct $($tel['direct']), hoogtepunt $($tel['hoogtepunt'])"
Check ((Leer-Kies $slj.opening.kansen @($OpeningNamen.Keys) 77) -eq (Leer-Kies $slj.opening.kansen @($OpeningNamen.Keys) 77)) 'zelfde clip: zelfde opening'
$tt = @(Leer-Tekst $slj) -join ' '
Check ($tt -match 'Opening: "je gezicht groot in beeld" houdt duidelijk de meeste mensen vast' -and $tt -match 'Soort hooktekst') "in gewone taal: $($tt.Substring(0, 90))..."
"== Slimmer leren: momenten en signalen"
$mr = @(1..10 | % { Lr-Rij "l$_" @{ Soort = 'lachen of gillen'; IgViews = 300 + 10 * $ruis[$_]; Signalen = [pscustomobject]@{ lach = 0.8 + $_ / 100; piek = 0.9; spraak = 0.3 } } }) + @(1..10 | % { Lr-Rij "p$_" @{ Soort = 'praten met anderen'; IgViews = 100 + 2 * $ruis[$_]; Signalen = [pscustomobject]@{ lach = 0.1 + $_ / 100; piek = 0.9; spraak = 0.3 } } })
$sm = Leer-Alles $mr; $smj = $sm | ConvertTo-Json -Depth 8 | ConvertFrom-Json
Check ($sm.moment.beste -eq 'lachen of gillen' -and $sm.moment.keer['lachen of gillen'] -gt 1.2 -and $sm.moment.keer['praten met anderen'] -lt 0.8 -and $sm.moment.keer['dood met reactie'] -eq 1) "lachen haalt 3 keer zoveel weergaven: factor $($sm.moment.keer['lachen of gillen']) tegen $($sm.moment.keer['praten met anderen']); zonder cijfers blijft het 1"
Check ((Leer-Voorkeur $smj) -match '^lachen of gillen=1\.\d\d,dood met reactie=1\.00,praten met anderen=0\.\d\d,druk gesprek met elkaar=1\.00$') "voor de momenten-zoeker: $(Leer-Voorkeur $smj)"
Check ((Leer-Voorkeur ((Leer-Alles @()) | ConvertTo-Json -Depth 8 | ConvertFrom-Json)) -eq '' -and (Leer-Voorkeur $null) -eq '') 'nog niets geleerd: de zoeker werkt zoals altijd'
$pl = Leer-ScorePunten $smj 'lachen of gillen' ([pscustomobject]@{ lach = 0.9; piek = 0.9; spraak = 0.3 }); $pm = Leer-ScorePunten $smj 'praten met anderen' ([pscustomobject]@{ lach = 0.1; piek = 0.9; spraak = 0.3 })
Check ($pl -gt 3 -and $pl -le 12 -and $pm -lt -3 -and $pm -ge -12 -and (Leer-ScorePunten $null 'x' $null) -eq 0) "viraal-score: +$pl voor een lach, $pm voor een gesprek (hoogstens 12)"
"== Waar gaat het mis? (per clip)"
$dr = @(1..8 | % { Lr-Rij "gewoon $_" @{ IgViews = 200 + $_; IgKijk = 10.0; IgWeg = 40.0 + $_ } })
$dr += Lr-Rij 'slecht begin' @{ IgViews = 90; IgKijk = 9.0; IgWeg = 70.0; Oud = 4.0 }
$dr += Lr-Rij 'slecht verhaal' @{ IgViews = 90; IgKijk = 5.0; IgWeg = 42.0; Oud = 5.0 }
$dr += Lr-Rij 'weinig bereik' @{ IgViews = 60; IgKijk = 11.0; IgWeg = 41.0; Oud = 6.0 }
$dr += Lr-Rij 'uitschieter' @{ IgViews = 900; IgKijk = 12.0; IgWeg = 30.0; Oud = 7.0 }
$di = @{}; foreach ($x in (Leer-Diagnose $dr)) { $di[$x.Titel] = $x }
Check ($di['slecht begin'].Wat -eq 'begin' -and $di['slecht verhaal'].Wat -eq 'verhaal' -and $di['weinig bereik'].Wat -eq 'bereik' -and $di['uitschieter'].Wat -eq 'goed' -and $di['gewoon 1'].Wat -eq 'gewoon') 'begin, verhaal, bereik, goed en gewoon worden uit elkaar gehouden'
Check ((Leer-DiagnoseTekst $di['slecht begin']) -eq 'het begin pakte niet: na het begin keek nog 30%, bij je andere clips 56%') "uitleg: $(Leer-DiagnoseTekst $di['slecht begin'])"
Check ((Leer-Diagnose ($dr | Select-Object -First 4)).Count -eq 0) 'met 4 gemeten clips nog geen oordeel per clip'
$kg = Leer-Kijkgedrag $dr
Check ($kg.weg3 -eq 44 -and ($kg.regels -join ' ') -match 'swipet 44% binnen 3 seconden weg en kijkt men gemiddeld 10 seconden \(12 Reels gemeten\)' -and @($kg.clips)[0].titel -eq 'slecht begin') "kijkgedrag: $($kg.regels[0])"
Check (@((Leer-Kijkgedrag @()).regels).Count -eq 0) 'zonder cijfers geen verhaal'
$ds = Format-Stats $dr
Check ($ds -match 'Hoe lang kijken ze\?' -and $ds -match 'slecht verhaal \(Instagram\): het begin was goed, maar daarna haakte men af') 'en dat staat bij Cijfers'
"== Lange en korte clips eerlijk vergelijken"
# Nagemaakte clips: wie een clip van $sec seconden ziet, kijkt gemiddeld 4 keer de wortel daarvan. Een lange clip wordt dus
# voor een kleiner deel bekeken, precies zoals in het echt. $beter: zoveel keer langer keken ze bij deze stijl.
function Ln-Rijen([string]$veld, [string]$groep, $seconden, [double]$beter = 1, [string]$waar = 'ig') {
    $i = 0
    foreach ($sec in $seconden) { $i++; $kijk = 1.6 * [math]::Sqrt($sec) * $beter * (1 + $ruis[$i % 20] / 200.0)
        $r = Lr-Rij "$groep $i" @{ Duur = [double]$sec; AnViews = 200; Engaged = [int](200 * [math]::Min(1.0, $kijk / $sec)) }
        $r | Add-Member -NotePropertyName Zoom -NotePropertyValue ''; $r | Add-Member -NotePropertyName Stijl -NotePropertyValue ''; $r | Add-Member -NotePropertyName Opmaak -NotePropertyValue ''
        if ($waar -eq 'ig') { $r.IgViews = 200; $r.IgKijk = $kijk } else { $r.YtGezien = 200; $r.YtBleef = $r.Engaged }
        $r.$veld = $groep; $r }
}
$kortS = 10, 12, 14, 11, 16, 13, 30, 15, 12, 40; $langS = 45, 50, 30, 55, 40, 35, 14, 48, 52, 12
foreach ($v in @(@('Hooksoort', 'vraag', 'schok'), @('Zoom', 'met zoom', 'zonder zoom'), @('Stijl', 'chaos', 'filmisch'), @('Opmaak', 'heel', 'webcam'))) {
    $oudKort = @(Ln-Rijen $v[0] $v[1] $kortS); $oudLang = @(Ln-Rijen $v[0] $v[2] $langS)
    $ls1 = Get-Leerstand ($oudKort + $oudLang) $v[0]
    Check ($ls1.beste -eq '' -and $ls1.vergeleken -eq 2 -and (Get-BleefProcent $oudKort) -gt 1.3 * (Get-BleefProcent $oudLang)) ("{0}: even goed, alleen langer: geen winnaar (ruw was het {1}% tegen {2}%)" -f $v[0], (Get-BleefProcent $oudKort), (Get-BleefProcent $oudLang))
    Check ([math]::Abs($ls1.groepen[$v[1]].bleef - $ls1.groepen[$v[2]].bleef) -le 4) ("{0}: bij gelijke lengte {1}% en {2}%" -f $v[0], $ls1.groepen[$v[1]].bleef, $ls1.groepen[$v[2]].bleef)
}
$ls1 = Get-Leerstand (@(Ln-Rijen 'Stijl' 'chaos' $kortS) + @(Ln-Rijen 'Stijl' 'filmisch' $langS 1.5)) 'Stijl' $StijlNamen
Check ($ls1.beste -eq 'filmisch') 'de stijl met lange clips houdt ze echt langer vast: die wint nu (eerder leek hij slechter)'
$ls1 = Get-Leerstand (@(Ln-Rijen 'Stijl' 'chaos' $kortS 1.5) + @(Ln-Rijen 'Stijl' 'filmisch' $langS)) 'Stijl' $StijlNamen
Check ($ls1.beste -eq 'chaos') 'en een stijl met korte clips die echt beter is, wint nog steeds'
$ls1 = Get-Leerstand (@(Ln-Rijen 'Stijl' 'chaos' (10, 11, 12, 11, 10, 12, 11, 10)) + @(Ln-Rijen 'Stijl' 'filmisch' (50, 52, 55, 51, 50, 54, 52, 53))) 'Stijl' $StijlNamen
Check ($ls1.beste -eq '') 'de ene stijl alleen kort, de andere alleen lang: niet te zeggen waar het aan ligt, dus geen winnaar'
$ls1 = Get-Leerstand (@(Ln-Rijen 'Zoom' 'met zoom' $kortS 1 'yt') + @(Ln-Rijen 'Zoom' 'zonder zoom' $langS 1 'yt')) 'Zoom'
Check ($ls1.beste -eq '') 'ook met cijfers van YouTube'
$eenLang = @(Ln-Rijen 'Zoom' 'met zoom' $kortS) + @(Ln-Rijen 'Zoom' 'zonder zoom' $langS); $eenLang | ForEach-Object { $_.Duur = 0.0 }
Check ((Get-Leerstand $eenLang 'Zoom').groepen.Count -eq 2) 'lengte onbekend: gaat niet mis'
Check ((@(Format-Geleerd (Update-Geleerd (@(Ln-Rijen 'Zoom' 'met zoom' $kortS) + @(Ln-Rijen 'Zoom' 'zonder zoom' $langS)))) -join ' ') -match 'Zoom: met of zonder zoom maakt geen duidelijk verschil') 'en dat staat in gewone taal bij wat Kliplab leert'
"== Welke clips brengen mensen naar je stream? (doorkliks.ps1)"
$dT = [datetime]::new(2027, 1, 1, 12, 0, 0, [DateTimeKind]::Utc)
function Dr-Rij([string]$key, [int]$yt, [int]$ig, [double]$oud = 30) { return (Lr-Rij $key @{ Views = $yt; IgViews = $ig; Oud = $oud }) }
function Dr-Kliks([int]$i, [int]$y, [int]$t = 0) { return [pscustomobject]@{ overig = 0; instagram = $i; youtube = $y; tiktok = $t } }
function Dr-Json($x) { return ($x | ConvertTo-Json -Depth 8 | ConvertFrom-Json) }     # zoals het uit doorkliks.json terugkomt
$d1 = Dr-Json (Door-Meet $null @((Dr-Rij 'a' 100 50), (Dr-Rij 'b' 10 20)) 40 (Dr-Kliks 5 2) @() $dT)
Check (@($d1.perioden | Where-Object { $_ }).Count -eq 0 -and $d1.stand.volgers -eq 40 -and @($d1.stand.clips.a)[1] -eq 50) 'eerste meting: alleen de beginstand'
$vod = @([pscustomobject]@{ created_at = '2027-01-01T20:00:00Z'; duration = '3h0m0s' })
$d2 = Dr-Json (Door-Meet $d1 @((Dr-Rij 'a' 130 50), (Dr-Rij 'b' 10 90), (Dr-Rij 'nieuw' 8 9 0.5), (Dr-Rij 'later gekoppeld' 500 900 20)) 43 (Dr-Kliks 9 2 1) $vod $dT.AddDays(1))
$p2 = @($d2.perioden)[0]
Check ($p2.volgers -eq 3 -and $p2.kliks.instagram -eq 4 -and $p2.kliks.youtube -eq 0 -and $p2.kliks.tiktok -eq 1 -and $p2.live -eq 3) 'een dag later: 3 volgers, 4 kliks van Instagram en 3 uur live erbij'
Check ($p2.yt.a -eq 30 -and $p2.ig.b -eq 70 -and $p2.yt.nieuw -eq 8 -and -not $p2.ig.PSObject.Properties['a'] -and -not $p2.yt.PSObject.Properties['later gekoppeld']) 'per clip alleen de weergaven van die dag; een oude clip die nieuw in de lijst staat telt pas vanaf nu'
Check (@((Door-Meet $d2 @((Dr-Rij 'a' 140 50)) 43 (Dr-Kliks 9 2) @() $dT.AddDays(1).AddHours(5)).perioden).Count -eq 1) 'een paar uur later: nog geen nieuwe meting'
Check (@((Door-Meet $d2 @((Dr-Rij 'a' 140 60)) 45 $null @() $dT.AddDays(2)).perioden).Count -eq 1) 'server onbereikbaar: wachten, zodat kliks en weergaven van dezelfde dagen zijn'
$d3 = Door-Meet $d2 @((Dr-Rij 'a' 140 60)) 45 $null @() $dT.AddDays(5)
Check (@($d3.perioden).Count -eq 2 -and @($d3.perioden)[1].volgers -eq 2 -and -not @($d3.perioden)[1].PSObject.Properties['kliks']) 'na 3 dagen zonder server verder met alleen de volgers'
Check (@((Door-Meet $d2 @((Dr-Rij 'a' 140 60)) 45 (Dr-Kliks 9 2) @() $dT.AddDays(-3)).perioden).Count -eq 1) 'klok teruggezet: geen onzin-meting'
Check ((Door-Meet $d2 @((Dr-Rij 'a' 90 50)) 41 (Dr-Kliks 0 0) @() $dT.AddDays(2)).perioden[1].volgers -eq 0) 'minder volgers of weergaven dan eerst: telt als nul, niet als min'
# Nagemaakte maanden (vast toeval): op dagen met gesprekken komen er meer mensen, of juist niet.
function Dr-Maanden([int]$seed, [int]$dagen, [double]$keer) {
    $rnd = New-Object Random $seed
    $pois = { param([double]$l) $grens = [math]::Exp(-$l); $k = 0; $p = 1.0; do { $k++; $p *= $rnd.NextDouble() } while ($p -gt $grens); $k - 1 }
    $per = @(); $rijen = @()
    for ($d = 0; $d -lt $dagen; $d++) {
        $ig = [ordered]@{}; $yt = [ordered]@{}; $ei = 0.0; $ey = 0.0
        for ($c = 0; $c -lt 4; $c++) {
            $soort = @('praten met anderen', 'dood met reactie')[$rnd.Next(2)]; $vi = [int](60 * [math]::Exp(2 * $rnd.NextDouble())); $vy = [int](30 * [math]::Exp(2 * $rnd.NextDouble()))
            $k = "d$d c$c"; $ig[$k] = $vi; $yt[$k] = $vy; $f = $(if ($soort -eq 'praten met anderen') { $keer } else { 1.0 }); $ei += $f * $vi; $ey += $f * $vy
            $rijen += Lr-Rij $k @{ Titel = $k; Soort = $soort; Views = $vy; IgViews = $vi; Hooksoort = $(if ($soort -eq 'praten met anderen') { 'vraag' } else { 'schok' }) }
        }
        $live = @(0, 0, 3, 4)[$rnd.Next(4)]
        $per += [pscustomobject]@{ van = $dT.AddDays($d).ToString('yyyy-MM-ddTHH:mm:ssZ'); tot = $dT.AddDays($d + 1).ToString('yyyy-MM-ddTHH:mm:ssZ'); live = $live
            volgers = (& $pois (0.3 + 0.5 * $live + 0.0015 * ($ei + $ey))); kliks = (Dr-Kliks (& $pois (0.2 + 0.002 * $ei)) (& $pois (0.1 + 0.002 * $ey))); ig = [pscustomobject]$ig; yt = [pscustomobject]$yt }
    }
    return @{ Door = [pscustomobject]@{ versie = 1; stand = $null; perioden = $per }; Rijen = $rijen }
}
$dm = Dr-Maanden 7 60 3
$a1 = Leer-Alles $dm.Rijen $dm.Door
Check ($a1.moment.beste -eq 'praten met anderen' -and $a1.moment.op -eq 'stream' -and $a1.moment.keer['praten met anderen'] -gt $a1.moment.keer['dood met reactie']) "gesprekken brengen 3 keer zoveel mensen per weergave: die zoekt Kliplab nu vaker (factor $($a1.moment.keer['praten met anderen']))"
Check ((Leer-Alles $dm.Rijen).moment.beste -eq '') 'op weergaven alleen was dat niet te zien'
Check ($a1.hook.beste -eq 'vraag' -and $a1.hook.op -eq 'stream' -and (@(Leer-Tekst (Dr-Json $a1)) -join ' ') -match 'Soort hooktekst: "vraag" brengt \w+ de meeste mensen naar je stream \(schatting\)') 'hooktekst: volgt de doorkliks als die een winnaar aanwijzen'
Check ((Get-Leerstand @($dm.Rijen | ForEach-Object { $_.AnViews = 100; $_.Engaged = 60; $_ }) 'Hooksoort' $HookSoortNamen $dm.Door).op -eq 'stream') 'ook voor wat het maken van clips gebruikt'
$vals = 0; foreach ($s in 1..10) { $x = Dr-Maanden $s 40 1; if ((Leer-Alles $x.Rijen $x.Door).moment.zeker -eq 'duidelijk') { $vals++ } }
Check ($vals -le 2) "geen echt verschil: bijna nooit een duidelijke winnaar ($vals van 10)"
$w1 = Dr-Maanden 7 9 3
Check (-not (Door-Genoeg $w1.Door) -and $null -eq (Door-Groepen $w1.Door @{} @('a', 'b')) -and -not (Leer-Alles $w1.Rijen $w1.Door).moment.Contains('op')) '9 metingen: nog te weinig, Kliplab leert er niets van'
$pc = Door-PerClip $dm.Door; $echt = (Door-Telling $dm.Door); $somC = ($pc.Values | Measure-Object -Sum).Sum
Check ($somC -gt 0.3 * ($echt.kliks + $echt.volgers) -and $somC -lt ($echt.kliks + $echt.volgers)) "per clip geschat: samen $([int]$somC) van de $($echt.kliks + $echt.volgers) kliks en volgers, de rest kwam niet door clips"
$dv = Door-Verslag $dm.Door $dm.Rijen
Check (@($dv.clips).Count -eq 3 -and ($dv.regels -join ' ') -match 'Mensen naar je stream: \d+ kliks op je kijklink en \d+ nieuwe volgers op Twitch in 60 metingen' -and ($dv.regels -join ' ') -match 'Deze clips brachten naar schatting de meeste mensen') "in gewone taal: $($dv.regels[0])"
Check (((Door-Verslag $w1.Door $w1.Rijen).regels -join ' ') -match 'Nog te weinig om er clips op te kiezen') 'te weinig gemeten: dat staat er eerlijk bij'
Check (((Door-Verslag $null @()).regels -join ' ') -match 'Koppel Twitch') 'nog niets gemeten: uitleg wat te doen'
# Het hele stuk in de Clip-poster met een nep-Twitch en een nep-server.
$dOud = @{}; foreach ($n in 'Test-TwitchGekoppeld', 'Invoke-TwitchApi', 'Get-TwitchToken', 'Get-Koppeling') { $dOud[$n] = (Get-Item "function:$n").ScriptBlock }
function Test-TwitchGekoppeld { return $true }
function Get-Koppeling($f) { return [pscustomobject]@{ UserId = '4242' } }
function Get-TwitchToken([switch]$Vers) { return 'nep' }
$script:nepVolgers = 10; $script:nepKliks = Dr-Kliks 1 1; $script:nepStuk = $false
function Invoke-TwitchApi([string]$methode, [string]$pad, $query) { if ($pad -eq '/channels/followers') { return [pscustomobject]@{ total = $script:nepVolgers; data = @() } }; return [pscustomobject]@{ data = @() } }
function Invoke-RestMethod { param($Uri, $Headers, $TimeoutSec)
    if ($Uri -notlike '*/kijklink/stand' -or $Headers.Authorization -ne 'Bearer nep') { throw "onverwacht: $Uri" }
    if ($script:nepStuk) { throw 'server stuk' }
    return [pscustomobject]@{ kanaal = 'x'; links = [pscustomobject]@{ instagram = 'https://x/live/x/i' }; kliks = $script:nepKliks } }
Remove-Item -LiteralPath (Get-DoorFile) -ErrorAction SilentlyContinue
Update-Doorkliks @(Dr-Rij 'a' 100 50) $dT
$script:nepVolgers = 12; $script:nepKliks = Dr-Kliks 4 1
Update-Doorkliks @(Dr-Rij 'a' 120 90) $dT.AddDays(1)
$dd = Get-Doorkliks
Check (@($dd.perioden).Count -eq 1 -and @($dd.perioden)[0].volgers -eq 2 -and @($dd.perioden)[0].kliks.instagram -eq 3 -and @($dd.perioden)[0].ig.a -eq 40) 'doorkliks.json: volgers, kliks en weergaven van een dag'
$script:nepStuk = $true; Update-Doorkliks @(Dr-Rij 'a' 130 95) $dT.AddDays(2)
Check (@((Get-Doorkliks).perioden).Count -eq 1) 'server stuk: geen fout, morgen verder'
Check ((@(Format-Geleerd (Update-Geleerd $lr)) -join ' ') -match 'Mensen naar je stream: 3 kliks op je kijklink en 2 nieuwe volgers op Twitch in 1 meting\.' -and (Get-Content -LiteralPath $GeleerdFile -Raw | ConvertFrom-Json).stream.kliks -eq 3) 'en het staat bij wat Kliplab leert'
foreach ($n in $dOud.Keys) { Set-Item "function:$n" $dOud[$n] }
Remove-Item -LiteralPath (Get-DoorFile) -ErrorAction SilentlyContinue; Remove-Item function:Invoke-RestMethod -ErrorAction SilentlyContinue
"== Wegswipers van Instagram"
$script:Done = @{ 'w1' = [pscustomobject]@{ instagram = '1911'; duur = 20.0; datum = '2026-12-01 10:00' }; 'w2' = [pscustomobject]@{ instagram = '1912'; duur = 20.0; datum = '2026-12-02 10:00' } }
$script:wegGetal = @{ '1911' = 34.7; '1912' = 61.2 }; $script:oudAccount = $false; $script:igVraag = @()
function Invoke-RestMethod { param($Uri, $Body, $Headers)
    $script:igVraag += [string]$Body.metric
    if ($script:oudAccount -and $Body.metric -match 'skip') { throw '(#100) metric[3] must be one of the following values: views, reach' }
    $id = [regex]::Match($Uri, '/(\d+)/insights').Groups[1].Value
    $d = @([pscustomobject]@{ name = 'views'; values = @([pscustomobject]@{ value = 200 }) })
    if ($Body.metric -match 'skip') { $d += [pscustomobject]@{ name = 'reels_skip_rate'; values = @([pscustomobject]@{ value = $script:wegGetal[$id] }) } }
    return [pscustomobject]@{ data = $d }
}
$wr = @('w1', 'w2') | % { Lr-Rij $_ @{} }; Add-InstaCijfers $wr
Check ($wr[0].IgWeg -eq 34.7 -and $wr[1].IgWeg -eq 61.2 -and $script:igVraag.Count -eq 2) 'hoeveel procent meteen wegswipet komt per Reel binnen, in dezelfde aanvraag'
$script:wegGetal = @{ '1911' = 0.347; '1912' = 0.612 }; $wr = @('w1', 'w2') | % { Lr-Rij $_ @{} }; Add-InstaCijfers $wr
Check ([math]::Round($wr[0].IgWeg, 1) -eq 34.7) 'geeft Instagram een deel (0,347) in plaats van een percentage, dan rekent Kliplab dat om'
$script:oudAccount = $true; $script:igVraag = @(); $wr = @('w1', 'w2') | % { Lr-Rij $_ @{} }; Add-InstaCijfers $wr
Check ($wr[0].IgViews -eq 200 -and $wr[1].IgViews -eq 200 -and $wr[0].IgWeg -eq -1 -and $script:igVraag.Count -eq 3 -and -not $script:InstaFout) 'kent het account dat cijfer niet: een keer proberen, daarna gewoon de weergaven'
"== Kijklijn van YouTube en wie er kijkt"
$kl = Leer-Kijklijn @(1..100 | % { , @(($_ / 100), $(if ($_ -lt 10) { 1.0 - $_ * 0.04 } elseif ($_ -lt 50) { 0.6 } else { 0.4 })) }) 30
Check ($kl.Na3 -eq 62.5 -and $kl.Eind -eq 41.7 -and $kl.AfhaakSec -eq 14) "kijklijn: na 3 s nog $($kl.Na3)%, meeste kijkers weg rond seconde $($kl.AfhaakSec)"
Check ($null -eq (Leer-Kijklijn @() 30)) 'geen kijklijn (te weinig weergaven): niets verzinnen'
function Get-AccessToken { 'nep' }
$script:ytVraag = @()
function Invoke-RestMethod { param($Uri, $Body, $Headers)
    $script:ytVraag += [string]$Uri
    if ($Uri -match 'elapsedVideoTimeRatio') { if ($Uri -match 'video%3D%3Dleeg') { return [pscustomobject]@{ rows = $null } }; return [pscustomobject]@{ rows = @(1..100 | % { , @(($_ / 100), (1.0 - $_ / 200)) }) } }
    if ($Uri -match 'ageGroup') { return [pscustomobject]@{ rows = @(, @('age25-34', 'male', 55.0) + , @('age25-34', 'female', 10.0) + , @('age65-', 'male', 35.0)) } }
    if ($Uri -match 'country') { return [pscustomobject]@{ rows = @(, @('NL', 30) + , @('US', 70)) } }
    if ($Uri -match 'subscribedStatus') { throw 'unsupported' }
    if ($Uri -match '/insights') { throw 'mag pas vanaf 100 volgers' }
    return [pscustomobject]@{ followers_count = 14 }
}
$kr = @((Lr-Rij 'v1' @{ Id = 'vid1'; YtGezien = 100; YtBleef = 60 }), (Lr-Rij 'v2' @{ Id = 'leeg'; YtGezien = 100; YtBleef = 60 }), (Lr-Rij 'v3' @{ Id = 'weinig'; YtGezien = 5 }))
Update-KijkLijnen $kr
Check ($kr[0].YtNa3 -gt 80 -and $kr[1].YtNa3 -eq -1 -and $script:ytVraag.Count -eq 2) "kijklijn opgehaald per clip, niet voor clips met te weinig weergaven ($($kr[0].YtNa3)%)"
$kr2 = @(Lr-Rij 'v1' @{ Id = 'vid1' }); Add-KijkLijnen $kr2
Check ($kr2[0].YtNa3 -eq $kr[0].YtNa3) 'en bewaard: de dagelijkse ronde vraagt hem niet opnieuw'
function Get-Koppeling($p) { [pscustomobject]@{ IgId = '99'; Soort = 'instagram' } }
$pb = Get-Publiek; $pt = $pb.regels -join ' '
Check ($pt -match 'YouTube: vooral 25-34 jaar \(65%\); 90% man; 70% uit de Verenigde Staten, 30% uit Nederland\.' -and $pt -match 'Engelse hooktekst') "wie kijkt er: $($pb.regels[0])"
Check ($pt -match 'Instagram: laat pas vanaf 100 volgers zien wie er kijkt \(je hebt er nu 14\)') 'Instagram met 14 volgers: uitleg waarom er niets staat'
$gp = Update-Geleerd $dr $pb; [void](Update-Geleerd $dr)
$gpb = Lees-GeleerdBestand
Check (@($gpb.publiek.regels).Count -eq $pb.regels.Count -and $gpb.slim.versie -eq 1 -and $gpb.kijkgedrag.weg3 -eq 44) 'in geleerd.json; wie er kijkt blijft staan als het niet opnieuw is opgehaald'
Remove-Item function:Get-AccessToken, function:Get-Koppeling
Remove-Item -LiteralPath (Get-KijkLijnFile) -ErrorAction SilentlyContinue
Remove-Item function:Invoke-RestMethod, function:Get-InstaToken
$script:InstaFout = ''; $script:Done = $oudDone
Remove-Item -LiteralPath $GeleerdFile -ErrorAction SilentlyContinue
$bt = Update-BesteTijd $rows
Check ($bt -eq '21:03' -and $script:Cfg.BesteTijd -eq '21:03') "beste posttijd uit de cijfers: $bt"
# Voorgetrokken beste clips tellen niet mee bij de posttijden.
$rows | ? { $_.Uur -eq 21 } | % { $_ | Add-Member -NotePropertyName Gekozen -NotePropertyValue $true -Force }
Check ((Get-BesteUur $rows).Uur -eq 12) 'voorgetrokken clips tellen niet mee voor de beste posttijd'
$e1 = [pscustomobject]@{ ErrorDetails = [pscustomobject]@{ Message = '{"error":{"code":403,"message":"Request had insufficient authentication scopes.","status":"PERMISSION_DENIED","details":[{"reason":"ACCESS_TOKEN_SCOPE_INSUFFICIENT"}]}}' }; Exception = [pscustomobject]@{ Message = '403' } }
$e2 = [pscustomobject]@{ ErrorDetails = [pscustomobject]@{ Message = 'YouTube Analytics API has not been used in project 123 before or it is disabled.' }; Exception = [pscustomobject]@{ Message = '403' } }
Check ((Get-AnalyticsUitleg $e1) -match 'YouTube koppelen') 'uitleg bij ontbrekende toestemming'
Check ((Get-AnalyticsUitleg $e2) -match 'youtubeanalytics\.googleapis\.com') 'uitleg bij API die nog uit staat'

"=================== Viraal: staande clips maken (Kliplab maak-staand) ==================="
$staand = Join-Path $repo 'Kliplab/app/maak-staand.ps1'
$t = $null; $e = $null; [void][System.Management.Automation.Language.Parser]::ParseFile($staand, [ref]$t, [ref]$e)
Check ($e.Count -eq 0) "maak-staand syntax ($($e.Count) fouten)"
$kroot = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-test-1'
Remove-Item -Recurse -Force $kroot -ErrorAction SilentlyContinue
$kVideos = Join-Path $kroot 'Videos'; $kAi = Join-Path $kVideos 'AI-clips'; $kSoc = Join-Path (Join-Path $kroot 'Desktop') 'Clips voor socials'
$kKnip = Join-Path (Join-Path $kVideos 'Hele streams') 'Knippen'; $kCfg = Join-Path (Join-Path $kroot 'AppData') 'Kliplab'
foreach ($d in @((Join-Path $kAi 'GTA 6'), $kSoc, $kKnip, $kCfg, (Join-Path (Join-Path $kVideos 'Hele streams') 'Hulp'))) { New-Item -ItemType Directory -Force $d | Out-Null }
[IO.File]::WriteAllText((Join-Path $kSoc 'verwerkt.txt'), '')
(([pscustomobject]@{ Kanaal = 'testkanaal'; Games = @('GTA 6'); OpnameMap = $kVideos; AiMap = $kAi; SocialsMap = $kSoc; DataMap = (Join-Path $kVideos 'Hele streams') }) | ConvertTo-Json) | Set-Content -LiteralPath (Join-Path $kCfg 'instellingen.json') -Encoding UTF8
[IO.File]::WriteAllText((Join-Path $kKnip '2026-12-01 20-00-00.gedaan.txt'), "# oud formaat`n100.0;30.0;Replay 2026-12-01 20-00-00 moment 03.mp4`n100.0;30.0;Replay 2026-12-01 20-00-00 moment 01.mp4;lachen of gillen;18.0;21.0;0.512`n")
$env:KLIPLAB_TESTROOT = $kroot
& {
    . $staand -AlleenFuncties -Ffmpeg 'ffmpeg' -Ffprobe 'ffprobe'
    "== Hulpjes voor ondertitels en score"
    Check ((Ass-Tijd 3.456) -eq '0:00:03.46' -and (Ass-Tijd 3725.5) -eq '1:02:05.50') 'ASS-tijden'
    Check ((Ass-Tekst ("Kijk {uit}\ " + [char]::ConvertFromUtf32(0x1F602) + ' nu')) -eq 'Kijk (uit)/ nu') 'ASS-tekst zonder emoji en opmaaktekens'
    $w = @(); $tt = 0.0
    foreach ($x in 'Kijk', 'uit,', 'daar', 'komt', 'een', 'vrachtwagen!', 'Nee', 'nee') { $w += [pscustomobject]@{ w = $x; s = $tt; e = $tt + 0.25 }; $tt += 0.3 }
    $w[6].s = 4.0; $w[6].e = 4.3; $w[7].s = 4.35; $w[7].e = 4.6
    $pag = Maak-Paginas $w
    $pt = @($pag | % { (@($_) | % { $_.T }) -join ' ' })
    "   pagina's: " + ($pt -join ' | ')
    Check (($pt -join '|') -eq 'Kijk uit, daar|komt een|vrachtwagen!|Nee nee') 'ondertitels in korte stukjes (max 3 woorden, 16 tekens, nieuwe zin, pauze)'
    $lay = Bepaal-Layout ([pscustomobject]@{ X = 1258; Y = 608; W = 658; H = 354 })
    Check ($lay.HookY -gt $lay.CamY + $lay.CamH - 60 -and $lay.HookY -lt $lay.GameY + 60 -and $lay.OnderY -lt 1450 -and $lay.OnderY -gt $lay.GameY) "indeling met grote webcam (hook $($lay.HookY), ondertitels $($lay.OnderY))"
    $lay2 = Bepaal-Layout $null
    Check ($lay2.HookY -lt $lay2.GameY -and $lay2.OnderY -gt $lay2.GameY + $lay2.GameH) 'indeling zonder webcam: tekst boven en onder het spel'
    $ass = Maak-Ass $w 'Mama rijdt papa van de weg' 3.2 $lay 'Arial Black'
    Check ($ass -match 'Style: Hook,Arial Black' -and $ass -match ('Dialogue: 1,0:00:00\.00,0:00:03\.20,Hook,.*\\pos\(540,' + $lay.HookY + '\).*Mama rijdt papa van de weg')) 'hooktekst in de eerste seconden'
    Check (([regex]::Matches($ass, ',Onder,')).Count -eq 8) 'een ondertitelregel per woord'
    Check ($ass -match '\{\\c&H60F5C8&\}vrachtwagen!\{\\c&HFFFFFF&\}') 'woord dat gezegd wordt licht op'
    $goed = $true; $vorigeStart = -1.0
    foreach ($m in [regex]::Matches($ass, 'Dialogue: 0,(\d+):(\d\d):(\d\d\.\d\d),(\d+):(\d\d):(\d\d\.\d\d),Onder')) {
        $a1 = [double]$m.Groups[1].Value * 3600 + [double]$m.Groups[2].Value * 60 + [double]::Parse($m.Groups[3].Value, [Globalization.CultureInfo]::InvariantCulture)
        $a2 = [double]$m.Groups[4].Value * 3600 + [double]$m.Groups[5].Value * 60 + [double]::Parse($m.Groups[6].Value, [Globalization.CultureInfo]::InvariantCulture)
        if ($a2 -le $a1 -or $a1 -lt $vorigeStart) { $goed = $false }
        $vorigeStart = $a1
    }
    Check $goed 'ondertitels: elke regel eindigt na zijn begin, en ze lopen op'
    $hoog = [pscustomobject]@{ kenmerken = [pscustomobject]@{ hook = 1.0; piek = 1.5; spraak = 0.6; duur = 22.0 } }
    $laag = [pscustomobject]@{ kenmerken = [pscustomobject]@{ hook = 0.02; piek = 0.1; spraak = 0.1; duur = 55.0 } }
    Check ((Bereken-Score $hoog $null) -ge 90 -and (Bereken-Score $laag $null) -lt 30) "score: sterke clip $(Bereken-Score $hoog $null), saaie clip $(Bereken-Score $laag $null)"
    $lang = { param($keuze) [pscustomobject]@{ keuze = $keuze; kenmerken = [pscustomobject]@{ hook = 1.0; piek = 1.5; spraak = 0.6; duur = 50.0 } } }
    Check ((Bereken-Score (& $lang 'teaser') $null) -eq (Bereken-Score $hoog $null) -and (Bereken-Score (& $lang 'rustig') $null) -lt (Bereken-Score $hoog $null)) 'score: een lange clip met een hoogtepunt verliest geen punten, een lange rustige clip wel'
    $ks1 = Kort-Stuk 0.0 90.0 ([pscustomobject]@{ Van = 40.0; Tot = 45.0 }) 58.0; $ks2 = Kort-Stuk 0.0 90.0 $null 58.0; $ks3 = Kort-Stuk 2.0 30.0 $null 58.0
    Check (($ks1[1] - $ks1[0]) -eq 58 -and $ks1[0] -le 40 -and $ks1[1] -ge 45 -and $ks2[1] -eq 90 -and $ks2[0] -eq 32 -and $ks3[0] -eq 2 -and $ks3[1] -eq 30) 'zonder viraal.py: een lange clip wordt ingekort rond het moment, een korte blijft heel'
    Check ($maxSeconden -eq 58) "langste clip: standaard 60 seconden, met 2 seconden ruimte voor slow motion ($maxSeconden)"
    Check ((Bereken-Score $laag ([pscustomobject]@{ viraal = 10 })) -gt (Bereken-Score $laag $null)) 'cijfer van Claude telt mee'
    Check ((Bereken-Score $null $null) -eq -1 -and (Bereken-Score $null ([pscustomobject]@{ viraal = 7 })) -eq 67) 'zonder analyse: alleen Claude, of onbekend'
    # Gesprekken
    $gv = [pscustomobject]@{ keuze = 'rustig'; gesprek = [pscustomobject]@{ cijfer = 7; goed = @('vraag en antwoord'); mist = @('traag begin') } }
    Check ((Gesprek-Cijfer $gv $null) -eq 7 -and (Gesprek-Cijfer $gv ([pscustomobject]@{ gesprek = 4 })) -eq 4 -and (Gesprek-Cijfer $null $null) -eq -1) 'gesprek: cijfer van Claude gaat voor dat van Kliplab'
    Check ((Score-Label (Gesprek-Score 6)) -eq 'Goed' -and (Score-Label (Gesprek-Score 5)) -eq 'Zwak' -and (Score-Label (Gesprek-Score 10)) -eq 'Goed' -and (Score-Label (Gesprek-Score 10 'beter')) -eq 'Top' -and (Gesprek-Score 7 'slechter') -lt (Gesprek-Score 7) -and (Gesprek-Score -1) -eq -1) 'gesprek: vanaf 6 Goed, Top pas als Instagram dat laat zien'
    Check ((Is-GesprekClip $gv '') -and (Is-GesprekClip $null 'praten met anderen') -and -not (Is-GesprekClip ([pscustomobject]@{ keuze = 'direct' }) 'lachen of gillen')) 'gesprek: alleen bij gesprekken en clips zonder hoogtepunt'
    Check ((Gesprek-Conclusie 7 $gv $null) -eq 'Gesprek: 7 van 10. Goed: vraag en antwoord. Zwak: traag begin.' -and (Gesprek-Conclusie 4 $gv ([pscustomobject]@{ gesprek = 4; conclusie = 'Geen clou.' })) -eq 'Gesprek: 4 van 10. Geen clou.') 'gesprek: conclusie in gewone taal'
    Check ((Score-Label 75) -eq 'Top' -and (Score-Label 50) -eq 'Goed' -and (Score-Label 10) -eq 'Zwak' -and (Score-Label -1) -eq '') 'labels'
    $mi = Lees-Momentinfo
    Check ($mi['Kliplab 2026-12-01 20-00-00 moment 01'].Soort -eq 'lachen of gillen' -and $mi['Kliplab 2026-12-01 20-00-00 moment 01'].Van -eq 18 -and -not $mi.ContainsKey('Kliplab 2026-12-01 20-00-00 moment 03')) 'kniplijst: nieuw formaat gelezen, oud formaat genegeerd, oude naam omgezet'
    "== Auto-zoom en soorten hooktekst"
    $zplan = [pscustomobject]@{ Start = 9.8; Eind = 22.6; Teaser = @(17.9, 19.9) }
    $z = Bepaal-Zoom ([pscustomobject]@{ piek = 19.0 }) $zplan 2.0 14.8
    Check ($z.Count -eq 2 -and $z[0][0] -eq 0.8 -and $z[0][1] -eq 2 -and $z[1][0] -eq 10.9 -and $z[1][1] -eq 12.4) "zoom in de teaser en in het verhaal ($(($z | % { $_ -join '-' }) -join ', '))"
    $z2 = Bepaal-Zoom ([pscustomobject]@{ piek = 9.9 }) ([pscustomobject]@{ Start = 9.8; Eind = 22.6; Teaser = $null }) 0.0 12.8
    Check ($z2.Count -eq 1 -and $z2[0][0] -eq 0 -and $z2[0][1] -eq 1.3) 'zoom aan het begin begint niet voor 0'
    $z3 = Bepaal-Zoom ([pscustomobject]@{ piek = $null }) $zplan 2.0 14.8; $z4 = Bepaal-Zoom $null $zplan 2.0 14.8
    Check (@($z3).Count -eq 0 -and @($z4).Count -eq 0) 'geen hoogtepunt = geen zoom'
    $sf = Spel-Filter 70 1180 $z
    Check ($sf -match '^\[c\]crop=1180:1080:70:0,scale=1080:988,perspective=' -and $sf -match 'sense=source:eval=frame' -and $sf -match '0\.25\*clip\(\(in/60-0\.8\)/0\.22,0,1\)' -and $sf -match 'clip\(\(12\.4-in/60\)/0\.35,0,1\)' -and $sf -notmatch 'overlay|enable=' -and $sf.EndsWith('[game]')) 'zoomfilter: 1,25x glijdend in en uit (geen sprong), alleen in de zoomstukken'
    $zx = Zoom-Expr @(, @(1.0, 2.0, 0.3, 0.2, 0.4))
    Check ($zx -eq '(1+0.3*clip((in/60-1)/0.2,0,1)*clip((in/60-1)/0.2,0,1)*(3-2*clip((in/60-1)/0.2,0,1))*clip((2-in/60)/0.4,0,1)*clip((2-in/60)/0.4,0,1)*(3-2*clip((2-in/60)/0.4,0,1)))') "glijdende zoom: zacht in (0,2 s) en uit (0,4 s) ($zx)"
    Check ((Zoom-Expr @(, @(1.0, 2.0, 0.1, 0, 0))) -eq '(1+0.1*gte(in/60,1)*lt(in/60,2))' -and (Zoom-Expr @()) -eq '1') 'harde wissel alleen als dat gevraagd wordt (op een knip)'
    Check ((Spel-Filter 110 1380 @()) -eq '[c]crop=1380:1080:110:0,scale=1080:846[game]') 'zonder zoom: gewoon spelbeeld'
    "== Pro-bewerking: plan, tekst en filters"
    $pw = @([pscustomobject]@{ w = 'Kijk'; s = 3.0; e = 3.4 }, [pscustomobject]@{ w = 'HELP!'; s = 5.0; e = 5.4 }, [pscustomobject]@{ w = 'help'; s = 5.2; e = 5.5 }, [pscustomobject]@{ w = 'boem'; s = 9.0; e = 9.4 })
    $pplan = [pscustomobject]@{ Start = 9.8; Eind = 22.6; Teaser = @(17.9, 19.9); Slowmo = $null
        Knip = @([pscustomobject]@{ A = 3.0; B = 5.0 }, [pscustomobject]@{ A = 8.0; B = 9.5 }) }
    $pp = Pro-Plan $pplan $pw @('help', 'boem') @(1.0, 11.2) 2.0 12.3
    Check ($pp.Bevries -and $pp.Bevries[0] -eq 10.95 -and $pp.Bevries[1] -eq 0.6) "freeze 0,25 s voor de laatste clou ($($pp.Bevries -join ', '))"
    Check ($null -eq (Pro-Plan $pplan $pw @() @(11.2) 2.0 12.3 $false).Bevries) 'geen echte clou: geen freeze'
    Check ($null -eq (Pro-Plan $pplan $pw @() @(11.2) 2.0 12.3 $true $true).Bevries) 'met webcam (de clou is een reactie): geen freeze, de webcam zoomt in'
    Check ((@($pp.Woesj) -join ',') -eq '5,8') "woesj op elke knip (op $(@($pp.Woesj) -join ' en ') s)"
    $zz = (@($pp.Zacht) | % { $_ -join '-' }) -join ' '
    $zp = (@($pp.Punch) | % { $_ -join '-' }) -join ' '
    Check ($zz -eq '0-2 5-8' -and $zp -eq '5-5.8 9-9.8') "zoom-wissel om en om per knip (teaser, 5-8 s: $zz), glijdende punch-in op de kernwoorden ($zp)"
    Check ((@($pp.Pop) -join ',') -eq '5,9') "plop op de kernwoorden, niet twee keer kort na elkaar ($(@($pp.Pop) -join ', '))"
    $pplan.Slowmo = @(10.9, 11.9)
    Check ($null -eq (Pro-Plan $pplan $pw @() @(11.2) 2.0 12.3).Bevries) 'met slow motion: geen freeze erbij (hoogstens 1 tijd-effect)'
    $pv = Pro-Plan ([pscustomobject]@{ Start = 0; Eind = 20; Teaser = $null; Slowmo = $null; Knip = @() }) @() @() @() 0.0 20.0
    Check ($null -eq $pv.Bevries -and @($pv.Zacht).Count -eq 0 -and @($pv.Pop).Count -eq 0) "zonder clou en knippen: geen freeze en geen zoom-wissels (een sprong midden in een shot lijkt een foutje)"
    $pplan.Slowmo = $null
    Check ($null -eq (Pro-Plan $pplan $pw @() @(0.5) 2.0 12.3).Bevries -and $null -eq (Pro-Plan $pplan $pw @() @(11.9) 2.0 12.3).Bevries) 'clou in de eerste seconde of vlak voor het eind: geen freeze'
    $aGewoon = Maak-Ass $w 'Hook' 3.2 $lay 'Arial Black' $ClipStijlen['reactie']
    $aPro = Maak-Ass $w 'Hook' 3.2 $lay 'Arial Black' $ClipStijlen['reactie'] $null $null $true 15.0
    Check ($aGewoon -eq (Maak-Ass $w 'Hook' 3.2 $lay 'Arial Black' $ClipStijlen['reactie'] $null $null $false 15.0) -and $aGewoon -notmatch 'HookKlein|Balk') 'zonder Pro: tekst precies zoals het was'
    Check ($aPro -match ('Dialogue: 1,0:00:03\.20,0:00:15\.00,HookKlein,.*\\pos\(540,' + $lay.HookY + '\).*\}Hook')) 'Pro: hooktekst blijft daarna klein op de naad staan tot het eind'
    Check ($aPro -match ('Dialogue: 3,0:00:00\.00,0:00:15\.00,Balk,.*\\pos\(0,' + ($lay.GameY + $lay.GameH) + '\).*\\fscx0\\t\(0,15000,\\fscx100\)\\p1\}m 0 0 l 1080 0')) 'Pro: voortgangsbalk onder het spelbeeld, in 15 s vol'
    Check ((Spel-Filter 70 1180 $z 1.25 0 @()) -eq (Spel-Filter 70 1180 $z)) 'zonder zoom-wissels: zoomfilter zoals het was'
    $sfz = Spel-Filter 70 1180 $z 1.25 0 @(, @(2, 5)) @(, @(9, 9.8))
    Check ($sfz -match '0\.1\*gte\(in/60,2\)\*lt\(in/60,5\)' -and $sfz -match 'max\(' -and $sfz -match '0\.25\*clip' -and $sfz -match '0\.08\*clip\(\(in/60-9\)/0\.12' -and $sfz.EndsWith('[game]')) 'zoom-wissel 1,1x hard op de knip, punch-in op het hoogtepunt en het kernwoord glijdend (de grootste telt)'
    Check ((Tijd-Filter ([pscustomobject]@{ Slowmo = $null; Bevries = $null })) -eq ';[vx]null[v];[au1]anull[au]') 'zonder slow motion en freeze: niets'
    $tf = Tijd-Filter ([pscustomobject]@{ Slowmo = @(10.9, 11.9); Bevries = @(10.9, 0.6) })
    Check ($tf -match 'split=4' -and $tf -match 'asplit=3' -and $tf -match 'tpad=stop_mode=clone:stop_duration=0\.6' -and $tf -match 'concat=n=4:v=1' -and $tf -match 'afade=t=out:st=10\.885' -and $tf -match 'atempo=0\.6,afade=t=in') 'freeze + slow motion: gewoon, freeze, slow motion; geluid fadet rond de freeze'
    Check ($tf -match 'fps=30,setpts=PTS/0\.6,minterpolate=fps=60:mi_mode=mci' -and $tf -notmatch 'scale=1144' -and $tf -match ("drawbox=x=0:y=" + (Bepaal-Layout $null).GameY + ":w=1080:h=" + (Bepaal-Layout $null).GameH + ":color=white@0\.35")) 'slow motion met berekende tussenbeelden (vloeiend); freeze zonder verspringen, zachte flits alleen over het spelbeeld'
    $tel = @{}; for ($i = 1; $i -le 200; $i++) { $k = Kies-HookSoort ('Kliplab 2026-12-0' + ($i % 9) + ' 20-00-00 moment ' + $i); $tel[$k] = 1 + [int]$tel[$k] }
    Check ($tel.Count -eq 5 -and @($tel.Values | ? { $_ -lt 20 }).Count -eq 0) "hooksoorten wisselen ($(($tel.Keys | Sort-Object | % { $_ + ' ' + $tel[$_] }) -join ', '))"
    Check ((Kies-HookSoort 'a') -eq (Kies-HookSoort 'a')) 'zelfde clip = zelfde hooksoort (ook bij opnieuw maken)'
    Check ((Hook-Opdracht 'vraag') -match 'een vraag die nieuwsgierig maakt' -and (Hook-Opdracht '') -match 'nieuwsgierig') 'opdracht voor Claude per hooksoort'
    "== Hooktekst: invalshoeken, taal van kijkers en de kritische kijker"
    $ho = Hoeken-Opdracht
    Check ($HookHoeken.Count -eq 6 -and @($HookHoeken.Keys | ? { $ho -notmatch $_ }).Count -eq 0 -and $ho -match 'Geen twee') 'een hook per invalshoek, geen variaties'
    $krPad = Join-Path $kCfg 'kijkersreacties.txt'
    Check ((Kijkers-Deel) -eq '') 'geen reacties ingevuld: niets extra naar Claude'
    [IO.File]::WriteAllLines($krPad, [string[]](@('# uitleg', '', '@jan.123 ik ging stuk https://x.nl/a') + @(1..24 | % { "reactie nummer $_" })))
    $kr = @(Lees-KijkersReacties)
    Check ($kr.Count -eq 20 -and $kr[-1] -eq 'reactie nummer 24' -and ($kr -join ' ') -notmatch 'uitleg') "de laatste 20 reacties, zonder uitlegregels ($($kr.Count))"
    [IO.File]::WriteAllLines($krPad, [string[]]@('# uitleg', '@jan.123 ik ging stuk https://x.nl/a'))
    $kd = Kijkers-Deel
    Check ($kd -match '- "ik ging stuk"' -and $kd -notmatch 'jan|https') 'namen en links gaan niet mee naar Claude'
    # Voor wie de clips zijn en waar die kijkers op zoeken (twee vakken bij Instellingen)
    $doelgroep = ''; $zoekwoorden = ''
    Check ((Publiek-Deel) -eq '') 'geen doelgroep en geen zoekwoorden: niets extra naar Claude'
    $doelgroep = 'Nederlandse gamers die "Arma Reforger" spelen'; $zoekwoorden = ''
    $pd = Publiek-Deel
    Check ($pd -match "bedoeld voor: Nederlandse gamers die 'Arma Reforger' spelen\." -and $pd -match 'los citaat' -and $pd -notmatch 'Op deze woorden' -and $pd -notmatch '"') 'doelgroep gaat mee, zonder dubbele aanhalingstekens'
    $doelgroep = ''; $zoekwoorden = "#arma reforger nederlands, grappige game momenten;  ,arma reforger nederlands`r`ngta 6 fails," + ('x' * 41)
    $pw = @(Publiek-Woorden)
    Check (($pw -join '|') -eq 'arma reforger nederlands|grappige game momenten|gta 6 fails') "zoekwoorden: zonder #, zonder dubbele, lege en te lange ($($pw -join '|'))"
    $pd = Publiek-Deel
    Check ($pd -match 'zoeken die kijkers: arma reforger nederlands, grappige game momenten, gta 6 fails\.' -and $pd -match 'Past er geen' -and $pd -notmatch 'bedoeld voor') 'alleen zoekwoorden: die gaan mee, alleen als ze passen'
    $zoekwoorden = (1..20 | % { "woord $_" }) -join ','; $doelgroep = 'a' * 300
    Check (@(Publiek-Woorden).Count -eq 12 -and (Publiek-Deel) -match ('bedoeld voor: ' + ('a' * 200) + '\.')) 'hooguit 12 zoekwoorden en 200 tekens doelgroep'
    $doelgroep = ''; $zoekwoorden = ''
    Check ([IO.File]::ReadAllText($staand) -match [regex]::Escape('$(Kijkers-Deel)$(Publiek-Deel)')) 'doelgroep en zoekwoorden staan in de vraag aan Claude'
    $saTekst = [IO.File]::ReadAllText((Join-Path $repo 'Kliplab/app/Stream-app.ps1'))
    Check ($saTekst -match "Veld \`$kInstKanaal 'Doelgroep'" -and $saTekst -match "Veld \`$kInstKanaal 'Zoekwoorden'" -and $saTekst -match "Doelgroep\s+= ''" -and $saTekst -match "Zoekwoorden = ''") 'Instellingen: vakken Doelgroep en Zoekwoorden, standaard leeg'
    Check ((Schone-Hook 'Hij vertrouwde de verkeerde') -and -not (Schone-Hook 'Kijk') -and -not (Schone-Hook 'een twee drie vier vijf zes zeven acht negen') -and -not (Schone-Hook 'Kijk dit #gta') -and -not (Schone-Hook $null)) 'alleen een korte, schone hooktekst is bruikbaar'
    $o = '{"hook":"Wacht op het einde","hooks":["Wacht op het einde","Mama liet hem gewoon staan","x"],"gebeurt":"Mama rijdt weg zonder papa","waarom":"grappig"}' | ConvertFrom-Json
    Check ((@(Hook-Kandidaten $o) -join '|') -eq 'Wacht op het einde|Mama liet hem gewoon staan') 'kandidaten: geen dubbele en geen onbruikbare'
    $echteRoep = ${function:Roep-Claude}
    function Roep-Claude([string]$sleutel, $inhoud, [int]$maxTokens) { $script:krVraag = [string]$inhoud[0].text; return $script:krAntwoord }
    $script:krAntwoord = '{"kritiek":"al honderd keer gelezen","beste":"Papa bleef ALLEEN achter","waarom":"ik wil weten waarom"}' | ConvertFrom-Json
    $kh = Kraak-Hook 'sleutel' $o 'rij maar' 'schok' 'Oude hook hier'
    Check ($kh.Hook -eq 'Papa bleef ALLEEN achter' -and $kh.Kritiek -eq 'al honderd keer gelezen') 'de kritische kijker mag een betere hook kiezen'
    Check ($script:krVraag -match 'Waarom scrol je' -and $script:krVraag -match 'Mama rijdt weg zonder papa' -and $script:krVraag -match 'ik ging stuk' -and $script:krVraag -match 'Oude hook hier' -and $script:krVraag -match 'uitroep dat er iets misgaat') 'de vraag bevat wat er gebeurt, de taal van kijkers, de soort en de afgekeurde hook'
    Check ($null -eq (Kraak-Hook 'sleutel' $o '' 'schok' 'Papa bleef alleen achter')) 'hook wisselen: nooit de oude hook terug'
    $script:krAntwoord = '{"beste":"veel te lang om in drie seconden groot in beeld te lezen"}' | ConvertFrom-Json
    Check ($null -eq (Kraak-Hook 'sleutel' $o '' 'schok')) 'onbruikbaar antwoord: de eerste hook blijft staan'
    $script:krAntwoord = $null
    Check ($null -eq (Kraak-Hook 'sleutel' $o '' 'schok')) 'geen antwoord van Claude: de eerste hook blijft staan'
    ${function:Roep-Claude} = $echteRoep
    $script:krBody = ''
    function Invoke-RestMethod { param($Method, $Uri, $TimeoutSec, $Headers, $ContentType, $Body) $script:krBody = [Text.Encoding]::UTF8.GetString($Body); return [pscustomobject]@{ content = @([pscustomobject]@{ type = 'text'; text = 'Hier: {"beste":"Hij koos de verkeerde vriend"}' }) } }
    $kh = Kraak-Hook 'sleutel' $o 'rij maar' ''
    $kb = $script:krBody | ConvertFrom-Json
    Check ($kh.Hook -eq 'Hij koos de verkeerde vriend' -and $kb.max_tokens -eq 700 -and @($kb.messages[0].content).Count -eq 1 -and $kb.messages[0].content[0].type -eq 'text') 'de tweede vraag is alleen tekst (geen beelden) en het antwoord wordt gelezen'
    Remove-Item Function:\Invoke-RestMethod
    Remove-Item -LiteralPath $krPad -Force
    "== Clips keuren op je telefoon: een andere versie bij Hook wisselen, Effecten minder en Opnieuw maken"
    $bjMap = Join-Path $kroot 'briefjes'; New-Item -ItemType Directory -Force $bjMap | Out-Null
    [IO.File]::WriteAllLines((Join-Path $bjMap 'a.txt'), [string[]]@('telefoon', 'keuze=hook', 'ronde=3'))
    $bj = Lees-Briefje (Join-Path $bjMap 'a.txt')
    Check ($bj.Keuze -eq 'hook' -and $bj.Ronde -eq 3 -and -not $bj.Pro) 'briefje van de telefoon: keuze en ronde gelezen'
    [IO.File]::WriteAllLines((Join-Path $bjMap 'b.txt'), [string[]]@('pro', '2026-12-16 14:00'))
    $bj = Lees-Briefje (Join-Path $bjMap 'b.txt')
    Check ($bj.Pro -and -not $bj.Keuze -and $bj.Ronde -eq 0) 'oud briefje "pro" (knop Pro-bewerking) werkt nog zoals het was'
    Check ((Volgende-HookSoort 'vraag' 1) -eq 'schok' -and (Volgende-HookSoort 'herkenning' 4) -eq 'eigen' -and (Volgende-HookSoort 'eigen' 5) -eq 'vraag' -and $HookSoorten.Contains((Volgende-HookSoort '' 2))) 'hook wisselen: steeds de volgende hooksoort'
    $as = @(1..6 | % { Andere-Stijl 'chaos' $_ })
    Check (($as -notcontains 'chaos') -and @($as | Sort-Object -Unique).Count -eq 2 -and $as[0] -ne $as[1]) "opnieuw maken: altijd een andere stijl dan de vorige, elke ronde om en om ($($as -join ', '))"
    $rs = Rustige-Stijl $ClipStijlen['chaos']
    Check ($rs.Zoom -eq 0 -and $rs.Slowmo -eq 0 -and $rs.Bas -eq 0 -and $rs.Woesj -eq 0 -and $rs.Schok -eq 0 -and -not $rs.CamZoom -and $rs.Gloed -eq $ClipStijlen['chaos'].Gloed -and $ClipStijlen['chaos'].Zoom -eq 1.3 -and $ClipStijlen['chaos'].Slowmo -eq 1.0) 'effecten minder: geen zoom, schokjes, slow motion of geluidseffecten; ondertitels blijven; de stijl zelf blijft heel'
    # Zonder Claude een hooktekst van de gevraagde soort: alleen zo valt te leren welke soort werkt.
    $fout = @()
    foreach ($so in 'dood met reactie', 'lachen of gillen', 'praten met anderen', 'druk gesprek met elkaar', 'algemeen') { foreach ($hs in @($HookSoorten.Keys | ? { $_ -ne 'eigen' })) { foreach ($gm in 'GTA 6', '') {
        $e = Eigen-Hook @() @() $gm $so 'Kliplab x' '' 0 $hs
        if ($e.HookSoort -ne $hs -or -not $e.Tekst -or $e.Tekst -match '\{|  ' -or @($e.Tekst -split ' ').Count -gt 8) { $fout += "$so/$hs/$gm" } } } }
    Check (-not $fout.Count) "hooktekst zonder Claude: bij elk moment een tekst van elke soort $($fout -join ', ')"
    $e1 = Eigen-Hook @() @() '' 'dood met reactie' 'Kliplab x' '' 0 'vraag'; $e2 = Eigen-Hook @() @() '' 'dood met reactie' 'Kliplab x' $e1.Tekst 0 'vraag'
    Check ($e2.Tekst -ne $e1.Tekst -and $e2.HookSoort -eq 'vraag') "andere tekst, zelfde soort: $($e1.Tekst) / $($e2.Tekst)"
    Check ((Eigen-Hook @() @() '' 'rustig' 'Kliplab x' '' 0 'schok').HookSoort -eq 'uitspraak') 'rustig moment: nooit een schok, dan de volgende soort (en die wordt bewaard)'
    # Hook uit eigen woorden: alleen een pakkende zin die heel zeker verstaan is en later in de clip valt.
    $ew = { param([string]$zin, [double]$s, [double]$p, [double]$laagste = -1) $k = 0; foreach ($d in ($zin -split ' ')) { [pscustomobject]@{ w = $d; s = $s + $k * 0.3; e = $s + $k * 0.3 + 0.25; p = $(if ($k -eq 1 -and $laagste -ge 0) { $laagste } else { $p }); pauze = $(if ($k) { 0.05 } else { 2.0 }); midden = $false; vervolg = $false }; $k++ } }
    $ewGoed = @(& $ew 'We lopen even verder naar boven.' 1 0.95) + @(& $ew 'Waarom rijd jij in de sloot?' 9 0.95)
    $e = Eigen-Hook $ewGoed @() 'GTA 6' 'algemeen' 'Kliplab x' '' 0 'eigen'
    Check ($e.HookSoort -eq 'eigen' -and $e.Tekst -match '(?i)^waarom rijd jij in de sloot\?$') "hook uit eigen woorden: $($e.Tekst)"
    $e = Eigen-Hook $ewGoed @() 'GTA 6' 'algemeen' 'Kliplab x' $e.Tekst 0 'eigen'
    Check ($e.HookSoort -ne 'eigen' -and $e.Tekst) "hook wisselen: niet nog een keer dezelfde eigen zin ($($e.HookSoort))"
    $fout = @()
    foreach ($g in @(@('onzeker', @(& $ew 'Waarom rijd jij in de sloot?' 9 0.7)), @('een woord onzeker', @(& $ew 'Waarom rijd jij in de sloot?' 9 0.98 0.4)),
            @('in het begin', @(& $ew 'Waarom rijd jij in de sloot?' 1 0.95)), @('vlakke zin', @(& $ew 'We lopen even verder.' 9 0.95)), @('niets gezegd', @()))) {
        $e = Eigen-Hook $g[1] @() 'GTA 6' 'algemeen' 'Kliplab x' '' 0 'eigen'
        if ($e.HookSoort -eq 'eigen' -or -not $e.Tekst -or -not $HookSoorten.Contains($e.HookSoort)) { $fout += $g[0] }
    }
    Check (-not $fout.Count) "geen goede eigen zin: een andere soort, en die wordt bewaard $($fout -join ', ')"
    # Een kleur per stem in de ondertitels (alleen met twee of meer microfoonsporen).
    $swW = @(@('Waar', 1.0, 1), @('ben', 1.4, 1), @('je?', 1.8, 1), @('Hier', 2.2, 2), @('dan!', 2.6, 2), @('Hallo', 4.0, 0)) | % { [pscustomobject]@{ w = $_[0]; s = $_[1]; e = $_[1] + 0.3; wie = $_[2] } }
    $swLay = [pscustomobject]@{ HookY = 700; OnderY = 1400; GameY = 700; GameH = 700 }
    $micSporen = '3|1=Sam|2=Lisa'; $swFout = @()
    foreach ($st in @($ClipStijlen.Keys)) {
        $sa = Maak-Ass $swW '' 0 $swLay 'Arial' $ClipStijlen[$st]
        $r = @($sa -split "`r?`n" | ? { $_ -match '^Dialogue: \d,.*,Onder,' })
        if (@($r | ? { $_ -match 'Waar' -and $_ -match '1c&HFFD27A&' }).Count -lt 1 -or @($r | ? { $_ -match 'Hier' -and $_ -match '1c&HC49BFF&' }).Count -lt 1) { $swFout += $st }
        if (@($r | ? { $_ -match 'Hallo' -and $_ -match 'FFD27A|C49BFF' }).Count -or @($r | ? { $_ -match 'je\?.*Hier' }).Count) { $swFout += "$st wit" }
    }
    Check (-not $swFout.Count) "elke stem een eigen kleur, andere stemmen wit, nooit twee mensen in een stukje $($swFout -join ', ')"
    $micSporen = '2|1=Sam'
    Check ((Stem-Kleur 1) -eq 'FFFFFF') 'een microfoon: gewoon witte ondertitels'
    $micSporen = ''
    Check ((Maak-Ass $swW '' 0 $swLay 'Arial' $ClipStijlen['chaos']) -notmatch '1c&H') 'geen microfoonsporen: zoals het was'
    # De opening: zonder cijfers gelijk verdeeld, met cijfers vaker wat werkt.
    $script:geleerd = $false; $script:telGeleerd = $false
    $tel = @{}; 1..300 | % { $o = Kies-Opening ('Kliplab 2026-12-28 20-00-00 moment {0:D2}' -f $_); $tel[$o] = 1 + [int]$tel[$o] }
    Check ($tel.Count -eq 3 -and @($tel.Values | ? { $_ -lt 70 }).Count -eq 0) "drie openingen, ongeveer even vaak ($(($tel.Keys | Sort-Object | % { $_ + ' ' + $tel[$_] }) -join ', '))"
    $script:geleerd = [pscustomobject]@{ slim = [pscustomobject]@{ opening = [pscustomobject]@{ kansen = [pscustomobject]@{ hoogtepunt = 0.1; direct = 0.1; gezicht = 0.8 } }; hook = [pscustomobject]@{ metingen = 12; kansen = [pscustomobject]@{ vraag = 0.1; schok = 0.7; uitspraak = 0.1; herkenning = 0.1 } } } }
    $tel = @{}; 1..300 | % { $o = Kies-Opening ('Kliplab 2026-12-28 20-00-00 moment {0:D2}' -f $_); $tel[$o] = 1 + [int]$tel[$o]; $o = Kies-HookSoort ('Kliplab 2026-12-28 20-00-00 moment {0:D2}' -f $_); $tel[$o] = 1 + [int]$tel[$o] }
    Check ($tel['gezicht'] -gt 200 -and $tel['direct'] -gt 5 -and $tel['schok'] -gt 170 -and $tel['vraag'] -gt 5) "met cijfers vaker wat werkt, de rest blijft meedoen (gezicht $($tel['gezicht']), schok $($tel['schok']) van 300)"
    Check (@(1..50 | % { Kies-Opening "k$_" 'gezicht' } | ? { $_ -eq 'gezicht' }).Count -eq 0) 'Opnieuw maken: een andere opening dan de vorige'
    $script:geleerd = $null; $script:telGeleerd = $null
    $og = Opening-Gezicht @() 'U' 14.0
    Check ($og.Count -eq 1 -and $og[0].Van -eq 0 -and $og[0].Tot -eq $OpeningGezicht -and $og[0].Hard) 'opening gezicht: de webcam staat meteen groot in beeld'
    $og = Opening-Gezicht @([pscustomobject]@{ Van = 1.0; Tot = 4.0; Soort = 'reactie'; U = 'x'; Hard = $false; HardUit = $false }) 'U' 14.0
    Check ($og.Count -eq 1 -and $og[0].Van -eq 0 -and $og[0].Tot -eq 4) 'staat er al een webcam-moment aan het begin, dan begint dat eerder (geen twee wissels vlak na elkaar)'
    $h1 = Andere-Hook @() @() 'GTA 6' 'dood met reactie' 'Kliplab 2026-12-19 20-00-00 moment 01' '' 1
    $h2 = Andere-Hook @() @() 'GTA 6' 'dood met reactie' 'Kliplab 2026-12-19 20-00-00 moment 01' $h1 2
    $h3 = Andere-Hook @() @() 'GTA 6' 'dood met reactie' 'Kliplab 2026-12-19 20-00-00 moment 01' $h2 3
    Check ($h1 -and $h2 -and $h3 -and $h1 -ne $h2 -and $h2 -ne $h3 -and "$h1$h2$h3" -notmatch '[\uD800-\uDFFF]') "hook wisselen zonder Claude: steeds een andere hooktekst, zonder emoji ($h1 / $h2 / $h3)"
    "== Wat je bij het keuren typte toepassen (wensen)"
    [IO.File]::WriteAllLines((Join-Path $bjMap 'w.txt'), [string[]]@('telefoon', 'keuze=wens', 'ronde=2', 'wens=lengte:-2,tekst:1,hookanders:2'))
    $bj = Lees-Briefje (Join-Path $bjMap 'w.txt')
    Check ($bj.Keuze -eq 'wens' -and $bj.Ronde -eq 2 -and $bj.Wensen['lengte'] -eq -2 -and $bj.Wensen['tekst'] -eq 1 -and $bj.Wensen['hookanders'] -eq 2) 'briefje: wensen gelezen'
    $zetGeleerd = { param($json) $p = Join-Path $kCfg 'telefoon-geleerd.json'; if ($json) { [IO.File]::WriteAllText($p, $json) } else { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue }; $script:telGeleerd = $null }
    & $zetGeleerd ''; $script:clipWensen = @{}
    $wl = Wens-Lengte 58 40; $s0 = Wens-Stijl $ClipStijlen['chaos']
    Check ($wl.Max -eq 58 -and $wl.Min -eq 10 -and (Wens-Stuk).Count -eq 0 -and $s0.Zoom -eq $ClipStijlen['chaos'].Zoom -and $s0.Grootte -eq $ClipStijlen['chaos'].Grootte -and $s0.Bas -eq $ClipStijlen['chaos'].Bas -and $s0.Slowmo -eq $ClipStijlen['chaos'].Slowmo) 'niets getypt: alles zoals het was'
    & $zetGeleerd '{"wensen":{"lengte":-1,"tekst":1,"zoom":-1,"geluid":-1,"begin":-1,"einde":1,"hook":-1},"kort_van":30,"mijd_hooks":["Dit ging mis"]}'
    $wl = Wens-Lengte 58 0; $s1 = Wens-Stijl $ClipStijlen['chaos']
    Check ($wl.Max -eq 45 -and $wl.Min -eq 10) "een keer 'te lang' bij een clip van 30 s: hooguit 45 s ($($wl.Max))"
    Check ($s1.Grootte -eq 92 -and $s1.Tekens -eq 13 -and $s1.Zoom -gt 1 -and $s1.Zoom -lt $ClipStijlen['chaos'].Zoom -and $s1.Bas -lt $ClipStijlen['chaos'].Bas -and $s1.HookMaat -eq 0.85 -and $ClipStijlen['chaos'].Grootte -eq 80) "geleerd: grotere ondertitels, minder zoom, zachtere effecten, kleinere hook; de stijl zelf blijft heel"
    Check (((Wens-Stuk) -join ' ') -eq '--aanloop 5 --na 2') 'geleerd: sneller beginnen en later stoppen'
    $script:clipWensen = @{ lengte = -2; tekst = 2; zoom = -2; slowmo = -2 }
    $wl = Wens-Lengte 58 40; $s2 = Wens-Stijl $ClipStijlen['chaos']
    Check ($wl.Max -eq 30 -and $s2.Grootte -eq 104 -and $s2.Zoom -eq 1 -and $s2.Slowmo -eq 0) 'voor deze clip gevraagd: een kwart korter, ondertitels fors groter, geen zoom of slow motion'
    $script:clipWensen = @{ lengte = 2 }; $wl = Wens-Lengte 58 20
    Check ($wl.Min -eq 28 -and $wl.Max -eq 58) 'voor deze clip langer: minstens 40% langer dan de vorige versie'
    $script:clipWensen = @{ lengte = 2 }; $wl = Wens-Lengte 58 55
    Check ($wl.Min -le $wl.Max -and $wl.Max -eq 58) 'langer dan mag kan niet'
    [IO.File]::WriteAllLines((Join-Path $bjMap 'x.txt'), [string[]]@('telefoon', 'keuze=wens', 'ronde=1', 'wens=lengte:2', 'tijd=duur:45,voor:-4'))
    $bj = Lees-Briefje (Join-Path $bjMap 'x.txt')
    Check ($bj.Tijden['duur'] -eq 45 -and $bj.Tijden['voor'] -eq -4 -and -not (Lees-Briefje (Join-Path $bjMap 'w.txt')).Tijden.Count) 'briefje: de seconden die je noemde'
    $r1 = Reken-Stuk @{ lengte = 2 } @{} 27.4 30; $r2 = Reken-Stuk @{ lengte = 2 } @{ duur = 45 } 27.4 30; $r3 = Reken-Stuk @{ begin = -2 } @{ voor = -4 } 27.4 30; $r4 = Reken-Stuk @{ einde = 2 } @{} 27.4 30
    Check ($r1.Wil -eq 42 -and $r1.Doel -gt 39 -and $r1.Door -gt 0 -and $r2.Doel -eq 45 -and $r2.Precies -and $r3.Voor -eq -4 -and -not $r3.Doel -and $r4.Kant -eq 'na' -and $r4.Doel -gt 33) 'langer (30 naar 42 s of meer), precies 45 s, eerste 4 s eraf, later stoppen'
    Check ($null -eq (Reken-Stuk @{ tekst = 2; lengte = 1 } @{} 27.4 30) -and $null -eq (Reken-Stuk @{ lengte = -2 } @{ duur = 40; max = 1 } 27.4 30)) 'grotere ondertitels, of "hooguit 40" bij een clip van 30 s: aan het stuk verandert niets'
    $r5 = Reken-Stuk @{ einde = -2 } @{ stop = 25 } 27.4 30; $r6 = Reken-Stuk @{ begin = -2; einde = -2 } @{ voor = -5; stop = 25 } 27.4 30
    Check ($r5.Na -eq -5 -and -not $r5.Voor -and -not $r5.Doel -and $r5.Wil -eq 25 -and $r6.Voor -eq -5 -and $r6.Na -eq -5 -and $r6.Wil -eq 20 -and $null -eq (Reken-Stuk @{ einde = -2 } @{ stop = 25 } 18 20)) 'stop bij 25 seconden: alleen het eind eraf, en niets als de clip al korter was'
    Check ((Rek-Reden @{ Wil = 90; Beperkt = '' } 58) -match '60 seconden' -and (Rek-Reden @{ Wil = 45; Beperkt = 'opname' } 38) -match 'opname' -and (Rek-Reden @{ Wil = 45; Beperkt = '' } 43) -eq '') 'lukt langer niet, dan zegt hij waarom'
    # Een lang woord met grote letters valt niet buiten beeld: dat ene stukje wordt kleiner.
    $script:clipWensen = @{ tekst = 2 }
    $assG = Maak-Ass @([pscustomobject]@{ w = 'Verantwoordelijkheid'; s = 1.0; e = 1.8 }, [pscustomobject]@{ w = 'kijk'; s = 3.0; e = 3.3 }) '' 0 $lay 'Arial Black' (Wens-Stijl $ClipStijlen['reactie'])
    $fsG = $(if ($assG -match '\\fs(\d+)[^\r\n]*Verantwoordelijkheid') { [int]$Matches[1] } else { 0 })
    Check ($fsG -ge 60 -and $fsG -lt 114 -and $assG -notmatch '\\fs\d+[^\r\n]*kijk') "grotere ondertitels: een lang woord past nog in beeld (letters $fsG in plaats van 114)"
    $script:clipWensen = @{ webcam = -2 }
    Check (@(1..20 | ? { (Kies-Opmaak ('k' + $_) 'gesprek' $true $true 'heel') -ne 'heel' }).Count -eq 0) 'hele beeld laten zien, voor deze clip: altijd'
    $script:clipWensen = @{}
    $hVoor = Andere-Hook @() @() 'GTA 6' 'dood met reactie' 'Kliplab x' '' 1
    & $zetGeleerd (([pscustomobject]@{ wensen = [pscustomobject]@{}; mijd_hooks = @($hVoor) }) | ConvertTo-Json)
    Check ((Andere-Hook @() @() 'GTA 6' 'dood met reactie' 'Kliplab x' '' 1) -ne $hVoor) "een hooktekst die je niet goed vond komt niet terug ($hVoor)"
    & $zetGeleerd ''
    "== Leren van je keuzes op de telefoon (telefoon-geleerd.json)"
    $gtaNamen = 1..200 | % { 'Kliplab 2026-12-0' + ($_ % 9) + ' 21-00-00 moment ' + $_ }
    $script:telGeleerd = $null
    $voor = @($gtaNamen | ? { (Kies-ClipStijl $_ 'GTA 6' $true) -eq 'filmisch' }).Count
    [IO.File]::WriteAllText((Join-Path $kCfg 'telefoon-geleerd.json'), '{"rustiger":true,"beste_stijl":"filmisch","beste_hook":"uitspraak","aantal":12}')
    $script:telGeleerd = $null
    $na = @($gtaNamen | ? { (Kies-ClipStijl $_ 'GTA 6' $true) -eq 'filmisch' }).Count
    $hk = @($gtaNamen | ? { (Kies-HookSoort $_) -eq 'uitspraak' }).Count
    Check ($voor -lt 50 -and $na -ge 140) "je keurt Filmisch het vaakst goed: GTA-clips krijgen nu meestal Filmisch ($voor -> $na van 200)"
    Check ($hk -ge 140) "je keurt hooks van de soort 'uitspraak' het vaakst goed: die soort bij ongeveer 3 van de 4 clips ($hk van 200)"
    Remove-Item -LiteralPath (Join-Path $kCfg 'telefoon-geleerd.json') -Force; $script:telGeleerd = $null
    "== Leren: geleerd.json gebruiken bij het maken"
    $namen = 1..400 | % { 'Kliplab 2026-12-0' + ($_ % 9) + ' 20-00-00 moment ' + $_ }
    $zoomZonder = @($namen | ? { -not (Zoom-Bij $_) }).Count
    Check ($zoomZonder -ge 55 -and $zoomZonder -le 105) "zonder geleerd: 1 van de 5 clips zonder zoom ($zoomZonder van 400)"
    [IO.File]::WriteAllText((Join-Path $kCfg 'geleerd.json'), '{"datum":"2026-12-08","clips":30,"hooksoort":{"beste":"schok","nodig":5},"zoom":{"beste":"zonder zoom","nodig":5}}')
    $script:geleerd = $null
    $tel = @{}; foreach ($nm in $namen) { $k = Kies-HookSoort $nm; $tel[$k] = 1 + [int]$tel[$k] }
    Check ($tel['schok'] -ge 270 -and $tel['schok'] -le 350 -and $tel.Count -eq 5) "geleerd: de beste soort bij ongeveer 3 van de 4 clips, de rest blijft wisselen ($(($tel.Keys | Sort-Object | % { $_ + ' ' + $tel[$_] }) -join ', '))"
    $zoomMet = @($namen | ? { Zoom-Bij $_ }).Count
    Check ($zoomMet -eq $zoomZonder) "geleerd 'zonder zoom': nog maar 1 van de 5 clips met zoom ($zoomMet van 400)"
    [IO.File]::WriteAllText((Join-Path $kCfg 'geleerd.json'), '{"trends":{"Arma Reforger":{"lengte":20,"voorbeelden":[{"titel":"Arma titel","views":5}]},"GTA 6":{"lengte":24,"voorbeelden":[{"titel":"Niemand zag \"dit\" aankomen","views":1200000},{"titel":"Wie doet dit nou","views":45000}]}}}')
    $script:geleerd = $null
    $td = Trend-Deel 'GTA 6'
    Check ($td -match 'Shorts over GTA 6' -and $td -match "- `"Niemand zag 'dit' aankomen`" \(1200000 weergaven\)" -and $td -match 'Neem niets letterlijk over') 'hooktekst: populaire titels van deze game als voorbeeld voor Claude'
    Check ((Trend-Deel 'GTA 6 Online') -match 'Shorts over GTA 6' -and (Trend-Deel '') -match 'Shorts over Arma Reforger') 'game ongeveer gelijk of onbekend: toch voorbeelden'
    Remove-Item -LiteralPath (Join-Path $kCfg 'geleerd.json'); $script:geleerd = $null
    Check ((Kies-HookSoort 'a') -eq (Kies-HookSoort 'a') -and -not (Lees-Geleerd)) 'zonder geleerd.json weer gewoon wisselen'
    Check ((Trend-Deel 'GTA 6') -eq '') 'zonder populaire Shorts: geen voorbeelden'
    "== Opmaak: past bij het moment en leert wat werkt"
    $on = 1..300 | % { 'Kliplab 2026-12-0' + ($_ % 9) + ' 20-00-00 moment ' + $_ }
    function Tel-Opmaak([string]$soort, [bool]$iemand = $true) { $t = @{}; foreach ($x in $on) { $k = Kies-Opmaak $x $soort $true $iemand; $t[$k] = 1 + [int]$t[$k] }; return $t }
    $oa = Tel-Opmaak 'actie'; $og = Tel-Opmaak 'gesprek'; $os = Tel-Opmaak 'samen'
    Check ($oa['heel'] -ge 160 -and $oa['gesplitst'] -ge 60 -and -not $oa['webcam']) "actie in het spel: meestal heel streambeeld, nooit webcam groot (heel $($oa['heel']), gesplitst $($oa['gesplitst']))"
    Check ($og['webcam'] -ge 160 -and $og.Count -eq 3) "gesprek: meestal webcam groot ($($og['webcam']) van 300)"
    Check ($os['gesplitst'] -ge 160) "samen op de webcam: meestal gesplitst, met de zoom op het moment zelf ($($os['gesplitst']) van 300)"
    Check ((Tel-Opmaak 'stil')['webcam'] -eq 300) 'spel staat stil: altijd de webcam groot'
    Check (-not (Tel-Opmaak 'stil' $false)['webcam'] -and (Kies-Opmaak 'x' 'stil' $true $true 'webcam') -eq 'gesplitst') 'spel staat stil: zonder iemand geen webcam groot, en Opnieuw maken geeft een andere opmaak'
    Check (-not (Tel-Opmaak 'gesprek' $false)['webcam']) 'niemand achter de webcam: nooit webcam groot'
    Check ((Kies-Opmaak 'x' '' $true $true) -eq 'gesplitst') 'niet naar het beeld kunnen kijken: de gewone opmaak'
    Check ((Kies-Opmaak 'x' 'gesprek' $true $true 'webcam') -ne 'webcam' -and (Kies-Opmaak 'x' 'actie' $true $true 'heel') -eq 'gesplitst') 'Opnieuw maken: een andere opmaak dan eerst'
    [IO.File]::WriteAllText((Join-Path $kCfg 'geleerd.json'), '{"opmaak":{"beste":"heel","nodig":5,"momenten":{"gesprek":"gesplitst"}}}'); $script:geleerd = $null
    $og2 = Tel-Opmaak 'gesprek'; $or2 = Tel-Opmaak 'reactie'
    Check ($og2['gesplitst'] -ge 160 -and $or2['heel'] -ge 160) "geleerd: gesprekken nu meestal gesplitst ($($og2['gesplitst'])), reacties heel streambeeld ($($or2['heel'])), de rest blijft wisselen"
    [IO.File]::WriteAllText((Join-Path $kCfg 'geleerd.json'), '{"opmaak":{"beste":"webcam","momenten":{}}}'); $script:geleerd = $null
    Check (-not (Tel-Opmaak 'actie')['webcam']) 'geleerd over alle clips telt alleen als de opmaak bij het moment past'
    Remove-Item -LiteralPath (Join-Path $kCfg 'geleerd.json'); $script:geleerd = $null
    [IO.File]::WriteAllText((Join-Path $kCfg 'telefoon-geleerd.json'), '{"rustiger":false,"beste_opmaak":"gesplitst","aantal":12}'); $script:telGeleerd = $null
    Check ((Tel-Opmaak 'actie')['gesplitst'] -ge 160) 'wat je op je telefoon goedkeurt gaat voor'
    Check ((Tel-Opmaak 'stil')['webcam'] -eq 300) 'spel staat stil: de webcam blijft groot, ook als je meestal iets anders goedkeurt'
    Remove-Item -LiteralPath (Join-Path $kCfg 'telefoon-geleerd.json') -Force; $script:telGeleerd = $null
    $bm = { param($soort, $gez, $spel) [pscustomobject]@{ momenten = @($(if ($soort) { [pscustomobject]@{ soort = $soort; van = 1.0; tot = 3.0; x = 0.4; breedte = 0.5 } })); clip = [pscustomobject]@{ gezicht = $gez; spel = $spel; x = 0.5; breedte = 0.6 } } }
    Check ((Moment-Soort (& $bm 'samen' 1 2) $true) -eq 'samen' -and (Moment-Soort (& $bm '' 1 2) $true) -eq 'gesprek' -and (Moment-Soort (& $bm 'reactie' 1 2) $false) -eq 'reactie' -and (Moment-Soort (& $bm '' 1 12) $false) -eq 'actie' -and (Moment-Soort (& $bm '' 1 2) $false) -eq 'gewoon' -and (Moment-Soort $null $true) -eq '') 'soort moment: samen, gesprek, reactie, actie, gewoon of onbekend'
    $bs = & $bm '' 1 1; $bs.clip | Add-Member -NotePropertyName stil -NotePropertyValue 0.9
    $bl = & $bm '' 0.1 1; $bl.clip | Add-Member -NotePropertyName stil -NotePropertyValue 0.9
    $bb = & $bm '' 1 1; $bb.clip | Add-Member -NotePropertyName stil -NotePropertyValue 0.6
    Check ((Moment-Soort $bs $true) -eq 'stil' -and (Moment-Soort $bs $false) -eq 'stil' -and (Moment-Soort $bl $true) -ne 'stil' -and (Moment-Soort $bb $true) -eq 'gesprek') 'soort moment: spel staat stil, alleen als er iemand te zien is'
    # Nacht in Arma (30 december, moment 05): 37 s bijna zwart, de webcam bleef klein in de hoek.
    $bd = { param($gez, $donker, $leeg) $b = & $bm '' $gez 3; $b.clip | Add-Member stil 0.39; $b.clip | Add-Member donker $donker; $b.clip | Add-Member leeg $leeg; $b }
    Check ((Moment-Soort (& $bd 1 0.94 0.95) $true) -eq 'stil' -and (Moment-Soort (& $bd 1 0.6 0.9) $true) -eq 'stil' -and (Moment-Soort (& $bd 1 0.2 0.4) $true) -eq 'gesprek') 'soort moment: spel bijna zwart telt als niets te zien, een beetje donker niet'
    Check ((Moment-Soort (& $bd 0.09 0.94 0.95) $true) -eq 'stil' -and (Kies-Opmaak 'x' 'stil' $true $false) -eq 'gesplitst') 'spel bijna zwart en geen gezicht gevonden: de webcam houdt zijn eigen vak'
    $oc = [pscustomobject]@{ X = 1258; Y = 608; W = 658; H = 354 }
    $us = Webcam-Uitsnede $oc 0.1 0.2; $ub = Webcam-Uitsnede $oc 0.5 1.0
    Check ($us.Hoog -eq 1080 -and $us.Links -eq 0 -and $ub.Hoog -lt 600 -and [Math]::Abs($ub.Breed - $ub.Bw) -lt 3) "uitsnede van de webcam: een persoon vierkant, allebei in beeld breder ($($us.Hoog) en $($ub.Hoog) hoog)"
    $lh = Bepaal-Layout $oc 'heel'; $lw = Bepaal-Layout $oc 'webcam' $us
    Check ($lh.Gw -eq 1920 -and $lh.GameH -eq 608 -and $lh.HookY -lt $lh.GameY -and $lh.OnderY -gt $lh.GameY + $lh.GameH -and $lw.GameY -eq 1080 -and $lw.OnderY -lt 1450) 'indeling heel streambeeld (tekst boven en onder) en webcam groot'
    "== Lege stoel: zit er niemand achter de webcam, dan alleen het spel in beeld"
    $cfgWas = $cfg; $cfg = $null
    $leeg = [pscustomobject]@{ clip = [pscustomobject]@{ gezicht = 0.0 }; momenten = @() }
    $vol = [pscustomobject]@{ clip = [pscustomobject]@{ gezicht = 0.92 }; momenten = @() }
    $even = [pscustomobject]@{ clip = [pscustomobject]@{ gezicht = 0.1 }; momenten = @([pscustomobject]@{ soort = 'reactie'; van = 3.0; tot = 5.0 }) }
    Check ((Is-LegeWebcam $leeg $oc) -and -not (Is-LegeWebcam $vol $oc)) 'niemand in beeld: lege webcam; iemand in beeld: niet'
    Check (-not (Is-LegeWebcam ([pscustomobject]@{ clip = [pscustomobject]@{ gezicht = 0.2 }; momenten = @() }) $oc) -and (Is-LegeWebcam ([pscustomobject]@{ clip = [pscustomobject]@{ gezicht = 0.14 }; momenten = @() }) $oc)) 'de grens ligt op 15% van de clip'
    Check (-not (Is-LegeWebcam ([pscustomobject]@{ clip = [pscustomobject]@{ gezicht = 0.09; donker = 0.94 }; momenten = @() }) $oc) -and (Is-LegeWebcam ([pscustomobject]@{ clip = [pscustomobject]@{ gezicht = 0.09; donker = 0.1 }; momenten = @() }) $oc)) 'spel bijna zwart: de webcam gaat er niet uit, ook niet als er geen gezicht gevonden is'
    Check (-not (Is-LegeWebcam $even $oc)) 'kort in beeld met een reactie: de webcam blijft'
    Check (-not (Is-LegeWebcam $null $oc) -and -not (Is-LegeWebcam ([pscustomobject]@{ clip = [pscustomobject]@{ } }) $oc) -and -not (Is-LegeWebcam $leeg $null)) 'niet naar het beeld kunnen kijken, of geen webcam: er verandert niets'
    $cfg = [pscustomobject]@{ Opmaak = 'gesplitst' }
    Check (-not (Is-LegeWebcam $leeg $oc)) 'zelf een vaste opmaak gekozen in de instellingen: Kliplab blijft daar af'
    $cfg = [pscustomobject]@{ Opmaak = 'automatisch' }
    Check (Is-LegeWebcam $leeg $oc) 'opmaak op automatisch: lege webcam wordt herkend'
    $cfg = $cfgWas
    $ls = Bepaal-Layout $null 'spel' $oc; $lg = Bepaal-Layout $oc
    Check ($ls.Opmaak -eq 'spel' -and -not $ls.Cam -and $ls.Gx -eq $lg.Gx -and $ls.Gw -eq $lg.Gw -and $ls.GameH -eq $lg.GameH) 'alleen het spel: geen webcamvak, dezelfde uitsnede van het spel'
    Check ($ls.GameY -eq [int]((1920 - $ls.GameH) / 2) -and $ls.HookY -ge 60 -and $ls.HookY -lt $ls.GameY -and $ls.OnderY -gt $ls.GameY -and $ls.OnderY -le 1400) "alleen het spel: spel in het midden, hooktekst erboven ($($ls.GameY), $($ls.HookY), $($ls.OnderY))"
    $pl = Plan-Layout ([pscustomobject]@{ Opmaak = 'spel'; LegeCam = $oc; Uitsnede = $null }) $null
    Check ($pl.Opmaak -eq 'spel' -and $pl.Gx -eq $lg.Gx) 'alleen het spel: het spelbeeld komt naast de (lege) webcam vandaan, niet uit het midden'
    "== Filmisch: het gezicht wordt niet donker, een donker spel wordt lichter"
    $fs = $ClipStijlen['filmisch']
    Check (-not [string]$fs.Kleur -and [string]$fs.SpelKleur -match '^eq=' -and [string]$fs.SpelRand -match 'vignette' -and $fs.Ophelderen) 'filmisch: geen kleur over het hele beeld (dus niet over de webcam), wel over het spel'
    Check (@('reactie', 'chaos', 'klassiek' | ? { (Spel-Kleur $ClipStijlen[$_] $false 1.0) -ne '' }).Count -eq 0) 'de andere stijlen: spelbeeld blijft zoals het was'
    Check ((Licht-Gamma 90) -eq 1.0 -and (Licht-Gamma 80) -eq 1.0 -and (Licht-Gamma 5) -eq 1.0 -and (Licht-Gamma 70) -gt 1.1 -and (Licht-Gamma 70) -lt 1.3 -and (Licht-Gamma 40) -eq 1.3 -and (Licht-Gamma 78) -gt 1.0 -and (Licht-Gamma -1) -eq 1.0) "lichter maken: alleen als het spel donker is, hoogstens 1,3 (70 geeft $(Licht-Gamma 70))"
    Check ((Spel-Kleur $fs $false 1.0) -eq 'eq=contrast=1.08:saturation=0.85,vignette=angle=PI/7' -and (Spel-Kleur $fs $false 1.21) -eq 'eq=contrast=1.08:saturation=0.85:gamma=1.21,vignette=angle=PI/7') 'filmisch spelbeeld: kleur, lichter als het donker is, zachte hoeken'
    Check ((Spel-Kleur $fs $true 1.3) -eq 'eq=contrast=1.08:saturation=0.85') 'heel streambeeld (webcam zit erin): geen donkere hoeken en niet lichter'
    $wp = [pscustomobject]@{ Start = 9.0; Eind = 21.0; Teaser = @(17.0, 19.0); Knip = @() }
    $wb = [pscustomobject]@{ momenten = @([pscustomobject]@{ soort = 'reactie'; van = 17.0; tot = 19.0; x = 0.3; breedte = 0.3 }) }
    $wmo = Webcam-Momenten $wb $wp 2.0 14.0 $oc
    Check ($wmo.Count -eq 2 -and $wmo[0].Van -eq 0 -and $wmo[0].Hard -and $wmo[1].Van -eq 10 -and $wmo[1].Tot -eq 12 -and -not $wmo[1].Hard) 'webcam-moment: in de teaser en op de goede tijd in het verhaal'
    $wmz = Webcam-Momenten $wb $wp 2.0 14.0 $oc $true
    Check (@($wmz).Count -eq 0) 'clips zonder zoom (ter vergelijking): alleen momenten met jullie samen'
    $hmo = Hoogtepunt-Momenten @(@(0.8, 2.0), @(5.0, 6.5), @(10.5, 11.5)) $wmo $us 2.0 14.0
    Check ($hmo.Count -eq 1 -and $hmo[0].Van -eq 5 -and $hmo[0].Tot -eq 6.8 -and $hmo[0].Soort -eq 'hoogtepunt' -and -not $hmo[0].Hard) 'heel streambeeld: op het hoogtepunt komt de webcam naar voren (minstens 1,8 s), niet vlak bij een moment dat er al is'
    $hmt = Hoogtepunt-Momenten @(, @(0.8, 2.0)) @() $us 2.0 14.0
    Check ($hmt.Count -eq 1 -and $hmt[0].Tot -eq 2 -and $hmt[0].HardUit) 'in de teaser stopt het op de knip'
    $zo = Zonder-Overlap @(@(0.5, 1.5), @(5.0, 6.0)) $wmo
    Check ($zo.Count -eq 1 -and $zo[0][0] -eq 5) 'geen spelzoom tijdens een webcam-moment'
    "== Clipstijlen (presets)"
    $pag2 = Maak-Paginas $w 2 14
    Check ((@($pag2 | % { (@($_) | % { $_.T }) -join ' ' }) -join '|') -eq 'Kijk uit,|daar komt|een|vrachtwagen!|Nee nee') 'reactie: ondertitels in stukjes van hoogstens 2 woorden'
    Check ((Maak-Ass $w 'Hook' 3.2 $lay 'Arial Black' $ClipStijlen['klassiek']) -eq (Maak-Ass $w 'Hook' 3.2 $lay 'Arial Black')) 'klassiek = precies zoals Kliplab het al deed'
    $aR = Maak-Ass $w 'Mama rijdt papa van de weg' 3.2 $lay 'Arial Black' $ClipStijlen['reactie']
    Check ($aR -match 'Style: Onder,Arial Black,88,' -and $aR -match '\{\\c&H00FFFF&\\fscx118\\fscy118\\t\(0,90,\\fscx100\\fscy100\)\}vrachtwagen!' -and $aR -match 'Style: Hook,Arial Black,84,&H0000FFFF') 'reactie: grote ondertitels, kernwoord geel en plopt, gele hooktekst'
    $aC = Maak-Ass $w 'Hook' 3.2 $lay 'Arial Black' $ClipStijlen['chaos'] ([pscustomobject]@{ Van = 2.0; Tekst = '8 seconden eerder...' })
    Check ($aC -match 'Style: Gloed,Arial Black,80,&HFF000000,&HFF000000,&H00F0E138' -and ([regex]::Matches($aC, 'Dialogue: 0,[^\r\n]*,Gloed,')).Count -eq 8 -and ([regex]::Matches($aC, 'Dialogue: 1,[^\r\n]*,Onder,')).Count -eq 8) 'chaos: neongloed onder elk woord, ondertitels erboven'
    # De gloed moet precies onder de tekst liggen: zelfde tijden, zelfde woorden, zelfde grootte (alleen geen kleur).
    # Is een woord in de tekst groter dan in de gloed, dan schuift de hele regel naast zijn gloed.
    function Gloed-Gelijk([string]$ass) {
        $o = @([regex]::Matches($ass, 'Dialogue: 1,([^,]+,[^,]+),Onder,,0,0,0,,\{\\pos\(540,\d+\)\}([^\r\n]*)') | ForEach-Object { $_.Groups[1].Value + '|' + (($_.Groups[2].Value -replace '\\c&H[0-9A-F]{6}&', '') -replace '\{\}', '') })
        $g = @([regex]::Matches($ass, 'Dialogue: 0,([^,]+,[^,]+),Gloed,,0,0,0,,\{\\pos\(540,\d+\)\\blur9\}([^\r\n]*)') | ForEach-Object { $_.Groups[1].Value + '|' + $_.Groups[2].Value })
        return ($o.Count -gt 0 -and $o.Count -eq $g.Count -and ($o -join "`n") -ceq ($g -join "`n"))
    }
    Check (Gloed-Gelijk $aC) 'chaos: de gloed loopt gelijk met de tekst (ook als een woord even groter plopt)'
    Check (-not (Gloed-Gelijk ($aC -replace '(,Gloed,[^\r\n]*?)\\fscx118\\fscy118', '$1\fscx100\fscy100'))) 'chaos: de test ziet het als de gloed een andere grootte heeft dan de tekst'
    Check ($aC -match ('Dialogue: 2,0:00:02\.00,0:00:03\.60,Eerder,,0,0,0,,\{\\pos\(540,' + (Eerder-Y $lay 55) + '\)')) 'chaos: "8 seconden eerder..." na de teaser'
    # Echte clip van 1 januari (20-11-38 moment 08): de hooktekst kwam op twee regels en "17 seconden eerder..." stond eroverheen.
    Check ((Tel-Regels 'Praten met onbekenden in Arma Reforger' 70 880) -eq 2 -and (Tel-Regels 'Dit klinkt als pure chaos' 70 880) -eq 1 -and (Tel-Regels '' 70 880) -eq 1) 'hooktekst: aantal regels klopt met de echte clips'
    function Ass-Y([string]$ass, [string]$soort) { $m = [regex]::Match($ass, 'Dialogue: \d,[^\r\n]*?,' + $soort + ',,0,0,0,,\{(?:\\q2)?\\pos\(540,(\d+)\)'); if ($m.Success) { return [int]$m.Groups[1].Value } else { return -1 } }
    $eTest = [pscustomobject]@{ Van = 2.0; Tekst = '17 seconden eerder...' }
    $camT = [pscustomobject]@{ X = 1258; Y = 608; W = 658; H = 354 }
    $uTest = [pscustomobject]@{ X = 0; Y = 0; W = 500; H = 360; Hoog = 778 }
    foreach ($lt in @(@('gesplitst', $lay), @('webcam', (Bepaal-Layout $camT 'webcam' $uTest)), @('heel', (Bepaal-Layout $camT 'heel')))) {
        foreach ($ht in @(@('Welke fout?', 1), @('Praten met onbekenden in Arma Reforger', 2))) {
            $aE = Maak-Ass $w $ht[0] 3.2 $lt[1] 'Arial Black' $ClipStijlen['chaos'] $eTest
            $yE = Ass-Y $aE 'Eerder'; $yH = Ass-Y $aE 'Hook'; $onder = $yH + $ht[1] * 35 + 20
            Check ($yH -gt 0 -and $yE - 39 -gt $onder -and $yE + 39 -lt $lt[1].OnderY - 50) "seconden eerder: vrij van hooktekst en ondertitels ($($lt[0]), $($ht[1]) regel(s): $onder < $yE < $($lt[1].OnderY))"
        }
    }
    $layVer = [pscustomobject]@{ GameY = 656; HookY = 190 }
    Check ((Eerder-Y $layVer 90) -eq 726 -and (Eerder-Y $layVer 0) -eq 726) 'seconden eerder: zonder tekst in de buurt op de oude plek'
    "== @kanaal onderin"
    $kFout = @(600..1920 | Where-Object { $ky = Kanaal-Y ([pscustomobject]@{ GameY = 0; GameH = $_ }); -not (($ky -ge $_ + 20) -or ($ky + 64 -le $_ - 45)) -or $ky -lt 1620 -or $ky -gt 1760 })
    Check ($kFout.Count -eq 0) "@kanaal: nooit op de rand van het spelbeeld, en altijd onderin$(if ($kFout.Count) { ': fout bij ' + $kFout[0] })"
    Check ((Kanaal-Y ([pscustomobject]@{ GameY = 656; GameH = 608 })) -eq 1690) '@kanaal: raakt het de rand niet, dan blijft het op de oude plek'
    $aF = Maak-Ass $w 'Hook' 3.2 $lay 'Arial Black' $ClipStijlen['filmisch']
    Check ($aF -match 'Style: Onder,Arial Black,58,' -and ([regex]::Matches($aF, ',Onder,')).Count -eq 3 -and $aF -notmatch '\\c&H' -and $aF -match '\\fad\(80,80\)\}Kijk uit, daar komt een') 'filmisch: kleine ondertitels, hele zin in een keer, geen kleur'
    $sfC = Spel-Filter 70 1180 $z 1.3 3
    Check ($sfC -match '0\.3\*clip' -and $sfC -notmatch 'sin\(|cos\(' -and $sfC.EndsWith('[game]')) 'chaos: zoom 1,3x glijdend, zonder schok'
    Check ($ClipStijlen['chaos'].CamZoom -and $ClipStijlen['chaos'].Schok -eq 0) 'chaos: met webcam zoomt de webcam in op de reactie'
    Check ((Kies-SpraakModel '') -eq 'large-v3' -and (Kies-SpraakModel 'small') -eq 'large-v3' -and (Kies-SpraakModel 'turbo') -eq 'large-v3-turbo' -and (Kies-SpraakModel 'snel') -eq 'small' -and (Kies-SpraakModel 'Medium') -eq 'medium') 'ondertitels: standaard het grote spraakmodel (ook als er nog small in de instellingen staat); snel = het kleine'
    $nl1 = Ondertitel-Namen ' Tadek, wiepwap,Tarek = Tadek; nick zo = Nixo, = ,x=' 'Sam & Lisa en Henk'
    Check (($nl1.Namen -join '|') -ceq 'Tadek|wiepwap|Nixo|Sam|Lisa|Henk' -and ($nl1.Verbeter -join '|') -ceq 'Tarek=Tadek|nick zo=Nixo') "namenlijst: namen en vervangingen ($($nl1.Namen -join '|') / $($nl1.Verbeter -join '|'))"
    $nl0 = Ondertitel-Namen '' ''
    Check ($nl0.Namen.Count -eq 0 -and $nl0.Verbeter.Count -eq 0 -and (Whisper-Woorden $nl0 '' @()) -eq '') 'lege namenlijst: niets meegeven'
    $wwT = Whisper-Woorden $nl1 'kanaalx' @('Arma Reforger')
    Check ($wwT -match '^Tadek, wiepwap' -and $wwT -match 'kanaalx, Arma Reforger, base, supplies' -and $wwT -notmatch 'Vice City') "woorden vooraf voor het spraakmodel: namen eerst, dan de game ($wwT)"
    $tb = Titel-Bekend $nl1 'kanaalx' @('Arma Reforger')
    Check ($tb['tadek'] -and $tb['reforger'] -and $tb['base'] -and -not $tb['tarek']) 'bekende namen voor titels'
    Check ((Is-Clou ([pscustomobject]@{ piek = 5.0; piekkracht = 1.2 })) -and -not (Is-Clou ([pscustomobject]@{ piek = 5.0; piekkracht = 0.2 })) -and -not (Is-Clou ([pscustomobject]@{ piek = $null })) -and (Is-Clou ([pscustomobject]@{ piek = 5.0 }))) 'echte clou: alleen als het hoogtepunt duidelijk uitsteekt (oudere viraal.py zonder piekkracht: zoals vroeger)'
    Check ((Spel-Filter 70 1180 $z 0.0 0) -eq '[c]crop=1180:1080:70:0,scale=1080:988[game]') 'filmisch: geen zoom'
    Check ((Game-Stijl 'GTA 6' $true) -eq 'chaos' -and (Game-Stijl 'Arma Reforger' $true) -eq 'filmisch' -and (Game-Stijl '' $true) -eq 'reactie' -and (Game-Stijl '' $false) -eq 'chaos') 'stijl per game (GTA chaos, Arma filmisch, onbekend met webcam reactie)'
    $tel = @{}; foreach ($nm in $namen) { $k = Kies-ClipStijl $nm 'GTA 6' $true; $tel[$k] = 1 + [int]$tel[$k] }
    Check ($tel['chaos'] -ge 270 -and $tel['chaos'] -le 330 -and $tel['reactie'] -ge 30 -and $tel['filmisch'] -ge 30 -and -not $tel['klassiek']) "automatisch: GTA meestal chaos, 1 van de 4 een andere stijl om te meten ($(($tel.Keys | Sort-Object | % { $_ + ' ' + $tel[$_] }) -join ', '))"
    Check ((Kies-ClipStijl 'a' 'GTA 6' $true) -eq (Kies-ClipStijl 'a' 'GTA 6' $true)) 'zelfde clip = zelfde stijl (ook bij opnieuw maken)'
    [IO.File]::WriteAllText((Join-Path $kCfg 'geleerd.json'), '{"stijl":{"beste":"reactie","nodig":5,"games":{"Arma Reforger":"chaos"}}}')
    $script:geleerd = $null
    $telG = @{}; $telA = @{}
    foreach ($nm in $namen) { $k = Kies-ClipStijl $nm 'GTA 6' $true; $telG[$k] = 1 + [int]$telG[$k]; $k = Kies-ClipStijl $nm 'Arma Reforger' $true; $telA[$k] = 1 + [int]$telA[$k] }
    Check ($telG['reactie'] -ge 270 -and $telA['chaos'] -ge 270) "geleerd: beste stijl (en per game) bij ongeveer 3 van de 4 clips (GTA reactie $($telG['reactie']), Arma chaos $($telA['chaos']))"
    Remove-Item -LiteralPath (Join-Path $kCfg 'geleerd.json'); $script:geleerd = $null
    $clipStijlCfg = 'filmisch'
    Check (@($namen | Select-Object -First 50 | % { Kies-ClipStijl $_ 'GTA 6' $true } | Sort-Object -Unique) -join ',' -eq 'filmisch') 'vaste stijl in de instellingen: altijd die stijl'
    $clipStijlCfg = 'automatisch'
    $lw = @([pscustomobject]@{ w = 'a'; s = 2.0; e = 2.4 }, [pscustomobject]@{ w = 'b'; s = 9.0; e = 9.6 })
    $lp = [pscustomobject]@{ Start = 10.0; Eind = 30.0; Teaser = $null }
    Check ((Loop-Eind $lp $lw 0.0 15.0) -eq 20.6) 'loop-einde: 1 s na de laatste zin als er daarna niets meer gezegd wordt'
    Check ((Loop-Eind $lp $lw 0.0 25.0) -eq 30.0) 'loop-einde: niet als het hoogtepunt nog moet komen'
    Check ((Loop-Eind ([pscustomobject]@{ Start = 10.0; Eind = 21.5; Teaser = $null }) $lw 0.0 15.0) -eq 21.5) 'loop-einde: niet bij een korte staart'
    Check ((Loop-Eind ([pscustomobject]@{ Start = 10.0; Eind = 30.0; Teaser = $null }) @([pscustomobject]@{ w = 'a'; s = 1.0; e = 1.5 }, [pscustomobject]@{ w = 'b'; s = 4.0; e = 4.5 }) 0.0 11.0) -eq 30.0) 'loop-einde: clip nooit korter dan 10 s'
    $pt = Piek-Tijden ([pscustomobject]@{ piek = 19.0 }) $zplan 2.0
    Check (@($pt).Count -eq 2 -and $pt[0] -eq 1.1 -and $pt[1] -eq 11.2) "hoogtepunt in teaser en verhaal ($($pt -join ', ') s)"
    $sv = Bereken-Score $laag ([pscustomobject]@{ viraal = 8 }); $sg = Bereken-Score $laag ([pscustomobject]@{ viraal = 8; grappig = 2 }); $sh = Bereken-Score $laag ([pscustomobject]@{ viraal = 8; grappig = 10 })
    Check ($sg -lt $sv -and $sh -gt $sv) "hoe grappig het moment is telt mee in de score (niet grappig $sg, zonder cijfer $sv, heel grappig $sh)"
    $pt0 = Piek-Tijden $null $zplan 2.0; $pt1 = Piek-Tijden ([pscustomobject]@{ piek = 5.0 }) $zplan 2.0
    Check (@($pt0).Count -eq 0 -and @($pt1).Count -eq 0) 'geen hoogtepunt (of buiten de clip): geen bas en geen slow motion'
    "== Professionele clipper: dode stukken eruit en kernwoorden"
    $kplan = [pscustomobject]@{ Start = 10.0; Eind = 40.0; Teaser = $null }
    $kvi = [pscustomobject]@{ stiltes = @(@(13.0, 15.5), @(20.0, 24.0), @(10.2, 11.5), @(38.5, 39.8), @(30.0, 30.3)) }
    $kk = Kies-Knips $kvi $kplan 0.0; $kk = @($kk)
    Check ($kk.Count -eq 2 -and $kk[0].A -eq 3 -and $kk[0].B -eq 5.5 -and $kk[1].A -eq 10 -and $kk[1].B -eq 14) 'dode stukken: alleen stiltes midden in het verhaal (niet in de eerste of laatste seconde, niet korter dan 0,5 s)'
    $kkKort = Kies-Knips $kvi ([pscustomobject]@{ Start = 10.0; Eind = 23.0; Teaser = $null }) 0.0; $kkKort = @($kkKort)
    Check ($kkKort.Count -eq 1 -and $kkKort[0].A -eq 3) "dode stukken: de clip blijft minstens 10 seconden ($($kkKort.Count) knip bij een clip van 13 s)"
    $kkGeen = Kies-Knips $null $kplan 0.0; $kkOud = Kies-Knips ([pscustomobject]@{ piek = 5.0 }) $kplan 0.0
    Check (@($kkGeen).Count -eq 0 -and @($kkOud).Count -eq 0) 'dode stukken: zonder analyse (of oude viraal.py) wordt er niets geknipt'
    Check ((Na-Knip $kk 2.0 1.5) -eq 1.5 -and (Na-Knip $kk 2.0 4.0) -eq 4.0 -and (Na-Knip $kk 2.0 6.0) -eq 5.0 -and (Na-Knip $kk 2.0 9.0) -eq 6.5 -and (Na-Knip $kk 2.0 14.0) -eq 9.5 -and (Na-Knip $kk 2.0 20.0) -eq 13.5 -and (Na-Knip @() 2.0 20.0) -eq 20.0) 'tijden schuiven mee met de knips (teaser blijft staan, tijd in een knip valt op het begin ervan)'
    $kern1 = Kies-Kern ([pscustomobject]@{ kernwoorden = 'Vrachtwagen, nee  olifant' }) $w; $kern1 = @($kern1)
    Check (($kern1 -join ' ') -eq 'vrachtwagen nee') "kernwoorden van Claude: alleen woorden die echt gezegd worden ($($kern1 -join ' '))"
    $kern2 = Kies-Kern $null $w; $kern2 = @($kern2)
    Check (($kern2 -join ' ') -eq 'vrachtwagen') "kernwoorden zonder Claude: uitroepen ($($kern2 -join ' '))"
    $kern3 = Kies-Kern $null @(); Check (@($kern3).Count -eq 0) 'kernwoorden: niets gezegd, geen kernwoorden'
    $aRK = Maak-Ass $w 'Hook' 3.2 $lay 'Arial Black' $ClipStijlen['reactie'] $null @('vrachtwagen')
    Check ($aRK -match '\{\\c&H4040FF&\\fscx140\\fscy140\\t\(0,130,\\fscx115\\fscy115\)\}vrachtwagen!\{\\c&HFFFFFF&\\fscx100\\fscy100\}' -and $aRK -match '\{\\c&H00FFFF&[^}]*\}Kijk') 'reactie: kernwoord rood en extra groot, gewone woorden geel'
    $aCK = Maak-Ass $w 'Hook' 3.2 $lay 'Arial Black' $ClipStijlen['chaos'] $null @('uit')
    Check ($aCK -match '\}Kijk\{[^}]*\} \{\\c&H8C3CFF&\}uit,\{\\c&HFFFFFF&\}') 'chaos: kernwoord blijft gekleurd als een ander woord gezegd wordt'
    Check ((Gloed-Gelijk $aCK) -and $aCK -match ',Gloed,,0,0,0,,\{\\pos\(540,\d+\)\\blur9\}Kijk \{\\fscx140\\fscy140\\t\(0,130,\\fscx115\\fscy115\)\}uit,\{\\fscx100\\fscy100\}') 'chaos: de neongloed groeit mee met het grote kernwoord (staat er niet naast)'
    $aFK = Maak-Ass $w 'Hook' 3.2 $lay 'Arial Black' $ClipStijlen['filmisch'] $null @('vrachtwagen')
    Check ($aFK -match '\\fad\(80,80\)\}\{\\c&HA0DCFF&\}vrachtwagen!\{\\c&HFFFFFF&\}') 'filmisch: kernwoord in een zachte kleur'
    Check ((Maak-Ass $w 'Hook' 3.2 $lay 'Arial Black' $ClipStijlen['klassiek'] $null @('vrachtwagen')) -eq (Maak-Ass $w 'Hook' 3.2 $lay 'Arial Black')) 'klassiek: geen kernwoorden (blijft zoals het was)'
    $mst = [IO.File]::ReadAllText($staand)
    Check ($mst -match 'een onbekende kijker het zonder uitleg niet snapt' -and $mst -match 'geen duidelijke clou' -and $mst -match '"kernwoorden":') 'Claude let op: los te begrijpen, een duidelijke clou, en geeft kernwoorden'
    $script:zoomVoorClip01 = Zoom-Bij 'Kliplab 2026-12-01 20-00-00 moment 01'
}

"== Echte clip maken (ffmpeg en Python met numpy nodig)"
$ffmpegCmd = Get-Command ffmpeg -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
$ffprobeCmd = Get-Command ffprobe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
$pyNumpy = $null
foreach ($k in @($env:KLIPLAB_TEST_PYTHON, 'python3', 'python') | Where-Object { $_ }) {
    $c = Get-Command $k -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $c) { continue }
    # (Via Invoke-Native: Windows PowerShell 5.1 ziet foutuitvoer van een programma anders als fout.)
    if ((Invoke-Native $c.Source @('-c', 'import sys, numpy; sys.exit(0 if sys.version_info >= (3, 11) else 1)')).Code -eq 0) { $pyNumpy = $c.Source; break }
}
if (-not $ffmpegCmd -or -not $ffprobeCmd -or -not $pyNumpy) {
    "  (ffmpeg, ffprobe of Python 3.11+ met numpy niet gevonden: echte clip-test overgeslagen)"
} else {
    $ff = $ffmpegCmd.Source; $fp = $ffprobeCmd.Source
    "   ffmpeg: $ff   python: $pyNumpy"
    "   python-tests (viraal.py):"
    $pyR = Invoke-Native $pyNumpy @((Join-Path $PSScriptRoot 'test_viraal.py'))
    ($pyR.Out -split "`n") | Where-Object { $_ -match '^(Ran |OK|FAILED|ERROR|FAIL:|AssertionError)' } | % { "     $_" }
    Check ($pyR.Code -eq 0) 'Python-tests van viraal.py'
    $pyO = Invoke-Native $pyNumpy @((Join-Path $PSScriptRoot 'test_onderwerp.py'))
    ($pyO.Err + "`n" + $pyO.Out) -split "`n" | Where-Object { $_ -match '^(Ran |OK|FAILED|ERROR|FAIL:|AssertionError|   onderwerp)' } | % { "     $_" }
    Check ($pyO.Code -eq 0) 'Python-tests van onderwerp.py'
    $pyB = Invoke-Native $pyNumpy @((Join-Path $PSScriptRoot 'test_beeld.py'))
    ($pyB.Err + "`n" + $pyB.Out) -split "`n" | Where-Object { $_ -match '^(Ran |OK|FAILED|ERROR|FAIL:|AssertionError)' } | % { "     $_" }
    Check ($pyB.Code -eq 0) 'Python-tests van beeld.py'
    $pyW = Invoke-Native $pyNumpy @((Join-Path $PSScriptRoot 'test_webcam.py'))
    ($pyW.Err + "`n" + $pyW.Out) -split "`n" | Where-Object { $_ -match '^(Ran |OK|FAILED|ERROR|FAIL:|AssertionError)' } | % { "     $_" }
    Check ($pyW.Code -eq 0) 'Python-tests van webcam.py'
    $pyC = Invoke-Native $pyNumpy @((Join-Path $PSScriptRoot 'test_spraak.py'))
    ($pyC.Err + "`n" + $pyC.Out) -split "`n" | Where-Object { $_ -match '^(Ran |OK|FAILED|ERROR|FAIL:|AssertionError)' } | % { "     $_" }
    Check ($pyC.Code -eq 0) 'Python-tests van spraak.py'
    $pyM = Invoke-Native $pyNumpy @((Join-Path $PSScriptRoot 'test_momenten.py'))
    ($pyM.Err + "`n" + $pyM.Out) -split "`n" | Where-Object { $_ -match '^(Ran |OK|FAILED|ERROR|FAIL:|AssertionError)' } | % { "     $_" }
    Check ($pyM.Code -eq 0) 'Python-tests van zoek_momenten.py'
    # Nagemaakte AI-clip: rustig praten, en van 18 tot 21 s een "lach" (korte hoge stootjes). Rechtsonder een oranje webcamkader.
    $geluid = "aevalsrc='0.5*(sin(2*PI*420*t)+0.5*sin(2*PI*840*t)+0.33*sin(2*PI*1260*t))*between(t,18,21)*lt(mod(t,0.2),0.1)+0.08*sin(2*PI*160*t)*lt(mod(t,1.2),0.8)*gte(t,2)+0.02*(random(0)-0.5)':s=16000:d=30"
    $beeld = 'drawbox=x=1258:y=608:w=658:h=354:color=0xE8551C:t=10,drawbox=x=1268:y=618:w=638:h=334:color=0x334455:t=fill'
    foreach ($nr in '01', '02') {
        $doelClip = Join-Path $kAi ("Replay 2026-12-01 20-00-00 moment $nr.mp4")
        $r = Invoke-Native $ff @('-v', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc2=size=1920x1080:rate=30', '-f', 'lavfi', '-i', $geluid, '-t', '30', '-vf', $beeld, '-c:v', 'libx264', '-preset', 'ultrafast', '-c:a', 'aac', $doelClip)
        (Get-Item -LiteralPath $doelClip).LastWriteTime = (Get-Date).AddMinutes(-10)
    }
    Copy-Item -LiteralPath (Join-Path $kAi 'Replay 2026-12-01 20-00-00 moment 01.mp4') -Destination (Join-Path (Join-Path $kAi 'GTA 6') '01 - Mama leert papa autorijden.mp4')
    $woorden = Join-Path $kroot 'woorden.json'
    '[{"w":"Kijk","s":11.0,"e":11.3},{"w":"uit,","s":11.35,"e":11.6},{"w":"daar","s":11.7,"e":11.9},{"w":"komt","s":11.95,"e":12.2},{"w":"hij!","s":12.25,"e":12.6},{"w":"Wat","s":21.5,"e":21.7},{"w":"doe","s":21.75,"e":21.9},{"w":"je?","s":21.95,"e":22.3},{"w":"shit","s":22.5,"e":22.8}]' | Set-Content -LiteralPath $woorden -Encoding ASCII
    $env:KLIPLAB_TEST_WOORDEN = $woorden
    $shell = (Get-Process -Id $PID).Path
    # Eerst een proef: er mag niets gemaakt worden. (De opening ligt hier vast via geleerd.json, anders wisselt Kliplab af.)
    function Zet-Opening([string]$map, [string]$welke) { [IO.File]::WriteAllText((Join-Path $map 'geleerd.json'), ('{"slim":{"versie":1,"opening":{"kansen":{"hoogtepunt":0,"direct":0,"gezicht":0,"' + $welke + '":1}},"hook":{"metingen":0}}}').Replace('"' + $welke + '":0,', '').Replace(',"' + $welke + '":0', '')) }
    Zet-Opening $kCfg 'direct'
    $proefD = (Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy, '-Max', '1', '-Proef')).Out
    $dm = [regex]::Match($proefD, 'staand\.mp4 \((\d+[.,]?\d*) tot ')
    Check ($dm.Success -and [double]::Parse($dm.Groups[1].Value.Replace(',', '.'), [Globalization.CultureInfo]::InvariantCulture) -ge 15.5 -and $proefD -match ', opening direct,') "opening direct: begint op $($dm.Groups[1].Value) s, vlak voor de lach op 18 s, zonder stukje vooraf"
    Zet-Opening $kCfg 'hoogtepunt'
    $proef = (Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy, '-Max', '1', '-Proef')).Out
    Check (($proef -match 'Zou maken') -and -not (Test-Path -LiteralPath (Join-Path $kSoc 'Kliplab 2026-12-01 20-00-00 moment 01 - staand.mp4'))) 'proef: laat zien wat er zou gebeuren, maakt niets'
    $uit = (Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy, '-Max', '1')).Out
    ($uit -split "`n") | % { "     $_" }
    $video = Join-Path $kSoc 'Kliplab 2026-12-01 20-00-00 moment 01 - staand.mp4'
    $info = Load-Json (Join-Path $kSoc 'Kliplab 2026-12-01 20-00-00 moment 01 - info.json') $null
    Check (Test-Path -LiteralPath $video) 'staande clip gemaakt'
    $duur = 0.0; [void][double]::TryParse(((Invoke-Native $fp @('-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', $video)).Out).Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$duur)
    Check ($duur -ge 10 -and $duur -le 36) "lengte tussen 10 en 36 seconden ($duur s, was 30)"
    Check ($info -and $info.teaser -eq $true -and $info.ondertitels -eq $true -and $info.soort -eq 'lachen of gillen' -and $info.opening -eq 'hoogtepunt' -and [double]$info.signalen.lach -gt 0) 'info.json: hoogtepunt eerst, ondertitels, soort van de momenten-zoeker'
    Check ($info -and [int]$info.score -ge 0 -and $info.hook -eq 'Mama leert papa autorijden') "info.json: viraal-score $($info.score) en hooktekst (titel, want geen Claude-sleutel)"
    Check ([math]::Abs([double]$info.duur - $duur) -lt 0.6) 'lengte in info.json klopt met de video'
    $appVersie = ''; foreach ($r in [IO.File]::ReadLines((Join-Path $repo 'Kliplab/app/Stream-app.ps1'))) { if ($r -match "^\`$KliplabVersie\s*=\s*'([\d.]+)'") { $appVersie = $Matches[1]; break } }
    Check ($info -and $appVersie -and [string]$info.kliplab -eq $appVersie) "info.json: gemaakt met Kliplab $($info.kliplab) (voor oud tegen nieuw bij de cijfers)"
    Check ($info -and [int]$info.versie -eq 2 -and ([int]$info.zoom -ge 1) -eq ($script:zoomVoorClip01 -and $info.opmaak -ne 'heel') -and (@($info.edits) -contains 'zoom') -eq ($script:zoomVoorClip01 -and $info.opmaak -ne 'heel') -and @($info.edits) -contains 'teaser' -and @($info.edits) -contains 'hooktekst') "info.json: wat er gedaan is ($(@($info.edits) -join ', '))"
    Check ($info -and $info.hooksoort -eq 'titel' -and $info.game -eq 'GTA 6') 'info.json: hooksoort en game (om later te leren wat werkt)'
    # Twee wijzigingen raakten dezelfde plek (webcam-opmaak en landkaart): allebei moeten erin blijven.
    Check ($info -and $info.opmaak -in 'gesplitst', 'heel', 'webcam', 'spel' -and $info.PSObject.Properties.Name -contains 'moment' -and $info.PSObject.Properties.Name -contains 'beeld' -and $info.PSObject.Properties.Name -contains 'kaart' -and [int]$info.menuCheck -ge 1) "info.json: opmaak ($($info.opmaak)) en kaartcontrole staan er allebei in"
    # Twitch: wanneer gebeurde het stuk in echte tijd? Opname begon 2026-12-01 20:00:00, de clip zit op 100 s in de opname.
    $twBegin = [datetime]::new(2026, 12, 1, 20, 0, 0, [DateTimeKind]::Local).ToUniversalTime().AddSeconds(100)
    $twVan = $null; $twTot = $null
    if ($info -and $info.twitch) { $twVan = [datetime]::Parse([string]$info.twitch.van, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal); $twTot = [datetime]::Parse([string]$info.twitch.tot, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal) }
    Check ($twVan -and $twVan -ge $twBegin -and $twTot -le $twBegin.AddSeconds(30.5) -and ($twTot - $twVan).TotalSeconds -ge 5 -and ($twTot - $twVan).TotalSeconds -le 60) "info.json: moment in echte tijd voor de Twitch-clip ($(if ($info) { [string]$info.twitch.van + ' tot ' + [string]$info.twitch.tot }))"
    Check ((Get-Content -LiteralPath (Join-Path $kSoc 'verwerkt.txt') -Raw) -match 'moment 01 \(hoogtepunt eerst, ondertitels, viraal-score \d+, stijl [a-z]+(, opmaak [a-z]+)?\)') 'verwerkt.txt'
    Check (Test-Path -LiteralPath (Join-Path $kSoc 'Kliplab 2026-12-01 20-00-00 moment 01 - tekst.txt')) 'tekst.txt'
    # Ondertitels op de goede tijd: "Kijk" op 11,0 s in het origineel = 2 s teaser + (11,0 - 9,8) = 3,2 s (niet afgerond op hele seconden).
    $assNu = [IO.File]::ReadAllText((Join-Path (Join-Path (Join-Path (Join-Path $kVideos 'Hele streams') 'Hulp') 'staand-bezig') 'onder.ass'))
    Check ($assNu -match 'Dialogue: \d,0:00:03\.20,0:00:03\.55,Onder,[^\r\n]*Kijk') 'ondertitels precies op de tijd van het woord (niet afgerond op hele seconden)'
    # Staat de hooktekst echt in beeld? Na 1 seconde: limoengroene balk op de hoogte van de hooktekst.
    $tmpPng = Join-Path $kroot 'beeld.rgb'
    $null = Invoke-Native $ff @('-v', 'error', '-y', '-ss', '1', '-i', $video, '-frames:v', '1', '-vf', 'scale=108:192', '-f', 'rawvideo', '-pix_fmt', 'rgb24', $tmpPng)
    $px = [IO.File]::ReadAllBytes($tmpPng); $groen = 0
    for ($y = 58; $y -le 70; $y++) { for ($x = 0; $x -lt 108; $x++) { $i = ($y * 108 + $x) * 3; if ($px[$i] -gt 150 -and $px[$i + 1] -gt 200 -and $px[$i + 2] -lt 150) { $groen++ } } }
    Check ($groen -ge 40) "hooktekst staat in beeld ($groen limoengroene puntjes)"
    # Lukt viraal.py niet (hier: een programma dat geen Python is), dan komt de clip er zoals vroeger.
    $uit2 = (Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $fp, '-Max', '1')).Out
    $info2 = Load-Json (Join-Path $kSoc 'Kliplab 2026-12-01 20-00-00 moment 02 - info.json') $null
    Check ((Test-Path -LiteralPath (Join-Path $kSoc 'Kliplab 2026-12-01 20-00-00 moment 02 - staand.mp4')) -and $info2 -and $info2.teaser -eq $false -and [int]$info2.score -eq -1) 'zonder viraal.py: clip zoals vroeger, score onbekend'
    Check ($uit2 -match 'zoals vroeger') 'en dat staat in het logboek'
    # De Clip-poster leest de score van de nieuwe clip.
    $env:CLIPPOSTER_TESTROOT = $kroot
    Remove-Item Env:KLIPLAB_TEST_WOORDEN
    . $src -GeenVenster
    $nieuwe = @(Get-AllClips) | ? Key -eq '2026-12-01 20-00-00 m01'
    Check ($nieuwe -and $nieuwe.Score -eq [int]$info.score -and $nieuwe.Soort -eq 'lachen of gillen') 'Clip-poster ziet de viraal-score van de nieuwe clip'

    "== Opnieuw maken (clips die al klaarstaan)"
    $b01 = 'Kliplab 2026-12-01 20-00-00 moment 01'; $b02 = 'Kliplab 2026-12-01 20-00-00 moment 02'   # originelen heten nog "Replay ..." (oude naam)
    $kand = @(Get-OpnieuwKandidaten @($kAi))
    Check (($kand.Key -contains '2026-12-01 20-00-00 m02') -and -not ($kand.Key -contains '2026-12-01 20-00-00 m01')) 'kandidaten: clip zonder viraal-stap wel, clip met viraal-stap niet'
    Check (@(Get-OpnieuwKandidaten @($kAi) -OokNieuwe).Count -eq 2) 'met -OokNieuwe allebei'
    Check (@(Get-OpnieuwKandidaten @((Join-Path $kroot 'leeg'))).Count -eq 0) 'zonder origineel geen kandidaat'
    # Een muziekversie van moment 02 in Vandaag posten, zoals de Clip-poster die maakt.
    $kVandaag = Join-Path $kSoc 'Vandaag posten'; New-Item -ItemType Directory -Force $kVandaag | Out-Null
    $muziekMp4 = Join-Path $kVandaag '07 - Oude titel - GTA 6.mp4'; $muziekTxt = Join-Path $kVandaag '07 - Oude titel - GTA 6.txt'
    Copy-Item -LiteralPath (Join-Path $kSoc ($b02 + ' - staand.mp4')) -Destination $muziekMp4
    [IO.File]::WriteAllText($muziekTxt, "YOUTUBE-TITEL:`r`nOude titel | GTA 6`r`n`r`nTEKST (YouTube-beschrijving, TikTok en Instagram):`r`nOude tekst #gta6`r`n`r`n---`r`nMuziek: test (automatisch toegevoegd)`r`nOrigineel: $b02`r`n")
    $oudTijd = (Get-Date).AddMinutes(-10); (Get-Item -LiteralPath $muziekMp4).LastWriteTime = $oudTijd
    Check (((@(Get-AllClips) | ? Key -eq '2026-12-01 20-00-00 m02').Bron) -eq 'Vandaag posten') 'voor: de muziekversie staat in de wachtrij'
    $kOpn = Join-Path (Join-Path (Join-Path $kVideos 'Hele streams') 'Hulp') 'opnieuw'
    New-Item -ItemType Directory -Force $kOpn | Out-Null
    foreach ($b in $b02, 'Replay 2026-12-01 20-00-00 moment 77') { Set-Content -LiteralPath (Join-Path $kOpn ($b + '.txt')) -Value 'test' }
    $env:KLIPLAB_TEST_WOORDEN = $woorden
    $uit3 = (Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy, '-Max', '2')).Out
    ($uit3 -split "`n") | % { "     $_" }
    $oudeMap = Join-Path $kSoc '_Oude versies'
    $info3 = Load-Json (Join-Path $kSoc ($b02 + ' - info.json')) $null
    Check ($info3 -and [string]$info3.keuze -and $info3.ondertitels -eq $true) 'opnieuw gemaakt: nu met sterke start en ondertitels'
    Check ((Test-Path -LiteralPath (Join-Path $oudeMap ($b02 + ' - staand.mp4'))) -and (Test-Path -LiteralPath (Join-Path $oudeMap ($b02 + ' - tekst.txt'))) -and (Test-Path -LiteralPath (Join-Path $oudeMap ($b02 + ' - info.json')))) 'oude clip, tekst en info staan in _Oude versies'
    Check ((Test-Path -LiteralPath (Join-Path $oudeMap '07 - Oude titel - GTA 6.mp4')) -and (Test-Path -LiteralPath (Join-Path $oudeMap '07 - Oude titel - GTA 6.txt')) -and -not (Test-Path -LiteralPath $muziekMp4)) 'oude muziekversie uit Vandaag posten naar _Oude versies'
    Check (-not (Test-Path -LiteralPath (Join-Path $kOpn ($b02 + '.txt')))) 'briefje weg na opnieuw maken'
    Check ((-not (Test-Path -LiteralPath (Join-Path $kOpn 'Replay 2026-12-01 20-00-00 moment 77.txt'))) -and (-not (Test-Path -LiteralPath (Join-Path $kOpn 'Kliplab 2026-12-01 20-00-00 moment 77.txt'))) -and ($uit3 -match 'moment 77 blijft zoals hij was \(het origineel van deze clip staat niet meer op je pc')) 'briefje (oude naam) zonder origineel weg, met melding'
    Check ((Get-Content -LiteralPath (Join-Path $kSoc 'verwerkt.txt') -Raw) -match 'moment 02 \(opnieuw gemaakt, ') 'verwerkt.txt: opnieuw gemaakt'
    $nieuw02 = Get-Item -LiteralPath (Join-Path $kSoc ($b02 + ' - staand.mp4'))
    Check ($nieuw02.LastWriteTime -lt (Get-Date).AddMinutes(-5)) 'nieuwe versie meteen klaar om te posten (tijd teruggezet)'
    $na = @(Get-AllClips) | ? Key -eq '2026-12-01 20-00-00 m02'
    Check ($na.Bron -eq 'Socials' -and $na.Score -ge 0) "na: de nieuwe versie staat in de wachtrij, met viraal-score $($na.Score)"
    if ($env:OS -eq 'Windows_NT') { Check (Test-FileReady $na.Mp4) 'de Clip-poster mag de nieuwe versie meteen posten' }
    # Opnieuw maken met een opmerking: alleen dat verandert (stijl, hook en opmaak blijven).
    $leesGr = { if ([IO.File]::ReadAllText((Join-Path (Join-Path (Join-Path (Join-Path $kVideos 'Hele streams') 'Hulp') 'staand-bezig') 'onder.ass')) -match 'Style: Onder,[^,]+,(\d+),') { [int]$Matches[1] } else { 0 } }
    $gr3 = & $leesGr
    Set-Content -LiteralPath (Join-Path $kOpn ($b02 + '.txt')) -Value @('telefoon', 'keuze=wens', 'ronde=1', 'wens=lengte:-2,tekst:2')
    $uit5 = (Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy, '-Max', '1')).Out
    $info5 = Load-Json (Join-Path $kSoc ($b02 + ' - info.json')) $null
    $gr5 = & $leesGr
    Check ($info5 -and $info5.stijl -eq $info3.stijl -and $info5.hook -eq $info3.hook -and $info5.hooksoort -eq $info3.hooksoort -and $info5.opmaak -eq $info3.opmaak -and $info5.wensen -eq 'kortere clips, grotere ondertitels') "opnieuw met een opmerking: zelfde stijl ($($info5.stijl)), hook ($($info5.hook)) en opmaak ($($info5.opmaak))"
    Check ([double]$info5.duur -lt [double]$info3.duur -and $gr3 -gt 0 -and $gr5 -eq [int][Math]::Round($gr3 * 1.3)) "en wel korter ($($info3.duur) -> $($info5.duur) s) met grotere ondertitels ($gr3 -> $gr5)"
    Check ($uit5 -match 'Volgens je opmerkingen bij het keuren: kortere clips, grotere ondertitels') 'het logboek noemt wat je vroeg'
    # "Stop bij ... seconden": de clip stopt daar, het stuk ervoor blijft hetzelfde. Met een kniplijst, zoals bij elke echte
    # AI-clip: dan staat in info.json welk stuk van de opname erin zit.
    New-Item -ItemType Directory -Force -Path $kKnip | Out-Null; $stLijst = Join-Path $kKnip 'test-stop.txt'
    [IO.File]::WriteAllText($stLijst, "100;30;$b02.mp4;lach;18;21;90`r`n")
    $stMaak = { param([string[]]$regels)
        Set-Content -LiteralPath (Join-Path $kOpn ($b02 + '.txt')) -Value $regels
        $null = Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy, '-Max', '1')
        return (Load-Json (Join-Path $kSoc ($b02 + ' - info.json')) $null)
    }
    $st0 = & $stMaak @('telefoon', 'keuze=wens', 'ronde=2', 'wens=lengte:2', 'tijd=duur:20')
    $st1 = & $stMaak @('telefoon', 'keuze=wens', 'ronde=3', 'wens=einde:-2', 'tijd=stop:13')
    Check ([double]$st0.duur -gt 17 -and [Math]::Abs([double]$st1.duur - 13) -le 1.5 -and $null -ne $st1.stuk.van -and [Math]::Abs([double]$st1.stuk.van - [double]$st0.stuk.van) -lt 0.2) "stop bij 13 seconden: van $($st0.duur) naar $($st1.duur) s, zelfde begin ($($st0.stuk.van) en $($st1.stuk.van))"
    $st2 = & $stMaak @('telefoon', 'keuze=wens', 'ronde=4', 'wens=einde:-2', 'tijd=stop:25')
    Check ([Math]::Abs([double]$st2.duur - [double]$st1.duur) -lt 0.3 -and [string]$st2.gedaan -match 'even lang gebleven' -and [string]$st2.gedaan -notmatch 'eerder stoppen') "stop bij 25 seconden bij een kortere clip: er verandert niets, en dat staat er ($($st2.gedaan))"
    # "Van 2 tot 12 seconden": begin en eind samen, geteld in de clip die je zag. Het begin zoekt een pauze vlakbij (0,8 s).
    $st3 = & $stMaak @('telefoon', 'keuze=wens', 'ronde=5', 'wens=begin:-2,einde:-2', 'tijd=voor:-2,stop:12')
    Check ([Math]::Abs(([double]$st3.stuk.van - [double]$st2.stuk.van) - 2) -le 1.2 -and [Math]::Abs([double]$st3.duur - 10) -le 1.5) "van 2 tot 12 seconden: begin $($st2.stuk.van) naar $($st3.stuk.van), $($st2.duur) naar $($st3.duur) s"
    Remove-Item -LiteralPath $stLijst -Force
    # Chatbericht eruit gehaald: het komt bij een volgende aanpassing niet terug, ook al staat het nog in het chatbestand.
    $chWoorden = Join-Path $kroot 'woorden-chat.json'
    '[{"w":"Kijk","s":17.0,"e":17.3},{"w":"die","s":17.4,"e":17.6},{"w":"vrachtwagen","s":17.7,"e":18.2},{"w":"valt","s":18.3,"e":18.6},{"w":"van","s":18.7,"e":18.9},{"w":"de","s":18.9,"e":19.0},{"w":"brug!","s":19.1,"e":19.6}]' | Set-Content -LiteralPath $chWoorden -Encoding UTF8
    $env:KLIPLAB_TEST_WOORDEN = $chWoorden
    & {
        . (Join-Path $repo 'Kliplab/app/chat.ps1')
        $chT = [datetime]::new(2026, 12, 1, 20, 0, 0, [DateTimeKind]::Local).ToUniversalTime()
        # Moment 02 begint ergens in de opname: elke 10 seconden hetzelfde bericht, dan zit er altijd een goed.
        for ($s = 0; $s -lt 900; $s += 10) { Chat-Schrijf (Chat-Map (Join-Path (Join-Path $kVideos 'Hele streams') 'Hulp')) ([pscustomobject]@{ Tijd = $chT.AddSeconds($s); Naam = 'Kim'; Kleur = '00FF00'; Tekst = 'rijd die vrachtwagen van de brug' }) }
    }
    $chInfoPad = Join-Path $kSoc ($b02 + ' - info.json')
    $chMaak = { param([string[]]$regels)
        Set-Content -LiteralPath (Join-Path $kOpn ($b02 + '.txt')) -Value $regels
        $o = (Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy, '-Max', '1')).Out
        $i = Load-Json $chInfoPad $null
        $ass = [IO.File]::ReadAllText((Join-Path (Join-Path (Join-Path (Join-Path $kVideos 'Hele streams') 'Hulp') 'staand-bezig') 'onder.ass'))
        return [pscustomobject]@{ Uit = $o; Info = $i; InBeeld = ($ass -match 'Dialogue: [^\r\n]*,Chat,[^\r\n]*Kim') }
    }
    $chZonder = & $chMaak @('telefoon', 'keuze=wens', 'ronde=2', 'wens=tekst:2')
    Check ($chZonder.Info -and -not $chZonder.Info.chat -and -not $chZonder.InBeeld -and -not $chZonder.Info.chatWeg) 'alleen een aanpassing: een clip met een gewone hooktekst krijgt er geen chatbericht bij'
    $chI = Load-Json $chInfoPad $null
    Set-Prop $chI 'chat' ([pscustomobject]@{ naam = 'Kim'; kleur = '00FF00'; tekst = 'rijd die vrachtwagen van de brug' }); Set-Prop $chI 'hook' 'Kim: rijd die vrachtwagen van de brug'; Set-Prop $chI 'hooksoort' 'chat'
    Save-Json $chInfoPad $chI
    $chMet = & $chMaak @('telefoon', 'keuze=wens', 'ronde=3', 'wens=tekst:-2')
    Check ($chMet.Info.chat -and $chMet.Info.chat.naam -eq 'Kim' -and $chMet.InBeeld) 'alleen een aanpassing: een clip met een chatbericht houdt het'
    $chWeg = & $chMaak @('telefoon', 'keuze=wens', 'ronde=4', 'wens=chat:-2')
    Check (-not $chWeg.Info.chat -and $chWeg.Info.chatWeg -and -not $chWeg.InBeeld -and [string]$chWeg.Info.hook -and [string]$chWeg.Info.hook -notmatch 'Kim' -and [string]$chWeg.Info.gedaan -match 'geen chatbericht in beeld') "chatbericht weg: gewone hooktekst ($($chWeg.Info.hook)), en Kliplab zegt wat er gedaan is"
    $chNa = & $chMaak @('telefoon', 'keuze=wens', 'ronde=5', 'wens=lengte:-2')
    Check (-not $chNa.Info.chat -and $chNa.Info.chatWeg -and -not $chNa.InBeeld -and $chNa.Info.hook -eq $chWeg.Info.hook) 'daarna iets anders aanpassen: het chatbericht blijft weg'
    $chPc = & $chMaak @('test')
    Check (-not $chPc.Info.chat -and $chPc.Info.chatWeg -and -not $chPc.InBeeld) 'daarna opnieuw maken vanaf de pc: het chatbericht blijft weg'
    # Vinkje Chatbericht in beeld uitgezet: bij de volgende aanpassing gaat het bericht eruit, ook niet als gewone hooktekst.
    $chCfgPad = Join-Path $kCfg 'instellingen.json'; $chCfgOud = [IO.File]::ReadAllText($chCfgPad)
    $chC = $chCfgOud | ConvertFrom-Json; Set-Prop $chC 'ChatHook' $false; Save-Json $chCfgPad $chC
    $chI = Load-Json $chInfoPad $null
    Set-Prop $chI 'chatWeg' $false; Set-Prop $chI 'chat' ([pscustomobject]@{ naam = 'Kim'; kleur = ''; tekst = 'rijd die vrachtwagen van de brug' }); Set-Prop $chI 'hook' 'Kim: rijd die vrachtwagen van de brug'; Set-Prop $chI 'hooksoort' 'chat'
    Save-Json $chInfoPad $chI
    $chUit = & $chMaak @('telefoon', 'keuze=wens', 'ronde=6', 'wens=tekst:2')
    [IO.File]::WriteAllText($chCfgPad, $chCfgOud, (New-Object System.Text.UTF8Encoding($false)))
    Check (-not $chUit.Info.chat -and -not $chUit.InBeeld -and [string]$chUit.Info.hook -and [string]$chUit.Info.hook -notmatch 'Kim') "chatbericht uitgezet: bij de volgende aanpassing een gewone hooktekst ($($chUit.Info.hook))"
    $env:KLIPLAB_TEST_WOORDEN = $woorden
    # Wordt de oude versie net gepost (bestand open)? Dan niet wisselen en het briefje laten staan.
    $s01 = Join-Path $kSoc ($b01 + ' - staand.mp4'); $voorTijd = (Get-Item -LiteralPath $s01).LastWriteTime
    Set-Content -LiteralPath (Join-Path $kOpn ($b01 + '.txt')) -Value 'test'
    $slot = [IO.File]::Open($s01, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
    try { $uit4 = (Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy, '-Max', '1')).Out } finally { $slot.Close() }
    Check (($uit4 -match 'in gebruik') -and (Test-Path -LiteralPath (Join-Path $kOpn ($b01 + '.txt'))) -and ((Get-Item -LiteralPath $s01).LastWriteTime -eq $voorTijd)) 'oude versie in gebruik: niet gewisseld, briefje blijft'
    Remove-Item -LiteralPath (Join-Path $kOpn ($b01 + '.txt'))
    Remove-Item Env:KLIPLAB_TEST_WOORDEN -ErrorAction SilentlyContinue

    "== Clipstijlen echt gemaakt (elke stijl een clip, met beelden en geluid gecontroleerd)"
    & {
        . $staand -AlleenFuncties -Ffmpeg $ff -Ffprobe $fp
        $bron = Join-Path $kAi 'Replay 2026-12-01 20-00-00 moment 01.mp4'
        $cam = [pscustomobject]@{ X = 1258; Y = 608; W = 658; H = 354 }
        $lay = Bepaal-Layout $cam
        $sw = @(); $tt = 3.0
        foreach ($x in 'Kijk', 'uit,', 'daar', 'komt', 'hij!') { $sw += [pscustomobject]@{ w = $x; s = $tt; e = $tt + 0.4 }; $tt += 0.45 }
        $tt = 10.6; foreach ($x in 'Wat', 'doe', 'je', 'nou?') { $sw += [pscustomobject]@{ w = $x; s = $tt; e = $tt + 0.4 }; $tt += 0.45 }
        New-Item -ItemType Directory -Force -Path $werk | Out-Null
        $font = Zet-Lettertype
        $beeldMap = $env:KLIPLAB_TEST_BEELDEN
        if ($beeldMap) { New-Item -ItemType Directory -Force -Path $beeldMap | Out-Null }
        # Hoeveel puntjes in een strook van het beeld een kleur hebben (beeld verkleind naar 108x192).
        function Tel-Kleur([string]$video, [double]$t, [int]$y1, [int]$y2, [scriptblock]$kleur) {
            $raw = Join-Path $kroot 'stijl.rgb'
            $null = Invoke-Native $ff @('-v', 'error', '-y', '-ss', (T $t), '-i', $video, '-frames:v', '1', '-vf', 'scale=108:192', '-f', 'rawvideo', '-pix_fmt', 'rgb24', $raw)
            $px = [IO.File]::ReadAllBytes($raw); $n = 0
            for ($y = $y1; $y -le $y2; $y++) { for ($x = 0; $x -lt 108; $x++) { $i = ($y * 108 + $x) * 3; if (& $kleur $px[$i] $px[$i + 1] $px[$i + 2]) { $n++ } } }
            return $n
        }
        # Hoe hard de lage tonen (onder 90 Hz) klinken in een stukje (dB, RMS).
        function Bas-Niveau([string]$video, [double]$van, [double]$lang) {
            $r = Invoke-Native $ff @('-v', 'info', '-ss', (T $van), '-t', (T $lang), '-i', $video, '-vn', '-af', 'lowpass=f=90,lowpass=f=90,astats=measure_perchannel=none', '-f', 'null', '-')
            $m = [regex]::Match(([string]$r.Out + [string]$r.Err), 'RMS level dB:\s*(-?[\d.]+|-inf)')
            if (-not $m.Success -or $m.Groups[1].Value -eq '-inf') { return -200.0 }
            return [double]::Parse($m.Groups[1].Value, [Globalization.CultureInfo]::InvariantCulture)
        }
        $gemaakt = @{}
        foreach ($sn in 'klassiek', 'reactie', 'chaos', 'filmisch') {
            $st = $ClipStijlen[$sn]
            $plan = [pscustomobject]@{ Start = 9.8; Eind = 22.6; Teaser = @(17.9, 19.9); Zoom = @(@(0.8, 2.0), @(10.9, 12.4)); Bas = @(); Slowmo = $null }
            if ($st.Bas -gt 0) { $plan.Bas = @(1.1, 11.2) }
            $plan | Add-Member -NotePropertyName Woesj -NotePropertyValue $(if ($st.Woesj -gt 0) { @(2.0) } else { @() })
            if ($st.Slowmo -gt 0) { $plan.Slowmo = @(10.9, 11.9) }
            $eerder = $null; if ($st.Eerder) { $eerder = [pscustomobject]@{ Van = 2.0; Tekst = '8 seconden eerder...' } }
            [IO.File]::WriteAllText((Join-Path $werk "stijl-$sn.ass"), (Maak-Ass $sw 'Mama rijdt papa van de weg' 3.5 $lay $font $st $eerder), (New-Object System.Text.UTF8Encoding($false)))
            $doelV = Join-Path $kroot "stijl-$sn.mp4"
            $r = Maak-Video $bron $plan $cam $doelV "stijl-$sn.ass" $st
            $ok = Test-Gemaakt $r $doelV
            Check $ok "stijl $($sn): clip gemaakt $(if (-not $ok) { Korte-Fout $r })"
            if (-not $ok) { continue }
            $gemaakt[$sn] = $doelV
            $d = 0.0; [void][double]::TryParse(((Invoke-Native $fp @('-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', $doelV)).Out).Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)
            $verwacht = 14.8 + $(if ($plan.Slowmo) { 1.0 / $SlowSnelheid - 1.0 } else { 0.0 })
            Check ([math]::Abs($d - $verwacht) -lt 0.35) "stijl $($sn): lengte $d s (verwacht $verwacht)"
            if ($beeldMap) {
                foreach ($tb in @(1.0, 2.3, 3.6, 11.0, 11.5, 13.2)) {
                    $null = Invoke-Native $ff @('-v', 'error', '-y', '-ss', (T $tb), '-i', $doelV, '-frames:v', '1', '-vf', 'scale=540:960', (Join-Path $beeldMap ("$sn-" + (T $tb) + 's.png')))
                }
            }
        }
        # De drie opmaken echt gemaakt, met een webcam-moment van 5 tot 8 s. De webcam in de testclip is effen
        # blauwgrijs (334455), het spel is het bewegende testbeeld.
        $blauw = { param($r, $g, $b) [Math]::Abs($r - 51) -lt 16 -and [Math]::Abs($g - 68) -lt 16 -and [Math]::Abs($b - 85) -lt 16 }
        $uM = Webcam-Uitsnede $cam 0.4 0.3
        $mom = [pscustomobject]@{ Van = 5.0; Tot = 8.0; Soort = 'samen'; U = $uM; Hard = $false; HardUit = $false }
        $tel = @{}
        foreach ($ok2 in 'gesplitst', 'heel', 'webcam') {
            $planO = [pscustomobject]@{ Start = 10.0; Eind = 20.0; Teaser = $null; Zoom = @(); Bas = @(); Woesj = @(); Slowmo = $null; Knip = @(); Bevries = $null; Zacht = @(); Pop = @(); Punch = @(); Opmaak = $ok2; WebcamU = $uM; Webcam = @($(if ($ok2 -ne 'webcam') { $mom })) }
            $doelO = Join-Path $kroot "opmaak-$ok2.mp4"
            $rO = Maak-Video $bron $planO $cam $doelO '' $ClipStijlen['reactie']
            $okO = Test-Gemaakt $rO $doelO
            Check $okO "opmaak $($ok2): clip gemaakt $(if (-not $okO) { Korte-Fout $rO })"
            if ($okO) { $tel[$ok2] = @(3.0, 6.5, 9.0 | % { Tel-Kleur $doelO $_ 0 104 $blauw }) }   # bovenste helft: 11340 puntjes
        }
        foreach ($ok2 in 'gesplitst', 'heel') {
            Check ($tel[$ok2] -and $tel[$ok2][1] -gt 10500 -and $tel[$ok2][0] -lt 6500 -and $tel[$ok2][2] -lt 6500) "opmaak $($ok2): de webcam vult alleen tijdens het moment de bovenste helft (ervoor $($tel[$ok2][0]), tijdens $($tel[$ok2][1]), erna $($tel[$ok2][2]) puntjes)"
        }
        Check ($tel['heel'] -and $tel['heel'][0] -lt 1200) "heel streambeeld: de webcam staat klein op zijn eigen plek ($($tel['heel'][0]) puntjes)"
        Check ($tel['webcam'] -and @($tel['webcam'] | ? { $_ -lt 10500 }).Count -eq 0) "webcam groot: de hele clip lang ($($tel['webcam'] -join ', ') puntjes)"
        # Zonder webcam: freeze (zachte flits alleen over het spelbeeld, de rest verspringt niet) en vloeiende slow motion.
        $layN = Bepaal-Layout $null
        $planF = [pscustomobject]@{ Start = 9.8; Eind = 22.6; Teaser = $null; Zoom = @(, @(5.8, 7.2)); Bas = @(); Woesj = @(); Slowmo = @(6.0, 7.0); Knip = @(); Bevries = @(3.0, 0.6); Zacht = @(); Pop = @(); Punch = @() }
        $doelF = Join-Path $kroot 'freeze-slowmo.mp4'
        $rF = Maak-Video $bron $planF $null $doelF '' $ClipStijlen['chaos']
        $okF = Test-Gemaakt $rF $doelF
        Check $okF "zonder webcam: freeze en slow motion gemaakt $(if (-not $okF) { Korte-Fout $rF })"
        if ($okF) {
            $dF = 0.0; [void][double]::TryParse(((Invoke-Native $fp @('-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', $doelF)).Out).Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$dF)
            $vF = 12.8 + 0.6 + (1.0 / $SlowSnelheid - 1.0)
            Check ([math]::Abs($dF - $vF) -lt 0.35) "zonder webcam: lengte $dF s (12,8 + 0,6 freeze + slow motion op $SlowSnelheid = $([math]::Round($vF, 2)))"
            function Lees-Klein([string]$video, [double]$t) {
                $raw = Join-Path $kroot 'fz.rgb'
                $null = Invoke-Native $ff @('-v', 'error', '-y', '-ss', (T $t), '-i', $video, '-frames:v', '1', '-vf', 'scale=108:192', '-f', 'rawvideo', '-pix_fmt', 'rgb24', $raw)
                return , [IO.File]::ReadAllBytes($raw)
            }
            function Licht-In($px, [int]$y1, [int]$y2) { $n = 0; for ($y = $y1; $y -le $y2; $y++) { for ($x = 0; $x -lt 108; $x++) { $i = ($y * 108 + $x) * 3; if ($px[$i] -gt 150 -and $px[$i + 1] -gt 150 -and $px[$i + 2] -gt 150) { $n++ } } }; return $n }
            $gy1 = [int][Math]::Ceiling($layN.GameY / 10.0) + 1; $gy2 = [int][Math]::Floor(($layN.GameY + $layN.GameH) / 10.0) - 1
            $pF = Lees-Klein $doelF 3.02; $pV = Lees-Klein $doelF 2.9; $pN = Lees-Klein $doelF 3.3
            $lF = Licht-In $pF $gy1 $gy2; $lV = Licht-In $pV $gy1 $gy2
            Check ($lF -gt 2 * $lV + 200) "freeze: zachte flits over het spelbeeld ($lF lichte puntjes, net ervoor $lV)"
            # Boven het spelbeeld (achtergrond) verandert niets door de freeze: geen inzoomen van het hele beeld meer.
            $verschil = 0; for ($i = 0; $i -lt (($gy1 - 3) * 108 * 3); $i++) { $verschil += [Math]::Abs([int]$pN[$i] - [int]$pV[$i]) }
            $verschil = [Math]::Round($verschil / [double](($gy1 - 3) * 108 * 3), 2)
            Check ($verschil -lt 6) "freeze: de rest van het beeld verspringt niet (verschil boven het spelbeeld $verschil)"
            # Slow motion vloeiend: in het langzame stuk is (bijna) elk beeldje anders (berekende tussenbeelden).
            $rawS = Join-Path $kroot 'slow.gray'
            $null = Invoke-Native $ff @('-v', 'error', '-y', '-ss', '6.9', '-t', '1.0', '-i', $doelF, '-vf', 'scale=54:96,format=gray', '-f', 'rawvideo', $rawS)
            $bs = [IO.File]::ReadAllBytes($rawS); $nb = [int]($bs.Length / (54 * 96)); $anders = 0
            for ($k = 1; $k -lt $nb; $k++) { $d = 0; for ($i = 0; $i -lt 54 * 96; $i++) { $d += [Math]::Abs([int]$bs[$k * 5184 + $i] - [int]$bs[($k - 1) * 5184 + $i]) }; if ($d / 5184.0 -gt 0.05) { $anders++ } }
            Check ($nb -ge 50 -and $anders -ge 0.8 * ($nb - 1)) "slow motion vloeiend: $anders van $($nb - 1) beeldjes anders dan het vorige"
        }
        if ($gemaakt.Count -eq 4) {
            $oy = [int][Math]::Round($lay.OnderY / 10.0)
            $geel = { param($r, $g, $b) $r -gt 200 -and $g -gt 200 -and $b -lt 90 }
            $cyaan = { param($r, $g, $b) $r -lt 140 -and $g -gt 150 -and $b -gt 180 }
            $nGeel = Tel-Kleur $gemaakt['reactie'] 3.1 ($oy - 5) ($oy + 5) $geel
            $nGeelK = Tel-Kleur $gemaakt['klassiek'] 3.1 ($oy - 5) ($oy + 5) $geel
            Check ($nGeel -ge $nGeelK + 20) "reactie: woord dat gezegd wordt is geel ($nGeel gele puntjes, klassiek $nGeelK; het testbeeld zelf heeft ook geel)"
            $nCy = Tel-Kleur $gemaakt['chaos'] 3.1 ($oy - 6) ($oy + 6) $cyaan
            $nCyK = Tel-Kleur $gemaakt['klassiek'] 3.1 ($oy - 6) ($oy + 6) $cyaan
            Check ($nCy -ge 6 -and $nCy -ge 3 * $nCyK + 6) "chaos: neongloed rond de ondertitels ($nCy cyaan puntjes, klassiek $nCyK)"
            $gy = [int][Math]::Round($lay.GameY / 10.0)
            $zwart = { param($r, $g, $b) $r -lt 12 -and $g -lt 12 -and $b -lt 12 }
            $nZw = Tel-Kleur $gemaakt['filmisch'] 6.0 ($gy + 1) ($gy + 4) $zwart
            Check ($nZw -ge 300) "filmisch: zwarte balk boven het spelbeeld ($nZw zwarte puntjes)"
            $bC = Bas-Niveau $gemaakt['chaos'] 11.4 0.5; $bK = Bas-Niveau $gemaakt['klassiek'] 11.4 0.5
            Check ($bC -gt $bK + 6) "chaos: bas-dreun op het hoogtepunt (lage tonen $([math]::Round($bC,1)) dB, klassiek $([math]::Round($bK,1)) dB)"
            $bR = Bas-Niveau $gemaakt['reactie'] 11.2 0.5; $bK2 = Bas-Niveau $gemaakt['klassiek'] 11.2 0.5
            Check ($bR -gt $bK2 + 6) "reactie: ook een bas-dreun ($([math]::Round($bR,1)) dB, klassiek $([math]::Round($bK2,1)) dB)"
            # Woesj: ruis tussen 1 en 3 kHz rond de overgang van teaser naar verhaal (op 2 s).
            function Woesj-Niveau([string]$video) {
                $r = Invoke-Native $ff @('-v', 'info', '-ss', '1.8', '-t', '0.4', '-i', $video, '-vn', '-af', 'bandpass=f=1600:width_type=o:w=1,astats=measure_perchannel=none', '-f', 'null', '-')
                $m = [regex]::Match(([string]$r.Out + [string]$r.Err), 'RMS level dB:\s*(-?[\d.]+|-inf)')
                if (-not $m.Success -or $m.Groups[1].Value -eq '-inf') { return -200.0 }
                return [double]::Parse($m.Groups[1].Value, [Globalization.CultureInfo]::InvariantCulture)
            }
            foreach ($sn in 'reactie', 'chaos', 'filmisch') {
                $wS = Woesj-Niveau $gemaakt[$sn]; $wK = Woesj-Niveau $gemaakt['klassiek']
                Check ($wS -gt $wK + 1.5) "$($sn): woesj bij de overgang ($([math]::Round($wS,1)) dB, klassiek $([math]::Round($wK,1)) dB)"
            }
        }
        # Dode stukken eruit: 2 knips in het verhaal (3 tot 5 s en 8 tot 9,5 s), met teaser ervoor.
        function Lees-Beeld([string]$video, [double]$t) {
            $raw = Join-Path $kroot 'knip.rgb'
            $null = Invoke-Native $ff @('-v', 'error', '-y', '-ss', (T $t), '-i', $video, '-frames:v', '1', '-vf', 'scale=54:96', '-f', 'rawvideo', '-pix_fmt', 'rgb24', $raw)
            return , [IO.File]::ReadAllBytes($raw)
        }
        function Beeld-Verschil($b1, $b2) { $som = 0; for ($i = 0; $i -lt $b1.Length; $i++) { $som += [Math]::Abs([int]$b1[$i] - [int]$b2[$i]) }; return [Math]::Round($som / [double]$b1.Length, 2) }
        function Duur-Van([string]$video, [string]$soort) {
            $d = 0.0; [void][double]::TryParse(((Invoke-Native $fp @('-v', 'error', '-select_streams', $soort, '-show_entries', 'stream=duration', '-of', 'csv=p=0', $video)).Out).Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)
            return $d
        }
        $kst = $ClipStijlen['klassiek']
        foreach ($metTeaser in $true, $false) {
            $tsr = $null; $tlK = 0.0; if ($metTeaser) { $tsr = @(17.9, 19.9); $tlK = 2.0 }
            $heel = [pscustomobject]@{ Start = 9.8; Eind = 22.6; Teaser = $tsr; Zoom = @(); Bas = @(); Woesj = @(); Slowmo = $null; Knip = @() }
            $kort = [pscustomobject]@{ Start = 9.8; Eind = 22.6; Teaser = $tsr; Zoom = @(); Bas = @(); Woesj = @(); Slowmo = $null
                Knip = @([pscustomobject]@{ A = 3.0; B = 5.0 }, [pscustomobject]@{ A = 8.0; B = 9.5 }) }
            $vHeel = Join-Path $kroot 'knip-heel.mp4'; $vKort = Join-Path $kroot 'knip-kort.mp4'
            $r1 = Maak-Video $bron $heel $cam $vHeel '' $kst; $r2 = Maak-Video $bron $kort $cam $vKort '' $kst
            $wat = $(if ($metTeaser) { 'met teaser' } else { 'zonder teaser' })
            $okK = (Test-Gemaakt $r1 $vHeel) -and (Test-Gemaakt $r2 $vKort)
            Check $okK "dode stukken eruit ($wat): clip gemaakt $(if (-not $okK) { Korte-Fout $r2 })"
            if (-not $okK) { continue }
            $dv = Duur-Van $vKort 'v:0'; $da = Duur-Van $vKort 'a:0'; $verw = $tlK + 12.8 - 3.5
            Check ([math]::Abs($dv - $verw) -lt 0.2 -and [math]::Abs($da - $verw) -lt 0.2) "dode stukken eruit ($wat): beeld $dv s en geluid $da s, verwacht $verw s"
            # Na de 1e knip loopt de korte clip 2 s voor, na de 2e 3,5 s. Vlak voor de knip is alles nog gelijk.
            $v0 = Beeld-Verschil (Lees-Beeld $vKort ($tlK + 2.0)) (Lees-Beeld $vHeel ($tlK + 2.0))
            $v1 = Beeld-Verschil (Lees-Beeld $vKort ($tlK + 4.0)) (Lees-Beeld $vHeel ($tlK + 6.0))
            $v1fout = Beeld-Verschil (Lees-Beeld $vKort ($tlK + 4.0)) (Lees-Beeld $vHeel ($tlK + 4.0))
            $v2 = Beeld-Verschil (Lees-Beeld $vKort ($tlK + 7.5)) (Lees-Beeld $vHeel ($tlK + 11.0))
            Check ($v0 -lt 3 -and $v1 -lt 3 -and $v2 -lt 3 -and $v1fout -gt 2 * $v1 + 2) "dode stukken eruit ($wat): het beeld springt over de stiltes heen (verschil met het juiste beeld $v0, $v1, $v2; met het oude beeld $v1fout)"
            if ($beeldMap -and $metTeaser) { Copy-Item -LiteralPath $vKort -Destination (Join-Path $beeldMap 'knip-kort.mp4') -Force }
        }
    }

    "== Opnieuw maken: langer uit de hele opname (proef, er wordt geen clip gemaakt)"
    # Een opname van 200 s, met daaruit een AI-clip van 30 tot 75 s. Praten van 20 tot 160 s, lachen op 53 en 80 s.
    $lroot = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-test-langer'
    Remove-Item -Recurse -Force $lroot -ErrorAction SilentlyContinue
    $lVid = Join-Path $lroot 'Videos'; $lAi = Join-Path $lVid 'AI-clips'; $lData = Join-Path $lVid 'Hele streams'; $lSoc = Join-Path (Join-Path $lroot 'Desktop') 'Clips voor socials'
    $lCfg = Join-Path (Join-Path $lroot 'AppData') 'Kliplab'; $lOpn = Join-Path (Join-Path $lData 'Hulp') 'opnieuw'; $lKnip = Join-Path $lData 'Knippen'
    foreach ($d in @($lAi, $lSoc, $lCfg, $lOpn, $lKnip)) { New-Item -ItemType Directory -Force $d | Out-Null }
    [IO.File]::WriteAllText((Join-Path $lSoc 'verwerkt.txt'), '')
    (([pscustomobject]@{ OpnameMap = $lVid; AiMap = $lAi; SocialsMap = $lSoc; DataMap = $lData; ClipStijl = 'chaos' }) | ConvertTo-Json) | Set-Content -LiteralPath (Join-Path $lCfg 'instellingen.json') -Encoding UTF8
    $lStream = '2026-12-02 21-00-00'; $lNaam = 'Kliplab ' + $lStream + ' moment 01'
    $lGroot = Join-Path $lVid ($lStream + '.mp4'); $lClip = Join-Path $lAi ($lNaam + '.mp4')
    $lGeluid = "aevalsrc='0.5*(sin(2*PI*420*t)+0.5*sin(2*PI*840*t)+0.33*sin(2*PI*1260*t))*(between(t,53,56)+between(t,80,83))*lt(mod(t,0.2),0.1)+0.05*(sin(2*PI*220*t)+0.6*sin(2*PI*440*t)+0.4*sin(2*PI*660*t))*lt(mod(t,3),2.4)*between(t,20,160)+0.002*(random(0)-0.5)':s=48000"
    $null = Invoke-Native $ff @('-v', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc2=size=640x360:rate=10', '-f', 'lavfi', '-i', $lGeluid, '-t', '200', '-c:v', 'libx264', '-preset', 'ultrafast', '-g', '10', '-c:a', 'aac', $lGroot)
    $null = Invoke-Native $ff @('-v', 'error', '-y', '-ss', '30', '-i', $lGroot, '-t', '45', '-c:v', 'libx264', '-preset', 'ultrafast', '-c:a', 'aac', $lClip)
    foreach ($x in $lGroot, $lClip) { (Get-Item -LiteralPath $x).LastWriteTime = (Get-Date).AddMinutes(-30) }
    [IO.File]::WriteAllText((Join-Path $lKnip ($lStream + '.gedaan.txt')), ('30.0;45.0;' + $lNaam + '.mp4;lachen of gillen;22.0;27.0;0.5' + "`r`n"))
    [IO.File]::WriteAllText((Join-Path $lSoc ($lNaam + ' - info.json')), '{"duur":15.5,"stijl":"chaos","hook":"Dit is de hook","hooksoort":"schok","opmaak":"heel","score":89,"teaser":true,"pro":false}')
    $lProef = {
        param([string[]]$regels, [string]$keuze = 'wens')
        [IO.File]::WriteAllLines((Join-Path $lOpn ($lNaam + '.txt')), [string[]](@('telefoon', ('keuze=' + $keuze), 'ronde=1') + $regels))
        $env:KLIPLAB_TESTROOT = $lroot
        try { $u = (Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy, '-Proef')).Out } finally { $env:KLIPLAB_TESTROOT = $kroot }
        # "(eerst het hoogtepunt (24.8 tot 26.8 s), dan 15 tot 38 s, 25 s, webcam..."
        $m = [regex]::Match($u, '([\d.]+) tot ([\d.]+) s, (\d+) s, ')
        return @{ Uit = $u; Lang = [double]::Parse('0' + $m.Groups[2].Value, [Globalization.CultureInfo]::InvariantCulture) - [double]::Parse('0' + $m.Groups[1].Value, [Globalization.CultureInfo]::InvariantCulture); Duur = [int]('0' + $m.Groups[3].Value) }
    }
    $lBron = Join-Path (Join-Path (Join-Path $lData 'Hulp') 'langer') ($lNaam + '.mp4')
    $l1 = & $lProef @('wens=lengte:2')
    Check ($l1.Duur -ge 22 -and $l1.Duur -le 40 -and (Test-Path -LiteralPath $lBron) -and $l1.Uit -match 'Groter stuk uit de hele opname' -and $l1.Uit -match 'stijl chaos' -and $l1.Uit -match 'Dit is de hook') "langer: van 16 naar $($l1.Duur) s, uit de hele opname, zelfde stijl en hook"
    if ($l1.Duur -lt 22) { ($l1.Uit -split "`n") | % { "     $_" } }
    # Nu met wat er gezegd wordt: van 46 tot 79 s gaat het over de kerstboom, ervoor en erna over het spel. "Langer" volgt dat gesprek.
    $lInv = [Globalization.CultureInfo]::InvariantCulture
    $lVanaf = [double]::Parse((([IO.File]::ReadAllText(($lBron -replace '\.mp4$', '.txt'))) -split ';')[0], $lInv)
    $lZinnen = @(@(36, 'Pak je wapen, de vijand komt eraan.'), @(39, 'Mijn munitie is op.'), @(42, 'Schiet dan met het andere wapen.'), @(46.5, 'De kerstboom is omgevallen.'), @(50, 'Wie heeft de kerstboom omgegooid?'), @(56.5, 'De kat zat bovenin de boom.'),
        @(60, 'Alle ballen van de kerstboom zijn kapot.'), @(65, 'Moeten we dan een nieuwe kerstboom kopen?'), @(70, 'Ja, een boom zonder kat.'), @(75, 'Dus volgend jaar geen kerstboom meer.'), @(84, 'De vijand schiet weer met granaten!'), @(88, 'Ren naar de helikopter!'), @(92, 'De soldaat heeft een zwaar wapen.'))
    $lW = @(foreach ($z in $lZinnen) { $i = 0; foreach ($w in ($z[1] -split ' ')) { $s0 = $z[0] - $lVanaf + 0.45 * $i; [ordered]@{ w = $w; s = [Math]::Round($s0, 2); e = [Math]::Round($s0 + 0.4, 2); p = 0.9 }; $i++ } })
    $lWoorden = Join-Path $lroot 'woorden.json'
    [IO.File]::WriteAllText($lWoorden, (ConvertTo-Json @($lW | ForEach-Object { [pscustomobject]$_ })))
    $env:KLIPLAB_TEST_WOORDEN = $lWoorden
    try {
        $l5 = & $lProef @('wens=lengte:2')
        Check ($l5.Lang -ge 28 -and $l5.Lang -le 36 -and $l5.Uit -match 'over: [^)]*kerstboom[^)]*\) staat er nu van begin tot eind op') "langer volgt het gesprek: het stuk is nu $($l5.Lang) s, van de eerste tot de laatste zin over de kerstboom"
        if ($l5.Lang -lt 28 -or $l5.Lang -gt 36) { ($l5.Uit -split "`n") | % { "     $_" } }
        $l6 = & $lProef @('wens=denkna:2') 'opnieuw'
        Check ($l6.Uit -match 'Nagedacht: ' -and $l6.Uit -notmatch 'stijl chaos' -and $l6.Lang -ge 8) "saai filmpje: zelf nagedacht en een andere stijl (het stuk is nu $($l6.Lang) s)"
        if ($l6.Uit -notmatch 'Nagedacht: ' -or $l6.Uit -match 'stijl chaos') { ($l6.Uit -split "`n") | % { "     $_" } }
    } finally { $env:KLIPLAB_TEST_WOORDEN = $null }
    $l2 = & $lProef @('wens=lengte:2', 'tijd=duur:50')
    Check ($l2.Duur -ge 46 -and $l2.Duur -le 54) "50 seconden gevraagd: $($l2.Duur) s (langer dan de AI-clip van 45 s)"
    $l3 = & $lProef @('wens=begin:-2', 'tijd=voor:-3')
    Check ($l3.Lang -ge 8 -and $l3.Lang -le 11 -and $l3.Uit -notmatch 'Groter stuk') "eerste 3 seconden eraf: het stuk is nu $($l3.Lang) s"
    Remove-Item -LiteralPath $lGroot, $lBron -Force
    $l4 = & $lProef @('wens=lengte:2', 'tijd=duur:55')
    Check ($l4.Duur -gt 25 -and $l4.Duur -le 48) "de hele opname is weg: zo lang als de AI-clip toelaat ($($l4.Duur) s), zonder fout"
    Remove-Item -Recurse -Force $lroot -ErrorAction SilentlyContinue

    "== Professionele clipper, echte clip van begin tot eind (stilte van 3,5 s met stilstaand beeld gaat eruit)"
    $proot = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-test-knip'
    Remove-Item -Recurse -Force $proot -ErrorAction SilentlyContinue
    $pVideos = Join-Path $proot 'Videos'; $pAi = Join-Path $pVideos 'AI-clips'; $pSoc = Join-Path (Join-Path $proot 'Desktop') 'Clips voor socials'
    $pCfg = Join-Path (Join-Path $proot 'AppData') 'Kliplab'; $pHulp = Join-Path (Join-Path $pVideos 'Hele streams') 'Hulp'
    foreach ($d in @($pAi, $pSoc, $pCfg, $pHulp, (Join-Path (Join-Path $pVideos 'Hele streams') 'Knippen'))) { New-Item -ItemType Directory -Force $d | Out-Null }
    [IO.File]::WriteAllText((Join-Path $pSoc 'verwerkt.txt'), '')
    # Instellingen van deze test. $stijl leeg = clipstijl op automatisch (per game), anders een vaste stijl.
    function Zet-PInst([string]$stijl) {
        $o = [ordered]@{ Kanaal = 'testkanaal'; Games = @('GTA 6'); OpnameMap = $pVideos; AiMap = $pAi; SocialsMap = $pSoc; DataMap = (Join-Path $pVideos 'Hele streams') }
        if ($stijl) { $o['ClipStijl'] = $stijl }
        (([pscustomobject]$o) | ConvertTo-Json) | Set-Content -LiteralPath (Join-Path $pCfg 'instellingen.json') -Encoding UTF8
    }
    Zet-PInst ''; Zet-Opening $pCfg 'hoogtepunt'
    # Praten van 2 tot 16 s, dan 3,5 s niets (beeld staat stil), praten vanaf 19,5 s en een lach van 22 tot 25 s.
    # Het verhaal begint niet op elk systeem op dezelfde tijd (gezien: 13,0 s op Linux en 14,2 s op Windows), daarom
    # rekent deze test met verschillen tussen tijden en niet met vaste tijden.
    $pGeluid = "aevalsrc='0.5*(sin(2*PI*420*t)+0.5*sin(2*PI*840*t)+0.33*sin(2*PI*1260*t))*between(t,22,25)*lt(mod(t,0.2),0.1)+0.05*(sin(2*PI*220*t)+0.6*sin(2*PI*440*t)+0.4*sin(2*PI*660*t))*lt(mod(t,1.2),0.8)*(between(t,2,16)+between(t,19.5,30))+0.002*(random(0)-0.5)':s=16000:d=30"
    $pNaam = 'Kliplab 2026-12-02 21-00-00 moment 01'
    $pClip = Join-Path $pAi ($pNaam + '.mp4')
    $null = Invoke-Native $ff @('-v', 'error', '-y', '-f', 'lavfi', '-i', 'color=c=0x223344:size=1920x1080:rate=30', '-f', 'lavfi', '-i', $pGeluid, '-t', '30', '-vf', $beeld, '-c:v', 'libx264', '-preset', 'ultrafast', '-c:a', 'aac', $pClip)
    (Get-Item -LiteralPath $pClip).LastWriteTime = (Get-Date).AddMinutes(-10)
    $pWoorden = Join-Path $proot 'woorden.json'
    [IO.File]::WriteAllText($pWoorden, '[{"w":"Kijk","s":15.0,"e":15.4,"p":0.9},{"w":"daar","s":15.5,"e":15.9,"p":0.9},{"w":"Wat","s":20.0,"e":20.4,"p":0.9},{"w":"Help!","s":20.5,"e":20.9,"p":0.9}]')
    $env:KLIPLAB_TESTROOT = $proot; $env:KLIPLAB_TEST_WOORDEN = $pWoorden
    $pMp4 = Join-Path $pSoc ($pNaam + ' - staand.mp4')
    $pProef0 = ''; $pProef1 = ''; $pNietsGemaakt = $false
    try {
        # Game van de stream (Hulp\game-per-stream.json, sinds 1.13.1). Zonder Claude en zonder eigen titel is de game van
        # een clip onbekend; kent Kliplab de game van de stream, dan telt die, ook voor de clipstijl. Eerst twee keer
        # een proef (er wordt niets gemaakt) met de stijl op automatisch: zonder game Reactie, met GTA 6 Chaos.
        $pProefArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy, '-Proef')
        $pProef0 = (Invoke-Native $shell $pProefArgs).Out
        [IO.File]::WriteAllText((Join-Path $pHulp 'game-per-stream.json'), '{"games":{"2026-12-02 21-00-00":"GTA 6"},"gevraagd":{}}')
        $pProef1 = (Invoke-Native $shell $pProefArgs).Out
        $pNietsGemaakt = -not (Test-Path -LiteralPath $pMp4)
        # Daarna echt maken, met de vaste stijl Reactie (de controles hieronder gaan over die stijl).
        Zet-PInst 'reactie'
        $pUit = (Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy)).Out
    }
    finally { $env:KLIPLAB_TESTROOT = $kroot; Remove-Item Env:KLIPLAB_TEST_WOORDEN -ErrorAction SilentlyContinue }
    ($pUit -split "`n") | Where-Object { $_.Trim() } | % { "     $_" }
    # Heeft deze pc onnxruntime, dan ziet Kliplab dat er in dit testbeeld niemand achter de webcam zit. Dan telt de webcam
    # niet mee en past Chaos. Zonder onnxruntime (GitHub) weet Kliplab dat niet, en blijft het Reactie.
    $pStijl0 = $(if ($pProef0 -match 'niemand achter') { 'chaos' } else { 'reactie' })
    Check ($pProef0 -match ('Zou maken: [^\r\n]*, stijl ' + $pStijl0 + ', ') -and $pNietsGemaakt) ('proef zonder game: stijl ' + $pStijl0 + ', en er is niets gemaakt')
    Check ($pProef1 -match 'Zou maken: [^\r\n]*, stijl chaos, ') 'game van de stream bekend (GTA 6): de clip krijgt de stijl van die game (Chaos)'
    $pInfo = $null; try { $pInfo = Get-Content -LiteralPath (Join-Path $pSoc ($pNaam + ' - info.json')) -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
    Check ((Test-Path -LiteralPath $pMp4) -and $pInfo) 'clip met een dode stilte: gemaakt, met info'
    $pTekst = ''; try { $pTekst = [IO.File]::ReadAllText((Join-Path $pSoc ($pNaam + ' - tekst.txt'))) } catch { }
    # Zonder Claude en zonder titel in AI-clips: een zin uit de clip als titel (was: "Weer een moment uit de stream!").
    $pRegel = (@($pTekst -split "`r?`n"))[0]
    Check ($pRegel -match '^"Wat HELP!" ' -and $pRegel -notmatch 'Weer een moment') "eigen titel uit wat er gezegd wordt: $pRegel"
    Check ($pInfo -and [string]$pInfo.hook -and [string]$pInfo.hook -notmatch '"|(?i)help' -and [string]$pInfo.hooksoort -in 'vraag', 'schok', 'uitspraak', 'herkenning') "hooktekst zonder Claude: geen citaat uit de ondertitels, maar een zin bij het moment ($($pInfo.hook))"
    # Zelfde regel als de Clip-poster: de game staat als hashtag in de tekst (anders blijft de clip bij Overgeslagen).
    Check ([string]$pInfo.gamebron -eq 'stream') 'info.json: Kliplab vulde de game zelf in (dan mag jouw keuze voor de stream hem vervangen)'
    Check ($pInfo -and [string]$pInfo.game -eq 'GTA 6' -and $pTekst -match '(?i)#gta6\b') "game van de stream staat in info.json en als hashtag in de tekst ($((@($pTekst.Trim() -split "`r?`n"))[-1]))"
    # Het geluid in blokjes van een halve seconde: de langste reeks blokjes achter elkaar die stil zijn (onder de
    # -40 dB). De laatste seconde telt niet mee (daar loopt het geluid af). -1 = niet te meten.
    function Stilste-Reeks([string]$video) {
        $r = Invoke-Native $ff @('-v', 'error', '-i', $video, '-vn', '-af', 'aresample=48000,asetnsamples=n=24000:p=0,astats=metadata=1:reset=1,ametadata=print:key=lavfi.astats.Overall.RMS_level:file=-', '-f', 'null', '-')
        $db = @([regex]::Matches(([string]$r.Out + [string]$r.Err), 'RMS_level=(-?[\d.]+|-inf)') | ForEach-Object { if ($_.Groups[1].Value -eq '-inf') { -200.0 } else { [double]::Parse($_.Groups[1].Value, [Globalization.CultureInfo]::InvariantCulture) } })
        if ($db.Count -lt 6) { return -1 }
        $langst = 0; $nu = 0
        for ($bi = 0; $bi -lt $db.Count - 2; $bi++) { if ($db[$bi] -lt -40) { $nu++; if ($nu -gt $langst) { $langst = $nu } } else { $nu = 0 } }
        return $langst
    }
    if ($pInfo) {
        Check ([double]$pInfo.geknipt -ge 2.5 -and [double]$pInfo.geknipt -le 2.9 -and (@($pInfo.edits) -contains 'stiltes geknipt')) "de stilte is eruit geknipt ($($pInfo.geknipt) s van de 3,5; aan beide kanten blijft 0,4 s staan)"
        Check ((@($pInfo.edits) -contains 'kernwoorden') -and [string]$pInfo.stijl -eq 'reactie') 'kernwoorden gebruikt (stijl reactie)'
        $pd = 0.0; [void][double]::TryParse(((Invoke-Native $fp @('-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', $pMp4)).Out).Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$pd)
        Check ([math]::Abs($pd - [double]$pInfo.duur) -lt 0.35 -and $pd -ge 15 -and $pd -le 30) "het gesprek ervoor loopt door, dus de clip neemt de aanleiding mee: $pd s (info: $($pInfo.duur) s; tot 1.26 was dat 13,9 s)"
        $pAss = [IO.File]::ReadAllText((Join-Path (Join-Path $pHulp 'staand-bezig') 'onder.ass'))
        # Tussen "Kijk" (15,0 s) en "Wat" (20,0 s) zat 5 s; daar is de stilte uit, dus nu 5 s min wat er geknipt is.
        function Ass-Begin([string]$ass, [string]$woord) {
            $mm = [regex]::Match($ass, 'Dialogue: \d,(\d+):(\d\d):(\d\d\.\d\d),[^\r\n]*\}' + $woord)
            if (-not $mm.Success) { return -1.0 }
            return [double]$mm.Groups[2].Value * 60 + [double]::Parse($mm.Groups[3].Value, [Globalization.CultureInfo]::InvariantCulture)
        }
        $tKijk = Ass-Begin $pAss 'Kijk'; $tWat = Ass-Begin $pAss 'Wat'
        Check ($tKijk -ge 2.5 -and $tKijk -le 14 -and [math]::Abs(($tWat - $tKijk) - (5.0 - [double]$pInfo.geknipt)) -le 0.11) "ondertitels schuiven mee: `"Kijk`" op $tKijk s en `"Wat`" op $tWat s (zonder knippen 5 s later, nu $([math]::Round($tWat - $tKijk, 2)) s)"
        Check ($pAss -match '\{\\c&H4040FF&\\fscx140\\fscy140[^}]*\}Help!') 'het kernwoord "Help!" staat groot en rood in de ondertitels'
        # Het geluid: na het knippen blijft er 0,8 s pauze over, dus hoogstens 1 blokje van een halve seconde is nog stil.
        # Zonder knippen zijn dat er minstens 4 achter elkaar (zie de test met het vinkje uit, hieronder).
        $reeksKort = Stilste-Reeks $pMp4
        Check ($reeksKort -ge 0 -and $reeksKort -le 1) "geen stilte van een seconde of langer meer in de clip (langste stille stuk: $reeksKort blokjes van 0,5 s)"
    }

    "== Hetzelfde filmpje met het vinkje 'Dode stukken eruit' uit (StiltesKnippen = false): er wordt niets geknipt"
    $uroot = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-test-knip-uit'
    Remove-Item -Recurse -Force $uroot -ErrorAction SilentlyContinue
    $uVideos = Join-Path $uroot 'Videos'; $uAi = Join-Path $uVideos 'AI-clips'; $uSoc = Join-Path (Join-Path $uroot 'Desktop') 'Clips voor socials'
    $uCfg = Join-Path (Join-Path $uroot 'AppData') 'Kliplab'
    foreach ($d in @($uAi, $uSoc, $uCfg, (Join-Path (Join-Path $uVideos 'Hele streams') 'Hulp'), (Join-Path (Join-Path $uVideos 'Hele streams') 'Knippen'))) { New-Item -ItemType Directory -Force $d | Out-Null }
    [IO.File]::WriteAllText((Join-Path $uSoc 'verwerkt.txt'), '')
    (([pscustomobject]@{ Kanaal = 'testkanaal'; Games = @('GTA 6'); ClipStijl = 'reactie'; Opmaak = 'gesplitst'; StiltesKnippen = $false; OpnameMap = $uVideos; AiMap = $uAi; SocialsMap = $uSoc; DataMap = (Join-Path $uVideos 'Hele streams') }) | ConvertTo-Json) | Set-Content -LiteralPath (Join-Path $uCfg 'instellingen.json') -Encoding UTF8
    Zet-Opening $uCfg 'hoogtepunt'
    $uClip = Join-Path $uAi ($pNaam + '.mp4')
    Copy-Item -LiteralPath $pClip -Destination $uClip
    (Get-Item -LiteralPath $uClip).LastWriteTime = (Get-Date).AddMinutes(-10)
    $env:KLIPLAB_TESTROOT = $uroot; $env:KLIPLAB_TEST_WOORDEN = $pWoorden
    try { $uUit = (Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy)).Out }
    finally { $env:KLIPLAB_TESTROOT = $kroot; Remove-Item Env:KLIPLAB_TEST_WOORDEN -ErrorAction SilentlyContinue }
    $uMp4 = Join-Path $uSoc ($pNaam + ' - staand.mp4')
    $uInfo = $null; try { $uInfo = Get-Content -LiteralPath (Join-Path $uSoc ($pNaam + ' - info.json')) -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
    Check ((Test-Path -LiteralPath $uMp4) -and $uInfo) 'vinkje uit: clip gemaakt, met info'
    if ($uInfo -and $pInfo) {
        $ud = 0.0; [void][double]::TryParse(((Invoke-Native $fp @('-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', $uMp4)).Out).Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$ud)
        Check ([double]$uInfo.geknipt -eq 0 -and (@($uInfo.edits) -notcontains 'stiltes geknipt')) "vinkje uit: niets geknipt (geknipt $($uInfo.geknipt) s)"
        Check ([math]::Abs($ud - ($pd + [double]$pInfo.geknipt)) -lt 0.4) "vinkje uit: de clip is $ud s, even lang als de geknipte clip ($pd s) plus wat daar geknipt was ($($pInfo.geknipt) s)"
        $reeksLang = Stilste-Reeks $uMp4
        Check ($reeksLang -ge 4) "vinkje uit: de stilte zit er nog in (langste stille stuk: $reeksLang blokjes van 0,5 s, met knippen $reeksKort)"
    }
    "== Clip van je spraakcommando: de staande versie houdt de hele 30 seconden (minstens 25)"
    $vNaam = 'Kliplab 2026-12-02 21-00-00 moment 51'; $vClip = Join-Path $uAi ($vNaam + '.mp4')
    Copy-Item -LiteralPath $pClip -Destination $vClip; (Get-Item -LiteralPath $vClip).LastWriteTime = (Get-Date).AddMinutes(-10)
    $vMap = Join-Path (Join-Path (Join-Path $uVideos 'Hele streams') 'Hulp') 'Spraak'; New-Item -ItemType Directory -Force $vMap | Out-Null
    [IO.File]::WriteAllText((Join-Path $vMap 'momenten.txt'), ('600.0;30.0;' + $vNaam + ".mp4;spraakcommando;10.0;28.0;1.000`r`n"))
    $env:KLIPLAB_TESTROOT = $uroot; $env:KLIPLAB_TEST_WOORDEN = $pWoorden
    try { $vUit = (Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy)).Out }
    finally { $env:KLIPLAB_TESTROOT = $kroot; Remove-Item Env:KLIPLAB_TEST_WOORDEN -ErrorAction SilentlyContinue }
    $vInfo = Load-Json (Join-Path $uSoc ($vNaam + ' - info.json')) $null
    Check ($vInfo -and (Test-Path -LiteralPath (Join-Path $uSoc ($vNaam + ' - staand.mp4'))) -and [double]$vInfo.duur -ge 24.5 -and [double]$vInfo.duur -le 32) "spraakcommando: staande clip gemaakt, $($vInfo.duur) s (dezelfde beelden gewoon gevonden: $($uInfo.duur) s)"
    "== Pro-bewerking: dezelfde clip met een briefje 'pro' (knop Pro-bewerking) opnieuw gemaakt"
    # In de map van de test hierboven (vinkje 'Dode stukken eruit' uit): Pro zet alles van Viraal toch aan.
    $uOpn = Join-Path (Join-Path (Join-Path $uVideos 'Hele streams') 'Hulp') 'opnieuw'
    New-Item -ItemType Directory -Force $uOpn | Out-Null
    Set-Content -LiteralPath (Join-Path $uOpn ($pNaam + '.txt')) -Value @('pro', '2026-12-16 14:00') -Encoding ASCII
    $env:KLIPLAB_TESTROOT = $uroot; $env:KLIPLAB_TEST_WOORDEN = $pWoorden
    try { $proUit = (Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy)).Out }
    finally { $env:KLIPLAB_TESTROOT = $kroot; Remove-Item Env:KLIPLAB_TEST_WOORDEN -ErrorAction SilentlyContinue }
    ($proUit -split "`n") | Where-Object { $_.Trim() } | % { "     $_" }
    $proInfo = $null; try { $proInfo = Get-Content -LiteralPath (Join-Path $uSoc ($pNaam + ' - info.json')) -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
    $proOud = @(Get-ChildItem -LiteralPath (Join-Path $uSoc '_Oude versies') -Recurse -File -Filter '*staand.mp4' -ErrorAction SilentlyContinue).Count
    Check ($proUit -match 'Pro-bewerking voor' -and $proInfo -and $proInfo.pro -eq $true -and -not (Test-Path -LiteralPath (Join-Path $uOpn ($pNaam + '.txt'))) -and $proOud -ge 1) "Pro: clip opnieuw gemaakt, briefje weg, oude versie bewaard ($proOud in _Oude versies)"
    if ($proInfo -and $pInfo) {
        $pe = @($proInfo.edits)
        # Met webcam is de clou een reactie: de webcam zoomt in, het spel staat niet stil (geen freeze).
        Check (($pe -contains 'webcam-zoom') -and -not ($pe -contains 'freeze') -and ($pe -contains 'voortgangsbalk') -and ($pe -contains 'zoom-wissel') -and ($pe -contains 'pops') -and ($pe -contains 'stiltes geknipt') -and ($pe -contains 'zoom')) "Pro: alle bewerkingen gedaan, ook de uitgezette 'Dode stukken eruit'; webcam-zoom in plaats van freeze ($($pe -join ', '))"
        $prod = 0.0; [void][double]::TryParse(((Invoke-Native $fp @('-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', $uMp4)).Out).Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$prod)
        Check ([math]::Abs($prod - $pd) -lt 0.4 -and [math]::Abs($prod - [double]$proInfo.duur) -lt 0.35) "Pro: de clip is $prod s, even lang als de geknipte clip ($pd s): geen freeze erbij"
        # De voortgangsbalk (geel bij Reactie) onder het spelbeeld: aan het eind vol.
        function Tel-Pro([double]$t, [int]$y1, [int]$y2, [scriptblock]$kleur) {
            $raw = Join-Path $kroot 'pro.rgb'
            $null = Invoke-Native $ff @('-v', 'error', '-y', '-ss', $t.ToString([Globalization.CultureInfo]::InvariantCulture), '-i', $uMp4, '-frames:v', '1', '-vf', 'scale=108:192', '-f', 'rawvideo', '-pix_fmt', 'rgb24', $raw)
            $px = [IO.File]::ReadAllBytes($raw); $n = 0
            for ($y = $y1; $y -le $y2; $y++) { for ($x = 0; $x -lt 108; $x++) { $i = ($y * 108 + $x) * 3; if (& $kleur $px[$i] $px[$i + 1] $px[$i + 2]) { $n++ } } }
            return $n
        }
        $by = [int][Math]::Floor(1648 / 10.0)
        $geelP = { param($r, $g, $b) $r -gt 200 -and $g -gt 200 -and $b -lt 90 }
        $nBegin = Tel-Pro 0.3 ($by - 1) ($by + 2) $geelP; $nEind = Tel-Pro ($prod - 0.3) ($by - 1) ($by + 2) $geelP
        Check ($nEind -ge 80 -and $nBegin -le 15) "Pro: voortgangsbalk loopt vol (begin $nBegin, eind $nEind gele puntjes)"
    }
    "== TikTok-versie: zelfde clip met een nieuwe hooktekst en titel, de gewone clip blijft zoals hij is (echte clipmaker)"
    $ttHulp = Join-Path (Join-Path (Join-Path (Join-Path $uVideos 'Hele streams') 'Hulp') 'tiktok') 'maken'; New-Item -ItemType Directory -Force $ttHulp | Out-Null
    $ttOudTekst = [IO.File]::ReadAllText((Join-Path $uSoc ($pNaam + ' - tekst.txt'))); $ttOudTijd = (Get-Item -LiteralPath $uMp4).LastWriteTimeUtc
    $ttOudTitel = @($ttOudTekst -split "`n")[0].Trim()
    [IO.File]::WriteAllText((Join-Path $ttHulp ($pNaam + '.txt')), $ttOudTitel); [IO.File]::WriteAllText((Join-Path $ttHulp 'Kliplab 2020-01-01 10-00-00 moment 01.txt'), 'weg')
    $env:KLIPLAB_TESTROOT = $uroot; $env:KLIPLAB_TEST_WOORDEN = $pWoorden
    try { $tvUit = (Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy)).Out }
    finally { $env:KLIPLAB_TESTROOT = $kroot; Remove-Item Env:KLIPLAB_TEST_WOORDEN -ErrorAction SilentlyContinue }
    ($tvUit -split "`n") | Where-Object { $_.Trim() } | % { "     $_" }
    $tvBasis = Join-Path (Split-Path $ttHulp -Parent) $pNaam
    $tvInfo = $null; try { $tvInfo = Get-Content -LiteralPath ($tvBasis + ' - info.json') -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
    $tvTitel = ''; try { $tvTitel = @([IO.File]::ReadAllText($tvBasis + ' - tekst.txt') -split "`n")[0].Trim() } catch { }
    Check ((Test-Path -LiteralPath ($tvBasis + ' - tiktok.mp4')) -and (Test-Path -LiteralPath ($tvBasis + ' - gezegd.txt')) -and @(Get-ChildItem -LiteralPath $ttHulp).Count -eq 0) 'TikTok-versie gemaakt, briefjes weg'
    Check ($tvInfo -and $tvInfo.hook -and $tvInfo.hook -ne $proInfo.hook -and $tvInfo.stijl -eq $proInfo.stijl) "nieuwe hooktekst, zelfde stijl ('$($proInfo.hook)' werd '$($tvInfo.hook)')"
    Check ($tvTitel -and $tvTitel -ne $ttOudTitel) "nieuwe titel ('$ttOudTitel' werd '$tvTitel')"
    Check ([IO.File]::ReadAllText((Join-Path $uSoc ($pNaam + ' - tekst.txt'))) -ceq $ttOudTekst -and (Get-Item -LiteralPath $uMp4).LastWriteTimeUtc -eq $ttOudTijd) 'de gewone clip en zijn tekst zijn niet veranderd'
    Check (Test-Path -LiteralPath (Join-Path (Split-Path $ttHulp -Parent) 'Kliplab 2020-01-01 10-00-00 moment 01 - niet.txt')) 'origineel weg: dat onthoudt hij, en hij blijft het niet proberen'
    "== Clips keuren op je telefoon: Effecten minder, Hook wisselen en twee keer Opnieuw maken (echte clipmaker)"
    function Telefoon-Ronde([string]$keuze, [int]$ronde) {
        [IO.File]::WriteAllLines((Join-Path $uOpn ($pNaam + '.txt')), [string[]]@('telefoon', ('keuze=' + $keuze), ('ronde=' + $ronde)))
        $env:KLIPLAB_TESTROOT = $uroot; $env:KLIPLAB_TEST_WOORDEN = $pWoorden
        try { $uit = (Invoke-Native $shell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $ff, '-Ffprobe', $fp, '-Python', $pyNumpy)).Out }
        finally { $env:KLIPLAB_TESTROOT = $kroot; Remove-Item Env:KLIPLAB_TEST_WOORDEN -ErrorAction SilentlyContinue }
        $i = $null; try { $i = Get-Content -LiteralPath (Join-Path $uSoc ($pNaam + ' - info.json')) -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
        return [pscustomobject]@{ Uit = $uit; Info = $i; Briefje = (Test-Path -LiteralPath (Join-Path $uOpn ($pNaam + '.txt'))) }
    }
    $effect = @('zoom', 'slow motion', 'bas', 'woesj', 'schok', 'pro', 'freeze', 'zoom-wissel')
    $r1 = Telefoon-Ronde 'rustig' 1
    $e1 = @($r1.Info.edits)
    Check ($r1.Info -and -not $r1.Briefje -and $r1.Info.rustig -eq $true -and $r1.Info.pro -eq $false -and $r1.Info.telefoon -eq 'rustig' -and $r1.Info.stijl -eq $proInfo.stijl -and @($e1 | ? { $effect -contains $_ }).Count -eq 0 -and $r1.Uit -match 'Vanaf de telefoon: minder effecten') "Effecten minder: zelfde stijl ($($r1.Info.stijl)), geen effecten meer ($($e1 -join ', '))"
    $r2 = Telefoon-Ronde 'hook' 2
    Check ($r2.Info -and -not $r2.Briefje -and $r2.Info.hook -and $r2.Info.hook -ne $r1.Info.hook -and $r2.Info.stijl -eq $r1.Info.stijl -and $r2.Info.rustig -eq $true -and $r2.Info.ronde -eq 2) "Hook wisselen: andere hooktekst ('$($r1.Info.hook)' -> '$($r2.Info.hook)'), zelfde stijl, effecten blijven minder"
    $r3 = Telefoon-Ronde 'opnieuw' 3
    Check ($r3.Info -and $r3.Info.stijl -ne $r2.Info.stijl -and $r3.Info.hook -ne $r2.Info.hook -and $r3.Info.rustig -eq $false) "Opnieuw maken: andere stijl ($($r2.Info.stijl) -> $($r3.Info.stijl)) en andere hook"
    $r4 = Telefoon-Ronde 'opnieuw' 4
    Check ($r4.Info -and $r4.Info.stijl -ne $r3.Info.stijl -and $r4.Info.hook -ne $r3.Info.hook -and (Test-Path -LiteralPath $uMp4)) "Opnieuw maken kan steeds weer: weer een andere versie ($($r3.Info.stijl) -> $($r4.Info.stijl))"
    # (Een tweede oude versie met dezelfde naam krijgt de tijd erachter: "... - staand (20261219-193000).mp4".)
    $oudeVersies = @(Get-ChildItem -LiteralPath (Join-Path $uSoc '_Oude versies') -Recurse -File -Filter ($pNaam + ' - staand*.mp4') -ErrorAction SilentlyContinue).Count
    Check ($oudeVersies -ge 5) "elke vorige versie blijft bewaard in _Oude versies ($oudeVersies versies van deze clip)"
}
Remove-Item Env:KLIPLAB_TESTROOT -ErrorAction SilentlyContinue

"=================== Een mislukte clip of opname houdt de rest niet tegen ==================="
# Eén kapotte clip (OBS of de pc viel uit) telde elke minuut als fout. Na 3 keer stopte het maken van ALLE clips, voorgoed,
# en dat stond alleen in het logboek. Hetzelfde bij een opname: mislukte er iets, dan kwamen er nooit clips uit.
. (Join-Path $repo 'Kliplab/app/storingen.ps1')
$soH = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-test-storing'
Remove-Item -Recurse -Force $soH -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force $soH | Out-Null
$soNu = [datetime]'2026-12-28 12:00'; $soBestand = Join-Path $soH 'clip.mp4'; [IO.File]::WriteAllText($soBestand, 'x')
Check (@(Storing-Nu $soH $soNu).Count -eq 0 -and (Storing-Melding @()) -eq '') 'geen storingen: niets te melden'
Storing-Zet $soH 'staand' 'Kliplab kan nu geen clips maken. Melding: C:\Users\Jan Smit\Videos\x.mp4: fout.' '' $soNu
Storing-Zet $soH 'clip:a' 'Clip a lukt niet.' $soBestand $soNu
$soL = @(Storing-Nu $soH $soNu); $soM = Storing-Melding $soL
Check ($soL.Count -eq 2 -and $soM -match 'Clip a lukt niet' -and $soM -match 'x\.mp4: fout' -and $soM -notmatch 'Jan Smit|Users') "twee storingen, in een melding zonder mappen van de pc ($soM)"
Storing-Gemeld $soH $soL
Storing-Zet $soH 'clip:a' 'Clip a lukt nog steeds niet.' $soBestand $soNu.AddHours(6)
$soA = @(Storing-Nu $soH $soNu.AddHours(6) | Where-Object { $_.Sleutel -eq 'clip:a' })[0]
Check ((Storing-Melding @(Storing-Nu $soH $soNu)) -eq '' -and $soA.Sinds -eq '2026-12-28 12:00' -and $soA.Laatst -eq '2026-12-28 18:00') 'dezelfde storing wordt maar een keer gemeld'
Check (@(Storing-Nu $soH $soNu.AddDays(7)).Count -eq 1 -and @(Storing-Nu $soH $soNu.AddDays(9)).Count -eq 0) 'een storing die zich niet herhaalt verdwijnt na 7 dagen'
Remove-Item -LiteralPath $soBestand -Force; Storing-Opruimen $soH $soNu
Check (@(Storing-Lees $soH).Count -eq 1) 'bestand weggegooid: storing ook weg'
Storing-Weg $soH 'staand'; Check (@(Storing-Lees $soH).Count -eq 0) 'opgelost: storing weg'
[IO.File]::WriteAllText((Join-Path $soH 'storingen.json'), '{kapot'); Check (@(Storing-Nu $soH).Count -eq 0) 'kapot bestand: geen fout'
$soP = @{ a = @{ N = 2; Laatst = '2026-12-28 12:00' }; b = @{ N = 3; Laatst = '2026-12-28 12:00' } }
Poging-Bewaar $soH $soP; $soP = Poging-Lees $soH
Check ((Poging-MagNu $soP 'a' $soNu) -and (Poging-MagNu $soP 'nieuw' $soNu) -and -not (Poging-MagNu $soP 'b' $soNu.AddHours(5)) -and (Poging-MagNu $soP 'b' $soNu.AddHours(6))) 'na 3 keer mislukken: elke 6 uur een nieuwe poging'
$script:StoringRegels = @('Van clip X komt geen staande clip.'); $soC1 = @((Get-Checks @()) -match 'Van clip X komt').Count
$script:StoringRegels = @(); $soC2 = @((Get-Checks @()) -match 'Van clip X komt').Count
Check ($soC1 -eq 1 -and $soC2 -eq 0) 'Controle van de wachtrij noemt waar het maken op vastloopt'

if ($ffmpegCmd -and $ffprobeCmd) {
    $soFf = $ffmpegCmd.Source; $soFp = $ffprobeCmd.Source; $soShell = (Get-Process -Id $PID).Path
    $soRoot = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-test-kapot'; Remove-Item -Recurse -Force $soRoot -ErrorAction SilentlyContinue
    $soV = Join-Path $soRoot 'Videos'; $soF9 = Join-Path $soV 'F9-clips'; $soData = Join-Path $soV 'Hele streams'; $soHulp = Join-Path $soData 'Hulp'
    $soSoc = Join-Path (Join-Path $soRoot 'Desktop') 'Clips voor socials'; $soCfg = Join-Path (Join-Path $soRoot 'AppData') 'Kliplab'
    foreach ($d in $soF9, $soHulp, $soSoc, $soCfg) { New-Item -ItemType Directory -Force $d | Out-Null }
    [IO.File]::WriteAllText((Join-Path $soSoc 'verwerkt.txt'), '')
    [IO.File]::WriteAllText((Join-Path $soCfg 'instellingen.json'), '{"Kanaal":"testkanaal","Games":["GTA 6"],"BeeldKijken":false}')
    $soKapot = Join-Path $soF9 'Replay 2026-12-26 20-00-00.mp4'; $soGoed = Join-Path $soF9 'Replay 2026-12-27 20-00-00.mp4'
    [IO.File]::WriteAllBytes($soKapot, [byte[]](1..5000 | ForEach-Object { $_ % 251 }))
    $null = Invoke-Native $soFf @('-v', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc2=size=1280x720:rate=30:duration=12', '-f', 'lavfi', '-i', 'sine=frequency=300:duration=12', '-c:v', 'libx264', '-preset', 'ultrafast', '-c:a', 'aac', $soGoed)
    foreach ($p in $soKapot, $soGoed) { (Get-Item -LiteralPath $p).LastWriteTime = (Get-Date).AddMinutes(-10) }
    function Staand-Ronde {
        $env:KLIPLAB_TESTROOT = $soRoot
        try { return (Invoke-Native $soShell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $staand, '-Ffmpeg', $soFf, '-Ffprobe', $soFp)).Out } finally { Remove-Item Env:KLIPLAB_TESTROOT -ErrorAction SilentlyContinue }
    }
    $soUit = @(1..4 | ForEach-Object { Staand-Ronde })
    $soSt = @(Storing-Nu $soHulp)
    Check (Test-Path -LiteralPath (Join-Path $soSoc 'Kliplab 2026-12-27 20-00-00 - staand.mp4')) 'een kapotte clip houdt de andere clips niet tegen'
    Check ($soSt.Count -eq 1 -and $soSt[0].Tekst -match '2026-12-26 20-00-00.*niet te lezen.*andere clips gaan gewoon door.*map F9-clips') "en Kliplab zegt welke clip het is: $(@($soSt | ForEach-Object { $_.Tekst }) -join ' / ')"
    Check ($soUit[3] -match '1 clip\(s\) lukten 3 keer niet' -and $soUit[3] -notmatch 'bekijken') 'na 3 keer niet elke minuut opnieuw'
    # Kapotte clip weggegooid: de melding verdwijnt.
    Remove-Item -LiteralPath $soKapot -Force; $null = Staand-Ronde
    Check (@(Storing-Lees $soHulp).Count -eq 0 -and (Poging-Lees $soHulp).Count -eq 0) 'kapotte clip weggegooid: melding weg'
    # Gepauzeerd (3 verschillende clips achter elkaar): stil binnen het uur, daarna vanzelf weer een poging.
    Remove-Item -LiteralPath (Join-Path $soSoc 'Kliplab 2026-12-27 20-00-00 - staand.mp4') -Force; [IO.File]::WriteAllText((Join-Path $soSoc 'verwerkt.txt'), '')
    $soMis = Join-Path $soHulp 'staand-mislukt.txt'; [IO.File]::WriteAllText($soMis, '3'); Storing-Zet $soHulp 'staand' 'Kliplab kan nu geen staande clips maken.'
    $soU1 = Staand-Ronde; $soWas = Test-Path -LiteralPath (Join-Path $soSoc 'Kliplab 2026-12-27 20-00-00 - staand.mp4')
    (Get-Item -LiteralPath $soMis).LastWriteTime = (Get-Date).AddMinutes(-61); $null = Staand-Ronde
    Check ($soU1 -match 'gepauzeerd' -and -not $soWas -and (Test-Path -LiteralPath (Join-Path $soSoc 'Kliplab 2026-12-27 20-00-00 - staand.mp4')) -and [IO.File]::ReadAllText($soMis) -eq '0' -and @(Storing-Lees $soHulp).Count -eq 0) 'pauze na 3 mislukte clips gaat na een uur vanzelf over'
    # Opnieuw maken lukt niet: de oude versie blijft staan, en de reden staat bij de clip. Eerst bleef dat stil.
    $soN = 'Kliplab 2026-12-27 20-00-00'; $soOpn = Join-Path $soHulp 'opnieuw'; New-Item -ItemType Directory -Force $soOpn | Out-Null
    $soBr = Join-Path $soOpn ($soN + '.txt'); $soMp = Join-Path $soSoc ($soN + ' - staand.mp4'); $soTx = Join-Path $soSoc ($soN + ' - tekst.txt')
    $soBytes = (Get-FileHash -LiteralPath $soMp).Hash; [IO.File]::WriteAllText($soTx, 'Mijn eigen titel'); $soOrig = [IO.File]::ReadAllBytes($soGoed)
    [IO.File]::WriteAllText($soGoed, 'kapot'); (Get-Item -LiteralPath $soGoed).LastWriteTime = (Get-Date).AddMinutes(-10); [IO.File]::WriteAllText($soBr, 'telefoon')
    $null = Staand-Ronde; $soR1 = (Test-Path -LiteralPath $soBr) -and (OpnieuwFout-Tekst $soHulp $soN) -eq ''
    $null = Staand-Ronde; $null = Staand-Ronde; $soR3 = OpnieuwFout-Tekst $soHulp $soN
    Check ($soR1 -and -not (Test-Path -LiteralPath $soBr) -and $soR3 -match 'niet te lezen.*vorige versie' -and (Get-FileHash -LiteralPath $soMp).Hash -eq $soBytes -and (Poging-Lees $soHulp).Count -eq 0 -and @(Storing-Nu $soHulp | Where-Object { $_.Sleutel -like 'clip:*' }).Count -eq 0) "opnieuw maken: 3 keer proberen, dan de reden bij de clip ($soR3)"
    # Het origineel is weg. En vraag je het daarna weer, dan staat er geen oude reden meer bij.
    Remove-Item -LiteralPath $soGoed -Force; [IO.File]::WriteAllText($soBr, 'telefoon'); $soR4 = OpnieuwFout-Tekst $soHulp $soN; $null = Staand-Ronde
    Check ($soR4 -eq '' -and (OpnieuwFout-Tekst $soHulp $soN) -match 'origineel van deze clip staat niet meer') 'opnieuw maken: origineel weg, dat staat bij de clip'
    [IO.File]::WriteAllBytes($soGoed, $soOrig); (Get-Item -LiteralPath $soGoed).LastWriteTime = (Get-Date).AddMinutes(-10)
    if ([Environment]::OSVersion.Platform -ne 'Win32NT') {
        # De nieuwe video kan op het laatste moment niet in de clipsmap (hier: hij verdwijnt net na de controle).
        $soNep = Join-Path $soRoot 'nep-ffprobe'
        [IO.File]::WriteAllText($soNep, "#!/bin/sh`n'$soFp' `"`$@`"`nfor x; do :; done`ncase `"`$x`" in *' - staand.mp4') rm -f `"`$x`";; esac`n"); & chmod +x $soNep
        $soEcht = $soFp; $soFp = $soNep; [IO.File]::WriteAllText($soBr, 'telefoon'); $soU = Staand-Ronde; $soFp = $soEcht
        Check ($soU -match 'Klaarzetten lukte niet' -and (Test-Path -LiteralPath $soMp) -and (Get-FileHash -LiteralPath $soMp).Hash -eq $soBytes -and [IO.File]::ReadAllText($soTx) -eq 'Mijn eigen titel' -and (Test-Path -LiteralPath $soBr)) 'opnieuw maken: lukt het wisselen niet, dan staat de oude versie weer in de wachtrij, met zijn eigen titel'
    }
    [IO.File]::WriteAllText($soBr, 'telefoon'); $null = Staand-Ronde
    Check (-not (Test-Path -LiteralPath $soBr) -and (Test-Path -LiteralPath $soMp) -and [IO.File]::ReadAllText($soTx) -ne 'Mijn eigen titel' -and @(OpnieuwFout-Lees $soHulp).Count -eq 0) 'lukt opnieuw maken daarna wel, dan is de reden weg'
    # Drie verschillende kapotte clips: dan pauzeert Kliplab wel, met een melding.
    foreach ($i in 1..3) { $p = Join-Path $soF9 ('Replay 2026-12-28 20-00-0' + $i + '.mp4'); [IO.File]::WriteAllText($p, 'kapot'); (Get-Item -LiteralPath $p).LastWriteTime = (Get-Date).AddMinutes(-10) }
    foreach ($i in 1..3) { $null = Staand-Ronde }
    Check ([IO.File]::ReadAllText($soMis) -eq '3' -and @(Storing-Nu $soHulp | Where-Object { $_.Sleutel -eq 'staand' -and $_.Tekst -match 'elk uur opnieuw' }).Count -eq 1) '3 verschillende clips mislukt: pauze, en Kliplab zegt het'
    Remove-Item -LiteralPath (Join-Path $soSoc 'verwerkt.txt') -Force; Remove-Item -LiteralPath $soMis -Force; $null = Staand-Ronde
    Check (@(Storing-Nu $soHulp | Where-Object { $_.Sleutel -eq 'map' -and $_.Tekst -match 'verwerkt\.txt.*Clips voor socials' }).Count -eq 1) 'verwerkt.txt weg: Kliplab zegt waarom er geen clips komen'

    # De clip-hulp zelf (de functies uit het script, zonder de eindeloze lus): opnames.
    & {
        $ErrorActionPreference = 'Continue'      # zoals de clip-hulp zelf draait (5.1 stopt anders op foutuitvoer van ffmpeg)
        $chPad = Join-Path $repo 'Kliplab/app/clip-hulp.ps1'; $t = $null; $e = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($chPad, [ref]$t, [ref]$e)
        Check ($e.Count -eq 0) "clip-hulp syntax ($($e.Count) fouten)"
        foreach ($f in $ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) { . ([scriptblock]::Create($f.Extent.Text)) }
        . (Join-Path $repo 'Kliplab/app/kliplab-namen.ps1')
        function Zeg([string]$x) { $script:soLog += $x }
        $script:soLog = @(); $inv = [Globalization.CultureInfo]::InvariantCulture
        $videos = Join-Path $soRoot 'Opnames'; $root = Join-Path $soRoot 'Data'; $hulpData = Join-Path $root 'Hulp'; $geluid = Join-Path $root 'Geluid'; $knippen = Join-Path $root 'Knippen'; $aiMap = Join-Path $soRoot 'AI'
        foreach ($d in $videos, $hulpData, $geluid, $knippen, $aiMap) { New-Item -ItemType Directory -Force $d | Out-Null }
        $kortLijst = Join-Path $hulpData 'kort.txt'; $ffmpeg = $soFf; $ffprobe = $soFp; $minMinuten = 0.05; $geluidMap = '0:a:0'; $overgeslagen = @{}; $gemeld = @{}; $pogingen = @{}
        # Een opname zonder geluid en een kapotte opname.
        $o1 = Join-Path $videos '2026-12-27 20-00-00.mp4'; $o2 = Join-Path $videos '2026-12-27 21-00-00.mp4'
        $null = Invoke-Native $soFf @('-v', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=10:duration=6', '-c:v', 'libx264', '-preset', 'ultrafast', $o1)
        [IO.File]::WriteAllText($o2, 'kapot')
        foreach ($p in $o1, $o2) { (Get-Item -LiteralPath $p).LastWriteTime = (Get-Date).AddMinutes(-10) }
        Haal-Geluid; $n1 = @(Storing-Nu $hulpData).Count; $l1 = $script:soLog.Count; Haal-Geluid; $l2 = $script:soLog.Count
        Check ($n1 -eq 0 -and $pogingen.Count -eq 2 -and $l1 -eq $l2) 'opname mislukt: eerst stil nog een keer proberen, niet elke minuut'
        foreach ($k in @($pogingen.Keys)) { $pogingen[$k].Volgende = (Get-Date).AddMinutes(-1) }
        Haal-Geluid; $s1 = (@(Storing-Nu $hulpData) | ForEach-Object { $_.Tekst }) -join ' / '
        Check ($s1 -match '20-00-00\.mp4: er zit geen geluid in' -and $s1 -match '21-00-00\.mp4: het bestand is niet te lezen') "tweede keer mislukt: Kliplab zegt waarom ($s1)"
        # De opname is alsnog goed (bijvoorbeeld opnieuw gekopieerd): dan gaat hij door en is de storing weg.
        $null = Invoke-Native $soFf @('-v', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=10:duration=6', '-f', 'lavfi', '-i', 'sine=duration=6', '-c:v', 'libx264', '-preset', 'ultrafast', '-c:a', 'aac', $o2)
        (Get-Item -LiteralPath $o2).LastWriteTime = (Get-Date).AddMinutes(-10); $pogingen['geluid:2026-12-27 21-00-00'].Volgende = (Get-Date).AddMinutes(-1)
        Haal-Geluid
        Check ((Test-Path -LiteralPath (Join-Path $geluid '2026-12-27 21-00-00.m4a')) -and @(Storing-Nu $hulpData | Where-Object { $_.Sleutel -like '*21-00-00' }).Count -eq 0) 'lukt het later wel, dan gaat de opname gewoon door'
        # Kniplijst zonder opname, en een kniplijst waarbij het knippen mislukt en later lukt.
        [IO.File]::WriteAllText((Join-Path $knippen '2026-12-25 20-00-00.txt'), '1.0;2.0;Kliplab 2026-12-25 20-00-00 moment 01.mp4')
        [IO.File]::WriteAllText((Join-Path $knippen '2026-12-27 21-00-00.txt'), '1.0;2.0;Kliplab 2026-12-27 21-00-00 moment 01.mp4')
        $ffmpeg = $soFp; Knip-Momenten; $ffmpeg = $soFf
        Check (@(Storing-Nu $hulpData | Where-Object { $_.Tekst -match '2026-12-25 20-00-00: de opname staat niet meer in je opnamemap' }).Count -eq 1) 'opname weg: Kliplab zegt waarom er geen clips komen'
        $pogingen['knip:2026-12-27 21-00-00'].Volgende = (Get-Date).AddMinutes(-1); Knip-Momenten
        Check ((Test-Path -LiteralPath (Join-Path $aiMap 'Kliplab 2026-12-27 21-00-00 moment 01.mp4')) -and (Test-Path -LiteralPath (Join-Path $knippen '2026-12-27 21-00-00.gedaan.txt'))) 'knippen mislukt: later opnieuw, zonder de clip-hulp te herstarten'
        # Lange stappen (geluid uit een opname halen, beeld bekijken, knippen): intussen kijkt Kliplab door of je live bent.
        & {
            $videos = Join-Path $soRoot 'Mijn opnames (nieuw)'; $geluid = Join-Path $soRoot 'Mijn geluid'; foreach ($d in $videos, $geluid) { New-Item -ItemType Directory -Force $d | Out-Null }
            $script:lsLive = 0; function Kijk-Live { $script:lsLive++; 'rommel' }
            $ls = Join-Path $videos '2026-12-28 20-00-00.mp4'
            $null = Invoke-Native $soFf @('-v', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=10:duration=8', '-f', 'lavfi', '-i', 'sine=duration=8', '-vf', "drawbox=c=black:t=fill:enable='between(t,2,6)'", '-g', '5', '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p', '-c:a', 'aac', $ls)
            (Get-Item -LiteralPath $ls).LastWriteTime = (Get-Date).AddMinutes(-10)
            Haal-Geluid
            $lsZ = Join-Path $geluid '2026-12-28 20-00-00.zwart.txt'; $lsR = $(if (Test-Path -LiteralPath $lsZ) { [IO.File]::ReadAllText($lsZ) } else { '' })
            Check ((Test-Path -LiteralPath (Join-Path $geluid '2026-12-28 20-00-00.m4a')) -and (Test-Path -LiteralPath (Join-Path $geluid '2026-12-28 20-00-00.hud.mp4')) -and $lsR -match '(?m)^2(\.\d+)?;[56]') "opname in een map met spaties: geluid, zwart beeld en het strookje links ($($lsR -replace '\s+', ' '))"
            $r = Draai-Programma $soFf ('-nostdin -v error -re -i "' + $ls + '" -t 3 -f null -') 5 1
            Check ($r -isnot [array] -and $r.Code -eq 0 -and $script:lsLive -ge 1) "ffmpeg duurt lang: Kliplab kijkt intussen door of je live bent ($($script:lsLive) keer)"
            $r = Draai-Programma $soFf ('-nostdin -v error -re -i "' + $ls + '" -f null -') 0.02 1
            Check ($r.Code -eq -1 -and $r.Fout -match 'duurde langer') "ffmpeg blijft hangen: Kliplab stopt hem ($($r.Fout))"
            $r = Draai-Programma (Join-Path $soRoot 'bestaat-niet') '' 1
            Check ($r.Code -eq -1 -and $r.Fout) 'programma weg: geen stille fout'
            foreach ($f in 'Zoek-Beeld', 'Haal-Geluid', 'Knip-Momenten') { $d = (Get-Command $f).Definition; Check ($d -match 'Draai-Ffmpeg' -and $d -notmatch '& \$ffmpeg') "$f`: wacht niet stil op ffmpeg" }
        }
        # Een staande clip maken met de echte maak-staand.ps1: intussen kijkt Kliplab door of je live bent, met zijn eigen functies.
        & {
            $msRoot = Join-Path $soRoot 'Staand tussendoor'; $msV = Join-Path $msRoot 'Videos'; $msSoc = Join-Path (Join-Path $msRoot 'Desktop') 'Clips voor socials'; $msF9 = Join-Path $msV 'F9-clips'
            foreach ($d in $msSoc, $msF9, (Join-Path (Join-Path $msV 'Hele streams') 'Hulp'), (Join-Path (Join-Path $msRoot 'AppData') 'Kliplab')) { New-Item -ItemType Directory -Force $d | Out-Null }
            [IO.File]::WriteAllText((Join-Path $msSoc 'verwerkt.txt'), '')
            $msClip = Join-Path $msF9 'Kliplab 2026-12-29 20-00-00.mp4'; Copy-Item -LiteralPath $soGoed -Destination $msClip; (Get-Item -LiteralPath $msClip).LastWriteTime = (Get-Date).AddMinutes(-10)
            $staandScript = $staand; $ffmpeg = $soFf; $ffprobe = $soFp; $socials = 'van de clip-hulp'; $script:msKeer = 0; $script:msMis = @(); $script:soLog = @()
            function Kijk-Live { $script:msKeer++; if ($socials -ne 'van de clip-hulp' -or (Get-Command Start-Tool -ErrorAction SilentlyContinue)) { $script:msMis += 'ruimte' }; Zeg 'kijken'; 'rommel'; throw 'twitch weg' }
            $env:KLIPLAB_TESTROOT = $msRoot
            $msLocal = $env:LOCALAPPDATA; if (-not $msLocal) { $env:LOCALAPPDATA = $soRoot }   # bestaat alleen op Windows; hier draait maak-staand.ps1 in dezelfde PowerShell
            try { $msUit = @(Maak-StaandeClip '' 1) } finally { Remove-Item Env:KLIPLAB_TESTROOT -ErrorAction SilentlyContinue; $env:LOCALAPPDATA = $msLocal }
            Check ((Test-Path -LiteralPath (Join-Path $msSoc 'Kliplab 2026-12-29 20-00-00 - staand.mp4')) -and $script:msKeer -ge 1) "staande clip maken: Kliplab kijkt intussen door of je live bent ($($script:msKeer) keer), en een fout daarbij houdt de clip niet tegen"
            Check ($script:msMis.Count -eq 0 -and $script:soLog.Count -eq $script:msKeer -and $msUit -notcontains 'rommel' -and -not (Get-Command Start-Tool -ErrorAction SilentlyContinue)) 'staande clip maken: het kijken gebruikt de functies en instellingen van de clip-hulp, niet die van het clips maken'
        }
        # Blijft ffmpeg hangen bij het maken van een staande clip, dan stopt Kliplab hem.
        & {
            $script:stKeer = 0; $env:KLIPLAB_TESTROOT = $soRoot
            $stLocal = $env:LOCALAPPDATA; if (-not $stLocal) { $env:LOCALAPPDATA = $soRoot }
            try { . $staand -AlleenFuncties -Ffmpeg $soFf -Ffprobe $soFp -Tussendoor { $script:stKeer++ } -TussenSec 1 } finally { Remove-Item Env:KLIPLAB_TESTROOT -ErrorAction SilentlyContinue; $env:LOCALAPPDATA = $stLocal }
            $stArg = @('-nostdin', '-v', 'error', '-re', '-f', 'lavfi', '-i', 'testsrc2=size=160x90:rate=5:duration=60', '-f', 'null', '-')
            $stT = Get-Date; $r = Start-Tool $soFf $stArg '' 3; $stDuur = ((Get-Date) - $stT).TotalSeconds
            Check ($r.Code -eq -1 -and $r.Fout -match 'duurde langer' -and $stDuur -ge 2.5 -and $stDuur -lt 20 -and $script:stKeer -ge 1) "staande clip: een ffmpeg die hangt wordt gestopt ($([Math]::Round($stDuur, 1)) seconden, $($script:stKeer) keer gekeken)"
            $r = Start-Tool $soFf @('-hide_banner', '-version')
            Check ($r.Code -eq 0 -and $r.Uit -match 'ffmpeg version' -and (Get-Command Start-Tool).Definition -notmatch '\$maxSec = 0') 'staande clip: een gewoon programma geeft zijn uitvoer, en elk programma heeft een grens'
        }
        # Momenten zoeken met luisteren (--luister): valt de zoeker daarbij om of blijft hij hangen, dan zonder luisteren verder.
        & {
            . (Join-Path $repo 'Kliplab/app/spraak.ps1')
            $zmPy = (Get-Command $py).Source; $script:python = $zmPy; $twitchKanaal = ''; $cfg = $null
            $zoekScript = Join-Path $soRoot 'nep-zoeker.py'; $zmTel = Join-Path $soRoot 'nep-zoeker.txt'
            [IO.File]::WriteAllText($zoekScript, (@('import os, sys, json, time', ('log = ' + (ConvertTo-Json $zmTel)), 'l = "--luister" in sys.argv', 'open(log, "a").write("L" if l else "z")',
                'wat = os.environ.get("KLIPLAB_TEST_ZOEKER", "")', 'if l and wat == "om": os._exit(3)', 'if l and wat == "hangt": time.sleep(60)', 'if wat == "stuk": sys.exit("model is stuk")', 'print("x" * 200000, file=sys.stderr)',
                'print(json.dumps({"spraak_procent": 50, "geluisterd": 4 if l else 0, "momenten": [{"start": 1, "duur": 2, "moment_begin": 1.5, "moment_eind": 2, "soort": "lachen of gillen", "score": 0.5}]}))') -join "`n"))
            function Python-Klaar { return $true }
            $script:zmLive = 0
            function Kijk-Live { $script:zmLive++ }
            function Zm-Ronde([string]$wat, [string]$stream) {
                $env:KLIPLAB_TEST_ZOEKER = $wat; Remove-Item -LiteralPath $zmTel -Force -ErrorAction SilentlyContinue
                Get-ChildItem -LiteralPath $geluid -Filter '*.m4a' | Remove-Item -Force
                [IO.File]::WriteAllText((Join-Path $geluid ($stream + '.m4a')), 'x'); $script:soLog = @()
                Zoek-Momenten
                $lijst = Join-Path $knippen ($stream + '.txt'); $regel = $(if (Test-Path -LiteralPath $lijst) { [IO.File]::ReadAllText($lijst).Trim() } else { '' }); Remove-Item -LiteralPath $lijst -Force -ErrorAction SilentlyContinue
                return [pscustomobject]@{ Keer = $(if (Test-Path -LiteralPath $zmTel) { [IO.File]::ReadAllText($zmTel) } else { '' }); Lijst = $regel; Log = ($script:soLog -join ' / ') }
            }
            $script:luisterLuktNiet = $false
            $z = Zm-Ronde '' '2026-12-26 20-00-00'
            Check ($z.Keer -eq 'L' -and $z.Lijst -match 'moment 01\.mp4;lachen of gillen' -and $z.Log -match '4 stukken beluisterd') "momenten zoeken met luisteren ($($z.Keer): $($z.Log))"
            $z = Zm-Ronde 'om' '2026-12-26 20-00-01'
            Check ($z.Keer -eq 'Lz' -and $z.Lijst -match 'moment 01\.mp4' -and $z.Log -match 'luisteren naar uitroepen lukte niet \(.*code 3' -and -not $pogingen.ContainsKey('zoek:2026-12-26 20-00-01')) "zoeker valt om bij het luisteren: toch clips, op geluid alleen ($($z.Keer): $($z.Log))"
            $z = Zm-Ronde 'om' '2026-12-26 20-00-02'
            Check ($z.Keer -eq 'z' -and $z.Lijst -match 'moment 01\.mp4') "de volgende stream slaat het luisteren over ($($z.Keer))"
            $script:luisterLuktNiet = $false; $z = Zm-Ronde 'stuk' '2026-12-26 20-00-03'
            Check ($z.Keer -eq 'Lz' -and -not $z.Lijst -and $z.Log -match 'mislukt bij 2026-12-26 20-00-03\. model is stuk' -and $pogingen.ContainsKey('zoek:2026-12-26 20-00-03') -and -not $script:luisterLuktNiet) "lukt het ook zonder luisteren niet, dan later opnieuw ($($z.Log))"
            [void]$pogingen.Remove('zoek:2026-12-26 20-00-03')
            $env:KLIPLAB_TEST_ZOEKER = 'hangt'; $script:zmLive = 0
            $arg = '"' + $zoekScript + '" --luister'; $zmT = Get-Date; $d = Draai-Zoeker $arg 0.05 1
            Check (-not $d.Uit -and $d.Fout -match 'duurde langer' -and $script:zmLive -ge 1) "zoeker blijft hangen: Kliplab kijkt intussen door of je live bent, en stopt hem ($($d.Fout), $([int]((Get-Date) - $zmT).TotalSeconds) s)"
            $env:KLIPLAB_TEST_ZOEKER = ''; Get-ChildItem -LiteralPath $geluid -Filter '2026-12-26*.m4a' | Remove-Item -Force
        }
        # Microfoons op een eigen spoor: die sporen gaan mee in de geknipte clip, anders alleen het gewone geluid.
        $o3 = Join-Path $videos '2026-12-27 22-00-00.mkv'
        $null = Invoke-Native $soFf @('-v', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=10:duration=4', '-f', 'lavfi', '-i', 'sine=duration=4', '-map', '0:v', '-map', '1:a', '-map', '1:a', '-map', '1:a', '-c:v', 'libx264', '-preset', 'ultrafast', '-c:a', 'aac', $o3)
        $spAant = foreach ($gm in '0:a:0', '0:a') {
            $geluidMap = $gm; $spC = Join-Path $aiMap ('Kliplab 2026-12-27 22-00-00 moment 0' + $gm.Split(':').Count + '.mp4')
            [IO.File]::WriteAllText((Join-Path $knippen '2026-12-27 22-00-00.txt'), ('1.0;2.0;' + (Split-Path -Leaf $spC))); Remove-Item -LiteralPath (Join-Path $knippen '2026-12-27 22-00-00.gedaan.txt') -Force -ErrorAction SilentlyContinue
            Knip-Momenten; @(& $soFp -v error -select_streams a -show_entries stream=index -of csv=p=0 $spC).Count
        }
        Check (($spAant -join ',') -eq '1,3') "knippen: de microfoonsporen gaan mee als ze ingesteld zijn ($($spAant -join ','))"
        # Spraakcommando: uit de replay (meteen), uit de opname (na de stream), en zonder allebei.
        . (Join-Path $repo 'Kliplab/app/spraak.ps1')
        $f9Map = Join-Path $soRoot 'F9spraak'; $spMap = Spraak-Map $hulpData; foreach ($d in $f9Map, $spMap) { New-Item -ItemType Directory -Force $d | Out-Null }
        # Stil tot 35 seconden; daarna (het commando) een harde toon.
        $spGeluid = 'aevalsrc=if(gte(t\,35)\,0.8*sin(5000*t)\,0):s=48000:d=40'
        function Sp-Piek([string]$p) { $r = Invoke-Native $soFf @('-hide_banner', '-i', $p, '-af', 'volumedetect', '-vn', '-f', 'null', '-'); if (($r.Err + $r.Out) -match 'max_volume: (-?[\d.]+|-inf) dB') { if ($matches[1] -eq '-inf') { return -91.0 }; return [double]::Parse($matches[1], $inv) }; return 0.0 }
        function Sp-Opdracht([string]$nr, $begin, $replay, $sec) {
            $b = ($begin.ToUniversalTime() - [datetime]::new(1970, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)).TotalSeconds
            [IO.File]::WriteAllText((Join-Path $spMap ('opdracht ' + $nr + '.json')), (@{ begin = $b; eind = $b + 1.4; replay = $replay; replay_bewaard = $b + 5; opname_sec = $sec } | ConvertTo-Json))
        }
        $spRep = Join-Path $videos 'Replay 2026-12-27 21-01-00.mp4'; $spOpn = Join-Path $videos '2026-12-27 21-00-00.mp4'
        $null = Invoke-Native $soFf @('-v', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=10:duration=40', '-f', 'lavfi', '-i', $spGeluid, '-c:v', 'libx264', '-preset', 'ultrafast', '-g', '20', '-c:a', 'aac', $spRep)
        Copy-Item -LiteralPath $spRep -Destination $spOpn -Force; (Get-Item -LiteralPath $spOpn).LastWriteTime = (Get-Date).AddMinutes(-10)
        Check ((Sp-Piek $spRep) -gt -10) 'spraakcommando: het proefstuk heeft geluid op de plek van het commando'
        $spT = [datetime]'2026-12-27 21:00:35'
        Sp-Opdracht '1' $spT $spRep 35.0; Knip-Spraak
        $sp1 = Join-Path $aiMap 'Kliplab 2026-12-27 21-00-00 moment 51.mp4'
        $spD = $(if (Test-Path -LiteralPath $sp1) { Get-Duur $sp1 } else { 0 }); $spP = $(if ($spD) { Sp-Piek $sp1 } else { 0 })
        Check ($spD -ge 29.5 -and $spD -le 32.5 -and $spP -lt -40) "spraakcommando uit de replay: clip van 30 seconden, zonder het commando zelf (duur $spD, piek $spP dB)"
        Check (-not (Test-Path -LiteralPath $spRep) -and @(Get-ChildItem -LiteralPath $spMap -Filter 'opdracht*').Count -eq 0) 'spraakcommando: opdracht klaar, en de losse replay is weg (anders kwam er een tweede clip)'
        $spR = @(Spraak-Regels $hulpData)
        Check ($spR.Count -eq 1 -and $spR[0] -match '^4\.7;30\.0;Kliplab 2026-12-27 21-00-00 moment 51\.mp4;spraakcommando;') "spraakcommando: plek in de opname bewaard ($($spR -join ' / '))"
        Check ((Spraak-Dubbel $spR '2026-12-27 21-00-00' 10 20) -and -not (Spraak-Dubbel $spR '2026-12-27 21-00-00' 100 120) -and -not (Spraak-Dubbel $spR '2026-12-28 21-00-00' 10 20)) 'spraakcommando: een gevonden moment dat je al clipte komt niet dubbel'
        # Zonder replaybuffer: pas knippen als de opname klaar is.
        Sp-Opdracht '2' $spT '' 35.0; (Get-Item -LiteralPath $spOpn).LastWriteTime = Get-Date; Knip-Spraak
        $sp2 = Join-Path $aiMap 'Kliplab 2026-12-27 21-00-00 moment 52.mp4'; $spWacht = -not (Test-Path -LiteralPath $sp2)
        (Get-Item -LiteralPath $spOpn).LastWriteTime = (Get-Date).AddMinutes(-10); Knip-Spraak
        $spD = $(if (Test-Path -LiteralPath $sp2) { Get-Duur $sp2 } else { 0 }); $spP = $(if ($spD) { Sp-Piek $sp2 } else { 0 })
        Check ($spWacht -and [Math]::Abs($spD - 30) -lt 0.3 -and $spP -lt -40 -and (Test-Path -LiteralPath $spOpn)) "spraakcommando zonder replaybuffer: na de stream uit de opname, en de opname blijft staan (duur $spD, piek $spP dB)"
        # Alleen streamen, niet opnemen: dan heet de clip zoals een F9-clip.
        $spRep = Join-Path $videos 'Replay 2026-12-28 22-00-00.mp4'; $null = Invoke-Native $soFf @('-v', 'error', '-y', '-i', $spOpn, '-map', '0:v', '-map', '0:a', '-map', '0:a', '-map', '0:a', '-c', 'copy', $spRep); $geluidMap = '0:a'
        Sp-Opdracht '3' ([datetime]'2026-12-28 22:00:35') $spRep $null; Knip-Spraak
        Check ((Test-Path -LiteralPath (Join-Path $f9Map 'Replay 2026-12-28 22-00-35.mp4')) -and @(Spraak-Regels $hulpData).Count -eq 2) 'spraakcommando zonder opname: clip staat bij de F9-clips'
        $spS = @(& $soFp -v error -select_streams a -show_entries stream=index -of csv=p=0 (Join-Path $f9Map 'Replay 2026-12-28 22-00-35.mp4')).Count
        Check ($spS -eq 3) "spraakcommando: losse microfoonsporen gaan mee in de clip ($spS sporen)"
        # OBS bewaarde niets: dan zegt Kliplab dat.
        Sp-Opdracht '4' ([datetime]'2026-12-29 22:00:35') '' $null; Knip-Spraak; $spStil = @(Storing-Nu $hulpData | Where-Object { $_.Tekst -match 'spraakcommando' }).Count
        (Get-Item -LiteralPath (Join-Path $spMap 'opdracht 4.json')).LastWriteTime = (Get-Date).AddMinutes(-11); Knip-Spraak
        Check ($spStil -eq 0 -and @(Storing-Nu $hulpData | Where-Object { $_.Tekst -match 'spraakcommando om 22:00.*replaybuffer' }).Count -eq 1 -and @(Get-ChildItem -LiteralPath $spMap -Filter 'opdracht*').Count -eq 0) 'spraakcommando zonder replay en zonder opname: Kliplab zegt wat je moet aanzetten'
        # De regel bij het vinkje.
        $spLib = Join-Path $soRoot 'spraaklib'; New-Item -ItemType Directory -Force $spLib | Out-Null
        $spA = Spraak-Tekst $hulpData $false $spLib; $spB = Spraak-Tekst $hulpData $true $spLib
        [IO.File]::WriteAllText((Join-Path $spLib ('klaar-' + $KliplabSpraakOnderdelen.ModelSha.Substring(0, 8) + '-2.0.4.txt')), 'ok'); $spC = Spraak-Tekst $hulpData $true $spLib
        $spNu = ([datetime]::UtcNow - [datetime]::new(1970, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)).TotalSeconds
        [IO.File]::WriteAllText((Join-Path $spMap 'status.json'), (@{ toestand = 'luistert'; tekst = 'Luistert mee.'; laatste = '21:14'; tijd = $spNu } | ConvertTo-Json)); $spE = Spraak-Tekst $hulpData $true $spLib
        [IO.File]::WriteAllText((Join-Path $spMap 'status.json'), (@{ toestand = 'luistert'; tekst = 'Luistert mee.'; laatste = '21:14'; tijd = $spNu - 600 } | ConvertTo-Json)); $spG = Spraak-Tekst $hulpData $true $spLib
        Check ($spA -match 'blijft op deze pc' -and $spB -match 'haalt de onderdelen op' -and $spC -match 'OBS open' -and $spE -eq 'Luistert mee. Laatste commando: 21:14.' -and $spG -match 'OBS open') "spraakcommando: de regel bij het vinkje klopt met wat er gebeurt ($spE / $spG)"
        $spCfg = Join-Path $soRoot 'spraak-inst.json'; [IO.File]::WriteAllText($spCfg, '{"SpraakClip":true}'); $spAan = Spraak-Aan $spCfg; [IO.File]::WriteAllText($spCfg, '{"DataMap":"x"}')
        Check ($spAan -and -not (Spraak-Aan $spCfg) -and -not (Spraak-Aan (Join-Path $soRoot 'bestaat-niet.json'))) 'spraakcommando: luistert alleen als het vinkje aan staat'
        # Knippen mislukt: de replay blijft staan voor de volgende poging, ook als de clip-hulp intussen F9-clips opruimt.
        Get-ChildItem -LiteralPath $spMap -Filter 'opdracht*' | Remove-Item -Force; $pogingen.Clear()
        $spRep = Join-Path $videos 'Replay 2026-12-30 20-01-00.mp4'; $spF9 = Join-Path $f9Map (Split-Path -Leaf $spRep)
        $spAnder = Join-Path $videos 'Replay 2026-12-30 19-00-00.mp4'
        foreach ($x in $spRep, $spAnder) { Copy-Item -LiteralPath $spOpn -Destination $x; (Get-Item -LiteralPath $x).LastWriteTime = (Get-Date).AddMinutes(-10) }
        $spDertig = [datetime]'2026-12-30 20:00:35'
        Sp-Opdracht '5' $spDertig ($spRep -replace '\\', '/') $null; $ffmpeg = $soFp; Knip-Spraak; $ffmpeg = $soFf; Sorteer-Clips
        Check ((Test-Path -LiteralPath $spRep) -and -not (Test-Path -LiteralPath $spF9) -and (Test-Path -LiteralPath (Join-Path $f9Map (Split-Path -Leaf $spAnder)))) 'spraakcommando: knippen mislukt, dan blijft de replay staan (een gewone F9-replay gaat wel naar de F9-clips)'
        $pogingen['spraak:opdracht 5'].Volgende = (Get-Date).AddMinutes(-1); Knip-Spraak
        Check ((Test-Path -LiteralPath (Join-Path $f9Map 'Replay 2026-12-30 20-00-35.mp4')) -and -not (Test-Path -LiteralPath $spRep)) 'spraakcommando: de tweede poging lukt gewoon'
        # Blijft het misgaan, dan gaat de hele replay naar de F9-clips en zegt Kliplab dat.
        [IO.File]::WriteAllText($spRep, 'kapot'); Copy-Item -LiteralPath $spOpn -Destination $spRep -Force; (Get-Item -LiteralPath $spRep).LastWriteTime = (Get-Date).AddMinutes(-10)
        Sp-Opdracht '6' $spDertig $spRep $null; $ffmpeg = $soFp
        foreach ($x in 1..3) { if ($pogingen.ContainsKey('spraak:opdracht 6')) { $pogingen['spraak:opdracht 6'].Volgende = (Get-Date).AddMinutes(-1) }; Knip-Spraak }
        $ffmpeg = $soFf; Sorteer-Clips
        Check ((Test-Path -LiteralPath $spF9) -and @(Get-ChildItem -LiteralPath $spMap -Filter 'opdracht*').Count -eq 0 -and @(Storing-Nu $hulpData | Where-Object { $_.Tekst -match 'spraakcommando om 20:00.*F9-clips' }).Count -eq 1) 'spraakcommando: drie keer mislukt, dan staat de hele replay bij de F9-clips en staat dat in Kliplab'
        # Elke microfoon op een eigen spoor (obs-sporen.ps1): ook in de clip van je stem moet te horen zijn wie er praat.
        $spRep = Join-Path $videos 'Replay 2026-12-30 21-01-00.mp4'
        $null = Invoke-Native $soFf @('-v', 'error', '-y', '-i', $spOpn, '-map', '0:v', '-map', '0:a', '-map', '0:a', '-map', '0:a', '-c', 'copy', $spRep)
        $geluidMap = '0:a'; Sp-Opdracht '7' ([datetime]'2026-12-30 21:00:35') $spRep $null; Knip-Spraak; $geluidMap = '0:a:0'
        $spZ = Join-Path $f9Map 'Replay 2026-12-30 21-00-35.mp4'
        $spN = $(if (Test-Path -LiteralPath $spZ) { @(& $soFp -v error -select_streams a -show_entries stream=index -of csv=p=0 $spZ).Count } else { 0 })
        Check ($spN -eq 3) "spraakcommando: de microfoonsporen gaan mee in de clip ($spN)"
        # Luisteren lukt niet: na 2 minuten staat dat op Overzicht en komt er een melding, en als het weer werkt is die weg.
        $chatCfgPad = $spCfg; [IO.File]::WriteAllText($spCfg, '{"SpraakClip":true}')
        function Python-Klaar { return $true }
        function Spraak-Klaar { return $true }
        function Obs-Draait { return $true }
        function Sp-Stand([string]$toestand, [string]$tekst) { [IO.File]::WriteAllText((Join-Path $spMap 'status.json'), (@{ toestand = $toestand; tekst = $tekst; laatste = ''; tijd = ([datetime]::UtcNow - [datetime]::new(1970, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)).TotalSeconds } | ConvertTo-Json)) }
        function Sp-Storing { return @(Storing-Nu $hulpData | Where-Object { $_.Sleutel -eq 'spraak' -and $_.Tekst -match 'microfoon gaat niet open' }).Count }
        $script:spraakVolgende = (Get-Date).AddMinutes(-1); $script:spraakFoutSinds = $null
        Sp-Stand 'fout' 'De microfoon gaat niet open: bezet'; Volg-Spraak; $spS1 = Sp-Storing
        $script:spraakFoutSinds = (Get-Date).AddMinutes(-3); Volg-Spraak; $spS2 = Sp-Storing
        Sp-Stand 'luistert' 'Luistert.'; Volg-Spraak; $spS3 = Sp-Storing
        Check ("$spS1$spS2$spS3" -eq '010') "spraakcommando: werkt het luisteren niet, dan zegt Kliplab dat na 2 minuten, en als het weer werkt niet meer ($spS1$spS2$spS3)"
    }
} else { '  (ffmpeg niet gevonden: test met een kapotte clip overgeslagen)' }
$chBron = [IO.File]::ReadAllText((Join-Path $repo 'Kliplab/app/clip-hulp.ps1'))
Check ($chBron -match 'try \{ Volg-Storingen \}' -and $chBron -match "'staand-mislukt\.txt', 'staand-pogingen\.json'\) \{ Remove-Item") 'de clip-hulp meldt storingen, en begint na een herstart met een schone lei'

"== Kliplab: bijwerken (nieuwe versie kiezen en controlecode lezen) =="
. (Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'bijwerken.ps1')
function Rel([string]$tag, [string[]]$namen, [bool]$pre = $false) {
    [pscustomobject]@{ tag_name = $tag; draft = $false; prerelease = $pre; html_url = "https://example.test/$tag"
        assets = @($namen | ForEach-Object { [pscustomobject]@{ name = $_; browser_download_url = "https://example.test/$_" } }) }
}
$rels = @(
    (Rel 'kliplab-v1.6.0' @('Kliplab-Setup-1.6.0.exe', 'SHA256.txt')),
    (Rel 'kliplab-v1.8.0' @('Kliplab-Setup-1.8.0.exe', 'SHA256.txt') $true),
    (Rel 'kliplab-v1.7.2' @('Kliplab-Setup-1.7.2.exe', 'SHA256.txt')),
    (Rel 'kliplab-v1.10.0' @('Kliplab-Setup-1.10.0.exe')),
    (Rel 'kliplab-v1.7.0' @('Kliplab-Setup-1.7.0.exe', 'SHA256.txt')),
    (Rel 'v5.0.2' @('Clip-poster.zip', 'SHA256.txt'))
)
$u = Kies-KliplabUpdate $rels '1.6.0'
Check ($u -and $u.Versie -eq '1.7.2' -and $u.SetupNaam -eq 'Kliplab-Setup-1.7.2.exe' -and $u.ShaUrl -like '*SHA256.txt') 'nieuwste echte release gekozen (geen testversie, niet zonder SHA256.txt, geen andere apps)'
Check ($null -eq (Kies-KliplabUpdate $rels '1.7.2')) 'al de nieuwste versie: geen update'
Check ($null -eq (Kies-KliplabUpdate @() '1.6.0')) 'geen releases: geen update'
Check ((Kies-KliplabUpdate $rels '1.9.0') -eq $null) 'nieuwere eigen versie dan GitHub: geen update'
$shaTekst = "8bb3706199098cc6ff633eb890876e149dc96de79a7b994a879865ef7cbf426a  Kliplab-Setup-1.6.0.exe`r`nABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789 *Kliplab-Setup-1.7.2.exe`n"
Check ((Lees-Sha256 $shaTekst 'Kliplab-Setup-1.6.0.exe') -eq '8bb3706199098cc6ff633eb890876e149dc96de79a7b994a879865ef7cbf426a') 'controlecode gelezen'
$shaBytes = [System.Text.Encoding]::UTF8.GetBytes($shaTekst)
Check ((Lees-Sha256 (Lees-Tekst $shaBytes) 'Kliplab-Setup-1.6.0.exe') -eq '8bb3706199098cc6ff633eb890876e149dc96de79a7b994a879865ef7cbf426a') 'controlecode gelezen uit bytes (download in PS 5.1)'
Check ((Lees-Sha256 $shaTekst 'Kliplab-Setup-1.7.2.exe') -eq 'abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789') 'controlecode met * en hoofdletters gelezen'
Check ($null -eq (Lees-Sha256 $shaTekst 'Kliplab-Setup-9.9.9.exe')) 'geen controlecode voor onbekend bestand'
# Kliplab staat vaak dagen open: dan moet hij ook zien dat er een nieuwe versie is, zonder melding midden in een stream.
Check ((Moet-UpdateVragen $u '' $true) -and -not (Moet-UpdateVragen $u '' $false)) 'nieuwe versie: vraag bij de start, later op de dag niet in beeld'
Check (-not (Moet-UpdateVragen $u '1.7.2' $true) -and (Moet-UpdateVragen $u '1.7.1' $true) -and -not (Moet-UpdateVragen $null '' $true)) 'na Nee geen vraag meer voor die versie, wel voor een nieuwere'
$nuU = [datetime]'2026-12-23 20:00'
Check ((Is-UpdateTijd $nuU.AddHours(-6) $false $nuU) -and -not (Is-UpdateTijd $nuU.AddHours(-5) $false $nuU) -and (Is-UpdateTijd $nuU.AddHours(-1) $true $nuU)) 'elke 6 uur opnieuw kijken, na een mislukte poging na een uur'
Check ((Get-UpdateRegel $u '1.6.0') -match '1\.6\.0.*1\.7\.2.*Nieuwe versie zoeken' -and (Get-UpdateRegel $null '1.6.0') -eq '') 'regel over de nieuwe versie (en geen regel als je bij bent)'
$nuM = [datetime]'2026-12-24 12:00'
Check ((Moet-UpdateMelden $u '' $nuM) -and (Moet-UpdateMelden $u '1.7.1;2026-12-24' $nuM) -and -not (Moet-UpdateMelden $u '1.7.2;2026-12-22' $nuM) -and (Moet-UpdateMelden $u '1.7.2;2026-12-21' $nuM) -and -not (Moet-UpdateMelden $null '' $nuM)) 'clip-hulp meldt een nieuwe versie een keer, en na 3 dagen weer'
"== Kliplab: vanzelf bijwerken (alleen als je er geen last van hebt)"
function Toestand([string[]]$aan) { $t = [ordered]@{ Aan = $true; Venster = $false; Obs = $false; Opname = $false; Live = $false; Posten = $false; Maken = $false }; foreach ($a in $aan) { $t[$a] = -not $t[$a] }; return [pscustomobject]$t }
Check ((Mag-VanzelfBijwerken (Toestand @())) -eq '') 'niets aan de hand: bijwerken mag'
Check ((Mag-VanzelfBijwerken (Toestand 'Aan')) -match 'staat uit') 'vinkje uit: niet vanzelf bijwerken'
Check ((Mag-VanzelfBijwerken (Toestand 'Live')) -match 'live' -and (Mag-VanzelfBijwerken (Toestand 'Opname')) -match 'opname' -and (Mag-VanzelfBijwerken (Toestand 'Obs')) -match 'OBS') 'nooit tijdens een stream of opname, of met OBS open'
Check ((Mag-VanzelfBijwerken (Toestand 'Posten')) -match 'posten' -and (Mag-VanzelfBijwerken (Toestand 'Maken')) -match 'clip' -and (Mag-VanzelfBijwerken (Toestand 'Venster')) -match 'venster') 'nooit terwijl er gepost of een clip gemaakt wordt, of met het venster open'
Check ((Mag-VanzelfBijwerken (Toestand 'Venster', 'Live')) -match 'live') 'meer redenen tegelijk: de stream wordt genoemd'
$nuV = [datetime]'2026-12-28 21:00'
$stV = Lees-VanzelfStand (Maak-VanzelfStand '1.7.2' 2 $nuV)
Check ($stV.Versie -eq '1.7.2' -and $stV.Pogingen -eq 2 -and $stV.Wanneer -eq $nuV -and -not $stV.Klaar -and (Lees-VanzelfStand (Maak-VanzelfStand '1.7.2' 1 $nuV $true)).Klaar) 'wat er over vanzelf bijwerken bewaard is: schrijven en teruglezen'
$stL = Lees-VanzelfStand 'rommel'; $stN = Lees-VanzelfStand ''
Check ($stL.Versie -eq '' -and $stL.Pogingen -eq 0 -and $stN.Versie -eq '' -and -not $stN.Klaar) 'leeg of kapot bestand: geen fout'
Check ((Moet-VanzelfProberen $u '' $nuV) -and (Moet-VanzelfProberen $u (Maak-VanzelfStand '1.7.1' 3 $nuV) $nuV) -and -not (Moet-VanzelfProberen $null '' $nuV)) 'nieuwe versie: meteen proberen (ook als de vorige versie 3 keer mislukte)'
Check (-not (Moet-VanzelfProberen $u (Maak-VanzelfStand '1.7.2' 1 $nuV.AddHours(-2)) $nuV) -and (Moet-VanzelfProberen $u (Maak-VanzelfStand '1.7.2' 1 $nuV.AddHours(-7)) $nuV)) 'mislukt: pas na 6 uur weer'
Check (-not (Moet-VanzelfProberen $u (Maak-VanzelfStand '1.7.2' 3 $nuV.AddDays(-5)) $nuV) -and $VanzelfMaxPogingen -eq 3) 'na 3 pogingen stopt het (dan komt de gewone melding)'
Check ((Is-NetBijgewerkt (Maak-VanzelfStand '1.7.2' 1 $nuV) '1.7.2') -and -not (Is-NetBijgewerkt (Maak-VanzelfStand '1.7.2' 1 $nuV $true) '1.7.2') -and -not (Is-NetBijgewerkt (Maak-VanzelfStand '1.7.2' 1 $nuV) '1.6.0') -and -not (Is-NetBijgewerkt '' '1.7.2') -and -not (Is-NetBijgewerkt (Maak-VanzelfStand '1.7.2' 1 $nuV) '')) 'melding "bijgewerkt": een keer, en alleen als de nieuwe versie er echt staat'
Check (($StilleInstallatie -contains '/VERYSILENT') -and ($StilleInstallatie -contains '/SUPPRESSMSGBOXES') -and ($StilleInstallatie -contains '/NORESTART') -and ($StilleInstallatie -contains '/SP-')) 'de installatie loopt zonder vensters en start de pc niet opnieuw op'
Check ((Lees-WachtSinds '2026-12-27 20:30') -eq [datetime]'2026-12-27 20:30' -and (Lees-WachtSinds 'rommel') -eq [datetime]::MinValue -and (Lees-WachtSinds '') -eq [datetime]::MinValue) 'sinds wanneer bijwerken wacht: teruglezen, en een kapot bestand geeft geen fout'
Check ((Is-WachtTeLang $nuV.AddHours(-25) 61 $nuV) -and -not (Is-WachtTeLang $nuV.AddHours(-23) 61 $nuV) -and -not (Is-WachtTeLang $nuV.AddHours(-50) 10 $nuV) -and -not (Is-WachtTeLang ([datetime]::MinValue) 500 $nuV)) 'bijwerken wacht te lang: na een dag, en niet meteen na het opstarten'
# Nagespeeld met de echte functies uit clip-hulp.ps1: het Kliplab-venster blijft dagen open staan.
& {
    . (Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'storingen.ps1')
    $hulpData = Join-Path ([IO.Path]::GetTempPath()) ('kliplab-wacht-' + [guid]::NewGuid().ToString('N')); New-Item -ItemType Directory -Path $hulpData | Out-Null
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $updateWachtPad = Join-Path $hulpData 'update-wacht.txt'; $vanzelfStand = Join-Path $hulpData 'update-vanzelf.txt'
    $script:updateWachtBegin = [datetime]::MinValue; $script:updateWaarom = ''; $script:updateWacht = $null; $script:gestart = 0
    $bron = [IO.File]::ReadAllText((Join-Path $repo 'Kliplab/app/clip-hulp.ps1'))
    foreach ($f in 'Zet-UpdateWacht', 'Wis-UpdateWacht', 'Werk-VanzelfBij') { . ([scriptblock]::Create([regex]::Match($bron, '(?s)function ' + $f + '\b.*?\r?\n\}').Value)) }
    function Zeg([string]$t) { }
    function Start-Sleep { }
    function Kliplab-Toestand { return $script:toe.Dequeue() }
    function Download-KliplabUpdate($x) { return 'setup.exe' }
    function Start-StilleInstallatie([string]$x) { $script:gestart++ }
    $open = Toestand 'Venster'; $vrij = Toestand @(); $script:toe = New-Object Collections.Queue
    $script:toe.Enqueue($open); [void](Werk-VanzelfBij $u '1.6.0')
    Check ((Test-Path -LiteralPath $updateWachtPad) -and @(Storing-Nu $hulpData).Count -eq 0) 'venster staat open: de clip-hulp onthoudt sinds wanneer bijwerken wacht, nog geen melding'
    [IO.File]::WriteAllText($updateWachtPad, (Get-Date).AddDays(-2).ToString('yyyy-MM-dd HH:mm', $inv)); $script:updateWachtBegin = (Get-Date).AddHours(-2)
    $script:toe.Enqueue($open); [void](Werk-VanzelfBij $u '1.6.0')
    $stW = @(Storing-Nu $hulpData)
    Check ($stW.Count -eq 1 -and $stW[0].Tekst -match '1\.7\.2.*venster staat open.*Nieuwe versie zoeken' -and (Storing-Melding $stW)) 'na een dag: de reden staat op Overzicht en gaat een keer naar je telefoon'
    $script:toe.Enqueue($vrij); $script:toe.Enqueue((Toestand 'Obs')); [void](Werk-VanzelfBij $u '1.6.0')
    Check ($script:gestart -eq 0 -and $script:updateWacht -and (Lees-VanzelfStand ([IO.File]::ReadAllText($vanzelfStand))).Pogingen -eq 0) 'OBS geopend tijdens het downloaden: niet installeren, wel over 10 minuten weer proberen'
    $script:toe.Enqueue($vrij); $script:toe.Enqueue($vrij); [void](Werk-VanzelfBij $u '1.6.0')
    Check ($script:gestart -eq 1 -and @(Storing-Nu $hulpData).Count -eq 0 -and -not (Test-Path -LiteralPath $updateWachtPad)) 'venster dicht: bijwerken begint en de melding is weg'
    Remove-Item -LiteralPath $hulpData -Recurse -Force
}
$issV = [IO.File]::ReadAllText((Join-Path $repo 'Kliplab/installer/Kliplab.iss'))
Check ($issV -match 'postinstall[^\r\n]*skipifsilent' -and $issV -notmatch '(?m)^AppMutex') 'installer: na stil bijwerken opent er geen venster, en hij weigert niet omdat de clip-hulp draait'
$chV = [IO.File]::ReadAllText((Join-Path $repo 'Kliplab/app/clip-hulp.ps1'))
$wvV = [regex]::Match($chV, '(?s)function Werk-VanzelfBij.*?\r?\n\}').Value
Check ($wvV -and $wvV.IndexOf('Mag-VanzelfBijwerken') -lt $wvV.IndexOf('Download-KliplabUpdate') -and $wvV.IndexOf('Download-KliplabUpdate') -lt $wvV.LastIndexOf('Mag-VanzelfBijwerken') -and $wvV.LastIndexOf('Mag-VanzelfBijwerken') -lt $wvV.IndexOf('Start-StilleInstallatie')) 'clip-hulp: kijkt voor het downloaden en nog een keer vlak voor de installatie of het mag; alleen de gecontroleerde download wordt gestart'
$saV = [IO.File]::ReadAllText((Join-Path $repo 'Kliplab/app/Stream-app.ps1'))
Check ($saV -match 'SpraakClip\s*=\s*\$false' -and $saV -match 'chkSpraak' -and $saV -match '''SpraakClip''[^)]*\) \{ \$n\[\$k\]') 'instellingen: het spraakcommando staat standaard uit, heeft een vinkje en Opslaan bewaart het'
Check ($saV -match 'VanzelfBijwerken\s*=\s*\$true' -and $saV -match 'chkVanzelf') 'instellingen: vanzelf bijwerken staat standaard aan en heeft een vinkje'
Check ((Lees-KliplabVersie (Join-Path (Join-Path $repo 'Kliplab') 'app')) -eq ([IO.File]::ReadAllText((Join-Path (Join-Path $repo 'Kliplab') 'versie.txt')).Trim())) 'clip-hulp leest de eigen versie'
$script:UpdateRegel = Get-UpdateRegel $u '1.6.0'
Check (@((Get-Checks @()) -match '1\.7\.2 staat klaar').Count -eq 1) 'Controle van de wachtrij zegt dat je Kliplab verouderd is'
$script:UpdateRegel = ''
Check (@((Get-Checks @()) -match 'staat klaar\. Werkt').Count -eq 0) 'Controle zegt niets over een nieuwe versie als je bij bent'

"=================== Microfoons apart opnemen (nagemaakte OBS) ==================="
& {
    . (Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'obs-koppeling.ps1')
    . (Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'obs-sporen.ps1')
    $o = @{ Bezig = $false; Param = @{}; Bron = [ordered]@{} }
    function Nieuw-Obs([string]$modus, [string]$kwaliteit, [string]$sporen) {
        $o.Bezig = $false; $o.Param = @{ Mode = $modus; RecQuality = $kwaliteit; RecTracks = $sporen; RecFormat2 = 'mkv'; RecType = 'Standard' }
        $o.Bron = [ordered]@{}; foreach ($n in 'Spel', 'Mic Sam', 'Mic Lisa') { $o.Bron[$n] = @{}; 1..6 | % { $o.Bron[$n][[string]$_] = $true } }
    }
    function ObsS-Vraag($ws, [string]$soort, $data = $null) {
        switch ($soort) {
            'GetRecordStatus' { return [pscustomobject]@{ outputActive = $o.Bezig } }
            'GetStreamStatus' { return [pscustomobject]@{ outputActive = $false } }
            'GetReplayBufferStatus' { throw 'uit' }
            'GetProfileParameter' { return [pscustomobject]@{ parameterValue = $o.Param[$data.parameterName]; defaultParameterValue = '' } }
            'SetProfileParameter' { $o.Param[$data.parameterName] = $data.parameterValue; return }
            'GetInputList' { return [pscustomobject]@{ inputs = @($o.Bron.Keys | % { [pscustomobject]@{ inputName = $_; unversionedInputKind = $(if ($_ -like 'Mic*') { 'wasapi_input_capture' } else { 'dshow_input' }) } }) } }
            'GetInputAudioTracks' { return [pscustomobject]@{ inputAudioTracks = [pscustomobject]$o.Bron[$data.inputName] } }
            'SetInputAudioTracks' { foreach ($k in $data.inputAudioTracks.Keys) { $o.Bron[$data.inputName][$k] = $data.inputAudioTracks[$k] }; return }
        }
        throw "onbekend: $soort"
    }
    $mics = @(@{ Bron = 'Mic Sam'; Naam = 'Sam' }, @{ Bron = 'Mic Lisa'; Naam = 'Lisa' })
    Nieuw-Obs 'Simple' 'Small' '1'
    $r = ObsS-Zet $null $mics
    Check ((ObsS-Tekst $r) -eq '3|1=Sam|2=Lisa' -and $o.Param.RecTracks -eq '49') "twee microfoons: spoor 5 en 6 erbij ($(ObsS-Tekst $r), masker $($o.Param.RecTracks))"
    Check ($o.Bron['Mic Sam']['5'] -and -not $o.Bron['Mic Sam']['6'] -and $o.Bron['Mic Lisa']['6'] -and -not $o.Bron['Spel']['5'] -and -not $o.Bron['Spel']['6']) 'op een microfoonspoor staat alleen die microfoon'
    Check (@($o.Bron.Keys | ? { -not $o.Bron[$_]['1'] }).Count -eq 0) 'spoor 1, het geluid van je stream, blijft zoals het was'
    Check ((ObsS-Tekst (ObsS-Zet $null $mics)) -eq '3|1=Sam|2=Lisa' -and $o.Param.RecTracks -eq '49') 'nog een keer instellen: zelfde uitkomst'
    Nieuw-Obs 'Advanced' '' '3'
    Check ((ObsS-Tekst (ObsS-Zet $null $mics)) -eq '4|2=Sam|3=Lisa' -and $o.Bron['Spel']['2']) 'spoor 2 (geluid voor de Twitch-video) blijft bestaan'
    Nieuw-Obs 'Simple' 'Stream' '1'; $r = ObsS-Zet $null $mics
    Check ($r.Fout -eq 'streamkwaliteit' -and $o.Param.RecTracks -eq '1' -and (ObsS-Melding $r) -match 'Hoge kwaliteit') 'opnemen in streamkwaliteit: niets veranderen, wel zeggen wat je moet doen'
    Nieuw-Obs 'Simple' 'Small' '1'; $o.Bezig = $true
    Check ((ObsS-Zet $null $mics).Fout -eq 'bezig' -and $o.Param.RecTracks -eq '1') 'tijdens opnemen: niets veranderen'
    Nieuw-Obs 'Simple' 'Small' '1'; $o.Param.RecFormat2 = 'flv'
    Check ((ObsS-Zet $null $mics).Fout -eq 'flv') 'flv: past maar een spoor in'
    Nieuw-Obs 'Simple' 'Small' '1'
    $r = ObsS-Zet $null @(@{ Bron = 'Weg'; Naam = 'Sam' }); Check ($r.Fout -eq 'weg' -and $o.Param.RecTracks -eq '1') 'bron bestaat niet meer: niets veranderen'
}

"=================== OBS koppelen ==================="
& {
    . (Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'obs-koppeling.ps1')
    $o = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-obs-test'
    Remove-Item -Recurse -Force $o -ErrorAction SilentlyContinue
    $prof = Join-Path (Join-Path (Join-Path $o 'basic') 'profiles') 'Mijn stream'
    New-Item -ItemType Directory -Force $prof, (Join-Path (Join-Path $o 'basic') 'profiles' | Join-Path -ChildPath 'Ander') | Out-Null
    # OBS 31 en nieuwer: gekozen profiel in user.ini (met BOM, zoals OBS het schrijft)
    [IO.File]::WriteAllText((Join-Path $o 'user.ini'), "[General]`r`nLanguage=nl-NL`r`n`r`n[Basic]`r`nProfile=Mijn stream`r`nProfileDir=Mijn stream`r`n", (New-Object Text.UTF8Encoding($true)))
    [IO.File]::WriteAllText((Join-Path $prof 'basic.ini'), "[Output]`r`nMode=Advanced`r`n`r`n[SimpleOutput]`r`nFilePath=C:/Users/Sam/Videos`r`n`r`n[AdvOut]`r`nRecType=Standard`r`nRecFilePath=D:/Opnames/Stream/`r`nRecRB=true`r`n")
    $op = Lees-ObsOpname $o
    $sep = [IO.Path]::DirectorySeparatorChar
    Check ($op.Profiel -eq 'Mijn stream' -and $op.Modus -eq 'Advanced') 'gekozen OBS-profiel uit user.ini (OBS 31)'
    Check ($op.Map -eq ('D:' + $sep + 'Opnames' + $sep + 'Stream') -and $op.ReplayBuffer) "opnamemap uit geavanceerde uitvoer ($($op.Map)), replay-buffer aan"
    # Oudere OBS: global.ini, eenvoudige uitvoer, replay-buffer uit, andere bestandsnaam
    Remove-Item (Join-Path $o 'user.ini')
    [IO.File]::WriteAllText((Join-Path $o 'global.ini'), "[Basic]`r`nProfile=Mijn stream`r`n")
    [IO.File]::WriteAllText((Join-Path $prof 'basic.ini'), "[Output]`r`nMode=Simple`r`nFilenameFormatting=%CCYY%MM%DD`r`n`r`n[SimpleOutput]`r`nFilePath=C:/Users/Sam/Videos`r`n")
    $op = Lees-ObsOpname $o
    Check ($op.Map -eq ('C:' + $sep + 'Users' + $sep + 'Sam' + $sep + 'Videos') -and -not $op.ReplayBuffer) 'opnamemap uit eenvoudige uitvoer (global.ini, oudere OBS)'
    # Dubbele backslashes, zoals OBS ze soms opslaat (gezien op de stream-pc)
    [IO.File]::WriteAllText((Join-Path $prof 'basic.ini'), "[Output]`r`nMode=Simple`r`nFilenameFormatting=%CCYY%MM%DD`r`n`r`n[SimpleOutput]`r`nFilePath=C:\\Users\\Sam\\Videos`r`n")
    Check ((Lees-ObsOpname $o).Map -eq 'C:\Users\Sam\Videos') 'opnamemap met dubbele backslashes wordt een gewoon pad'
    Check ((Schoon-Pad '\\\\nas\\clips') -eq '\\nas\clips' -and (Schoon-Pad '\\nas\clips') -eq '\\nas\clips' -and (Schoon-Pad 'D:\Opnames') -eq 'D:\Opnames' -and (Schoon-Pad '') -eq '') 'netwerkmap en gewoon pad blijven kloppen'
    # WebSocket staat uit en het bestand bestaat nog niet: Kliplab zet hem aan met een wachtwoord
    $ws = Lees-ObsWebsocket $o
    Check (-not $ws.Gevonden -and -not $ws.Aan) 'geen WebSocket-instellingen: niet gevonden'
    $k = Koppel-Obs -ObsMap $o -ZetWebsocketAan -ObsExe ''
    Check ($k.WebsocketGewijzigd -and $k.Websocket.Aan -and $k.Websocket.WachtwoordNodig -and $k.Websocket.Wachtwoord.Length -eq 20 -and $k.Websocket.Poort -eq 4455) 'WebSocket aangezet, met nieuw wachtwoord van 20 tekens'
    Check (@($k.LetOp | Where-Object { $_ -match 'replay-buffer' }).Count -eq 1 -and @($k.LetOp | Where-Object { $_ -match '%CCYY%MM%DD' }).Count -eq 1) 'let op: replay-buffer uit en andere bestandsnaam'
    # Bestaand wachtwoord en eigen poort blijven staan, andere instellingen ook
    $wsPad = Obs-WebsocketBestand $o
    [IO.File]::WriteAllText($wsPad, '{"alerts_enabled":true,"auth_required":true,"first_load":false,"server_enabled":false,"server_password":"geheim123","server_port":4460}')
    $ws = Zet-ObsWebsocketAan $o
    $j = Get-Content -LiteralPath $wsPad -Raw | ConvertFrom-Json
    Check ($ws.Aan -and $ws.Wachtwoord -eq 'geheim123' -and $ws.Poort -eq 4460 -and $j.alerts_enabled -eq $true) 'bestaand wachtwoord, poort en andere instellingen blijven staan'
    $b = [IO.File]::ReadAllBytes($wsPad)
    Check ($b[0] -eq [byte][char]'{') 'config.json zonder BOM (zoals OBS hem schrijft)'
    Check ((Obs-Profielmap (Join-Path $o 'bestaat-niet')) -eq $null) 'geen OBS-map: geen profiel'
    # Knop OBS koppelen: er staat al een wachtwoord (OBS maakt dat zelf), maar de WebSocket staat uit. Dan blijft de knop nodig.
    [IO.File]::WriteAllText($wsPad, '{"auth_required":true,"server_enabled":false,"server_password":"geheim123","server_port":4455}')
    $lc = Join-Path $o 'livecheck.json'
    Bewaar-ObsInLivecheck ([pscustomobject]@{ Websocket = (Lees-ObsWebsocket $o); ObsExe = '' }) $lc
    $cfg = Get-Content -LiteralPath $lc -Raw | ConvertFrom-Json
    $ww = Lees-LivecheckWachtwoord $cfg
    Check ($cfg.PasswordEnc -and $ww -eq 'geheim123') 'wachtwoord van de Live-check is terug te lezen'
    Check ((Obs-KoppelReden (Lees-ObsWebsocket $o) $cfg $ww) -match 'staat uit.*Sluit OBS') 'WebSocket uit, wachtwoord al bewaard: Kliplab vraagt nog steeds om OBS koppelen'
    $ws = Zet-ObsWebsocketAan $o
    Check ((Obs-KoppelReden $ws $cfg $ww) -eq '') 'WebSocket aan, zelfde poort en wachtwoord: OBS is gekoppeld'
    $ws.Poort = 4460
    Check ((Obs-KoppelReden $ws $cfg $ww) -match '4460.*4455') 'andere poort in OBS: opnieuw koppelen'
    $ws.Poort = 4455; $ws.Wachtwoord = 'nieuw456'
    Check ((Obs-KoppelReden $ws $cfg $ww) -match 'wachtwoord in OBS is veranderd') 'ander wachtwoord in OBS: opnieuw koppelen'
    $ws.WachtwoordNodig = $false
    Check ((Obs-KoppelReden $ws $cfg '') -eq '') 'OBS zonder wachtwoord: niets te koppelen'
    Check ((Obs-KoppelReden $null $null) -match 'Eerste keer' -and (Obs-KoppelReden (Lees-ObsWebsocket (Join-Path $o 'leeg')) ([pscustomobject]@{ ObsPort = 4455 })) -match 'Eerste keer') 'nog nooit gekoppeld: eerste keer'
    Check ((Lees-LivecheckWachtwoord ([pscustomobject]@{ PasswordEnc = 'kapot' })) -eq '') 'onleesbaar wachtwoord geeft geen fout'
    Remove-Item -Recurse -Force $o -ErrorAction SilentlyContinue
}

"=================== Verwijzingen naar menu's en knoppen ==================="
# Een melding als "Instellingen > Koppelingen > YouTube koppelen" moet kloppen met wat er echt in het venster staat.
& {
    $appMap = Join-Path (Join-Path $repo 'Kliplab') 'app'
    $venster = [IO.File]::ReadAllText((Join-Path $appMap 'Stream-app.ps1'), [Text.Encoding]::UTF8)
    $namen = @('Te keuren', 'Overgeslagen', 'Nog naar TikTok', 'Wachtrij', 'Alles', 'Deze pc', 'Clip-recept', 'kies een clip')
    foreach ($m in [regex]::Matches($venster, "(?:Menu-Item \$\w+|Menu-Knop|\bKnop|\bKaart|Nieuw-Vinkje|Veld \$\w+ '\w+') '((?:[^']|'')+)'")) { $namen += ($m.Groups[1].Value -replace "''", "'") }
    $namen = @($namen | Where-Object { $_.Trim().Length -gt 2 } | ForEach-Object { $_; ($_ -replace ' \(.*$', ''); ($_ -replace ':.*$', '') } | Select-Object -Unique | Sort-Object Length -Descending)
    # Menu's van OBS, Twitch, TikTok, Facebook en Meta: die staan niet in Kliplab.
    $anderen = '^(Stream\b|Uitvoer|Geavanceerd|Bedrijfsintegraties|Beveiliging|Privacy|Gekoppelde accounts|Connecties|Geldige OAuth)'
    $fout = @(); $aantal = 0
    foreach ($f in Get-ChildItem -LiteralPath $appMap -Filter *.ps1) {
        $nr = 0
        foreach ($regel in [IO.File]::ReadAllLines($f.FullName, [Text.Encoding]::UTF8)) {
            $nr++
            if ($regel -match 'YouTube instellen') { $fout += ('{0}:{1} YouTube instellen' -f $f.Name, $nr) }
            foreach ($m in [regex]::Matches($regel, '(?<!> )\b(Overzicht|Clips|Posten|Viraal|Instellingen) > ')) {
                $rest = $regel.Substring($m.Index + $m.Length) -replace "''", "'"
                if ($rest -cmatch $anderen) { continue }
                $aantal++
                if ($m.Groups[1].Value -eq 'Posten') { $fout += ('{0}:{1} de pagina heet Clips, niet Posten' -f $f.Name, $nr); continue }
                while ($true) {
                    $rest = $rest -replace '^lijst ', ''
                    $n = $namen | Where-Object { $rest.StartsWith($_, [StringComparison]::Ordinal) } | Select-Object -First 1
                    if (-not $n) { $fout += ('{0}:{1} > {2}' -f $f.Name, $nr, $rest.Substring(0, [math]::Min(50, $rest.Length))); break }
                    $rest = $rest.Substring($n.Length)
                    if (-not $rest.StartsWith(' > ')) { break }
                    $rest = $rest.Substring(3)
                }
            }
        }
    }
    Check ($aantal -gt 30 -and $fout.Count -eq 0) ('elke verwijzing naar een menu of knop bestaat ({0} nagekeken){1}' -f $aantal, $(if ($fout.Count) { ': ' + ($fout -join ' | ') } else { '' }))
    Check ($venster -match "knopAuto\.Text = 'Automatisch: op pauze'" -and $venster -match "menuAuto\.Items\.Add\('Verder posten'\)") 'de knop en het menu uit de pauzemelding bestaan'
    Check ([IO.File]::ReadAllText((Join-Path $appMap 'obs-sporen.ps1'), [Text.Encoding]::UTF8) -notmatch 'klik op OBS koppelen') 'microfoons apart: verwijst naar Onderhoud, want de knop OBS koppelen is dan meestal weg'
    Check ($venster -match "Menu-Item \`$menuOnderhoud 'OBS opnieuw koppelen'" -and $venster -match '\$Inst\.ObsGekoppeld = \[bool\]\$k\.Websocket\.Aan') 'OBS opnieuw koppelen kan altijd, en de stap is pas klaar als de WebSocket aan staat'
}

"=================== Alles in een Kliplab-map ==================="
& {
    . (Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'kliplab-map.ps1')
    $t = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-map-test'
    Remove-Item -Recurse -Force $t -ErrorAction SilentlyContinue
    $v = Join-Path $t 'Videos'; $bureau = Join-Path $t 'Desktop'; $km = Join-Path $v 'Kliplab'
    $inst = [ordered]@{ OpnameMap = $v; DataMap = (Join-Path $v 'Hele streams'); AiMap = (Join-Path $v 'AI-clips'); F9Map = (Join-Path $v 'F9-clips'); SocialsMap = (Join-Path $bureau 'Clips voor socials') }
    foreach ($d in @((Join-Path $inst.AiMap 'GTA 6'), (Join-Path $inst.DataMap 'Hulp'), (Join-Path $inst.SocialsMap 'Vandaag posten'))) { New-Item -ItemType Directory -Force $d | Out-Null }
    Set-Content -LiteralPath (Join-Path (Join-Path $inst.AiMap 'GTA 6') 'Replay 2026-12-01 20-00-00 moment 01.mp4') -Value 'x'
    Set-Content -LiteralPath (Join-Path (Join-Path $inst.SocialsMap 'Vandaag posten') '01 - Test - GTA 6.mp4') -Value 'x'
    Set-Content -LiteralPath (Join-Path $v '2026-12-01 20-00-00.mkv') -Value 'x'
    New-Item -ItemType Directory -Force $km | Out-Null; New-Item -ItemType Directory -Force (Join-Path $km 'AI-clips') | Out-Null   # lege doelmap mag
    $te = @(Kliplab-TeVerplaatsen $inst $km)
    Check ($te.Count -eq 4 -and @($te | Where-Object { -not $_.Bestaat }).Count -eq 1) 'vier mappen buiten de Kliplab-map, waarvan een (F9-clips) nog niet bestaat'
    $res = @(Verplaats-NaarKliplabmap $inst $km)
    Check (@($res | Where-Object { -not $_.Gelukt }).Count -eq 0) ('alles verplaatst ' + (@($res | Where-Object { -not $_.Gelukt } | ForEach-Object { $_.Fout }) -join '; '))
    Check ((Test-Path -LiteralPath (Join-Path (Join-Path (Join-Path $km 'AI-clips') 'GTA 6') 'Replay 2026-12-01 20-00-00 moment 01.mp4')) -and (Test-Path -LiteralPath (Join-Path (Join-Path (Join-Path $km 'Socials') 'Vandaag posten') '01 - Test - GTA 6.mp4')) -and (Test-Path -LiteralPath (Join-Path (Join-Path $km 'Werkbestanden') 'Hulp'))) 'clips, Vandaag posten en werkbestanden staan in de Kliplab-map'
    Check ((Test-Path -LiteralPath (Join-Path $v '2026-12-01 20-00-00.mkv')) -and $inst.OpnameMap -eq $v) 'OBS-opnames blijven waar ze zijn'
    Check ($inst.AiMap -eq (Join-Path $km 'AI-clips') -and $inst.SocialsMap -eq (Join-Path $km 'Socials') -and $inst.DataMap -eq (Join-Path $km 'Werkbestanden') -and $inst.F9Map -eq (Join-Path $km 'F9-clips')) 'instellingen wijzen naar de nieuwe mappen'
    Check (@(Kliplab-TeVerplaatsen $inst $km).Count -eq 0) 'daarna niets meer te verplaatsen'
    # Doelmap met inhoud: niet overschrijven, oude map blijft staan
    $inst2 = [ordered]@{ F9Map = (Join-Path $v 'Eigen F9') }
    New-Item -ItemType Directory -Force $inst2.F9Map | Out-Null; Set-Content -LiteralPath (Join-Path $inst2.F9Map 'a.mp4') -Value 'x'
    Set-Content -LiteralPath (Join-Path (Join-Path $km 'F9-clips') 'b.mp4') -Value 'x' -ErrorAction SilentlyContinue
    if (-not (Test-Path -LiteralPath (Join-Path $km 'F9-clips'))) { New-Item -ItemType Directory -Force (Join-Path $km 'F9-clips') | Out-Null; Set-Content -LiteralPath (Join-Path (Join-Path $km 'F9-clips') 'b.mp4') -Value 'x' }
    $res2 = @(Verplaats-NaarKliplabmap $inst2 $km)
    Check ($res2.Count -eq 1 -and -not $res2[0].Gelukt -and (Test-Path -LiteralPath (Join-Path $inst2.F9Map 'a.mp4')) -and $inst2.F9Map -eq (Join-Path $v 'Eigen F9')) 'doelmap niet leeg: niets overschreven, instelling ongewijzigd'
    # Clip-poster met eigen clipsmap op de oude plek
    $pc = Join-Path $t 'poster.json'
    Set-Content -LiteralPath $pc -Value ('{"Versie":5,"ClipsMap":' + (ConvertTo-Json (Join-Path $bureau 'Clips voor socials')) + '}') -Encoding UTF8
    Check ((Zet-PosterClipsmap (Join-Path $bureau 'Clips voor socials') (Join-Path $km 'Socials') $pc) -and ((Get-Content -LiteralPath $pc -Raw | ConvertFrom-Json).ClipsMap -eq (Join-Path $km 'Socials'))) 'clipsmap van de Clip-poster omgezet'
    Remove-Item -Recurse -Force $t -ErrorAction SilentlyContinue
}

"=================== Live-check: titel, categorie en labels op Twitch ==================="
& {
    . (Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'twitch-kanaal.ps1')
    # Zoals op 29 december 2026 op het echte kanaal: drie keer dezelfde titel, met een drugs- en een geweldlabel.
    $i = '{"gevonden":true,"titel":"Kom gezellig zijn!","game":"Arma Reforger","labels":["DrugsIntoxication","MatureGame","ProfanityVulgarity","ViolentGraphic"],"vorige":["kom gezellig zijn","kom gezellig zijn","Kom gezellig zijn","iets anders"]}' | ConvertFrom-Json
    $r = @(Beoordeel-TwitchKanaal $i)
    Check (@($r | Where-Object { $_.Level -eq 'WARN' -and $_.Name -eq 'Twitch: steeds dezelfde titel' -and $_.Detail -match 'vorige 3 streams' }).Count -eq 1) 'zelfde titel als de vorige 3 streams: waarschuwing'
    Check (@($r | Where-Object { $_.Level -eq 'WARN' -and $_.Name -eq 'Twitch-label: drugs, alcohol of tabak en geweld' }).Count -eq 1) 'drugs- en geweldlabel: waarschuwing, zonder de labels die niets tegenhouden'
    Check (@($r | Where-Object { $_.Name -eq 'Twitch-categorie' -and $_.Level -eq 'INFO' -and $_.Detail -match '^Arma Reforger\.' }).Count -eq 1) 'categorie wordt getoond'
    $r = @(Beoordeel-TwitchKanaal $i @('DrugsIntoxication', 'ViolentGraphic'))
    Check (@($r | Where-Object { $_.Name -like 'Twitch-label*' -and $_.Level -eq 'INFO' }).Count -eq 1) 'label waar je al voor gewaarschuwd bent: gewone mededeling'
    $r = @(Beoordeel-TwitchKanaal $i @('ViolentGraphic'))
    Check (@($r | Where-Object { $_.Name -like 'Twitch-label*' -and $_.Level -eq 'WARN' }).Count -eq 1) 'nieuw label erbij: weer een waarschuwing'
    # Live: de stream van nu staat zelf al in de lijst
    $i.vorige = @('Kom gezellig zijn!', 'kom gezellig zijn', 'iets anders')
    Check (@(Beoordeel-TwitchKanaal $i -Live $true | Where-Object { $_.Name -eq 'Twitch-titel' -and $_.Level -eq 'OK' }).Count -eq 1) 'live: de stream van nu telt niet als vorige stream'
    $i.titel = 'Wie verliest doet de afwas'; $i.labels = @('MatureGame')
    $r = @(Beoordeel-TwitchKanaal $i)
    Check ($r.Count -eq 2 -and -not @($r | Where-Object { $_.Level -eq 'WARN' }).Count) 'nieuwe titel, geen zware labels: geen waarschuwing'
    $i.titel = ' '; $i.game = ''; $i.labels = @(); $i.vorige = @()
    $r = @(Beoordeel-TwitchKanaal $i)
    Check ($r.Count -eq 2 -and @($r | Where-Object { $_.Level -eq 'WARN' }).Count -eq 2) 'geen titel en geen categorie: twee waarschuwingen'
    $r = @(Beoordeel-TwitchKanaal ('{"gevonden":false}' | ConvertFrom-Json))
    Check ($r.Count -eq 1 -and $r[0].Level -eq 'INFO') 'kanaal niet gevonden: mededeling'
    Check (@(Beoordeel-TwitchKanaal $null).Count -eq 0) 'geen antwoord van de server: geen regel'
    Check ((TwitchKanaal-Naam 'https://www.twitch.tv/PlayingParentsNL') -eq 'playingparentsnl' -and (TwitchKanaal-Naam ' @Naam_1 ') -eq 'naam_1') 'kanaalnaam uit link of met @'
    # Oude server (kent /twitch/kanaal niet) of geen verbinding
    function Invoke-RestMethod { param($Uri, $TimeoutSec) throw '404' }
    Check ($null -eq (Haal-TwitchKanaal 'https://voorbeeld' 'naam')) 'server zonder deze functie: overslaan'
    function Invoke-RestMethod { param($Uri, $TimeoutSec) $script:gevraagd = $Uri; return ('{"gevonden":true,"titel":"a"}' | ConvertFrom-Json) }
    Check ((Haal-TwitchKanaal 'https://voorbeeld/' '@Naam').titel -eq 'a' -and $script:gevraagd -eq 'https://voorbeeld/twitch/kanaal?login=naam') 'vraagt de Kliplab-server naar het kanaal'
}

"=================== Live-check: Twitch en Kick (streambestemmingen) ==================="
& {
    . (Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'stream-bestemmingen.ps1')
    $om = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-bestemmingen-test'
    Remove-Item -Recurse -Force $om -ErrorAction SilentlyContinue
    $prof = Join-Path (Join-Path (Join-Path $om 'basic') 'profiles') 'Naamloos'
    $se = Join-Path (Join-Path (Join-Path (Join-Path (Join-Path $om 'plugin_config') 'obs-streamelements-core') 'scoped_config_storage') 'streamelements_multi-streaming') 'acc1'
    New-Item -ItemType Directory -Force $prof, $se, (Join-Path $om 'logs') | Out-Null
    # Zoals op de stream-pc: OBS stuurt zelf naar Twitch, StreamElements stuurt mee naar Kick (en nog een keer naar Twitch).
    '{"type":"rtmp_common","settings":{"service":"Twitch","server":"rtmp://ingest.global-contribute.live-video.net/app","key":"live_test"}}' | Set-Content -LiteralPath (Join-Path $prof 'service.json') -Encoding UTF8
    $dest = '[{"provider":"kick","displayName":"kanaal","outputs":[{"id":"k1-kick-1","type":"streaming","isEnabled":true,"streamingSettings":{"serverUrl":"rtmps://abc.global-contribute.live-video.net","streamKey":"sk_test"}}]},' +
            '{"provider":"twitch","displayName":"kanaal","outputs":[{"id":"t1-twitch-1","isEnabled":true,"streamingSettings":{"serverUrl":"rtmp://live.twitch.tv/app","streamKey":"live_test"}}]}]'
    [IO.File]::WriteAllText((Join-Path $se 'destinations.json'), [char]0xFEFF + $dest)
    $b = Lees-StreamBestemmingen $om $prof
    $kick = @($b | Where-Object { $_.Platform -eq 'Kick' })
    Check ($b.Count -eq 3 -and $kick.Count -eq 1 -and $kick[0].Via -eq 'StreamElements' -and $kick[0].Poort -eq 443 -and $kick[0].Sleutel) 'Twitch (OBS) en Kick (StreamElements) gevonden, met sleutel en poort'
    Check (@($b | Where-Object { $_.Platform -eq 'Twitch' -and $_.Via -eq 'OBS' -and $_.Poort -eq 1935 }).Count -eq 1) 'Twitch via OBS: rtmp-poort 1935'
    $altijd = { param($h, $p) $true }; $nooit = { param($h, $p) $false }
    $r = Beoordeel-Bestemmingen $b @('Twitch', 'Kick') -Bereikbaar $altijd
    Check (@($r | Where-Object { $_.Name -eq 'Kick: klaar' -and $_.Level -eq 'OK' }).Count -eq 1 -and @($r | Where-Object { $_.Name -eq 'Twitch: klaar' }).Count -eq 1) 'niet live: Twitch en Kick klaar'
    Check (@($r | Where-Object { $_.Level -eq 'WARN' -and $_.Name -match 'Twitch staat dubbel' }).Count -eq 1) 'Twitch dubbel (OBS en StreamElements): waarschuwing'
    $r = Beoordeel-Bestemmingen $b @('Twitch', 'Kick') -Bereikbaar $nooit
    Check (@($r | Where-Object { $_.Level -eq 'FAIL' -and $_.Name -match 'niet bereikbaar' }).Count -eq 2) 'server niet bereikbaar: rood'
    # Kick uit in StreamElements, of helemaal weg
    $b2 = @($b | ForEach-Object { $c = $_.PSObject.Copy(); if ($c.Platform -eq 'Kick') { $c.Aan = $false }; $c })
    Check (@(Beoordeel-Bestemmingen $b2 @('Twitch', 'Kick') -Bereikbaar $altijd | Where-Object { $_.Level -eq 'FAIL' -and $_.Name -eq 'Kick staat uit' }).Count -eq 1) 'Kick uitgezet in StreamElements: rood'
    $b3 = @($b | Where-Object { $_.Platform -ne 'Kick' })
    Check (@(Beoordeel-Bestemmingen $b3 @('Twitch', 'Kick') -Bereikbaar $altijd | Where-Object { $_.Level -eq 'FAIL' -and $_.Name -eq 'Kick: niet ingesteld' }).Count -eq 1) 'Kick verdwenen terwijl je er altijd naartoe streamt: rood'
    # Live, uit het OBS-logboek (zoals 17 december: alles goed; 18 december: Kick ging niet mee)
    $goed = @(
        "15:56:01.673: [rtmp stream: 'rtmp multitrack video'] Connecting to RTMP URL rtmp://ingest.global-contribute.live-video.net/app...",
        "15:56:03.098: [rtmp stream: 'rtmp multitrack video'] Connection to rtmp://ingest.global-contribute.live-video.net/app (1.2.3.4) successful",
        "15:56:03.114: [rtmp stream: 't1-twitch-1'] Connecting to RTMP URL rtmp://live.twitch.tv/app...",
        "15:56:03.114: [rtmp stream: 'k1-kick-1'] Connecting to RTMP URL rtmps://abc.global-contribute.live-video.net...",
        "15:56:03.115: ==== Streaming Start ===============================================",
        "15:56:04.244: [rtmp stream: 't1-twitch-1'] Connection to rtmp://live.twitch.tv/app failed: -3",
        "15:56:04.497: [rtmp stream: 'k1-kick-1'] Connection to rtmps://abc.global-contribute.live-video.net (1.2.3.5) successful") -join "`r`n"
    $log = Lees-StreamLog $goed
    $r = Beoordeel-Bestemmingen $b @('Twitch', 'Kick') -Bereikbaar $nooit -Log $log -Live $log.Live
    Check ($log.Live -and @($r | Where-Object { $_.Level -eq 'OK' -and $_.Name -eq 'Twitch: live' }).Count -eq 1 -and @($r | Where-Object { $_.Level -eq 'OK' -and $_.Name -eq 'Kick: live' }).Count -eq 1) 'live: Twitch en Kick komen aan (mislukte dubbele Twitch telt niet)'
    $zonderKick = ($goed -split "`r`n" | Where-Object { $_ -notmatch 'k1-kick-1' }) -join "`r`n"
    $log = Lees-StreamLog $zonderKick
    $r = Beoordeel-Bestemmingen $b @('Twitch', 'Kick') -Log $log -Live $log.Live
    Check (@($r | Where-Object { $_.Level -eq 'FAIL' -and $_.Name -eq 'Kick: niet live' -and $_.Detail -match 'StreamElements' }).Count -eq 1) 'live zonder Kick (zoals 18 december): rood, met uitleg'
    $log = Lees-StreamLog ($goed + "`r`n16:00:00.000: [rtmp stream: 'k1-kick-1'] Disconnected from rtmps://abc.global-contribute.live-video.net`r`n16:00:00.001: Output 'k1-kick-1': Reconnecting in 2.00 seconds..")
    Check (@(Beoordeel-Bestemmingen $b @('Kick') -Log $log -Live $log.Live | Where-Object { $_.Level -eq 'WARN' -and $_.Name -eq 'Kick: verbinding hapert' }).Count -eq 1) 'Kick valt weg en verbindt opnieuw: oranje'
    $log = Lees-StreamLog ($goed + "`r`n18:00:00.000: [rtmp stream: 'k1-kick-1'] User stopped the stream`r`n18:00:00.100: ==== Streaming Stop ================================================")
    Check (-not $log.Live) 'na Streaming Stop: niet meer live'
    $log = Lees-StreamLog ($goed + "`r`n18:00:00.000: [rtmp stream: 'k1-kick-1'] User stopped the stream`r`n18:00:00.001: [rtmp stream: 't1-twitch-1'] User stopped the stream`r`n18:00:00.002: [rtmp stream: 'rtmp multitrack video'] User stopped the stream")
    Check (-not $log.Live) 'alles gestopt en OBS dicht zonder Streaming Stop: niet meer live'
    # Elke regel apart door de pijplijn (niet als een blok)
    Check (@(Beoordeel-Bestemmingen $b @('Twitch', 'Kick') -Bereikbaar $altijd | Where-Object { $_.Level -eq 'OK' }).Count -eq 2 -and @(Beoordeel-Bestemmingen $b @('Twitch', 'Kick') -Bereikbaar $altijd).Count -eq 3) 'uitkomst: precies 3 losse regels (2 OK, 1 waarschuwing)'
    $log = Lees-StreamLog ($goed -replace "\(1\.2\.3\.5\) successful", 'failed: -2')
    Check (@(Beoordeel-Bestemmingen $b @('Kick') -Log $log -Live $log.Live | Where-Object { $_.Level -eq 'FAIL' -and $_.Detail -match 'foutcode -2' }).Count -eq 1) 'Kick weigert de stream: rood met foutcode'
    # Logboek lezen terwijl OBS er nog in schrijft
    $lp = Join-Path (Join-Path $om 'logs') '2026-12-19 22-00-00.txt'; Set-Content -LiteralPath $lp -Value $goed
    $fs = [IO.File]::Open($lp, 'Open', 'ReadWrite', 'ReadWrite')
    try { Check ((Lees-ObsLogboek $om) -match 'k1-kick-1') 'OBS-logboek lezen terwijl het open staat' } finally { $fs.Dispose() }
    # Geen streamsleutel, en een OBS zonder bestemmingen
    $b4 = @($b | ForEach-Object { $c = $_.PSObject.Copy(); if ($c.Platform -eq 'Kick') { $c.Sleutel = $false }; $c })
    Check (@(Beoordeel-Bestemmingen $b4 @('Kick') -Bereikbaar $altijd | Where-Object { $_.Level -eq 'FAIL' -and $_.Name -eq 'Kick: geen streamsleutel' }).Count -eq 1) 'geen streamsleutel: rood'
    Check (@(Beoordeel-Bestemmingen @() @()).Count -eq 1) 'niets ingesteld: een duidelijke regel'
    $lc = Get-Content -Raw -LiteralPath (Join-Path $repo 'Kliplab/app/StreamCheck.ps1')
    Check ($lc -match "stream-bestemmingen\.ps1" -and $lc -match 'Test-Bestemmingen' -and $lc -match "Key = 'plat'") 'Live-check gebruikt de Twitch/Kick-controle en heeft het instellingenveld'
    Check (-not ((Get-Content -Raw -LiteralPath (Join-Path $repo 'Kliplab/app/stream-bestemmingen.ps1')) -match 'streamKey\)\s*\+|Add-Result[^\r\n]*Sleutel\b')) 'streamsleutels komen nooit in de uitkomst'
    Remove-Item -Recurse -Force $om -ErrorAction SilentlyContinue
}

"=================== Alles heet Kliplab (namen en gegevens) ==================="
& {
    . (Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'kliplab-namen.ps1')
    $t = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-namen-test'
    Remove-Item -Recurse -Force $t -ErrorAction SilentlyContinue
    Check ((Is-Clipnaam 'Kliplab 2026-12-01 20-00-00 moment 01.mp4') -and (Is-Clipnaam 'Replay 2026-12-01 20-00-00.mp4') -and -not (Is-Clipnaam '01 - Titel - GTA 6.mp4')) 'clipnamen herkend (nieuw en oud)'
    Check ((Kliplab-Clipnaam 'Replay 2026-12-01 20-00-00 moment 01 - staand.mp4') -eq 'Kliplab 2026-12-01 20-00-00 moment 01 - staand.mp4') 'oude naam wordt Kliplab-naam'
    # Gegevensmap: %APPDATA%\ClipPoster gaat naar %APPDATA%\Kliplab\Posten, met inhoud
    $ad = Join-Path $t 'AppData'; New-Item -ItemType Directory -Force (Join-Path $ad 'ClipPoster') | Out-Null
    Set-Content -LiteralPath (Join-Path (Join-Path $ad 'ClipPoster') 'token.dat') -Value 'geheim'
    $pm = Kliplab-Gegevensmap 'Posten' 'ClipPoster' $ad
    Check ($pm -eq (Join-Path (Join-Path $ad 'Kliplab') 'Posten') -and (Test-Path -LiteralPath (Join-Path $pm 'token.dat')) -and -not (Test-Path -LiteralPath (Join-Path $ad 'ClipPoster'))) 'ClipPoster-gegevens (koppelingen) verhuisd naar Kliplab\Posten'
    Check ((Kliplab-Gegevensmap 'Live-check' 'StreamCheck' $ad) -eq (Join-Path (Join-Path $ad 'Kliplab') 'Live-check')) 'Live-check: nieuwe map ook zonder oude'
    # Clips: wat Kliplab maakte krijgt de nieuwe naam, teksten gaan mee; bestaande namen worden niet overschreven
    $ai = Join-Path $t 'AI-clips'; $soc = Join-Path $t 'Socials'; $vd = Join-Path $soc 'Vandaag posten'
    foreach ($d in @((Join-Path $ai '_Originelen'), $vd)) { New-Item -ItemType Directory -Force $d | Out-Null }
    Set-Content -LiteralPath (Join-Path $ai 'Replay 2026-12-01 20-00-00 moment 01.mp4') -Value 'a'
    Set-Content -LiteralPath (Join-Path (Join-Path $ai '_Originelen') 'Replay 2026-12-01 20-00-00 moment 02.mp4') -Value 'b'
    Set-Content -LiteralPath (Join-Path $soc 'Replay 2026-12-01 20-00-00 moment 01 - staand.mp4') -Value 'c'
    Set-Content -LiteralPath (Join-Path $soc 'Replay 2026-12-01 20-00-00 moment 03 - staand.mp4') -Value 'oud'
    Set-Content -LiteralPath (Join-Path $soc 'Kliplab 2026-12-01 20-00-00 moment 03 - staand.mp4') -Value 'nieuw'
    [IO.File]::WriteAllText((Join-Path $vd '01 - Titel - GTA 6.txt'), "Tekst #gta6`r`n---`r`nOrigineel: Replay 2026-12-01 20-00-00 moment 01`r`n")
    [IO.File]::WriteAllText((Join-Path $soc 'verwerkt.txt'), "Replay 2026-12-01 20-00-00 moment 01 (klaar)`n")
    $n = Zet-ClipnamenOm @($ai, $soc)
    Check ($n -eq 3) "drie clips hernoemd ($n)"
    Check ((Test-Path -LiteralPath (Join-Path $ai 'Kliplab 2026-12-01 20-00-00 moment 01.mp4')) -and (Test-Path -LiteralPath (Join-Path (Join-Path $ai '_Originelen') 'Kliplab 2026-12-01 20-00-00 moment 02.mp4')) -and (Test-Path -LiteralPath (Join-Path $soc 'Kliplab 2026-12-01 20-00-00 moment 01 - staand.mp4'))) 'AI-clips (ook in submappen) en staande clips heten Kliplab'
    Check ((Test-Path -LiteralPath (Join-Path $soc 'Replay 2026-12-01 20-00-00 moment 03 - staand.mp4')) -and ((Get-Content -LiteralPath (Join-Path $soc 'Kliplab 2026-12-01 20-00-00 moment 03 - staand.mp4')) -eq 'nieuw')) 'bestaande Kliplab-naam niet overschreven'
    Check (([IO.File]::ReadAllText((Join-Path $vd '01 - Titel - GTA 6.txt'))) -match 'Origineel: Kliplab 2026-12-01 20-00-00 moment 01' -and ([IO.File]::ReadAllText((Join-Path $soc 'verwerkt.txt'))) -match '^Kliplab ') 'teksten (Origineel-regel, verwerkt.txt) omgezet'
    Remove-Item -Recurse -Force $t -ErrorAction SilentlyContinue
}

"== Centrale koppeling (Kliplab-server)"
$env:CLIPPOSTER_TESTROOT = New-TestRoot 'clipposter-test-centraal'
. $src -GeenVenster
# Geen server bereikbaar en geen client_secret.json: duidelijke melding in plaats van een vastloper.
$KliplabServer = ''; $script:CentraalCfg = $null
$f = ''; try { [void](Get-ClientSecret) } catch { $f = $_.Exception.Message }
Check ($f -match 'YouTube is nog niet gekoppeld') 'zonder server en zonder eigen sleutel: melding'
# Server geeft de openbare ID's: YouTube gebruikt de centrale Kliplab-koppeling.
$script:CentraalCfg = [pscustomobject]@{ versie = 1; google_client_id = 'kliplab.apps.googleusercontent.com'; instagram_app_id = '123'; instagram_config_id = 'cfg'; tiktok_client_key = 'aw123'; tiktok_direct_post = $false }
$cl = Get-ClientSecret
Check ($cl.Centraal -and $cl.client_id -eq 'kliplab.apps.googleusercontent.com' -and -not $cl.client_secret) 'YouTube centraal: client-ID van de server, geen geheim in de app'
Check ((Test-Centraal 'instagram_app_id') -and -not (Test-Centraal 'onbekend')) 'Test-Centraal'
# Eigen client_secret.json gaat voor (zoals bij de eigenaar).
'{"installed":{"client_id":"eigen","client_secret":"geheim"}}' | Set-Content -LiteralPath $SecretFile
Check ((Get-ClientSecret).client_id -eq 'eigen') 'eigen client_secret.json gaat voor de centrale koppeling'
Remove-Item -LiteralPath $SecretFile
# TikTok: centraal zonder audit = inbox; met audit en video.publish = direct; eigen sleutels = direct.
Save-Koppeling $TikTokFile ([pscustomobject]@{ ClientKey = 'aw123'; Centraal = $true; Scope = 'user.info.basic,video.upload' })
Check ((Get-TikTokModus) -eq 'inbox') 'TikTok centraal zonder audit: naar inbox'
$script:CentraalCfg.tiktok_direct_post = $true
Check ((Get-TikTokModus) -eq 'inbox') 'TikTok: audit klaar maar nog oude koppeling zonder video.publish: inbox'
Save-Koppeling $TikTokFile ([pscustomobject]@{ ClientKey = 'aw123'; Centraal = $true; Scope = 'user.info.basic,video.upload,video.publish' })
Check ((Get-TikTokModus) -eq 'direct') 'TikTok centraal na audit: direct posten'
Save-Koppeling $TikTokFile ([pscustomobject]@{ ClientKey = 'eigen'; Goedgekeurd = $false })
Check ((Get-TikTokModus) -eq 'direct') 'TikTok eigen sleutels: postvenster zoals eerst'
Check ((Get-TikTokUitleg 'spam_risk_too_many_pending_share') -match 'inbox') 'uitleg bij volle TikTok-inbox'
# Instagram: Instagram Login gebruikt graph.instagram.com, de oude koppeling graph.facebook.com.
Check ((Get-InstaBasis ([pscustomobject]@{ Soort = 'instagram' })) -eq 'https://graph.instagram.com') 'Instagram Login: graph.instagram.com'
Check ((Get-InstaBasis ([pscustomobject]@{ AppId = '1' })) -eq 'https://graph.facebook.com') 'oude Instagram-koppeling: graph.facebook.com'
Check ((Get-InstaBasis ([pscustomobject]@{ Soort = 'unified' })) -eq 'https://graph.facebook.com') 'Unified login: graph.facebook.com'
Save-Koppeling $InstaFile ([pscustomobject]@{ Soort = 'unified'; IgId = '17841'; IgNaam = 'test'; Token = (Protect-Text 'bisu-1'); TokenVan = (Get-Date).ToUniversalTime().ToString('o'); TokenTot = ''; Auto = $true })
Check ((Get-InstaToken) -eq 'bisu-1') 'Unified login: token zonder einddatum gelezen'
Check (Test-InstaGekoppeld) 'Unified login telt als gekoppeld'
# Token dat nog lang geldig is: niet verlengen (geen internet nodig).
$nu = (Get-Date).ToUniversalTime()
Save-Koppeling $InstaFile ([pscustomobject]@{ Soort = 'instagram'; IgId = '17841'; IgNaam = 'test'; Token = (Protect-Text 'tok-123'); TokenVan = $nu.ToString('o'); TokenTot = $nu.AddDays(59).ToString('o'); Auto = $true })
Check ((Get-InstaToken) -eq 'tok-123') 'Instagram-token gelezen zonder verlengen'
Check (Test-InstaGekoppeld) 'Instagram Login telt als gekoppeld'
Save-Koppeling $InstaFile ([pscustomobject]@{ Soort = 'instagram'; IgId = '17841'; Token = (Protect-Text 'oud'); TokenVan = $nu.AddDays(-70).ToString('o'); TokenTot = $nu.AddDays(-1).ToString('o') })
Check ((Get-InstaToken) -eq '') 'verlopen Instagram-token: opnieuw koppelen nodig'
"== Instagram: mislukte post later nog een keer"
$ihMap = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-insta-herkansing'
New-Item -ItemType Directory -Force $ihMap | Out-Null
$ihNu = Get-Date '2026-12-18 12:00'
$ihDone = $script:Done
$script:Done = @{}
$ihClips = @()
foreach ($d in @(
    @{ k = 'oud';    yt = 'y1'; ig = '';    p = 1; dag = -5; mp4 = $true },
    @{ k = 'klaar';  yt = 'y2'; ig = '180'; p = 1; dag = -1; mp4 = $true },
    @{ k = 'vaak';   yt = 'y3'; ig = '';    p = 3; dag = -1; mp4 = $true },
    @{ k = 'nooit';  yt = 'y4'; ig = '';    p = 0; dag = -1; mp4 = $true },
    @{ k = 'weg';    yt = 'y5'; ig = '';    p = 1; dag = -2; mp4 = $false },
    @{ k = 'kans1';  yt = 'y6'; ig = '';    p = 2; dag = -2; mp4 = $true },
    @{ k = 'kans2';  yt = 'y7'; ig = '';    p = 1; dag = -1; mp4 = $true })) {
    $mp = Join-Path $ihMap ($d.k + '.mp4'); if ($d.mp4) { [IO.File]::WriteAllText($mp, 'x') } else { Remove-Item -LiteralPath $mp -ErrorAction SilentlyContinue }
    $script:Done[$d.k] = [pscustomobject]@{ youtube = $d.yt; instagram = $d.ig; instaPogingen = $d.p; datum = $ihNu.AddDays($d.dag).ToString('yyyy-MM-dd HH:mm') }
    $ihClips += [pscustomobject]@{ Key = $d.k; Mp4 = $mp; Title = 'Clip ' + $d.k; Game = 'GTA 6'; Text = 'tekst'; Instagram = $false }
}
$ih = Get-InstaHerkansing $ihClips '' $ihNu
Check ($ih -and $ih.Key -eq 'kans1') "de oudste mislukte post van de afgelopen 3 dagen ($($ih.Key)); niet: te oud, al gelukt, 3 keer geprobeerd, nooit geprobeerd of video weg"
Check ((Get-InstaHerkansing $ihClips 'kans1' $ihNu).Key -eq 'kans2') 'niet de clip die net gepost is'
# Send-InstaAuto: poging telt mee, en na de 3e mislukte poging een melding en niet meer proberen.
function Save-Status { }
function Reload-State { }
function Get-InstaToken { 'nep' }
$ihMeld = New-Object System.Collections.Generic.List[string]
function Send-Phone([string]$title, [string]$msg, [string]$prio = 'default') { $ihMeld.Add($title + ': ' + $msg) }
$ihJob = $InstaJob
$InstaJob = { 'FOUT|container maken: Er is een time-out opgetreden' }
Send-InstaAuto ($ihClips | ? Key -eq 'kans2') ([pscustomobject]@{ IgId = '1' })
Check ([int]$script:Done['kans2'].instaPogingen -eq 2 -and -not @($ihMeld | ? { $_ -match 'opgegeven' }).Count) 'mislukt: poging 2 onthouden, later nog een keer'
Send-InstaAuto ($ihClips | ? Key -eq 'kans1') ([pscustomobject]@{ IgId = '1' })
Check ([int]$script:Done['kans1'].instaPogingen -eq 3 -and @($ihMeld | ? { $_ -match 'opgegeven' -and $_ -match 'Clip kans1' }).Count -eq 1) 'na 3 keer: melding op de telefoon en niet meer proberen'
Check ((Get-InstaHerkansing $ihClips '' $ihNu).Key -eq 'kans2') 'opgegeven clip komt niet meer terug'
Check ([string]$script:Done['kans1'].instaFout -eq 'container maken: Er is een time-out opgetreden') 'de reden van de mislukte post is bewaard'
# Controle van de wachtrij noemt wat Kliplab niet meer vanzelf op Instagram zet: opgegeven, of na 3 dagen niet gelukt.
Save-Koppeling $InstaFile ([pscustomobject]@{ Soort = 'instagram'; IgId = '1'; Auto = $true })
$ihT = Get-InstaGemistTekst $ihClips $ihNu
Check ($ihT -match '^3 clips staan' -and $ihT -match '"Clip kans1" \(container maken: Er is een time-out opgetreden\)' -and $ihT -match '"Clip vaak" \(de reden staat in het logboek\)' -and $ihT -match '"Clip oud"') "controle zegt welke clips niet op Instagram staan en waarom ($ihT)"
Check ($ihT -notmatch 'Clip (kans2|klaar|nooit|weg)"') 'niet: komt nog aan de beurt, al gelukt of nooit geprobeerd'
Check ((Get-InstaGemistTekst $ihClips $ihNu.AddDays(20)) -eq '') 'na 2 weken noemt Kliplab ze niet meer'
Save-Koppeling $InstaFile ([pscustomobject]@{ Soort = 'instagram'; IgId = '1'; Auto = $false })
Check ((Get-InstaGemistTekst $ihClips $ihNu) -eq '') 'vanzelf naar Instagram staat uit: geen melding'
$ihK = Get-InstaFoutKort 'FOUT|Instagram kreeg de video niet verwerkt, ook niet in een kleinere versie. uploaden gaf 400: {"debug_info":{"type":"ProcessingFailedError"}}'
Check ($ihK -eq 'Instagram kreeg de video niet verwerkt, ook niet in een kleinere versie') "de reden is zonder technische tekst ($ihK)"
$InstaJob = { 'OK|1799|https://www.instagram.com/reel/abc/' }
Send-InstaAuto ($ihClips | ? Key -eq 'kans2') ([pscustomobject]@{ IgId = '1' })
Check ([string]$script:Done['kans2'].instaFout -eq '') 'gelukt: de reden is weer weg'
Check ([string]$script:Done['kans2'].instagram -eq '1799' -and $null -eq (Get-InstaHerkansing $ihClips '' $ihNu)) 'gelukt: Instagram-id bewaard, niets meer te herkansen'
$script:Done['kans2'].instagram = ''
$InstaJob = { 'OK|1800|https://www.instagram.com/reel/def/|proef|klein' }
Send-InstaAuto ($ihClips | ? Key -eq 'kans2') ([pscustomobject]@{ IgId = '1' })
Check ([string]$script:Done['kans2'].instagram -eq '1800' -and $script:Done['kans2'].proef -and @($ihMeld | ? { $_ -match 'reel/def' -and $_ -match '720p' }).Count -eq 1) 'kleinere versie als proefreel: onthouden, en de melding zegt dat hij in 720p staat'
$InstaJob = $ihJob; $script:Done = $ihDone
Remove-Item function:Save-Status, function:Reload-State, function:Get-InstaToken, function:Send-Phone -ErrorAction SilentlyContinue
Remove-Item -Recurse -Force $ihMap -ErrorAction SilentlyContinue

"=================== Uploaden met storingen (nep-server) ==================="
# De echte uploadtaken tegen een server die de verbinding laat vallen. Er mag nooit twee keer dezelfde video online komen.
$upMap = Join-Path ([IO.Path]::GetTempPath()) 'clipposter-test-upload'
Remove-Item -Recurse -Force $upMap -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force $upMap | Out-Null
$upVid = Join-Path $upMap 'clip.mp4'; $upTekst = -join (1..60000 | % { [char](97 + $_ % 26) }); [IO.File]::WriteAllText($upVid, $upTekst)
$upPoort = Join-Path $upMap 'poort.txt'
$upSrv = Start-Process -FilePath (Get-Command $py).Source -ArgumentList ('"{0}" "{1}"' -f (Join-Path $PSScriptRoot 'nep_upload_server.py'), $upPoort) -PassThru -RedirectStandardError (Join-Path $upMap 'fout.txt')
try {
    for ($i = 0; $i -lt 100 -and -not (Test-Path -LiteralPath $upPoort); $i++) { Start-Sleep -Milliseconds 200 }
    Check (Test-Path -LiteralPath $upPoort) 'nep-server gestart'
    $upUrl = 'http://127.0.0.1:' + ([IO.File]::ReadAllText($upPoort)).Trim()
    function Up([string]$scenario) { return [string](& $UploadJob 'token' $upVid '{"snippet":{}}' ($upUrl + '/' + $scenario) @(0, 0, 0) | Select-Object -Last 1) }
    function Up-Stand([string]$scenario) { return (Invoke-RestMethod -Uri ($upUrl + '/' + $scenario + '/stand')) }
    $o = Up 'goed'; $s = Up-Stand 'goed'
    Check ($o -eq 'OK|vid-goed|public|UC1|Kanaal' -and $s.online -eq 1 -and $s.vragen -eq 0 -and $s.binnen -ceq $upTekst) "gewone upload: $o"
    $o = Up 'weg'; $s = Up-Stand 'weg'
    Check ($o -like 'OK|vid-weg|*' -and $s.online -eq 1 -and $s.puts -eq 1 -and $s.begonnen -eq 1) "alles binnen maar geen antwoord: nagevraagd, niet nog een keer geupload ($o)"
    $o = Up 'deel'; $s = Up-Stand 'deel'
    Check ($o -like 'OK|vid-deel|*' -and $s.online -eq 1 -and $s.begonnen -eq 1 -and $s.puts -eq 2 -and $s.binnen -ceq $upTekst) "halverwege weg: alleen de rest gestuurd, video is heel ($o)"
    $o = Up 'niets'; $s = Up-Stand 'niets'
    Check ($o -like 'OK|vid-niets|*' -and $s.online -eq 1 -and $s.binnen -ceq $upTekst) "storing zonder iets bewaard: opnieuw vanaf het begin ($o)"
    $o = Up 'dood'; Check ($o -like 'STORING|*' -and (Up-Stand 'dood').vragen -eq 3) "internet blijft weg: storing, geen fout van de clip ($o)"
    $o = Up 'vergeten'; Check ($o -like 'STORING|*') "YouTube kent de upload niet meer: storing ($o)"
    $o = Up 'afgekeurd'; Check ($o -like 'FOUT|*invalidVideo*' -and (Up-Stand 'afgekeurd').puts -eq 1) 'video geweigerd: fout van de clip, niet blijven proberen'
    $o = Up 'init400'; Check ($o -like 'FOUT|*invalidTitle*') 'titel geweigerd: fout van de clip'
    foreach ($x in 'init503', 'init403') { $o = Up $x; Check ($o -like 'STORING|*') "$x : ligt niet aan de clip" }
    $o = [string](& $UploadJob 'token' $upVid '{}' 'http://127.0.0.1:9' @(0) | Select-Object -Last 1); Check ($o -like 'STORING|*') "geen verbinding: storing ($o)"
    $o = [string](& $UploadJob 'token' (Join-Path $upMap 'bestaat-niet.mp4') '{}' ($upUrl + '/goed') @(0) | Select-Object -Last 1); Check ($o -like 'FOUT|*') 'bestand weg: fout van de clip'
    # Zo start het venster hem: in een aparte taak.
    $upJob = Start-Job -ScriptBlock $UploadJob -ArgumentList 'token', $upVid, '{}', ($upUrl + '/taak')
    [void](Wait-Job $upJob -Timeout 60); $o = [string](Receive-Job $upJob | Select-Object -Last 1); Remove-Job $upJob -Force
    Check ($o -like 'OK|vid-taak|*') "ook in een achtergrondtaak ($o)"

    # Lange storing of pc uit: de volgende keer eerst kijken of de vorige upload toch gelukt is.
    $upBz = Join-Path (Join-Path $upMap 'uploads') 'x.json'
    function Later([string]$scenario, [string]$meta = '{"snippet":{}}', [string]$kanaal = 'UC1', [string]$vid = $upVid) { return [string](& $UploadJob 'token' $vid $meta ($upUrl + '/' + $scenario) @(0) $upBz $kanaal | Select-Object -Last 1) }
    function Weer-Aan([string]$scenario) { $null = Invoke-RestMethod -Uri ($upUrl + '/' + $scenario + '/aan') }
    function Nieuw-Bz { Remove-Item -LiteralPath $upBz -Force -ErrorAction SilentlyContinue }
    $o = Later 'later-alles'; Check ($o -like 'STORING|*' -and (Test-Path -LiteralPath $upBz)) "internet lang weg: adres van de upload bewaard ($o)"
    if ($env:OS -eq 'Windows_NT') { Check ([IO.File]::ReadAllText($upBz) -notmatch 'sessie') 'adres staat er niet leesbaar in' }
    $o = Later 'later-alles'; Check ($o -like 'STORING|kon niet nakijken*' -and (Up-Stand 'later-alles').begonnen -eq 1) "nog steeds weg: niet opnieuw beginnen ($o)"
    Weer-Aan 'later-alles'; $o = Later 'later-alles'; $s = Up-Stand 'later-alles'
    Check ($o -eq 'OK|vid-later-alles|public|UC1|Kanaal' -and $s.online -eq 1 -and $s.begonnen -eq 1 -and $s.puts -eq 1) "later toch gelukt: niet dubbel online ($o)"
    $o = Later 'later-alles' '{"snippet":{"title":"anders"}}'; Check ($o -like 'OK|vid-later-alles|*' -and (Up-Stand 'later-alles').begonnen -eq 1) 'ook als de titel intussen anders is'
    $upVid2 = Join-Path $upMap 'clip2.mp4'; [IO.File]::WriteAllText($upVid2, 'andere inhoud')
    $o = Later 'later-alles' '{"snippet":{}}' 'UC1' $upVid2; Check ($o -like 'OK|vid-later-alles|*' -and (Up-Stand 'later-alles').begonnen -eq 1) 'ook als de video intussen opnieuw gemaakt is'
    $o = Later 'later-alles' '{"snippet":{}}' 'UCander'; Check ((Up-Stand 'later-alles').begonnen -eq 2) 'ander YouTube-kanaal gekoppeld: nieuwe upload'
    Nieuw-Bz; $null = Later 'later-deel'; Weer-Aan 'later-deel'; $o = Later 'later-deel'; $s = Up-Stand 'later-deel'
    Check ($o -like 'OK|vid-later-deel|*' -and $s.begonnen -eq 1 -and $s.puts -eq 2 -and $s.binnen -ceq $upTekst) "later verder waar hij was, video is heel ($o)"
    Nieuw-Bz; $null = Later 'later-titel'; Weer-Aan 'later-titel'; $o = Later 'later-titel' '{"snippet":{"title":"anders"}}'; $s = Up-Stand 'later-titel'
    Check ($o -like 'OK|*' -and $s.begonnen -eq 2 -and $s.online -eq 1 -and $s.binnen -ceq $upTekst) "half verstuurd met een oude titel: opnieuw met de nieuwe ($o)"
    Nieuw-Bz; $null = Later 'later-kwijt'; Weer-Aan 'later-kwijt'; $o = Later 'later-kwijt'
    Check ($o -like 'OK|*' -and (Up-Stand 'later-kwijt').begonnen -eq 2) "YouTube kent hem niet meer: gewoon opnieuw ($o)"
    [IO.File]::WriteAllText($upBz, 'kapot'); $o = Later 'goed2'; Check ($o -like 'OK|vid-goed2|*') 'kapot bestand houdt posten niet tegen'

    # TikTok
    function Tt([string]$scenario, [string]$modus = 'direct', [string]$vid = $upVid) { return [string](& $TikTokJob 'token' $vid '{"title":"x"}' $modus ($upUrl + '/' + $scenario) @(0, 0) | Select-Object -Last 1) }
    $o = Tt 'tt-goed'; $s = Up-Stand 'tt-goed'; Check ($o -eq 'OK|p-tt-goed' -and $s.puts -eq 1 -and $s.status -eq 0) "TikTok gewoon ($o)"
    $o = Tt 'tt-inbox' 'inbox'; Check ($o -like 'OK|*') "TikTok naar de inbox ($o)"
    $o = Tt 'tt-weg'; $s = Up-Stand 'tt-weg'; Check ($o -eq 'OK|p-tt-weg' -and $s.puts -eq 1 -and $s.online -eq 1) "TikTok: alles binnen maar geen antwoord is niet mislukt ($o)"
    $o = Tt 'tt-dood'; Check ($o -eq 'ONZEKER|p-tt-dood') "TikTok: geen antwoord en niet na te vragen: onzeker, niet mislukt ($o)"
    $o = Tt 'tt-nee'; Check ($o -like 'FOUT|*400*' -and (Up-Stand 'tt-nee').puts -eq 1) "TikTok weigert de video: mislukt ($o)"
    $o = Tt 'tt-mislukt'; Check ($o -eq 'FOUT|spam_risk') "TikTok zegt zelf dat het mislukt is ($o)"
    $upGroot = Join-Path $upMap 'groot.mp4'; $gs = [IO.File]::Create($upGroot); $gs.SetLength(65MB); $gs.Dispose()
    $o = Tt 'tt-deel' 'direct' $upGroot; $s = Up-Stand 'tt-deel'
    Check ($o -eq 'OK|p-tt-deel' -and $s.online -eq 1 -and $s.begonnen -eq 1 -and $s.puts -eq 7 -and @($s.delen).Count -eq 6) "TikTok: alleen het deel dat wegviel gaat opnieuw ($o)"

    function Ig([string]$scenario) { return [string](& $InstaJob 'token' '77' $upVid "Lachen!`n#arma é" $true 'v25.0' ($upUrl + '/' + $scenario) 0 | Select-Object -Last 1) }
    $o = Ig 'ig-goed'; Check ($o -eq 'OK|1799|https://www.instagram.com/reel/abc/') "Instagram gewoon ($o)"
    $o = Ig 'ig-hapering'; Check ($o -like 'OK|1799|*') "Instagram: een hapering bij het verwerken is geen mislukte post ($o)"
    $o = Ig 'ig-toch'; Check ($o -eq 'OK|1801|https://www.instagram.com/reel/abc/' -and (Up-Stand 'ig-toch').online -eq 1) "Instagram: geen antwoord maar Reel staat er wel: telt als gelukt, met het goede nummer ($o)"
    $o = Ig 'ig-toch-zonder'; Check ($o -eq 'OK|geplaatst|') "Instagram: Reel staat er, nummer niet gevonden ($o)"
    $o = Ig 'ig-nee'; Check ($o -like 'FOUT|publiceren:*' -and (Up-Stand 'ig-nee').online -eq 0) "Instagram: echt niet geplaatst: mislukt ($o)"
    function IgP([string]$scenario) { return [string](& $InstaJob 'token' '77' $upVid 'Lachen!' $true 'v25.0' ($upUrl + '/' + $scenario) 0 '' $true | Select-Object -Last 1) }
    # Te zwaar voor Instagram: eerst nog een keer hetzelfde, daarna een kleinere versie (720p, 30 beelden per seconde).
    function IgZ([string]$scenario, [string]$video = $upVid, [string]$ff = '') { return [string](& $InstaJob 'token' '77' $video 'Lachen!' $true 'v25.0' ($upUrl + '/' + $scenario) 0 '' $false $ff | Select-Object -Last 1) }
    $o = IgZ 'ig-even'; $s = Up-Stand 'ig-even'
    Check ($o -eq 'OK|1799|https://www.instagram.com/reel/abc/' -and $s.ruploads -eq 2 -and $s.publiceer -eq 1) "Instagram: verwerken mislukt een keer, daarna gewoon in volle kwaliteit ($o)"
    $o = IgZ 'ig-kapot'; Check ($o -like 'FOUT|uploaden gaf 400*unauthorized*' -and (Up-Stand 'ig-kapot').ruploads -eq 1) "Instagram: een andere fout wordt niet herhaald ($o)"
    $o = IgZ 'ig-zonder'; Check ($o -like 'FOUT|*zonder ffmpeg*' -and (Up-Stand 'ig-zonder').publiceer -eq 0) "Instagram: te zwaar en geen ffmpeg: duidelijke melding ($o)"
    $igFf = [string](Find-Ffmpeg)
    if ($igFf) {
        $igVid = Join-Path $upMap "zware clip 'test'.mp4"; $igTmp = [IO.Path]::GetTempPath()
        & $igFf -nostdin -y -v error -f lavfi -i 'testsrc=s=1080x1920:r=60:d=1' -f lavfi -i 'sine=d=1' -c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac $igVid
        $o = IgZ 'ig-zwaar' $igVid $igFf; $s = Up-Stand 'ig-zwaar'
        Check ($o -eq 'OK|1799|https://www.instagram.com/reel/abc/|klein' -and $s.ruploads -eq 3 -and $s.publiceer -eq 1) "Instagram: te zwaar, de kleinere versie wordt geplaatst, een keer ($o)"
        $igInfo = & { $ErrorActionPreference = 'Continue'; & $igFf -nostdin -hide_banner -i (Join-Path $upMap 'ontvangen.mp4') 2>&1 | Out-String }   # Windows PowerShell 5.1 ziet stderr als fout
        Check ($igInfo -match '720x1280' -and $igInfo -match '\b30 fps' -and $igInfo -match 'Audio: aac') 'Instagram: de kleinere versie is 720x1280, 30 beelden per seconde, met geluid'
        $o = IgZ 'ig-status' $igVid $igFf; $s = Up-Stand 'ig-status'
        Check ($o -eq 'OK|1799|https://www.instagram.com/reel/abc/|klein' -and $s.ruploads -eq 3 -and $s.publiceer -eq 1) "Instagram: verwerken mislukt pas na het uploaden (status ERROR): ook dan de kleinere versie ($o)"
        $o = IgZ 'ig-nooit' $igVid $igFf; $s = Up-Stand 'ig-nooit'
        Check ($o -like 'FOUT|*ook niet in een kleinere versie*' -and $s.ruploads -eq 3 -and $s.publiceer -eq 0) "Instagram: ook de kleinere versie lukt niet: niets geplaatst ($o)"
        Check (-not @(Get-ChildItem -LiteralPath $igTmp -Filter 'kliplab-insta-*.mp4').Count) 'Instagram: de tijdelijke kleinere versie is opgeruimd'
    } else { '  (geen ffmpeg: kleinere versie voor Instagram niet getest)' }
    $o = IgP 'ig-proef'; $s = Up-Stand 'ig-proef'
    Check ($o -eq 'OK|1799|https://www.instagram.com/reel/abc/|proef' -and ($s.proef | ConvertFrom-Json).graduation_strategy -eq 'SS_PERFORMANCE' -and -not $s.feed) "Instagram: als proefreel ($o)"
    $o = IgP 'ig-geenproef'; $s = Up-Stand 'ig-geenproef'
    Check ($o -eq 'OK|1799|https://www.instagram.com/reel/abc/' -and $s.containers -eq 2 -and $s.online -eq 1 -and $s.feed -eq 'true') "Instagram: proefreel mag niet, dan een gewone Reel ($o)"
    Remove-Item function:IgP
    # De pc valt uit tijdens het plaatsen, of het internet blijft weg: de volgende keer eerst kijken of de Reel er al staat.
    $igBz = Join-Path (Join-Path $upMap 'uploads') 'x-insta.json'
    function IgL([string]$scenario, [string]$tekst = "Lachen!`n#arma é", [string]$account = '77') { return [string](& $InstaJob 'token' $account $upVid $tekst $true 'v25.0' ($upUrl + '/' + $scenario) 0 $igBz | Select-Object -Last 1) }
    function Ig-Weg { Remove-Item -LiteralPath $igBz -Force -ErrorAction SilentlyContinue }
    $o = IgL 'igl-toch'; Check ($o -like 'FOUT|publiceren:*' -and (Test-Path -LiteralPath $igBz)) "Instagram: weg tijdens het plaatsen, container bewaard ($o)"
    $o = IgL 'igl-toch'; Check ($o -like 'FOUT|kon niet nakijken*' -and (Up-Stand 'igl-toch').publiceer -eq 1 -and (Test-Path -LiteralPath $igBz)) "Instagram: nog steeds weg, niet nog een keer plaatsen ($o)"
    Weer-Aan 'igl-toch'; $o = IgL 'igl-toch' 'intussen andere tekst'; $s = Up-Stand 'igl-toch'
    Check ($o -eq 'OK|1801|https://www.instagram.com/reel/abc/' -and $s.online -eq 1 -and $s.publiceer -eq 1) "Instagram: Reel stond er al, niet dubbel, en niet het nummer van een andere clip met dezelfde tekst ($o)"
    Ig-Weg; $null = IgL 'igl-onbekend'; Weer-Aan 'igl-onbekend'; $o = IgL 'igl-onbekend'
    Check ($o -like 'OK|1801|*' -and (Up-Stand 'igl-onbekend').online -eq 1) "Instagram kent de container niet meer, Reel staat op het profiel ($o)"
    Ig-Weg; $null = IgL 'igl-weg'; Weer-Aan 'igl-weg'; $null = IgL 'igl-weg'
    Check ((Up-Stand 'igl-weg').publiceer -eq 2) 'Instagram kent de container niet meer en er staat niets op het profiel: opnieuw'
    Ig-Weg; $null = IgL 'igl-niet'; Weer-Aan 'igl-niet'; $null = IgL 'igl-niet'; $s = Up-Stand 'igl-niet'
    Check ($s.publiceer -eq 2 -and $s.online -eq 1) 'Instagram: vorige keer echt niet geplaatst, nu wel'
    Ig-Weg; $null = IgL 'igl-ander'; Weer-Aan 'igl-ander'; $null = IgL 'igl-ander' 'x' '88'
    Check ((Up-Stand 'igl-ander').publiceer -eq 2) 'Instagram: ander account gekoppeld, gewoon plaatsen'
    [IO.File]::WriteAllText($igBz, 'kapot'); $o = IgL 'ig-goed2'; Check ($o -like 'OK|1799|*') "Instagram: kapot bestand houdt posten niet tegen ($o)"
} finally { try { $upSrv.Kill() } catch { } }
Remove-Item function:Up, function:Up-Stand, function:Ig, function:IgL, function:Ig-Weg, function:Later, function:Weer-Aan, function:Nieuw-Bz, function:Tt -ErrorAction SilentlyContinue
Remove-Item -Recurse -Force $upMap -ErrorAction SilentlyContinue

# Een storing telt niet als fout van de clip; blijft het bij dezelfde clip misgaan, dan uiteindelijk wel.
$stDone = $script:Done; $script:Done = @{}
function Save-Status { }
function Reload-State { }
function Send-Phone([string]$title, [string]$msg, [string]$prio = 'default') { }
$m = ''; 1..6 | % { $m = Complete-Upload 'st1' 'GTA 6' 'STORING|geen verbinding' }
Check ([int]$script:Done['st1'].fouten -eq 0 -and [int]$script:Done['st1'].storingen -eq 6) '6 storingen: clip blijft in de wachtrij'
Check ($m -match 'ligt niet aan de clip' -and $m -notmatch 'STORING') "melding zegt waarom ($m)"
1..3 | % { $m = Complete-Upload 'st1' 'GTA 6' 'STORING|geen verbinding' }
Check ([int]$script:Done['st1'].fouten -eq 3 -and $m -match 'Overgeslagen') 'blijft het misgaan, dan wordt de clip na 9 keer toch overgeslagen'
$null = Complete-Upload 'st2' 'GTA 6' 'STORING|quotaExceeded'
Check (-not $script:Done.ContainsKey('st2')) 'daglimiet van YouTube telt niet mee'
$null = Complete-Upload 'st3' 'GTA 6' 'FOUT|invalidTitle'
Check ([int]$script:Done['st3'].fouten -eq 1) 'fout van de clip telt wel mee'
# Het bewaarde adres van een upload: blijft bij een storing, weg zodra het resultaat bekend is. Zo'n clip gaat voor.
$bzMap = Join-Path $script:AppDir 'uploads'; New-Item -ItemType Directory -Force $bzMap | Out-Null
function Bz([string]$key) { [IO.File]::WriteAllText((Get-UploadBezig $key), '{}') }
Bz 'st1'; $null = Complete-Upload 'st1' 'GTA 6' 'STORING|geen verbinding'; Check (Test-Path -LiteralPath (Get-UploadBezig 'st1')) 'storing: adres blijft bewaard'
$null = Complete-Upload 'st1' 'GTA 6' 'FOUT|invalidTitle'; Check (-not (Test-Path -LiteralPath (Get-UploadBezig 'st1'))) 'clip geweigerd: adres weg'
$bzQ = @([pscustomobject]@{ Key = 'st4' }, [pscustomobject]@{ Key = 'st5: "raar"' })
Check ($null -eq (Get-Afgebroken $bzQ)) 'geen afgebroken upload'
Bz 'st5: "raar"'; Check ((Get-Afgebroken $bzQ).Key -eq 'st5: "raar"') 'afgebroken upload gaat voor'
(Get-Item -LiteralPath (Get-UploadBezig 'st5: "raar"')).LastWriteTime = (Get-Date).AddDays(-8)
Check ($null -eq (Get-Afgebroken $bzQ) -and -not (Test-Path -LiteralPath (Get-UploadBezig 'st5: "raar"'))) 'na een week telt hij niet meer en wordt hij opgeruimd'
$ua = Get-UploadArgs ([pscustomobject]@{ Key = 'st4'; Mp4 = 'a.mp4' }) 'tok' '{}'
Check ($ua.Count -eq 7 -and $ua[3] -eq 'https://www.googleapis.com' -and @($ua[4]).Count -eq 6 -and $ua[5] -eq (Get-UploadBezig 'st4')) 'uploadtaak krijgt het adresbestand mee'
$igC = [pscustomobject]@{ Key = 'st4'; Title = 'Test'; Game = 'GTA 6'; Instagram = $false }
[IO.File]::WriteAllText((Get-InstaBezig 'st4'), '{}')
Check ((Get-InstaBezig 'st4') -ne (Get-UploadBezig 'st4') -and $null -eq (Get-Afgebroken $bzQ)) 'Instagram heeft een eigen bestand en telt niet als YouTube-upload'
$null = Complete-Insta $igC 'FOUT|publiceren: geen verbinding'; Check (Test-Path -LiteralPath (Get-InstaBezig 'st4')) 'Instagram mislukt: container blijft bewaard'
$null = Complete-Insta $igC 'OK|1801|'; Check (-not (Test-Path -LiteralPath (Get-InstaBezig 'st4')) -and [string]$script:Done['st4'].instagram -eq '1801') 'Instagram gelukt: container weg'
Remove-Item -Recurse -Force $bzMap -ErrorAction SilentlyContinue

# TikTok: een clip die verstuurd is maar niet bevestigd, wordt eerst nagekeken.
$ttC = [pscustomobject]@{ Key = 'tt1'; Title = 'Test'; TikTok = $false }; $ttAntw = 'PROCESSING_UPLOAD'
$ttEcht = ${function:Get-TikTokStatus}
function Get-TikTokStatus([string]$id) { if ($ttAntw -eq 'weg') { throw 'geen verbinding' }; return [pscustomobject]@{ status = $ttAntw; fail_reason = '' } }
Check ((Get-TikTokVorige $ttC) -eq 'vrij') 'TikTok: nog nooit gestuurd'
Set-TikTokBezig 'tt1' 'p1'
Check ([string]$script:Done['tt1'].ttId -eq 'p1' -and [string]$script:Done['tt1'].ttTijd) 'TikTok: verstuurde clip onthouden'
Check ((Get-TikTokVorige $ttC) -eq 'bezig') 'TikTok: nog bezig, eerst vragen'
$ttAntw = 'weg'; Check ((Get-TikTokVorige $ttC) -eq 'bezig' -and [string]$script:Done['tt1'].ttId -eq 'p1') 'TikTok: niet na te kijken, eerst vragen'
$ttAntw = 'SEND_TO_USER_INBOX'; Check ((Get-TikTokVorige $ttC) -eq 'inbox') 'TikTok: staat al in de inbox'
$ttAntw = 'PUBLISH_COMPLETE'; Check ((Get-TikTokVorige $ttC) -eq 'gepost' -and $ttC.TikTok -and $script:Done['tt1'].tiktok -and -not [string]$script:Done['tt1'].ttId) 'TikTok: toch gelukt, wordt genoteerd'
$ttC.Key = 'tt2'; Set-TikTokBezig 'tt2' 'p2'; $ttAntw = 'FAILED'
Check ((Get-TikTokVorige $ttC) -eq 'vrij' -and -not [string]$script:Done['tt2'].ttId) 'TikTok: echt mislukt, mag opnieuw'
Set-Item function:Get-TikTokStatus $ttEcht
$script:Done = $stDone
Remove-Item function:Save-Status, function:Reload-State, function:Send-Phone, function:Bz -ErrorAction SilentlyContinue
Remove-Item Env:CLIPPOSTER_TESTROOT


"Kluis (versleutelde geposte clips)"
$kluisSrc = Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'kluis.ps1'
$t=$null;$e=$null; [void][System.Management.Automation.Language.Parser]::ParseFile($kluisSrc,[ref]$t,[ref]$e)
Check ($e.Count -eq 0) "kluis.ps1 syntax ($($e.Count) fouten)"
$env:CLIPPOSTER_TESTROOT = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-kluis-test'
Remove-Item -Recurse -Force $env:CLIPPOSTER_TESTROOT -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $env:CLIPPOSTER_TESTROOT | Out-Null
$script:KluisHoofd = $null
. $kluisSrc
$kd = $env:CLIPPOSTER_TESTROOT
$ok = $true
foreach ($n in 0, 1, 16, 17, 1048576, 2097159) {
    $b = New-Object byte[] $n; (New-Object Random $n).NextBytes($b); [IO.File]::WriteAllBytes((Join-Path $kd 'a.mp4'), $b)
    Kluis-Versleutel (Join-Path $kd 'a.mp4') (Join-Path $kd 'a.kliplab')
    Kluis-Ontsleutel (Join-Path $kd 'a.kliplab') (Join-Path $kd 'b.mp4')
    if (-not [Linq.Enumerable]::SequenceEqual([byte[]][IO.File]::ReadAllBytes((Join-Path $kd 'b.mp4')), [byte[]]$b)) { $ok = $false }
}
Check $ok 'versleutelen en terug geeft precies hetzelfde bestand (0 B tot 2 MB)'
Check ((Test-KluisBestand (Join-Path $kd 'a.kliplab')) -and -not (Test-KluisBestand (Join-Path $kd 'a.mp4'))) 'kluisbestand herkend'
Check (Test-Path -LiteralPath $script:KluisSleutelPad) 'kluissleutel bewaard'
Check (-not ((Get-Content -Raw -LiteralPath $script:KluisSleutelPad) -match [regex]::Escape([Convert]::ToBase64String($script:KluisHoofd)))) 'kluissleutel staat niet leesbaar op schijf'
$x = [IO.File]::ReadAllBytes((Join-Path $kd 'a.kliplab')); $x[200] = $x[200] -bxor 1; [IO.File]::WriteAllBytes((Join-Path $kd 'c.kliplab'), $x)
$geweigerd = $false; try { Kluis-Ontsleutel (Join-Path $kd 'c.kliplab') (Join-Path $kd 'c.mp4') } catch { $geweigerd = $true }
Check ($geweigerd -and -not (Test-Path -LiteralPath (Join-Path $kd 'c.mp4'))) 'veranderd kluisbestand wordt geweigerd'
[IO.File]::WriteAllBytes((Join-Path $kd 'clip.mp4'), [byte[]](1..200))
$kp = Kluis-Opbergen (Join-Path $kd 'clip.mp4')
Check ($kp -like '*clip.mp4.kliplab' -and -not (Test-Path -LiteralPath (Join-Path $kd 'clip.mp4'))) 'opbergen: alleen nog de versleutelde versie'
$bk = Kluis-Bekijkpad $kp
Check ((Split-Path -Leaf $bk) -eq 'clip.mp4' -and (Get-Item -LiteralPath $bk).Length -eq 200) 'bekijken: tijdelijke kopie'
Kluis-Opruimen
Check (-not (Test-Path -LiteralPath $bk)) 'tijdelijke kopie opgeruimd'
$tz = Kluis-Terugzetten $kp
Check ((Split-Path -Leaf $tz) -eq 'clip.mp4' -and -not (Test-Path -LiteralPath $kp)) 'terugzetten uit de kluis'
$script:KluisHoofd = $null; Remove-Item -LiteralPath $script:KluisSleutelPad
$geweigerd = $false; try { Kluis-Ontsleutel (Join-Path $kd 'a.kliplab') (Join-Path $kd 'd.mp4') } catch { $geweigerd = $true }
Check $geweigerd 'andere sleutel (andere pc of account): geweigerd'
Remove-Item -Recurse -Force $kd -ErrorAction SilentlyContinue
Remove-Item Env:CLIPPOSTER_TESTROOT

"== Chat-hook (het chatbericht waar je op reageert in beeld)"
foreach ($cb in 'chat.ps1', 'chat-luisteraar.ps1') {
    $cbPad = Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') $cb
    $t=$null;$e=$null; [void][System.Management.Automation.Language.Parser]::ParseFile($cbPad,[ref]$t,[ref]$e)
    Check ($e.Count -eq 0) "$cb syntax ($($e.Count) fouten)"
}
& {
    . (Join-Path $repo 'Kliplab/app/maak-staand.ps1') -AlleenFuncties -Ffmpeg 'ffmpeg' -Ffprobe 'ffprobe'
    $cr = Chat-Regel '@badge-info=;color=#1E90FF;display-name=Piet_Jan;emotes=;tmi-sent-ts=1798620000000;user-id=1 :piet_jan!piet_jan@piet_jan.tmi.twitch.tv PRIVMSG #testkanaal :hoe word ik net zo goed als jij?'
    Check ($cr -and $cr.Naam -eq 'Piet_Jan' -and $cr.Kleur -eq '1E90FF' -and $cr.Tekst -eq 'hoe word ik net zo goed als jij?' -and $cr.Tijd.Kind -eq 'Utc' -and $cr.Tijd.Year -eq 2026) 'chatregel van Twitch gelezen (naam, kleur, tekst, tijd)'
    Check ($null -eq (Chat-Regel ':tmi.twitch.tv 001 justinfan123 :Welcome, GLHF!') -and $null -eq (Chat-Regel 'PING :tmi.twitch.tv') -and $null -eq (Chat-Regel '')) 'andere regels van de server zijn geen chatbericht'
    $cz = Chat-Regel ':kijker!kijker@kijker.tmi.twitch.tv PRIVMSG #testkanaal :zonder tags' ([datetime]'2026-12-30T10:00:00Z').ToUniversalTime()
    Check ($cz -and $cz.Naam -eq 'kijker' -and $cz.Kleur -eq '' -and $cz.Tijd.Hour -eq 10) 'chatregel zonder tags: naam uit de regel, tijd van nu'
    Check ((Chat-Kanaal '@PlayingParentsNL') -eq 'playingparentsnl' -and (Chat-Kanaal 'a b" -x') -eq '' -and (Chat-Kanaal '') -eq '') 'kanaalnaam: alleen letters, cijfers en _'
    $cMap = Join-Path ([IO.Path]::GetTempPath()) ('kliplab-chat-' + [guid]::NewGuid().ToString('N'))
    $t0 = ([datetime]'2026-12-29T23:59:50Z').ToUniversalTime()
    $cb = @(
        [pscustomobject]@{ Tijd = $t0.AddSeconds(-60); Naam = 'TeVroeg'; Kleur = ''; Tekst = 'waarom rijdt die vrachtwagen zo hard?' }
        [pscustomobject]@{ Tijd = $t0.AddSeconds(-20); Naam = 'Nightbot'; Kleur = ''; Tekst = 'Volg het kanaal voor meer vrachtwagen clips' }
        [pscustomobject]@{ Tijd = $t0.AddSeconds(-12); Naam = 'Sanne'; Kleur = 'FF0000'; Tekst = 'hallo allemaal' }
        [pscustomobject]@{ Tijd = $t0.AddSeconds(-8); Naam = 'Piet_Jan'; Kleur = '0000FF'; Tekst = 'rij die vrachtwagen eens van de brug af' }
        [pscustomobject]@{ Tijd = $t0.AddSeconds(15); Naam = 'Laat'; Kleur = ''; Tekst = 'haha die vrachtwagen ligt in het water' }
        [pscustomobject]@{ Tijd = $t0.AddSeconds(40); Naam = 'TeLaat'; Kleur = ''; Tekst = 'vrachtwagen brug water vrachtwagen' }
    )
    foreach ($b in $cb) { Chat-Schrijf $cMap $b }
    Check (@(Get-ChildItem -LiteralPath $cMap -File).Count -eq 2) 'berichten bewaard per dag (UTC)'
    $terug = Chat-Lees $cMap $t0.AddSeconds(-45) $t0.AddSeconds(30)
    Check ($terug.Count -eq 4 -and $terug[0].Naam -eq 'Nightbot' -and $terug[3].Naam -eq 'Laat' -and $terug[2].Tekst -eq 'rij die vrachtwagen eens van de brug af') 'berichten teruglezen tussen twee tijden, ook over middernacht'
    $gz = 'Oke Piet Jan wil dat ik die vrachtwagen van de brug af rij. Daar gaan we dan. Nee nee nee!'
    $k1 = Chat-Kies (Chat-Lees $cMap $t0.AddSeconds(-90) $t0.AddSeconds(60)) $gz $t0 $t0.AddSeconds(30) 'testkanaal'
    Check ($k1 -and $k1.Naam -eq 'Piet_Jan' -and $k1.Raak -ge 2) 'het bericht waar je op reageert gekozen (niet de bot, niet te vroeg, niet te laat)'
    Check ($null -eq (Chat-Kies $cb 'We gaan even tanken en dan door naar de stad.' $t0 $t0.AddSeconds(30) 'testkanaal')) 'gaat de clip nergens over uit de chat: geen chatbericht'
    Check ($null -eq (Chat-Kies $cb $gz $t0 $t0.AddSeconds(30) 'piet_jan')) 'een bericht van de streamer zelf telt niet'
    $vraag = @([pscustomobject]@{ Tijd = $t0.AddSeconds(-5); Naam = 'Kim'; Kleur = ''; Tekst = 'welke auto is dat?' })
    Check ((Chat-Kies $vraag 'Dit is de nieuwe auto die ik gekocht heb.' $t0 $t0.AddSeconds(20)).Naam -eq 'Kim' -and $null -eq (Chat-Kies @([pscustomobject]@{ Tijd = $t0.AddSeconds(-5); Naam = 'Kim'; Kleur = ''; Tekst = 'mooie auto zeg' }) 'Dit is de nieuwe auto die ik gekocht heb.' $t0 $t0.AddSeconds(20))) 'een vraag telt al bij 1 hetzelfde woord, een losse opmerking pas bij 2'
    $nee = { param($t, $n = 'Kim') -not (Chat-Geschikt ([pscustomobject]@{ Naam = $n; Tekst = $t })) }
    Check ((& $nee '!discord') -and (& $nee 'kijk op www.voorbeeld.nl voor gratis skins') -and (& $nee 'ok') -and (& $nee ('lang ' * 40)) -and (& $nee 'wat een kanker spel is dit') -and (& $nee 'leuke stream vandaag' 'StreamElements') -and (Chat-Geschikt ([pscustomobject]@{ Naam = 'Kim'; Tekst = 'leuke stream vandaag' }))) 'opdrachten, links, bots, grove en te korte of te lange berichten komen niet in beeld'
    Check ((Chat-AssKleur 'FFAA00' 'x') -eq '00AAFF' -and (Chat-AssKleur '' 'Kim') -eq (Chat-AssKleur '' 'kim') -and (Chat-AssKleur '' 'Kim') -match '^[0-9A-F]{6}$') 'kleur van de naam voor ASS (BBGGRR), zonder eigen kleur een vaste kleur per naam'
    $donker = Chat-AssKleur '000080' 'x'
    $lum = 0.299 * [Convert]::ToInt32($donker.Substring(4, 2), 16) + 0.587 * [Convert]::ToInt32($donker.Substring(2, 2), 16) + 0.114 * [Convert]::ToInt32($donker.Substring(0, 2), 16)
    Check ($lum -ge 140) "donkere naamkleur lichter gemaakt (helderheid $([Math]::Round($lum)))"
    $rg = @(Chat-Regels 'Piet_Jan' 'rij die vrachtwagen eens van de brug af en kijk wat er gebeurt')
    Check ($rg.Count -ge 2 -and $rg[0].StartsWith('Piet_Jan: ') -and -not @($rg | ? { $_.Length -gt 30 }).Count) "chatbericht in regels van hoogstens 30 tekens ($($rg -join ' | '))"
    $rl = @(Chat-Regels 'Kim' (('woord ' * 60).Trim()))
    Check ($rl.Count -eq 4 -and $rl[3].EndsWith('...')) 'heel lang bericht: 4 regels en dan ...'
    $w = @([pscustomobject]@{ w = 'Oke'; s = 0.5; e = 0.8 }, [pscustomobject]@{ w = 'vrachtwagen'; s = 1.0; e = 1.6 })
    $lay = Bepaal-Layout ([pscustomobject]@{ X = 1258; Y = 608; W = 658; H = 354 })
    $ac = Maak-Ass $w 'Piet_Jan: rij die vrachtwagen eens van de brug af' 3.2 $lay 'Arial Black' $ClipStijlen['reactie'] $null $null $false 18.0 $k1
    Check ($ac -match 'Style: Chat,Arial Black' -and $ac -match ('Dialogue: 1,0:00:00\.00,0:00:18\.00,Chat,.*\\pos\(540,' + $lay.HookY + '\).*\{\\1c&H[0-9A-F]{6}&\}Piet_Jan\{\\1c&HFFFFFF&\}: rij die')) 'chatbericht in beeld: naam in kleur, tekst wit, de hele clip'
    Check ($ac -notmatch ',Hook,' -and $ac -notmatch 'HookKlein' -and ([regex]::Matches($ac, ',Onder,')).Count -eq 2) 'met een chatbericht geen gewone hooktekst erbij; ondertitels blijven'
    $ap = Maak-Ass $w 'Piet_Jan: rij die vrachtwagen eens van de brug af' 3.2 $lay 'Arial Black' $ClipStijlen['reactie'] $null $null $true 18.0 $k1
    Check ($ap -match ',Chat,' -and $ap -notmatch 'Dialogue: [^\r\n]*,HookKlein,' -and $ap -match ',Balk,') 'Pro met chatbericht: geen dubbele titel, wel de voortgangsbalk'
    $az = Maak-Ass $w 'Hook' 3.2 $lay 'Arial Black' $ClipStijlen['reactie'] $null $null $false 18.0
    Check ($az -eq (Maak-Ass $w 'Hook' 3.2 $lay 'Arial Black' $ClipStijlen['reactie'] $null $null $false 18.0 $null) -and $az -notmatch 'Chat') 'zonder chatbericht: tekst precies zoals het was'
    $oud = Join-Path $cMap 'chat 2026-01-01.txt'; [IO.File]::WriteAllText($oud, 'x'); (Get-Item -LiteralPath $oud).LastWriteTime = (Get-Date).AddDays(-40)
    Chat-Opruimen $cMap
    Check (-not (Test-Path -LiteralPath $oud) -and @(Get-ChildItem -LiteralPath $cMap -File).Count -eq 2) 'chat ouder dan 30 dagen wordt weggegooid'
    # Uitzetten: het vinkje werkt meteen, en het meelezen stopt omdat het teken "live" weg is.
    $cCfg = Join-Path $cMap 'instellingen.json'
    $aanLeeg = Chat-Aan $cCfg
    [IO.File]::WriteAllText($cCfg, '{ "Hooktekst": true }'); $aanOud = Chat-Aan $cCfg
    [IO.File]::WriteAllText($cCfg, '{ "ChatHook": false }'); $uit = -not (Chat-Aan $cCfg)
    [IO.File]::WriteAllText($cCfg, '{ "ChatHook": true }'); $aan = Chat-Aan $cCfg
    Check ($aanLeeg -and $aanOud -and $uit -and $aan) 'chat-hook aan of uit: elke keer uit de instellingen gelezen, nooit gekozen is aan'
    [IO.File]::WriteAllText((Chat-HartslagPad $cMap), 'x'); Chat-Stop $cMap
    Check (-not (Test-Path -LiteralPath (Chat-HartslagPad $cMap)) -and @(Get-ChildItem -LiteralPath $cMap -Filter 'chat *.txt' -File).Count -eq 2) 'chat-hook uit: het meelezen stopt, bewaarde berichten blijven staan tot ze 30 dagen oud zijn'
    # De echte Bewaak-Chat uit de clip-hulp: opruimen gebeurt ook als de chat-hook uit staat en je niet live bent.
    $bcAst = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repo 'Kliplab/app/clip-hulp.ps1'), [ref]$null, [ref]$null).Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Bewaak-Chat' }, $true)
    if ($bcAst) {
        $hulpData = Join-Path $cMap 'Hulp'; $bcMap = Chat-Map $hulpData; New-Item -ItemType Directory -Force -Path $bcMap | Out-Null
        $chatCfgPad = $cCfg; [IO.File]::WriteAllText($cCfg, '{ "ChatHook": false }'); $script:chatOpruimen = Get-Date
        $bcOud = Join-Path $bcMap 'chat 2026-01-01.txt'; $bcNieuw = Join-Path $bcMap 'chat 2026-12-30.txt'
        foreach ($f in $bcOud, $bcNieuw, (Chat-HartslagPad $bcMap)) { [IO.File]::WriteAllText($f, 'x') }
        (Get-Item -LiteralPath $bcOud).LastWriteTime = (Get-Date).AddDays(-40)
        . ([scriptblock]::Create($bcAst.Extent.Text)); Bewaak-Chat
        Check (-not (Test-Path -LiteralPath $bcOud) -and (Test-Path -LiteralPath $bcNieuw) -and -not (Test-Path -LiteralPath (Chat-HartslagPad $bcMap))) 'chat-hook uit: oude berichten gaan toch na 30 dagen weg en het meelezen stopt'
    } else { Check $false 'clip-hulp: Bewaak-Chat ontbreekt' }
    # De clip-hulp is lang bezig (geluid uit een grote opname, clips maken): het meelezen houdt zichzelf aan zolang je live bent.
    $cvMap = Join-Path $cMap 'verleng'; $cvOpn = Join-Path $cMap 'opnames'; New-Item -ItemType Directory -Force -Path $cvMap, $cvOpn | Out-Null
    $cvTeken = Chat-HartslagPad $cvMap; $cvCfg = Join-Path $cMap 'inst-verleng.json'; $cvOpname = Join-Path $cvOpn '2026-12-30 19-05-11.mkv'
    $cvOud = { [IO.File]::WriteAllText($cvTeken, 'x'); (Get-Item -LiteralPath $cvTeken).LastWriteTime = (Get-Date).AddMinutes(-8) }
    $cvVers = { ((Get-Date) - (Get-Item -LiteralPath $cvTeken).LastWriteTime).TotalMinutes -lt 1 }
    $script:cvGevraagd = 0; $cvLive = { $script:cvGevraagd++; $true }
    [IO.File]::WriteAllText($cvCfg, '{"ChatHook":true}'); [IO.File]::WriteAllText($cvOpname, 'x')
    . $cvOud; Check ((Chat-Verleng $cvMap $cvCfg $PID $cvOpn $cvLive) -and (. $cvVers)) 'chat: clip-hulp lang bezig en je bent live, dan leest Kliplab door'
    . $cvOud; Check (-not (Chat-Verleng $cvMap $cvCfg $PID $cvOpn { $false }) -and -not (. $cvVers)) 'chat: niet meer live, dan stopt het meelezen'
    Check (-not (Chat-Verleng $cvMap $cvCfg $PID $cvOpn { throw 'geen internet' }) -and -not (. $cvVers)) 'chat: niet te zien of je live bent, dan geen nieuw teken'
    $script:cvGevraagd = 0
    Check (-not (Chat-Verleng $cvMap $cvCfg 0 $cvOpn $cvLive) -and -not (Chat-Verleng $cvMap $cvCfg 2147483000 $cvOpn $cvLive)) 'chat: clip-hulp afgesloten, dan stopt het meelezen'
    [IO.File]::WriteAllText($cvCfg, '{"ChatHook":false}'); Check (-not (Chat-Verleng $cvMap $cvCfg $PID $cvOpn $cvLive)) 'chat: vinkje uit, dan stopt het meelezen'
    [IO.File]::WriteAllText($cvCfg, '{"ChatHook":true}'); (Get-Item -LiteralPath $cvOpname).LastWriteTime = (Get-Date).AddMinutes(-5)
    Check (-not (Chat-Verleng $cvMap $cvCfg $PID $cvOpn $cvLive) -and -not (Chat-Verleng $cvMap $cvCfg $PID '' $cvLive)) 'chat: OBS neemt niet meer op, dan stopt het meelezen'
    (Get-Item -LiteralPath $cvOpname).LastWriteTime = Get-Date; Remove-Item -LiteralPath $cvTeken -Force
    Check (-not (Chat-Verleng $cvMap $cvCfg $PID $cvOpn $cvLive) -and -not (Test-Path -LiteralPath $cvTeken) -and $script:cvGevraagd -eq 0) 'chat: weggehaald teken komt niet terug, en Kliplab vraagt dan ook niets op'
    Remove-Item -LiteralPath $cMap -Recurse -Force -ErrorAction SilentlyContinue
}
# Een instelling die maak-staand of de clip-hulp leest, moet Kliplab kennen: anders gooit hij hem weg zodra hij zijn eigen
# instellingen bewaart (dat gebeurde met ChatHook en ClaudeModel).
$saDef = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repo 'Kliplab/app/Stream-app.ps1'), [ref]$null, [ref]$null).Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Standaard-Instellingen' }, $true)
$saKent = @([regex]::Matches($saDef.Extent.Text, '(?m)^\s+([A-Za-z]+)\s*=') | ForEach-Object { $_.Groups[1].Value })
$saLeest = @(foreach ($f in 'maak-staand.ps1', 'clip-hulp.ps1') { [regex]::Matches([IO.File]::ReadAllText((Join-Path $repo ('Kliplab/app/' + $f))), "Uit-Cfg(?:Aan)? '([A-Za-z]+)'") | ForEach-Object { $_.Groups[1].Value } }) | Sort-Object -Unique
$saMist = @($saLeest | Where-Object { $saKent -notcontains $_ })
Check ($saLeest.Count -ge 10 -and $saMist.Count -eq 0) ('elke instelling die het maken van clips leest blijft bewaard in Kliplab (ontbreekt: ' + ($saMist -join ', ') + ')')
$msChat = [IO.File]::ReadAllText((Join-Path $repo 'Kliplab/app/maak-staand.ps1')); $chChat = [IO.File]::ReadAllText((Join-Path $repo 'Kliplab/app/clip-hulp.ps1'))
Check ($msChat -match "Uit-CfgAan 'ChatHook' \`$true" -and $msChat -match "hookSoort = 'chat'" -and $msChat -match '-not \$nieuweHook' -and $msChat -match 'chat = \$\(if \(\$chat -and \$assNaam\)') 'maak-staand: chat-hook staat aan, is uit te zetten, wijkt voor "andere hook" en staat in info.json'
Check ($chChat -match 'function Volg-Chat' -and $chChat -match 'if \(\$g\) \{ try \{ Volg-Chat \}' -and $chChat -match 'chat-luisteraar\.ps1') 'clip-hulp: chat meelezen alleen als je live bent'
$clChat = [IO.File]::ReadAllText((Join-Path $repo 'Kliplab/app/chat-luisteraar.ps1'))
$clMist = @([regex]::Matches([regex]::Match($chChat, '-File "\{0\}" -Kanaal[^'']+').Value, ' -([A-Z]\w+)') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -ne 'File' -and $clChat -notmatch ('\]\$' + $_ + '\b') })
Check ($chChat -match '-HulpPid \{3\}' -and $clMist.Count -eq 0) ('clip-hulp: geeft het meelezen door wat het nodig heeft (onbekend: ' + ($clMist -join ', ') + ')')
Check ([regex]::Matches($chChat, '(?m)^    Kijk-Live\r?$').Count -eq 3 -and $chChat -match 'Haal-Geluid; Kijk-Live; Zoek-Momenten; Kijk-Live;') 'clip-hulp: kijkt ook tussen lange stappen door of je live bent'
Check ($chChat -match 'if \(\(Lees-Wijziging \$lijst\) -ne \$voor\) \{ Kijk-Live; Maak-StaandeClip \$py \}' -and $chChat -notmatch '(?m)^\s*& \$staandScript') 'clip-hulp: kijkt ook tussen en tijdens staande clips door of je live bent'

"== Twitch-clips (rekenwerk: tijden, uitzending, titel)"
$twSrc = Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'twitch-clips.ps1'
$t=$null;$e=$null; [void][System.Management.Automation.Language.Parser]::ParseFile($twSrc,[ref]$t,[ref]$e)
Check ($e.Count -eq 0) "twitch-clips.ps1 syntax ($($e.Count) fouten)"
. $twSrc
Check ((Twitch-DuurSec '3h2m1s') -eq 10921 -and (Twitch-DuurSec '59s') -eq 59 -and (Twitch-DuurSec '45m') -eq 2700) 'duur van Twitch lezen (3h2m1s)'
$st = Twitch-Stuk 10 20; Check ($st[0] -eq 10 -and $st[1] -eq 20) 'kort stuk blijft zoals het is'
$st = Twitch-Stuk 0 2 ([double]::NaN) 30; Check ($st[0] -eq 0 -and $st[1] -eq 5) 'te kort: aangevuld tot 5 seconden'
$st = Twitch-Stuk 27 28 ([double]::NaN) 30; Check ($st[0] -eq 25 -and $st[1] -eq 30) 'te kort aan het eind van de bron: 5 seconden ervoor'
$st = Twitch-Stuk 0 100 80; Check ($st[0] -eq 35 -and $st[1] -eq 95) 'langer dan 60 s: rond het hoogtepunt, 15 s erna'
$st = Twitch-Stuk 0 100 5; Check ($st[0] -eq 0 -and $st[1] -eq 60) 'hoogtepunt vroeg: de eerste 60 seconden'
$st = Twitch-Stuk 0 100; Check ($st[0] -eq 5 -and $st[1] -eq 65) 'langer dan 60 s zonder hoogtepunt: rond het midden'
$tn = Twitch-TijdUitNaam 'Kliplab 2026-12-13 20-01-02 moment 03'
Check ($tn -eq [datetime]::new(2026, 12, 13, 20, 1, 2, [DateTimeKind]::Local).ToUniversalTime() -and $tn.Kind -eq 'Utc') 'tijd uit de naam (pc-tijd naar UTC)'
Check ($null -eq (Twitch-TijdUitNaam 'mijn video')) 'geen tijd in de naam: niets'
$w = Twitch-Venster ([datetime]::new(2026, 12, 13, 19, 0, 0, [DateTimeKind]::Utc)) 600 625
Check ($w.van -eq '2026-12-13T19:10:00.0Z' -and $w.tot -eq '2026-12-13T19:10:25.0Z') "moment in echte tijd ($($w.van) - $($w.tot))"
$vods = @([pscustomobject]@{ id = 'v13'; type = 'archive'; created_at = '2026-12-13T19:00:00Z'; duration = '3h0m0s' },
          [pscustomobject]@{ id = 'v10'; type = 'archive'; created_at = '2026-12-10T19:00:00Z'; duration = '2h0m0s' },
          [pscustomobject]@{ id = 'h1'; type = 'highlight'; created_at = '2026-12-11T19:00:00Z'; duration = '9h0m0s' })
function U([string]$s) { return (Twitch-IsoTijd $s) }
$r = Twitch-KiesVod $vods (U '2026-12-13T19:30:00Z') (U '2026-12-13T19:30:30Z')
Check ($r.Uitkomst -eq 'ok' -and $r.VodId -eq 'v13' -and $r.Offset -eq 1830 -and $r.Duur -eq 30) "moment in de uitzending: offset $($r.Offset) (eind van de clip), $($r.Duur) s"
$r = Twitch-KiesVod $vods (U '2026-12-13T18:59:50Z') (U '2026-12-13T19:00:20Z')
Check ($r.Uitkomst -eq 'ok' -and $r.Offset -eq 20 -and $r.Duur -eq 20) 'opname begon voor de stream: alleen het deel in de uitzending'
$r = Twitch-KiesVod $vods (U '2026-12-13T19:00:00Z') (U '2026-12-13T19:00:03Z')
Check ($r.Uitkomst -ne 'ok') 'minder dan 5 seconden in de uitzending: geen clip'
Check ((Twitch-KiesVod $vods (U '2026-12-01T20:00:00Z') (U '2026-12-01T20:00:30Z')).Uitkomst -eq 'verlopen') 'ouder dan de oudste uitzending: verlopen'
Check ((Twitch-KiesVod $vods (U '2026-12-13T22:30:00Z') (U '2026-12-13T22:30:30Z')).Uitkomst -eq 'later') 'na de laatste uitzending: later nog een keer kijken'
Check ((Twitch-KiesVod $vods (U '2026-12-11T20:00:00Z') (U '2026-12-11T20:00:30Z')).Uitkomst -eq 'geen') 'tussen twee uitzendingen (highlight telt niet): niet gestreamd'
Check ((Twitch-KiesVod $vods (U '2026-12-13T21:59:50Z') (U '2026-12-13T22:00:20Z')).Uitkomst -eq 'ok') 'moment net aan het eind van de uitzending: het deel dat erin zit'
Check ((Twitch-KiesVod @() (U '2026-12-13T19:30:00Z') (U '2026-12-13T19:30:30Z')).Uitkomst -eq 'later') 'nog geen enkele uitzending: later'
$emo = [char]::ConvertFromUtf32(0x1F602)
Check ((Twitch-Titel ("Papa neemt de trap $emo #gta6 #gaming`n`n#playingparentsnl")) -eq "Papa neemt de trap $emo") 'titel zonder hashtags'
Check ((Twitch-Titel "#gta6 #gaming") -eq 'Moment uit de stream') 'alleen hashtags: neutrale titel'
Check ((Twitch-Titel "Kijk https://twitch.tv/x nu | GTA 6") -eq 'Kijk nu | GTA 6') 'links eruit'
$lang = Twitch-Titel (('woord ' * 30) + $emo)
Check ($lang.Length -le 100 -and $lang.Length -ge 60 -and -not [char]::IsHighSurrogate($lang[$lang.Length - 1])) "lange titel ingekort tot hooguit 100 tekens ($($lang.Length))"

"== Twitch-clips maken (nep-Twitch, er gaat niets naar het echte Twitch)"
$env:CLIPPOSTER_TESTROOT = New-TestRoot 'clipposter-test-twitch'
. $src -GeenVenster
Check (-not (Test-TwitchGekoppeld) -and (Invoke-TwitchClips) -eq 0) 'niet gekoppeld: niets gedaan'
$script:CentraalCfg = [pscustomobject]@{ versie = 1; twitch_client_id = '' }
$f = ''; $script:HasGui = $true; try { [void](Connect-Twitch) } catch { $f = $_.Exception.Message }; $script:HasGui = $false
Check ($f -match 'Twitch koppelen kan nu niet') 'koppelen zonder Twitch op de server: duidelijke melding'
Save-Koppeling $TwitchFile ([pscustomobject]@{ ClientId = 'tw-id'; UserId = '4242'; Login = 'playingparentsnl'; Naam = 'playingparentsnl'; Auto = $true
    Access = (Protect-Text 'oud-token'); AccessTot = (Get-Date).ToUniversalTime().AddMinutes(-1).ToString('o'); Refresh = (Protect-Text 'ververs-1') })
Check ((Test-TwitchGekoppeld) -and (Test-TwitchAuto)) 'gekoppeld en vanzelf aan'
# Token verlopen: vernieuwen via de Kliplab-server.
function Invoke-KliplabServer([string]$pad, $body, [string]$token = '') { $script:twServer = @($pad, $body.refresh_token); return [pscustomobject]@{ access_token = 'nieuw-token'; refresh_token = 'ververs-2'; expires_in = 14000 } }
Check ((Get-TwitchToken) -eq 'nieuw-token' -and $script:twServer[0] -eq '/twitch/refresh' -and $script:twServer[1] -eq 'ververs-1') 'verlopen token vernieuwd via de Kliplab-server'
Check ((Get-Geheim (Get-Koppeling $TwitchFile) 'Refresh') -eq 'ververs-2' -and (Get-TwitchToken) -eq 'nieuw-token') 'nieuw token bewaard (versleuteld), daarna geen nieuwe vraag'
# Aanroepen naar Twitch: Client-Id en Bearer gaan mee, bij 401 een keer met een vers token.
$script:twIrm = New-Object System.Collections.Generic.List[object]
function Invoke-RestMethod { param($Uri, $Headers, $Method, $TimeoutSec)
    $script:twIrm.Add(@{ Uri = $Uri; Auth = $Headers.Authorization; Id = $Headers['Client-Id']; Method = $Method })
    if ($script:twIrm.Count -eq 1) { $e = New-Object Exception 'Unauthorized'; $e.Data['Code'] = 401; throw $e }
    return [pscustomobject]@{ data = @() } }
$tv = Invoke-TwitchApi 'Get' '/videos' ([ordered]@{ user_id = '4242'; type = 'archive'; first = 100 })
Check ($script:twIrm.Count -eq 2 -and $script:twIrm[1].Uri -eq 'https://api.twitch.tv/helix/videos?user_id=4242&type=archive&first=100' -and $script:twIrm[1].Id -eq 'tw-id' -and $script:twIrm[1].Auth -eq 'Bearer nieuw-token') 'Helix-aanroep met Client-Id en token; na 401 een keer opnieuw'
Remove-Item Function:Invoke-RestMethod
# Vernieuwen geweigerd (koppeling ingetrokken): opnieuw koppelen.
Save-Koppeling $TwitchFile ([pscustomobject]@{ ClientId = 'tw-id'; UserId = '4242'; Naam = 'playingparentsnl'; Auto = $true; Access = ''; AccessTot = ''; Refresh = (Protect-Text 'ingetrokken') })
function Invoke-KliplabServer([string]$pad, $body, [string]$token = '') { $e = New-Object Exception 'Invalid refresh token'; $e.Data['Code'] = 400; throw $e }
$f = ''; try { [void](Get-TwitchToken) } catch { $f = $_.Exception.Message }
Check ($f -match 'opnieuw gekoppeld' -and -not (Test-TwitchGekoppeld)) 'ingetrokken koppeling: melding opnieuw koppelen, telt niet meer als gekoppeld'
# Clips maken. Een opgeslagen uitzending die alle testclips van november bevat.
Save-Koppeling $TwitchFile ([pscustomobject]@{ ClientId = 'tw-id'; UserId = '4242'; Naam = 'playingparentsnl'; Auto = $true
    Access = (Protect-Text 'tok'); AccessTot = (Get-Date).ToUniversalTime().AddHours(3).ToString('o'); Refresh = (Protect-Text 'r') })
# Een AI-clip zonder info.json: tijd uit de kniplijst van de clip-hulp.
$knT = Get-KnipMap; New-Item -ItemType Directory -Force $knT | Out-Null
[IO.File]::WriteAllText((Join-Path $knT '2026-11-19 16-47-23.gedaan.txt'), "# lijst`n120.0;45.0;Kliplab 2026-11-19 16-47-23 moment 07.mp4;dood met reactie;10.0;20.0;0.800`n")
$cl7 = [pscustomobject]@{ Key = '2026-11-19 16-47-23 m07' }
$m7 = Get-TwitchMoment $cl7
$b7 = [datetime]::new(2026, 11, 19, 16, 47, 23, [DateTimeKind]::Local).ToUniversalTime().AddSeconds(120)
Check ($m7 -and $m7.Van -eq $b7.AddSeconds(3) -and $m7.Tot -eq $b7.AddSeconds(23)) "oudere AI-clip: moment uit de kniplijst ($($m7.Van) - $($m7.Tot))"
$mF9 = Get-TwitchMoment ([pscustomobject]@{ Key = '2026-11-08 20-14-16' })
$bF9 = [datetime]::new(2026, 11, 8, 20, 14, 16, [DateTimeKind]::Local).ToUniversalTime()
Check ($mF9 -and $mF9.Tot -eq $bF9 -and $mF9.Van -eq $bF9.AddSeconds(-30)) 'oudere F9-clip: de laatste 30 seconden voor het opslaan'
Check ($null -eq (Get-TwitchMoment ([pscustomobject]@{ Key = '2026-11-19 16-47-23 m99' }))) 'moment niet in de kniplijst: tijd onbekend'
$script:twPosts = New-Object System.Collections.Generic.List[object]
$script:twVids = @([pscustomobject]@{ id = '777'; type = 'archive'; created_at = '2026-11-01T00:00:00Z'; duration = '1000h0m0s' })
$script:twAntwoord = { param($q) [pscustomobject]@{ data = @([pscustomobject]@{ id = ('Clip' + $script:twPosts.Count); edit_url = 'x' }) } }
function Invoke-TwitchApi([string]$methode, [string]$pad, $query) {
    if ($pad -eq '/videos') { return [pscustomobject]@{ data = $script:twVids } }
    if ($pad -eq '/videos/clips' -and $methode -eq 'Post') { $script:twPosts.Add([ordered]@{} + $query); return (& $script:twAntwoord $query) }
    throw ('onverwacht: ' + $pad)
}
$proefOud = $Proef; $Proef = $true
$np = Invoke-TwitchClips 3
Check ($np -eq 3 -and $script:twPosts.Count -eq 0) 'proef: zegt wat er zou gebeuren, maakt geen Twitch-clips'
$Proef = $proefOud
$kand = @(Get-AllClips | Where-Object { -not $_.Zwak })
$n1 = Invoke-TwitchClips 100
Reload-State
$metClip = @($script:Done.Keys | Where-Object { [string]$script:Done[$_].twitch -like 'Clip*' })
Check ($n1 -ge 3 -and $n1 -eq $script:twPosts.Count -and $metClip.Count -eq $n1) "$n1 Twitch-clips gemaakt en per moment bewaard ($($kand.Count) clips in de lijst)"
$fout = @($script:twPosts | Where-Object { $_.broadcaster_id -ne '4242' -or $_.editor_id -ne '4242' -or $_.vod_id -ne '777' -or [double]$_.duration -lt 5 -or [double]$_.duration -gt 60 -or [int]$_.vod_offset -lt [double]$_.duration -or -not $_.title -or $_.title -match '#' -or $_.title.Length -gt 100 })
Check ($fout.Count -eq 0) 'elke aanvraag: eigen kanaal, juiste uitzending, 5-60 s, titel zonder hashtags'
$s7 = Get-State '2026-11-19 16-47-23 m07'
Check (-not $s7.twitch) 'moment zonder staande clip krijgt geen Twitch-clip'
$zw = @(Get-AllClips | Where-Object { $_.Zwak })
Check (@($zw | Where-Object { [string](Get-State $_.Key).twitch -like 'Clip*' }).Count -eq 0) 'zwakke clips (onder de viraal-score) niet naar Twitch'
Check ((Invoke-TwitchClips 100) -eq 0 -and $script:twPosts.Count -eq $n1) 'nog een keer: geen dubbele Twitch-clips'
# Afgekeurd bij het keuren: geen (openbare) Twitch-clip. Toch weer goed: dan alsnog.
$twAf = @(Get-AllClips | Where-Object { $_.Bron -eq 'Socials' -and -not $_.Gepost -and $metClip -contains $_.Key })[0]
$twAfNaam = ((Split-Path $twAf.Mp4 -Leaf) -replace '\s*-\s*staand\.mp4$', '')
Reload-State; (Get-State $twAf.Key).twitch = ''; Save-Status
[void](Telefoon-PcKeuze $script:TelefoonMap $SocialsDir $SocialsDir $twAfNaam 'afkeuren')
$twNa = Invoke-TwitchClips 100; Reload-State
Check ($twNa -eq 0 -and $script:twPosts.Count -eq $n1 -and -not [string](Get-State $twAf.Key).twitch) 'afgekeurde clip: geen Twitch-clip'
[void](Telefoon-PcKeuze $script:TelefoonMap $SocialsDir $SocialsDir $twAfNaam 'goed')
$twNa = Invoke-TwitchClips 100; Reload-State
Check ($twNa -eq 1 -and [string](Get-State $twAf.Key).twitch -like 'Clip*') 'daarna toch goedgekeurd: de Twitch-clip komt alsnog'
$n1 = $script:twPosts.Count
Remove-Item -LiteralPath (Telefoon-Pad $script:TelefoonMap), ((Telefoon-Pad $script:TelefoonMap) + '.vorige') -Force -ErrorAction SilentlyContinue
# Uitzending al weg (alleen een nieuwere): verlopen, en niet steeds opnieuw proberen.
$sleutelX = '2026-11-08 22-14-12'
Reload-State; (Get-State $sleutelX).twitch = ''; Save-Status
$script:twVids = @([pscustomobject]@{ id = '888'; type = 'archive'; created_at = '2026-12-01T00:00:00Z'; duration = '2h0m0s' })
[void](Invoke-TwitchClips 100); Reload-State
Check ((Get-State $sleutelX).twitch -eq 'verlopen' -or -not (@(Get-AllClips | Where-Object { $_.Key -eq $sleutelX })).Count) 'uitzending niet meer op Twitch: verlopen'
# AutoMod keurt de titel af: een keer met een neutrale titel.
$script:twVids = @([pscustomobject]@{ id = '777'; type = 'archive'; created_at = '2026-11-01T00:00:00Z'; duration = '1000h0m0s' })
$sleutelY = $metClip[0]; Reload-State; (Get-State $sleutelY).twitch = ''; Save-Status
$script:twAntwoord = { param($q) if ($script:twPosts.Count -eq $n1 + 1) { $e = New-Object Exception 'Twitch: title failed AutoMod checks'; $e.Data['Code'] = 400; throw $e }; [pscustomobject]@{ data = @([pscustomobject]@{ id = 'ClipNeutraal' }) } }
[void](Invoke-TwitchClips 1); Reload-State
Check ((Get-State $sleutelY).twitch -eq 'ClipNeutraal' -and $script:twPosts[-1].title -eq 'Moment uit de stream') 'titel afgekeurd door AutoMod: nog een keer met een neutrale titel'
# Andere fout: geteld, na 3 keer niet meer proberen.
Reload-State; (Get-State $sleutelY).twitch = ''; Save-Status
$script:twAntwoord = { param($q) $e = New-Object Exception 'Twitch: Internal Server Error'; $e.Data['Code'] = 500; throw $e }
foreach ($i in 1..4) { [void](Invoke-TwitchClips 1) }
Reload-State
Check ([int](Get-State $sleutelY).twitchFouten -eq 3 -and -not (Get-State $sleutelY).twitch) 'fout van Twitch: geteld, na 3 keer niet meer geprobeerd'
# Clips staan uit op het kanaal (403): stoppen, in het logboek met uitleg.
Reload-State; foreach ($k in @($script:Done.Keys)) { $sk = Get-State $k; $sk.twitch = ''; $sk.twitchFouten = 0 }; Save-Status
# Twitch zegt "te snel": even wachten en opnieuw; blijft het zo, dan stoppen zonder de clip een fout te geven.
$twW = $script:TwitchWacht; $script:TwitchWacht = 0; $script:twSnel = 0
$script:twAntwoord = { param($q) $script:twSnel++; if ($script:twSnel -eq 1) { $e = New-Object Exception 'Twitch: Request rate limited.'; $e.Data['Code'] = 429; throw $e }; [pscustomobject]@{ data = @([pscustomobject]@{ id = 'ClipSnel' }) } }
Check ((Invoke-TwitchClips 1) -eq 1 -and $script:twSnel -eq 2) 'Twitch: te snel, na even wachten lukt dezelfde clip alsnog'
$script:twSnel = 0; $script:twAntwoord = { param($q) $script:twSnel++; $e = New-Object Exception 'Twitch: Request rate limited.'; $e.Data['Code'] = 429; throw $e }
$snel0 = Invoke-TwitchClips 100; Reload-State
Check ($snel0 -eq 0 -and $script:twSnel -eq 2 -and @($script:Done.Keys | Where-Object { [int](Get-State $_).twitchFouten -gt 0 }).Count -eq 0) 'Twitch: blijft het te snel, dan stopt de ronde en telt het niet als fout van de clip'
$script:TwitchWacht = $twW
Reload-State; foreach ($k in @($script:Done.Keys)) { $sk = Get-State $k; $sk.twitch = ''; $sk.twitchFouten = 0 }; Save-Status
$voor = $script:twPosts.Count
$script:twAntwoord = { param($q) $e = New-Object Exception 'Twitch: clips are disabled'; $e.Data['Code'] = 403; throw $e }
Check ((Invoke-TwitchClips 100) -eq 0 -and $script:twPosts.Count -eq $voor + 1) 'clips uit op Twitch (403): na de eerste stoppen'
Check ((Get-Content -Raw -LiteralPath $LogFile) -match 'Uitzendingen opslaan') 'logboek zegt wat je op Twitch moet aanzetten'
# Automatisch posten doet Twitch eerst, ook als posten op pauze staat.
$script:twAntwoord = { param($q) [pscustomobject]@{ data = @([pscustomobject]@{ id = 'ClipAuto' }) } }
Set-Prop $script:Cfg 'AutoGepauzeerd' $true; Set-Prop $script:Cfg 'AutoReden' 'test'; Save-Cfg
$voor = $script:twPosts.Count
Invoke-AutoPost
Check ($script:twPosts.Count -gt $voor) 'Automatisch posten maakt Twitch-clips, ook als posten op pauze staat'
Set-TwitchAuto $false; $voor = $script:twPosts.Count
Reload-State; foreach ($k in @($script:Done.Keys)) { (Get-State $k).twitch = '' }; Save-Status
Invoke-AutoPost
Check ($script:twPosts.Count -eq $voor) 'vinkje Vanzelf uit: Automatisch posten maakt geen Twitch-clips'
# Slot: niet twee rondes tegelijk.
Set-Content -LiteralPath (Join-Path $AppDir 'twitch.lock') -Value '1'
Check ((Invoke-TwitchClips 100) -eq 0 -and $script:twPosts.Count -eq $voor) 'er loopt al een ronde: niets dubbel'
Remove-Item -LiteralPath (Join-Path $AppDir 'twitch.lock')
Remove-Item Function:Invoke-TwitchApi, Function:Invoke-KliplabServer
Remove-Item Env:CLIPPOSTER_TESTROOT

"== Beste clips met een klik naar TikTok (tiktok-beste.ps1)"
$env:CLIPPOSTER_TESTROOT = New-TestRoot 'clipposter-test-tiktok'
. $src -GeenVenster
$script:Cfg.NtfyTopic = 'nep'; Set-Prop $script:Cfg 'TelefoonIngesteld' $true; Save-Cfg
$tbAll = @(Get-AllClips | Where-Object { $_.Mp4 -and $_.Key -notlike 'onbekend:*' } | Select-Object -First 5)
Check ($tbAll.Count -eq 5) 'vijf testclips gevonden'
Reload-State; $i = 0
foreach ($c in $tbAll) { $i++; $s = Get-State $c.Key; $s.youtube = 'yt' + $i; $s.tiktok = $false; $s.datum = '2026-12-20 12:07' }
Save-Status
$tbK = @($tbAll | ForEach-Object { [string]$_.Key })
function Tb { return @(Get-TikTokBeste @(Get-AllClips | Where-Object { $tbK -contains [string]$_.Key }) | ForEach-Object { [string]$_.Clip.Key }) }
Check (@(Tb).Count -eq 5) 'zonder cijfers staan ze er ook (op viraal-score)'
# YouTube haalt hier altijd meer dan Instagram: een uitschieter op Instagram moet toch winnen.
$tbRij = { param($k, $yt, $ig) [pscustomobject]@{ Key = $k; Views = $yt; IgViews = $ig } }
Save-Cijfers @((& $tbRij $tbK[0] 900 10), (& $tbRij $tbK[1] 1000 100), (& $tbRij $tbK[2] 3000 10), (& $tbRij $tbK[3] 1000 0), (& $tbRij $tbK[4] 5 0))
$o = @(Tb)
Check ($o[0] -eq $tbK[1] -and $o[1] -eq $tbK[2] -and $o[4] -eq $tbK[4]) ('best bekeken Reel eerst, YouTube telt pas daarna: ' + ($o -join ' > '))
Save-Cijfers @((& $tbRij $tbK[1] 0 0))
Check ([int](Get-Cijfers).clips.($tbK[1]).ig -eq 100 -and [int](Get-Cijfers).clips.($tbK[1]).yt -eq 1000) 'een mislukte meting (0) wist de vorige weergaven niet'
Check ((Get-TikTokBesteTekst ([pscustomobject]@{ Ig = 100; Yt = 1000 })) -eq '100 keer bekeken op Instagram, 1000 keer bekeken op YouTube.') 'de weergaven staan erbij'
Set-TikTokNee $tbAll[1]; Check ((Tb) -notcontains $tbK[1] -and (Tb)[0] -eq $tbK[2]) 'Overslaan: volgende clip komt bovenaan'
# Cijfers hooguit een keer per dag ophalen.
$script:tbHaal = 0; function Get-YouTubeStats { $script:tbHaal++ }
Update-CijfersDagelijks; Check ($script:tbHaal -eq 0) 'verse cijfers: niet opnieuw ophalen'
Update-CijfersDagelijks (Get-Date).AddHours(21); Check ($script:tbHaal -eq 1) 'na een dag wel'
# Koppeling: een oude eigen app zonder goedkeuring telt niet als klaar.
Save-Koppeling $TikTokFile ([pscustomobject]@{ ClientKey = 'eigen'; Goedgekeurd = $false; Refresh = (Protect-Text 'r') })
Check ((Test-TikTokGekoppeld) -and -not (Test-TikTokKlaar)) 'oude eigen TikTok-app zonder goedkeuring: opnieuw koppelen'
Save-Koppeling $TikTokFile ([pscustomobject]@{ ClientKey = 'aw'; Centraal = $true; Scope = 'video.upload'; Refresh = (Protect-Text 'r') })
Check (Test-TikTokKlaar) 'goedgekeurde Kliplab-app: klaar'
# Versturen: geen vragen, clip gaat naar de inbox, tekst naar de telefoon, en hij verdwijnt uit de lijst maar niet uit de map.
function Get-TikTokToken { return 'nep' }
$script:tbUit = 'OK|pub1'; function Invoke-TikTokUpload([string]$token, [string]$mp4, $w) { $script:tbMp4 = $mp4; return $script:tbUit }
$script:PhoneLog = @()
$c = @(Get-AllClips | Where-Object { $_.Key -eq $tbK[2] })[0]; $r = Send-TikTokInboxStil $c
Check ($r.Ok -and $script:tbMp4 -eq $c.Mp4 -and [string]$script:Done[$tbK[2]].ttId -eq 'pub1' -and -not $script:Done[$tbK[2]].tiktok) "met een klik in de TikTok-inbox ($($r.Tekst))"
Check ((Tb) -notcontains $tbK[2] -and (Test-Path -LiteralPath $c.Mp4)) 'verstuurd: uit de lijst, video blijft staan'
$m = ([string]$script:PhoneLog[-1] -replace '^TikTok: ', '') | ConvertFrom-Json
Check ($m.topic -eq 'nep' -and $m.message -eq (Get-TikTokTekst $c) -and @($m.actions)[0].action -eq 'copy' -and @($m.actions)[0].value -eq $m.message) 'melding op de telefoon met de tekst en een knop om te kopieren'
$c5 = @(Get-AllClips | Where-Object { $_.Key -eq $tbK[4] })[0]
$script:tbUit = 'FOUT|spam_risk_too_many_pending_share x'; $r = Send-TikTokInboxStil $c5
Check (-not $r.Ok -and $r.Tekst -match '5 video' -and -not [string]$script:Done[$tbK[4]].ttId -and (Tb) -contains $tbK[4]) 'mislukt: reden in gewone taal, clip blijft in de lijst'
# Al 5 in de inbox: niet eens proberen.
$tbNu = Get-Date -Format 'yyyy-MM-dd HH:mm'
foreach ($k in 1..4) { $s = Get-State ('vol' + $k); Set-Prop $s 'ttId' ('v' + $k); Set-Prop $s 'ttTijd' $tbNu }; Save-Status
$tbStatusEcht = (Get-Item Function:Get-TikTokStatus).ScriptBlock; $script:tbKlaar = @()
function Get-TikTokStatus([string]$id) { return [pscustomobject]@{ status = $(if ($script:tbKlaar -contains $id) { 'PUBLISH_COMPLETE' } else { 'SEND_TO_USER_INBOX' }); fail_reason = '' } }
$script:tbMp4 = ''; $r = Send-TikTokInboxStil $c5
Check (-not $r.Ok -and -not $script:tbMp4 -and $r.Tekst -match 'inbox') 'TikTok-inbox vol (5): eerst afmaken, geen upload'
Check ((Get-TikTokInboxTel (Get-Date).AddHours(25)) -eq 0) 'na 24 uur telt de limiet niet meer mee'
# Intussen afgemaakt in de TikTok-app: meteen weer ruimte, niet pas na een uur.
$script:tbKlaar = @('v1')
$script:tbUit = 'OK|pub5'; $r = Send-TikTokInboxStil $c5
Check ($r.Ok -and $script:tbMp4 -eq $c5.Mp4 -and $script:Done['vol1'].tiktok) 'inbox leek vol, maar een clip is intussen gepost: versturen kan meteen'
# Een week niet afgemaakt: niet stil weg, maar terug in de lijst met uitleg.
Reload-State; Check ((Tb) -notcontains $tbK[4]) 'net verstuurd: niet in de lijst'
Set-Prop (Get-State $tbK[4]) 'ttTijd' ((Get-Date).AddDays(-8).ToString('yyyy-MM-dd HH:mm')); Save-Status
Check ((Tb) -contains $tbK[4]) 'na een week niet afgemaakt: terug in de lijst'
$b5 = @(Get-TikTokBeste @(Get-AllClips) | Where-Object { $_.Clip.Key -eq $tbK[4] })[0]
Check ((Get-TikTokBesteTekst $b5) -match 'Al eerder naar TikTok gestuurd \(\d{4}-\d\d-\d\d\), maar niet afgemaakt') "met uitleg erbij ($(Get-TikTokBesteTekst $b5))"
# Stond hij er toch al op, dan niet nog een keer sturen.
$script:tbKlaar = @('v1', 'pub5'); $script:tbMp4 = ''; $r = Send-TikTokInboxStil $b5.Clip
Check ($r.Ok -and -not $script:tbMp4 -and $script:Done[$tbK[4]].tiktok -and $b5.Clip.TikTok) 'staat al op TikTok: niet dubbel versturen, wel afvinken'
Set-Item Function:Get-TikTokStatus $tbStatusEcht
foreach ($k in 1..4) { $script:Done.Remove('vol' + $k) }; Save-Status
# Klembord bezet door een ander programma: opnieuw proberen, en nooit zeggen dat het gelukt is als dat niet zo is.
& {
    function Start-Sleep { }
    $kb = @{ Nu = ''; Bezet = 2; Stil = 0 }
    function Set-Clipboard { [CmdletBinding()] param([string]$Value) if ($kb.Bezet -gt 0) { $kb.Bezet--; throw 'klembord bezet' }; if ($kb.Stil -gt 0) { $kb.Stil--; return }; $kb.Nu = $Value }
    function Get-Clipboard { [CmdletBinding()] param([switch]$Raw) return $kb.Nu }
    $kbT = "Titel hier`r`n`r`n#gta6"
    Check ((Zet-Klembord $kbT) -eq $true -and $kb.Nu -eq $kbT) 'klembord even bezet: opnieuw geprobeerd en gekopieerd'
    $kb.Nu = 'oud'; $kb.Stil = 1
    Check ((Zet-Klembord $kbT) -eq $true -and $kb.Nu -eq $kbT) 'klembord nam de tekst niet aan zonder fout: ook opnieuw geprobeerd'
    $kb.Nu = 'oud'; $kb.Bezet = 99
    Check ((Zet-Klembord $kbT) -eq $false -and (Zet-Klembord '') -eq $false) 'klembord blijft bezet: Kliplab weet dat kopieren niet lukte'
}
# Afgemaakt in de TikTok-app: vanzelf afgevinkt en naar Gepost.
function Get-TikTokStatus([string]$id) { return [pscustomobject]@{ status = $script:tbSt; fail_reason = '' } }
$script:tbSt = 'SEND_TO_USER_INBOX'
Check ((Update-TikTokInbox) -eq 0 -and (Test-Path -LiteralPath $c.Mp4)) 'nog niet afgemaakt: blijft staan'
$script:tbSt = 'PUBLISH_COMPLETE'
Check ((Update-TikTokInbox) -eq 1 -and $script:Done[$tbK[2]].tiktok -and -not (Test-Path -LiteralPath $c.Mp4)) 'afgemaakt in TikTok: vanzelf afgevinkt en naar Gepost'
# Op Instagram beter dan YouTube: Instagram bepaalt. En wat de test op Instagram haalde mag meteen, ook voor het op YouTube staat.
$cT = @(Get-AllClips | Where-Object { $_.Key -eq $tbK[3] })[0]; $cT.Gepost = $false; $cT.Test = 'goed'; $cT.TestViews = 500
Check ((Test-NaarTikTok $cT) -and @(Get-TikTokBeste @($cT))[0].Ig -eq 500) 'test op Instagram gehaald: meteen in de TikTok-lijst, met de gemeten weergaven'
$cT.Test = 'loopt'; Check (-not (Test-NaarTikTok $cT)) 'test op Instagram loopt nog: nog niet in de TikTok-lijst'

# (Hierboven is $tbK[4] op TikTok afgevinkt. Voor het kiezen op de telefoon telt hij weer als nog niet verstuurd.)
Reload-State; $s4 = Get-State $tbK[4]; $s4.tiktok = $false; Set-Prop $s4 'ttId' ''; Set-Prop $s4 'ttTijd' ''; Save-Status

"== TikTok-clips uitkiezen in de telefoonapp"
$ttNode = Get-Command node -ErrorAction SilentlyContinue
if (-not $ttNode -or [version](((& node -v) -replace '^v', '') -replace '-.*$', '') -lt [version]'22.5') {
    if ($env:CI) { Check $false 'node 22.5+ nodig voor de TikTok-telefoontest' } else { '  OVERGESLAGEN: node 22.5+ ontbreekt' }
} else {
    $ttPoort = 18800 + (Get-Random -Maximum 90); $ttSrv = "http://127.0.0.1:$ttPoort"
    $ttUit = Join-Path $env:CLIPPOSTER_TESTROOT 'tt-uit.txt'
    $ttProc = Start-Process $ttNode.Source -ArgumentList @((Join-Path $repo 'server/test/telefoon-testserver.mjs'), $ttPoort) -PassThru -NoNewWindow -RedirectStandardOutput $ttUit -RedirectStandardError ($ttUit + '.fout')
    $ttServerOud = $KliplabServer
    try {
        $ttSessie = ''
        for ($i = 0; $i -lt 160 -and -not $ttSessie; $i++) {
            Start-Sleep -Milliseconds 250
            try { $fs = [IO.File]::Open($ttUit, 'Open', 'Read', 'ReadWrite'); try { if ((New-Object IO.StreamReader($fs)).ReadToEnd() -match 'KLAAR \d+ (\S+)') { $ttSessie = $Matches[1] } } finally { $fs.Dispose() } } catch { }
        }
        if (-not $ttSessie) { throw 'lokale server start niet' }
        $env:KLIPLAB_TELEFOON_SESSIE = $ttSessie; $KliplabServer = $ttSrv; $script:CentraalCfg = $null
        function Telefoon-Voorvertoning($ff, $bron, $doel) { $script:ttPrev++; [IO.File]::WriteAllBytes($doel, ([byte[]](0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70) + (New-Object byte[] 2000))); return $true }
        function Find-Ffmpeg { return 'nep' }
        $ttHead = @{ Authorization = "Bearer $ttSessie" }
        $ttLijst = { return @((Invoke-RestMethod "$ttSrv/telefoon/clips" -Headers $ttHead).clips | Sort-Object { [int]$_.info.plek }) }
        $ttKies = { param($key, $k) [void](Invoke-RestMethod -Method Post "$ttSrv/telefoon/keuze" -Headers $ttHead -ContentType 'application/json' -Body (@{ naam = 'TikTok ' + $key; keuze = $k } | ConvertTo-Json)) }
        $script:ttPrev = 0
        Check ((Sync-TikTokTelefoon) -eq '' -and (& $ttLijst).Count -eq 0) 'keuren op de telefoon staat uit: er gaat niets naar de telefoon'
        $ttT = Telefoon-Lees $script:TelefoonMap; $ttT.Aan = $true; $ttT.Map = $SocialsDir; Telefoon-Bewaar $script:TelefoonMap $ttT
        Set-TikTokNee @(Get-AllClips | Where-Object { $_.Key -eq $tbK[1] })[0] $false
        # Eerst een TikTok-versie laten maken; tot die er is staat er niets op de telefoon.
        $ttMap = Get-TikTokMap; $r0 = Sync-TikTokTelefoon
        $ttBrief = @(Get-ChildItem -LiteralPath (Join-Path $ttMap 'maken') -Filter '*.txt')
        Check ($ttBrief.Count -eq 4 -and (& $ttLijst).Count -eq 0 -and $r0 -match '4 TikTok-versies' -and [IO.File]::ReadAllText($ttBrief[0].FullName)) "eerst TikTok-versies laten maken ($r0)"
        Check ((Sync-TikTokTelefoon) -eq '') 'versies zijn bezig: niet nog eens vragen'
        # Een clip krijgt een versie, een andere kon niet gemaakt worden, de rest duurt te lang (briefje ouder dan een dag).
        $ttN = Join-Path $ttMap (Get-OriginalName $tbK[1])
        [IO.File]::WriteAllText(($ttN + ' - tiktok.mp4'), 'versie'); [IO.File]::WriteAllText(($ttN + ' - tekst.txt'), "Nieuwe titel hier`r`n`r`n#gta"); [IO.File]::WriteAllText(($ttN + ' - info.json'), '{"hook":"Nieuwe hook"}')
        Remove-Item -LiteralPath (Join-Path (Join-Path $ttMap 'maken') ((Get-OriginalName $tbK[1]) + '.txt'))
        [IO.File]::WriteAllText((Join-Path $ttMap ((Get-OriginalName $tbK[0]) + ' - niet.txt')), ''); Remove-Item -LiteralPath (Join-Path (Join-Path $ttMap 'maken') ((Get-OriginalName $tbK[0]) + '.txt'))
        foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $ttMap 'maken'))) { $f.LastWriteTime = (Get-Date).AddHours(-25) }
        $script:Cfg.NtfyTopic = 'proef-onderwerp'; $script:Cfg.TelefoonIngesteld = $true; Save-Cfg; $script:PhoneLog = @()
        $r1 = Sync-TikTokTelefoon; $l = & $ttLijst
        Check ($l[0].info.eigen -eq $true -and $l[0].titel -like 'Nieuwe titel hier*' -and $l[0].info.hook -eq 'Nieuwe hook' -and $l[1].info.eigen -ne $true) 'op de telefoon: de TikTok-versie met nieuwe titel en hooktekst; geen versie = de gewone clip'
        $ttMo = @($script:PhoneLog | Where-Object { $_ -like 'Moment *' })
        Check ($ttMo.Count -eq 1 -and $ttMo[0] -match '"delay":"\d{10}"' -and $ttMo[0] -match 'Er staan 4 clips klaar') "melding voor het postmoment staat klaar: $($ttMo -join ' | ')"
        Check ($l.Count -eq 4 -and $l[0].naam -eq ('TikTok ' + $tbK[1]) -and $l[0].info.doel -eq 'tiktok' -and $l[0].info.ig -eq 100 -and $l[0].info.tekst) "beste Reels staan op de telefoon, beste bovenaan ($r1)"
        Check ((Sync-TikTokTelefoon) -eq '' -and $script:ttPrev -eq 4) 'tweede ronde: niets dubbel gestuurd'
        # De ronde van het keuren (elke minuut) mag een TikTok-keuze niet als keuring uitvoeren.
        & $ttKies $tbK[1] 'goed'; & $ttKies $tbK[0] 'afkeuren'
        $ttLog = New-Object System.Collections.Generic.List[string]; $ttT = Telefoon-Lees $script:TelefoonMap
        $ttH = Telefoon-HaalKeuzes $script:TelefoonMap $ttT (Telefoon-Merk $ttT) $SocialsDir $env:CLIPPOSTER_TESTROOT $ttSrv $ttSessie $ttLog
        Check ($ttH.Ok -and @($script:TelefoonTikTok).Count -eq 2 -and $ttLog.Count -eq 0 -and @($ttT.Keuzes).Count -eq 0) 'keuren blijft van de TikTok-keuzes af en geeft ze door'
        $script:tbUit = 'OK|pub9'; $script:tbMp4 = ''; $script:tbSt = 'SEND_TO_USER_INBOX'
        [void](Sync-TikTokTelefoon); $l = & $ttLijst; $ttA = @($l | Where-Object { $_.naam -eq ('TikTok ' + $tbK[1]) })[0]
        Check ($script:tbMp4 -eq ($ttN + ' - tiktok.mp4')) 'precies de versie die je zag gaat naar TikTok'
        Check (@($script:PhoneLog | Where-Object { $_ -like 'Moment *' })[-1] -match '1 clip in je TikTok-inbox') 'de melding past zich aan: nu staat er een in de inbox'
        Check ($script:tbMp4 -and $ttA.status -eq 'gepost' -and $ttA.uitleg -match 'TikTok-inbox' -and [string]$script:Done[$tbK[1]].ttId -eq 'pub9') 'Naar TikTok op de telefoon: de clip staat in de TikTok-inbox'
        Check (@($l | Where-Object { $_.naam -eq ('TikTok ' + $tbK[0]) })[0].status -eq 'afgekeurd' -and (Tb) -notcontains $tbK[0]) 'Overslaan op de telefoon: ook op de pc uit de lijst'
        $script:tbMp4 = ''; [void](Sync-TikTokTelefoon); Check (-not $script:tbMp4) 'volgende ronde: niet nog een keer verstuurd'
        & $ttKies $tbK[0] 'terug'; [void](Sync-TikTokTelefoon); Check ((Tb) -contains $tbK[0]) 'Toch weer kiezen: weer in de lijst'
        # TikTok-inbox vol: de keuze blijft staan en gaat vanzelf zodra er plek is.
        foreach ($k in 1..4) { $s = Get-State ('vol' + $k); Set-Prop $s 'ttId' ('v' + $k); Set-Prop $s 'ttTijd' (Get-Date -Format 'yyyy-MM-dd HH:mm') }; Save-Status
        & $ttKies $tbK[3] 'goed'; [void](Sync-TikTokTelefoon); $ttB = @(& $ttLijst | Where-Object { $_.naam -eq ('TikTok ' + $tbK[3]) })[0]
        Check (-not $script:tbMp4 -and $ttB.status -eq 'goed' -and $ttB.uitleg -match '5 video') 'TikTok-inbox vol: keuze wacht, met de reden erbij'
        foreach ($k in 1..4) { $script:Done.Remove('vol' + $k) }; Save-Status
        [void](Sync-TikTokTelefoon); $ttB = @(& $ttLijst | Where-Object { $_.naam -eq ('TikTok ' + $tbK[3]) })[0]
        Check ($script:tbMp4 -and $ttB.status -eq 'gepost') 'weer plek in de TikTok-inbox: vanzelf verstuurd'
        # Mislukt: reden op de telefoon, en weer te kiezen.
        $script:tbUit = 'FOUT|kapot'; & $ttKies $tbK[4] 'goed'; [void](Sync-TikTokTelefoon); $ttB = @(& $ttLijst | Where-Object { $_.naam -eq ('TikTok ' + $tbK[4]) })[0]
        Check ($ttB.status -eq 'keuren' -and $ttB.uitleg -match 'kapot') 'versturen mislukt: reden op de telefoon, opnieuw kiezen kan'
        # Afgemaakt in TikTok: van de telefoon af. En keuren uitgezet: alles eraf.
        $script:tbSt = 'PUBLISH_COMPLETE'; [void](Update-TikTokInbox); [void](Sync-TikTokTelefoon)
        Check (@(& $ttLijst | Where-Object { $_.status -eq 'gepost' }).Count -eq 0) 'op TikTok gepost: van de telefoon af'
        Check (-not (Test-Path -LiteralPath ($ttN + ' - tiktok.mp4'))) 'op TikTok gepost: de losse versie is opgeruimd'
        $ttT = Telefoon-Lees $script:TelefoonMap; $ttT.Aan = $false; Telefoon-Bewaar $script:TelefoonMap $ttT; [void](Sync-TikTokTelefoon)
        Check (@($script:PhoneLog | Where-Object { $_ -like 'Moment *' })[-1] -match ': weg$') 'keuren uitgezet: de melding die nog moest komen is weg'
        Check ((& $ttLijst).Count -eq 0 -and -not (Test-Path -LiteralPath (Join-Path $script:AppDir 'tiktok-telefoon.json'))) 'keuren uitgezet: TikTok-clips van de telefoon'
        # Een server die het tabblad nog niet kent: niets sturen.
        $ttT.Aan = $true; Telefoon-Bewaar $script:TelefoonMap $ttT; $script:CentraalCfg = [pscustomobject]@{ versie = 1 }
        Check ((Sync-TikTokTelefoon) -eq '' -and (& $ttLijst).Count -eq 0) 'oude server: er gaat niets heen'
    } catch { Check $false ('TikTok-telefoontest: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
    finally { $KliplabServer = $ttServerOud; $script:CentraalCfg = $null; Remove-Item Env:KLIPLAB_TELEFOON_SESSIE -ErrorAction SilentlyContinue; try { $ttProc.Kill() } catch { } }
}
# Het postmoment: het uur met de hoogste middelste weergaven (minstens 3 Reels per uur, minstens 2 uren om te vergelijken).
$tmDone = $script:Done; $tmFile = Get-CijferFile; $tmOud = $null; if (Test-Path -LiteralPath $tmFile) { $tmOud = [IO.File]::ReadAllText($tmFile) }
$script:Done = @{}; $tmC = [pscustomobject]@{ datum = ''; clips = [pscustomobject]@{} }; $n = 0
foreach ($x in @(@(12, 90), @(12, 100), @(12, 5000), @(20, 300), @(20, 320), @(20, 340), @(23, 9000))) {
    $n++; $script:Done["u$n"] = [pscustomobject]@{ datum = ('2026-12-{0:D2} {1}:05' -f $n, $x[0]) }; Set-Prop $tmC.clips "u$n" ([pscustomobject]@{ yt = 0; ig = $x[1] })
}
Save-Json $tmFile $tmC
Check ((Get-TikTokMoment) -eq '20:00') "postmoment: beste uur, een uitschieter of een enkele Reel beslist niet ($(Get-TikTokMoment))"
$tmT = [pscustomobject]@{ Clips = [pscustomobject]@{ a = [pscustomobject]@{ Status = 'keuren' } } }; $script:Cfg.NtfyTopic = 'proef'; $script:Cfg.TelefoonIngesteld = $true; $script:PhoneLog = @()
[void](Update-TikTokMoment $tmT ([datetime]'2026-12-28 10:00')); $m1 = [string]$tmT.Moment.Op
[void](Update-TikTokMoment $tmT ([datetime]'2026-12-28 11:00')); $m2 = $script:PhoneLog.Count
[void](Update-TikTokMoment $tmT ([datetime]'2026-12-28 21:00')); $m3 = [string]$tmT.Moment.Op
$tmT.Clips.a.Status = 'afgekeurd'; [void](Update-TikTokMoment $tmT ([datetime]'2026-12-29 09:00'))
Check ($m1 -eq '2026-12-28 20:00' -and $m2 -eq 1 -and $m3 -eq '2026-12-29 20:00' -and -not $tmT.Moment -and $script:PhoneLog[-1] -match 'weg$') 'postmoment: een melding per dag, niets klaar = melding weg'
$script:Done = $tmDone; if ($null -ne $tmOud) { [IO.File]::WriteAllText($tmFile, $tmOud) } else { Remove-Item -LiteralPath $tmFile }
# De echte reden van een fout, ook als Windows PowerShell ErrorDetails leeg laat.
$tbErr = [pscustomobject]@{ ErrorDetails = $null; Exception = (New-Object psobject -Property @{ Message = '(400) Ongeldige opdracht'; Response = (New-Object psobject) }) }
$tbErr.Exception.Response | Add-Member ScriptMethod GetResponseStream { return (New-Object IO.MemoryStream(, [Text.Encoding]::UTF8.GetBytes('{"error":{"message":"(#10) Application does not have permission"}}'))) }
Check ((Get-InstaUitleg (Get-WebFout $tbErr)) -like 'nog geen toestemming*') 'Instagram-cijfers: zegt dat er toestemming ontbreekt in plaats van alleen (400)'
Check ($InstaScopes -match 'instagram_manage_insights') 'Instagram koppelen vraagt ook om de kijkcijfers'
# Geen toestemming voor de weergaven: zichtbaar in Kliplab en een keer op je telefoon, niet alleen in het logboek.
Reload-State; foreach ($i in 0, 3) { (Get-State $tbK[$i]).instagram = '77' + $i }; Save-Status
Save-Json $InstaFile ([pscustomobject]@{ IgId = '1'; IgNaam = 'test'; Auto = $true })
$script:tbTel = @(); $tbPhone = (Get-Item Function:Send-Phone).ScriptBlock; function Send-Phone([string]$title, [string]$msg, [string]$prio) { $script:tbTel += ($title + ' | ' + $msg) }
$tbToken = (Get-Item Function:Get-InstaToken).ScriptBlock; function Get-InstaToken { 'nep' }
$tbReel = (Get-Item Function:Get-InstaReelCijfers).ScriptBlock; $script:tbMag = $false
function Get-InstaReelCijfers([string]$t, [string]$b, [string]$id) { if (-not $script:tbMag) { throw '(#10) Application does not have permission for this action' }; return @{ Views = 50; KijkSec = 5.0; Delen = 0; Leeg = $false } }
$tbRijen = { @(0, 3 | ForEach-Object { [pscustomobject]@{ Key = $tbK[$_]; IgViews = 0; IgKijk = 0.0; AnViews = 0; Engaged = 0 } }) }
Check (-not (Get-InstaMeetTekst)) 'vooraf geen melding over weergaven'
Add-InstaCijfers (& $tbRijen); Add-InstaCijfers (& $tbRijen); Update-TestUitslagen
Check ((Get-InstaMeetTekst) -match 'geen toestemming.*Koppel Instagram een keer opnieuw' -and @((Get-Checks @(Get-AllClips)) -match 'weergaven van je Reels niet').Count -eq 1) 'geen toestemming: staat een keer bij Controle van de wachtrij'
Check ($script:tbTel.Count -eq 1 -and $script:tbTel[0] -match 'koppel Instagram opnieuw') 'een melding op de telefoon, niet elke ronde'
Check ((Get-TikTokBesteTekst ([pscustomobject]@{ Ig = 0; Yt = 9 })) -match 'Weergaven van Instagram ontbreken' -and (Get-TikTokBesteTekst ([pscustomobject]@{ Ig = 3; Yt = 9 })) -notmatch 'ontbreken') 'ook op de TikTok-kaart'
$script:tbMag = $true; Add-InstaCijfers (& $tbRijen)
Check (-not (Get-InstaMeetTekst)) 'meten lukt weer: melding weg'
$script:tbMag = $false; Add-InstaCijfers (& $tbRijen)
Check ((Get-InstaMeetTekst) -and $script:tbTel.Count -eq 1) 'opnieuw mis binnen een week: wel zichtbaar, geen tweede melding'
Reset-InstaMeting
Check (-not (Get-InstaMeetTekst) -and -not [string](Get-Cijfers).datum -and [int](Get-Cijfers).clips.($tbK[2]).yt -eq 3000) 'opnieuw gekoppeld: melding weg, weergaven meteen opnieuw ophalen, oude cijfers blijven'
Set-InstaMeetFout 'toestemming'; Remove-Item -LiteralPath $InstaFile
Check (-not (Get-InstaMeetTekst)) 'Instagram niet gekoppeld: geen melding'
Set-Item Function:Send-Phone $tbPhone; Set-Item Function:Get-InstaToken $tbToken; Set-Item Function:Get-InstaReelCijfers $tbReel
foreach ($fn in 'Get-YouTubeStats', 'Get-TikTokToken', 'Invoke-TikTokUpload', 'Get-TikTokStatus', 'Tb') { Remove-Item ('Function:' + $fn) }
Remove-Item Env:CLIPPOSTER_TESTROOT

"== Netwerkvragen hebben een time-out (anders bevriest het venster als een server niet antwoordt)"
$cpAst = [System.Management.Automation.Language.Parser]::ParseFile($src, [ref]$null, [ref]$null)
foreach ($fn in 'Invoke-TikTokApi', 'Get-TikTokToken', 'Get-YouTubeKanaal', 'Invoke-KliplabServer', 'Invoke-TwitchApi', 'Connect-Twitch') {
    $def = $cpAst.Find({ param($a) $a -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq $fn }, $true)
    Check ($def -and $def.Extent.Text -match 'TimeoutSec') ("time-out in " + $fn)
}
# Elke Invoke-RestMethod/Invoke-WebRequest heeft een time-out, ook uploads (die krijgen een ruime: 30 minuten).
$zonder = @(Select-String -LiteralPath $src -Pattern 'Invoke-RestMethod|Invoke-WebRequest' | Where-Object { $_.Line -notmatch 'TimeoutSec|@p\b' -and $_.Line -notmatch '^\s*#' })
Check ($zonder.Count -eq 0) ("alle korte netwerkvragen met time-out " + (($zonder | ForEach-Object { 'r' + $_.LineNumber }) -join ' '))

# Een parameter twee keer geven (bijv. -TimeoutSec 15 ... -TimeoutSec 15) is een fout die pas optreedt als de regel
# draait; binnen try/catch zie je er niets van (zo werkten telefoonmeldingen in 1.8.1 tot 1.9.0 niet). Externe
# programma's (& $ffmpeg ...) mogen wel dubbele opties hebben.
$dubbel = @()
foreach ($ps in (Get-ChildItem -LiteralPath (Join-Path (Join-Path $repo 'Kliplab') 'app') -Filter *.ps1)) {
    $a = [System.Management.Automation.Language.Parser]::ParseFile($ps.FullName, [ref]$null, [ref]$null)
    foreach ($c in $a.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        if ($c.InvocationOperator -ne 'Unknown' -or -not $c.GetCommandName()) { continue }
        $namen = @($c.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] } | ForEach-Object { $_.ParameterName.ToLower() })
        if (@($namen | Group-Object | Where-Object { $_.Count -gt 1 }).Count) { $dubbel += ($ps.Name + ' r' + $c.Extent.StartLineNumber) }
    }
}
Check ($dubbel.Count -eq 0) ("geen parameter twee keer in een opdracht " + ($dubbel -join ' '))

"=================== Clipvoorraad: game herkennen en bijna-op-melding ==================="
# Clips zonder game-hashtag ("game onbekend") werden nooit gepost: in december stonden er 110 klaar terwijl de
# wachtrij leeg raakte. De clip-hulp herkent nu de game aan het beeld en zet de hashtag in de tekst.
$env:CLIPPOSTER_TESTROOT = New-TestRoot 'clipposter-test-voorraad'
. $src -GeenVenster
$script:Cfg.NtfyTopic = 'test'; $script:Cfg.Tijden = @('12:07', '16:04', '19:06', '21:03'); $script:Cfg.LaagGemeld = ''
$nep = @([pscustomobject]@{ Gepost = $false; Probleem = 'game onbekend (geen #gta6 in de tekst)' }, [pscustomobject]@{ Gepost = $false; Probleem = '' })
$script:PhoneLog = @(); Send-VoorraadLaag $nep @(1..20)
Check (@($script:PhoneLog).Count -eq 0) 'genoeg clips (5 dagen): geen melding'
Send-VoorraadLaag $nep @(1..6)
Check (@($script:PhoneLog).Count -eq 1 -and @($script:PhoneLog)[-1] -match 'bijna geen clips' -and @($script:PhoneLog)[-1] -match '1 clips wachten op een game') "bijna op: melding met clips zonder game: $(@($script:PhoneLog)[-1])"
Send-VoorraadLaag $nep @(1..3)
Check (@($script:PhoneLog).Count -eq 1) 'maar een melding per dag'

$ghSrc = Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'game-herkenning.ps1'
$t=$null;$e=$null; [void][System.Management.Automation.Language.Parser]::ParseFile($ghSrc,[ref]$t,[ref]$e)
Check ($e.Count -eq 0) "game-herkenning.ps1 syntax ($($e.Count) fouten)"
. $ghSrc
$tg = GameHerkenning-TekstMetTag ("Weer een moment uit de stream! x`r`n`r`n#playingparentsnl gamendeouders`r`n") '#gta6'
Check ($tg -eq "Weer een moment uit de stream! x`r`n`r`n#playingparentsnl #gamendeouders #gta6`r`n") 'game-hashtag erbij en vaste hashtag krijgt een #'
Check ((GameHerkenning-TekstMetTag 'Alleen tekst' '#arma') -eq "Alleen tekst`r`n`r`n#arma`r`n") 'tekst zonder hashtags: nieuwe regel'
Check ((GameHerkenning-Stream 'Kliplab 2026-12-07 17-38-02 moment 04 - staand') -eq '2026-12-07 17-38-02') 'stream uit de clipnaam'

# Game herkennen aan de tekst in beeld (game-tekst.ps1): alleen het oordeel, het lezen zelf kan alleen op Windows.
$gtSrc = Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'game-tekst.ps1'
$t=$null;$e=$null; [void][System.Management.Automation.Language.Parser]::ParseFile($gtSrc,[ref]$t,[ref]$e)
Check ($e.Count -eq 0) "game-tekst.ps1 syntax ($($e.Count) fouten)"
. $gtSrc
$gtGames = @([pscustomobject]@{ Naam = 'GTA 6'; Tags = @('gta6', 'gtavi') }, [pscustomobject]@{ Naam = 'Arma Reforger'; Tags = @('armareforger', 'arma') }, [pscustomobject]@{ Naam = 'Fall Guys'; Tags = @('fallguys') })
$gtGta = 'JASON & LUCIA  MAP  BRIEF  PROGRESS'; $gtArma = '[F] Toggle object ownership info'
Check ((GameTekst-Oordeel @($gtGta, $gtGta, $gtGta, 'Follow 12') $gtGames).Game -eq 'GTA 6') 'tekst in beeld: GTA 6 herkend'
Check ((GameTekst-Oordeel @($gtArma, 'YOU ARE CAPTURING THIS BASE', 'BASE UNDER ATTACK') $gtGames).Game -eq 'Arma Reforger') 'tekst in beeld: Arma Reforger herkend'
Check ((GameTekst-Oordeel @($gtGta, $gtGta) $gtGames).Game -eq '') 'te weinig beelden: niet gokken'
Check ((GameTekst-Oordeel @($gtGta, $gtGta, $gtGta, $gtArma, $gtArma, $gtArma) $gtGames).Game -eq '') 'twee games in een stream: niet gokken'
Check ((GameTekst-Oordeel @('Restart mission', 'Restart mission', 'Retry checkpoint', 'Photo Studio') $gtGames).Game -eq '') 'alleen algemene woorden: niet gokken'
Check ((GameTekst-Oordeel @('Party Grand Theft Auto VI', 'Party Grand Theft Auto VI', 'Party Grand Theft Auto VI', $gtArma, $gtArma, $gtArma) $gtGames).Game -eq 'Arma Reforger') 'gamenaam in het PS5-menu telt niet'
Check ((GameTekst-Oordeel @() $gtGames).Game -eq '') 'geen tekst: niet gokken'
# Zoals gelezen op de echte clips van 31 december en 1 januari (League of Legends, Twitch stond op Arma Reforger).
$gtLol = @('Recommended All Items Item Sets Builds Into Plated Steelcaps', 'Purple team has slain the Ocean Drake', 'QUADRA KILL', 'Volg ons @playingparentsnl')
Check ((GameTekst-Oordeel $gtLol $gtGames).Game -eq 'League of Legends') 'tekst in beeld: League of Legends herkend, ook als die niet is ingesteld'
Check ((GameTekst-Oordeel $gtLol (@($gtGames) + [pscustomobject]@{ Naam = 'LoL'; Tags = @('lol') })).Game -eq 'LoL') 'is hij wel ingesteld, dan met jouw naam'
Check ((GameTekst-Oordeel @('double kill', 'triple kill', 'all items', 'builds into') $gtGames).Game -eq '') 'League: alleen woorden die in meer games staan is niet genoeg'

# Menu of laadscherm in beeld (menu-herkenning.ps1): alleen het oordeel, het lezen zelf kan alleen op Windows.
# Teksten zoals ze uit de echte clip "2026-12-10 23-41-45 moment 10" (PS5-menu en partyscherm) en een gewone Arma-clip kwamen.
$mnSrc = Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'menu-herkenning.ps1'
$t=$null;$e=$null; [void][System.Management.Automation.Language.Parser]::ParseFile($mnSrc,[ref]$t,[ref]$e)
Check ($e.Count -eq 0) "menu-herkenning.ps1 syntax ($($e.Count) fouten)"
. $mnSrc
Check (Menu-IsMenu 'Arma Reforger REFORGER Voer een strijd om drie ongelooflijke eilanden tijdens de Koude Oorlog. Game spelen Trofeeën 13/25 64% Vrienden die dit spelen') 'PS5-menu van een game herkend'
Check (Menu-IsMenu 'Jethro van den Beuken Kortingen Gedeeld scherm Spraakchat in party Activiteiten') 'PS5-partyscherm herkend'
Check (Menu-IsMenu 'LOADING...') 'laadscherm herkend'
Check (Menu-IsMenu 'Activiteiten Doelstellingen weergeven') 'twee zwakke menuwoorden samen: menu'
Check (-not (Menu-IsMenu 'Activiteiten')) 'een zwak menuwoord alleen: geen menu'
Check (-not (Menu-IsMenu 'Locate the command tent inside the base and maintain a superior military presence. SEIZE COASTAL BASE CHOTAIN Show on map Assign task')) 'spelkaart van Arma: geen menu'
Check (-not (Menu-IsMenu 'Tower Entre-Deux Montignac KUKLA Coastal Base Chotain Pinewood Lake 38.0 MHz')) 'gewone kaart in het spel: geen menu'
Check (-not (Menu-IsMenu '') -and -not (Menu-IsMenu $null)) 'geen tekst: geen menu'
# Wachtrij van een server en de landkaart: teksten zoals gelezen uit de echte clips van 20, 21 en 24 december.
$mnRij = 'All Community Official Favorite Recently played You are waiting in the server queue Position in queue: 4 Maximum queue size: 40 Leave queue'
Check (Menu-IsMenu $mnRij) 'wachtrij van een server: menu'
Check (Menu-IsMenu 'YOU ARE WAITIN Position in queue 11') 'wachtrij half gelezen: nog steeds menu'
Check (-not (Menu-IsMenu 'we stonden in de wachtrij van de server')) 'praten over een wachtrij (ondertitel): geen menu'
# Zoals gelezen op echte clips van 26 december (pauze- en startscherm; de ene had score 100).
Check ((Menu-IsMenu "@Instagram playingparentsnl !samen`nBE RIGHT`n`nBACK`nTAKING SHORT BREAK, STAY TUNED!") -and (Menu-IsMenu "STREAM 00:00`nSTARTING`nSOON`nWELCOME TO THE STREAM!")) 'pauzescherm en startscherm van de stream: menu'
Check (-not (Menu-IsMenu 'ik ben zo terug, right back at you, we gaan zo starten')) 'praten over een pauze (ondertitel): geen menu'
$mnKaart = 'Tyrone AMBER Military Hospital NEW YORK Gravette VESPER Montignac VIRGINIA Entre-Deux CALIFORNIA Villeneuve CHICAGO'
Check ((Menu-IsKaart $mnKaart) -and -not (Menu-IsMenu $mnKaart)) 'landkaart met veel plaatsen: kaart, geen menu'
Check (Menu-IsKaart 'Meaux PRINCETON Crabapple Bay 034 035 036 037 038 039 040') 'ingezoomde kaart: herkend aan de coordinaten'
Check (-not (Menu-IsKaart 'SEIZE COASTAL BASE CHOTAIN Montignac 38.0 MHz 034 m 0:35 01:36 12 13 14 15')) 'opdracht, afstand, tijd en gewone getallen: geen kaart'
Check (-not (Menu-IsKaart '') -and -not (Menu-IsKaart $null)) 'geen tekst: geen kaart'
Check ((Menu-Deel ([bool[]]@($true, $false, $true, $true))) -eq 0.75 -and (Menu-Deel ([bool[]]@())) -eq 0) 'deel van de beelden'
# Klaarstaande clips een keer nakijken. Het lezen zelf is hier nagemaakt (tekst per clip).
$msLos = [IO.File]::ReadAllText((Join-Path $repo 'Kliplab/app/maak-staand.ps1'))
$mcMap = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-menucheck-test'
Remove-Item -Recurse -Force $mcMap -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force $mcMap | Out-Null
$mcKlaar = Join-Path $mcMap 'nagekeken.txt'
function Mc-Clip([string]$n, [int]$score, [string]$label) {
    [IO.File]::WriteAllText((Join-Path $mcMap ($n + ' - staand.mp4')), 'x')
    [IO.File]::WriteAllText((Join-Path $mcMap ($n + ' - info.json')), ([pscustomobject]@{ naam = $n; score = $score; label = $label; edits = @('balken'); twitch = [pscustomobject]@{ van = '2026-12-20T19:16:13.7Z' }; menu = 0 } | ConvertTo-Json -Depth 4))
}
function Mc-Info([string]$n) { return [IO.File]::ReadAllText((Join-Path $mcMap ($n + ' - info.json'))) | ConvertFrom-Json }
Mc-Clip 'Kliplab 2026-12-20 20-06-50 moment 01' 93 'Top'      # wachtrij
Mc-Clip 'Kliplab 2026-12-20 20-06-50 moment 05' 100 'Top'     # gewoon spel
Mc-Clip 'Kliplab 2026-12-20 20-06-50 moment 09' 35 'Zwak'     # al zwak
Mc-Clip 'Kliplab 2026-12-20 20-06-50 moment 02' 94 'Top'      # wachtrij, maar al gepost
Mc-Clip 'Kliplab 2026-12-24 00-08-56 moment 10' 100 'Top'     # landkaart
Mc-Clip 'Kliplab 2026-12-24 01-00-00' 88 'Top'                # F9-clip, tekst niet te lezen
Mc-Clip 'Kliplab 2026-12-19 22-22-16' 87 'Top'                # F9-clip met de landkaart: zelf gekozen
& {
    $script:McGelezen = 0
    function GameTekst-Start { return $true }
    function Menu-Teksten([string]$Ffmpeg, [string]$Pad, [double]$Start, [double]$Eind, [string]$Werk, [switch]$Staand) {
        $script:McGelezen++
        if ($Pad -match 'moment 0[12] ') { return @($mnRij, $mnRij, $mnRij, 'ja hoor') }
        if ($Pad -match 'moment 10 |22-22-16') { return @($mnKaart, $mnKaart, $mnKaart) }
        if ($Pad -match 'moment 05 ') { return @('Leeroy capping Morton Valley', $mnKaart, '') }
        return $null
    }
    $mcArg = @{ Socials = $mcMap; Ffmpeg = 'x'; Werk = $mcMap; KlaarPad = $mcKlaar; Gepost = @{ '2026-12-20 20-06-50 m02' = $true }; Max = 2 }
    $mc1 = @(Menu-ControleerKlaar @mcArg)
    Check ($mc1.Count -eq 1 -and $mc1[0].Naam -like '*moment 10' -and $mc1[0].Score -eq 100 -and $script:McGelezen -eq 2 -and -not (Test-Path -LiteralPath $mcKlaar)) 'nakijken: nieuwste eerst, twee per ronde, kaartclip gevonden'
    $mc2 = @(Menu-ControleerKlaar @mcArg)
    Check ($mc2.Count -eq 1 -and $mc2[0].Naam -like '*moment 01' -and $mc2[0].Wat -match 'wachtrij') 'nakijken: volgende ronde de wachtrijclip'
    $mc3 = @(Menu-ControleerKlaar @mcArg)
    $null = @(Menu-ControleerKlaar @mcArg)
    Check ($mc3.Count -eq 0 -and $script:McGelezen -eq 5 -and (Test-Path -LiteralPath $mcKlaar)) "nakijken: daarna klaar, elke clip een keer ($($script:McGelezen) gelezen)"
    Remove-Item -LiteralPath (Join-Path $mcMap 'Kliplab 2026-12-20 20-06-50 moment 05 - info.json')
    $null = @(Menu-ControleerKlaar @mcArg)
    Check ($script:McGelezen -eq 5) 'nakijken: klaar blijft klaar'
}
$mcA = Mc-Info 'Kliplab 2026-12-20 20-06-50 moment 01'; $mcF = Mc-Info 'Kliplab 2026-12-19 22-22-16'; $mcB = Mc-Info 'Kliplab 2026-12-24 00-08-56 moment 10'
Check ($mcA.score -eq 40 -and $mcA.label -eq 'Zwak' -and $mcA.scoreVoorCheck -eq 93 -and (Get-ZwakReden $mcA) -match 'wachtrij' -and @($mcA.edits)[0] -eq 'balken' -and $mcA.twitch.van) 'wachtrijclip is Zwak met de reden, de rest van de gegevens blijft'
Check ($mcF.score -eq 87 -and $mcF.menuCheck -eq $script:MenuCheckVersie -and $msLos -match "Soort -eq 'F9-clip'") 'zelf geknipte F9-clip met de landkaart: score blijft'
Check ($mcB.score -eq 40 -and (Get-ZwakReden $mcB) -match 'landkaart') 'kaartclip is Zwak met de reden'
Check ((Mc-Info 'Kliplab 2026-12-20 20-06-50 moment 02').score -eq 94 -and (Mc-Info 'Kliplab 2026-12-20 20-06-50 moment 09').score -eq 35 -and (Mc-Info 'Kliplab 2026-12-24 01-00-00').score -eq 88) 'al gepost, al zwak of niet te lezen: score blijft'
Remove-Item -Recurse -Force $mcMap -ErrorAction SilentlyContinue
# Startscherm in sierletters (niet te lezen): herkend doordat het beeld stilstaat en er niemand te zien is.
& {
    . (Join-Path $repo 'Kliplab/app/maak-staand.ps1') -AlleenFuncties -Ffmpeg 'ffmpeg' -Ffprobe 'ffprobe'
    $script:py = 'python'; $hulp = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-bestaat-niet'
    function Zeg([string]$t) { }
    function Start-Tool { return [pscustomobject]@{ Code = 0; Uit = $script:SsUit; Fout = '' } }
    function Ss-Meet([string]$json) { $script:SsUit = $json; $script:SsCam = Zoek-WebcamGezicht 'x.mp4' 30 'Kliplab 2026-12-29 16-49-02 moment 03'; return $script:stilScherm }
    Check ((Ss-Meet '{"cam": null, "bron": "", "niemand": true, "stil": 0.97}') -eq 0.97 -and $null -eq $script:SsCam) 'startscherm: beeld staat stil en er is niemand te zien'
    Check ((Ss-Meet '{"cam": null, "bron": "", "niemand": false, "stil": 0.97}') -eq 0) 'stil beeld met iemand voor de camera: geen startscherm'
    Check ((Ss-Meet '{"cam": [1300, 608, 612, 342], "bron": "gezicht"}') -eq 0 -and $script:SsCam.X -eq 1300) 'webcam gevonden: geen startscherm'
    Check ((Ss-Meet '{"cam": null, "fout": "ImportError"}') -eq 0 -and (Ss-Meet '') -eq 0) 'kijken lukte niet: geen startscherm'
}
Check ($msLos -match '\$stilDeel -ge \$script:StilGrens' -and $msLos -match 'stilDeel = \$\(if \(\$zelfGekozen\) \{ 0\.0 \}' -and $msLos -match '\$zelfGekozen = \[bool\]\(\$clip\.Soort -eq ''F9-clip'' -or \(\$mi -and \[string\]\$mi\.Soort -eq ''spraakcommando''\)\)' -and $msLos -match 'stil = \$stilDeel') 'maak-staand: startscherm wordt Zwak, zelf gekozen clips (F9, spraakcommando) niet'
Check ((Get-ZwakReden ([pscustomobject]@{ menu = 0; kaart = 0; stil = 0.97; gesprek = '9' })) -match 'start- of pauzescherm' -and (Get-ZwakReden ([pscustomobject]@{ menu = 0; kaart = 0; stil = 0; gesprek = '3' })) -match 'gesprek') 'startscherm: Kliplab zegt waarom de clip niet online gaat'
Check ((Get-ZwakReden ([pscustomobject]@{ menu = 0; kaart = 0; stil = 0; donker = 0.94; gesprek = '9' })) -match 'bijna zwart' -and (Get-ZwakReden ([pscustomobject]@{ menu = 0; kaart = 0; stil = 0; donker = 0; gesprek = '3' })) -match 'gesprek') 'bijna zwart en niemand te zien: Kliplab zegt waarom de clip niet online gaat'
Check ($msLos -match 'donkerDeel = \$\(if \(\$zelfGekozen -or \(Beeld-Deel \$beeld ''gezicht''\) -ge 0\.3\)' -and $msLos -match 'donker = \$donkerDeel') 'maak-staand: bijna zwart wordt alleen Zwak als er niemand te zien is, en niet bij zelf gekozen clips'
# De kaart aan het raster herkennen (beeld.py --kaart), met echte filmpjes en zonder dat de tekstlezer iets vindt.
if ($ffmpegCmd -and $pyNumpy) {
    $kbMap = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-kaart-test'
    Remove-Item -Recurse -Force $kbMap -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force $kbMap | Out-Null
    $kbKaart = 'color=c=0xB4BEA0:s=1920x1080:r=5:d=4,drawgrid=w=120:h=120:t=3:c=0x606858'
    $kbSpel = 'mandelbrot=s=1920x1080:r=5,trim=duration=4'
    & $ffmpegCmd.Source -v error -y -f lavfi -i $kbKaart -pix_fmt yuv420p (Join-Path $kbMap 'opname.mp4') 2>$null
    & $ffmpegCmd.Source -v error -y -f lavfi -i $kbSpel -pix_fmt yuv420p (Join-Path $kbMap 'spel.mp4') 2>$null
    foreach ($c in @(@('Kliplab 2026-12-21 18-40-04 moment 07', $kbKaart), @('Kliplab 2026-12-21 18-40-04 moment 08', $kbSpel), @('Kliplab 2026-12-22 22-22-16', $kbKaart))) {
        & $ffmpegCmd.Source -v error -y -f lavfi -i $c[1] -vf 'scale=1080:-2,pad=1080:1920:0:700' -pix_fmt yuv420p (Join-Path $kbMap ($c[0] + ' - staand.mp4')) 2>$null
        [IO.File]::WriteAllText((Join-Path $kbMap ($c[0] + ' - info.json')), ([pscustomobject]@{ naam = $c[0]; score = 94; label = 'Top'; menu = 0; menuCheck = 1 } | ConvertTo-Json))
    }
    & {
        . (Join-Path $repo 'Kliplab/app/maak-staand.ps1') -AlleenFuncties -Ffmpeg $ffmpegCmd.Source -Ffprobe 'ffprobe'
        function GameTekst-Start { return $true }
        function Menu-Teksten([string]$Ffmpeg, [string]$Pad, [double]$Start, [double]$Eind, [string]$Werk, [switch]$Staand) { return @('Meaux', 'Meaux', '') }
        $kbPy = $script:py; $script:py = $pyNumpy
        $kbO = Menu-KaartBeeld $ffmpegCmd.Source (Join-Path $kbMap 'opname.mp4') 0 4
        $kbS = Menu-KaartBeeld $ffmpegCmd.Source (Join-Path $kbMap 'spel.mp4') 0 4
        Check ($kbO -eq 1 -and $null -ne $kbS -and $kbS -eq 0) "landkaart in een opname herkend aan het raster, ander beeld niet ($kbO en $kbS)"
        Check ($null -eq (Menu-KaartBeeld $ffmpegCmd.Source (Join-Path $kbMap 'bestaat-niet.mp4') 0 4)) 'landkaart: video niet te lezen is geen meting'
        $kbN = @(Menu-ControleerKlaar -Socials $kbMap -Ffmpeg $ffmpegCmd.Source -Werk $kbMap -KlaarPad (Join-Path $kbMap 'klaar.txt') -Max 9)
        Check ($kbN.Count -eq 1 -and $kbN[0].Naam -like '*moment 07' -and $kbN[0].Wat -match 'landkaart') "klaarstaande kaartclip gevonden die de tekstlezer mist, F9-clip en gewoon spel niet ($(@($kbN | ForEach-Object { $_.Naam }) -join ', '))"
        $script:py = $null
        Check ($null -eq (Menu-KaartBeeld $ffmpegCmd.Source (Join-Path $kbMap 'opname.mp4') 0 4)) 'landkaart: zonder Python verandert er niets'
        $script:py = $kbPy   # de rest van de tests gebruikt $py ook
    }
    Remove-Item -Recurse -Force $kbMap -ErrorAction SilentlyContinue
} else { '  (ffmpeg of Python met numpy niet op deze pc: landkaart aan het raster herkennen niet getest)' }
Check ($msLos -match 'Menu-KaartBeeld \$Ffmpeg \$clip\.Pad \$plan\.Start \$plan\.Eind') 'maak-staand: nieuwe clips worden ook op het raster van de kaart nagekeken'
$mp1 = Menu-Plan ([bool[]]@($true, $true, $true, $false, $false, $false, $false, $false, $false, $false)) 100 110 105.0
Check ($mp1.Start -eq 103 -and $mp1.Weg -eq 3 -and $mp1.Deel -eq 0) "menu aan het begin: 3 s eraf ($($mp1.Start), $($mp1.Deel))"
$mp2 = Menu-Plan ([bool[]]@($true, $true, $true, $false, $false, $false, $false, $false, $false, $false)) 100 110 101.0
Check ($mp2.Start -eq 100 -and $mp2.Weg -eq 0 -and $mp2.Deel -eq 0.3) 'hoogtepunt in het menu: begin blijft, wel 30% menu'
$mp3 = Menu-Plan ([bool[]]@($true, $true, $false, $false, $false)) 0 6 $null
Check ($mp3.Start -eq 0 -and $mp3.Deel -eq 0.4) 'te kort om in te korten: begin blijft'
$mp4 = Menu-Plan ([bool[]]@($true, $true, $false, $true, $true, $true, $true, $true, $true, $true, $true, $true, $true, $true, $true, $true)) 0 16 $null
Check ($mp4.Weg -eq 2 -and $mp4.Deel -ge 0.6) "de echte menu-clip: na het begin nog steeds vooral menu ($($mp4.Deel)) = overslaan"
$mp5 = Menu-Plan ([bool[]]@($false, $false, $true, $false)) 0 4 $null
Check ($mp5.Start -eq 0 -and $mp5.Deel -eq 0.25) 'menu alleen in het midden: niets eraf'
Check ((Menu-Plan ([bool[]]@()) 0 10 $null).Deel -eq 0) 'niets gemeten: niets veranderd'
# maak-staand gebruikt het: menu-stuk aan het begin eraf, vooral menu = overslaan, veel menu = Zwak.
$msTekst = [IO.File]::ReadAllText((Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'maak-staand.ps1'))
Check ($msTekst -match "menu-herkenning\.ps1" -and $msTekst -match 'Menu-Teksten \$Ffmpeg' -and $msTekst -match "vooral menu, laadscherm, wachtrij of pauzescherm in beeld" -and $msTekst -match '\$kaartDeel -ge \$script:KaartGrens -and \$score -gt 40' -and $msTekst -match 'Menu-ControleerKlaar -Socials \$socials' -and $msTekst -match '\$menuDeel -ge 0\.25 -and \$score -gt 40') 'maak-staand: menu-check zit in het maken van een clip'
# Op Windows met tekstlezer: echt lezen. Een filmpje van 3 s met het PS5-menu en 3 s spelbeeld zonder tekst.
$mnFf = Get-Command ffmpeg -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ([Environment]::OSVersion.Platform -eq 'Win32NT' -and $mnFf -and (GameTekst-Start)) {
    # (System.Drawing pas hier laden: pwsh op Linux faalt al bij het lezen van het script als dit los in de tests staat.)
    $mnMap = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-menu-test'
    Remove-Item -Recurse -Force $mnMap -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force $mnMap | Out-Null
    $mnTeken = [scriptblock]::Create(@'
param($map)
Add-Type -AssemblyName System.Drawing
foreach ($b in @(@{ n = 'menu'; t = @('Game spelen', 'Trofeeen   Vrienden die dit spelen') }, @{ n = 'spel'; t = @() }, @{ n = 'rij'; t = @('You are waiting in the server queue', 'Position in queue: 4') }, @{ n = 'kaart'; t = @('034   035   036   037   038', 'Meaux   Montignac', 'Provins   Gravette   Tyrone') })) {
    $bm = New-Object System.Drawing.Bitmap 1920, 1080; $gr = [System.Drawing.Graphics]::FromImage($bm)
    $gr.Clear([System.Drawing.Color]::FromArgb(20, 30, 40)); $gr.FillEllipse([System.Drawing.Brushes]::DarkOliveGreen, 300, 300, 700, 400)
    $fnt = New-Object System.Drawing.Font('Arial', 48); $y = 200
    foreach ($regel in $b.t) { $gr.DrawString($regel, $fnt, [System.Drawing.Brushes]::White, 150, $y); $y += 120 }
    $gr.Dispose(); $bm.Save((Join-Path $map ($b.n + '.png')), [System.Drawing.Imaging.ImageFormat]::Png); $bm.Dispose()
}
'@)
    & $mnTeken $mnMap
    $mnVid = Join-Path $mnMap 'clip.mp4'
    & $mnFf.Source -v error -y -loop 1 -t 3 -i (Join-Path $mnMap 'menu.png') -loop 1 -t 3 -i (Join-Path $mnMap 'spel.png') -filter_complex '[0:v][1:v]concat=n=2:v=1,fps=10,format=yuv420p[v]' -map '[v]' $mnVid 2>$null
    $mnM = [bool[]]@((Menu-Teksten $mnFf.Source $mnVid 0 6 $mnMap) | ForEach-Object { Menu-IsMenu $_ })
    $mnTekst = (@($mnM) | ForEach-Object { if ($_) { 'M' } else { '.' } }) -join ''
    Check ($mnTekst -match '^MM+\.\.+$') "tekstlezer van Windows: menu in de eerste seconden gezien, spelbeeld niet ($mnTekst)"
    $mnP = Menu-Plan $mnM 0 6 $null 2
    Check ($mnP.Weg -ge 2 -and $mnP.Deel -eq 0) "menu-stuk gaat eraf ($($mnP.Weg) s)"
    # Een klare staande clip (1080x1920) met de wachtrij en met de kaart in het midden.
    foreach ($soort in 'rij', 'kaart') {
        $mnV2 = Join-Path $mnMap ($soort + '.mp4')
        & $mnFf.Source -v error -y -loop 1 -t 4 -i (Join-Path $mnMap ($soort + '.png')) -vf 'scale=1080:-2,pad=1080:1920:0:700,fps=10,format=yuv420p' $mnV2 2>$null
        $mnT2 = Menu-Teksten $mnFf.Source $mnV2 0 40 $mnMap -Staand
        $mnD = $(if ($soort -eq 'rij') { Menu-Deel ([bool[]]@($mnT2 | ForEach-Object { Menu-IsMenu $_ })) } else { Menu-Deel ([bool[]]@($mnT2 | ForEach-Object { Menu-IsKaart $_ })) })
        Check ($mnD -ge 0.6) "tekstlezer van Windows: $soort herkend in een staande clip ($mnD; $(@($mnT2)[0]))"
    }
    Remove-Item -Recurse -Force $mnMap -ErrorAction SilentlyContinue
} else { '  (tekstlezer van Windows niet op deze pc: menu lezen niet getest)' }

# Een eigen titel per clip (clip-titel.ps1), zonder Claude. Eerst kregen alle clips "Weer een moment uit de stream!".
"== Titels per clip"
$ctSrc = Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'clip-titel.ps1'
$t=$null;$e=$null; [void][System.Management.Automation.Language.Parser]::ParseFile($ctSrc,[ref]$t,[ref]$e)
Check ($e.Count -eq 0) "clip-titel.ps1 syntax ($($e.Count) fouten)"
. $ctSrc
function Ct-Woorden([string]$zin, [double]$t0, [double]$p = 0.9) { $i = 0; foreach ($w in ($zin -split ' ')) { [pscustomobject]@{ w = $w; s = $t0 + $i * 0.3; e = $t0 + $i * 0.3 + 0.25; p = $p }; $i++ } }
$ctW = @(Ct-Woorden 'uh ja oke' 0) + @(Ct-Woorden 'Nee nee niet schieten!' 2) + @(Ct-Woorden 'Waar ging hij nou heen?' 5) + @(Ct-Woorden 'wat een k***zooi!' 8) + @(Ct-Woorden 'Daar komt de grote tank aan!' 11 0.3)
$ctG = @{}
$ct1 = Kliplab-ClipTitel -Woorden $ctW -Kern @('schieten') -Game 'Arma Reforger' -Soort 'dood met reactie' -Naam 'Kliplab 2026-12-16 23-31-19 moment 01' -Gebruikt $ctG
Check ($ct1.Bron -eq 'citaat' -and $ct1.Titel -match '^"Nee nee niet SCHIETEN!" ') "citaat uit de clip, kernwoord in hoofdletters: $($ct1.Titel)"
$ctH = Kliplab-ClipTitel -Woorden $ctW -Kern @('schieten') -Game 'Arma Reforger' -Soort 'dood met reactie' -Naam 'Kliplab 2026-12-16 23-31-19 moment 01' -Gebruikt @{} -GeenCitaat
Check ($ctH.Bron -eq 'soort' -and $ctH.Titel -notmatch '"|(?i)schieten') "voor de hooktekst: geen citaat, maar een zin bij het soort moment ($($ctH.Titel))"
$ct2 = Kliplab-ClipTitel -Woorden $ctW -Kern @('schieten') -Game 'Arma Reforger' -Soort 'dood met reactie' -Naam 'Kliplab 2026-12-16 23-31-19 moment 02' -Gebruikt $ctG
Check ($ct2.Bron -eq 'citaat' -and $ct2.Titel -match '^"Waar ging hij nou heen\?"') "citaat al gebruikt: de volgende zin ($($ct2.Titel))"
$ct3 = Kliplab-ClipTitel -Woorden $ctW -Kern @('schieten') -Game 'Arma Reforger' -Soort 'dood met reactie' -Naam 'Kliplab 2026-12-16 23-31-19 moment 03' -Gebruikt $ctG
Check ($ct3.Bron -eq 'soort' -and $ct3.Titel -notmatch '\*|zooi|tank|uh ja') "geen scheldwoord, geen twijfelachtige zin, geen vulwoorden: $($ct3.Titel)"
# Een halve zin is geen titel (24 december: "Het is een ultra hardcore server en").
function Ct-Bron($w) { return (Kliplab-ClipTitel -Woorden $w -Kern @() -Game 'Arma Reforger' -Soort 'algemeen' -Naam 'half' -Gebruikt @{}).Bron }
foreach ($z in 'Het is een ultra hardcore server en', 'Die tank rijdt achter de...', 'We rennen snel weg omdat', 'Hij schiet gewoon door het') { Check ((Ct-Bron @(Ct-Woorden $z 0)) -eq 'soort') "halve zin is geen titel: $z" }
foreach ($z in 'Die hond gaat helemaal tegen je', 'Beetje net zoals...', 'Close the - raise the gate!', 'We hebben een lekker knock -out.', 'Echt, ik neuk jou niet!') { Check ((Ct-Bron @(Ct-Woorden $z 0)) -eq 'soort') "niet af, dus geen titel: $z" }
foreach ($z in 'Gaan we schieten of?', 'Ik ben alweer dood man.', 'Kijk uit achter je!', 'Wat een mooie knock-out!', 'Dat was echt het ergste van ooit.') { Check ((Ct-Bron @(Ct-Woorden $z 0)) -eq 'citaat') "hele zin mag wel: $z" }
# Een vlakke zin zegt een kijker niets (echte titels van 24 tot en met 29 december). Dan een titel die bij het moment past.
foreach ($z in 'Naar links draaien.', "There's another one.", 'Already have two.', 'Echt, echt lekker.', 'Gewoon letterlijk in de auto.', 'Hebt maar mijn broek op.', 'Niet zoveel als Flimpton ziet.', 'Ja, dat is wat ik wist.', 'Dan moet je erachter door.') { Check ((Ct-Bron @(Ct-Woorden $z 0)) -eq 'soort') "vlakke zin is geen titel: $z" }
# Vraagwoorden en "echt" niet in hoofdletters; een woord waar het om gaat wel.
function Ct-Op([string]$zin, $kern = @()) { return [string]@(ClipTitel-Citaten @(Ct-Woorden $zin 0) $kern | ForEach-Object { $_ })[0].Tekst }
Check ((Ct-Op 'Hoe ben jij doodgemaakt dan?') -ceq 'Hoe ben jij DOODGEMAAKT dan?' -and (Ct-Op 'Wat doen hun daar?') -ceq 'Wat doen hun daar?' -and (Ct-Op 'Wat een lag daar!' @('wat')) -ceq 'Wat een lag daar!' -and (Ct-Op 'Nee, dat is juist de grap.') -ceq 'NEE, dat is juist de grap.') "hoofdletters op het goede woord ($(Ct-Op 'Hoe ben jij doodgemaakt dan?'))"
# Een naam die niet in de namenlijst staat is vaak verkeerd verstaan (27 december: Tarek).
Check ((Ct-Bron @(Ct-Woorden 'Ja, wat denk je dat die denkt, Tarek?' 0)) -eq 'soort') 'onbekende naam: geen titel'
Check ((Ct-Bron @(Ct-Woorden 'Wat Help!' 0)) -eq 'citaat') 'uitroep met een hoofdletter is geen onbekende naam'
$script:TitelBekend = @{ tarek = $true }
Check ((Ct-Bron @(Ct-Woorden 'Ja, wat denk je dat die denkt, Tarek?' 0)) -eq 'citaat') 'naam uit de namenlijst mag wel in de titel'
$script:TitelBekend = @{}
# Zoals maak-staand.ps1 het doet: de woorden uit viraal.py, met de clip van 10 tot 20 seconden.
$cwAlle = @(Ct-Woorden 'Kom snel naar die grote brug' 9.4) + @(Ct-Woorden 'Daar rijdt een tank.' 13) + @(Ct-Woorden 'Niemand heeft nog kogels.' 16) + @(Ct-Woorden 'Straks gaan we allemaal kapot hier' 19.2)
$cw = Clip-Woorden $cwAlle 10.0 20.0 2.0
Check ($cw.Count -eq 15 -and $cw[0].w -eq 'naar' -and [Math]::Abs($cw[0].s - 2.0) -lt 0.01 -and $cw[0].p -eq 0.9) "woorden in de clip, met tijd en zekerheid ($($cw.Count))"
foreach ($w in $cw) { $w.s = 2.0; $w.e = 2.1 }      # stiltes weggeknipt: aan de nieuwe tijden is geen pauze meer te zien
$cz = @(ClipTitel-Citaten $cw @() | ForEach-Object { $_ })
Check ($cz.Count -eq 2 -and (@($cz.Tekst | Sort-Object) -join '|') -ceq 'Daar rijdt een tank.|Niemand heeft nog kogels.') "na het wegknippen van stiltes: losse zinnen blijven los, half begin en eind vallen af ($(@($cz.Tekst) -join '|'))"
Check ((Ct-Bron (Clip-Woorden @(Ct-Woorden 'Daar rijdt een grote tank' 1 0.3) 0 9 0)) -eq 'soort') 'slecht verstaan in de echte woorden: geen titel'
Check ((Clip-Woorden @() 0 9 0).Count -eq 0 -and (Clip-Woorden $null 0 9 0).Count -eq 0) 'geen woorden: lege lijst'
# 25 clips van dezelfde soort zonder woorden: allemaal een andere titel, nooit de oude vaste titel.
$ctG = @{}
$ctAlle = @(1..25 | ForEach-Object { (Kliplab-ClipTitel -Woorden @() -Kern @() -Game 'Arma Reforger' -Soort 'praten met anderen' -Naam ('Kliplab 2026-12-16 23-31-19 moment {0:D2}' -f $_) -Gebruikt $ctG).Titel })
Check (@($ctAlle | Select-Object -Unique).Count -eq 25) "25 clips, 25 verschillende titels ($(@($ctAlle | Select-Object -Unique).Count))"
Check (-not @($ctAlle | Where-Object { $_ -match 'Weer een moment uit de stream|\{game\}' }).Count) 'nooit de oude vaste titel of een lege {game}'
# Alles al gebruikt: de titel die het langst geleden is, zonder "(deel 4)" erachter (29 december: "Dit had niemand verwacht (deel 4)").
foreach ($ctSoort in 'dood met reactie', 'lachen of gillen', 'praten met anderen', 'druk gesprek met elkaar', 'algemeen', 'rustig') {
    $ctG = @{}
    $ctL = @(1..70 | ForEach-Object { (Kliplab-ClipTitel -Woorden @() -Kern @() -Game 'Arma Reforger' -Soort $ctSoort -Naam "lang $_" -Gebruikt $ctG).Titel })
    $ctPot = @($ctL | Select-Object -Unique).Count; $ctVorig = @{}; $ctKort = 999
    for ($i = 0; $i -lt $ctL.Count; $i++) { if ($ctVorig.ContainsKey($ctL[$i])) { $ctKort = [Math]::Min($ctKort, $i - $ctVorig[$ctL[$i]]) }; $ctVorig[$ctL[$i]] = $i }
    Check ($ctPot -ge 13 -and $ctKort -eq $ctPot -and -not @($ctL | Where-Object { $_ -match '\(deel' }).Count) "$($ctSoort): $ctPot titels, een titel komt pas terug als de andere geweest zijn (na $ctKort clips), geen (deel 2)"
}
# Zelfde clip = zelfde titel (ook bij opnieuw maken); losse clips beginnen op een andere plek in de lijst.
$ctA = (Kliplab-ClipTitel -Woorden @() -Kern @() -Game '' -Soort 'lachen of gillen' -Naam 'clip A' -Gebruikt @{}).Titel
Check ($ctA -eq (Kliplab-ClipTitel -Woorden @() -Kern @() -Game '' -Soort 'lachen of gillen' -Naam 'clip A' -Gebruikt @{}).Titel) "vaste titel per clip ($ctA)"
$ctVerschil = @(1..6 | ForEach-Object { (Kliplab-ClipTitel -Woorden @() -Kern @() -Game '' -Soort 'lachen of gillen' -Naam "clip $_" -Gebruikt @{}).Titel } | Select-Object -Unique).Count
Check ($ctVerschil -ge 3) "ook los van elkaar gemaakt krijgen clips verschillende titels ($ctVerschil van 6)"
Check ((Kliplab-ClipTitel -Woorden @() -Kern @() -Game '' -Soort 'onbekend' -Naam 'x' -Gebruikt @{}).Titel -notmatch '\{game\}|  ') 'zonder game en zonder bekende soort: een algemene titel'
# Geen lach of gil gehoord in de clip: geen titel over een lachbui, ook niet als alle rustige titels op zijn.
$ctTeVeel = '(?i)lach|gil|grappig|paniek|chaos|volume|helemaal los|niet missen|tot het einde|iedereen stuk'
Check ((ClipTitel-Soort 'lachen of gillen' 'rustig') -eq 'rustig' -and (ClipTitel-Soort 'lachen of gillen' 'direct') -eq 'lachen of gillen' -and (ClipTitel-Soort 'lachen of gillen' '') -eq 'lachen of gillen' -and (ClipTitel-Soort 'praten met anderen' 'rustig') -eq 'praten met anderen') 'titelsoort: rustig alleen als er geen lach of gil gehoord is'
foreach ($ctGame in 'Arma Reforger', '') {
    $ctG = @{}
    $ctR = @(1..40 | ForEach-Object { (Kliplab-ClipTitel -Woorden @() -Kern @() -Game $ctGame -Soort (ClipTitel-Soort 'lachen of gillen' 'rustig') -Naam "rustig $_" -Gebruikt $ctG).Titel })
    Check (-not @($ctR | Where-Object { $_ -match $ctTeVeel -or $_ -match '\{game\}' }).Count -and @($ctR | Select-Object -Unique).Count -ge 13) "rustige clip: 40 titels, geen enkele belooft een lachbui (game: '$ctGame', bijv. $($ctR[0]))"
}
# De wachtrij: clips met de oude vaste titel krijgen elk een eigen titel; hashtags en de rest blijven staan.
$ctMap = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-titel-test'
Remove-Item -Recurse -Force $ctMap -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force (Join-Path $ctMap 'Gepost'), (Join-Path $ctMap '_Oude versies') | Out-Null
$ctOud = 'Weer een moment uit de stream! ' + [char]::ConvertFromUtf32(0x1F3AE)
foreach ($i in 1..8) {
    $b = 'Kliplab 2026-12-16 23-31-19 moment {0:D2}' -f $i
    [IO.File]::WriteAllText((Join-Path $ctMap ($b + ' - tekst.txt')), ($ctOud + "`r`n`r`n#playingparentsnl #gamendeouders #armareforger`r`nRECLAME: nee`r`n"))
    [IO.File]::WriteAllText((Join-Path $ctMap ($b + ' - info.json')), ('{"versie":2,"soort":"' + $(if ($i -le 4) { 'dood met reactie' } else { 'praten met anderen' }) + '","game":"Arma Reforger"}'))
}
[IO.File]::WriteAllText((Join-Path (Join-Path $ctMap 'Gepost') 'Kliplab 2026-12-01 20-00-00 moment 01 - tekst.txt'), ($ctOud + "`r`n`r`n#gta6`r`n"))
# Een titel die al gepost is, en een oude versie (die telt niet mee).
[IO.File]::WriteAllText((Join-Path (Join-Path $ctMap 'Gepost') 'Kliplab 2026-12-01 20-00-00 moment 02 - tekst.txt'), ("Dit liep NIET goed af`r`n`r`n#arma`r`n"))
# Een titel met "(deel 4)" van Kliplab telt als dezelfde titel, met de datum van het bestand.
$ctDeel = Join-Path (Join-Path $ctMap 'Gepost') 'Kliplab 2026-12-01 20-00-00 moment 03 - tekst.txt'
[IO.File]::WriteAllText($ctDeel, ("Welke fout zie jij? (deel 4) " + [char]::ConvertFromUtf32(0x1F480) + "`r`n`r`n#arma`r`n")); [IO.File]::SetLastWriteTimeUtc($ctDeel, [datetime]::new(2026, 12, 1, 20, 0, 0, [DateTimeKind]::Utc))
$ctGt = Kliplab-GebruikteTitels $ctMap
Check ($ctGt[(ClipTitel-Sleutel 'Welke fout zie jij?')] -eq [datetime]::new(2026, 12, 1, 20, 0, 0).Ticks) 'titel met (deel 4) telt als dezelfde titel, met de datum erbij'
$ctN = Kliplab-VervangOudeTitels $ctMap
$ctTeksten = @(Get-ChildItem -LiteralPath $ctMap -Filter '* - tekst.txt' -File | ForEach-Object { [IO.File]::ReadAllText($_.FullName) })
$ctEerste = @($ctTeksten | ForEach-Object { ($_ -split "`r?`n")[0] })
Check ($ctN -eq 8 -and @($ctEerste | Select-Object -Unique).Count -eq 8 -and -not @($ctEerste | Where-Object { $_ -match 'Weer een moment' }).Count) "wachtrij: 8 clips, 8 eigen titels ($($ctEerste -join ' / '))"
Check (-not @($ctEerste | Where-Object { $_ -match '^Dit liep NIET goed af' }).Count) 'een titel die al in Gepost staat wordt niet nog eens gebruikt'
Check (-not @($ctTeksten | Where-Object { $_ -notmatch "`r`n`r`n#playingparentsnl #gamendeouders #armareforger`r`nRECLAME: nee`r`n$" }).Count) 'hashtags en andere regels blijven staan'
Check ([IO.File]::ReadAllText((Join-Path (Join-Path $ctMap 'Gepost') 'Kliplab 2026-12-01 20-00-00 moment 01 - tekst.txt')).StartsWith('Weer een moment')) 'geposte clips blijven zoals ze zijn'
Check ((Kliplab-VervangOudeTitels $ctMap) -eq 0) 'tweede keer: niets meer te doen'
# Klaarstaande clips met een halve zin als titel (echte titels van 20 tot en met 24 december).
$ctLach = [char]::ConvertFromUtf32(0x1F602)
$ctZinnen = [ordered]@{
    '01' = 'Het is een ultra hardcore server en'; '02' = 'Losgeslagen 25, net zoals'; '03' = 'Beetje net zoals...'; '04' = 'Coastal B -shooting.'
    '05' = 'Ik ben een naked warrior.'; '06' = 'Can we have cash over?'; '07' = 'Krik in die bek'; '08' = 'Er staat erin'
}
foreach ($i in $ctZinnen.Keys) {
    $b = 'Kliplab 2026-12-24 00-08-56 moment ' + $i
    [IO.File]::WriteAllText((Join-Path $ctMap ($b + ' - tekst.txt')), ('"' + $ctZinnen[$i] + '" ' + $ctLach + "`r`n`r`n#playingparentsnl #armareforger`r`nRECLAME: nee`r`n"))
    if ($i -ne '08') { [IO.File]::WriteAllText((Join-Path $ctMap ($b + ' - info.json')), '{"versie":2,"soort":"praten met anderen","score":88,"game":"Arma Reforger","twitch":{"van":"a","tot":"b"}}') }
}
# Zelf getypt (zonder de opmaak van Kliplab): blijft staan.
[IO.File]::WriteAllText((Join-Path $ctMap 'Kliplab 2026-12-24 00-08-56 moment 09 - tekst.txt'), "Onze hond en`r`n`r`n#x`r`n")
[IO.File]::WriteAllText((Join-Path $ctMap 'Kliplab 2026-12-24 00-08-56 moment 09 - info.json'), '{"soort":"praten met anderen"}')
$ctH = @(Kliplab-HerstelHalveTitels $ctMap @{ 'Kliplab 2026-12-24 00-08-56 moment 07' = $true })
Check ((@($ctH | ForEach-Object { $_.Naam.Substring($_.Naam.Length - 2) }) -join ',') -eq '01,02,03,04') "halve titels hersteld, hele zinnen, goedgekeurd, zelf getypt en zonder info blijven ($(@($ctH.Nieuw) -join ' / '))"
$ctT1 = [IO.File]::ReadAllText((Join-Path $ctMap 'Kliplab 2026-12-24 00-08-56 moment 01 - tekst.txt'))
Check ($ctT1.StartsWith($ctH[0].Nieuw + "`r`n`r`n#playingparentsnl #armareforger`r`nRECLAME: nee") -and $ctT1 -notmatch '"') 'halve titel weg, hashtags en andere regels blijven'
$ctI1 = [IO.File]::ReadAllText((Join-Path $ctMap 'Kliplab 2026-12-24 00-08-56 moment 01 - info.json')) | ConvertFrom-Json
Check ($ctI1.oudeTitel -eq ('"Het is een ultra hardcore server en" ' + $ctLach) -and $ctI1.score -eq 88 -and $ctI1.twitch.tot -eq 'b') 'oude titel bewaard in info.json, de rest ongewijzigd'
Check (@(Kliplab-HerstelHalveTitels $ctMap @{ 'Kliplab 2026-12-24 00-08-56 moment 07' = $true }).Count -eq 0) 'halve titels: tweede keer niets meer te doen'
Remove-Item -Recurse -Force $ctMap -ErrorAction SilentlyContinue

$gr = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-game-test'
Remove-Item -Recurse -Force $gr -ErrorAction SilentlyContinue
$soc = Join-Path $gr 'Socials'; $hulpT = Join-Path $gr 'Hulp'
New-Item -ItemType Directory -Force $soc, $hulpT | Out-Null
$cfgT = Join-Path $gr 'config.json'; $stT = Join-Path $gr 'gepost-v4.json'
$gamesT = @([ordered]@{ Naam = 'GTA 6'; Tags = @('gta6', 'gtavi') }, [ordered]@{ Naam = 'Arma Reforger'; Tags = @('armareforger', 'arma') })
[ordered]@{ Games = $gamesT; NtfyTopic = '' } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $cfgT -Encoding UTF8
'{"2026-12-01 01-44-00 m05":{"youtube":"abc"}}' | Set-Content -LiteralPath $stT -Encoding UTF8
function Maak-Clip([string]$stream, [int]$nr, [string]$tags) {
    $base = 'Kliplab {0} moment {1:D2}' -f $stream, $nr
    [IO.File]::WriteAllText((Join-Path $soc ($base + ' - staand.mp4')), 'x')
    [IO.File]::WriteAllText((Join-Path $soc ($base + ' - tekst.txt')), ("Weer een moment uit de stream!`r`n`r`n#playingparentsnl gamendeouders" + $tags + "`r`n"))
    [IO.File]::WriteAllText((Join-Path $soc ($base + ' - info.json')), '{"versie":2,"score":60,"game":""}')
}
# Stream A: 3 clips met #gta6 (bijv. via Claude) en 3 zonder game -> die 3 worden GTA 6. Een geposte clip blijft zoals hij is.
1..3 | ForEach-Object { Maak-Clip '2026-12-01 01-44-00' $_ ' #gta6' }; 4..6 | ForEach-Object { Maak-Clip '2026-12-01 01-44-00' $_ '' }
# Stream B: geen enkele clip met game -> Kliplab moet het vragen.
1..4 | ForEach-Object { Maak-Clip '2026-12-07 17-38-02' $_ '' }
$r = Kliplab-HerkenGames -Socials $soc -Hulp $hulpT -ConfigPad $cfgT -StatusPad $stT
Check ($r -and $r.Gezet -eq 2 -and $r.PerGame['GTA 6'] -eq 2) "stream met bekende game: 2 clips aangevuld (gezet $($r.Gezet))"
Check (@($r.Vragen).Count -eq 1 -and $r.Vragen[0].Stream -eq '2026-12-07 17-38-02' -and $r.Vragen[0].Aantal -eq 4) 'stream zonder game: wordt gevraagd'
$tA = [IO.File]::ReadAllText((Join-Path $soc 'Kliplab 2026-12-01 01-44-00 moment 04 - tekst.txt'))
Check ($tA -match '#gta6' -and $tA -match '#gamendeouders') "tekst aangevuld: $($tA.Trim() -replace "`r?`n", ' / ')"
Check ([IO.File]::ReadAllText((Join-Path $soc 'Kliplab 2026-12-01 01-44-00 moment 05 - tekst.txt')) -notmatch '#gta6') 'geposte clip niet aangepast'
$iA = Get-Content -Raw -LiteralPath (Join-Path $soc 'Kliplab 2026-12-01 01-44-00 moment 04 - info.json') | ConvertFrom-Json
Check ($iA.game -eq 'GTA 6' -and $iA.gamebron -eq 'stream') 'info.json: game en bron'
Check ((Kliplab-StreamGame $hulpT 'Kliplab 2026-12-01 01-44-00 moment 09') -eq 'GTA 6') 'nieuwe clip van dezelfde stream krijgt de game (maak-staand)'
Check ((Kliplab-StreamGame $hulpT 'Kliplab 2026-12-07 17-38-02 moment 09') -eq '') 'stream zonder keuze: nog geen game'
# Jij kiest: hele stream B is GTA 6.
$n = Kliplab-ZetGame -Socials $soc -Hulp $hulpT -Games $gamesT -Game 'GTA 6' -Stream '2026-12-07 17-38-02' -StatusPad $stT
Check ($n -eq 4) "game gekozen voor de stream: $n clips"
Check ((Kliplab-StreamGame $hulpT 'Kliplab 2026-12-07 17-38-02 moment 11') -eq 'GTA 6') 'keuze onthouden voor latere clips'
Check ($null -eq (Kliplab-HerkenGames -Socials $soc -Hulp $hulpT -ConfigPad $cfgT -StatusPad $stT)) 'daarna niets meer te doen'
# Alleen een clip: een andere stream, een clip.
Maak-Clip '2026-11-18 22-05-45' 1 ''; Maak-Clip '2026-11-18 22-05-45' 2 ''
$n = Kliplab-ZetGame -Socials $soc -Hulp $hulpT -Games $gamesT -Game 'Arma Reforger' -Clip 'Kliplab 2026-11-18 22-05-45 moment 01' -StatusPad $stT
Check ($n -eq 1 -and [IO.File]::ReadAllText((Join-Path $soc 'Kliplab 2026-11-18 22-05-45 moment 01 - tekst.txt')) -match '#armareforger' -and
    [IO.File]::ReadAllText((Join-Path $soc 'Kliplab 2026-11-18 22-05-45 moment 02 - tekst.txt')) -notmatch '#arma') 'game voor alleen een clip'
Check ((Get-GameFromText ([IO.File]::ReadAllText((Join-Path $soc 'Kliplab 2026-12-07 17-38-02 moment 01 - tekst.txt')))) -eq 'GTA 6') 'Clip-poster herkent de game in de aangevulde tekst'

"== Twitch-categorie (welke game stond er live tijdens de clip)"
$gamesTw = @(GameHerkenning-GamesUit @([ordered]@{ Naam = 'GTA 6'; Tags = @('gta6', 'gtavi') }, [ordered]@{ Naam = 'Arma Reforger'; Tags = @('armareforger', 'arma') }, [ordered]@{ Naam = 'Fall Guys'; Tags = @('fallguys') }))
Check ((GameHerkenning-TwitchNaarGame 'Grand Theft Auto VI' $gamesTw) -eq 'GTA 6') 'Twitch "Grand Theft Auto VI" = GTA 6 (beginletters gtavi)'
Check ((GameHerkenning-TwitchNaarGame 'Arma Reforger' $gamesTw) -eq 'Arma Reforger') 'Twitch "Arma Reforger"'
Check ((GameHerkenning-TwitchNaarGame 'Fall Guys' $gamesTw) -eq 'Fall Guys') 'Twitch "Fall Guys"'
Check ((GameHerkenning-TwitchNaarGame 'Just Chatting' $gamesTw) -eq '') 'Twitch "Just Chatting" is geen game'
# Stream 16-12 om 20:00. Om 20:00 en 20:05 GTA, om 21:30 Arma. Moment 01 begint na 5 min, moment 02 na 95 min.
$knip = Join-Path $gr 'Knippen'; New-Item -ItemType Directory -Force $knip | Out-Null
[IO.File]::WriteAllLines((Join-Path $knip '2026-12-16 20-00-00.gedaan.txt'), [string[]]@('300.0;30.0;Kliplab 2026-12-16 20-00-00 moment 01.mp4;actie;1;2;0.9', '5700.0;30.0;Kliplab 2026-12-16 20-00-00 moment 02.mp4;actie;1;2;0.8'))
[IO.File]::WriteAllLines((Join-Path $hulpT 'twitch-games.txt'), [string[]]@('2026-12-16 20:00:30;Grand Theft Auto VI', '2026-12-16 20:05:30;Grand Theft Auto VI', '2026-12-16 21:30:10;Arma Reforger'))
Check ((GameHerkenning-ClipTijd $hulpT 'Kliplab 2026-12-16 20-00-00 moment 02') -eq [datetime]'2026-12-16 21:35:00') 'tijd van de clip uit de kniplijst'
Check ((Kliplab-TwitchGame $hulpT 'Kliplab 2026-12-16 20-00-00 moment 01' $gamesTw) -eq 'GTA 6') 'clip aan het begin: GTA 6'
Check ((Kliplab-TwitchGame $hulpT 'Kliplab 2026-12-16 20-00-00 moment 02' $gamesTw) -eq 'Arma Reforger') 'clip na de wissel: Arma Reforger'
Check ((Kliplab-StreamGame $hulpT 'Kliplab 2026-12-16 20-00-00 moment 02' $gamesTw) -eq 'Arma Reforger') 'maak-staand krijgt de Twitch-game'
Check ((Kliplab-TwitchGame $hulpT 'Kliplab 2026-12-20 20-00-00 moment 01' $gamesTw) -eq '') 'andere dag: geen Twitch-game'
Maak-Clip '2026-12-16 20-00-00' 1 ''; Maak-Clip '2026-12-16 20-00-00' 2 ''
$r = Kliplab-HerkenGames -Socials $soc -Hulp $hulpT -ConfigPad $cfgT -StatusPad $stT
Check ($r.Gezet -eq 2 -and @($r.Vragen | Where-Object { $_.Stream -eq '2026-12-16 20-00-00' }).Count -eq 0) "clips via Twitch aangevuld zonder te vragen (gezet $($r.Gezet))"
Check ([IO.File]::ReadAllText((Join-Path $soc 'Kliplab 2026-12-16 20-00-00 moment 02 - tekst.txt')) -match '#armareforger') 'clip na de wissel krijgt #armareforger'
Check ((Get-Content -Raw -LiteralPath (Join-Path $soc 'Kliplab 2026-12-16 20-00-00 moment 01 - info.json') | ConvertFrom-Json).gamebron -eq 'twitch') 'bron is twitch'
# Een nieuwe game (31 december: League of Legends stond wel op Twitch, niet in de instellingen).
[IO.File]::AppendAllText((Join-Path $hulpT 'twitch-games.txt'), "2026-12-31 15:22:00;League of Legends`r`n2026-12-31 15:27:00;League of Legends`r`n2026-12-30 20:01:00;Just Chatting`r`n")
1..3 | ForEach-Object { Maak-Clip '2026-12-31 15-21-30' $_ '' }; Maak-Clip '2026-12-30 20-00-00' 1 ''
$r = Kliplab-HerkenGames -Socials $soc -Hulp $hulpT -ConfigPad $cfgT -StatusPad $stT
$vL = @($r.Vragen | Where-Object { $_.Stream -eq '2026-12-31 15-21-30' })[0]; $vJ = @($r.Vragen | Where-Object { $_.Stream -eq '2026-12-30 20-00-00' })[0]
Check ($vL.Twitch -eq 'League of Legends' -and $vL.Aantal -eq 3 -and $vJ -and $vJ.Twitch -eq '') "nieuwe game op Twitch: Kliplab noemt hem, Just Chatting niet ($($vL.Twitch) / $($vJ.Twitch))"
$mL = GameHerkenning-Vraag $vL '31 dec 15:21' $true; $mL2 = GameHerkenning-Vraag $vL '31 dec 15:21' $false; $mJ = GameHerkenning-Vraag $vJ '30 dec 20:00' $true
Check ($mL -match 'speelde je League of Legends' -and $mL -match 'staat nog niet in Kliplab' -and $mL -match 'niet gepost' -and $mL2 -notmatch 'niet gepost|Overgeslagen' -and $mJ -match 'Welke game' -and $mJ -match 'Andere game') 'de melding zegt wat er is, en alleen "niet gepost" als dat zo is'
$ng = GameHerkenning-NieuweGame ('Pok' + [char]0xE9 + 'mon Legends: Z-A')
Check ($ng.Naam -eq 'Pokemon Legends Z-A' -and $ng.Tags[0] -eq 'pokemonlegendsza' -and $null -eq (GameHerkenning-NieuweGame '2048') -and $null -eq (GameHerkenning-NieuweGame ' ')) "nieuwe game: naam en hashtag ($($ng.Naam), $($ng.Tags[0]))"
Check ((GameHerkenning-TwitchNaarGame ('Pok' + [char]0xE9 + 'mon Legends: Z-A') @($ng)) -eq $ng.Naam) 'nieuwe game: Twitch wijst daarna naar die game'
$gamesL = @($gamesT) + (GameHerkenning-NieuweGame $vL.Twitch)
[ordered]@{ Games = $gamesL; NtfyTopic = '' } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $cfgT -Encoding UTF8
$r = Kliplab-HerkenGames -Socials $soc -Hulp $hulpT -ConfigPad $cfgT -StatusPad $stT
Check ($r.PerGame['League of Legends'] -eq 3 -and [IO.File]::ReadAllText((Join-Path $soc 'Kliplab 2026-12-31 15-21-30 moment 02 - tekst.txt')) -match '#leagueoflegends') 'na het toevoegen krijgen alle clips van die stream de game'
# Verkeerde game (Twitch stond nog op de vorige): zelf kiezen vervangt hem, ook voor clips die nog komen.
[IO.File]::WriteAllText((Join-Path $soc 'Kliplab 2026-12-31 15-21-30 moment 03 - tekst.txt'), "Zelf getypt`r`n`r`n#playingparentsnl #arma #armareforger`r`n")
[IO.File]::WriteAllText((Join-Path $soc 'Kliplab 2026-12-31 15-21-30 moment 03 - info.json'), '{"score":60,"game":"Arma Reforger"}')
$n = Kliplab-ZetGame -Socials $soc -Hulp $hulpT -Games $gamesL -Game 'GTA 6' -Stream '2026-12-31 15-21-30' -Clip 'Kliplab 2026-12-31 15-21-30 moment 01' -StatusPad $stT
$tV = [IO.File]::ReadAllText((Join-Path $soc 'Kliplab 2026-12-31 15-21-30 moment 02 - tekst.txt'))
Check ($n -eq 2 -and $tV -match '#gta6' -and $tV -notmatch '#league' -and $tV -match '#playingparentsnl #gamendeouders') "verkeerde game vervangen ($n clips): $($tV.Trim() -replace "`r?`n", ' / ')"
Check ([IO.File]::ReadAllText((Join-Path $soc 'Kliplab 2026-12-31 15-21-30 moment 03 - tekst.txt')) -match '#armareforger') 'een game die je zelf typte blijft staan bij een keuze voor de hele stream'
Check ((Kliplab-StreamGame $hulpT 'Kliplab 2026-12-31 15-21-30 moment 04' $gamesL) -eq 'GTA 6') 'jouw keuze voor de stream gaat voor de Twitch-categorie'
$n = Kliplab-ZetGame -Socials $soc -Hulp $hulpT -Games $gamesL -Game 'League of Legends' -Clip 'Kliplab 2026-12-31 15-21-30 moment 03' -StatusPad $stT
$tV = [IO.File]::ReadAllText((Join-Path $soc 'Kliplab 2026-12-31 15-21-30 moment 03 - tekst.txt'))
Check ($n -eq 1 -and $tV.Trim() -match '#playingparentsnl #leagueoflegends$' -and $tV -notmatch '#arma') "de clip die je kiest krijgt altijd jouw game: $($tV.Trim() -replace "`r?`n", ' / ')"
# In beeld een andere game dan op Twitch (1 januari: League of Legends gespeeld, Twitch stond nog op Arma Reforger).
# Het lezen van het beeld zelf is hier nagemaakt (kan alleen op Windows).
$bdAi = Join-Path $gr 'AI-clips'; New-Item -ItemType Directory -Force $bdAi | Out-Null
$bdS = (Get-Date).AddDays(-1).Date.AddHours(12).ToString('yyyy-MM-dd HH-mm-ss'); $bdD = $bdS.Substring(0, 10)
[IO.File]::WriteAllText((Join-Path $hulpT 'twitch-games.txt'), "$bdD 12:01:00;Arma Reforger`r`n$bdD 12:31:00;Arma Reforger`r`n$bdD 17:00:00;Grand Theft Auto VI`r`n")
function Bd-Clip([int]$nr, [string]$tags, [string]$info, [string]$titel = 'Dit ging mis') {
    $base = 'Kliplab {0} moment {1:D2}' -f $bdS, $nr
    [IO.File]::WriteAllText((Join-Path $soc ($base + ' - staand.mp4')), 'x')
    [IO.File]::WriteAllText((Join-Path $soc ($base + ' - tekst.txt')), ($titel + "`r`n`r`n#playingparentsnl" + $tags + " #gamendeouders`r`n"))
    [IO.File]::WriteAllText((Join-Path $soc ($base + ' - info.json')), $info)
}
function Bd-Tekst([int]$nr) { return [IO.File]::ReadAllText((Join-Path $soc ('Kliplab {0} moment {1:D2} - tekst.txt' -f $bdS, $nr))) }
# 1 en 2: gemaakt met 1.35.2 (zonder gamebron). 3: via Twitch. 4: door jou gekozen. 5: door Claude. 6: hashtag zelf getypt.
Bd-Clip 1 ' #ArmaReforger' '{"score":94,"game":"Arma Reforger","claude":"","hook":"Hier ging iedereen stuk"}'
Bd-Clip 2 ' #ArmaReforger' '{"score":54,"game":"Arma Reforger","claude":"","hook":"Arma Reforger kent geen genade"}'
Bd-Clip 3 ' #ArmaReforger' '{"score":60,"game":"Arma Reforger","gamebron":"stream","claude":"","hook":"Wat?"}' 'Lachen in Arma Reforger'
Bd-Clip 4 ' #ArmaReforger' '{"score":60,"game":"Arma Reforger","gamebron":"gekozen","hook":"Wat?"}'
Bd-Clip 5 ' #ArmaReforger' '{"score":60,"game":"Arma Reforger","claude":"80","hook":"Wat?"}'
Bd-Clip 6 ' #ArmaReforger' '{"score":60,"game":"","claude":"","hook":"Wat?"}'
$bdN = 'Kliplab ' + $bdS + ' moment 0'
[IO.File]::WriteAllText((Join-Path $bdAi ($bdN + '1.mp4')), 'x')
[IO.File]::WriteAllText((Join-Path $bdAi 'Kliplab 2026-01-02 10-00-00 moment 01.mp4'), 'x')
Check ((@(GameTekst-NieuweStreams $bdAi) -join ',') -eq $bdS) 'alleen streams van de laatste dagen worden nagekeken'
[ordered]@{ Games = $gamesT; NtfyTopic = '' } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $cfgT -Encoding UTF8
$bdGT = @(GameHerkenning-GamesUit $gamesT); $bdGL = @(GameHerkenning-GamesUit $gamesL)
Check ((Kliplab-StreamGame $hulpT ($bdN + '9') $bdGT) -eq 'Arma Reforger') 'zonder nakijken: de game van Twitch'
function GameTekst-Start { return $true }
$script:bdGelezen = 0
function Kliplab-LeesGame { param($Stream, $Games, $OpnameMap, $ClipMappen, $Hulp, $Ffmpeg, $Ffprobe, $Tussen) $script:bdGelezen++; [pscustomobject]@{ Game = 'League of Legends'; Tel = @{ 'League of Legends' = 5 }; Beelden = 60 } }
$bdArg = @{ Socials = $soc; Hulp = $hulpT; OpnameMap = $gr; ClipMappen = @($bdAi); Ffmpeg = ''; Ffprobe = ''; ConfigPad = $cfgT; StatusPad = $stT; AlleenNieuw = $true }
# Eerst: League of Legends staat nog niet in de instellingen.
$k = Kliplab-LeesVolgendeGame @bdArg
Check ($k.Stream -eq $bdS -and $k.Anders.Aantal -eq 3 -and $k.Anders.Oud -eq 'Arma Reforger' -and $k.Anders.Nieuw -eq 'League of Legends') "andere game in beeld dan op Twitch: gezien en verbeterd ($($k.Anders.Aantal) clips)"
Check (-not @(1, 2, 3 | Where-Object { (Bd-Tekst $_) -match '(?i)#arma' }).Count -and (Bd-Tekst 1) -match '#playingparentsnl #gamendeouders') 'nog niet ingesteld: de verkeerde hashtag gaat weg, de rest blijft'
Check (@(4, 5, 6 | Where-Object { (Bd-Tekst $_) -match '#ArmaReforger' }).Count -eq 3) 'door jou gekozen, door Claude gezien of zelf getypt: blijft staan'
Check ((Kliplab-StreamGame $hulpT ($bdN + '9') $bdGT) -eq '') 'nieuwe clips krijgen dan geen game in plaats van de verkeerde'
Check ($null -eq (Kliplab-LeesVolgendeGame @bdArg) -and $script:bdGelezen -eq 1) 'elke stream wordt een keer bekeken'
$bdV = @((Kliplab-HerkenGames -Socials $soc -Hulp $hulpT -ConfigPad $cfgT -StatusPad $stT -Proef).Vragen | Where-Object { $_.Stream -eq $bdS })[0]
Check ($bdV.Aantal -eq 3 -and $bdV.Twitch -eq 'League of Legends' -and (GameHerkenning-Vraag $bdV '1 jan 12:00' $false) -match 'zag Kliplab League of Legends in beeld') 'Kliplab vraagt om de game toe te voegen en noemt hem'
$bdH = @(Kliplab-VerkeerdeHook -Socials $soc -Games $bdGT -Stream $bdS -Oud $k.Anders.Oud -StatusPad $stT)
Check (($bdH -join ',') -eq ($bdN + '2,' + $bdN + '3')) "verkeerde game in de hooktekst of titel gevonden ($($bdH -join ', '))"
New-Item -ItemType Directory -Force (Join-Path $hulpT 'opnieuw') | Out-Null
[IO.File]::WriteAllText((Join-Path (Join-Path $hulpT 'opnieuw') ($bdN + '3.txt')), "telefoon`r`nkeuze=hook")
Check ((Kliplab-VraagOpnieuw $hulpT $bdH) -eq 1 -and [IO.File]::ReadAllText((Join-Path (Join-Path $hulpT 'opnieuw') ($bdN + '3.txt'))) -match 'keuze=hook') 'die clips worden opnieuw gemaakt, een briefje van jou blijft zoals het was'
# Daarna voeg je de game toe.
[ordered]@{ Games = $gamesL; NtfyTopic = '' } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $cfgT -Encoding UTF8
$r = Kliplab-HerkenGames -Socials $soc -Hulp $hulpT -ConfigPad $cfgT -StatusPad $stT
Check ($r.PerGame['League of Legends'] -eq 3 -and (Bd-Tekst 2) -match '#leagueoflegends') 'na het toevoegen krijgen die clips de goede hashtag'
Check ((Kliplab-StreamGame $hulpT ($bdN + '9') $bdGL) -eq 'League of Legends') 'en nieuwe clips van die stream ook'
# Staat de game al in de instellingen, dan meteen goed.
Bd-Clip 1 ' #ArmaReforger' '{"score":94,"game":"Arma Reforger","claude":"","hook":"Hier ging iedereen stuk"}'
$k = Kliplab-CorrigeerGame -Socials $soc -Hulp $hulpT -Games $bdGL -Stream $bdS -StatusPad $stT
Check ($k.Aantal -eq 1 -and (Bd-Tekst 1) -match '#leagueoflegends' -and (Bd-Tekst 1) -notmatch '(?i)#arma') 'al ingesteld: hashtag meteen vervangen'
# Wissel je op Twitch tijdens de stream van game, dan houdt iemand dat bij en gaat Twitch voor.
[IO.File]::AppendAllText((Join-Path $hulpT 'twitch-games.txt'), "$bdD 12:40:00;Grand Theft Auto VI`r`n")
Check ((Kliplab-StreamGame $hulpT ($bdN + '9') $bdGL) -ne 'League of Legends') 'wissel op Twitch tijdens de stream: Twitch per clip gaat voor'
[IO.File]::WriteAllText((Join-Path $hulpT 'twitch-games.txt'), "$bdD 12:01:00;Arma Reforger`r`n$bdD 12:31:00;Arma Reforger`r`n")
# Jouw keuze voor de hele stream gaat voor alles, en vervangt ook de game bij clips van voor 1.38 (zonder gamebron).
Bd-Clip 1 ' #ArmaReforger' '{"score":94,"game":"Arma Reforger","claude":"","hook":"Hier ging iedereen stuk"}'
$n = Kliplab-ZetGame -Socials $soc -Hulp $hulpT -Games $gamesL -Game 'GTA 6' -Stream $bdS -StatusPad $stT
Check ((Bd-Tekst 1) -match '#gta6' -and (Bd-Tekst 1) -notmatch '(?i)#arma' -and (Bd-Tekst 4) -match '#ArmaReforger') "hele stream kiezen: ook clips van een oude versie ($n)"
Check ((Kliplab-StreamGame $hulpT ($bdN + '9') $bdGL) -eq 'GTA 6' -and $null -eq (Kliplab-CorrigeerGame -Socials $soc -Hulp $hulpT -Games $bdGL -Stream $bdS -StatusPad $stT)) 'jouw keuze gaat ook voor wat er in beeld stond'
. $gtSrc
# Ophalen bij de server (nagebootst).
function Invoke-RestMethod { param($Uri, $TimeoutSec) $script:twUri = $Uri; [pscustomobject]@{ live = $true; game = 'Fall Guys' } }
$g = Kliplab-VolgTwitch $hulpT 'https://kliplab.example/' '@PlayingParentsNL'
Check ($g -eq 'Fall Guys' -and $script:twUri -eq 'https://kliplab.example/twitch/game?login=playingparentsnl') "game opgehaald bij de server ($script:twUri)"
Check (@(Lees-TwitchGames $hulpT)[-1].Game -eq 'Fall Guys') 'meting bewaard'
function Invoke-RestMethod { param($Uri, $TimeoutSec) [pscustomobject]@{ live = $false; game = '' } }
Check ((Kliplab-VolgTwitch $hulpT 'https://kliplab.example' 'playingparentsnl') -eq '') 'niet live: niets bewaard'
function Invoke-RestMethod { param($Uri, $TimeoutSec) throw 'geen internet' }
Check ($null -eq (Kliplab-VolgTwitch $hulpT 'https://kliplab.example' 'playingparentsnl')) 'geen internet: geen fout, wel $null'
Remove-Item function:Invoke-RestMethod
Remove-Item -Recurse -Force $gr -ErrorAction SilentlyContinue
# De Clip-poster hierboven zette $KliplabServer op de echte server; de accounttest hieronder moet een onbereikbare server gebruiken.
$KliplabServer = ''

"Kliplab-account (tweestapsverificatie)"
$accSrc = Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'account.ps1'
$t=$null;$e=$null; [void][System.Management.Automation.Language.Parser]::ParseFile($accSrc,[ref]$t,[ref]$e)
Check ($e.Count -eq 0) "account.ps1 syntax ($($e.Count) fouten)"
$oudAppData = $env:APPDATA
$env:APPDATA = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-account-test'
Remove-Item -Recurse -Force $env:APPDATA -ErrorAction SilentlyContinue
$env:KLIPLAB_SERVER = 'http://127.0.0.1:9'          # niemand luistert: server onbereikbaar
. $accSrc
Check ((Account-Foutmelding @{ Status = 0; Data = $null }) -match 'niet bereikbaar') 'melding als de server onbereikbaar is'
Check ((Account-Foutmelding @{ Status = 401; Data = [pscustomobject]@{ error_description = 'De code klopt niet.' } }) -eq 'De code klopt niet.') 'melding van de server wordt getoond'
Check ((Invoke-KliplabAccount 'GET' '/account/status' $null '').Status -eq 0) 'onbereikbare server geeft status 0'
Check (Kliplab-AccountPoort) 'nog nooit een account en geen server: Kliplab gaat open'
Bewaar-Account 'a@b.nl' 'sessie-123' ((Nu-Ms) + 86400000)
Check ((Account-Sessie (Lees-Account)) -eq 'sessie-123') 'sessie versleuteld bewaard en terug gelezen'
Check (-not ((Get-Content -Raw -LiteralPath $script:AccountPad) -match 'sessie-123')) 'sessie staat niet leesbaar in account.json'
Check (Kliplab-AccountPoort) 'geldige sessie en server tijdelijk onbereikbaar: Kliplab gaat open'
Check ((Kliplab-AccountEmail) -eq 'a@b.nl') 'ingelogd e-mailadres'
Kliplab-Uitloggen
Check (-not (Account-Sessie (Lees-Account)) -and (Lees-Account).Email -eq 'a@b.nl') 'uitloggen wist de sessie, e-mailadres blijft voor de volgende keer'
Remove-Item Env:KLIPLAB_SERVER
Remove-Item -Recurse -Force $env:APPDATA -ErrorAction SilentlyContinue
$env:APPDATA = $oudAppData

"== Kliplab: beweging (animaties) =="
# Tekencode in een .GetNewClosure() ziet de functies van Stream-app.ps1 niet (die draait in een eigen module).
# Zo'n aanroep geeft pas een fout op het moment dat er getekend wordt; deze test vangt dat vooraf.
$sa = Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'Stream-app.ps1'
$tk = $null; $pe = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($sa, [ref]$tk, [ref]$pe)
Check ($pe.Count -eq 0) 'Stream-app.ps1 zonder syntaxfouten'
$eigen = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
$sluit = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and [string]$n.Member -eq 'GetNewClosure' }, $true))
$mis = @()
foreach ($c in $sluit) {
    foreach ($cmd in $c.Expression.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        $nm = $cmd.GetCommandName()
        if ($nm -and $eigen -contains $nm) { $mis += ($nm + ' (regel ' + $cmd.Extent.StartLineNumber + ')') }
    }
}
Check ($sluit.Count -ge 5 -and $mis.Count -eq 0) ("geen eigen functies in tekencode met GetNewClosure ($($sluit.Count) blokken) $($mis -join ', ')")
$bron = Get-Content -Raw -LiteralPath $sa
Check ($bron -match 'Animaties\s+=\s+\$true' -and $bron -match "'BeeldKijken', 'Animaties'") 'instelling Animaties: standaard aan en blijft bewaard bij Opslaan'
Check ($bron -match "Opmaak\s+=\s+'automatisch'" -and $bron -match 'BeeldKijken\s+=\s+\$true' -and $bron -match "'HookSoort', 'Opmaak', 'BeeldKijken'") 'instellingen Opmaak en BeeldKijken: automatisch en aan, en blijven bewaard bij Opslaan'
Check ($bron -match 'StiltesKnippen = \$true' -and $bron -match '\$n\.StiltesKnippen = \[bool\]\$chkStiltes\.Checked' -and $bron -match '\$chkStiltes\.Checked = \[bool\]\$Inst\.StiltesKnippen') 'instelling "Dode stukken eruit": standaard aan, met een vinkje bij Instellingen > Viraal dat Opslaan bewaart (de kliktest op Windows klikt het echt)'
# 1.20.0: tabblad Viraal. Het clip-recept staat daar, Recept opslaan bewaart elk onderdeel van het recept zonder
# Kliplab opnieuw te starten, en Opslaan bij Instellingen bewaart het recept ook nog (de vinkjes zijn dezelfde).
$saAst = [System.Management.Automation.Language.Parser]::ParseFile($sa, [ref]$null, [ref]$null)
$recept = $saAst.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Bewaar-Recept' }, $true)
$receptTekst = $(if ($recept) { $recept.Body.Extent.Text } else { '' })
$receptMis = @('SterkeStart', 'Hooktekst', 'ChatHook', 'Ondertitels', 'AutoZoom', 'ClipStijl', 'StiltesKnippen', 'ProBewerking', 'MinScore', 'LangsteClip' | Where-Object { $receptTekst -notmatch ('\$n\.' + $_ + '\s*=') })
Check ($recept -and $receptMis.Count -eq 0 -and $receptTekst -notmatch 'herstart|\.Close\(' -and $receptTekst -match 'Lees-Instellingen' -and $receptTekst -match 'Zet-MinScore') ('Viraal > Recept opslaan bewaart het hele recept (ontbreekt: ' + ($receptMis -join ', ') + ') vanuit het bestand, zonder herstart')
Check ($bron -match "'Posten', 'Viraal', 'Instellingen'\) \{" -and $bron -match "'Viraal' \{ Ververs-Viraal \}" -and $bron -match "'D3' = 'Viraal'") 'tabblad Viraal staat in het menu (tussen Clips en Instellingen), ververst bij openen en heeft Ctrl+3'
# 1.25.0: minder knoppen. Vier tabbladen (de pagina Posten heet Clips), Viraal zonder eigen cliplijst, geen Bladeren-knoppen.
Check ($bron -match "NavTekst = @\{ 'Posten' = 'Clips' \}" -and $bron -match 'foreach \(\$naam in ''Aan de slag'', ''Overzicht'', ''Posten'', ''Viraal'', ''Instellingen''\)') 'minder knoppen: vier tabbladen, Posten heet Clips in het menu'
Check ($bron -notmatch "Knop 'Bladeren'" -and $bron -notmatch "Knop 'Recept opslaan'" -and $bron -notmatch "Knop 'Post volgende clip'" -and $bron -notmatch "Knop 'Pro-bewerking'" -and $bron -notmatch 'lvViraal') 'minder knoppen: Bladeren, Recept opslaan, Post volgende clip, losse Pro-bewerking en de scorelijst bij Viraal zijn weg'
Check ($bron -match 'receptKlok' -and $bron -match "Bewaar-Recept -Stil") 'Viraal: het recept wordt vanzelf bewaard na een wijziging'
Check ($bron -notmatch '\$kInstKoppel, \$kInstViraal' -and $bron -match 'foreach \(\$k in \$kViraalLeer, \$kInstViraal, \$kViraalTrend') 'het clip-recept staat op Viraal en niet meer bij Instellingen'
Check ($bron -match 'catch \{\s*# Gaat er iets mis in de beweging[\s\S]{0,200}\$form\.Opacity = 1\.0') 'fout in de beweging: venster wordt altijd zichtbaar (geen onzichtbaar venster)'
# 1.18.0: rust in het venster. Niets beweegt vanzelf (geen lichtje over de lijnen, glans over knoppen, scanlijn,
# ademend logo of bewegende aurora) en een andere pagina wordt in een keer getekend.
$bwStap = [regex]::Match($bron, '(?s)function Bw-Stap\(.*?\n\}').Value
Check ($bwStap -and $bwStap -notmatch '% 9\.0' -and $bwStap -notmatch 'Aurora\.Vlakken' -and $bwStap -notmatch 'zijKop\.Invalidate' -and $bwStap -notmatch 'zijStatus\.Invalidate') 'rust: de klok laat niets vanzelf bewegen (geen golf van 9 seconden, geen aurora, logo of scanlijn)'
Check ($bron -notmatch 'Een lichtje: bij het oplichten' -and $bron -notmatch 'Glans: elke 9 seconden' -and $bron -notmatch 'scanlijn heen en weer') 'rust: geen wit lichtje over de kaarten, geen glans over de knoppen, geen scanlijn bij de clip-hulp'
Check ($bron -match '\$t = 0\.0\s+# de aurora staat stil') 'rust: de aurora-achtergrond staat stil'
Check ($bron -match '(?s)function Toon-Pagina\(.*?SendMessage\(\$inhoud\.Handle, 0x000B, \[IntPtr\]::Zero.*?finally.*?0x000B, \[IntPtr\]1') 'pagina wisselen: eerst klaarzetten zonder tekenen (WM_SETREDRAW), daarna in een keer tekenen'
Check ($bron -notmatch '\$form\.Opacity = 0\.0') 'opstarten zonder doorzichtig invloeien (geen zwarte flits)'
Check ($bron -match "'Animaties', 'NamenOmgezet', 'Venster', 'UpdateOvergeslagen'") 'Opslaan bij Instellingen bewaart ook NamenOmgezet, Venster en UpdateOvergeslagen'

"=================== Clips keuren op je telefoon (telefoon.ps1 tegen een lokale Kliplab-server) ==================="
. (Join-Path $repo 'Kliplab/app/telefoon.ps1')
$tRoot = Join-Path ([IO.Path]::GetTempPath()) 'kliplab-telefoon-test'
Remove-Item -Recurse -Force $tRoot -ErrorAction SilentlyContinue
$tCfg = Join-Path $tRoot 'AppData'; $tSoc = Join-Path $tRoot 'Clips voor socials'; $tHulp = Join-Path $tRoot 'Hulp'
foreach ($d in $tCfg, $tSoc, $tHulp) { New-Item -ItemType Directory -Force $d | Out-Null }
"== Wat mag gepost worden"
$tt = Telefoon-Lees $tCfg
Check (-not $tt.Aan -and -not $tt.VoorPosten -and (Telefoon-Reden $tt $tSoc 'Kliplab x') -eq '') 'standaard uit, en "pas posten na goedkeuring" standaard uit: niets verandert aan posten'
$tt.Aan = $true; $tt.Map = $tSoc; $tt.VoorPosten = $true
(Telefoon-Clip $tt 'Kliplab goed').Status = 'goed'; (Telefoon-Clip $tt 'Kliplab af').Status = 'afgekeurd'; (Telefoon-Clip $tt 'Kliplab bezig').Status = 'bezig'
Check ((Telefoon-Reden $tt $tSoc 'Kliplab goed') -eq '' -and (Telefoon-IsGoed $tt 'Kliplab goed')) 'goedgekeurd: mag gepost worden'
Check ((Telefoon-Reden $tt $tSoc 'Kliplab af') -match 'afgekeurd' -and (Telefoon-Reden $tt $tSoc 'Kliplab nieuw') -match 'wacht op je goedkeuring' -and (Telefoon-Reden $tt $tSoc 'Kliplab bezig') -match 'opnieuw gemaakt') 'afgekeurd, nog niet gekeurd en in de maak: niet vanzelf posten'
Check ((Telefoon-Reden $tt (Join-Path $tRoot 'ander kanaal') 'Kliplab nieuw') -eq '') 'een ander kanaal met een eigen clipsmap wacht niet op de telefoon'
$tt.VoorPosten = $false
Check ((Telefoon-Reden $tt $tSoc 'Kliplab nieuw') -eq '' -and (Telefoon-Reden $tt $tSoc 'Kliplab af') -match 'afgekeurd') 'zonder "pas posten na goedkeuring": alleen afgekeurde clips wachten'
Telefoon-Bewaar $tCfg $tt
$tt2 = Telefoon-Lees $tCfg
Check ($tt2.Aan -and -not $tt2.VoorPosten -and (Telefoon-IsGoed $tt2 'Kliplab goed') -and [string]$tt2.Clips.'Kliplab af'.Status -eq 'afgekeurd') 'telefoon.json bewaren en teruglezen'
"== Leren van je keuzes"
# telefoon.json kapot (pc viel uit tijdens het schrijven): de vorige versie, niet leeg (dan zou keuren uit gaan)
Telefoon-Bewaar $tCfg $tt2
$jsonT = [IO.File]::ReadAllText((Telefoon-Pad $tCfg))
foreach ($kapot in '', '{"Aan": tr') {
    [IO.File]::WriteAllText((Telefoon-Pad $tCfg), $kapot)
    $tk = Telefoon-Lees $tCfg
    Check ($tk.Aan -and [string]$tk.Clips.'Kliplab af'.Status -eq 'afgekeurd') "telefoon.json onleesbaar ('$kapot'): keuringen uit de vorige versie"
}
[IO.File]::WriteAllText((Telefoon-Pad $tCfg), $jsonT)
$lt = Telefoon-Lees (Join-Path $tRoot 'leeg')
$lt.Keuzes = @(
    1..4 | % { [pscustomobject]@{ Keuze = 'goed'; Duim = 'op'; Stijl = 'filmisch'; Hooksoort = 'vraag'; Opmaak = 'heel' } }
    1..2 | % { [pscustomobject]@{ Keuze = 'opnieuw'; Duim = ''; Stijl = 'chaos'; Hooksoort = 'schok' } }
    1..3 | % { [pscustomobject]@{ Keuze = 'rustig'; Duim = ''; Stijl = 'chaos'; Hooksoort = 'schok' } }
)
$lg = Telefoon-Leer $tCfg $lt
Check ($lg.rustiger -and $lg.beste_stijl -eq 'filmisch' -and $lg.beste_hook -eq 'vraag' -and (Test-Path -LiteralPath (Join-Path $tCfg 'telefoon-geleerd.json'))) "vaak Effecten minder en Filmisch goedgekeurd: rustiger, beste stijl $($lg.beste_stijl), beste hook $($lg.beste_hook)"
Check ($lg.beste_opmaak -eq 'heel') 'en de opmaak die je goedkeurt telt ook mee'
$lt.Keuzes = @(1..3 | % { [pscustomobject]@{ Keuze = 'goed'; Duim = ''; Stijl = 'chaos'; Hooksoort = 'vraag' } })
$lg = Telefoon-Leer $tCfg $lt
Check (-not $lg.rustiger -and -not $lg.beste_stijl -and -not $lg.beste_hook) 'te weinig keuzes: nog niets geleerd'

"== Opmerking bij het keuren: begrijpen wat je typt (zonder Claude)"
$opZinnen = [ordered]@{
    'te lang'='lengte:-1';'mag korter'='lengte:-1';'veel te lang!'='lengte:-1';'niet zo lang'='lengte:-1';'langer'='lengte:1';'mag wel iets langer'='lengte:1';'te kort'='lengte:1';'niet langer'='';'clip duurt te lang'='lengte:-1'
    'ondertitels groter'='tekst:1';'ondertiteling is te klein'='tekst:1';'text kleiner'='tekst:-1';'tekst niet te lezen'='tekst:1';'ondertitels kloppen niet'='';'ondertitels vallen weg'='';'ondertitels langer in beeld'=''
    'minder zoom'='zoom:-1';'zoom te veel'='zoom:-1';'niet inzoomen'='zoom:-1';'meer inzoomen op webcam'='zoom:1';'geen zoom meer'='zoom:-1';'zoom is irritant'='zoom:-1';'zoom is niet slecht'='';'zoom was goed'='';'in het begin te veel zoom'='zoom:-1'
    'geluidseffecten zachter'='geluid:-1';'dreun te hard'='geluid:-1';'minder effecten'='effecten:-1';'te druk'='effecten:-1';'rustiger'='effecten:-1';'mag drukker'='effecten:1'
    'andere hook'='hookanders:1';'hook te groot'='hook:-1';'hook slaat nergens op'='hookanders:1';'hook is goed'='';'leuke hook'='';'titel te groot'='hook:-1';'titel klopt niet'=''
    'webcam groter'='webcam:1';'webcam te klein'='webcam:1';'webcam kleiner'='webcam:-1';'game groter'='webcam:-1';'hele beeld laten zien'='webcam:-1';'game geluid te hard'='';'verkeerde game'='';'webcam groter en game kleiner'='webcam:1'
    'begint te laat'='begin:1';'begin duurt te lang'='begin:-1';'sneller beginnen'='begin:-1';'begin is saai'='begin:-1';'stopt te vroeg'='einde:1';'einde afgekapt'='einde:1';'eind te lang'='einde:-1';'abrupt einde'='einde:1'
    'te lang, ondertitels groter en minder zoom'='lengte:-1 tekst:1 zoom:-1';'zoom en geluidseffecten minder'='geluid:-1 zoom:-1';'minder zoom en slow motion'='zoom:-1 slowmo:-1';'minder zoom, leuke hook'='zoom:-1';'geen slowmotion'='slowmo:-1'
    'slowmo weg'='slowmo:-1';'snellere start'='begin:-1';'eerste 5 seconden weg'='begin:-1';'eerste stuk mag eraf'='begin:-1';'laatste stuk mag weg'='einde:-1';'laatste seconden zijn saai'='einde:-1';'eerste seconden te veel zoom'='zoom:-1';'webcam is weg'='';'geluid valt weg'='';'het begin valt weg'=''
    'saai'='denkna:1';'top!'='';'muziek eronder'='';'laat Anne niet zien'='';''='';'Goed zo, maar iets korter graag'='lengte:-1';'niet te lang maken'='lengte:-1';'te lang. nee toch te kort'='lengte:1'
    'het duurt te lang voor er iets gebeurt'='begin:-1';'ze praat te zacht'='';'je hoort ons niet door het spel'='';'geluid te hard'='';'ondertitels en hook groter'='hook:1 tekst:1';'grotere ondertitels'='tekst:1';'kortere clip'='lengte:-1';'langere clips graag'='lengte:1';'de clip mag wat langer doorlopen op het einde'='einde:1'
}
$opFout = @(foreach ($z in $opZinnen.Keys) { $r = @(Lees-Opmerking $z) -join ' '; if ($r -ne $opZinnen[$z]) { "'$z' -> '$r' (verwacht '$($opZinnen[$z])')" } })
Check ($opFout.Count -eq 0) "$($opZinnen.Count) zinnen goed begrepen$(if ($opFout.Count) { ', behalve: ' + ($opFout -join '; ') })"
Check ((Opmerking-Uitleg 'te lang' @('lengte:-1') 'goed') -eq 'Begrepen: kortere clips. Kliplab let daarop bij nieuwe clips.' -and (Opmerking-Uitleg 'te lang' @('lengte:-1') 'opnieuw') -match 'nieuwe versie' -and (Opmerking-Uitleg 'top' @() 'goed') -match 'begreep Kliplab niet' -and (Opmerking-Uitleg '' @() 'goed') -eq '') 'uitleg: wat hij begreep, en eerlijk als hij er niets mee kan'
Check (-not @($WensNamen.Keys | ? { -not (Wens-Tekst @($_)) }).Count -and -not (@($OpmerkingVoorbeeld -split ', ' | ? { -not @(Lees-Opmerking $_).Count }).Count)) 'alle voorbeelden die Kliplab noemt werken ook echt'
# Hele zinnen, zoals je ze typt of inspreekt (tests/opmerkingen.txt), met typefouten en spraaktekst.
$opRegels = @([IO.File]::ReadAllLines((Join-Path $PSScriptRoot 'opmerkingen.txt')) | ? { $_ -and $_[0] -ne '#' })
$opFout = @(foreach ($z in $opRegels) { $d = $z -split '\|'; $r = @(@(Lees-Opmerking $d[0]) | Sort-Object) -join ' '; $v = @(($d[1] -split ' ') | ? { $_ } | Sort-Object) -join ' '; if ($r -ne $v) { "'$($d[0])' -> '$r' (verwacht '$v')" } })
Check ($opRegels.Count -gt 250 -and $opFout.Count -eq 0) "$($opRegels.Count) hele zinnen goed begrepen$(if ($opFout.Count) { ', behalve: ' + ($opFout -join '; ') })"
$opTijd = [ordered]@{
    'maak er 45 seconden van' = 'duur:45'; 'mag wel 45 sec zijn' = 'duur:45'; 'een minuut graag' = 'duur:60'; 'van 40 naar 25 seconden' = 'duur:25'; '20 seconden is genoeg' = 'duur:20,max:1'; 'max vijftien seconden' = 'duur:15,max:1'
    'nog 10 seconden langer' = 'erbij:10'; '5 seconden korter' = 'erbij:-5'; 'haal de eerste 4 seconden eraf' = 'voor:-4'; 'laatste 3 sec eraf' = 'na:-3'; 'begin 5 seconden eerder' = 'voor:5'; 'begin 3 seconden later' = 'voor:-3'; 'stop 3 seconden eerder' = 'na:-3'; 'laat hem 5 seconden later stoppen' = 'na:5'
    'niet langer dan 30 seconden' = 'duur:30,max:1'; 'het moment begint pas na 8 seconden' = 'voor:-8'; 'begin bij 12 seconden' = 'voor:-12'
    'stop bij 25 seconden' = 'stop:25'; 'stop bij 25' = 'stop:25'; 'knip hem af na 20 seconden' = 'stop:20'; 'alles na 25 seconden eraf' = 'stop:25'; 'begin bij 5 en stop bij 25 seconden' = 'voor:-5,stop:25'; 'begin bij 5 seconden tot 25 seconden' = 'voor:-5,stop:25'
    'van 5 tot 25 seconden' = 'voor:-5,stop:25'; 'van 5 tot 25' = 'voor:-5,stop:25'; 'van 0:05 tot 0:25' = 'voor:-5,stop:25'; 'van 5-25 sec' = 'voor:-5,stop:25'; 'gebruik het stuk van 12 tot 40 seconden' = 'voor:-12,stop:40'; 'van 0 tot 5 seconden is het saai' = 'voor:-5'
    'clip van 20 tot 30 seconden' = 'duur:30'; 'van 10 tot 15 seconden is het saai' = ''; 'van 5 tot 25 seconden te veel zoom' = ''; 'van 40 naar 25' = ''
    'vanaf 25 seconden is het saai' = 'stop:25'; 'na 25 seconden gebeurt er niks meer' = 'stop:25'; 'vanaf 25 seconden is het niet saai' = ''; 'tot 8 seconden gebeurt er niks' = 'voor:-8'; 'pas vanaf 8 seconden wordt het leuk' = 'voor:-8'; 'vanaf 8 seconden wordt het pas leuk' = 'voor:-8'
    'hij stopt al na 12 seconden' = ''; 'stop na 10 seconden met zoomen' = ''; 'de clip stopt na 20 seconden te vroeg' = ''; 'mag van 20 tot 30 seconden duren' = 'duur:30'; 'het begint na 10 seconden saai te worden' = ''; 'mooi begin na 3 seconden' = ''
    'dit filmpje is maar 30 seconden' = ''; 'hij duurt nu maar 12 sec' = ''; '30 seconden is te lang' = ''; 'eerste 5 seconden te veel zoom' = ''; 'top clip' = ''; '' = ''
}
$opFout = @(foreach ($z in $opTijd.Keys) { $r = Briefje-Tijden $z; if ($r -ne $opTijd[$z]) { "'$z' -> '$r'" } })
Check ($opFout.Count -eq 0) "tijden in een opmerking ($($opTijd.Count) zinnen)$(if ($opFout.Count) { ', behalve: ' + ($opFout -join '; ') })"
$opChat = @(Lees-Opmerking 'chatbericht weg')
Check ((Opmerking-Uitleg 'chatbericht weg' $opChat 'opnieuw') -match '^Begrepen: geen chatbericht in beeld.*alleen voor deze clip.*Clip-recept' -and (Opmerking-Uitleg 'chatbericht weg' $opChat 'goed') -match '^Kies Opnieuw maken') 'chatbericht weg: uitleg zegt dat het om deze clip gaat, en waar je het helemaal uitzet'
$opK = @([pscustomobject]@{ Naam = 'a'; Keuze = 'opnieuw'; Wensen = @('chat:-1', 'tekst:1'); Hook = 'Kim: hoi'; Duur = 20 })
Check (-not (Leer-Wensen $opK).Wensen.PSObject.Properties['chat'] -and -not @((Leer-Wensen $opK).MijdHooks).Count -and (Briefje-Wensen $opK 'a' @('lengte:-1')) -eq 'tekst:1,lengte:-2') 'chatbericht weg: telt niet mee voor andere clips'
Check ((Opmerking-Uitleg 'deze niet posten' @() 'opnieuw') -match 'kies dan Afkeuren' -and (Opmerking-Uitleg 'deze niet posten' @() 'afkeuren') -match '^Afgekeurd') 'niet posten: Kliplab wijst op Afkeuren'
Check ((Opmerking-Uitleg 'stop bij 25 seconden' @('einde:-1') 'opnieuw') -match '^Begrepen: stoppen bij 25 seconden\.' -and (Wens-Gedaan @('einde:-1') 30 25) -eq 'Gedaan: van 30 naar 25 seconden, eerder stoppen.' -and (Wens-Gedaan @('einde:-1', 'tekst:1') 20 20) -eq 'Gedaan: de clip is even lang gebleven (20 seconden), grotere ondertitels.') 'stop bij 25 seconden: uitleg klopt, ook als de clip al korter was'
Check ((Opmerking-Uitleg 'ondertitels hoger' @() 'opnieuw') -match '^Ondertitels verplaatsen kan' -and (Opmerking-Uitleg 'de webcam staat half in beeld' @() 'opnieuw') -match 'zoekt je webcam.*hele beeld laten zien' -and (@(Lees-Opmerking 'hele beeld laten zien') -join '') -eq 'webcam:-1') 'ondertitels hoger, webcam half in beeld: Kliplab zegt wat wel kan'
Check ((Opmerking-Uitleg 'van 10 tot 15 seconden is het saai' @(Lees-Opmerking 'van 10 tot 15 seconden is het saai') 'opnieuw') -match '^Een stuk uit het midden halen kan Kliplab nog niet' -and (Opmerking-Uitleg 'van 5 tot 25 seconden' @(Lees-Opmerking 'van 5 tot 25 seconden') 'opnieuw') -match '^Begrepen: 5 seconden van het begin eraf, stoppen bij 25 seconden\.') 'van 5 tot 25 seconden: dat stuk blijft over, en een stuk uit het midden kan niet'
$opT = @(foreach ($z in 'top', 'Top!', 'ziet er goed uit', 'haha geweldig', 'leuk filmpje', 'perfect zo') { if (-not (Opmerking-Tevreden $z)) { $z } }) + @(foreach ($z in '', 'top maar iets korter', 'ziet er niet goed uit', 'niet goed', 'goed, muziek eronder', 'leuke bijnaam', 'doe maar iets leuks', 'saai', 'kan beter', 'mooier') { if (Opmerking-Tevreden $z) { $z } })
Check (-not $opT.Count) "tevreden of niet$(if ($opT.Count) { ', behalve: ' + ($opT -join '; ') })"
$opEcht = 'ik zie dat dit filmpje maar 30 seconden maar dit moment duurde later'
Check ((Opmerking-Uitleg $opEcht @(Lees-Opmerking $opEcht) 'opnieuw') -match '^Begrepen: langere clips' -and (Opmerking-Uitleg 'maak er 45 seconden van' @('lengte:1') 'opnieuw') -match 'ongeveer 45 seconden lang') 'uitleg: wat hij begreep, met de tijd die je noemde'
Check ((Opmerking-Uitleg 'zet er muziek onder' @() 'opnieuw') -match '^Muziek' -and (Opmerking-Uitleg 'je hoort ons niet' @() 'goed') -match 'OBS' -and (Opmerking-Uitleg 'blabla' @() 'opnieuw') -match 'begreep Kliplab niet.*andere versie' -and (Opmerking-Uitleg 'blabla' @() 'goed') -notmatch 'andere versie') 'uitleg: wat hij niet kan, en wat hij niet begreep, zegt hij eerlijk'
Check ((Opmerking-Uitleg 'saai filmpje' @(Lees-Opmerking 'saai filmpje') 'opnieuw') -match 'denkt er zelf over na.*andere versie' -and (Opmerking-Uitleg 'saai filmpje' @('denkna:1') 'goed') -match 'kies dan Opnieuw maken') 'saai filmpje: Kliplab denkt er zelf over na'
Check ((Denk-Tekst @('begin:6', 'staart:4') 30 20) -eq 'Nagedacht: in de eerste 6 seconden gebeurde weinig, die zijn eraf; de laatste 4 seconden voegden weinig toe, die zijn eraf (van 30 naar 20 seconden). Ook een andere stijl en hooktekst.' -and (Denk-Tekst @() 30 30) -match 'een beter stuk zat er niet in') 'nagedacht: wat er veranderde, of eerlijk dat er niets beters in zat'
$dw = Leer-Wensen @([pscustomobject]@{ Naam = 'a'; Keuze = 'opnieuw'; Wensen = @('denkna:1'); Hook = ''; Duur = 30 })
Check (@($dw.Wensen.PSObject.Properties).Count -eq 0 -and (Briefje-Wensen @([pscustomobject]@{ Naam = 'a'; Keuze = 'opnieuw'; Wensen = @('denkna:1') }) 'a' @('zoom:-1')) -eq 'zoom:-2') 'zelf nadenken geldt voor een keer: niet geleerd en niet onthouden'
Check ((Wens-Gedaan @('lengte:1', 'tekst:1') 30.1 47.6) -eq 'Gedaan: van 30 naar 48 seconden, grotere ondertitels.' -and (Wens-Gedaan @('lengte:1') 30 30 'De opname is weg.') -eq 'Gedaan: de clip is even lang gebleven (30 seconden). De opname is weg.' -and (Wens-Gedaan @('zoom:-1') 30 29) -eq 'Gedaan: minder zoom.') 'na het opnieuw maken: wat er echt veranderde'
$opK = { param($naam, $keuze, $wensen, $hook = '', $duur = 40) [pscustomobject]@{ Naam = $naam; Keuze = $keuze; Wensen = @($wensen); Hook = $hook; Duur = $duur } }
$lw = Leer-Wensen @((& $opK 'a' 'goed' @('lengte:-1', 'tekst:1') '' 40), (& $opK 'b' 'afkeuren' @('lengte:-1', 'hookanders:1') 'Dit ging mis' 30), (& $opK 'b' 'afkeuren' @('lengte:-1') '' 30), (& $opK 'c' 'goed' @('zoom:-1')), (& $opK 'd' 'goed' @('zoom:1')))
Check ($lw.Wensen.lengte -eq -2 -and $lw.Wensen.tekst -eq 1 -and -not $lw.Wensen.PSObject.Properties['zoom'] -and $lw.KortVan -eq 35 -and @($lw.MijdHooks)[0] -eq 'Dit ging mis') 'leren: elke clip telt een keer per onderwerp, tegengestelde opmerkingen heffen elkaar op'
$lw = Leer-Wensen @(1..6 | % { & $opK ('n' + $_) 'goed' @('zoom:-1') })
Check ($lw.Wensen.zoom -eq -3) 'leren: nooit sterker dan 3'
$lw = Leer-Wensen @((& $opK 'a' 'goed' @('zoom:-1')), (& $opK 'a' 'terug' @()), (& $opK 'b' 'opnieuw' @('tekst:1')), (& $opK 'b' 'terug' @()))
Check (-not $lw.Wensen.PSObject.Properties['zoom'] -and $lw.Wensen.tekst -eq 1) 'toch weer keuren: die opmerking telt niet meer; wat al in een nieuwe versie zit wel'
Check (@((Leer-Wensen @([pscustomobject]@{ Keuze = 'goed'; Stijl = 'chaos' })).Wensen.PSObject.Properties).Count -eq 0) 'oude keuzes zonder opmerking: geen fout, niets geleerd'
Check ((Briefje-Wensen @((& $opK 'a' 'hook' @('tekst:1', 'zoom:-1')), (& $opK 'b' 'goed' @('geluid:-1'))) 'a' @('zoom:1', 'hookanders:1')) -eq 'tekst:1,zoom:2,hookanders:2') 'briefje: wat je nu typte telt zwaarder dan wat je eerder bij deze clip typte'
Check ((Wens-Regel ([pscustomobject]@{ wensen = [pscustomobject]@{ lengte = -2; tekst = 1 } })) -match 'kortere clips, grotere ondertitels' -and (Wens-Regel ([pscustomobject]@{ rustiger = $true })) -eq '' -and (Wens-Regel $null) -eq '') 'regel voor Viraal > Wat werkt'

"== Sync met de server: clips sturen, keuzes uitvoeren, gepost = weg"
$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
$nodeOk = $false
if ($nodeCmd) { $nv = (& node -v) -replace '^v', ''; $nodeOk = ([version]($nv -replace '-.*$', '')) -ge [version]'22.5' }
$ffT = $(if (Get-Command ffmpeg -ErrorAction SilentlyContinue) { (Get-Command ffmpeg).Source } else { '' })
if (-not $nodeOk -or -not $ffT) {
    if ($env:CI) { Check $false "node 22.5+ en ffmpeg nodig voor de telefoon-sync-test (node: $nodeOk, ffmpeg: $ffT)" }
    else { "  OVERGESLAGEN: node 22.5+ of ffmpeg ontbreekt" }
} else {
    $poortT = 18900 + (Get-Random -Maximum 90)
    $uitT = Join-Path $tRoot 'server-uit.txt'; $foutT = Join-Path $tRoot 'server-fout.txt'
    $nodeT = Start-Process $nodeCmd.Source -ArgumentList @((Join-Path (Join-Path (Join-Path $repo 'server') 'test') 'telefoon-testserver.mjs'), $poortT) -PassThru -NoNewWindow -RedirectStandardOutput $uitT -RedirectStandardError $foutT
    try {
        $sessieT = ''
        # (Windows houdt het uitvoerbestand open zolang node draait: daarom lezen met FileShare.ReadWrite.)
        for ($i = 0; $i -lt 160 -and -not $sessieT; $i++) {
            Start-Sleep -Milliseconds 250
            try {
                $fs = [IO.File]::Open($uitT, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
                try { $r = (New-Object IO.StreamReader($fs)).ReadToEnd() } finally { $fs.Dispose() }
                if ($r -match 'KLAAR \d+ (\S+)') { $sessieT = $Matches[1] }
            } catch { }
        }
        Check ([bool]$sessieT) 'lokale Kliplab-server gestart'
        if (-not $sessieT) { throw ('lokale server start niet: ' + $(try { [IO.File]::ReadAllText($foutT) } catch { '' })) }
        $srv = "http://127.0.0.1:$poortT"
        $env:KLIPLAB_TELEFOON_SESSIE = $sessieT
        $tc = Telefoon-Lees $tCfg; $tc.Aan = $true; $tc.VoorPosten = $true; $tc.Clips = [pscustomobject]@{}; $tc.Keuzes = @(); Telefoon-Bewaar $tCfg $tc
        # Drie clips in de clipsmap (zoals maak-staand ze maakt)
        $namenT = @('Kliplab 2026-12-19 20-00-00 moment 01', 'Kliplab 2026-12-19 20-00-00 moment 02', 'Kliplab 2026-12-19 20-00-00 moment 03')
        foreach ($n in $namenT) {
            $mp = Join-Path $tSoc ($n + ' - staand.mp4')
            $null = Invoke-Native $ffT @('-v', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc2=size=1080x1920:rate=30', '-f', 'lavfi', '-i', 'sine=frequency=440', '-t', '3', '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-shortest', $mp)
            (Get-Item -LiteralPath $mp).LastWriteTime = (Get-Date).AddMinutes(-5); (Get-Item -LiteralPath $mp).CreationTime = (Get-Date).AddMinutes(-5)
            [IO.File]::WriteAllText((Join-Path $tSoc ($n + ' - tekst.txt')), ("Dit ging NIET goed " + [char]::ConvertFromUtf32(0x1F3AE) + "`r`n`r`n#gaming #gta6`r`n"), (New-Object System.Text.UTF8Encoding($false)))
            [IO.File]::WriteAllText((Join-Path $tSoc ($n + ' - info.json')), '{"stijl":"chaos","hooksoort":"schok","hook":"Dit ging NIET volgens plan","score":71,"duur":3,"pro":false,"edits":["zoom"],"game":"GTA 6"}')
        }
        $melding = 0
        $s1 = Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT -Max 2 -Melding { param($n) $script:meldingT = $n }
        $lijst = (Invoke-RestMethod -Uri "$srv/telefoon/clips" -Headers @{ Authorization = "Bearer $sessieT" })
        Check (@($lijst.clips).Count -eq 2 -and $s1 -match 'naar de telefoon gestuurd' -and $script:meldingT -eq 2) "eerste beurt: 2 clips gestuurd (max per beurt), melding voor 2 nieuwe clips ($s1)"
        $c0 = @($lijst.clips)[0]
        Check ($c0.titel -match '^Dit ging NIET goed' -and $c0.info.stijl -eq 'chaos' -and $c0.info.score -eq 71 -and $c0.info.tekst -match '#gta6' -and $c0.status -eq 'keuren') 'titel (met emoji), tekst, stijl en score komen goed aan op de telefoon'
        $vid = Invoke-WebRequest -Uri $c0.video -UseBasicParsing
        $vb = $vid.RawContentStream.ToArray()
        Check ($vid.StatusCode -eq 200 -and $vb.Length -gt 1000 -and [Text.Encoding]::ASCII.GetString($vb, 4, 4) -eq 'ftyp') "voorvertoning is een afspeelbare mp4 ($($vb.Length) bytes)"
        $s2 = Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT -Max 2
        $lijst = (Invoke-RestMethod -Uri "$srv/telefoon/clips" -Headers @{ Authorization = "Bearer $sessieT" })
        Check (@($lijst.clips).Count -eq 3) 'tweede beurt: de derde clip ook; al gestuurde clips niet nog eens'
        $s3 = Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT
        Check ($s3 -eq '') 'niets nieuw: niets gestuurd, niets in het logboek'
        # Titel op de pc veranderd: alleen de tekst gaat naar de telefoon, geen nieuwe video en geen nieuwe keuring
        $txtT = Join-Path $tSoc ($namenT[0] + ' - tekst.txt')
        [IO.File]::WriteAllText($txtT, "Een veel betere titel`r`n`r`n#gaming`r`n", (New-Object System.Text.UTF8Encoding($false)))
        $sT = Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT
        $cT = @((Invoke-RestMethod -Uri "$srv/telefoon/clips" -Headers @{ Authorization = "Bearer $sessieT" }).clips | ? { $_.naam -eq $namenT[0] })[0]
        Check ($cT.titel -eq 'Een veel betere titel' -and $cT.versie -eq 1 -and $cT.status -eq 'keuren' -and $cT.info.stijl -eq 'chaos' -and @($cT.info.edits).Count -eq 1 -and $sT -match 'bijgewerkt op je telefoon: 1 clip' -and $sT -notmatch 'gestuurd') "titel op de pc veranderd: telefoon toont de nieuwe titel, video blijft ($sT)"
        Check ((Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT) -eq '') 'titel bijgewerkt: daarna rust'
        # Een server die dit nog niet kent (nog niet bijgewerkt): geen melding, en later alsnog
        [IO.File]::WriteAllText($txtT, "Titel nummer drie`r`n`r`n#gaming`r`n", (New-Object System.Text.UTF8Encoding($false)))
        $apiOud = ${function:Telefoon-Api}
        try {
            ${function:Telefoon-Api} = { param($server, $methode, $pad, $body, $sessie, $bestand, $kop) if ($pad -eq '/telefoon/info') { return @{ Ok = $false; Status = 404; Data = [pscustomobject]@{ error = 'not_found' } } }; return (& $apiOud $server $methode $pad $body $sessie $bestand $kop) }
            $sO = Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT
        } finally { ${function:Telefoon-Api} = $apiOud }
        Check ($sO -eq '' -and (Telefoon-Waarom $tCfg (Telefoon-Lees $tCfg) $true) -eq '') 'server nog niet bijgewerkt: geen foutmelding'
        [void](Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT)
        $cT = @((Invoke-RestMethod -Uri "$srv/telefoon/clips" -Headers @{ Authorization = "Bearer $sessieT" }).clips | ? { $_.naam -eq $namenT[0] })[0]
        Check ($cT.titel -eq 'Titel nummer drie') 'server daarna wel bijgewerkt: de titel komt alsnog aan'
        # De server is een clip kwijt terwijl de pc denkt dat hij er staat: bij een gewijzigde tekst komt hij terug
        [void](Telefoon-Api $srv 'POST' '/telefoon/weg' @{ namen = @($namenT[0]) } $sessieT)
        [IO.File]::WriteAllText($txtT, "Dit ging NIET goed, deel vier`r`n`r`n#gaming`r`n", (New-Object System.Text.UTF8Encoding($false)))
        $sW = Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT
        $lW = @((Invoke-RestMethod -Uri "$srv/telefoon/clips" -Headers @{ Authorization = "Bearer $sessieT" }).clips)
        Check ($lW.Count -eq 3 -and $lW.naam -contains $namenT[0] -and $sW -match 'gestuurd') 'server was de clip kwijt: hij staat weer op de telefoon'
        # Keuzes op de telefoon
        $kies = { param($naam, $keuze, $duim) $b = @{ naam = $naam; keuze = $keuze }; if ($duim) { $b.duim = $duim }; Invoke-RestMethod -Method Post -Uri "$srv/telefoon/keuze" -Headers @{ Authorization = "Bearer $sessieT" } -ContentType 'application/json' -Body ($b | ConvertTo-Json) | Out-Null }
        & $kies $namenT[0] 'goed' 'op'
        & $kies $namenT[1] 'hook' ''
        & $kies $namenT[2] 'afkeuren' 'neer'
        $s4 = Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT
        $tc = Telefoon-Lees $tCfg
        $brief = Join-Path (Join-Path $tHulp 'opnieuw') ($namenT[1] + '.txt')
        Check ([string]$tc.Clips.($namenT[0]).Status -eq 'goed' -and [string]$tc.Clips.($namenT[2]).Status -eq 'afgekeurd' -and [string]$tc.Clips.($namenT[1]).Status -eq 'bezig') "keuzes uitgevoerd: goed, afgekeurd, hook in de maak ($s4)"
        $bt = $(if (Test-Path -LiteralPath $brief) { [IO.File]::ReadAllText($brief) } else { '' })
        Check ($bt -match 'keuze=hook' -and $bt -match 'ronde=1') 'Hook wisselen: briefje voor maak-staand met keuze en ronde 1'
        $op = Invoke-RestMethod -Uri "$srv/telefoon/opdrachten" -Headers @{ Authorization = "Bearer $sessieT" }
        Check (@($op.opdrachten).Count -eq 0) 'alle opdrachten afgevinkt op de server'
        Check ((Telefoon-Reden $tc $tSoc $namenT[0]) -eq '' -and (Telefoon-Reden $tc $tSoc $namenT[2]) -match 'afgekeurd' -and (Telefoon-Reden $tc $tSoc $namenT[1]) -match 'opnieuw') 'Clip-poster: alleen de goedgekeurde clip mag gepost worden'
        Check (@($tc.Keuzes).Count -eq 3 -and @($tc.Keuzes)[0].Stijl -eq 'chaos' -and @($tc.Keuzes)[0].Duim -eq 'op') 'keuzes onthouden om van te leren (met stijl en duim)'
        # maak-staand maakt de nieuwe versie: andere bytes, briefje weg
        $mp1 = Join-Path $tSoc ($namenT[1] + ' - staand.mp4')
        $null = Invoke-Native $ffT @('-v', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc=size=1080x1920:rate=30', '-f', 'lavfi', '-i', 'sine=frequency=660', '-t', '4', '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-shortest', $mp1)
        (Get-Item -LiteralPath $mp1).LastWriteTime = (Get-Date).AddMinutes(-10)
        Remove-Item -LiteralPath $brief
        $s5 = Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT
        $lijst = (Invoke-RestMethod -Uri "$srv/telefoon/clips" -Headers @{ Authorization = "Bearer $sessieT" })
        $c1 = @($lijst.clips | ? { $_.naam -eq $namenT[1] })[0]
        Check ($c1.versie -eq 2 -and $c1.status -eq 'keuren' -and $c1.info.ronde -eq 1) "nieuwe versie staat weer bij Keuren op de telefoon (versie $($c1.versie))"
        # Opnieuw maken lukt niet (origineel weg): briefje verdwijnt, clip blijft gelijk -> weer te keuren
        & $kies $namenT[1] 'opnieuw' ''
        [void](Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT)
        Check ((Test-Path -LiteralPath $brief) -and [IO.File]::ReadAllText($brief) -match 'ronde=2') 'Opnieuw maken: ronde 2 (elke keer een andere versie)'
        Remove-Item -LiteralPath $brief
        OpnieuwFout-Zet $tHulp $namenT[1] 'het origineel van deze clip staat niet meer op je pc'
        $s6 = Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT
        $lijst = (Invoke-RestMethod -Uri "$srv/telefoon/clips" -Headers @{ Authorization = "Bearer $sessieT" })
        Check (@($lijst.clips | ? { $_.naam -eq $namenT[1] })[0].status -eq 'keuren' -and $s6 -match 'kon niet opnieuw gemaakt') 'opnieuw maken mislukt (origineel weg): clip staat weer bij Keuren, niet eeuwig in de maak'
        Check (@($lijst.clips | ? { $_.naam -eq $namenT[1] })[0].uitleg -match 'lukte niet: het origineel.*vorige versie') 'en op je telefoon staat waarom'
        # Geen internet op dat moment: de volgende ronde hoort de telefoon het alsnog.
        & $kies $namenT[1] 'opnieuw' ''; [void](Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT); Remove-Item -LiteralPath $brief
        $apiOud = ${function:Telefoon-Api}
        try {
            ${function:Telefoon-Api} = { param($server, $methode, $pad, $body, $sessie, $bestand, $kop) if ($pad -eq '/telefoon/klaar') { return @{ Ok = $false; Status = 0; Data = $null } }; return (& $apiOud $server $methode $pad $body $sessie $bestand $kop) }
            [void](Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT)
        } finally { ${function:Telefoon-Api} = $apiOud }
        [void](Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT)
        Check (@((Invoke-RestMethod -Uri "$srv/telefoon/clips" -Headers @{ Authorization = "Bearer $sessieT" }).clips | ? { $_.naam -eq $namenT[1] })[0].status -eq 'keuren') 'telefoon even niet bereikbaar: de clip blijft daar niet in de maak staan'
        # Keuren op de pc (Posten > Keuren): zelfde keuzes, de telefoon ziet ze bij de volgende beurt
        $kz = @(Telefoon-Lees $tCfg).Keuzes.Count
        $pk1 = Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[1] 'goed'
        $pk2 = Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[2] 'rustig'
        $tc = Telefoon-Lees $tCfg
        $brief2 = Join-Path (Join-Path $tHulp 'opnieuw') ($namenT[2] + '.txt')
        $bt2 = $(if (Test-Path -LiteralPath $brief2) { [IO.File]::ReadAllText($brief2) } else { '' })
        Check ($pk1 -eq 'goed' -and $pk2 -eq 'bezig' -and (Telefoon-IsGoed $tc $namenT[1]) -and (Telefoon-Reden $tc $tSoc $namenT[1]) -eq '' -and $bt2 -match 'keuze=rustig' -and $bt2 -match 'ronde=1') 'pc: Goedkeuren mag meteen gepost worden, Effecten minder wordt een briefje voor maak-staand'
        Check (@($tc.Keuzes).Count -eq ($kz + 2) -and [string]$tc.Clips.($namenT[1]).Doorgeven -eq 'goed') 'pc: keuzes tellen mee voor het leren en wachten om naar de telefoon te gaan'
        Check ((Telefoon-StandTekst $tc $namenT[1]) -match 'goedgekeurd' -and (Telefoon-StandTekst $tc $namenT[2]) -match 'wordt gemaakt' -and (Telefoon-StandTekst $tc 'Kliplab onbekend') -match 'wacht op je keuze') 'pc: de keurstand bij de gekozen clip'
        $thrown = $false; try { [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[1] 'iets') } catch { $thrown = $true }
        Check $thrown 'pc: een onbekende keuze wordt geweigerd'
        [void](Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT)
        $lijst = (Invoke-RestMethod -Uri "$srv/telefoon/clips" -Headers @{ Authorization = "Bearer $sessieT" })
        $tc = Telefoon-Lees $tCfg
        Check (@($lijst.clips | ? { $_.naam -eq $namenT[1] })[0].status -eq 'goed' -and @($lijst.clips | ? { $_.naam -eq $namenT[2] })[0].status -eq 'bezig' -and -not [string]$tc.Clips.($namenT[1]).Doorgeven) 'pc-keuzes staan daarna ook op de telefoon (goed, in de maak)'
        # Telefoon nieuwer dan de pc: de keuze op de telefoon wint
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[1] 'afkeuren')
        & $kies $namenT[1] 'goed' ''
        [void](Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT)
        $lijst = (Invoke-RestMethod -Uri "$srv/telefoon/clips" -Headers @{ Authorization = "Bearer $sessieT" })
        Check ((Telefoon-IsGoed (Telefoon-Lees $tCfg) $namenT[1]) -and @($lijst.clips | ? { $_.naam -eq $namenT[1] })[0].status -eq 'goed') 'pc en telefoon tegelijk: de laatste keuze (op de telefoon) wint op allebei'
        Remove-Item -LiteralPath $brief2 -ErrorAction SilentlyContinue
        # Een opmerking op de telefoon: de pc begrijpt hem, en de telefoon laat zien wat hij ervan maakte
        $kiesO = { param($naam, $keuze, $opm) Invoke-RestMethod -Method Post -Uri "$srv/telefoon/keuze" -Headers @{ Authorization = "Bearer $sessieT" } -ContentType 'application/json' -Body (@{ naam = $naam; keuze = $keuze; opmerking = $opm } | ConvertTo-Json) | Out-Null }
        $doeO = { [void](Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT); $script:tcO = Telefoon-Lees $tCfg; $script:clO = @((Invoke-RestMethod -Uri "$srv/telefoon/clips" -Headers @{ Authorization = "Bearer $sessieT" }).clips) }
        & $kiesO $namenT[0] 'goed' 'Te lang en ondertitels groter'
        & $doeO
        $o1 = @($clO | ? { $_.naam -eq $namenT[0] })[0]
        $lgO = Get-Content -LiteralPath (Join-Path $tCfg 'telefoon-geleerd.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        Check ($o1.status -eq 'goed' -and $o1.opmerking -eq 'Te lang en ondertitels groter' -and $o1.uitleg -eq 'Begrepen: kortere clips, grotere ondertitels. Kliplab let daarop bij nieuwe clips.') "opmerking op de telefoon: de telefoon ziet wat Kliplab begreep ($($o1.uitleg))"
        Check ($lgO.wensen.lengte -eq -1 -and $lgO.wensen.tekst -eq 1 -and @($tcO.Keuzes)[-1].Opmerking -eq 'Te lang en ondertitels groter') 'en Kliplab heeft ervan geleerd'
        Check ((Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[2] 'afkeuren' 'saai filmpje') -eq 'afgekeurd') 'opmerking op de pc: de keuze werkt gewoon'
        & $doeO
        $o2 = @($clO | ? { $_.naam -eq $namenT[2] })[0]
        Check ($o2.opmerking -eq 'saai filmpje' -and $o2.uitleg -match 'kies dan Opnieuw maken' -and [string]$tcO.Clips.($namenT[2]).Uitleg -eq $o2.uitleg) 'saai filmpje bij afkeuren: de tekst blijft bewaard, met wat je kunt doen, ook op de telefoon'
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[2] 'afkeuren' 'blauwe banaan')
        Check ([string](Telefoon-Lees $tCfg).Clips.($namenT[2]).Uitleg -match 'begreep Kliplab niet') 'niet begrepen: dat zegt hij eerlijk'
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[0] 'terug')
        & $doeO
        $lgO = Get-Content -LiteralPath (Join-Path $tCfg 'telefoon-geleerd.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        Check (-not @($clO | ? { $_.naam -eq $namenT[0] })[0].opmerking -and -not $lgO.wensen.PSObject.Properties['lengte']) 'toch weer keuren: de opmerking is weg en telt niet meer'
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[0] 'opnieuw' 'minder zoom')
        $bO = Join-Path (Join-Path $tHulp 'opnieuw') ($namenT[0] + '.txt')
        Check ([IO.File]::ReadAllText($bO) -match 'keuze=wens' -and [IO.File]::ReadAllText($bO) -match 'wens=[a-z0-9:,-]*zoom:-2') 'opnieuw maken met een opmerking: het briefje vraagt alleen die verandering'
        # Een woord verbeteren: alleen als het echt in de clip zit. Namen voor altijd, gewone woorden alleen voor deze clip.
        $wvP = Prive-GesprokenPad $tCfg (Join-Path $tSoc ($namenT[0] + ' - staand.mp4'))
        New-Item -ItemType Directory -Force (Split-Path $wvP) | Out-Null
        [IO.File]::WriteAllText($wvP, 'Wat denk je dat die denkt, Tarek? We gaan naar thuis. Leuk hoor.')
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[0] 'opnieuw' 'het is tadek niet tarek, minder zoom')
        $wvU = [string](Telefoon-Lees $tCfg).Clips.($namenT[0]).Uitleg
        Check ((Woorden-Lijst $tCfg '') -ceq 'tarek = Tadek' -and $wvU -match 'minder zoom') "woord en wens samen ($wvU)"
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[0] 'opnieuw' 'Het is Tadek, niet Tarek')
        $wvU = [string](Telefoon-Lees $tCfg).Clips.($namenT[0]).Uitleg
        Check ((Woorden-Lijst $tCfg '') -ceq 'Tarek = Tadek' -and $wvU -match 'voortaan in alle clips') "naam verbeterd: voor alle clips ($wvU)"
        Check ([IO.File]::ReadAllText($bO) -match 'keuze=wens' -and [IO.File]::ReadAllText($bO) -notmatch 'denkna') 'alleen een woord verbeterd: stijl en hook blijven'
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[0] 'opnieuw' 'we gaan moet zijn wij gaan. huis niet thuis')
        Check ((Woorden-Lijst $tCfg $namenT[0]) -match 'thuis = huis' -and (Woorden-Lijst $tCfg '') -notmatch 'huis') 'gewoon woord verbeterd: alleen in deze clip'
        foreach ($wvN in 'grappig, niet leuk', 'het is te lang niet leuk', 'korter, niet langer', 'het is Bram, niet Bran', 'dit is niet leuk', 'niet zo hard', 'het moet korter niet langer') {
            $wvR = Woorden-Leer $tCfg $namenT[0] ([IO.File]::ReadAllText($wvP)) $wvN
            Check (-not $wvR.Tekst -and $wvR.Rest -ceq $wvN) "geen woordverbetering: '$wvN'"
        }
        Check ((Woorden-InTekst 'Kijk TAREK, wat doet Tarek?' @('Tarek=Tadek')) -ceq 'Kijk TADEK, wat doet Tadek?') 'de hooktekst die blijft staan krijgt ook de goede naam'
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[0] 'opnieuw' 'het is Tarek, niet Tadek')
        Check (-not (Woorden-Lijst $tCfg '')) 'vergist: andersom typen en hij vergeet het weer'
        # Opnieuw maken met alleen "top": niets maken, de clip blijft te keuren, op de telefoon en op de pc.
        $bT = Join-Path (Join-Path $tHulp 'opnieuw') ($namenT[2] + '.txt'); Remove-Item -LiteralPath $bT -ErrorAction SilentlyContinue
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[2] 'terug'); & $doeO
        & $kiesO $namenT[2] 'opnieuw' 'Ziet er goed uit'; & $doeO
        $oT = @($clO | ? { $_.naam -eq $namenT[2] })[0]
        Check ($oT.status -eq 'keuren' -and $oT.opmerking -eq 'Ziet er goed uit' -and $oT.uitleg -match '^Je lijkt tevreden' -and -not (Test-Path -LiteralPath $bT)) "opnieuw maken met 'ziet er goed uit' op de telefoon: geen nieuwe versie, wel uitleg ($($oT.status): $($oT.uitleg))"
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[2] 'goed')
        Check ((Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[2] 'opnieuw' 'top') -eq 'goed' -and -not (Test-Path -LiteralPath $bT)) 'en op de pc: een goedgekeurde clip blijft goedgekeurd'
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[2] 'afkeuren'); & $doeO
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[0] 'opnieuw' 'doe maar iets leuks')
        Check ([IO.File]::ReadAllText($bO) -match 'keuze=opnieuw' -and [IO.File]::ReadAllText($bO) -match 'wens=[a-z0-9:,-]*denkna:2') 'opnieuw maken met iets wat hij niet begrijpt: hij denkt zelf na over een andere versie'
        # De nieuwe versie is klaar: op de telefoon en de pc staat wat je vroeg en wat er veranderde.
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[0] 'opnieuw' $opEcht)
        Check ([IO.File]::ReadAllText($bO) -match 'keuze=wens' -and [IO.File]::ReadAllText($bO) -match 'wens=[a-z0-9:,-]*lengte:2') 'zijn echte zin: het briefje vraagt om een langere clip'
        & $doeO
        $o3 = @($clO | ? { $_.naam -eq $namenT[0] })[0]
        Check ($o3.status -eq 'bezig' -and $o3.uitleg -match '^Begrepen: langere') "terwijl de pc bezig is staat er wat hij begreep ($($o3.uitleg))"
        Remove-Item -LiteralPath $bO -Force
        $mp0 = Join-Path $tSoc ($namenT[0] + ' - staand.mp4'); $in0 = Join-Path $tSoc ($namenT[0] + ' - info.json')
        $null = Invoke-Native $ffT @('-v', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc=size=1080x1920:rate=30', '-f', 'lavfi', '-i', 'sine=frequency=550', '-t', '5', '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-shortest', $mp0)
        (Get-Item -LiteralPath $mp0).LastWriteTime = (Get-Date).AddMinutes(-10)
        [IO.File]::WriteAllText($in0, '{"stijl":"chaos","duur":48,"gedaan":"Gedaan: van 30 naar 48 seconden."}')
        & $doeO
        $o3 = @($clO | ? { $_.naam -eq $namenT[0] })[0]
        Check ($o3.status -eq 'keuren' -and $o3.opmerking -eq $opEcht -and $o3.uitleg -eq 'Gedaan: van 30 naar 48 seconden.') "nieuwe versie op de telefoon: met je opmerking en wat er veranderde ($($o3.uitleg))"
        Check ((Telefoon-StandTekst $tcO $namenT[0]) -match 'Je vroeg: .*30 seconden.*Gedaan: van 30 naar 48') 'en op de pc ook'
        & $kies $namenT[0] 'terug' 'op'
        & $doeO
        Check (@($clO | ? { $_.naam -eq $namenT[0] })[0].uitleg -match '^Gedaan' -and [string]$tcO.Clips.($namenT[0]).Uitleg -match '^Gedaan') 'alleen een duim erbij: het blijft staan'
        & $doeO
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[0] 'goed'); [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $namenT[2] 'afkeuren')
        & $doeO
        Check (-not @($clO | ? { $_.naam -eq $namenT[0] })[0].opmerking) 'een nieuwe keuze zonder opmerking: de oude staat er niet meer bij'
        # Gepost: clip verdwijnt uit de clipsmap -> van de server
        foreach ($x in ' - staand.mp4', ' - tekst.txt', ' - info.json') { Remove-Item -LiteralPath (Join-Path $tSoc ($namenT[0] + $x)) }
        [void](Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT)
        $lijst = (Invoke-RestMethod -Uri "$srv/telefoon/clips" -Headers @{ Authorization = "Bearer $sessieT" })
        $r2 = Invoke-RestMethod -Uri "$srv/test/r2"
        $tc = Telefoon-Lees $tCfg
        Check (@($lijst.clips).Count -eq 2 -and $r2.aantal -eq 2 -and -not ($tc.Clips.PSObject.Properties.Name -contains $namenT[0])) 'geposte clip is van de server en uit de opslag gehaald'
        # Op de pc gekeurd voordat de clip op de telefoon stond: die keuze blijft, geen melding "nieuwe clip"
        $n4 = 'Kliplab 2026-12-19 20-00-00 moment 04'
        $mp4 = Join-Path $tSoc ($n4 + ' - staand.mp4')
        $null = Invoke-Native $ffT @('-v', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc2=size=1080x1920:rate=30', '-f', 'lavfi', '-i', 'sine=frequency=440', '-t', '3', '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-shortest', $mp4)
        (Get-Item -LiteralPath $mp4).LastWriteTime = (Get-Date).AddMinutes(-5); (Get-Item -LiteralPath $mp4).CreationTime = (Get-Date).AddMinutes(-5)
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $n4 'afkeuren')
        $script:meldingT = 0
        [void](Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT -Melding { param($n) $script:meldingT = $n })
        $lijst = (Invoke-RestMethod -Uri "$srv/telefoon/clips" -Headers @{ Authorization = "Bearer $sessieT" })
        $tc = Telefoon-Lees $tCfg
        Check (@($lijst.clips | ? { $_.naam -eq $n4 })[0].status -eq 'afgekeurd' -and [string]$tc.Clips.$n4.Status -eq 'afgekeurd' -and $script:meldingT -eq 0) 'op de pc afgekeurd voor hij op de telefoon stond: blijft afgekeurd, ook op de telefoon'
        # Telefoon vol: nieuwe clips gaan voor, gekeurde clips maken plaats en houden hun keuze op de pc
        $haal = { @((Invoke-RestMethod -Uri "$srv/telefoon/clips" -Headers @{ Authorization = "Bearer $sessieT" }).clips) }
        $extra = { param([string]$nr, [int]$min)
            $en = 'Kliplab 2026-12-19 20-00-00 moment ' + $nr; $ep = Join-Path $tSoc ($en + ' - staand.mp4')
            Copy-Item -LiteralPath $mp4 -Destination $ep
            (Get-Item -LiteralPath $ep).LastWriteTime = (Get-Date).AddMinutes(-$min); (Get-Item -LiteralPath $ep).CreationTime = (Get-Date).AddMinutes(-$min)
            return $en }
        $sync = { param($gepost = @{}) Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT -Gepost $gepost }
        # Plaats maken: net gekeurde clips blijven op de telefoon (bij Goed/Afgekeurd), eerst gaat wat langer dan een dag
        # gekeurd is, dan de oudste die nog wacht, pas daarna toch een gekeurde clip.
        $pc = { param($st, $dag) $o = [pscustomobject]@{ Versie = '1'; Status = $st; Nr = 0; Ronde = 0; Sinds = '' }; if ($null -ne $dag) { $o | Add-Member -NotePropertyName Gekeurd -NotePropertyValue (Get-Date).AddDays($dag).ToString('o') }; $o }
        $mp = { param($clips) $tt = [pscustomobject]@{ Clips = [pscustomobject]$clips }; [void](Telefoon-MaakPlaats $tt @('N', 'A', 'B', 'C') 'N' $srv $sessieT); @($tt.Clips.PSObject.Properties | ? { $_.Value.PSObject.Properties.Name -contains 'VanTelefoon' } | % { $_.Name }) -join ',' }
        Check ((& $mp ([ordered]@{ A = (& $pc 'goed' 0); B = (& $pc 'keuren' $null); C = (& $pc 'afgekeurd' -2) })) -eq 'C') 'vol: eerst een clip die al langer dan een dag gekeurd is'
        Check ((& $mp ([ordered]@{ A = (& $pc 'goed' 0); B = (& $pc 'keuren' $null); C = (& $pc 'afgekeurd' 0) })) -eq 'B') 'vol: net goedgekeurd blijft op de telefoon, een oudere wachtende clip maakt plaats'
        Check ((& $mp ([ordered]@{ A = (& $pc 'goed' 0); C = (& $pc 'afgekeurd' 0) })) -eq 'C') 'vol en niets anders: toch de oudste gekeurde clip'
        Check ((& $mp ([ordered]@{ A = (& $pc 'goed' $null) })) -eq 'A') 'gekeurd zonder tijd (oudere versie van Kliplab): telt als lang geleden'
        $tc = Telefoon-Lees $tCfg
        Check ([string]$tc.Clips.$n4.Gekeurd -ne '') 'keuren bewaart wanneer je keurde'
        # Voor de tests hieronder: alles wat al gekeurd is, is lang geleden gekeurd.
        foreach ($pr in @($tc.Clips.PSObject.Properties)) { if ($pr.Value.PSObject.Properties.Name -contains 'Gekeurd') { $pr.Value.Gekeurd = (Get-Date).AddDays(-2).ToString('o') } }
        [void](Telefoon-Bewaar $tCfg $tc)
        $script:TelefoonMaxOpServer = 3
        $n5 = & $extra '05' 4
        [void](& $sync)
        $l = & $haal; $tc = Telefoon-Lees $tCfg
        $af = @($tc.Clips.PSObject.Properties | ? { $_.Value.PSObject.Properties.Name -contains 'VanTelefoon' })
        Check ($l.Count -eq 3 -and $l.naam -contains $n5 -and $af.Count -eq 1 -and $af[0].Value.Status -match '^(goed|afgekeurd)$') "vol: nieuwe clip komt erop, een gekeurde clip eraf ($($l.naam -join ', '))"
        Check ((& $sync) -eq '' -and (& $haal).Count -eq 3) 'vol: daarna rust, geen heen en weer sturen'
        $n6 = & $extra '06' 3; $n7 = & $extra '07' 2
        [void](& $sync)
        $l = & $haal; $tc = Telefoon-Lees $tCfg
        Check ($l.Count -eq 3 -and $l.naam -contains $n5 -and $l.naam -contains $n6 -and $l.naam -contains $n7) "vol: de nieuwste drie staan op de telefoon ($($l.naam -join ', '))"
        Check ((Telefoon-Reden $tc $tSoc $n4) -match 'afgekeurd') 'van de telefoon gehaald: afgekeurd blijft afgekeurd'
        $n9 = & $extra '09' 600
        Check ((& $sync) -eq '' -and -not ((& $haal).naam -contains $n9)) 'vol met nieuwere clips: een oudere clip verdringt niets'
        [void](& $sync @{ '2026-12-19 20-00-00 m07' = $true })
        $l = & $haal
        Check (-not ($l.naam -contains $n7) -and $l.naam -contains $n9) 'gepost (nog in de clipsmap): van de telefoon, en de volgende clip krijgt de plek'
        Remove-Item -LiteralPath (Join-Path $tSoc ($n7 + ' - staand.mp4'))
        # De server is voller dan de pc weet (409): plaats maken en nog een keer
        $script:TelefoonMaxOpServer = 80
        $vulPad = Join-Path $tRoot 'vul.mp4'; [IO.File]::WriteAllBytes($vulPad, $vb)
        for ($i = (& $haal).Count; $i -lt 80; $i++) { [void](Telefoon-Api $srv 'PUT' ('/telefoon/clip?naam=' + [Uri]::EscapeDataString('Kliplab vul ' + $i)) $null $sessieT $vulPad) }
        $n8 = & $extra '08' 1
        [void](& $sync)
        $l = & $haal
        Check ($l.Count -eq 80 -and $l.naam -contains $n8) "server zit op 80 clips: de nieuwe clip komt er toch op ($($l.Count))"
        Check ((Telefoon-Waarom $tCfg (Telefoon-Lees $tCfg) $true) -eq '') 'venster: geen melding als alles loopt'
        # Heel lange tekst: past niet in de kopregel van het verzoek (server weigert dan). De telefoon krijgt een ingekorte
        # versie; het tekstbestand op de pc blijft heel.
        $n10 = & $extra '10' 1
        $langPad = Join-Path $tSoc ($n10 + ' - tekst.txt')
        $lang = 'Lange tekst' + "`r`n" + ([char]::ConvertFromUtf32(0x1F3AE) * 10000)
        [IO.File]::WriteAllText($langPad, $lang, (New-Object System.Text.UTF8Encoding($false)))
        [void](& $sync)
        $lc = @(& $haal | ? { $_.naam -eq $n10 })
        Check ($lc.Count -eq 1 -and $lc[0].titel -eq 'Lange tekst' -and $lc[0].info.tekst.Length -ge 2100 -and $lc[0].info.tekst.Length -le 2200 -and -not $lc[0].info.tekst.Contains([string][char]0xFFFD)) 'heel lange tekst: de clip komt gewoon op de telefoon, met ingekorte tekst zonder kapotte emoji'
        Check ([IO.File]::ReadAllText($langPad, [Text.Encoding]::UTF8) -eq $lang) 'heel lange tekst: het tekstbestand op de pc blijft heel'
        # Server valt weg tijdens het sturen: stoppen, niet voor elke andere clip ook nog een voorvertoning maken
        $n11 = & $extra '11' 1; $n12 = & $extra '12' 1
        $echteApi = ${function:Telefoon-Api}; $echteVv = ${function:Telefoon-Voorvertoning}
        $script:vvT = 0
        try {
            ${function:Telefoon-Voorvertoning} = { param($a, $b, $c) $script:vvT++; [IO.File]::WriteAllBytes($c, $vb); return $true }
            foreach ($codeT in 0, 401, 500) {
                $script:vvT = 0; $script:codeT = $codeT
                ${function:Telefoon-Api} = { param($server, $methode, $pad, $body, $sessie, $bestand, $kop) if ($methode -eq 'PUT') { return @{ Ok = $false; Status = $script:codeT; Data = $null; Fout = 'test' } }; return (& $echteApi $server $methode $pad $body $sessie $bestand $kop) }
                $sv = & $sync
                Check ($script:vvT -eq 1 -and $sv -match 'naar de telefoon sturen') "server valt weg tijdens het sturen (code $codeT): stopt na een clip en meldt het ($($script:vvT))"
            }
        } finally { ${function:Telefoon-Api} = $echteApi; ${function:Telefoon-Voorvertoning} = $echteVv }
        [void](& $sync)
        $l = & $haal
        Check ($l.naam -contains $n11 -and $l.naam -contains $n12) 'server weer terug: de clips komen er alsnog op'
        # Clipsmap weg: melden, en geen keuringen kwijtraken
        $voor = @((Telefoon-Lees $tCfg).Clips.PSObject.Properties).Count
        $sw = Telefoon-Sync -CfgMap $tCfg -SocialsMap (Join-Path $tRoot 'weg') -HulpMap $tHulp -Server $srv -Ffmpeg $ffT
        Check ($sw -match 'bestaat niet' -and $voor -gt 0 -and @((Telefoon-Lees $tCfg).Clips.PSObject.Properties).Count -eq $voor -and (& $haal).Count -eq 80) 'clipsmap onbereikbaar: melding, keuringen en telefoon blijven zoals ze waren'
        Check ((Telefoon-Waarom $tCfg (Telefoon-Lees $tCfg) $true) -match 'bestaat niet') 'venster: zegt dat de clipsmap niet bestaat'
        # Op de pc keuren terwijl de clip-hulp een ronde draait (voorvertoning maken duurt lang): niets kwijtraken
        [void](Telefoon-Api $srv 'POST' '/telefoon/weg' @{ namen = @((& $haal).naam | ? { $_ -like 'Kliplab vul *' }) } $sessieT)
        $nR = 'Kliplab 2026-12-20 23-00-00 moment 01'
        Copy-Item -LiteralPath (Join-Path $tSoc ($namenT[1] + ' - staand.mp4')) -Destination (Join-Path $tSoc ($nR + ' - staand.mp4'))
        (Get-Item -LiteralPath (Join-Path $tSoc ($nR + ' - staand.mp4'))).LastWriteTime = (Get-Date).AddMinutes(-3); (Get-Item -LiteralPath (Join-Path $tSoc ($nR + ' - staand.mp4'))).CreationTime = (Get-Date).AddMinutes(-3)
        $kzR = @((Telefoon-Lees $tCfg).Keuzes).Count
        $script:pcTijdens = $true
        try {
            ${function:Telefoon-Voorvertoning} = { param($a, $b, $c)
                if ($script:pcTijdens) {
                    $script:pcTijdens = $false
                    [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $n12 'afkeuren'); [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $nR 'afkeuren')
                    $tv = Telefoon-Lees $tCfg; $tv.VoorPosten = -not $tv.VoorPosten; $script:voorT = $tv.VoorPosten; Telefoon-Bewaar $tCfg $tv
                }
                [IO.File]::WriteAllBytes($c, $vb); return $true }
            [void](& $sync)
        } finally { ${function:Telefoon-Voorvertoning} = $echteVv }
        $tc = Telefoon-Lees $tCfg
        Check (-not $script:pcTijdens -and [string]$tc.Clips.$n12.Status -eq 'afgekeurd' -and [string]$tc.Clips.$nR.Status -eq 'afgekeurd' -and (Telefoon-Reden $tc $tSoc $nR) -match 'afgekeurd') 'op de pc afgekeurd tijdens een ronde: blijft afgekeurd, ook de clip die net verstuurd werd'
        Check (@($tc.Keuzes).Count -eq ($kzR + 2) -and [bool]$tc.VoorPosten -eq $script:voorT -and [string]$tc.Clips.$nR.Versie) 'tijdens een ronde: keuzes tellen mee, het vinkje blijft zoals je het zette, en de clip geldt als verstuurd'
        [void](& $sync)
        $l = & $haal
        Check (@($l | ? naam -eq $n12)[0].status -eq 'afgekeurd' -and @($l | ? naam -eq $nR)[0].status -eq 'afgekeurd' -and -not [string](Telefoon-Lees $tCfg).Clips.$nR.Doorgeven) 'de ronde erna: ook op de telefoon afgekeurd'
        Check ((Telefoon-NetGekeurd (Telefoon-Lees $tCfg).Clips.$nR) -and (Telefoon-NetGekeurd (Telefoon-Lees $tCfg).Clips.$n12)) 'op de pc gekeurd tijdens een ronde: Kliplab weet dat het net was, dus de clip blijft op de telefoon staan'
        # Een uitspraak die je eerst zelf moet horen (info.json), zonder privélijst: de telefoon waarschuwt, zonder te zeggen wat.
        $nU = & $extra '21' 1
        $uPad = Join-Path $tSoc ($nU + ' - info.json')
        [IO.File]::WriteAllText($uPad, '{"score":90,"label":"Top","nakijken":["bedreiging"]}')
        [void](& $sync)
        $lu = @(& $haal | ? { $_.naam -eq $nU })
        Check ($lu.Count -eq 1 -and $lu[0].info.nakijken -match '^Eerst goed luisteren' -and $lu[0].info.nakijken -notmatch 'bedreiging' -and $lu[0].status -eq 'keuren') 'uitspraak die je eerst zelf moet horen: de telefoon waarschuwt, zonder de soort'
        Check (-not [string]@(& $haal | ? { $_.naam -eq $nR })[0].info.nakijken) 'gewone clip: geen waarschuwing op de telefoon'
        Check ((& $sync) -eq '') 'uitspraak: de clip wordt niet elke minuut opnieuw gestuurd'
        # Titel veranderd: de waarschuwing blijft staan.
        [IO.File]::WriteAllText((Join-Path $tSoc ($nU + ' - tekst.txt')), 'Andere titel')
        [void](& $sync)
        $lu = @(& $haal | ? { $_.naam -eq $nU })
        Check ($lu[0].titel -eq 'Andere titel' -and $lu[0].info.nakijken -match '^Eerst goed luisteren') 'uitspraak: andere titel, de waarschuwing blijft'
        # Geluisterd en goedgekeurd: dat blijft zo, ook na de volgende rondes.
        [void](Telefoon-PcKeuze $tCfg $tSoc $tHulp $nU 'goed')
        [void](& $sync); $su = & $sync
        Check ($su -eq '' -and [string](Telefoon-Lees $tCfg).Clips.$nU.Status -eq 'goed' -and @(& $haal | ? { $_.naam -eq $nU })[0].status -eq 'goed') 'uitspraak: na goedkeuren vraagt Kliplab het niet nog een keer'
        Remove-Item -LiteralPath $uPad, (Join-Path $tSoc ($nU + ' - tekst.txt')), (Join-Path $tSoc ($nU + ' - staand.mp4')) -Force
        [void](& $sync)
        # De pc valt uit vlak na een keuze op de telefoon: de keuze staat al op de pc voordat de server hem vergeet
        $null = & $kies $n11 'afkeuren'
        try {
            ${function:Telefoon-Api} = { param($server, $methode, $pad, $body, $sessie, $bestand, $kop) if ($pad -eq '/telefoon/klaar') { $script:bijAfmelden = [string](Telefoon-Lees $tCfg).Clips.$n11.Status; throw 'pc valt uit' }; return (& $echteApi $server $methode $pad $body $sessie $bestand $kop) }
            try { [void](& $sync) } catch { }
        } finally { ${function:Telefoon-Api} = $echteApi }
        Check ($script:bijAfmelden -eq 'afgekeurd' -and (Telefoon-Reden (Telefoon-Lees $tCfg) $tSoc $n11) -match 'afgekeurd') 'pc valt uit na een afkeuring op de telefoon: de clip blijft afgekeurd'
        [void](& $sync)
        $tc = Telefoon-Lees $tCfg
        # Uit: een keer de clips van de telefoon halen (eerst de laatste keuzes ophalen), daarna niets meer
        $voorUit = (& $haal).Count
        $null = & $kies $n12 'goed'
        $tc.Aan = $false; Telefoon-Bewaar $tCfg $tc
        $su = Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT
        $tc = Telefoon-Lees $tCfg
        Check ($voorUit -gt 0 -and (& $haal).Count -eq 0 -and $su -match 'staat uit' -and $su -match 'van je telefoon gehaald') "uitgezet: de clips gaan van de telefoon ($voorUit, $su)"
        Check ([string]$tc.Clips.$n12.Status -eq 'goed' -and [string]$tc.Clips.$n11.Status -eq 'afgekeurd' -and -not [string]$tc.Clips.$n12.Versie) 'uitgezet: een keuze van vlak ervoor is uitgevoerd, keuringen blijven op de pc'
        $script:apiT = 0
        try {
            ${function:Telefoon-Api} = { param($server, $methode, $pad, $body, $sessie, $bestand, $kop) $script:apiT++; return (& $echteApi $server $methode $pad $body $sessie $bestand $kop) }
            $su2 = Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT
        } finally { ${function:Telefoon-Api} = $echteApi }
        Check ($su2 -eq '' -and $script:apiT -eq 0) 'uitgezet en opgeruimd: de sync doet niets meer'
        # Weer aan: de clips komen terug, met hun keuze
        $tc.Aan = $true; Telefoon-Bewaar $tCfg $tc
        [void](& $sync)
        $l = & $haal
        Check ($l.Count -gt 0 -and @($l | ? { $_.status -eq 'keuren' -or $_.status -eq 'goed' -or $_.status -eq 'afgekeurd' }).Count -eq $l.Count) "weer aangezet: de clips gaan weer naar de telefoon ($($l.Count))"
        for ($i = 0; $i -lt 8 -and (& $sync); $i++) { }   # tot alles gestuurd is
        $l = & $haal; $tc = Telefoon-Lees $tCfg
        Check (@($l | ? naam -eq $n12)[0].status -eq 'goed' -and @($l | ? naam -eq $n11)[0].status -eq 'afgekeurd' -and @($l | ? { $_.status -ne [string]$tc.Clips.($_.naam).Status }).Count -eq 0) "weer aangezet: goedgekeurd en afgekeurd staan ook op de telefoon zo ($(@($l | % { $_.naam.Substring($_.naam.Length - 2) + '=' + $_.status }) -join ', '))"
        $tc.Aan = $false; Telefoon-Bewaar $tCfg $tc
        [void](Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT)
        $tc = Telefoon-Lees $tCfg
        # Verlopen login
        $tc.Aan = $true; Telefoon-Bewaar $tCfg $tc; $env:KLIPLAB_TELEFOON_SESSIE = 'verlopen-sessie'
        Check ((Telefoon-Sync -CfgMap $tCfg -SocialsMap $tSoc -HulpMap $tHulp -Server $srv -Ffmpeg $ffT) -match 'opnieuw in') 'verlopen Kliplab-login: duidelijke melding'
        Check ((Telefoon-Waarom $tCfg (Telefoon-Lees $tCfg) $true) -match 'opnieuw in' -and (Telefoon-Waarom $tCfg (Telefoon-Lees $tCfg) $false) -match 'niet ingelogd') 'venster: zegt waarom er niets op de telefoon komt'
    } catch { Check $false ('telefoon-sync-test: ' + $_.Exception.Message + ' (regel ' + $_.InvocationInfo.ScriptLineNumber + ')') }
    finally {
        Remove-Item Env:KLIPLAB_TELEFOON_SESSIE -ErrorAction SilentlyContinue
        try { $nodeT.Kill() } catch { }
    }
}
"== Clip-poster en venster"
$cpBron = Get-Content -Raw -LiteralPath $src
Check ($cpBron -match "telefoon\.ps1" -and $cpBron -match 'Telefoon-Reden \$tel \$SocialsDir' -and $cpBron -match 'Telefoon-IsGoed \$tel') 'Clip-poster gebruikt de keuring bij de wachtrij'
Check ($bron -match "'Clips keuren op je telefoon' \{ Poster-Doe \{ Show-TelefoonKeuren \}") 'Instellingen > Koppelingen heeft "Clips keuren op je telefoon"'
Check ($bron -match "Knop 'Goedkeuren' 'hoofd' \{ Poster-Doe \{ Invoke-Keuren 'goed' \}" -and $bron -match "Knop 'Afkeuren' 'gewoon' \{ Poster-Doe \{ Invoke-Keuren 'afkeuren' \}" -and $bron -match ("Menu-Knop 'Aanpassen' " + '\$menuAanpassen') -and $bron -match 'Telefoon-PcKeuze \$script:TelefoonMap \$SocialsDir \$hulp') 'Posten: Goedkeuren, Afkeuren en Aanpassen bij de gekozen clip'
Check ($bron -match "'Alles', 'Te keuren'\)" -and $bron -match '4 \{ \$script:Shown = @\(\$script:All \| Where-Object \{ Is-TeKeuren') 'Posten: lijst "Te keuren"'
$chBron = Get-Content -Raw -LiteralPath (Join-Path $repo 'Kliplab/app/clip-hulp.ps1')
Check ($chBron -match "telefoon\.ps1" -and $chBron -match 'try \{ Volg-Telefoon \}') 'de clip-hulp houdt de telefoon elke minuut bij'

"=================== De hele route: van nieuwe clip tot gepost, en melden als het stilstaat ==================="
# Op 21 tot en met 24 december 2026 ging er bij de gebruiker niets online. Elke losse knop werkte en alle tests waren groen,
# maar niemand keek of er aan het eind van de rit iets gepost werd. Deze test loopt de route af, met een telefoon.json van
# een oudere versie (1.21 tot 1.23.1): daarin stond "Pas posten nadat ik een clip heb goedgekeurd" standaard aan.
$env:CLIPPOSTER_TESTROOT = New-TestRoot 'clipposter-test-route'
. $src -GeenVenster
function Get-AutoTask { if ($script:rtTaak) { return 'taak' } else { return $null } }     # geen echte Windows-taak nodig
$script:rtTaak = $true
$script:Cfg.NtfyTopic = 'test'; $script:Cfg.Tijden = @('12:07', '16:04', '19:06', '21:03'); $script:Cfg.MinScore = 0; Save-Cfg
New-Item -ItemType Directory -Force $script:TelefoonMap | Out-Null
([ordered]@{ Aan = $true; VoorPosten = $true; Map = $SocialsDir; Clips = @{}; Keuzes = @() } | ConvertTo-Json -Depth 5) | Set-Content -LiteralPath (Telefoon-Pad $script:TelefoonMap) -Encoding UTF8
$rtHulp = Join-Path $env:CLIPPOSTER_TESTROOT 'Hulp'
$rtNu = Get-Date
function Zet-RouteClip([string]$naam, [double]$urenOud) {
    $m = Join-Path $SocialsDir ($naam + ' - staand.mp4')
    [IO.File]::WriteAllBytes($m, [byte[]](1..200)); [IO.File]::WriteAllText((Join-Path $SocialsDir ($naam + ' - tekst.txt')), ("Papa pakt de basis in zijn eentje`n`n#armareforger #playingparentsnl"))
    [IO.File]::WriteAllText((Join-Path $SocialsDir ($naam + ' - info.json')), '{"score":80,"label":"Goed"}')
    (Get-Item -LiteralPath $m).LastWriteTime = $rtNu.AddHours(-$urenOud)
}
$rtA = 'Kliplab 2026-12-24 20-00-00 moment 01'; $rtB = 'Kliplab 2026-12-24 20-00-00 moment 02'; $rtC = 'Kliplab 2026-12-24 20-00-00 moment 03'
$rtKA = '2026-12-24 20-00-00 m01'; $rtKB = '2026-12-24 20-00-00 m02'; $rtKC = '2026-12-24 20-00-00 m03'
Zet-RouteClip $rtA 30; Zet-RouteClip $rtB 30; Zet-RouteClip $rtC 30
# Laatste post: 72 uur geleden
Reload-State; $rtS = Get-State '2026-11-08 20-14-16'; $rtS.datum = $rtNu.AddHours(-72).ToString('yyyy-MM-dd HH:mm'); Save-Status

"== Alles wacht op keuring"
$rtAll = @(Get-AllClips); $rtQ = @(Get-Queue $rtAll)
Check (@($rtQ | ? Bron -eq 'Socials').Count -eq 0 -and @($rtAll | ? { $_.Key -in $rtKA, $rtKB, $rtKC -and $_.Probleem -eq 'wacht op je goedkeuring' }).Count -eq 3) 'oude instelling: nieuwe clips wachten op keuring en staan niet in de wachtrij'
$rtKeur = @($rtAll | ? { -not $_.Gepost -and $_.Probleem -eq 'wacht op je goedkeuring' })
$rtSt = Get-Stilstand $rtKeur @() $rtNu
Check ($rtSt -and $rtSt.Soort -eq 'keuren' -and $rtSt.Uren -eq 72 -and $rtSt.Tekst -match '^Er is sinds .+ niets gepost\. \d+ clip\(s\) wachten op je goedkeuring') "stilstand met reden: $($rtSt.Tekst)"

"== Keuren op de pc en op de telefoon, dan posten"
[void](Telefoon-PcKeuze $script:TelefoonMap $SocialsDir $rtHulp $rtA 'goed')
# De telefoon: dezelfde verwerking als bij een keuze die van de server komt (de server zelf is hierboven getest).
$rtT = Telefoon-Lees $script:TelefoonMap; [void](Telefoon-VoerUit $rtT $rtB 'goed' 'op' $SocialsDir $rtHulp); [void](Telefoon-VoerUit $rtT $rtC 'afkeuren' '' $SocialsDir $rtHulp); Telefoon-Bewaar $script:TelefoonMap $rtT
$rtQ = @((Get-Queue (Get-AllClips)).Key)
Check ($rtQ -contains $rtKA) 'op de pc goedgekeurd: in de wachtrij'
Check ($rtQ -contains $rtKB) 'op de telefoon goedgekeurd: in de wachtrij'
Check ($rtQ -notcontains $rtKC) 'afgekeurd: niet in de wachtrij'
$null = Complete-Upload $rtKA 'Arma Reforger' 'OK|route1|public|UC0EU7Am-oiUnpg_yv9FHJkQ|playingparentsnl'     # nep-upload
$rtAll = @(Get-AllClips); $rtQ = @(Get-Queue $rtAll)
Check (@($rtAll | ? Key -eq $rtKA)[0].Gepost -and $rtQ.Key -notcontains $rtKA -and $rtQ.Key -contains $rtKB) 'na de (nep-)upload: gepost, uit de wachtrij, de volgende blijft staan'
Check ($null -eq (Get-Stilstand $rtAll $rtQ (Get-Date))) 'net gepost: geen stilstand'

"== Stilstand: wanneer wel en niet"
Reload-State; (Get-State $rtKA).datum = $rtNu.AddHours(-23).ToString('yyyy-MM-dd HH:mm'); Save-Status
Check ($null -eq (Get-Stilstand $rtAll $rtQ $rtNu)) '23 uur geleden gepost: nog geen melding'
(Get-State $rtKA).datum = $rtNu.AddHours(-25).ToString('yyyy-MM-dd HH:mm'); Save-Status
$rtSt = Get-Stilstand $rtAll $rtQ $rtNu
Check ($rtSt -and $rtSt.Soort -eq 'taak') "25 uur, clips in de wachtrij: $($rtSt.Tekst)"
$rtVers = @([pscustomobject]@{ Gepost = $false; Probleem = ''; Toegevoegd = $rtNu.AddHours(-2) })
Check ($null -eq (Get-Stilstand $rtVers $rtVers $rtNu)) 'de enige clip is 2 uur oud: geen vals alarm na een rustige week'
$rtGame = @([pscustomobject]@{ Gepost = $false; Probleem = 'game onbekend (geen #gta6 in de tekst)'; Toegevoegd = $rtNu.AddHours(-60) })
$rtFout = @([pscustomobject]@{ Gepost = $false; Probleem = 'upload 3 keer mislukt'; Toegevoegd = $rtNu.AddHours(-60) })
$rtAf = @([pscustomobject]@{ Gepost = $false; Probleem = 'afgekeurd bij het keuren'; Toegevoegd = $rtNu.AddHours(-60) })
Check ((Get-Stilstand $rtGame @() $rtNu).Soort -eq 'game' -and (Get-Stilstand $rtFout @() $rtNu).Soort -eq 'mislukt') 'ook bij een onbekende game en bij mislukte uploads'
Check ($null -eq (Get-Stilstand $rtAf @() $rtNu)) 'alleen afgekeurde clips: geen melding, dat is met opzet'
# Je privélijst of een uitspraak houdt alles tegen: ook dan een melding, zonder het woord zelf. Wat je al afkeurde telt niet mee.
$rtNk = @([pscustomobject]@{ Gepost = $false; Probleem = 'eerst zelf nakijken, iets van je privélijst: in de titel (Vakantie)'; Nakijken = 'eerst zelf nakijken, iets van je privélijst: in de titel (Vakantie)'; Prive = 'gevonden'; Afgekeurd = $false; Toegevoegd = $rtNu.AddHours(-60) })
$rtLu = @([pscustomobject]@{ Gepost = $false; Probleem = 'wordt nog beluisterd voor je privélijst'; Nakijken = ''; Prive = 'onbekend'; Afgekeurd = $false; Toegevoegd = $rtNu.AddHours(-60) })
$rtS1 = Get-Stilstand $rtNk @() $rtNu; $rtS2 = Get-Stilstand $rtLu @() $rtNu
Check ($rtS1.Soort -eq 'nakijken' -and $rtS1.Tekst -match '1 clip\(s\) moet je eerst zelf nakijken' -and $rtS1.Tekst -notmatch 'Vakantie') "alles wacht op nakijken: $($rtS1.Tekst)"
Check ($rtS2.Soort -eq 'nakijken' -and $rtS2.Tekst -match '1 clip\(s\) worden nog beluisterd') "alles wordt nog beluisterd: $($rtS2.Tekst)"
$rtNk[0].Afgekeurd = $true
Check ($null -eq (Get-Stilstand $rtNk @() $rtNu) -and (Get-NakijkTekst $rtNk) -eq '') 'nakijken en al afgekeurd: telt niet meer mee'
$script:Cfg.Tijden = @('19:06')
Check ($null -eq (Get-Stilstand $rtAll $rtQ $rtNu)) 'een posttijd per dag: 25 uur is nog geen stilstand'
$script:Cfg.Tijden = @('12:07', '16:04', '19:06', '21:03'); $script:rtTaak = $false
Check ($null -eq (Get-Stilstand $rtAll $rtQ $rtNu)) 'automatisch posten staat uit: geen melding'
$script:rtTaak = $true; $script:Cfg.AutoGepauzeerd = $true; $script:Cfg.AutoReden = 'verkeerd kanaal'
$rtSt = Get-Stilstand $rtAll $rtQ $rtNu
Check ($rtSt.Soort -eq 'pauze' -and $rtSt.Tekst -match 'op pauze: verkeerd kanaal') 'posten op pauze: de reden staat erbij'
# Een pauze staat meteen bij Controle van de wachtrij, niet pas na een dag zonder post. En Verder posten heft hem op.
Save-Cfg; $script:Cfg.AutoGepauzeerd = $false                       # de Windows-taak schrijft de pauze, het venster weet het nog niet
Check ((Get-PauzeTekst) -eq 'Posten staat op pauze: verkeerd kanaal') 'pauze uit het bestand gelezen, ook als het venster hem nog niet kent'
$rtVol = (Get-State $rtKA).datum; (Get-State $rtKA).datum = (Get-Date).AddHours(-1).ToString('yyyy-MM-dd HH:mm'); Save-Status
Check ($null -eq (Get-Stilstand $rtAll $rtQ) -and @(@(Get-Checks $rtAll) -match '^Posten staat op pauze').Count -eq 1) 'een uur na de laatste post: Controle van de wachtrij noemt de pauze al'
(Get-State $rtKA).datum = $rtVol; Save-Status
$rtTok = Test-Path -LiteralPath $TokenFile
if ($rtTok) { Move-Item -LiteralPath $TokenFile ($TokenFile + '.weg') -Force }
Check ((Resume-AutoPost) -match 'koppel eerst YouTube' -and (Get-PauzeTekst)) 'Verder posten zonder inlog: eerst koppelen, pauze blijft'
if ($rtTok) { Move-Item -LiteralPath ($TokenFile + '.weg') $TokenFile -Force } else { [IO.File]::WriteAllText($TokenFile, 'nep') }
Check ((Resume-AutoPost) -match 'gaat weer verder' -and -not (Get-PauzeTekst) -and -not (Load-Json $ConfigFile $null).AutoGepauzeerd) 'Verder posten: de pauze is weg, ook in het bestand'
if (-not $rtTok) { Remove-Item -LiteralPath $TokenFile -Force }
$script:rtTaak = $false; $script:Cfg.AutoGepauzeerd = $true; Save-Cfg
Check ((Get-PauzeTekst) -eq '') 'automatisch posten uit: geen melding over een pauze'
$script:rtTaak = $true
$script:Cfg.AutoGepauzeerd = $false; $script:Cfg.AutoReden = ''; Set-Prop $script:Cfg 'LeegGemeld' ''; Save-Cfg
Check (@((Get-Checks $rtAll) -match '^Er is sinds .+ niets gepost').Count -eq 1) 'Controle van de wachtrij zegt het ook'

"== De wachtrij is leeg door je privélijst: de taak zegt dat, en niet dat je nieuwe clips moet klaarzetten"
[void](Prive-Bewaar $script:TelefoonMap 'Vakantie: camping')
$rtT = Telefoon-Lees $script:TelefoonMap; $rtT.VoorPosten = $false; Telefoon-Bewaar $script:TelefoonMap $rtT
$script:PhoneLog = @(); $rtLogVoor = (Get-Content -LiteralPath $LogFile -Encoding UTF8 -ErrorAction SilentlyContinue).Count
Invoke-AutoPost
$rtLeeg = @(Get-Content -LiteralPath $LogFile -Encoding UTF8 | Select-Object -Skip $rtLogVoor) -match 'niets gepost|klaar om te posten'
Check (@($rtLeeg).Count -eq 1 -and @($rtLeeg)[0] -match 'Er wordt niets gepost\..*nog beluisterd' -and @($rtLeeg)[0] -notmatch 'Zet nieuwe clips klaar' -and @($script:PhoneLog)[0] -match 'er wordt niets gepost') "lege wachtrij door de privélijst: $(@($rtLeeg)[0])"
[void](Prive-Bewaar $script:TelefoonMap ''); Set-Prop $script:Cfg 'LeegGemeld' ''; Save-Cfg
$rtT = Telefoon-Lees $script:TelefoonMap; $rtT.VoorPosten = $true; Telefoon-Bewaar $script:TelefoonMap $rtT

"== Keuren uitzetten: wat je afkeurde blijft weg"
$rtT = Telefoon-Lees $script:TelefoonMap; $rtT.Aan = $false; Telefoon-Bewaar $script:TelefoonMap $rtT
$rtU = @(Get-AllClips); $rtUC = @($rtU | ? Key -eq $rtKC)[0]
Check (@(Get-Queue $rtU).Key -notcontains $rtKC -and $rtUC.Afgekeurd -and $rtUC.Probleem -match '^afgekeurd') 'keuren uit: een afgekeurde clip gaat niet alsnog online'
Check (@(Get-Queue $rtU).Key -contains $rtKB) 'keuren uit: de andere clips gaan gewoon door'
Check ((Telefoon-StandTekst $rtT $rtC) -match 'afgekeurd' -and (Telefoon-StandTekst $rtT $rtB) -eq '') 'keuren uit: bij de afgekeurde clip staat waarom'
[void](Telefoon-PcKeuze $script:TelefoonMap $SocialsDir $rtHulp $rtC 'terug')
Check (@(Get-Queue @(Get-AllClips)).Key -contains $rtKC) 'keuren uit: Toch weer keuren zet hem terug in de wachtrij'
[void](Telefoon-PcKeuze $script:TelefoonMap $SocialsDir $rtHulp $rtC 'afkeuren')
$rtT = Telefoon-Lees $script:TelefoonMap; $rtT.Aan = $true; Telefoon-Bewaar $script:TelefoonMap $rtT

"== Een melding per dag"
$script:PhoneLog = @()
# 5 minuten verschil, maar wel op dezelfde dag: vlak voor middernacht is 5 minuten later al de volgende dag.
$rtZelfde = $(if ($rtNu.AddMinutes(5).Date -eq $rtNu.Date) { $rtNu.AddMinutes(5) } else { $rtNu.AddMinutes(-5) })
[void](Invoke-Stilstand $rtNu); [void](Invoke-Stilstand $rtZelfde)
Check (@($script:PhoneLog).Count -eq 1 -and @($script:PhoneLog)[0] -match 'er wordt niets gepost: Er is sinds') "een melding op de telefoon: $(@($script:PhoneLog)[0])"
[void](Invoke-Stilstand $rtNu.AddDays(1))
Check (@($script:PhoneLog).Count -eq 2) 'de volgende dag weer een'
Set-Prop $script:Cfg 'LeegGemeld' $rtNu.AddDays(2).ToString('yyyy-MM-dd'); Save-Cfg
[void](Invoke-Stilstand $rtNu.AddDays(2))
Check (@($script:PhoneLog).Count -eq 2) 'al gemeld bij een lege wachtrij: niet dubbel'
# De clip-hulp start de controle als los proces met -Bewaak: dat moet zonder venster en zonder fout aflopen.
$rtPs = (Get-Process -Id $PID).Path
Remove-Item -LiteralPath (Join-Path $AppDir 'stilstand-gemeld.txt') -Force -ErrorAction SilentlyContinue
$rtUit = & $rtPs -NoProfile -ExecutionPolicy Bypass -File $src -Bewaak 2>&1 | Out-String
Check ($LASTEXITCODE -eq 0 -and $rtUit -notmatch 'ging iets mis') "ClipPoster.ps1 -Bewaak loopt zonder fout af $rtUit"
# Het venster haalt de weergaven op met -Cijfers: ook zonder venster en zonder fout.
$rtUit = & $rtPs -NoProfile -ExecutionPolicy Bypass -File $src -Cijfers 2>&1 | Out-String
Check ($LASTEXITCODE -eq 0 -and $rtUit -notmatch 'ging iets mis') "ClipPoster.ps1 -Cijfers loopt zonder fout af $rtUit"
$rtUit = & $rtPs -NoProfile -ExecutionPolicy Bypass -File $src -TikTokTelefoon 2>&1 | Out-String
Check ($LASTEXITCODE -eq 0 -and $rtUit -notmatch 'ging iets mis') "ClipPoster.ps1 -TikTokTelefoon loopt zonder fout af $rtUit"
Check ($chBron -match 'try \{ Volg-TikTok \}' -and $chBron -match '-File "\{0\}" -TikTokTelefoon') 'de clip-hulp voert je TikTok-keuzes van de telefoon uit'
$chBron = Get-Content -Raw -LiteralPath (Join-Path $repo 'Kliplab/app/clip-hulp.ps1')
Check ($chBron -match 'try \{ Volg-Stilstand \}' -and $chBron -match '-File "\{0\}" -Bewaak') 'de clip-hulp kijkt elk uur of het posten stilstaat'

"=================== Eerst testen op Instagram ==================="
$env:CLIPPOSTER_TESTROOT = New-TestRoot 'clipposter-test-proef'
. $src -GeenVenster
$script:prInsta = @(); $script:prYt = @(); $script:prViews = @{}; $script:prVolgers = 14; $script:prPhone = @(); $script:prProef = @(); $script:prToken = 'nep'
function Send-Phone([string]$t, [string]$m, [string]$p = 'default') { $script:prPhone += ($t + ': ' + $m) }
function Test-InstaGekoppeld { $true }
function Get-InstaToken { $script:prToken }
function Get-AccessToken { 'nep' }
function Test-FileReady([string]$p) { $true }
function Find-Ffmpeg { $null }
function Update-CijfersWekelijks { }
$script:prProfiel = @(); $script:prLeeg = @(); $prEchtCijfers = ${function:Get-InstaReelCijfers}
function Get-InstaReelCijfers([string]$t, [string]$b, [string]$id) {
    if ($script:prLeeg -contains $id) { return @{ Views = 0; KijkSec = 0.0; Delen = 0; Leeg = $true } }
    if (-not $script:prViews.ContainsKey($id)) { throw 'Unsupported get request. Object does not exist' }
    if ($script:prViews[$id] -lt 0) { throw 'time-out' }
    return @{ Views = $script:prViews[$id]; KijkSec = 5.0; Delen = 0 }
}
function Invoke-RestMethod { param($Uri, $Body, $TimeoutSec, $Method, $Headers, $ContentType)
    if ([string]$Uri -match '/insights$') { return [pscustomobject]@{ data = $script:prInzicht } }
    if ([string]$Uri -match '/media$') { return [pscustomobject]@{ data = @($script:prProfiel | ForEach-Object { [pscustomobject]@{ id = $_ } }) } }
    return [pscustomobject]@{ followers_count = $script:prVolgers }
}
$script:prInzicht = @(); Check ((& $prEchtCijfers 'nep' 'https://x' '1').Leeg) 'lege lijst van Instagram is geen 0 weergaven'
$script:prInzicht = @([pscustomobject]@{ name = 'views'; values = @([pscustomobject]@{ value = 0 }) }); Check (-not (& $prEchtCijfers 'nep' 'https://x' '1').Leeg) 'echt 0 weergaven telt wel als cijfer'
$prIgJob = $InstaJob; $prYtJob = $UploadJob; $script:prIgFout = $false
$InstaJob = { param($token, $igId, $path, $caption, $feed, $versie, $basis, $tel, $bezig, $proef) if ($script:prIgFout) { return 'FOUT|time-out' }; $script:prInsta += $path; $script:prProef += [bool]$proef; 'OK|{0}|https://x/{1}' -f (5000 + $script:prInsta.Count), $(if ($proef) { '|proef' } else { '' }) }
$UploadJob = { param($token, $path) $script:prYt += $path; 'OK|yt{0}|public|UC0EU7Am-oiUnpg_yv9FHJkQ|Kanaal' -f $script:prYt.Count }
function Oud([int]$uren) { return (Get-Date).AddHours(-$uren).ToString('yyyy-MM-dd HH:mm') }
Save-Json $InstaFile ([pscustomobject]@{ IgId = '1'; IgNaam = 'test'; Auto = $true })
Check (Test-EerstTesten) 'staat aan als automatisch posten ook naar Instagram gaat'
Check ((Get-TestGrens @(80, 231, 140, 169, 246, 333, 161, 150, 160, 209, 142, 178)) -eq 209 -and (Get-TestGrens @(1, 2, 3, 4)) -eq 0 -and (Get-TestGrens @(0, 0, 0, 0, 0)) -eq 1) 'beste derde deel van je eigen Reels; te weinig gemeten: geen grens; 0 weergaven is nooit geslaagd'
# Nog geen Reels gemeten: posten zoals altijd.
Invoke-AutoPost
Check ($script:prYt.Count -eq 1 -and $script:prInsta.Count -eq 1 -and $script:prYt[0] -eq $script:prInsta[0]) 'nog te weinig gemeten: YouTube en Instagram tegelijk'
# Zes oudere Reels: die worden gemeten, daarna begint het testen.
Reload-State; foreach ($i in 1..6) { $s = Get-State "oud$i"; $s.youtube = "o$i"; $s.instagram = "90$i"; $s.datum = Oud (100 + $i); Set-Prop $s 'instaDatum' (Oud (100 + $i)); $script:prViews["90$i"] = 100 * $i }; Save-Status
$prVoor = [int]$script:Cfg.SindsExtra; $prQ = @(Get-Queue @(Get-AllClips)); $prA = $prQ[0]
Invoke-AutoPost; Reload-State
Check ($script:prInsta.Count -eq 2 -and $script:prYt.Count -eq 1 -and -not $script:prProef[-1]) 'testen: nieuwe clip alleen naar Instagram, niet naar YouTube; met 14 volgers een gewone Reel'
$prK1 = @($script:Done.Keys | Where-Object { [string]$script:Done[$_].instagram -eq '5002' })[0]
$prAll = @(Get-AllClips); $prC = @($prAll | Where-Object Key -eq $prK1)[0]
Check ($prC.Test -eq 'loopt' -and @(Get-Queue $prAll).Key -notcontains $prK1 -and (Get-TestTekst $prC) -match 'test loopt') 'test loopt: wacht, en komt niet nog een keer aan de beurt'
Check ([int](Get-State $prK1).testNodig -eq 0 -and (Get-Content -Raw -LiteralPath $LogFile) -match 'Dit is een test') 'melding zegt dat het een test is'
Check ((Get-AutoPlatforms) -match 'eerst testen') 'knop zegt dat er eerst getest wordt'
Check (@(Get-Queue @(Get-AllClips))[0].Game -ne $prC.Game) 'games blijven om en om, ook als alleen Instagram aan de beurt was'
# Vanaf 200 volgers als proefreel.
$script:prVolgers = 200; Invoke-AutoPost; Reload-State
$prK2 = @($script:Done.Keys | Where-Object { [string]$script:Done[$_].instagram -eq '5003' })[0]
Check ($script:prProef[-1] -and (Get-State $prK2).proef -eq $true) 'vanaf 200 volgers: als proefreel'
# Na 3 dagen: de een doet het goed, de ander niet.
(Get-State $prK1).instaDatum = Oud 73; (Get-State $prK2).instaDatum = Oud 73; Save-Status
$script:prViews['5002'] = 120; $script:prViews['5003'] = 900; $script:prPhone = @()
Invoke-AutoPost; Reload-State
Check ((Get-State $prK2).test -eq 'goed' -and [string](Get-State $prK2).youtube -eq 'yt2' -and $script:prYt.Count -eq 2) 'goede test: gaat naar YouTube'
Check ($script:prInsta.Count -eq 4) 'dezelfde beurt gaat ook de volgende test naar Instagram, en de geteste clip niet nog een keer'
Check (@($script:prPhone -match 'test geslaagd.*900 weergaven.*Delen met iedereen').Count -eq 1) 'melding op de telefoon, met uitleg bij een proefreel'
$prAll = @(Get-AllClips); $prC = @($prAll | Where-Object Key -eq $prK1)[0]
Check ($prC.Test -eq 'af' -and $prC.Zwak -and $prC.ZwakReden -match '120 weergaven, nodig waren er 500' -and @(Get-Queue $prAll).Key -notcontains $prK1) "zwakke test: gaat niet vanzelf verder ($($prC.ZwakReden))"
Check (@((Get-Checks $prAll) -match 'zwakke clips').Count -eq 0) 'telt niet als clip met een lage viraal-score'
# Twee clips van hetzelfde moment, waarvan er een al op Instagram staat: de andere gaat niet ook nog online.
$prPaar = { param($test, $insta, $gepost2 = $false)
    $t0 = [datetime]'2026-12-26T20:00:00'
    $a = New-Clip; $a.Key = 'paar A'; $a.Title = 'A'; $a.Score = 50; $a.Van = $t0; $a.Einde = $t0.AddSeconds(30); $a.Test = $test; $a.Instagram = $insta; if ($test -eq 'af') { $a.Zwak = $true }
    $b = New-Clip; $b.Key = 'paar B'; $b.Title = 'B'; $b.Score = 90; $b.Van = $t0.AddSeconds(5); $b.Einde = $t0.AddSeconds(35); $b.Gepost = $gepost2
    Set-Overlap @($a, $b); return @($a, $b) }
$prP = & $prPaar 'loopt' $true; Check ($prP[1].Probleem -match 'al op Instagram staat' -and -not $prP[0].Probleem) 'zelfde moment, test loopt: de andere clip wacht'
$prP = & $prPaar 'af' $true; Check ($prP[1].Probleem -match 'al op Instagram staat' -and -not $prP[0].Probleem) 'zelfde moment, test niet gehaald: de andere clip gaat niet alsnog online'
$prP = & $prPaar 'onbekend' $true; Check ($prP[1].Probleem -match 'al op Instagram staat' -and -not $prP[0].Probleem) 'zelfde moment, geen uitslag maar wel op Instagram: die clip gaat door, de andere niet'
$prP = & $prPaar 'onbekend' $false; Check ($prP[0].Probleem -match 'even sterk of sterker' -and -not $prP[1].Probleem) 'zelfde moment, Instagram lukte niet: de sterkste gaat door'
$prP = & $prPaar 'onbekend' $true $true; Check ($prP[0].Probleem -match 'al online staat') 'zelfde moment staat al op YouTube: niet nog een keer'
$prP = & $prPaar '' $true $true; Check ($prP[0].Probleem -match 'al online staat') 'testen uit, alleen op Instagram en het moment staat al op YouTube: niet nog een keer'
# Geen uitslag: na 7 dagen gewoon door; Reel weggehaald: niet verder.
$prK3 = @($script:Done.Keys | Where-Object { [string]$script:Done[$_].instagram -eq '5004' })[0]
$s = Get-State $prK3
$s.instaDatum = Oud 100; $script:prViews['5004'] = -1; Update-TestUitslagen
Check ((Get-TestStand (Get-State $prK3)) -eq 'loopt' -and $null -eq (Get-State $prK3).testViews) 'storing bij het meten: later nog een keer'
Reload-State; (Get-State $prK3).instaDatum = Oud 170; Save-Status
Check ((Get-TestStand (Get-State $prK3)) -eq 'onbekend' -and @(Get-Queue @(Get-AllClips))[0].Key -eq $prK3) 'na 7 dagen geen cijfers: gaat gewoon door'
Reload-State; (Get-State $prK3).instaDatum = Oud 100; Save-Status; $script:prLeeg = @('5004'); Update-TestUitslagen
Check ((Get-TestStand (Get-State $prK3)) -eq 'loopt' -and $null -eq (Get-State $prK3).testViews) 'Instagram heeft nog geen cijfers: niet afkeuren met 0 weergaven'
Reload-State; (Get-State $prK3).instaDatum = Oud 170; Save-Status; Update-TestUitslagen
Check ((Get-State $prK3).testLeeg -and (Get-TestStand (Get-State $prK3)) -eq 'onbekend') 'na 7 dagen nog geen cijfers: gaat door, en Kliplab vraagt het niet steeds opnieuw'
Reload-State; Set-Prop (Get-State $prK3) 'testLeeg' $false; (Get-State $prK3).instaDatum = Oud 100; Save-Status; $script:prLeeg = @(); $script:prViews.Remove('5004'); $script:prProfiel = @('777', '778'); Update-TestUitslagen
Check ((Get-TestStand (Get-State $prK3)) -eq 'loopt' -and (Get-Content -Raw -LiteralPath $LogFile) -match 'ander Instagram-account gekoppeld') 'ander account gekoppeld: clip niet voorgoed afkeuren, wel zeggen wat er is'
$script:prProfiel = @('901', '902', '5004'); Update-TestUitslagen
Check ((Get-TestStand (Get-State $prK3)) -eq 'loopt') 'Reel staat nog op het profiel: niet afkeuren'
$script:prProfiel = @('901', '902'); Update-TestUitslagen
Check ((Get-TestStand (Get-State $prK3)) -eq 'af' -and (Get-TestTekst ([pscustomobject]@{ Key = $prK3; Test = 'af' })) -match 'niet meer op Instagram') 'Reel zelf weggehaald: niet alsnog naar YouTube'
# Instagram doet het niet: na 3 keer zonder test naar YouTube.
$script:prIgFout = $true; $prN = $script:prYt.Count; $prQ = @(Get-Queue @(Get-AllClips))
if ($prQ.Count) {
    Reload-State; Set-Prop (Get-State $prQ[0].Key) 'instaPogingen' 2; Save-Status; $prX = $prQ[0].Key
    Send-InstaAuto $prQ[0] (Get-Koppeling $InstaFile) $true
    Check ((Get-TestStand (Get-State $prX)) -eq 'onbekend' -and @($script:prPhone -match 'zonder test naar YouTube').Count -eq 1) 'Instagram lukt 3 keer niet: clip gaat door zonder test'
    $script:prToken = ''; Invoke-AutoPost; Reload-State
    Check ([string](Get-State $prX).youtube -and $script:prYt.Count -eq $prN + 1) 'Instagram niet gekoppeld: YouTube gaat gewoon door'
    $script:prToken = 'nep'
} else { Check $false 'testmap heeft te weinig clips voor de laatste controle' }
# Uitzetten.
Set-EerstTesten $false
Check (-not (Test-EerstTesten) -and @(Get-Queue @(Get-AllClips)).Key -contains $prK1) 'uitgezet: alles gaat weer gewoon in de wachtrij'
Set-EerstTesten $true; $script:Cfg.Onderwerp = 'nieuws'
Check (-not (Test-EerstTesten)) 'nieuws wacht geen 3 dagen op een test'
$InstaJob = $prIgJob; $UploadJob = $prYtJob
Remove-Item function:Invoke-RestMethod

"=================== Verhaal op Instagram (verhaal.ps1) ==================="
. (Join-Path (Join-Path (Join-Path $repo 'Kliplab') 'app') 'verhaal.ps1')
$vhMap = Join-Path ([IO.Path]::GetTempPath()) ('kliplab-verhaal-test-' + [Guid]::NewGuid().ToString('N'))
$vhCfg = Join-Path $vhMap 'cfg'; $vhSoc = Join-Path $vhMap 'Socials'; $vhAi = Join-Path $vhMap 'AI-clips'; $vhFoto = Join-Path $vhMap 'Fotos'; $vhKlaar = Join-Path $vhMap 'Gemaakt'
New-Item -ItemType Directory -Force $vhCfg, $vhSoc, $vhAi, $vhFoto, $vhKlaar | Out-Null
$vhApp = Join-Path (Join-Path $repo 'Kliplab') 'app'
function Vh-Cfg([bool]$aan, [string]$tijd = '21:00', $dagen = @(0, 1, 2, 3, 4, 5, 6)) {
    Verhaal-Bewaar $vhCfg ([pscustomobject]@{ Aan = $aan; Starttijd = $tijd; Dagen = @($dagen); Vooraf = $true; Live = $true; MinutenVooraf = 60; FotoMap = $vhFoto; KlaarMap = $vhKlaar })
    return (Verhaal-Lees $vhCfg)
}
"== Instellingen en tijden"
$vc = Verhaal-Lees $vhCfg
Check (-not $vc.Aan -and $vc.Starttijd -eq '21:00' -and @($vc.Dagen).Count -eq 7) 'zonder instellingen: staat uit, start 21:00, alle dagen'
Check ((Verhaal-Ronde -CfgMap $vhCfg -SocialsMap $vhSoc -ClipMappen @($vhAi) -Kanaal 'playingparentsnl' -Ffmpeg 'bestaat-niet' -Plaats { throw 'mag niet' } -Stuur { throw 'mag niet' } -IsLive { throw 'mag niet' }) -eq '') 'uit: er gebeurt niets'
Check ((Verhaal-TijdTekst '9:05') -eq '09:05' -and (Verhaal-TijdTekst '21.30') -eq '21:30' -and (Verhaal-TijdTekst '25:00') -eq '' -and (Verhaal-TijdTekst 'negen') -eq '') 'starttijd lezen (9:05, 21.30; 25:00 en tekst niet)'
$vc = Vh-Cfg $true
$vs = Verhaal-LeesStand $vhCfg
$vd = [datetime]'2026-12-28 00:00'   # een maandag
Check ($null -eq (Verhaal-MoetVooraf $vc $vs $vd.AddHours(19).AddMinutes(59))) 'vooraf: 19:59 is te vroeg'
Check ((Verhaal-MoetVooraf $vc $vs $vd.AddHours(20)) -eq $vd.AddHours(21)) 'vooraf: om 20:00 is het tijd (een uur voor 21:00)'
Check ((Verhaal-MoetVooraf $vc $vs $vd.AddHours(20).AddMinutes(54)) -eq $vd.AddHours(21)) 'vooraf: 20:54 kan nog'
Check ($null -eq (Verhaal-MoetVooraf $vc $vs $vd.AddHours(20).AddMinutes(56))) 'vooraf: 20:56 is te laat (geen verhaal vlak voor of na de start)'
$vs.vooraf = '2026-12-28 21:00'
Check ($null -eq (Verhaal-MoetVooraf $vc $vs $vd.AddHours(20).AddMinutes(10))) 'vooraf: maar een keer per stream'
$vs.vooraf = ''
Check ($null -eq (Verhaal-MoetVooraf (Vh-Cfg $true '21:00' @(2, 3)) $vs $vd.AddHours(20).AddMinutes(10))) 'vooraf: niet op een dag waarop je niet streamt (maandag, alleen di en wo)'
Check ((Verhaal-MoetVooraf (Vh-Cfg $true '00:30') $vs $vd.AddHours(23).AddMinutes(45)) -eq $vd.AddDays(1).AddMinutes(30)) 'vooraf: start net na middernacht hoort bij de avond ervoor'
$vc = Vh-Cfg $true
Check ((Verhaal-LiveVenster $vc $vd.AddHours(20).AddMinutes(40)) -and (Verhaal-LiveVenster $vc $vd.AddDays(1).AddHours(1)) -and -not (Verhaal-LiveVenster $vc $vd.AddHours(14))) 'live kijken: rond de starttijd wel, om 14:00 niet'
Check (Verhaal-LiveVenster $vc $vd.AddHours(14) $true) 'live kijken: ook als OBS aan het opnemen is'
Check ((Verhaal-MoetLive $vs '2026-12-28T20:05:00Z' $vd.AddHours(21))) 'live: nieuwe uitzending krijgt een verhaal'
$vs.liveStart = '2026-12-28T20:05:00Z'; $vs.liveTijd = '2026-12-28 21:06'
Check (-not (Verhaal-MoetLive $vs '2026-12-28T20:05:00Z' $vd.AddHours(22)) -and -not (Verhaal-MoetLive $vs '2026-12-28T21:40:00Z' $vd.AddHours(23))) 'live: zelfde uitzending of opnieuw gestart binnen 6 uur krijgt er geen tweede'
Check (Verhaal-MoetLive $vs '2026-12-29T20:02:00Z' $vd.AddDays(1).AddHours(21)) 'live: de volgende avond weer wel'
"== Zelf kiezen hoe laat het verhaal komt"
Check ((Verhaal-MinutenVooraf '20:00' '21:00') -eq 60 -and (Verhaal-MinutenVooraf '9.30' '21:00') -eq 690 -and (Verhaal-MinutenVooraf '20:45' '21:00') -eq 15 -and (Verhaal-MinutenVooraf '23:30' '00:30') -eq 60) 'tijdstip: omgerekend naar minuten voor de start, ook over middernacht'
Check ($null -eq (Verhaal-MinutenVooraf '21:00' '21:00') -and $null -eq (Verhaal-MinutenVooraf '20:50' '21:00') -and $null -eq (Verhaal-MinutenVooraf '22:00' '21:00') -and $null -eq (Verhaal-MinutenVooraf '02:00' '21:00') -and $null -eq (Verhaal-MinutenVooraf 'acht' '21:00') -and $null -eq (Verhaal-MinutenVooraf '22:00' '10:00')) 'tijdstip: na de start, te kort ervoor, te vroeg of geen tijd kan niet'
$vq = Vh-Cfg $true; $vq.MinutenVooraf = (Verhaal-MinutenVooraf '12:15' '21:00'); Verhaal-Bewaar $vhCfg $vq; $vq = Verhaal-Lees $vhCfg
Check ((Verhaal-PlaatsTijd $vc) -eq '20:00' -and (Verhaal-PlaatsTijd $vq) -eq '12:15') 'tijdstip: standaard 20:00 bij start 21:00; 12:15 blijft bewaard'
$vs = Verhaal-LeesStand $vhCfg
Check ($null -eq (Verhaal-MoetVooraf $vq $vs $vd.AddHours(12).AddMinutes(14)) -and (Verhaal-MoetVooraf $vq $vs $vd.AddHours(12).AddMinutes(15)) -eq $vd.AddHours(21)) 'tijdstip 12:15: om 12:14 nog niet, om 12:15 wel'
Check ((Verhaal-Volgende $vq $vs $vd.AddHours(10)) -eq 'Volgende verhaal: vandaag om 12:15.' -and (Verhaal-Volgende $vq $vs $vd.AddHours(15)) -match 'binnen een paar minuten' -and (Verhaal-Volgende $vq $vs $vd.AddHours(22)) -eq 'Volgende verhaal: morgen om 12:15.') 'na Opslaan staat er wanneer het volgende verhaal komt'
$vs.vooraf = '2026-12-28 21:00'; $vs.voorafGeplaatst = '2026-12-28 21:00'
Check ((Verhaal-Volgende $vq $vs $vd.AddHours(15)) -eq 'Volgende verhaal: morgen om 12:15.') 'verhaal van vandaag staat er al: het volgende is morgen'
$vq.Starttijd = '22:00'
Check ($null -eq (Verhaal-MoetVooraf $vq $vs $vd.AddHours(20)) -and $null -eq (Verhaal-Gemist $vq $vs $vd.AddHours(22.5) $vd) -and (Verhaal-MoetVooraf $vq $vs $vd.AddDays(1).AddHours(20)) -eq $vd.AddDays(1).AddHours(22)) 'starttijd veranderd nadat het verhaal erop staat: geen tweede, morgen weer wel'
$vs.voorafGeplaatst = ''
Check ((Verhaal-MoetVooraf $vq $vs $vd.AddHours(20)) -eq $vd.AddHours(22)) 'was plaatsen mislukt, dan kan het na een andere tijd opnieuw'
$vq.Dagen = @(4); $vq.Starttijd = '21:00'
Check ((Verhaal-Volgende $vq $vs $vd.AddHours(10)) -eq 'Volgende verhaal: op 31-12 om 12:15.') 'alleen op streamdagen'
$vq.Vooraf = $false; Check ((Verhaal-Volgende $vq $vs $vd.AddHours(10)) -eq '') 'verhaal vooraf uit: geen volgende'
$vs = Verhaal-LeesStand $vhCfg
$vc = Vh-Cfg $true
Check ((Verhaal-Teksten 'vooraf' '00:30' 'x').Kop -eq 'VANNACHT LIVE') 'teksten: start na middernacht is vannacht'
$vt = Verhaal-Teksten 'vooraf' '14:30' '@PlayingParentsNL'
Check ($vt.Kop -eq 'VANDAAG LIVE' -and $vt.Groot -eq '14:30' -and $vt.Adres -eq 'twitch.tv/playingparentsnl' -and (Verhaal-Teksten 'vooraf' '21:00' 'x').Kop -eq 'VANAVOND LIVE' -and (Verhaal-Teksten 'live' '21:00' 'x').Kop -eq 'NU LIVE') 'teksten: vandaag of vanavond, tijd, adres van het kanaal'

"== Foto kiezen"
$vs = Verhaal-LeesStand $vhCfg
$vnu = [datetime]'2026-12-28 20:10'
Check ((Verhaal-KiesBron $vc $vs $vhSoc @($vhAi) $vnu).Soort -eq 'geen') 'geen foto en geen clips: effen achtergrond'
function Vh-Clip([string]$naam, [int]$score, [string]$label, [bool]$origineel = $true, $nakijken = @(), [double]$menu = 0) {
    [IO.File]::WriteAllText((Join-Path $vhSoc ($naam + ' - info.json')), ([pscustomobject]@{ score = $score; label = $label; nakijken = @($nakijken); menu = $menu; kaart = 0 } | ConvertTo-Json))
    if ($origineel) { [IO.File]::WriteAllText((Join-Path $vhAi ($naam + '.mp4')), 'x') }
}
Vh-Clip 'Kliplab 2026-12-27 21-09-00 moment 01' 62 'Goed'
Vh-Clip 'Kliplab 2026-12-27 21-09-00 moment 02' 88 'Top'
Vh-Clip 'Kliplab 2026-12-27 21-09-00 moment 03' 95 'Top' $true @('mogelijk privegegevens')
Vh-Clip 'Kliplab 2026-12-27 21-09-00 moment 04' 91 'Top' $false
Vh-Clip 'Kliplab 2026-12-27 21-09-00 moment 05' 20 'Zwak'
Vh-Clip 'Kliplab 2026-12-27 21-09-00 moment 06' 93 'Top' $true @() 0.8
Vh-Clip 'Kliplab 2026-12-25 21-38-00 moment 01' 99 'Top'
Vh-Clip 'Kliplab 2026-12-01 21-00-00 moment 01' 99 'Top'
$vb = Verhaal-BesteClip $vhSoc @($vhAi) $vs $vnu
Check ($vb.Naam -eq 'Kliplab 2026-12-27 21-09-00 moment 02') "beste clip: laatste stream, hoogste score, niet nakijken, niet vooral menu, origineel aanwezig ($($vb.Naam))"
$vs.clips = @('Kliplab 2026-12-27 21-09-00 moment 02')
Check ((Verhaal-BesteClip $vhSoc @($vhAi) $vs $vnu).Naam -eq 'Kliplab 2026-12-27 21-09-00 moment 01') 'beste clip: een gebruikte clip komt pas weer als de andere geweest zijn'
$vs.clips = @()
# Afgekeurd bij het keuren, of iets van de privélijst in de tekst: geen beeld uit die clip.
$vhT = Telefoon-Lees $vhCfg; (Telefoon-Clip $vhT 'Kliplab 2026-12-27 21-09-00 moment 02').Status = 'afgekeurd'; Telefoon-Bewaar $vhCfg $vhT
Check ((Verhaal-BesteClip $vhSoc @($vhAi) $vs $vnu $vhCfg).Naam -eq 'Kliplab 2026-12-27 21-09-00 moment 01') 'afgekeurde clip: geen beeld daaruit in een verhaal'
[void](Prive-Bewaar $vhCfg 'geheimwoord')
[IO.File]::WriteAllText((Join-Path $vhSoc 'Kliplab 2026-12-27 21-09-00 moment 01 - tekst.txt'), 'Hier staat het geheimwoord in')
Check ($null -eq (Verhaal-BesteClip $vhSoc @($vhAi) $vs $vnu $vhCfg)) 'privélijst: clip met een woord van de lijst (of nog niet beluisterd) wordt niet gebruikt'
Remove-Item -LiteralPath (Prive-Pad $vhCfg), (Telefoon-Pad $vhCfg), ((Telefoon-Pad $vhCfg) + '.vorige') -Force -ErrorAction SilentlyContinue
foreach ($n in 'b.jpg', 'a.png', 'notitie.txt') { [IO.File]::WriteAllText((Join-Path $vhFoto $n), 'x') }
$vk = Verhaal-KiesBron $vc $vs $vhSoc @($vhAi) $vnu
Check ($vk.Soort -eq 'eigen' -and $vk.Naam -eq 'a.png') 'eigen foto eerst (op naam), tekstbestanden tellen niet'
Verhaal-Onthoud $vs $vk
$vk = Verhaal-KiesBron $vc $vs $vhSoc @($vhAi) $vnu
Check ($vk.Soort -eq 'clip') 'daarna een beeld uit een clip (om en om)'
Verhaal-Onthoud $vs $vk
$vk = Verhaal-KiesBron $vc $vs $vhSoc @($vhAi) $vnu
Check ($vk.Soort -eq 'eigen' -and $vk.Naam -eq 'b.jpg') 'dan de volgende eigen foto'
Verhaal-Onthoud $vs $vk; $vs.laatsteBron = 'clip'
Check ((Verhaal-KiesBron $vc $vs $vhSoc @($vhAi) $vnu).Naam -eq 'a.png') 'alle eigen foto''s geweest: weer van voren af aan'
Remove-Item -LiteralPath (Join-Path $vhFoto 'a.png'), (Join-Path $vhFoto 'b.jpg'), (Join-Path $vhFoto 'notitie.txt') -Force

"== Plaatje maken en een ronde"
$vhFf = Get-Command ffmpeg -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
$vhKan = $false
if ($vhFf) { $vhFilters = [string](Verhaal-Start $vhFf.Source @('-hide_banner', '-filters') $vhMap 60).Uit; $vhKan = ($vhFilters -match '\bdrawtext\b' -and $vhFilters -match '\bgblur\b') }
if (-not $vhKan) { "  (overgeslagen: geen ffmpeg met drawtext op deze machine)" }
else {
    $vhFfmpeg = $vhFf.Source
    $vhProbe = Get-Command ffprobe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $vhProbePad = $(if ($vhProbe) { $vhProbe.Source } else { '' })
    # Echte bronnen: een liggende clip en een staande eigen foto (met een apostrof en een spatie in de naam).
    $vhClip = Join-Path $vhAi 'Kliplab 2026-12-27 21-09-00 moment 02.mp4'
    [void](Verhaal-Start $vhFfmpeg @('-loglevel', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc2=s=1280x720:d=10', '-pix_fmt', 'yuv420p', $vhClip) $vhMap 120)
    $vhEigen = Join-Path $vhFoto "papa's foto.jpg"
    [void](Verhaal-Start $vhFfmpeg @('-loglevel', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc2=s=900x1600', '-frames:v', '1', $vhEigen) $vhMap 120)
    function Vh-Maat([string]$pad) {
        if (-not $vhProbePad) { return '' }
        return ([string](Verhaal-Start $vhProbePad @('-v', 'error', '-select_streams', 'v:0', '-show_entries', 'stream=width,height', '-of', 'csv=p=0', $pad) $vhMap 60).Uit).Trim()
    }
    Remove-Item -LiteralPath (Verhaal-StandPad $vhCfg) -Force -ErrorAction SilentlyContinue
    $script:vhGeplaatst = @(); $script:vhGestuurd = @(); $script:vhLiveVragen = 0
    $vhPlaats = { param($mp4) $script:vhGeplaatst += $mp4; 'OK|17900000000000001' }
    $vhStuur = { param($jpg, $titel, $tekst) $script:vhGestuurd += ,@($jpg, $titel, $tekst); $true }
    $vhLive = { $script:vhLiveVragen++; $null }
    $vnu = [datetime]'2026-12-28 20:10'
    $r = Verhaal-Ronde -CfgMap $vhCfg -SocialsMap $vhSoc -ClipMappen @($vhAi) -Kanaal 'playingparentsnl' -Ffmpeg $vhFfmpeg -Ffprobe $vhProbePad -Plaats $vhPlaats -Stuur $vhStuur -IsLive $vhLive -Nu $vnu -AppMap $vhApp
    Check ($r -match 'staat op Instagram' -and $script:vhGeplaatst.Count -eq 1 -and (Test-Path -LiteralPath $script:vhGeplaatst[0]) -and $script:vhGestuurd.Count -eq 0) "vooraf: verhaal gemaakt en op Instagram gezet ($r)"
    $vhJpg = $script:vhGeplaatst[0] -replace '\.mp4$', '.jpg'
    Check ((Test-Path -LiteralPath $vhJpg) -and (Get-Item -LiteralPath $vhJpg).Length -gt 20000 -and (Vh-Maat $vhJpg) -in '', '1080,1920' -and (Vh-Maat $script:vhGeplaatst[0]) -in '', '1080,1920') "vooraf: plaatje en filmpje van 1080 bij 1920 ($(Vh-Maat $vhJpg))"
    $vs = Verhaal-LeesStand $vhCfg
    Check ($vs.vooraf -eq '2026-12-28 21:00' -and $vs.voorafGeplaatst -eq '2026-12-28 21:00' -and $vs.laatsteBron -eq 'eigen' -and @($vs.fotos) -contains "papa's foto.jpg") 'vooraf: onthouden voor welke stream, en welke foto gebruikt is'
    $r = Verhaal-Ronde -CfgMap $vhCfg -SocialsMap $vhSoc -ClipMappen @($vhAi) -Kanaal 'playingparentsnl' -Ffmpeg $vhFfmpeg -Ffprobe $vhProbePad -Plaats $vhPlaats -Stuur $vhStuur -IsLive $vhLive -Nu $vnu.AddMinutes(1) -AppMap $vhApp
    Check ($r -eq '' -and $script:vhGeplaatst.Count -eq 1) 'vooraf: de volgende minuut niet nog een keer'
    # Live: de eerste keer dat Twitch zegt dat je live bent.
    $vhLive = { $script:vhLiveVragen++; [pscustomobject]@{ Live = $true; Gestart = '2026-12-28T20:03:00Z' } }
    $vnu = [datetime]'2026-12-28 21:04'
    $r = Verhaal-Ronde -CfgMap $vhCfg -SocialsMap $vhSoc -ClipMappen @($vhAi) -Kanaal 'playingparentsnl' -Ffmpeg $vhFfmpeg -Ffprobe $vhProbePad -Plaats $vhPlaats -Stuur $vhStuur -IsLive $vhLive -Nu $vnu -AppMap $vhApp
    Check ($r -match 'naar je telefoon gestuurd' -and $script:vhGestuurd.Count -eq 1 -and $script:vhGeplaatst.Count -eq 1) "live: verhaal naar de telefoon, niet vanzelf op Instagram ($r)"
    Check ((Test-Path -LiteralPath $script:vhGestuurd[0][0]) -and (Vh-Maat $script:vhGestuurd[0][0]) -in '', '1080,1920' -and $script:vhGestuurd[0][2] -match 'twitch\.tv/playingparentsnl') 'live: plaatje van 1080 bij 1920 en het adres voor de linksticker in de melding'
    Check ((Verhaal-LeesStand $vhCfg).laatsteBron -eq 'clip') 'live: nu een beeld uit de clip (om en om met de eigen foto)'
    $vhN = $script:vhLiveVragen
    $r = Verhaal-Ronde -CfgMap $vhCfg -SocialsMap $vhSoc -ClipMappen @($vhAi) -Kanaal 'playingparentsnl' -Ffmpeg $vhFfmpeg -Ffprobe $vhProbePad -Plaats $vhPlaats -Stuur $vhStuur -IsLive $vhLive -Nu $vnu.AddMinutes(1) -AppMap $vhApp
    Check ($r -eq '' -and $script:vhLiveVragen -eq $vhN) 'live: binnen 2 minuten niet opnieuw bij Twitch kijken'
    $r = Verhaal-Ronde -CfgMap $vhCfg -SocialsMap $vhSoc -ClipMappen @($vhAi) -Kanaal 'playingparentsnl' -Ffmpeg $vhFfmpeg -Ffprobe $vhProbePad -Plaats $vhPlaats -Stuur $vhStuur -IsLive $vhLive -Nu $vnu.AddMinutes(30) -AppMap $vhApp
    Check ($r -eq '' -and $script:vhGestuurd.Count -eq 1 -and $script:vhLiveVragen -eq ($vhN + 1)) 'live: zelfde uitzending krijgt geen tweede verhaal'
    # De volgende dag lukt plaatsen niet: dan gaat het plaatje naar de telefoon.
    $vhPlaats = { param($mp4) 'FOUT|verhaal aanmaken: nep' }
    $vnu = [datetime]'2026-12-29 20:20'
    $r = Verhaal-Ronde -CfgMap $vhCfg -SocialsMap $vhSoc -ClipMappen @($vhAi) -Kanaal 'playingparentsnl' -Ffmpeg $vhFfmpeg -Ffprobe $vhProbePad -Plaats $vhPlaats -Stuur $vhStuur -IsLive { $null } -Nu $vnu -AppMap $vhApp
    Check ((Verhaal-LeesStand $vhCfg).voorafGeplaatst -eq '' -and $r -match 'lukte niet: verhaal aanmaken: nep' -and $r -match 'naar je telefoon gestuurd' -and $script:vhGestuurd.Count -eq 2 -and $script:vhGestuurd[1][2] -match 'live om 21:00') "plaatsen mislukt: reden in het logboek en het plaatje naar de telefoon ($r)"
    $r = Verhaal-Ronde -CfgMap $vhCfg -SocialsMap $vhSoc -ClipMappen @($vhAi) -Kanaal 'playingparentsnl' -Ffmpeg $vhFfmpeg -Ffprobe $vhProbePad -Plaats $vhPlaats -Stuur $vhStuur -IsLive { $null } -Nu $vnu.AddMinutes(2) -AppMap $vhApp
    Check ($r -eq '' -and $script:vhGestuurd.Count -eq 2) 'plaatsen mislukt: niet elke minuut opnieuw proberen'
    # Zonder foto en zonder clips werkt het ook (effen achtergrond), en zonder meldingen staat het plaatje in de map.
    Remove-Item -LiteralPath $vhEigen -Force; Get-ChildItem -LiteralPath $vhSoc -File | Remove-Item -Force
    Remove-Item -LiteralPath (Verhaal-StandPad $vhCfg) -Force
    $vs = Verhaal-LeesStand $vhCfg; $vs.vooraf = '2026-12-30 21:00'; Verhaal-BewaarStand $vhCfg $vs      # het verhaal vooraf is geweest
    $r = Verhaal-Ronde -CfgMap $vhCfg -SocialsMap $vhSoc -ClipMappen @($vhAi) -Kanaal 'playingparentsnl' -Ffmpeg $vhFfmpeg -Plaats $null -Stuur { param($j, $t, $x) $false } -IsLive { [pscustomobject]@{ Live = $true; Gestart = 'x' } } -Nu ([datetime]'2026-12-30 21:10') -AppMap $vhApp
    Check ($r -match 'staat klaar in' -and @(Get-ChildItem -LiteralPath $vhKlaar -Filter 'verhaal-live-20261230-2110.jpg').Count -eq 1) "zonder foto, clips en meldingen: plaatje staat klaar in de map ($r)"
    "== Verhaal: niets mislukt stil en niets gaat dubbel online"
    $script:vhSt = @{}
    $vhStoring = { param([string]$s, [string]$t) $script:vhSt[$s] = $t }
    $vhBasis = @{ CfgMap = $vhCfg; SocialsMap = $vhSoc; ClipMappen = @($vhAi); Ffmpeg = $vhFfmpeg; Ffprobe = $vhProbePad; Storing = $vhStoring; AppMap = $vhApp }
    # Eerst onthouden, dan plaatsen: tijdens het plaatsen staat al vast dat deze stream geweest is.
    Remove-Item -LiteralPath (Verhaal-StandPad $vhCfg) -Force
    $script:vhTijdens = ''
    [void](Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -Plaats { param($m) $script:vhTijdens = (Verhaal-LeesStand $vhCfg).vooraf; 'OK|1' } -IsLive { $null } -Nu ([datetime]'2026-12-31 20:10'))
    Check ($script:vhTijdens -eq '2026-12-31 21:00') 'pc valt uit tijdens het plaatsen: het verhaal komt niet nog een keer online'
    Check ($script:vhSt['verhaal:vooraf'] -eq '') 'gelukt: geen storing'
    [void](Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -Plaats { param($m) 'FOUT|geen zakelijk account' } -Stuur { $false } -IsLive { $null } -Nu ([datetime]'2027-01-01 20:10'))
    Check ($script:vhSt['verhaal:vooraf'] -match 'geen zakelijk account.*Het plaatje staat in') "plaatsen mislukt: de reden is te zien in Kliplab ($($script:vhSt['verhaal:vooraf']))"
    # Een foto die niet te lezen is wordt overgeslagen, de volgende wordt gebruikt.
    [IO.File]::WriteAllText((Join-Path $vhFoto 'a-kapot.jpg'), 'geen foto')
    [void](Verhaal-Start $vhFfmpeg @('-loglevel', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc2=s=900x1600', '-frames:v', '1', (Join-Path $vhFoto 'b-goed.jpg')) $vhMap 120)
    $r = Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -Plaats { param($m) 'OK|1' } -IsLive { $null } -Nu ([datetime]'2027-01-02 20:10')
    $vs = Verhaal-LeesStand $vhCfg
    Check ($r -match 'overgeslagen: a-kapot\.jpg' -and @($vs.fotos) -contains 'b-goed.jpg') "kapotte foto overgeslagen, de volgende gebruikt ($r)"
    Remove-Item -LiteralPath (Join-Path $vhFoto 'b-goed.jpg') -Force
    $r = Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -Plaats { param($m) 'OK|1' } -IsLive { $null } -Nu ([datetime]'2027-01-03 20:10')
    Check ($r -match 'staat op Instagram.*overgeslagen: a-kapot\.jpg\.$') "alleen een kapotte foto: toch een verhaal, met effen achtergrond ($r)"
    Remove-Item -LiteralPath (Join-Path $vhFoto 'a-kapot.jpg') -Force
    # De clip-hulp stond uit in het uur voor de start: dat zegt Kliplab een keer, en het verdwijnt na het volgende verhaal.
    $vhPad = Verhaal-CfgPad $vhCfg
    (Get-Item -LiteralPath $vhPad).LastWriteTime = [datetime]'2027-01-01'; $script:vhSt = @{}
    $r = Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -Plaats { throw 'mag niet' } -IsLive { $null } -Nu ([datetime]'2027-01-04 20:56')
    Check ($r -match 'stream van 04-01 21:00 kwam er geen verhaal' -and $r -match 'tussen 20:00 en 20:55' -and $script:vhSt['verhaal:vooraf'] -eq $r) "clip-hulp stond uit: Kliplab zegt dat het verhaal gemist is ($r)"
    Check ((Verhaal-LeesStand $vhCfg).vooraf -eq '2027-01-04 21:00' -and (Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -IsLive { $null } -Nu ([datetime]'2027-01-04 21:03')) -eq '') 'gemist verhaal: een keer gemeld, niet elke minuut'
    [void](Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -Plaats { param($m) 'OK|1' } -IsLive { $null } -Nu ([datetime]'2027-01-05 20:10'))
    Check ($script:vhSt['verhaal:vooraf'] -eq '') 'volgende verhaal lukt: melding over het gemiste verhaal weg'
    $vc = Verhaal-Lees $vhCfg; $vs = Verhaal-LeesStand $vhCfg; $vd = [datetime]'2027-01-06'; $vEerder = [datetime]'2027-01-01'
    Check ($null -eq (Verhaal-Gemist $vc $vs $vd.AddHours(20.5) $vEerder) -and $null -eq (Verhaal-Gemist $vc $vs $vd.AddHours(12) $vEerder)) 'tijdvak nog niet voorbij: niets gemist'
    Check ($null -ne (Verhaal-Gemist $vc $vs $vd.AddHours(23.9) $vEerder) -and $null -eq (Verhaal-Gemist $vc $vs $vd.AddHours(24.1) $vEerder)) 'gemist: melden tot 3 uur na de start, daarna niet meer'
    Check ($null -eq (Verhaal-Gemist $vc $vs $vd.AddHours(21.5) $vd.AddHours(21.4))) 'verhaal net pas aangezet: niets gemist'
    $vc.Vooraf = $false; Check ($null -eq (Verhaal-Gemist $vc $vs $vd.AddHours(21.5) $vEerder)) 'verhaal vooraf staat uit: niets gemist'
    $vc.Vooraf = $true; $vc.Dagen = @(1); Check ($null -eq (Verhaal-Gemist $vc $vs $vd.AddHours(21.5) $vEerder)) 'geen streamdag: niets gemist'
    # Start na middernacht: het tijdvak ligt dan op de dag ervoor.
    $vc.Dagen = @(0, 1, 2, 3, 4, 5, 6); $vc.Starttijd = '23:30'
    Check ((Verhaal-Gemist $vc $vs $vd.AddHours(24.5) $vEerder) -eq $vd.AddHours(23.5)) 'start om 23:30: ook na middernacht nog gemeld'
    # Zonder ffmpeg of met een onleesbare starttijd kan er geen verhaal komen: zichtbaar in Kliplab, niet elke minuut in het logboek.
    $vhZonder = $vhBasis.Clone(); $vhZonder.Ffmpeg = ''
    Check ((Verhaal-Ronde @vhZonder -Kanaal 'x_y_z' -IsLive { $null } -Nu ([datetime]'2027-01-06 12:00')) -eq '' -and $script:vhSt['verhaal:basis'] -match 'ffmpeg ontbreekt') 'ffmpeg ontbreekt: Kliplab zegt het'
    [void](Vh-Cfg $true 'negen'); [void](Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -IsLive { $null } -Nu ([datetime]'2027-01-06 12:00'))
    Check ($script:vhSt['verhaal:basis'] -match 'starttijd klopt niet') 'starttijd niet te lezen: Kliplab zegt het'
    [void](Vh-Cfg $true); [void](Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -IsLive { $null } -Nu ([datetime]'2027-01-06 12:00'))
    Check ($script:vhSt['verhaal:basis'] -eq '') 'weer in orde: melding weg'
    Remove-Item -LiteralPath (Verhaal-StandPad $vhCfg) -Force
    $vs = Verhaal-LeesStand $vhCfg; $vs.vooraf = '2027-01-04 21:00'; Verhaal-BewaarStand $vhCfg $vs      # het verhaal vooraf is geweest
    # Kan Kliplab niet zien of je live bent, dan zegt hij dat na een half uur, en het verdwijnt als Twitch weer antwoordt.
    $script:vhSt = @{}; $vnu = [datetime]'2027-01-04 21:00'
    for ($i = 0; $i -lt 14; $i++) { [void](Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -IsLive { $null } -Nu $vnu.AddMinutes(2 * $i)) }
    Check (-not $script:vhSt['verhaal:live']) 'Twitch een paar minuten weg: nog geen melding'
    [void](Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -IsLive { $null } -Nu $vnu.AddMinutes(28))
    Check ($script:vhSt['verhaal:live'] -match 'half uur niet zien of je live bent') 'Twitch een half uur weg: melding in Kliplab'
    [void](Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -IsLive { [pscustomobject]@{ Live = $false; Gestart = '' } } -Nu $vnu.AddMinutes(30))
    Check ($script:vhSt['verhaal:live'] -eq '' -and (Verhaal-LeesStand $vhCfg).liveMis -eq 0) 'Twitch antwoordt weer: melding weg'
    [void](Verhaal-Ronde @vhBasis -Kanaal '' -IsLive { throw 'mag niet' } -Nu $vnu.AddMinutes(32))
    Check ($script:vhSt['verhaal:live'] -match 'Vul je kanaalnaam in') 'geen kanaalnaam: Kliplab zegt wat er mist'
    [void](Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -IsLive { [pscustomobject]@{ Live = $false; Gestart = '' } } -Nu $vnu.AddMinutes(34))
    Check ($script:vhSt['verhaal:live'] -eq '') 'kanaalnaam ingevuld: melding weg'
    [void](Vh-Cfg $false); [void](Verhaal-Ronde @vhBasis -Kanaal '' -IsLive { throw 'mag niet' } -Nu $vnu.AddMinutes(36)); [void](Vh-Cfg $true)
    Check ($script:vhSt['verhaal:live'] -eq '' -and $script:vhSt['verhaal:vooraf'] -eq '') 'verhaal uitgezet: geen melding meer'
    "== Verhaal vooraf: geen internet, of al live"
    [void](Vh-Cfg $true); Remove-Item -LiteralPath (Verhaal-StandPad $vhCfg) -Force
    [void](Verhaal-Start $vhFfmpeg @('-loglevel', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc2=s=900x1600', '-frames:v', '1', (Join-Path $vhFoto 'net.jpg')) $vhMap 120)
    $script:vhSt = @{}; $script:vhN = 0; $vhDag = [datetime]'2027-01-11'
    $vhNet = @{ Kanaal = 'x_y_z'; Plaats = { param($m) $script:vhN++; 'FOUT|geen verbinding met Instagram: nep' }; Stuur = { throw 'mag niet' }; IsLive = { $null } }
    $r = Verhaal-Ronde @vhBasis @vhNet -Nu $vhDag.AddHours(20)
    $vs = Verhaal-LeesStand $vhCfg
    Check ($r -match 'elke 10 minuten opnieuw' -and $vs.vooraf -eq '' -and $vs.voorafGeplaatst -eq '' -and @($vs.fotos).Count -eq 0 -and -not $script:vhSt['verhaal:vooraf']) "geen internet: later opnieuw, foto telt niet als gebruikt, nog geen storing ($r)"
    [void](Verhaal-Ronde @vhBasis @vhNet -Nu $vhDag.AddHours(20).AddMinutes(9)); Check ($script:vhN -eq 1) 'geen internet: niet elke minuut opnieuw'
    [void](Verhaal-Ronde @vhBasis @vhNet -Nu $vhDag.AddHours(20).AddMinutes(10)); [void](Verhaal-Ronde @vhBasis @vhNet -Nu $vhDag.AddHours(20).AddMinutes(20))
    Check ($script:vhN -eq 3 -and $script:vhSt['verhaal:vooraf'] -match 'geen verbinding met Instagram.*elke 10 minuten') 'na 3 keer staat het in Kliplab'
    $script:vhOk = 0
    $r = Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -Plaats { param($m) $script:vhOk++; 'OK|1' } -IsLive { $null } -Nu $vhDag.AddHours(20).AddMinutes(30)
    [void](Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -Plaats { param($m) $script:vhOk++; 'OK|1' } -IsLive { $null } -Nu $vhDag.AddHours(20).AddMinutes(45))
    $vs = Verhaal-LeesStand $vhCfg
    Check ($r -match 'staat op Instagram' -and $script:vhOk -eq 1 -and $vs.voorafPogingen -eq 0 -and $vs.voorafWacht -eq '' -and $script:vhSt['verhaal:vooraf'] -eq '') "internet terug: een keer geplaatst, melding weg ($r)"
    $script:vhN = 0; $vhNet.Stuur = { $false }
    $r = Verhaal-Ronde @vhBasis @vhNet -Nu $vhDag.AddDays(1).AddHours(20).AddMinutes(50)
    Check ($script:vhN -eq 1 -and $r -match 'lukte niet: geen verbinding.*plaatje staat in' -and (Verhaal-LeesStand $vhCfg).vooraf -eq '2027-01-12 21:00') "vlak voor de start: geen nieuwe poging meer, wel een melding ($r)"
    # Al live: geen "Vanavond live" meer. De live-melding zelf komt gewoon.
    $vhLiveNu = { [pscustomobject]@{ Live = $true; Gestart = '2027-01-13T18:30:00Z' } }; $script:vhStuurN = 0
    $r = Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -Plaats { throw 'mag niet' } -IsLive $vhLiveNu -Nu $vhDag.AddDays(2).AddHours(20)
    Check ($r -match 'je bent al live' -and (Verhaal-LeesStand $vhCfg).vooraf -eq '2027-01-13 21:00') "al live voor de starttijd: geen verhaal vooraf ($r)"
    $r = Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -Plaats { throw 'mag niet' } -Stuur { $script:vhStuurN++; $true } -IsLive $vhLiveNu -Opname $true -Nu $vhDag.AddDays(2).AddHours(20).AddMinutes(1)
    Check ($r -match 'Je bent live' -and $script:vhStuurN -eq 1) "al live: het live-verhaal komt wel ($r)"
    # Vroeger op de dag live (een andere stream): wachten, en daarna gewoon plaatsen.
    $vq = Verhaal-Lees $vhCfg; $vq.MinutenVooraf = 600; Verhaal-Bewaar $vhCfg $vq
    $r = Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -Plaats { throw 'mag niet' } -IsLive $vhLiveNu -Nu $vhDag.AddDays(3).AddHours(14)
    Check ($r -eq '' -and (Verhaal-LeesStand $vhCfg).vooraf -eq '2027-01-13 21:00') 'eerder op de dag live: het verhaal wacht'
    $r = Verhaal-Ronde @vhBasis -Kanaal 'x_y_z' -Plaats { param($m) 'OK|1' } -IsLive { [pscustomobject]@{ Live = $false; Gestart = '' } } -Nu $vhDag.AddDays(3).AddHours(16)
    Check ($r -match 'staat op Instagram') "daarna niet meer live: het verhaal komt er gewoon op ($r)"
    $vs = Verhaal-LeesStand $vhCfg; $vs.voorafWacht = '2027-01-20 20:00'
    Check (-not (Verhaal-MoetWachten $vs ([datetime]'2027-01-15 12:00')) -and (Verhaal-MoetWachten $vs ([datetime]'2027-01-20 19:55'))) 'klok teruggezet: niet dagen blijven wachten'
    [void](Vh-Cfg $true); Remove-Item -LiteralPath (Join-Path $vhFoto 'net.jpg') -Force
    # Opruimen raakt alleen wat Kliplab zelf maakte.
    $vhOud = Join-Path $vhKlaar 'verhaal-live-20261201-2100.jpg'; $vhEigenBestand = Join-Path $vhKlaar 'mijn vakantie.jpg'
    foreach ($f in $vhOud, $vhEigenBestand) { [IO.File]::WriteAllText($f, 'x'); (Get-Item -LiteralPath $f).LastWriteTime = [datetime]'2026-12-01' }
    Verhaal-Opruimen $vhKlaar ([datetime]'2026-12-30')
    Check (-not (Test-Path -LiteralPath $vhOud) -and (Test-Path -LiteralPath $vhEigenBestand)) 'opruimen: oude verhalen van Kliplab weg, andere bestanden blijven'
}

"== Verhaal op Instagram zetten (nagebootst)"
$vhMp4 = Join-Path $vhMap 'verhaal.mp4'; [IO.File]::WriteAllText($vhMp4, 'x')
function Test-InstaGekoppeld { $false }
Check ((Send-InstaVerhaal $vhMp4 0) -match '^FOUT\|Instagram is niet gekoppeld') 'niet gekoppeld: duidelijke melding, er gaat niets naar Instagram'
function Test-InstaGekoppeld { $true }
function Get-InstaToken { 'nep-token' }
function Get-Koppeling([string]$path) { [pscustomobject]@{ IgId = '1784'; Soort = 'unified' } }
$script:vhIg = New-Object System.Collections.Generic.List[string]
function Send-InstaBestand([string]$uri, [string]$token, [string]$path) { $script:vhIg.Add('upload ' + $uri + ' ' + (Split-Path $path -Leaf)) }
function Invoke-RestMethod { param($Uri, $Method, $Body, $ContentType, $TimeoutSec)
    if ($Uri -match '/1784/media$') { $script:vhIg.Add('container ' + [Text.Encoding]::UTF8.GetString([byte[]]$Body)); return [pscustomobject]@{ id = '555'; uri = 'https://rupload.example/555' } }
    if ($Uri -match '/555$') { $script:vhIg.Add('status'); return [pscustomobject]@{ status_code = 'FINISHED' } }
    if ($Uri -match '/1784/media_publish$') { $script:vhIg.Add('publiceer ' + [string]$Body.creation_id); return [pscustomobject]@{ id = '9001' } }
    throw ('onverwacht: ' + $Uri)
}
$vhUit = Send-InstaVerhaal $vhMp4 0
Check ($vhUit -eq 'OK|9001' -and $script:vhIg.Count -eq 4 -and $script:vhIg[0] -match 'media_type=STORIES&upload_type=resumable' -and $script:vhIg[0] -notmatch 'caption' -and $script:vhIg[1] -eq 'upload https://rupload.example/555 verhaal.mp4' -and $script:vhIg[3] -eq 'publiceer 555') "als verhaal geplaatst: aanmaken, uploaden, wachten, plaatsen ($vhUit)"
$vhUitslag = Invoke-VerhaalPost $vhMp4
Check ($vhUitslag -eq 'OK|9001' -and ([IO.File]::ReadAllText($vhMp4 + '.uitslag.txt')) -eq 'OK|9001') 'de uitslag staat naast het filmpje (voor de clip-hulp)'
# Geen internet bij het aanmaken: dat is iets anders dan een weigering, want dan is er zeker niets geplaatst.
$vhIrm = ${function:Invoke-RestMethod}
function Invoke-RestMethod { param($Uri, $Method, $Body, $ContentType, $TimeoutSec) throw (New-Object System.Net.WebException 'De externe naam kan niet worden omgezet') }
Check ((Send-InstaVerhaal $vhMp4 0) -like ('FOUT|' + $VerhaalGeenNet + '*')) 'geen internet: herkenbaar, zodat Kliplab het opnieuw probeert'
function Invoke-RestMethod { param($Uri, $Method, $Body, $ContentType, $TimeoutSec) throw '(#10) Application does not have permission for this action' }
Check ((Send-InstaVerhaal $vhMp4 0) -match '^FOUT\|verhaal aanmaken: ') 'weigering van Instagram: geen nieuwe pogingen'
Set-Item function:Invoke-RestMethod $vhIrm
# Geen antwoord bij het plaatsen: eerst nakijken of het er al staat.
$script:vhStaat = 'PUBLISHED'; $script:vhPub = $false
function Invoke-RestMethod { param($Uri, $Method, $Body, $ContentType, $TimeoutSec)
    if ($Uri -match '/1784/media$') { $script:vhPub = $false; return [pscustomobject]@{ id = '555'; uri = 'https://rupload.example/555' } }
    if ($Uri -match '/555$') { return [pscustomobject]@{ status_code = $(if ($script:vhPub) { $script:vhStaat } else { 'FINISHED' }) } }
    $script:vhPub = $true; throw 'De time-out is verstreken'
}
Check ((Send-InstaVerhaal $vhMp4 0) -eq 'OK|555') 'geen antwoord maar het verhaal staat er: telt als geplaatst'
$script:vhStaat = 'FINISHED'
Check ((Send-InstaVerhaal $vhMp4 0) -match '^FOUT\|plaatsen: ') 'geen antwoord en het staat er niet: mislukt'
function Invoke-RestMethod { param($Uri, $Method, $Body, $ContentType, $TimeoutSec) throw 'The user is not an Instagram Business account' }
$vhUit = Send-InstaVerhaal $vhMp4 0
Check ($vhUit -match '^FOUT\|verhaal aanmaken: ' -and $vhUit -match 'zakelijk account' -and $vhUit -notmatch "[\r\n]") "geen zakelijk account: uitleg erbij ($vhUit)"
Check ((Send-InstaVerhaal (Join-Path $vhMap 'weg.mp4') 0) -match '^FOUT\|het filmpje bestaat niet meer') 'filmpje weg: geen poging'
Remove-Item function:Invoke-RestMethod
Remove-Item -LiteralPath $vhMap -Recurse -Force -ErrorAction SilentlyContinue

""
if ($script:fails) { "MISLUKT: $script:fails test(s)"; exit 1 } else { 'ALLE TESTS GESLAAGD'; exit 0 }
