# Kliplab: clips keuren op je telefoon (de webapp op <Kliplab-server>/app).
# Gebruikt door de clip-hulp (Telefoon-Sync, elke minuut), de Clip-poster (Telefoon-Status: wat mag gepost worden)
# en het venster (aanzetten).
#
# Wat Telefoon-Sync doet:
#  1. Haalt je keuzes van de telefoon op (Goed, Afkeuren, Hook wisselen, Effecten minder, Opnieuw maken, duim).
#     Goed en Afkeuren bewaart hij hier; de rest wordt een briefje in Hulp\opnieuw, dan maakt maak-staand.ps1 een
#     nieuwe versie (elke keer een andere: "ronde" telt op, dus onbeperkt opnieuw).
#  2. Stuurt van elke nieuwe of vernieuwde clip in de clipsmap een kleine voorvertoning (540x960) naar de server.
#  3. Haalt clips die gepost of weg zijn van de server.
#  4. Schrijft telefoon-geleerd.json: wat Kliplab van je keuzes leert (rustiger, stijl en hook die je goedkeurt).
#
# Bestanden in de Kliplab-gegevensmap (%APPDATA%\Kliplab):
#   telefoon.json          { Aan, VoorPosten, Map, Clips: { naam: { Versie, Status, Nr, Ronde, Sinds } }, Keuzes: [...] }
#   telefoon-geleerd.json  { rustiger, beste_stijl, beste_hook, aantal }
# Er gaat alleen een kleine voorvertoning met de titel en tekst van de clip naar de server; de originele clips blijven
# op de pc.

$script:TelefoonMaxUpload = 3        # voorvertoningen per beurt (de clip-hulp draait elke minuut)
$script:TelefoonMaxKeuzes = 200      # zoveel keuzes onthouden om van te leren

