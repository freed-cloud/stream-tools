# De best bekeken clips naar TikTok, met een klik per clip (kaart "Beste clip voor TikTok" op Overzicht).
# Kliplab houdt per clip de weergaven op Instagram en YouTube bij (cijfers.json, per kanaal) en zet je best bekeken Reels
# bovenaan. Kiezen kan ook in de telefoonapp (zie Sync-TikTokTelefoon onderaan). TikTok verbiedt posten zonder dat jij het ziet, dus er gaat nooit iets vanzelf: jij klikt,
# Kliplab stuurt de video naar je TikTok-inbox en jij rondt hem af in de TikTok-app.
$TikTokInboxMax = 5      # TikTok: hoogstens 5 video's per 24 uur die nog niet afgemaakt zijn
$TikTokInboxDagen = 7    # daarna komt een clip die je niet hebt afgemaakt terug in de lijst

# ---------- weergaven bewaren
function Get-CijferFile { return (Join-Path $script:AppDir 'cijfers.json') }
function Get-Cijfers {
    $c = Load-Json (Get-CijferFile) $null
    if (-not $c -or -not $c.clips) { return [pscustomobject]@{ datum = ''; clips = [pscustomobject]@{} } }
    return $c
}
# Nieuwe cijfers erbij. Een platform dat nu niets teruggaf (0) houdt zijn vorige getal: weergaven worden niet minder.
function Save-Cijfers($rows) {
    $rows = @(@($rows) | Where-Object { $_ -and $_.Key })
    if (-not $rows.Count) { return }
    $c = Get-Cijfers
    foreach ($r in $rows) {
        $oud = $c.clips.PSObject.Properties[[string]$r.Key]
        $yt = [int]$r.Views; $ig = [int]$r.IgViews
        if ($oud) { $yt = [math]::Max($yt, [int]$oud.Value.yt); $ig = [math]::Max($ig, [int]$oud.Value.ig) }
        Set-Prop $c.clips ([string]$r.Key) ([pscustomobject]@{ yt = $yt; ig = $ig })
    }
    Set-Prop $c 'datum' (Get-Date).ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)
    Save-Json (Get-CijferFile) $c
}
# Elke dag verse weergaven (bij automatisch posten), zodat een clip die nu loopt niet een week hoeft te wachten.
function Update-CijfersDagelijks([datetime]$nu = (Get-Date)) {
    $d = [datetime]::MinValue
    if ([datetime]::TryParseExact([string](Get-Cijfers).datum, 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d) -and ($nu - $d).TotalHours -lt 20) { return }
    [void]@(Get-YouTubeStats)
}

# ---------- welke clip is de beste?
# Staat deze clip nog in je TikTok-inbox? Na een week niet afgemaakt (weggeveegd, vergeten, of gestuurd met een oude
# koppeling waarvan TikTok niets meer zegt), dan stelt Kliplab hem weer voor. Anders was hij stil uit de lijst verdwenen.
function Test-InTikTokInbox($s, [datetime]$nu = (Get-Date)) {
    if ($s.tiktok -or -not [string]$s.ttId) { return $false }
    $d = [datetime]::MinValue
    [void][datetime]::TryParseExact([string]$s.ttTijd, 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d)
    return (($nu - $d).TotalDays -lt $TikTokInboxDagen)
}
# Een clip die nog naar TikTok moet: staat al op YouTube of haalde de test op Instagram (dan hoort hij bij je beste Reels), niet op TikTok en niet in de TikTok-inbox.
function Test-NaarTikTok($c) { return [bool](($c.Gepost -or $c.Test -eq 'goed') -and -not $c.TikTok -and -not $c.TikTokInbox -and $c.YouTubeId -ne 'al eerder gepost') }
# Instagram bepaalt: de meest bekeken Reels eerst. Clips zonder cijfers van Instagram komen daarna, op weergaven op
# YouTube. IgKeer = hoeveel keer je middelste Reel (2 = twee keer zo goed bekeken).
function Get-TikTokBeste($all) {
    $cij = (Get-Cijfers).clips
    $alle = @($cij.PSObject.Properties | ForEach-Object { $_.Value })
    $midIg = [math]::Max(1, [double](Get-Middelste @($alle | Where-Object { [int]$_.ig -gt 0 } | ForEach-Object { [int]$_.ig })))
    $uit = New-Object System.Collections.Generic.List[object]
    foreach ($c in @($all)) {
        # Ook niet wat je eerst zelf moet horen (Nakijken, of Uitspraak als hij al online stond): TikTok is daar streng op.
        if (-not (Test-NaarTikTok $c) -or $c.Afgekeurd -or $c.Prive -or $c.Nakijken -or $c.Uitspraak -or -not $c.Mp4) { continue }
        if ((Get-State $c.Key).ttNee) { continue }
        $v = $cij.PSObject.Properties[[string]$c.Key]
        $yt = 0; $ig = 0; if ($v) { $yt = [int]$v.Value.yt; $ig = [int]$v.Value.ig }
        if ($c.Test) { $ig = [math]::Max($ig, [int]$c.TestViews) }
        $uit.Add([pscustomobject]@{ Clip = $c; Yt = $yt; Ig = $ig; Versie = ''; IgKeer = $ig / $midIg; Score = [int]$c.Score })
    }
    return @($uit.ToArray() | Sort-Object @{ Expression = 'Ig'; Descending = $true }, @{ Expression = 'Yt'; Descending = $true }, @{ Expression = 'Score'; Descending = $true }, @{ Expression = { Get-SortKey $_.Clip }; Descending = $true })
}
function Get-TikTokBesteTekst($b) {
    $d = @()
    if ($b.Ig -gt 0) { $d += ('{0} keer bekeken op Instagram' -f $b.Ig) }
    if ($b.Yt -gt 0) { $d += ('{0} keer bekeken op YouTube' -f $b.Yt) }
    $t = $(if ($d.Count) { ($d -join ', ') + '.' } else { 'Nog geen weergaven bekend; gekozen op viraal-score.' })
    if ($b.Ig -le 0 -and (Get-InstaMeetTekst)) { $t += ' Weergaven van Instagram ontbreken: koppel Instagram opnieuw.' }
    $s = $(if ($b.Clip) { Get-State $b.Clip.Key } else { $null })
    if ($s -and [string]$s.ttId -and -not $s.tiktok) { $t += (' Al eerder naar TikTok gestuurd{0}, maar niet afgemaakt. Staat hij er toch op? Klik dan op Overslaan.' -f $(if ([string]$s.ttTijd) { ' (' + ([string]$s.ttTijd).Split(' ')[0] + ')' } else { '' })) }
    return $t
}
# Deze clip niet op TikTok: niet meer voorstellen. Hij blijft staan, zelf posten kan altijd.
function Set-TikTokNee($c, [bool]$nee = $true) { Reload-State; Set-Prop (Get-State $c.Key) 'ttNee' $nee; Save-Status }

