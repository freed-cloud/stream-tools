# Kliplab: je privélijst. Onderwerpen, namen en woorden die niet in een clip mogen die vanzelf online gaat.
# Gebruikt door de Clip-poster (mag deze clip gepost worden?), maak-staand (gesproken tekst bewaren en clips die al
# klaarstaan beluisteren) en telefoon.ps1 (melding bij het keuren). Werkt zonder Claude en zonder internet.
#
# Zo werkt het:
#  - Kliplab vergelijkt wat er in de clip gezegd wordt (spraakherkenning op deze pc), de titel, de tekst en de
#    hooktekst met je lijst. Gevonden: de clip gaat niet vanzelf online en staat bij Clips > Te keuren met de reden.
#    Er wordt niets weggegooid; keur je hem goed, dan mag hij alsnog.
#  - De controle gebeurt elke keer dat Kliplab de wachtrij opmaakt, dus ook vlak voor het posten. Een woord dat je
#    vandaag toevoegt geldt meteen voor alle clips die al klaarstaan.
#  - Van een clip waarvan Kliplab nog niet weet wat er gezegd wordt, gaat er ook niets vanzelf online. De clip-hulp
#    beluistert die clips een voor een (nieuwste eerst).
#
# Bestanden in de Kliplab-gegevensmap (%APPDATA%\Kliplab). Ze blijven op deze pc:
#   prive-woorden.txt     je lijst: per regel een woord, of "Onderwerp: woord, woord". Een * mag voor of achter een woord.
#   gesproken\*.txt       wat er in een clip gezegd wordt (ook wat in de ondertitels is afgeplakt)
# De woorden zelf komen nooit in een melding, het logboek, info.json of op de server. Op deze pc staat bij de reden
# alleen het onderwerp en waar het gevonden is.

$script:PriveLijst = $null           # de laatst gelezen lijst
$script:PriveUitkomst = @{}          # per clip de uitkomst, zodat niet elke clip steeds opnieuw bekeken wordt
$script:PriveMaxPogingen = 3         # zo vaak proberen een clip te beluisteren

function Prive-Pad([string]$cfgMap) { return (Join-Path $cfgMap 'prive-woorden.txt') }

