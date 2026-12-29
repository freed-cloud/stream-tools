# De best bekeken clips naar TikTok, met een klik per clip (kaart "Beste clip voor TikTok" op Overzicht).
# Kliplab houdt per clip de weergaven op YouTube en Instagram bij (cijfers.json, per kanaal) en zet de clips die het daar
# het beste deden bovenaan. TikTok verbiedt posten zonder dat jij het ziet, dus er gaat nooit iets vanzelf: jij klikt,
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
# Een clip die nog naar TikTok moet: staat al ergens anders online, niet op TikTok en niet in de TikTok-inbox.
function Test-NaarTikTok($c) { return [bool]($c.Gepost -and -not $c.TikTok -and -not $c.TikTokInbox -and $c.YouTubeId -ne 'al eerder gepost') }
# Cijfer per clip: hoeveel keer de middelste clip van dat platform. YouTube en Instagram zijn zo te vergelijken, ook als
# het ene platform altijd hogere getallen geeft. Het beste platform telt.
function Get-TikTokBeste($all) {
    $cij = (Get-Cijfers).clips
    $alle = @($cij.PSObject.Properties | ForEach-Object { $_.Value })
    $midYt = [math]::Max(1, [double](Get-Middelste @($alle | Where-Object { [int]$_.yt -gt 0 } | ForEach-Object { [int]$_.yt })))
    $midIg = [math]::Max(1, [double](Get-Middelste @($alle | Where-Object { [int]$_.ig -gt 0 } | ForEach-Object { [int]$_.ig })))
    $uit = New-Object System.Collections.Generic.List[object]
    foreach ($c in @($all)) {
        if (-not (Test-NaarTikTok $c) -or $c.Afgekeurd -or $c.Prive -or -not $c.Mp4) { continue }
        if ((Get-State $c.Key).ttNee) { continue }
        $v = $cij.PSObject.Properties[[string]$c.Key]
        $yt = 0; $ig = 0; if ($v) { $yt = [int]$v.Value.yt; $ig = [int]$v.Value.ig }
        $uit.Add([pscustomobject]@{ Clip = $c; Yt = $yt; Ig = $ig; Punten = [math]::Max($yt / $midYt, $ig / $midIg); Score = [int]$c.Score })
    }
    return @($uit.ToArray() | Sort-Object @{ Expression = 'Punten'; Descending = $true }, @{ Expression = 'Score'; Descending = $true }, @{ Expression = { Get-SortKey $_.Clip }; Descending = $true })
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
function Set-TikTokNee($c) { Reload-State; Set-Prop (Get-State $c.Key) 'ttNee' $true; Save-Status }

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
function Send-TikTokInboxStil($c, [scriptblock]$Wachten = $null) {
    Reload-State
    # Al eens gestuurd? Eerst nakijken, anders staat hij er dubbel op.
    if ([string](Get-State $c.Key).ttId -and (Get-TikTokVorige $c) -eq 'gepost') { return @{ Ok = $true; Tekst = 'Deze clip stond al op TikTok. Kliplab heeft hem nu afgevinkt.' } }
    # Vol? Eerst vragen wat je intussen hebt afgemaakt: Kliplab kijkt dat anders hooguit elk uur na.
    if ((Get-TikTokInboxTel) -ge $TikTokInboxMax) { [void](Update-TikTokInbox -Recent); Reload-State }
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