# ---------- een eigen versie voor TikTok
# Elke clip krijgt voor TikTok een nieuwe hooktekst en een nieuwe titel; het moment zelf en de stijl blijven, want die deden
# het goed. Kliplab legt een briefje neer (Hulp\tiktok\maken), maak-staand.ps1 maakt de versie. Bestanden in Hulp\tiktok:
#   <clip> - tiktok.mp4, - tekst.txt, - info.json, - gezegd.txt   de versie      <clip> - niet.txt   kon niet gemaakt worden
function Get-TikTokMap { return (Join-Path (Join-Path (Split-Path (Get-KnipMap) -Parent) 'Hulp') 'tiktok') }
# De versie van deze clip: Stand 'klaar' (met Mp4, Titel, Tekst, Hook), 'bezig', 'geen' (de gewone clip gaat) of '' (nog niet gevraagd).
function Get-TikTokVersie($c) {
    $uit = [pscustomobject]@{ Stand = 'geen'; Mp4 = ''; Titel = ''; Tekst = ''; Hook = ''; Reden = '' }
    $naam = Get-OriginalName ([string]$c.Key)
    # Reclame en eigen video's: daar schrijf je de tekst zelf, dus daar blijft Kliplab af.
    if ($script:KanaalSlug -or $c.Reclame -or -not (Is-Clipnaam $naam)) { return $uit }
    $map = Get-TikTokMap; $basis = Join-Path $map $naam
    $brief = Get-Item -LiteralPath (Join-Path (Join-Path $map 'maken') ($naam + '.txt')) -ErrorAction SilentlyContinue
    # Na een dag nog niet gemaakt (het maken staat stil): dan niet langer wachten.
    if ($brief) { if (((Get-Date) - $brief.LastWriteTime).TotalHours -lt 24) { $uit.Stand = 'bezig' }; return $uit }
    if (-not (Test-Path -LiteralPath ($basis + ' - tiktok.mp4'))) { if (-not (Test-Path -LiteralPath ($basis + ' - niet.txt'))) { $uit.Stand = '' }; return $uit }
    $tekst = [string](Read-Text ($basis + ' - tekst.txt'))
    if (-not $tekst) { return $uit }
    $titel = Get-TitleFromText $tekst ([string]$c.Game)
    $info = Load-Json ($basis + ' - info.json') $null; $hook = $(if ($info) { [string]$info.hook } else { '' })
    # Je privelijst geldt ook hier: de nieuwe teksten en wat er in deze versie gezegd wordt.
    $lijst = Prive-Lees $script:TelefoonMap
    if ($lijst.Aan) {
        $gezegd = Read-Text ($basis + ' - gezegd.txt')
        if ($null -eq $gezegd -or @(Prive-Zoek $lijst (@($gezegd, $tekst, $hook) -join "`n")).Count) { return $uit }
    }
    $uit.Stand = 'klaar'; $uit.Mp4 = $basis + ' - tiktok.mp4'; $uit.Titel = $titel; $uit.Tekst = $tekst; $uit.Hook = $hook
    return $uit
}
# Vraag de clip-hulp om een TikTok-versie. In het briefje staat de titel die er al was, zodat die niet terugkomt.
function Request-TikTokVersie($c) {
    $maken = Join-Path (Get-TikTokMap) 'maken'
    New-Item -ItemType Directory -Force -Path $maken | Out-Null
    [IO.File]::WriteAllText((Join-Path $maken ((Get-OriginalName ([string]$c.Key)) + '.txt')), [string]$c.Title, (New-Object System.Text.UTF8Encoding($false)))
}
# De clip zoals hij naar TikTok gaat: een kopie met de video, titel en tekst van de TikTok-versie, anders de clip zelf.
function Use-TikTokVersie($c) {
    $v = Get-TikTokVersie $c
    if ($v.Stand -ne 'klaar') { return $c }
    $k = $c.PSObject.Copy(); $k.Mp4 = $v.Mp4; $k.Title = $v.Titel; $k.Text = $v.Tekst; $k.Hook = $v.Hook
    return $k
}
# Staat een clip op TikTok, dan is de losse versie niet meer nodig (de clip zelf staat in Gepost).
function Clear-TikTokVersies {
    foreach ($f in @(Get-ChildItem -LiteralPath (Get-TikTokMap) -File -ErrorAction SilentlyContinue)) {
        $key = Get-MomentKey $f.Name
        if ($key -and $script:Done[$key] -and $script:Done[$key].tiktok) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue }
    }
}