# Tekst gelijk maken: kleine letters, geen accenten, alleen letters en cijfers met een spatie ertussen.
function Prive-Kaal([string]$tekst) {
    $s = ([string]$tekst).ToLowerInvariant().Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', ''
    $s = $s -replace "['\u2019\u2018`]", ''
    return ((($s -replace '[^\p{L}\p{Nd}]+', ' ') -replace '\s+', ' ').Trim())
}
# Spraakherkenning schrijft een naam vaak anders dan jij. Woorden die hetzelfde klinken worden hier gelijk
# (Viktor en Victor, Jansen en Janssen).
function Prive-Klank([string]$kaal) {
    $s = $kaal
    foreach ($r in @(@('ck', 'k'), @('ch', 'g'), @('c(?=[eiy])', 's'), @('c', 'k'), @('ph', 'f'), @('th', 't'), @('qu', 'kw'), @('q', 'k'), @('x', 'ks'),
            @('ij', 'ei'), @('y', 'i'), @('ou', 'au'), @('ie', 'i'), @('z', 's'), @('v', 'f'), @('dt\b', 't'), @('d\b', 't'),
            @('([b-df-hj-np-tv-z])\1', '$1'), @('([aeou])\1(?=[b-df-hj-np-tv-z][aeiou])', '$1'))) { $s = $s -replace $r[0], $r[1] }
    return $s
}
# Een woord of naam van de lijst als patroon. Ook meervoud en verkleinwoord tellen mee, en bij langere woorden ook als de
# spraakherkenning ze in stukken knipt of juist aan elkaar schrijft.
function Prive-Patroon([string]$kaal, [bool]$voor, [bool]$achter) {
    $letters = ($kaal -replace ' ', '')
    if (-not $letters) { return '' }
    if ($letters.Length -ge 6) { $kern = (@($letters.ToCharArray() | ForEach-Object { [string]$_ }) -join ' ?') }
    else { $kern = ($kaal -replace ' ', ' ?') }
    $eind = $(if ($achter) { '[\p{L}\p{Nd}]*' } elseif ($letters.Length -ge 4) { '(?:s|e|en|je|jes|tje|tjes)?' } else { 's?' })
    return ($(if ($voor) { '[\p{L}\p{Nd}]*' } else { '' }) + $kern + $eind)
}
function Prive-Regex($delen) {
    if (-not @($delen).Count) { return $null }
    return (New-Object System.Text.RegularExpressions.Regex(('(?<![\p{L}\p{Nd}])(?:' + (@($delen) -join '|') + ')(?![\p{L}\p{Nd}])'), [Text.RegularExpressions.RegexOptions]::CultureInvariant))
}
# De tekst van de lijst omzetten. Geeft per onderwerp: Naam, Aantal, Kaal en Klank (patronen).
function Prive-Ontleed([string]$tekst) {
    $per = [ordered]@{}
    foreach ($regel in @(([string]$tekst).Trim([char]0xFEFF) -split "`r?`n")) {
        $r = $regel.Trim()
        if (-not $r -or $r.StartsWith('#')) { continue }
        $naam = ''
        if ($r -match '^([^:]*):(.*)$') { $naam = $Matches[1].Trim(); $r = $Matches[2] }
        if (-not $per.Contains($naam)) { $per[$naam] = @{ Kaal = @(); Klank = @(); Aantal = 0 } }
        foreach ($w in ($r -split '[,;]')) {
            $w = $w.Trim(); if (-not $w) { continue }
            $kaal = Prive-Kaal $w
            $p = Prive-Patroon $kaal $w.StartsWith('*') $w.EndsWith('*')
            if (-not $p) { continue }
            $per[$naam].Kaal += $p; $per[$naam].Aantal++
            # Korte woorden alleen precies zo: "jan" en "jam" schelen te weinig om op klank te vergelijken.
            if (($kaal -replace ' ', '').Length -ge 4) { $per[$naam].Klank += (Prive-Patroon (Prive-Klank $kaal) $w.StartsWith('*') $w.EndsWith('*')) }
        }
    }
    foreach ($n in $per.Keys) {
        if (-not $per[$n].Aantal) { continue }
        [pscustomobject]@{ Naam = $n; Aantal = $per[$n].Aantal; Kaal = (Prive-Regex $per[$n].Kaal); Klank = (Prive-Regex $per[$n].Klank) }
    }
}
function Prive-LeesTekst([string]$cfgMap) {
    $p = Prive-Pad $cfgMap
    if (-not (Test-Path -LiteralPath $p)) { return '' }
    return ([IO.File]::ReadAllText($p, [Text.Encoding]::UTF8)).Trim([char]0xFEFF)
}
# De lijst: Aan (staat er iets op), Aantal, Groepen en Stempel (wanneer hij veranderd is). Is hij er wel maar niet te lezen,
# dan geeft dit een fout: liever even niets posten dan posten zonder controle.
function Prive-Lees([string]$cfgMap) {
    $p = Prive-Pad $cfgMap
    $f = Get-Item -LiteralPath $p -ErrorAction SilentlyContinue
    if (-not $f) { return [pscustomobject]@{ Pad = $p; Aan = $false; Aantal = 0; Groepen = @(); Stempel = [long]0; Merk = '' } }
    $merk = ('{0}|{1}' -f $f.LastWriteTimeUtc.Ticks, $f.Length)
    if ($script:PriveLijst -and $script:PriveLijst.Pad -eq $p -and $script:PriveLijst.Merk -eq $merk) { return $script:PriveLijst }
    $tekst = $null
    for ($i = 0; $null -eq $tekst; $i++) {
        try { $tekst = Prive-LeesTekst $cfgMap } catch { if ($i -ge 4) { throw ('De privélijst is niet te lezen, dus Kliplab post nu niets: ' + $_.Exception.Message) }; Start-Sleep -Milliseconds 100 }
    }
    $g = @(Prive-Ontleed $tekst)
    $n = 0; foreach ($x in $g) { $n += $x.Aantal }
    $script:PriveLijst = [pscustomobject]@{ Pad = $p; Aan = [bool]$n; Aantal = $n; Groepen = $g; Stempel = [long]$f.LastWriteTimeUtc.Ticks; Merk = $merk }
    $script:PriveUitkomst = @{}
    return $script:PriveLijst
}
function Prive-Bewaar([string]$cfgMap, [string]$tekst) {
    $nieuw = (@(([string]$tekst) -split "`r?`n" | ForEach-Object { $_.TrimEnd() }) -join "`r`n").Trim()
    if ($nieuw -eq (Prive-LeesTekst $cfgMap).Trim()) { return $false }
    New-Item -ItemType Directory -Force -Path $cfgMap | Out-Null
    $p = Prive-Pad $cfgMap; $tmp = $p + '.tmp'
    [IO.File]::WriteAllText($tmp, $nieuw, (New-Object System.Text.UTF8Encoding($true)))
    Move-Item -LiteralPath $tmp -Destination $p -Force
    return $true
}