function Telefoon-Pad([string]$cfgMap) { return (Join-Path $cfgMap 'telefoon.json') }
function Telefoon-Lees([string]$cfgMap) {
    $p = Telefoon-Pad $cfgMap
    $t = $null
    try { if (Test-Path -LiteralPath $p) { $t = Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json } } catch { $t = $null }
    if (-not $t) { $t = [pscustomobject]@{} }
    foreach ($k in @(@('Aan', $false), @('VoorPosten', $true), @('Map', ''), @('Clips', [pscustomobject]@{}), @('Keuzes', @()), @('Gemeld', ''))) {
        if (-not ($t.PSObject.Properties.Name -contains $k[0]) -or $null -eq $t.($k[0])) { $t | Add-Member -NotePropertyName $k[0] -NotePropertyValue $k[1] -Force }
    }
    return $t
}
function Telefoon-Bewaar([string]$cfgMap, $t) {
    New-Item -ItemType Directory -Force -Path $cfgMap | Out-Null
    $p = Telefoon-Pad $cfgMap
    $tmp = $p + '.tmp'
    [IO.File]::WriteAllText($tmp, ($t | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $tmp -Destination $p -Force
}
function Telefoon-Clip($t, [string]$naam) {
    $c = $t.Clips.PSObject.Properties[$naam]
    if ($c) { return $c.Value }
    $n = [pscustomobject]@{ Versie = ''; Status = 'nieuw'; Nr = 0; Ronde = 0; Sinds = '' }
    $t.Clips | Add-Member -NotePropertyName $naam -NotePropertyValue $n -Force
    return $n
}

# Mag deze clip gepost worden? Voor de Clip-poster. Geeft '' (ja), of de reden waarom niet.
#  - Keuren staat uit, of de clip staat niet in de clipsmap die met de telefoon gekeurd wordt: ''.
#  - Afgekeurd op de telefoon: nooit vanzelf.
#  - "Pas posten na goedkeuring" aan: alleen goedgekeurde clips.
function Telefoon-Reden($t, [string]$map, [string]$naam) {
    if (-not $t -or -not $t.Aan -or -not $t.Map) { return '' }
    if (-not $map -or ([IO.Path]::GetFullPath($map).TrimEnd('\', '/') -ne [IO.Path]::GetFullPath([string]$t.Map).TrimEnd('\', '/'))) { return '' }
    $c = $t.Clips.PSObject.Properties[$naam]
    $st = $(if ($c) { [string]$c.Value.Status } else { 'nieuw' })
    if ($st -eq 'afgekeurd') { return 'afgekeurd op je telefoon' }
    if ($t.VoorPosten -and $st -ne 'goed') {
        if ($st -eq 'bezig') { return 'wordt opnieuw gemaakt (gevraagd op je telefoon)' }
        return 'wacht op je goedkeuring op de telefoon'
    }
    return ''
}
function Telefoon-IsGoed($t, [string]$naam) {
    if (-not $t -or -not $t.Aan) { return $false }
    $c = $t.Clips.PSObject.Properties[$naam]
    return [bool]($c -and [string]$c.Value.Status -eq 'goed')
}

# ---------------------------------------------------------------- server
function Telefoon-Sessie([string]$cfgMap) {
    if ($env:KLIPLAB_TELEFOON_SESSIE) { return $env:KLIPLAB_TELEFOON_SESSIE }   # alleen voor de tests
    $p = Join-Path $cfgMap 'account.json'
    try {
        if (-not (Test-Path -LiteralPath $p)) { return '' }
        $a = Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json
        if (-not $a -or -not [string]$a.Sessie) { return '' }
        $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR((ConvertTo-SecureString ([string]$a.Sessie)))
        try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
    } catch { return '' }
}
# Geeft @{ Ok; Status; Data }. Status 0 = server niet bereikbaar.
function Telefoon-Api([string]$server, [string]$methode, [string]$pad, $body, [string]$sessie, [string]$bestand = '', $kop = $null) {
    $p = @{ Method = $methode; Uri = ($server + $pad); TimeoutSec = 60; UseBasicParsing = $true; Headers = @{ Authorization = ('Bearer ' + $sessie) } }
    if ($kop) { foreach ($k in $kop.Keys) { $p.Headers[$k] = $kop[$k] } }
    if ($bestand) { $p.InFile = $bestand; $p.ContentType = 'video/mp4'; $p.TimeoutSec = 180 }
    elseif ($null -ne $body) { $p.ContentType = 'application/json; charset=utf-8'; $p.Body = [Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json -Compress -Depth 4)) }
    try {
        $r = Invoke-WebRequest @p
        $d = $null; try { $d = $r.Content | ConvertFrom-Json } catch { }
        return @{ Ok = $true; Status = [int]$r.StatusCode; Data = $d }
    } catch {
        $status = 0; try { $status = [int]$_.Exception.Response.StatusCode } catch { }
        $d = $null
        try { if ($_.ErrorDetails -and $_.ErrorDetails.Message) { $d = $_.ErrorDetails.Message | ConvertFrom-Json } } catch { }
        if (-not $d) { try { $rs = $_.Exception.Response.GetResponseStream(); if ($rs.CanSeek) { $rs.Position = 0 }; $d = (New-Object IO.StreamReader($rs, [Text.Encoding]::UTF8)).ReadToEnd() | ConvertFrom-Json } catch { } }
        return @{ Ok = $false; Status = $status; Data = $d; Fout = $_.Exception.Message }
    }
}
function Telefoon-Fouttekst($r) {
    if ($r.Data -and $r.Data.error_description) { return [string]$r.Data.error_description }
    if ($r.Status -eq 0) { return 'de Kliplab-server is niet bereikbaar' }
    return ('code ' + $r.Status)
}

# ---------------------------------------------------------------- clips
# Versie van een clip op de pc: verandert als maak-staand een nieuwe versie maakt.
function Telefoon-Versie([IO.FileInfo]$f) { return ('{0}-{1}' -f $f.Length, $f.LastWriteTimeUtc.Ticks) }
function Telefoon-ClipsOpPc([string]$map) {
    if (-not $map -or -not (Test-Path -LiteralPath $map)) { return @() }
    return @(Get-ChildItem -LiteralPath $map -File -Filter '* - staand.mp4' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^(Kliplab|Replay) ' } | Sort-Object LastWriteTime -Descending)
}
function Telefoon-Info([string]$map, [string]$naam) {
    $i = [ordered]@{}
    $ip = Join-Path $map ($naam + ' - info.json')
    try {
        if (Test-Path -LiteralPath $ip) {
            $j = Get-Content -LiteralPath $ip -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($k in 'stijl', 'hooksoort', 'hook', 'score', 'label', 'duur', 'pro', 'edits', 'game', 'rustig', 'ronde') { if ($j.PSObject.Properties.Name -contains $k) { $i[$k] = $j.$k } }
        }
    } catch { }
    $tp = Join-Path $map ($naam + ' - tekst.txt')
    try {
        if (Test-Path -LiteralPath $tp) {
            $tekst = [IO.File]::ReadAllText($tp, [Text.Encoding]::UTF8).Trim()
            $i['tekst'] = $tekst
            $i['titel'] = (@($tekst -split "`r?`n" | Where-Object { $_.Trim() }) | Select-Object -First 1)
        }
    } catch { }
    if (-not $i['titel']) { $i['titel'] = $naam }
    return $i
}
function ConvertTo-Base64UrlTekst([string]$s) { return [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($s)).TrimEnd('=').Replace('+', '-').Replace('/', '_') }

# Kleine voorvertoning maken (540 breed, laag bitrate, snel te starten op de telefoon).
function Telefoon-Voorvertoning([string]$ffmpeg, [string]$bron, [string]$doel) {
    $argumenten = @('-hide_banner', '-loglevel', 'error', '-y', '-i', $bron, '-t', '90', '-vf', 'scale=540:-2', '-c:v', 'libx264', '-preset', 'veryfast',
        '-crf', '28', '-maxrate', '1800k', '-bufsize', '3600k', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '96k', '-ac', '2', '-movflags', '+faststart', $doel)
    & $ffmpeg @argumenten 2>&1 | Out-Null
    return ((Test-Path -LiteralPath $doel) -and (Get-Item -LiteralPath $doel).Length -gt 1000)
}

# ---------------------------------------------------------------- leren van je keuzes
# rustiger: je kiest vaak Effecten minder (minstens 3 keer en 30% van je laatste 30 keuzes).
# beste_stijl / beste_hook: per stijl en hooksoort punten (Goed en duim omhoog +1, Afkeuren, duim omlaag, Opnieuw +
# Hook wisselen -1). Pas na 6 keuzes, en alleen als er een duidelijke winnaar is (2 punten voor op de volgende).
function Telefoon-Leer([string]$cfgMap, $t) {
    $laatste = @(@($t.Keuzes) | Select-Object -Last 30)
    $echte = @($laatste | Where-Object { $_.Keuze -ne 'terug' })
    $rustig = @($echte | Where-Object { $_.Keuze -eq 'rustig' }).Count
    $stijl = @{}; $hook = @{}
    foreach ($k in $echte) {
        $p = 0
        switch ([string]$k.Keuze) { 'goed' { $p = 1 } 'afkeuren' { $p = -1 } 'opnieuw' { $p = -1 } 'hook' { $p = 0 } }
        if ([string]$k.Duim -eq 'op') { $p++ } elseif ([string]$k.Duim -eq 'neer') { $p-- }
        if ([string]$k.Stijl -and $k.Stijl -ne 'klassiek') { $stijl[[string]$k.Stijl] = [int]$stijl[[string]$k.Stijl] + $p }
        $hp = $p; if ([string]$k.Keuze -eq 'hook') { $hp = -1 }
        if ([string]$k.Hooksoort -and $k.Hooksoort -ne 'titel') { $hook[[string]$k.Hooksoort] = [int]$hook[[string]$k.Hooksoort] + $hp }
    }
    function Winnaar($tabel, [int]$aantal) {
        if ($aantal -lt 6 -or $tabel.Count -eq 0) { return '' }
        $rij = @($tabel.GetEnumerator() | Sort-Object Value -Descending)
        $tweede = $(if ($rij.Count -gt 1) { [int]$rij[1].Value } else { 0 })
        if ([int]$rij[0].Value -ge 2 -and ([int]$rij[0].Value - $tweede) -ge 2) { return [string]$rij[0].Key }
        return ''
    }
    $g = [ordered]@{
        rustiger = [bool]($rustig -ge 3 -and $echte.Count -gt 0 -and ($rustig / $echte.Count) -ge 0.3)
        beste_stijl = (Winnaar $stijl $echte.Count); beste_hook = (Winnaar $hook $echte.Count)
        aantal = $echte.Count; bijgewerkt = (Get-Date).ToString('yyyy-MM-dd HH:mm')
    }
    try { [IO.File]::WriteAllText((Join-Path $cfgMap 'telefoon-geleerd.json'), (([pscustomobject]$g) | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false))) } catch { }
    return [pscustomobject]$g
}

# ---------------------------------------------------------------- de ronde (elke minuut vanuit de clip-hulp)
# Geeft een korte tekst voor het logboek ('' = niets gebeurd). Gooit niet.
function Telefoon-Sync {
    param([string]$CfgMap, [string]$SocialsMap, [string]$HulpMap, [string]$Server, [string]$Ffmpeg, [scriptblock]$Melding = $null, [int]$Max = $script:TelefoonMaxUpload)
    $t = Telefoon-Lees $CfgMap
    if (-not $t.Aan) { return '' }
    $sessie = Telefoon-Sessie $CfgMap
    if (-not $sessie) { return 'Clips keuren op je telefoon: log in Kliplab in met je account (open Kliplab op de pc).' }
    if ([string]$t.Map -ne $SocialsMap) { $t.Map = $SocialsMap }
    $log = New-Object System.Collections.Generic.List[string]
    $opnieuwMap = Join-Path $HulpMap 'opnieuw'

    # 1. Keuzes van de telefoon
    $r = Telefoon-Api $Server 'GET' '/telefoon/opdrachten' $null $sessie
    if ($r.Status -eq 401) { return 'Clips keuren op je telefoon: je Kliplab-login op deze pc is verlopen. Open Kliplab en log opnieuw in.' }
    if (-not $r.Ok) { return ('Clips keuren op je telefoon: ' + (Telefoon-Fouttekst $r) + '.') }
    foreach ($o in @($r.Data.opdrachten)) {
        if (-not $o -or -not [string]$o.naam) { continue }
        $naam = [string]$o.naam; $k = [string]$o.opdracht
        $c = Telefoon-Clip $t $naam
        $info = Telefoon-Info $SocialsMap $naam
        $status = ''
        switch ($k) {
            'goed'     { $c.Status = 'goed'; $status = 'goed'; $log.Add('goedgekeurd: ' + $naam) }
            'afkeuren' { $c.Status = 'afgekeurd'; $status = 'afgekeurd'; $log.Add('afgekeurd: ' + $naam) }
            'terug'    { $c.Status = 'keuren'; $status = 'keuren' }
            default {
                # hook, rustig, opnieuw: briefje voor maak-staand (die maakt een nieuwe versie).
                $c.Ronde = [int]$c.Ronde + 1
                New-Item -ItemType Directory -Force -Path $opnieuwMap | Out-Null
                $regels = @('telefoon', ('keuze=' + $k), ('ronde=' + $c.Ronde))
                [IO.File]::WriteAllLines((Join-Path $opnieuwMap ($naam + '.txt')), [string[]]$regels, (New-Object System.Text.UTF8Encoding($false)))
                $c.Status = 'bezig'; $c.Sinds = (Get-Date).ToString('o'); $status = 'bezig'
                $log.Add(@{ hook = 'andere hook'; rustig = 'minder effecten'; opnieuw = 'opnieuw maken' }[$k] + ': ' + $naam)
            }
        }
        $c.Nr = [int]$o.nr
        $t.Keuzes = @(@($t.Keuzes) + @([pscustomobject]@{ Tijd = (Get-Date).ToString('yyyy-MM-dd HH:mm'); Naam = $naam; Keuze = $k; Duim = [string]$o.duim
                    Stijl = [string]$info['stijl']; Hooksoort = [string]$info['hooksoort']; Rustig = [bool]$info['rustig'] }) | Select-Object -Last $script:TelefoonMaxKeuzes)
        [void](Telefoon-Api $Server 'POST' '/telefoon/klaar' @{ naam = $naam; nr = [int]$o.nr; status = $status } $sessie)
    }

    # 2. Nieuwe of vernieuwde clips naar de telefoon
    $opPc = Telefoon-ClipsOpPc $SocialsMap
    $namenOpPc = @{}
    $gestuurd = 0; $nieuwGestuurd = 0
    foreach ($f in $opPc) {
        $naam = ($f.BaseName -replace '\s*-\s*staand$', '')
        $namenOpPc[$naam] = $true
        $c = Telefoon-Clip $t $naam
        $v = Telefoon-Versie $f
        # Een opnieuw-maken-opdracht die maak-staand niet kon uitvoeren (origineel weg): het briefje is weg, de clip
        # niet veranderd. Dan weer gewoon te keuren.
        if ($c.Status -eq 'bezig' -and $c.Versie -eq $v -and -not (Test-Path -LiteralPath (Join-Path $opnieuwMap ($naam + '.txt')))) {
            $c.Status = 'keuren'
            [void](Telefoon-Api $Server 'POST' '/telefoon/klaar' @{ naam = $naam; nr = [int]$c.Nr; status = 'keuren' } $sessie)
            $log.Add('kon niet opnieuw gemaakt worden (staat weer bij Keuren): ' + $naam)
            continue
        }
        if ($c.Versie -eq $v) { continue }
        if ($gestuurd -ge $Max) { continue }
        if ($f.LastWriteTime -gt (Get-Date).AddSeconds(-60) -and $f.CreationTime -gt (Get-Date).AddSeconds(-60)) { continue }   # wordt misschien nog geschreven
        if (-not $Ffmpeg) { return 'Clips keuren op je telefoon: ffmpeg ontbreekt.' }
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ('kliplab-telefoon-' + [guid]::NewGuid().ToString('N') + '.mp4')
        try {
            if (-not (Telefoon-Voorvertoning $Ffmpeg $f.FullName $tmp)) { $log.Add('voorvertoning maken lukte niet: ' + $naam); continue }
            $info = Telefoon-Info $SocialsMap $naam
            $info['ronde'] = [int]$c.Ronde
            $kop = @{ 'x-kliplab-info' = (ConvertTo-Base64UrlTekst (([pscustomobject]$info) | ConvertTo-Json -Compress -Depth 4)) }
            $u = Telefoon-Api $Server 'PUT' ('/telefoon/clip?naam=' + [Uri]::EscapeDataString($naam)) $null $sessie $tmp $kop
            if (-not $u.Ok) {
                if ($u.Status -eq 503 -or $u.Status -eq 409) { $log.Add('naar de telefoon sturen: ' + (Telefoon-Fouttekst $u)); break }
                $log.Add('naar de telefoon sturen lukte niet (' + (Telefoon-Fouttekst $u) + '): ' + $naam); continue
            }
            if ($c.Status -eq 'nieuw' -or -not $c.Versie) { $nieuwGestuurd++ }
            $c.Versie = $v; $c.Status = 'keuren'; $gestuurd++
            $log.Add('naar de telefoon gestuurd: ' + $naam)
        } finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    }

    # 3. Gepost of weg: van de server halen
    $weg = @($t.Clips.PSObject.Properties | Where-Object { -not $namenOpPc.ContainsKey($_.Name) } | ForEach-Object { $_.Name })
    if ($weg.Count) {
        $w = Telefoon-Api $Server 'POST' '/telefoon/weg' @{ namen = $weg } $sessie
        if ($w.Ok) { foreach ($n in $weg) { $t.Clips.PSObject.Properties.Remove($n) } }
    }

    [void](Telefoon-Leer $CfgMap $t)
    Telefoon-Bewaar $CfgMap $t
    if ($nieuwGestuurd -and $Melding) { try { & $Melding $nieuwGestuurd } catch { } }
    if ($log.Count) { return ('Clips keuren op je telefoon: ' + ($log -join '; ') + '.') }
    return ''
}