# ---------- koppeling
# Kan er nu met een klik iets naar TikTok? Een oude koppeling met een eigen, niet goedgekeurde TikTok-app kan alleen
# prive posten; is de goedgekeurde Kliplab-app er, dan moet die koppeling een keer opnieuw.
function Test-TikTokKlaar {
    if (-not (Test-TikTokGekoppeld)) { return $false }
    $k = Get-Koppeling $TikTokFile
    return [bool]($k.Centraal -or $k.Goedgekeurd)
}

# ---------- versturen en nakijken
# Hoeveel video's staan er van de afgelopen 24 uur nog in de TikTok-inbox?
function Get-TikTokInboxTel([datetime]$nu = (Get-Date)) {
    $n = 0
    foreach ($s in @($script:Done.Values)) {
        if ($s.tiktok -or -not [string]$s.ttId) { continue }
        $d = [datetime]::MinValue
        if ([datetime]::TryParseExact([string]$s.ttTijd, 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d) -and ($nu - $d).TotalHours -lt 24) { $n++ }
    }
    return $n
}
# Heb je clips uit de inbox intussen op TikTok gezet? TikTok meldt dat zelf, dus afvinken hoeft niet meer.
# -Recent: alleen wat meetelt voor de limiet van 24 uur (snel, voor vlak voor het versturen).
function Update-TikTokInbox([switch]$Recent) {
    if (-not (Test-TikTokGekoppeld)) { return 0 }
    Reload-State
    $open = @($script:Done.Keys | Where-Object { [string]$script:Done[$_].ttId -and -not $script:Done[$_].tiktok -and (-not $Recent -or (Test-InTikTokInbox $script:Done[$_] (Get-Date).AddDays($TikTokInboxDagen - 1))) })
    $n = 0; $klaar = @{}
    foreach ($k in $open) {
        $c = [pscustomobject]@{ Key = $k; Title = $k; TikTok = $false }
        if ((Get-TikTokVorige $c) -eq 'gepost') { $n++; $klaar[$k] = $true }
    }
    if ($n) {
        foreach ($c in @(Get-AllClips | Where-Object { $klaar.ContainsKey([string]$_.Key) -and $_.Gepost -and $_.TikTok })) {
            try { Move-ToGepost $c } catch { Write-Log ('Verplaatsen naar Gepost lukte niet: ' + $_.Exception.Message) }
        }
    }
    return $n
}
# Stuurt een clip naar de TikTok-inbox. Zonder vragen vooraf: de klik op de knop is je akkoord.
# Geeft @{ Ok; Tekst } terug. $Wachten wordt steeds aangeroepen tijdens het uploaden (om het venster te laten leven).
# Is er een TikTok-versie, dan gaat die. Met -Gewoon de clip zoals hij is.
function Send-TikTokInboxStil($c, [scriptblock]$Wachten = $null, [switch]$Gewoon) {
    Reload-State
    # Al eens gestuurd? Eerst nakijken, anders staat hij er dubbel op.
    if ([string](Get-State $c.Key).ttId -and (Get-TikTokVorige $c) -eq 'gepost') { return @{ Ok = $true; Tekst = 'Deze clip stond al op TikTok. Kliplab heeft hem nu afgevinkt.' } }
    # Vol? Eerst vragen wat je intussen hebt afgemaakt: Kliplab kijkt dat anders hooguit elk uur na.
    if ((Get-TikTokInboxTel) -ge $TikTokInboxMax) { [void](Update-TikTokInbox -Recent); Reload-State }
    $v = $(if ($Gewoon) { $c } else { Use-TikTokVersie $c })
    if ((Get-TikTokInboxTel) -ge $TikTokInboxMax) { return @{ Ok = $false; Tekst = (Get-TikTokUitleg 'spam_risk_too_many_pending_share') } }
    try { $token = Get-TikTokToken } catch { return @{ Ok = $false; Tekst = $_.Exception.Message } }
    $tt = Get-TikTokTekst $v
    $kb = $false; if ($tt -and $script:HasGui) { $kb = Zet-Klembord $tt }
    Write-Log ('TikTok: naar inbox ' + (Split-Path $v.Mp4 -Leaf))
    $out = Invoke-TikTokUpload $token $v.Mp4 $Wachten
    if ($out -match '^(OK|ONZEKER)\|(.+)$') { Set-TikTokBezig $c.Key $Matches[2]; $c.TikTokInbox = $true }
    if ($out -like 'ONZEKER|*') {
        Write-Log 'TikTok: verstuurd, maar geen antwoord gekregen.'
        return @{ Ok = $false; Tekst = 'Verstuurd, maar TikTok gaf geen antwoord. Kijk in de TikTok-app of de melding er staat. Kliplab kijkt het later zelf na.' }
    }
    if ($out -like 'OK|*') {
        Write-Log 'TikTok: video staat in de inbox.'
        $tel = Send-PhoneTikTok $v.Title $tt
        return @{ Ok = $true; Tekst = 'Staat in je TikTok-inbox. Open TikTok op je telefoon, tik op de melding en post.' + $(if ($tel) { ' De tekst staat in de melding van Kliplab.' } elseif ($kb) { ' De tekst staat op je klembord.' } else { ' De tekst kopiëren lukte niet; hij staat bij de clip in Kliplab.' }) }
    }
    $f = $out -replace '^FOUT\|', ''; $u = Get-TikTokUitleg $f
    Write-Log ('TikTok: inbox mislukt: ' + $f)
    return @{ Ok = $false; Tekst = 'Naar TikTok sturen lukte niet. ' + $(if ($u) { $u } else { $f }) }
}
function Invoke-TikTokUpload([string]$token, [string]$mp4, [scriptblock]$wachten) {
    $job = Start-Job -ScriptBlock $TikTokJob -ArgumentList $token, $mp4, '{}', 'inbox'
    try {
        while ($job.State -eq 'Running' -or $job.State -eq 'NotStarted') { Start-Sleep -Milliseconds 100; if ($wachten) { & $wachten } }
        return [string](Receive-Job $job | Select-Object -Last 1)
    } finally { Remove-Job $job -Force -ErrorAction SilentlyContinue }
}
# De tekst van de clip als melding op je telefoon, met een knop Tekst kopieren (Android). TikTok neemt bij de inbox geen
# tekst aan, dus zo hoef je hem niet over te typen.
function Get-TikTokMelding([string]$titel, [string]$tekst) {
    return ([ordered]@{
        topic = [string]$script:Cfg.NtfyTopic; title = 'Klaar in TikTok: ' + $titel; message = $tekst; tags = @('clapper')
        actions = @(@{ action = 'copy'; label = 'Tekst kopiëren'; value = $tekst })
    } | ConvertTo-Json -Depth 4 -Compress)
}
function Send-PhoneTikTok([string]$titel, [string]$tekst) {
    if (-not $script:Cfg.NtfyTopic -or -not $script:Cfg.TelefoonIngesteld -or -not $tekst) { return $false }
    $json = Get-TikTokMelding $titel $tekst
    if ($env:CLIPPOSTER_TESTROOT) { $script:PhoneLog += ,('TikTok: ' + $json); return $true }
    try {
        Invoke-RestMethod -TimeoutSec 15 -Method Post -Uri 'https://ntfy.sh/' -Body ([Text.Encoding]::UTF8.GetBytes($json)) -ContentType 'application/json; charset=utf-8' | Out-Null
        return $true
    } catch { Write-Log ('TikTok: melding met de tekst lukte niet: ' + $_.Exception.Message); return $false }
}