# In welke onderwerpen valt deze tekst? Een onderwerp zonder naam geeft ''.
function Prive-Zoek($lijst, [string]$tekst) {
    if (-not $lijst -or -not $lijst.Aan -or -not $tekst) { return }
    $kaal = Prive-Kaal $tekst; $klank = Prive-Klank $kaal
    foreach ($g in $lijst.Groepen) {
        if ($g.Kaal.IsMatch($kaal) -or ($g.Klank -and $g.Klank.IsMatch($klank))) { $g.Naam }
    }
}

# ---------------------------------------------------------------- wat er in een clip gezegd wordt
# Onder welke naam staat de gesproken tekst van deze video? Een staande clip van Kliplab: de naam van het moment. Een
# andere video (Vandaag posten): naam en grootte, want "1 - titel.mp4" kan morgen een andere video zijn.
function Prive-Sleutel([string]$mp4) {
    $n = [IO.Path]::GetFileNameWithoutExtension($mp4)
    if ($n -match '^(?:Kliplab|Replay) (\d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}(?: moment \d+)?) - staand$') { return $Matches[1] }
    $len = 0; $f = Get-Item -LiteralPath $mp4 -ErrorAction SilentlyContinue; if ($f) { $len = $f.Length }
    $n = ($n -replace '[^\p{L}\p{Nd} _-]', '_')
    if ($n.Length -gt 90) { $n = $n.Substring(0, 90) }
    return ('video ' + $n + ' ' + $len)
}
function Prive-GesprokenPad([string]$cfgMap, [string]$mp4) { return (Join-Path (Join-Path $cfgMap 'gesproken') ((Prive-Sleutel $mp4) + '.txt')) }
# $null = niet bekend (dan verdwijnt ook wat er van een vorige versie van de clip stond).
function Prive-BewaarGesproken([string]$cfgMap, [string]$mp4, $tekst) {
    $p = Prive-GesprokenPad $cfgMap $mp4
    foreach ($x in $p, ($p + '.fout')) { if (Test-Path -LiteralPath $x) { Remove-Item -LiteralPath $x -Force } }
    if ($null -eq $tekst) { return }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $p) | Out-Null
    [IO.File]::WriteAllText($p, [string]$tekst, (New-Object System.Text.UTF8Encoding($false)))
}
# De woorden uit viraal.py (gezegd = tijd en woord) die in de clip vallen. $null = niet uitgeschreven.
function Prive-Gezegd($vi, [double]$start, [double]$eind) {
    if (-not $vi -or -not ($vi.PSObject.Properties.Name -contains 'gezegd') -or $null -eq $vi.gezegd) { return $null }
    return (@(@($vi.gezegd) | Where-Object { $_ -and [double]$_.s -ge $start - 1 -and [double]$_.s -le $eind + 1 } | ForEach-Object { [string]$_.w }) -join ' ')
}

