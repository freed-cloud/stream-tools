# De best bekeken clips naar TikTok, met een klik per clip (kaart "Beste clip voor TikTok" op Overzicht).
# Kliplab houdt per clip de weergaven op Instagram en YouTube bij (cijfers.json, per kanaal) en zet je best bekeken Reels
# bovenaan. Kiezen kan ook in de telefoonapp (zie Sync-TikTokTelefoon onderaan). TikTok verbiedt posten zonder dat jij het ziet, dus er gaat nooit iets vanzelf: jij klikt,
# Kliplab stuurt de video naar je TikTok-inbox en jij rondt hem af in de TikTok-app.
$TikTokInboxMax = 5      # TikTok: hoogstens 5 video's per 24 uur die nog niet afgemaakt zijn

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
        if (-not (Test-NaarTikTok $c) -or $c.Afgekeurd -or $c.Prive -or -not $c.Mp4) { continue }
        if ((Get-State $c.Key).ttNee) { continue }
        $v = $cij.PSObject.Properties[[string]$c.Key]
        $yt = 0; $ig = 0; if ($v) { $yt = [int]$v.Value.yt; $ig = [int]$v.Value.ig }
        if ($c.Test) { $ig = [math]::Max($ig, [int]$c.TestViews) }
        $uit.Add([pscustomobject]@{ Clip = $c; Yt = $yt; Ig = $ig; IgKeer = $ig / $midIg; Score = [int]$c.Score })
    }
    return @($uit.ToArray() | Sort-Object @{ Expression = 'Ig'; Descending = $true }, @{ Expression = 'Yt'; Descending = $true }, @{ Expression = 'Score'; Descending = $true }, @{ Expression = { Get-SortKey $_.Clip }; Descending = $true })
}
function Get-TikTokBesteTekst($b) {
    $d = @()
    if ($b.Ig -gt 0) { $d += ('{0} keer bekeken op Instagram' -f $b.Ig) }
    if ($b.Yt -gt 0) { $d += ('{0} keer bekeken op YouTube' -f $b.Yt) }
    if (-not $d.Count) { return 'Nog geen weergaven bekend; gekozen op viraal-score.' }
    return ($d -join ', ') + '.'
}
# Deze clip niet op TikTok: niet meer voorstellen. Hij blijft staan, zelf posten kan altijd.
function Set-TikTokNee($c, [bool]$nee = $true) { Reload-State; Set-Prop (Get-State $c.Key) 'ttNee' $nee; Save-Status }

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
function Update-TikTokInbox {
    if (-not (Test-TikTokGekoppeld)) { return 0 }
    Reload-State
    $open = @($script:Done.Keys | Where-Object { [string]$script:Done[$_].ttId -and -not $script:Done[$_].tiktok })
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
function Send-TikTokInboxStil($c, [scriptblock]$Wachten = $null) {
    Reload-State
    if ((Get-TikTokInboxTel) -ge $TikTokInboxMax) { return @{ Ok = $false; Tekst = (Get-TikTokUitleg 'spam_risk_too_many_pending_share') } }
    try { $token = Get-TikTokToken } catch { return @{ Ok = $false; Tekst = $_.Exception.Message } }
    $tt = Get-TikTokTekst $c
    if ($tt -and $script:HasGui) { try { Set-Clipboard -Value $tt } catch { } }
    Write-Log ('TikTok: naar inbox ' + (Split-Path $c.Mp4 -Leaf))
    $out = Invoke-TikTokUpload $token $c.Mp4 $Wachten
    if ($out -match '^(OK|ONZEKER)\|(.+)$') { Set-TikTokBezig $c.Key $Matches[2]; $c.TikTokInbox = $true }
    if ($out -like 'ONZEKER|*') {
        Write-Log 'TikTok: verstuurd, maar geen antwoord gekregen.'
        return @{ Ok = $false; Tekst = 'Verstuurd, maar TikTok gaf geen antwoord. Kijk in de TikTok-app of de melding er staat. Kliplab kijkt het later zelf na.' }
    }
    if ($out -like 'OK|*') {
        Write-Log 'TikTok: video staat in de inbox.'
        $tel = Send-PhoneTikTok $c.Title $tt
        return @{ Ok = $true; Tekst = 'Staat in je TikTok-inbox. Open TikTok op je telefoon, tik op de melding en post.' + $(if ($tel) { ' De tekst staat in de melding van Kliplab.' } else { ' De tekst staat op je klembord.' }) }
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
    $c = $b.Clip
    return (Telefoon-KorteInfo ([ordered]@{
        doel = 'tiktok'; plek = $plek; titel = [string]$c.Title; tekst = [string](Get-TikTokTekst $c); game = [string]$c.Game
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
function Invoke-TikTokTelKeuze($c) {
    if (-not $c -or -not $c.Mp4) { return @{ Status = 'afgekeurd'; Uitleg = 'De video staat niet meer op je pc.' } }
    if ($c.TikTok) { return @{ Status = 'gepost'; Uitleg = 'Staat al op TikTok.' } }
    $inbox = 'Staat in je TikTok-inbox. Kopieer de tekst, tik in TikTok op de melding en post.'
    if ($c.TikTokInbox) { return @{ Status = 'gepost'; Uitleg = $inbox } }
    if ($c.Afgekeurd -or $c.Prive) { return @{ Status = 'keuren'; Uitleg = 'Niet verstuurd: deze clip is afgekeurd of er zit iets van je privélijst in. Kijk in Kliplab op je pc.' } }
    if (-not (Test-TikTokKlaar)) { return @{ Status = 'keuren'; Uitleg = 'TikTok is nog niet gekoppeld. Klik in Kliplab op je pc op TikTok koppelen (Overzicht) en kies deze clip dan nog een keer.' } }
    Reload-State
    if ((Get-TikTokInboxTel) -ge $TikTokInboxMax) { return @{ Status = 'goed'; Uitleg = 'Er staan al 5 video''s in je TikTok-inbox en meer mag niet van TikTok. Maak er een af, dan stuurt Kliplab deze binnen een uur.' } }
    $r = Send-TikTokInboxStil $c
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
    if (-not $sessie -or -not (Test-Centraal 'telefoon_tiktok')) { return '' }   # niet ingelogd, of een server van voor 1.31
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
        if (-not $t.Clips.PSObject.Properties[$key]) { Set-Prop $t.Clips $key ([pscustomobject]@{ Nr = 0; Status = 'keuren'; Info = ''; Sinds = '' }) }
        Set-Prop $t.Clips.$key 'Nr' ([int]$o.nr)
        $c = $clips[$key]
        switch ([string]$o.opdracht) {
            'goed' { $u = Invoke-TikTokTelKeuze $c }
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
        $u = Invoke-TikTokTelKeuze $clips[$p.Name]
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
    if (-not $aan) { if (-not @($t.Clips.PSObject.Properties).Count) { Remove-Item -LiteralPath $pad -Force -ErrorAction SilentlyContinue }; return ($log -join '; ') }

    # 4. Nieuwe kandidaten sturen; bij de rest alleen de weergaven en de volgorde bijwerken
    $ff = Find-Ffmpeg; $plek = 0; $nieuw = 0
    foreach ($b in $beste) {
        $plek++; $key = [string]$b.Clip.Key; $naam = Get-TikTokTelNaam $key
        $info = Get-TikTokTelInfo $b $plek; $merk = ([pscustomobject]$info | ConvertTo-Json -Compress -Depth 4)
        $p = $t.Clips.PSObject.Properties[$key]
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
            if (-not (Telefoon-Voorvertoning $ff $b.Clip.Mp4 $tmp)) { $log.Add('voorvertoning maken lukte niet: ' + $key); continue }
            $u = Telefoon-Api $KliplabServer 'PUT' ('/telefoon/clip?naam=' + [Uri]::EscapeDataString($naam)) $null $sessie $tmp @{ 'x-kliplab-info' = (ConvertTo-Base64UrlTekst $merk) }
            if (-not $u.Ok) { $log.Add('naar je telefoon sturen: ' + (Telefoon-Fouttekst $u)); if ($u.Status -in 0, 401, 409, 503 -or $u.Status -ge 500) { break }; continue }
            Set-Prop $t.Clips $key ([pscustomobject]@{ Nr = 0; Status = 'keuren'; Info = $merk; Sinds = '' }); Save-Json $pad $t; $nieuw++
        } finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    }
    if ($nieuw) { $log.Add([string]$nieuw + $(if ($nieuw -eq 1) { ' clip' } else { ' clips' }) + ' op je telefoon gezet om te kiezen') }
    if ($log.Count) { return ('TikTok kiezen op je telefoon: ' + ($log -join '; ') + '.') }
    return ''
}