# TikTok-clips uitkiezen in de telefoonapp (tabblad TikTok). De pc zet de clips die het op Instagram het best deden daar
# klaar; jij kiest Naar TikTok of Overslaan. Pas na jouw keuze stuurt de pc de clip naar je TikTok-inbox.
# Draait als los proces: de clip-hulp start ClipPoster.ps1 -TikTokTelefoon zodra je iets kiest, en anders elk uur.
#
# Op de server staan ze naast de clips om te keuren, met "TikTok " voor de naam (zie server/src/telefoon.js). Statussen:
#   keuren    jij moet nog kiezen          goed    gekozen, wacht op plek in de TikTok-inbox
#   gepost    staat in je TikTok-inbox     afgekeurd    overgeslagen (blijft een dag staan, voor als je je bedenkt)
# Bestand tiktok-telefoon.json bij de gegevens van het posten: { Clips: { sleutel: { Nr, Status, Info, Sinds } } }
$TikTokTelMax = 10       # zoveel clips om uit te kiezen (de server neemt er hoogstens 20 aan)

function Get-TikTokTelNaam([string]$key) { return ('TikTok ' + $key) }
# Wat de telefoon bij de clip laat zien.
function Get-TikTokTelInfo($b, [int]$plek) {
    $c = $(if ($b.Versie -eq 'tiktok') { Use-TikTokVersie $b.Clip } else { $b.Clip })
    return (Telefoon-KorteInfo ([ordered]@{
        doel = 'tiktok'; plek = $plek; eigen = ($b.Versie -eq 'tiktok'); hook = $(if ($b.Versie -eq 'tiktok') { [string]$c.Hook } else { '' }); titel = [string]$c.Title; tekst = [string](Get-TikTokTekst $c); game = [string]$c.Game
        ig = [int]$b.Ig; yt = [int]$b.Yt; keer = [math]::Round([double]$b.IgKeer, 1)
    }))
}
function Set-TikTokTelStatus($t, [string]$key, [string]$status) {
    $x = $t.Clips.PSObject.Properties[$key]
    if (-not $x) { return }
    Set-Prop $x.Value 'Status' $status
    Set-Prop $x.Value 'Sinds' (Get-Date).ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)
}
# Een gekozen clip versturen. Geeft @{ Status; Uitleg } voor de telefoon.
# $versie: wat je op je telefoon zag ('tiktok' of 'gewoon'), want precies dat gaat naar TikTok.
function Invoke-TikTokTelKeuze($c, [string]$versie = '') {
    if (-not $c -or -not $c.Mp4) { return @{ Status = 'afgekeurd'; Uitleg = 'De video staat niet meer op je pc.' } }
    if ($c.TikTok) { return @{ Status = 'gepost'; Uitleg = 'Staat al op TikTok.' } }
    $inbox = 'Staat in je TikTok-inbox. Kopieer de tekst, tik in TikTok op de melding en post.'
    if ($c.TikTokInbox) { return @{ Status = 'gepost'; Uitleg = $inbox } }
    if ($c.Afgekeurd -or $c.Prive) { return @{ Status = 'keuren'; Uitleg = 'Niet verstuurd: deze clip is afgekeurd of er zit iets van je privélijst in. Kijk in Kliplab op je pc.' } }
    if ($c.Nakijken -or $c.Uitspraak) { return @{ Status = 'keuren'; Uitleg = 'Niet verstuurd: er wordt misschien iets gezegd dat niet online mag. Luister de clip eerst zelf in Kliplab op je pc.' } }
    if (-not (Test-TikTokKlaar)) { return @{ Status = 'keuren'; Uitleg = 'TikTok is nog niet gekoppeld. Klik in Kliplab op je pc op TikTok koppelen (Overzicht) en kies deze clip dan nog een keer.' } }
    Reload-State
    if ((Get-TikTokInboxTel) -ge $TikTokInboxMax) { return @{ Status = 'goed'; Uitleg = 'Er staan al 5 video''s in je TikTok-inbox en meer mag niet van TikTok. Maak er een af, dan stuurt Kliplab deze binnen een uur.' } }
    if ($versie -eq 'tiktok' -and (Get-TikTokVersie $c).Stand -ne 'klaar') { return @{ Status = 'keuren'; Uitleg = 'De versie die je koos is er niet meer. Kijk even naar deze en kies nog een keer.' } }
    $r = Send-TikTokInboxStil $c -Gewoon:($versie -ne 'tiktok')
    if ($r.Ok) { return @{ Status = 'gepost'; Uitleg = $inbox } }
    return @{ Status = $(if ($c.TikTokInbox) { 'gepost' } else { 'keuren' }); Uitleg = [string]$r.Tekst }
}
# De hele ronde. Geeft een korte tekst terug ('' = niets te doen).
function Sync-TikTokTelefoon {
    if ($script:KanaalSlug) { return '' }          # de telefoonapp is er voor het hoofdkanaal
    $cfgMap = $script:TelefoonMap
    $pad = Join-Path $script:AppDir 'tiktok-telefoon.json'
    $aan = [bool](Telefoon-Lees $cfgMap).Aan
    if (-not $aan -and -not (Test-Path -LiteralPath $pad)) { return '' }
    $sessie = Telefoon-Sessie $cfgMap
    if (-not $sessie -or -not (Test-Centraal 'telefoon_tiktok')) { return '' }   # niet ingelogd, of een server van voor 1.32
    # Een ronde tegelijk: anders gaat een clip twee keer naar TikTok.
    $slot = $null
    try { $slot = [IO.File]::Open(($pad + '.slot'), [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) } catch { return '' }
    try { return (Invoke-TikTokTelRonde $pad $aan $sessie) } finally { $slot.Dispose() }
}
function Invoke-TikTokTelRonde([string]$pad, [bool]$aan, [string]$sessie) {
    $t = Load-Json $pad $null
    if (-not $t -or -not $t.Clips) { $t = [pscustomobject]@{ Clips = [pscustomobject]@{} } }
    $log = New-Object System.Collections.Generic.List[string]
    $klaar = { param($key, $u)
        # Eerst hier bewaren, dan pas afmelden: valt de pc uit, dan is je keuze niet kwijt.
        Set-TikTokTelStatus $t $key $u.Status; Save-Json $pad $t
        [void](Telefoon-Api $KliplabServer 'POST' '/telefoon/klaar' @{ naam = (Get-TikTokTelNaam $key); nr = [int]$t.Clips.$key.Nr; status = $u.Status; uitleg = $u.Uitleg } $sessie)
    }
    $clips = @{}; foreach ($c in @(Get-AllClips)) { if (-not $clips.ContainsKey([string]$c.Key)) { $clips[[string]$c.Key] = $c } }

    # 1. Wat je op je telefoon koos
    $r = Telefoon-Api $KliplabServer 'GET' '/telefoon/opdrachten' $null $sessie
    if (-not $r.Ok) { return ('TikTok kiezen op je telefoon: ' + (Telefoon-Fouttekst $r)) }
    $gedaan = @{}
    foreach ($o in @($r.Data.opdrachten)) {
        if (-not $o -or [string]$o.naam -notmatch '^TikTok (.+)$') { continue }
        $key = $Matches[1]; $gedaan[$key] = $true
        if (-not $t.Clips.PSObject.Properties[$key]) { Set-Prop $t.Clips $key ([pscustomobject]@{ Nr = 0; Status = 'keuren'; Info = ''; Sinds = ''; Versie = '' }) }
        Set-Prop $t.Clips.$key 'Nr' ([int]$o.nr)
        $c = $clips[$key]
        switch ([string]$o.opdracht) {
            'goed' { $u = Invoke-TikTokTelKeuze $c ([string]$t.Clips.$key.Versie) }
            'afkeuren' {
                if ($c -and ($c.TikTok -or $c.TikTokInbox)) { $u = @{ Status = 'gepost'; Uitleg = 'Was al naar je TikTok-inbox gestuurd. Wil je hem niet, verwijder hem dan daar.' } }
                else { if ($c) { Set-TikTokNee $c }; $u = @{ Status = 'afgekeurd'; Uitleg = '' } }
            }
            default {
                if ($c -and ($c.TikTok -or $c.TikTokInbox)) { $u = @{ Status = 'gepost'; Uitleg = 'Was al naar je TikTok-inbox gestuurd. Wil je hem niet, verwijder hem dan daar.' } }
                else { if ($c) { Set-TikTokNee $c $false }; $u = @{ Status = 'keuren'; Uitleg = '' } }
            }
        }
        & $klaar $key $u
        $log.Add(@{ gepost = 'naar de TikTok-inbox'; goed = 'wacht op plek in de TikTok-inbox'; afgekeurd = 'overgeslagen'; keuren = 'weer te kiezen' }[$u.Status] + ': ' + $key)
    }
    # 2. Gekozen, maar de TikTok-inbox was vol: is er nu plek?
    foreach ($p in @($t.Clips.PSObject.Properties | Where-Object { [string]$_.Value.Status -eq 'goed' -and -not $gedaan.ContainsKey($_.Name) })) {
        if ((Get-TikTokInboxTel) -ge $TikTokInboxMax) { break }
        $u = Invoke-TikTokTelKeuze $clips[$p.Name] ([string]$p.Value.Versie)
        & $klaar $p.Name $u; $gedaan[$p.Name] = $true
        if ($u.Status -eq 'gepost') { $log.Add('naar de TikTok-inbox: ' + $p.Name) }
    }
    # 3. Afgehandeld of niet meer bij de beste: van de telefoon. De beste clips met weergaven staan klaar om te kiezen.
    $beste = @(); if ($aan) { $beste = @(Get-TikTokBeste @($clips.Values) | Where-Object { ($_.Ig -gt 0 -or $_.Yt -gt 0) -and [string]$_.Clip.Key -match '^[\w .()\-]+$' } | Select-Object -First $TikTokTelMax) }
    $in = @{}; foreach ($b in $beste) { $in[[string]$b.Clip.Key] = $true }
    $weg = @(foreach ($p in @($t.Clips.PSObject.Properties)) {
        $c = $clips[$p.Name]; $st = [string]$p.Value.Status
        $d = [datetime]::MinValue
        [void][datetime]::TryParseExact([string]$p.Value.Sinds, 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d)
        $oud = ((Get-Date) - $d).TotalHours -gt 24
        $houd = switch ($st) { 'gepost' { [bool]($c -and -not $c.TikTok -and ($c.TikTokInbox -or -not $oud)) } 'afgekeurd' { -not $oud } 'goed' { [bool]$c } default { $in.ContainsKey($p.Name) } }
        if (-not $aan -or -not $houd) { $p.Name }
    })
    if ($weg.Count) {
        $w = Telefoon-Api $KliplabServer 'POST' '/telefoon/weg' @{ namen = @($weg | ForEach-Object { Get-TikTokTelNaam $_ }) } $sessie
        if ($w.Ok) { foreach ($k in $weg) { $t.Clips.PSObject.Properties.Remove($k) }; Save-Json $pad $t }
    }
    if (-not $aan) { Stop-TikTokMoment $t; if (-not @($t.Clips.PSObject.Properties).Count) { Remove-Item -LiteralPath $pad -Force -ErrorAction SilentlyContinue }; return ($log -join '; ') }

    # 4. Nieuwe kandidaten sturen; bij de rest alleen de weergaven en de volgorde bijwerken
    $ff = Find-Ffmpeg; $plek = 0; $nieuw = 0; $gevraagd = 0
    foreach ($b in $beste) {
        $plek++; $key = [string]$b.Clip.Key; $naam = Get-TikTokTelNaam $key
        # Eerst een versie voor TikTok laten maken; tot die er is staat de clip nog niet op je telefoon.
        $v = Get-TikTokVersie $b.Clip
        if ($v.Stand -eq '') { Request-TikTokVersie $b.Clip; $v.Stand = 'bezig'; $gevraagd++ }
        if ($v.Stand -eq 'bezig') { continue }
        $b.Versie = $(if ($v.Stand -eq 'klaar') { 'tiktok' } else { 'gewoon' })
        $info = Get-TikTokTelInfo $b $plek; $merk = ([pscustomobject]$info | ConvertTo-Json -Compress -Depth 4)
        $p = $t.Clips.PSObject.Properties[$key]
        if ($p -and [string]$p.Value.Versie -ne $b.Versie -and [string]$p.Value.Status -eq 'keuren') { $p = $null }      # andere video: opnieuw sturen
        if ($p) {
            if ([string]$p.Value.Info -eq $merk -or [string]$p.Value.Status -ne 'keuren') { continue }
            $i = Telefoon-Api $KliplabServer 'POST' '/telefoon/info' @{ naam = $naam; info = [pscustomobject]$info } $sessie
            if ($i.Ok) { Set-Prop $p.Value 'Info' $merk; Save-Json $pad $t; continue }
            if ($i.Status -ne 404) { continue }
            $t.Clips.PSObject.Properties.Remove($key)      # de server heeft hem niet meer: opnieuw sturen
        }
        if (-not $ff) { $log.Add('ffmpeg ontbreekt'); break }
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ('kliplab-tiktok-' + [guid]::NewGuid().ToString('N') + '.mp4')
        try {
            if (-not (Telefoon-Voorvertoning $ff $(if ($b.Versie -eq 'tiktok') { $v.Mp4 } else { $b.Clip.Mp4 }) $tmp)) { $log.Add('voorvertoning maken lukte niet: ' + $key); continue }
            $u = Telefoon-Api $KliplabServer 'PUT' ('/telefoon/clip?naam=' + [Uri]::EscapeDataString($naam)) $null $sessie $tmp @{ 'x-kliplab-info' = (ConvertTo-Base64UrlTekst $merk) }
            if (-not $u.Ok) { $log.Add('naar je telefoon sturen: ' + (Telefoon-Fouttekst $u)); if ($u.Status -in 0, 401, 409, 503 -or $u.Status -ge 500) { break }; continue }
            Set-Prop $t.Clips $key ([pscustomobject]@{ Nr = 0; Status = 'keuren'; Info = $merk; Sinds = ''; Versie = $b.Versie }); Save-Json $pad $t; $nieuw++
        } finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    }
    if ($gevraagd) { $log.Add([string]$gevraagd + $(if ($gevraagd -eq 1) { ' TikTok-versie' } else { ' TikTok-versies' }) + ' laten maken (nieuwe hooktekst en titel)') }
    if ($nieuw) { $log.Add([string]$nieuw + $(if ($nieuw -eq 1) { ' clip' } else { ' clips' }) + ' op je telefoon gezet om te kiezen') }
    Clear-TikTokVersies
    try { $m = Update-TikTokMoment $t; Save-Json $pad $t; if ($m) { $log.Add($m) } } catch { $log.Add('melding voor je postmoment: ' + $_.Exception.Message) }
    if ($log.Count) { return ('TikTok kiezen op je telefoon: ' + ($log -join '; ') + '.') }
    return ''
}

# ---------- je vaste postmoment
# Elke dag een melding op je telefoon op het uur waarop je Reels het meest bekeken worden, als er iets klaarstaat voor TikTok.
# De melding wordt vooraf bij ntfy klaargezet (die bewaart hem tot dat moment), dus je pc hoeft dan niet aan te staan.
# Verandert er intussen iets, dan vervangt Kliplab hem; staat er niets meer klaar, dan haalt Kliplab hem weg.
#
# Het uur: per uur waarop je minstens 3 Reels plaatste het middelste aantal weergaven op Instagram. Te weinig Reels: de
# beste posttijd uit je instellingen. (Wanneer je volgers online zijn geeft Instagram pas vanaf 100 volgers.)
function Get-TikTokMoment {
    $cij = (Get-Cijfers).clips; $uren = @{}
    foreach ($p in @($cij.PSObject.Properties)) {
        $s = $script:Done[$p.Name]
        if (-not $s -or [int]$p.Value.ig -le 0) { continue }
        $pd = [string]$s.instaDatum; if (-not $pd) { $pd = [string]$s.datum }
        $d = [datetime]::MinValue
        if (-not [datetime]::TryParseExact($pd, 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d)) { continue }
        if (-not $uren.ContainsKey($d.Hour)) { $uren[$d.Hour] = @() }
        $uren[$d.Hour] += [int]$p.Value.ig
    }
    $best = @($uren.Keys | Where-Object { $uren[$_].Count -ge 3 } | ForEach-Object { [pscustomobject]@{ Uur = [int]$_; Midden = [double](Get-Middelste $uren[$_]) } } | Sort-Object @{ Expression = 'Midden'; Descending = $true }, Uur)
    # Pas kiezen als er iets te vergelijken valt.
    if ($best.Count -ge 2) { return ('{0:D2}:00' -f $best[0].Uur) }
    $bt = Get-BesteTijd
    if ($bt) { return $bt }
    return '19:00'
}
function Get-TikTokMomentTekst([int]$inbox, [int]$kiezen) {
    $d = @()
    if ($inbox) { $d += $(if ($inbox -eq 1) { 'Er staat 1 clip in je TikTok-inbox: tik in TikTok op de melding en post.' } else { ('Er staan {0} clips in je TikTok-inbox: tik in TikTok op de melding en post er een.' -f $inbox) }) }
    elseif ($kiezen) { $d += $(if ($kiezen -eq 1) { 'Er staat 1 clip klaar. Kies hem in de Kliplab-app.' } else { ('Er staan {0} clips klaar. Kies er een in de Kliplab-app.' -f $kiezen) }) }
    return ($d -join ' ')
}
# Naar ntfy. $body: hashtable om (opnieuw) klaar te zetten, of $null om de melding met dit id weg te halen.
function Invoke-TikTokMomentApi([string]$id, $body) {
    if ($env:CLIPPOSTER_TESTROOT) { $script:PhoneLog += ,('Moment ' + $id + ': ' + $(if ($body) { ($body | ConvertTo-Json -Depth 4 -Compress) } else { 'weg' })); return }
    if ($body) { Invoke-RestMethod -TimeoutSec 15 -Method Post -Uri 'https://ntfy.sh/' -Body ([Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json -Depth 4 -Compress))) -ContentType 'application/json; charset=utf-8' | Out-Null }
    else { Invoke-RestMethod -TimeoutSec 15 -Method Delete -Uri ('https://ntfy.sh/' + $script:Cfg.NtfyTopic + '/' + $id) | Out-Null }
}
function Get-TikTokMomentOp($t) {
    $d = [datetime]::MinValue
    if ($t.Moment) { [void][datetime]::TryParseExact([string]$t.Moment.Op, 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d) }
    return $d
}
# Een melding die nog moet komen weghalen.
function Stop-TikTokMoment($t, [datetime]$nu = (Get-Date)) {
    if (-not $t.Moment) { return }
    if ((Get-TikTokMomentOp $t) -gt $nu -and $script:Cfg.NtfyTopic) { try { Invoke-TikTokMomentApi ([string]$t.Moment.Id) $null } catch { return } }
    Set-Prop $t 'Moment' $null
}
# Geeft een regel voor het logboek als er een nieuw moment klaargezet is.
function Update-TikTokMoment($t, [datetime]$nu = (Get-Date)) {
    if (-not $script:Cfg.NtfyTopic -or -not $script:Cfg.TelefoonIngesteld) { return '' }
    $op = Get-TikTokMomentOp $t
    # Komt hij bijna of net aan, dan niets meer veranderen.
    if ([math]::Abs(($op - $nu).TotalMinutes) -lt 2) { return '' }
    $st = @($t.Clips.PSObject.Properties | ForEach-Object { [string]$_.Value.Status })
    $tekst = Get-TikTokMomentTekst (Get-TikTokInboxTel $nu) @($st | Where-Object { $_ -eq 'keuren' }).Count
    if (-not $tekst) { Stop-TikTokMoment $t $nu; return '' }
    $wanneer = $nu.Date + (Get-TijdVanDag (Get-TikTokMoment))
    if ($wanneer -le $nu.AddMinutes(2)) { $wanneer = $wanneer.AddDays(1) }
    $id = 'kliplab-tiktok-' + $wanneer.ToString('yyyyMMdd', [Globalization.CultureInfo]::InvariantCulture)
    $opTekst = $wanneer.ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)
    if ($t.Moment -and [string]$t.Moment.Op -eq $opTekst -and [string]$t.Moment.Tekst -eq $tekst) { return '' }
    # Nog een oude voor een andere dag: weg, anders krijg je er twee.
    if ($t.Moment -and [string]$t.Moment.Id -ne $id) { Stop-TikTokMoment $t $nu; if ($t.Moment) { return '' } }
    $app = $KliplabServer + '/app'
    if (-not $env:CLIPPOSTER_TESTROOT) { try { $u = [string](Invoke-RestMethod -TimeoutSec 8 -Uri ($KliplabServer + '/app/qr')).url; if ($u -match '^https://') { $app = $u } } catch { } }
    Invoke-TikTokMomentApi $id ([ordered]@{
        topic = [string]$script:Cfg.NtfyTopic; title = 'Nu posten op TikTok'; message = $tekst; tags = @('alarm_clock'); click = $app
        delay = [string][DateTimeOffset]::new($wanneer).ToUnixTimeSeconds(); sequence_id = $id
    })
    $nieuw = -not $t.Moment
    Set-Prop $t 'Moment' ([pscustomobject]@{ Id = $id; Op = $opTekst; Tekst = $tekst })
    return $(if ($nieuw) { 'melding voor je postmoment staat klaar voor ' + $opTekst } else { '' })
}