# Is deze clip in orde? Soort: '' (ja), 'gevonden' (staat iets van de lijst in) of 'onbekend' (nog niet beluisterd).
# Reden: voor op deze pc, met het onderwerp en de plek. Het woord zelf staat er niet in.
function Prive-Controleer([string]$cfgMap, $lijst, [string]$mp4, [string]$titel, [string]$tekst, [string]$hook) {
    if (-not $lijst -or -not $lijst.Aan) { return [pscustomobject]@{ Soort = ''; Reden = '' } }
    $p = Prive-GesprokenPad $cfgMap $mp4
    $gf = Get-Item -LiteralPath $p -ErrorAction SilentlyContinue
    $merk = @($lijst.Merk, $(if ($gf) { $gf.LastWriteTimeUtc.Ticks } else { '-' }), (Test-Path -LiteralPath ($p + '.fout')), $titel, $tekst, $hook) -join "`n"
    $oud = $script:PriveUitkomst[$p]
    if ($oud -and $oud.Merk -ceq $merk) { return $oud.Uit }
    $gezegd = $null
    if ($gf) { try { $gezegd = [IO.File]::ReadAllText($p, [Text.Encoding]::UTF8) } catch { } }
    $waar = [ordered]@{}
    foreach ($d in @(@('in de clip gezegd', $gezegd), @('in de titel', $titel), @('in de tekst', $tekst), @('in de hooktekst', $hook))) {
        foreach ($o in @(Prive-Zoek $lijst ([string]$d[1]))) { if (-not $waar.Contains($d[0])) { $waar[$d[0]] = @() }; if ($o) { $waar[$d[0]] += $o } }
    }
    $uit = [pscustomobject]@{ Soort = ''; Reden = '' }
    if ($waar.Count) {
        $r = @($waar.Keys | ForEach-Object { $_ + $(if (@($waar[$_]).Count) { ' (' + (@($waar[$_]) -join ', ') + ')' } else { '' }) }) -join ', '
        $uit = [pscustomobject]@{ Soort = 'gevonden'; Reden = ('eerst zelf nakijken, iets van je privélijst: ' + $r) }
    } elseif ($null -eq $gezegd) {
        $r = 'wordt nog beluisterd voor je privélijst'
        if ((Prive-Pogingen $p) -ge $script:PriveMaxPogingen) { $r = 'eerst zelf nakijken: beluisteren voor je privélijst lukte niet' }
        $uit = [pscustomobject]@{ Soort = 'onbekend'; Reden = $r }
    }
    $script:PriveUitkomst[$p] = [pscustomobject]@{ Merk = $merk; Uit = $uit }
    return $uit
}
# Zelf goedgekeurd, en daarna is de lijst niet meer veranderd? Komt er iets bij op de lijst, dan vraagt Kliplab het bij een
# clip waar iets in zit nog een keer: toen je hem goedkeurde, wist je dat nog niet.
function Prive-IsGoed($tel, [string]$naam, $lijst) {
    if (-not $tel -or -not $naam) { return $false }
    $c = $tel.Clips.PSObject.Properties[$naam]
    if (-not $c -or [string]$c.Value.Status -ne 'goed') { return $false }
    $op = [long]0; [void][long]::TryParse([string]$c.Value.GoedOp, [ref]$op)
    return ($op -ge [long]$lijst.Stempel)
}

# ---------------------------------------------------------------- clips die al klaarstaan beluisteren
function Prive-Pogingen([string]$pad) {
    $n = 0
    try { if (Test-Path -LiteralPath ($pad + '.fout')) { [void][int]::TryParse(([IO.File]::ReadAllText($pad + '.fout')).Trim(), [ref]$n) } } catch { }
    return $n
}
# De clipsmappen van alle kanalen, met Vandaag posten erbij. $posterMap: de map Posten met de instellingen per kanaal.
function Prive-Mappen([string]$socials, [string]$posterMap, [string]$videos) {
    $m = @($socials)
    foreach ($d in @(Get-ChildItem -LiteralPath (Join-Path $posterMap 'Kanalen') -Directory -ErrorAction SilentlyContinue)) {
        $c = $null; try { $c = [IO.File]::ReadAllText((Join-Path $d.FullName 'config.json')) | ConvertFrom-Json } catch { }
        if (-not $c) { continue }
        if ([string]$c.ClipsMap) { $m += [string]$c.ClipsMap } elseif ($videos) { $m += (Join-Path (Join-Path (Join-Path $videos 'Kliplab') 'Kanalen') $d.Name) }
    }
    foreach ($x in $m) { $x; Join-Path $x 'Vandaag posten' }
}
# Beluistert hooguit $Max clips waarvan nog niet bekend is wat er gezegd wordt, de nieuwste eerst. $Luister krijgt het pad van
# de video en geeft de gesproken tekst ('' = er wordt niets gezegd) of $null (lukte niet). Staat er niets op de lijst, dan
# doet dit niets. Geeft per clip: Naam en Gelukt.
function Prive-LuisterKlaar {
    param([string]$CfgMap, [string[]]$Mappen, [scriptblock]$Luister, [int]$Max = 1)
    if (-not (Prive-Lees $CfgMap).Aan) { return }
    $videos = @(foreach ($m in $Mappen) {
        if (-not $m -or -not (Test-Path -LiteralPath $m)) { continue }
        $los = ((Split-Path $m -Leaf) -eq 'Vandaag posten')
        Get-ChildItem -LiteralPath $m -Filter $(if ($los) { '*.mp4' } else { '* - staand.mp4' }) -File -ErrorAction SilentlyContinue
    })
    $gedaan = 0
    foreach ($f in @($videos | Where-Object { $_.Length -gt 0 } | Sort-Object LastWriteTime -Descending)) {
        if ($gedaan -ge $Max) { return }
        $p = Prive-GesprokenPad $CfgMap $f.FullName
        if ((Test-Path -LiteralPath $p) -or (Prive-Pogingen $p) -ge $script:PriveMaxPogingen) { continue }
        if ($f.LastWriteTime -gt (Get-Date).AddMinutes(-1) -and $f.CreationTime -gt (Get-Date).AddMinutes(-1)) { continue }   # wordt misschien nog geschreven
        $gedaan++
        $t = $null; try { $t = & $Luister $f.FullName } catch { }
        if ($null -ne $t) { Prive-BewaarGesproken $CfgMap $f.FullName ([string]$t) }
        else {
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $p) | Out-Null
            [IO.File]::WriteAllText(($p + '.fout'), [string]((Prive-Pogingen $p) + 1))
        }
        [pscustomobject]@{ Naam = $f.BaseName; Gelukt = ($null -ne $t) }
    }
}
# ---------------------------------------------------------------- uitspraken in clips die al klaarstaan
# Een nieuwe clip wordt bij het maken gecontroleerd op uitspraken die je eerst zelf moet horen (nakijken in viraal.py).
# Clips die er al stonden niet, en die gingen dus gewoon online. Hier krijgen ze die controle alsnog: eerst wat vanzelf
# online kan, de nieuwste eerst. Is al bekend wat er gezegd wordt, dan kost dat bijna niets; anders beluistert Kliplab er
# hooguit $MaxLuister per ronde. Een clip die je zelf goedkeurde of afkeurde blijft zoals hij is.
# Daarna de clips die al online staan: die kunnen nog naar Instagram of TikTok, en jij wilt weten of er iets in zit. Vindt
# Kliplab iets, dan komt de datum in nakijkOnline. Alleen dan: wat al eerder gevonden was, heb je zelf laten posten.
$script:NakijkVersie = 1             # gelijk aan NAKIJK_VERSIE in viraal.py

# Clips die je al gekeurd hebt (naam = $true). Niet te lezen: leeg, dan kijkt Kliplab er gewoon een paar te veel na.
function Uitspraak-Gekeurd([string]$cfgMap) {
    $r = @{}
    try {
        $j = [IO.File]::ReadAllText((Join-Path $cfgMap 'telefoon.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
        foreach ($p in $j.Clips.PSObject.Properties) { if ([string]$p.Value.Status -in 'goed', 'afgekeurd') { $r[$p.Name] = $true } }
    } catch { }
    return $r
}
# $Luister: pad van de video -> gesproken tekst, '' (niets gezegd) of $null (lukte niet).
# $Beoordeel: pad van een tekstbestand -> @{ Soorten = ... } of $null (lukte niet).
# Geeft per bekeken clip: Naam, Gelukt, Gevonden en Online. $KlaarPad: hier staat dat alles nagekeken is, zodat niet elke minuut
# alle clips opengaan.
function Uitspraak-ControleerKlaar {
    param([string]$CfgMap, [string]$Socials, [string]$KlaarPad, [scriptblock]$Luister, [scriptblock]$Beoordeel, $Gepost = @{}, [int]$MaxLuister = 1, [int]$MaxTekst = 10)
    if (-not $Socials -or -not (Test-Path -LiteralPath $Socials)) { return }
    $infos = @(Get-ChildItem -LiteralPath $Socials -Filter '* - info.json' -File -ErrorAction SilentlyContinue)
    if (-not $infos.Count) { return }
    $nieuwste = [string](@($infos | ForEach-Object { $_.LastWriteTimeUtc.Ticks }) | Measure-Object -Maximum).Maximum
    $merk = ('{0}b;{1};{2}' -f $script:NakijkVersie, $infos.Count, $nieuwste)
    try { if ((Test-Path -LiteralPath $KlaarPad) -and [IO.File]::ReadAllText($KlaarPad).Trim() -eq $merk) { return } } catch { }
    $gekeurd = Uitspraak-Gekeurd $CfgMap
    $werk = @(foreach ($f in $infos) {
        $naam = $f.Name -replace ' - info\.json$', ''
        $mp4 = Join-Path $Socials ($naam + ' - staand.mp4')
        if ($gekeurd.ContainsKey($naam) -or -not (Test-Path -LiteralPath $mp4)) { continue }
        $sleutel = Prive-Sleutel $mp4
        if ($sleutel -match '^(.+) moment (\d+)$') { $sleutel = ('{0} m{1:D2}' -f $Matches[1], [int]$Matches[2]) }
        $online = [bool]($Gepost -and $Gepost.ContainsKey($sleutel))
        $info = $null; try { $info = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json } catch { }
        if (-not $info -or (($info.PSObject.Properties.Name -contains 'nakijkCheck') -and [int]$info.nakijkCheck -ge $script:NakijkVersie)) { continue }
        [pscustomobject]@{ Naam = $naam; Mp4 = $mp4; Info = $f.FullName; Online = $online; Rang = $(if ($online) { 1 } elseif ([string]$info.label -eq 'Zwak') { 2 } else { 0 }) }
    })
    $gl = 0; $gt = 0; $rest = $false
    foreach ($w in @($werk | Sort-Object Rang, @{ Expression = 'Naam'; Descending = $true })) {
        $p = Prive-GesprokenPad $CfgMap $w.Mp4
        if (-not (Test-Path -LiteralPath $p)) {
            if ((Prive-Pogingen $p) -ge $script:PriveMaxPogingen) { continue }
            if ($gl -ge $MaxLuister) { $rest = $true; continue }
            $gl++
            $t = $null; try { $t = & $Luister $w.Mp4 } catch { }
            if ($null -eq $t) {
                New-Item -ItemType Directory -Force -Path (Split-Path -Parent $p) | Out-Null
                [IO.File]::WriteAllText(($p + '.fout'), [string]((Prive-Pogingen $p) + 1))
                $rest = $true
                [pscustomobject]@{ Naam = $w.Naam; Gelukt = $false; Gevonden = $false; Online = $w.Online }
                continue
            }
            Prive-BewaarGesproken $CfgMap $w.Mp4 ([string]$t)
        } elseif ($gt -ge $MaxTekst) { $rest = $true; continue }
        $gt++
        $o = $null; try { $o = & $Beoordeel $p } catch { }
        if (-not $o) { $rest = $true; continue }
        # Beluisteren duurt soms minuten: de gegevens vlak voor het schrijven opnieuw lezen, zodat er niets verloren gaat.
        try {
            $info = [IO.File]::ReadAllText($w.Info) | ConvertFrom-Json
            $al = @(@($info.nakijken) | Where-Object { [string]$_ }).Count
            $s = @(@(@($info.nakijken) + @($o.Soorten)) | ForEach-Object { [string]$_ } | Where-Object { $_ } | Select-Object -Unique)
            $info | Add-Member -NotePropertyName nakijken -NotePropertyValue $s -Force
            $info | Add-Member -NotePropertyName nakijkCheck -NotePropertyValue $script:NakijkVersie -Force
            $nieuwOnline = [bool]($w.Online -and $s.Count -and -not $al)
            if ($nieuwOnline) { $info | Add-Member -NotePropertyName nakijkOnline -NotePropertyValue (Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) -Force }
            $tmp = $w.Info + '.bezig'
            [IO.File]::WriteAllText($tmp, ($info | ConvertTo-Json -Depth 4), (New-Object System.Text.UTF8Encoding($false)))
            Move-Item -LiteralPath $tmp -Destination $w.Info -Force
        } catch { $rest = $true; continue }
        [pscustomobject]@{ Naam = $w.Naam; Gelukt = $true; Gevonden = $(if ($w.Online) { $nieuwOnline } else { [bool]$s.Count }); Online = $w.Online }
    }
    if (-not $rest -and -not $gt) { try { [IO.File]::WriteAllText($KlaarPad, $merk) } catch { } }
}
# Is het beluisteren van deze clip opgegeven (te vaak mislukt)? Dan is hij niet gecontroleerd op uitspraken.
function Uitspraak-NietBeluisterd([string]$cfgMap, [string]$mp4) {
    if (-not $mp4) { return $false }
    $p = Prive-GesprokenPad $cfgMap $mp4
    return (-not (Test-Path -LiteralPath $p) -and (Prive-Pogingen $p) -ge $script:PriveMaxPogingen)
}
# Gesproken tekst van clips die al meer dan $Dagen dagen geleden zijn gemaakt en nergens meer klaarstaan: weg.
function Prive-Opruimen([string]$CfgMap, [string[]]$Mappen, [int]$Dagen = 30) {
    $map = Join-Path $CfgMap 'gesproken'
    if (-not (Test-Path -LiteralPath $map) -or -not (Test-Path -LiteralPath $Mappen[0])) { return }   # clipsmap even weg (schijf los): niets doen
    $oud = @(Get-ChildItem -LiteralPath $map -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$Dagen) })
    if (-not $oud.Count) { return }
    $er = @{}
    foreach ($m in $Mappen) { foreach ($f in @(Get-ChildItem -LiteralPath $m -Filter '*.mp4' -File -ErrorAction SilentlyContinue)) { $er[(Prive-Sleutel $f.FullName)] = $true } }
    foreach ($f in $oud) { if (-not $er.ContainsKey(($f.Name -replace '\.txt(\.fout)?$', ''))) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue } }
}
