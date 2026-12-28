# Kliplab: begrijpen wat je bij het keuren typt ("te lang, ondertitels groter"), zonder Claude of andere AI.
# Gebruikt door telefoon.ps1 (keuren op de pc en op de telefoon). Wat je typt wordt een lijst wensen; maak-staand.ps1
# past die toe. Herkent Kliplab niets, dan zegt hij dat eerlijk en bewaart hij alleen de tekst.
#
# Een wens is "onderwerp:richting", bijvoorbeeld "lengte:-1" (korter) of "tekst:1" (grotere ondertitels).
# Alles gaat op vaste woorden: per zinsdeel eerst het onderwerp (zoom, ondertitels, begin...), dan de richting
# (minder, te groot, langer...). Bij twijfel liever niets dan het verkeerde.

$script:WensNamen = [ordered]@{
    'lengte:-1'   = 'kortere clips';               'lengte:1'   = 'langere clips'
    'begin:-1'    = 'sneller beginnen';            'begin:1'    = 'meer aanloop voor het moment'
    'einde:-1'    = 'eerder stoppen';              'einde:1'    = 'later stoppen'
    'effecten:-1' = 'minder effecten';             'effecten:1' = 'meer effecten'
    'zoom:-1'     = 'minder zoom';                 'zoom:1'     = 'meer zoom'
    'geluid:-1'   = 'zachtere geluidseffecten';    'geluid:1'   = 'hardere geluidseffecten'
    'slowmo:-1'   = 'geen slow motion'
    'tekst:-1'    = 'kleinere ondertitels';        'tekst:1'    = 'grotere ondertitels'
    'hook:-1'     = 'kleinere hooktekst';          'hook:1'     = 'grotere hooktekst'
    'hookanders:1' = 'deze hooktekst niet meer'
    'webcam:-1'   = 'vaker het hele spelbeeld';    'webcam:1'   = 'webcam vaker groot'
}
$script:OpmerkingMax = 200      # zoveel tekens (ook in de telefoonapp en op de server)
$script:OpmerkingVoorbeeld = 'korter, sneller beginnen, minder zoom, ondertitels groter, webcam groter, andere hook'

# Onderwerpen, in deze volgorde. Wat een onderwerp herkent telt niet meer mee voor het volgende ("geluidseffecten" is
# geen "effecten").
$script:WensOnderwerpen = [ordered]@{
    slowmo   = 'slow ?-?mo\w*|vertraag\w*|vertraging\w*|freeze\w*|bevries\w*|bevroren'
    zoom     = '\w*zoom\w*'
    geluid   = 'geluidseffect\w*|geluids ?effect\w*|geluidjes?|sound ?effect\w*|dreun\w*|bas|woesj\w*|whoosh\w*|plop\w*'
    hook     = '\w*hook\w*|tekst (?:boven\w*|(?:aan|in|op) het begin)|bovenste tekst'
    titel    = 'titels?'
    tekst    = 'ondertitel\w*|onderschrift\w*|letters?|tekst\w*|captions?|subtitles?'
    webcam   = 'webcam\w*|camera|cam|gezicht\w*'
    spel     = 'hele? (?:spel|spelbeeld|beeld|scherm|stream\w*)|game|gameplay|spel|spelbeeld'
    effecten = 'effect\w*|(?:on)?rustig\w*|druk|drukker|drukte|flits\w*|bewerking|edits?|chaotisch'
    begin    = 'voor(?:dat)? er|begin\w*|start\w*|intro|aanloop|opening|eerste (?:\w+ )?(?:second\w*|stuk\w*|deel)'
    einde    = 'eind\w*|stopt|stoppen|slot|afgekapt|afgebroken|abrupt|kapt|laatste (?:\w+ )?(?:second\w*|stuk\w*|deel)'
}
$script:WensLelijk = '(?<!niet )\b(?:irritant\w*|stor\w*|vervelend\w*|lelijk\w*|stom\w*|slecht\w*|overbodig\w*|hinderlijk\w*)\b|\bniet (?:goed|mooi|leuk|nodig|fijn)\b'
$script:WensGroter = '\bgroter\w*\b|\bte klein\b|\bminder klein\b|\bniet (?:zo|te) klein\b'
$script:WensKleiner = '\bkleiner\w*\b|\bte groot\b|\bminder groot\b|\bniet (?:zo|te) groot\b'

# Meer of minder? 1, -1 of 0 (niet duidelijk).
function Wens-Richting([string]$z) {
    if ($z -match '\b(?:minder (?:klein|zacht)|te (?:weinig|klein|zacht)|niet genoeg|niet (?:zo|te) (?:klein|zacht|weinig))\b') { return 1 }
    if ($z -match '\b(?:minder|geen|zonder|teveel|niet meer|kleiner|zachter|rustiger|weglaten|weghalen)\b') { return -1 }
    if ($z -match '\bte (?:veel|vaak|druk|hard|groot|snel|heftig|fel|luid|erg|lang|onrustig|chaotisch)\b') { return -1 }
    if ($z -match '\bniet (?:zo |te |zo te )?(?:veel|vaak|zoveel|groot|hard|druk|fel|luid|lang)\b') { return -1 }
    if ($z -match '\b(?:mag|kan|moet|mogen|kunnen|moeten|laat|haal)\b.*\b(?:weg|uit)\b') { return -1 }
    # "Slowmo weg", "eerste seconden eraf". Niet "ondertitels vallen weg" of "het geluid is weg": dat is een klacht.
    if ($z -match '\b(?:weg|eraf|eruit)$' -and $z -notmatch '\b(?:is|zijn|was|waren|val\w*|viel\w*|raak\w*|gaat|gaan|ging\w*)\b') { return -1 }
    if ($z -match '\b(?:meer|vaker|groter|harder|sterker|drukker)\b') { return 1 }
    return 0
}
function Wens-Schoon([string]$tekst) {
    $s = ([string]$tekst).ToLowerInvariant().Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', ''
    $s = $s -replace '\btext\b', 'tekst' -replace '\b(?:ook|iets|wat|nog|heel|echt|gewoon|veel(?= te\b)|een beetje|beetje)\b', ' '
    # Komma, punt, "en" en "maar" scheiden de zinsdelen.
    return @(($s -replace '\b(?:en|maar|plus)\b', ',') -split '[.,;:!?\r\n/+&]+' | ForEach-Object { ($_ -replace '[^\p{L}\p{Nd} -]', ' ' -replace '\s+', ' ').Trim() } | Where-Object { $_ })
}
# Een zinsdeel met een onderwerp (en een richting die uit een ander zinsdeel kan komen) wordt een wens, of ''.
function Wens-Van([string]$o, [string]$z, [int]$r) {
    $maat = 0; if ($z -match $script:WensGroter) { $maat = 1 } elseif ($z -match $script:WensKleiner) { $maat = -1 }
    switch ($o) {
        'slowmo' { if ($r -lt 0 -or $z -match $script:WensLelijk) { return 'slowmo:-1' } }
        'zoom' {
            if ($z -match $script:WensLelijk -or $z -match '\bniet (?:zo |steeds |telkens )?\w*zoom|zoom\w* (?:hoeft|hoeven) niet') { return 'zoom:-1' }
            if ($r) { return ('zoom:' + $r) }
        }
        'geluid' { if ($z -match $script:WensLelijk) { return 'geluid:-1' }; if ($r) { return ('geluid:' + $r) } }
        'effecten' { if ($z -match $script:WensLelijk -or $z -match '\b(?:onrustig|chaotisch)\b') { return 'effecten:-1' }; if ($r) { return ('effecten:' + $r) } }
        'hook' {
            if ($maat) { return ('hook:' + $maat) }
            if ($r -lt 0 -or $z -match $script:WensLelijk -or $z -match '\b(?:ander\w*|beter|past niet|klopt niet|slaat nergens|te lang|cringe|clickbait|saai\w*|wissel\w*)\b') { return 'hookanders:1' }
        }
        'titel' { if ($maat) { return ('hook:' + $maat) } }
        'tekst' {
            if ($maat) { return ('tekst:' + $maat) }
            if ($z -match '\b(?:niet|slecht|moeilijk|lastig) (?:goed )?(?:te )?(?:lezen|leesbaar)\b|\bbeter (?:te lezen|leesbaar)\b|\bleesbaarder\b') { return 'tekst:1' }
        }
        'webcam' {
            if ($maat) { return ('webcam:' + $maat) }
            if ($z -match '\b(?:langer|dichterbij)\b|\bniet (?:goed )?(?:zichtbaar|te zien)\b|\bbeter (?:zichtbaar|te zien|in beeld)\b') { return 'webcam:1' }
            if ($r) { return ('webcam:' + $r) }
        }
        'spel' {
            if ($maat) { return ('webcam:' + (-$maat)) }
            if ($z -match '\bhele? (?:spel|spelbeeld|beeld|scherm|stream\w*)\b' -and $r -ge 0) { return 'webcam:-1' }
            if ($z -match '\b(?:meer|minder) (?:van )?(?:de |het )?(?:game\w*|spel\w*)\b') { return ('webcam:' + (-$r)) }
        }
        'begin' {
            if ($r -lt 0 -and $z -match '\b(?:weg|eraf|eruit)$') { return 'begin:-1' }
            if ($z -match '\bte (?:laat|snel|kort|abrupt|plots\w*)\b|\b(?:eerder|langer|langere|meer)\b|\bmist\b|\bmidden in\b') { return 'begin:1' }
            if ($z -match '\bte (?:lang\w*|vroeg|traag|sloom)\b|\b(?:snellere?|korter|kortere|later|langzaam|traag|sloom|saai|minder|meteen|direct|gelijk)\b|\bduurt\b.*\blang\b') { return 'begin:-1' }
        }
        'einde' {
            if ($r -lt 0 -and $z -match '\b(?:weg|eraf|eruit)$') { return 'einde:-1' }
            if ($z -match '\bte (?:lang\w*|laat|traag|sloom)\b|\b(?:korter|kortere|eerder|sneller|saai|minder)\b|\bduurt\b.*\blang\b') { return 'einde:-1' }
            if ($z -match '\b(?:afgekapt|afgebroken|abrupt|kapt)\b|\bte (?:vroeg|snel|kort|plots\w*)\b|\b(?:langer|later|meer)\b|\bmist\b') { return 'einde:1' }
        }
    }
    return ''
}
# De opmerking als lijst wensen (zonder dubbele). Spreekt hij zichzelf tegen, dan telt het laatste.
function Lees-Opmerking([string]$tekst) {
    $uit = [ordered]@{}
    $open = @(); $vorigeR = 0; $vorigeSoort = ''
    foreach ($z in @(Wens-Schoon $tekst)) {
        # "niet langer", "niet kleiner": zo is het goed.
        if ($z -match '\bniet (?:groter|kleiner|korter|langer|harder|zachter|sneller|eerder|later|minder)\b') { $open = @(); $vorigeR = 0; continue }
        $rest = $z
        if ($rest -match 'zoom') { $rest = $rest -replace '\bop (?:de |het |mijn |ons |onze |je )?(?:webcam|gezicht\w*|camera|spel|game)\b', ' ' }
        $ow = @()
        foreach ($o in $script:WensOnderwerpen.Keys) {
            $p = '\b(?:' + $script:WensOnderwerpen[$o] + ')\b'
            if ($rest -match $p) { $ow += $o; $rest = $rest -replace $p, ' ' }
        }
        # "In het begin te veel zoom" gaat over de zoom, niet over het begin.
        if (@($ow | Where-Object { $_ -notin 'begin', 'einde' }).Count) { $ow = @($ow | Where-Object { $_ -notin 'begin', 'einde' }) }
        if ($ow -contains 'webcam' -and $ow -contains 'spel') { $ow = @($ow | Where-Object { $_ -ne $(if ($z.IndexOf('cam') -lt [Math]::Max(0, [regex]::Match($z, '\b(?:game|spel|hele? )').Index)) { 'spel' } else { 'webcam' }) }) }
        $r = Wens-Richting $z; if (-not $r) { if ($z -match $script:WensGroter) { $r = 1 } elseif ($z -match $script:WensKleiner) { $r = -1 } }
        $los = ((($rest -replace '\b(?:de|het|die|dat|deze|is|zijn|mag|mogen|in|beeld)\b', ' ') -replace '\s+', ' ').Trim() -eq '')
        if (-not $ow.Count) {
            $w = ''
            if ($open.Count) {
                # "Zoom en geluidseffecten minder": de richting staat pas in het laatste zinsdeel.
                foreach ($o in $open) { $w = Wens-Van $o ($o + ' ' + $z) $r; if ($w) { $uit[($w -split ':')[0]] = $w } }
            }
            if (-not $w) {
                if ($z -match '\b(?:korter\w*|inkorten|langdradig|te lang\w*|minder lang|geen lange|niet (?:zo|te) lang)\b|\bduurt\b.*\blang\b') { $uit['lengte'] = 'lengte:-1' }
                elseif ($z -match '\blangere?\b(?! in beeld)|\b(?:te kort\w*|minder kort|verlengen|niet (?:zo|te) kort|te snel (?:voorbij|afgelopen|klaar))\b') { $uit['lengte'] = 'lengte:1' }
            }
            $open = @(); $vorigeR = 0; continue
        }
        $iets = $false
        foreach ($o in $ow) {
            $w = Wens-Van $o $z $r
            # "Minder zoom en slow motion": alleen een onderwerp, dan geldt de richting van ervoor.
            if (-not $w -and $los -and -not $r -and $vorigeR) { $w = Wens-Van $o ($o + ' ' + $vorigeSoort) $vorigeR }
            if ($w) { $uit[($w -split ':')[0]] = $w; $iets = $true }
        }
        # "Zoom en geluidseffecten minder": de richting geldt ook voor het onderwerp ervoor.
        if ($iets -and $r -and $open.Count) { foreach ($o in $open) { $w = Wens-Van $o ($o + ' ' + ($z -replace ('\b(?:' + (@($ow | ForEach-Object { $script:WensOnderwerpen[$_] }) -join '|') + ')\b'), ' ')) $r; if ($w) { $uit[($w -split ':')[0]] = $w } } }
        if ($iets) { $open = @(); if ($r) { $vorigeR = $r; $vorigeSoort = $(if ($r -lt 0) { 'minder' } else { 'meer' }) } }
        elseif ($los) { $open = @($open + $ow) } else { $open = @(); $vorigeR = 0 }
    }
    return @($uit.Values | Where-Object { $script:WensNamen.Contains($_) })
}
function Wens-Tekst($wensen) { return (@(@($wensen) | Where-Object { $_ -and $script:WensNamen.Contains([string]$_) } | ForEach-Object { $script:WensNamen[[string]$_] }) -join ', ') }
# Wat Kliplab met je opmerking doet, in gewone taal (op de pc onder de knoppen, op de telefoon bij de clip).
function Opmerking-Uitleg([string]$tekst, $wensen, [string]$keuze) {
    if (-not ([string]$tekst).Trim()) { return '' }
    $w = Wens-Tekst $wensen
    if (-not $w) { return ('Je opmerking is bewaard, maar hier kan Kliplab zelf nog niets mee. Wat wel werkt: ' + $script:OpmerkingVoorbeeld + '.') }
    if ('hook', 'rustig', 'opnieuw' -contains $keuze) { return ('Begrepen: ' + $w + '. In de nieuwe versie, en Kliplab let er voortaan op.') }
    return ('Begrepen: ' + $w + '. Kliplab let daarop bij nieuwe clips.')
}

# ---------- leren ----------
# Alle opmerkingen samen: per onderwerp hoe sterk (-3 tot 3). Een clip telt per onderwerp een keer (de laatste
# opmerking). Tegengestelde opmerkingen heffen elkaar op. "Toch weer keuren" haalt de opmerking bij die keuring weg.
# $keuzes: telefoon.json, Keuzes. Geeft @{ Wensen; KortVan; MijdHooks }.
function Leer-Wensen($keuzes) {
    $vast = New-Object System.Collections.ArrayList; $los = @{}
    foreach ($k in @($keuzes)) {
        if (-not $k) { continue }
        $n = [string]$k.Naam
        if ($k.Keuze -eq 'terug') { if ($los.ContainsKey($n)) { foreach ($x in $los[$n]) { $vast.Remove($x) }; $los.Remove($n) }; continue }
        if ($k.PSObject.Properties.Name -contains 'Wensen' -and @($k.Wensen | Where-Object { $_ }).Count) {
            [void]$vast.Add($k)
            if ($k.Keuze -eq 'goed' -or $k.Keuze -eq 'afkeuren') { if (-not $los.ContainsKey($n)) { $los[$n] = @() }; $los[$n] = @($los[$n]) + $k }
        }
        if ('hook', 'rustig', 'opnieuw' -contains $k.Keuze) { $los.Remove($n) }      # daar is al een nieuwe versie mee gemaakt
    }
    $per = [ordered]@{}; $hooks = [ordered]@{}
    foreach ($k in @($vast | Select-Object -Last 30)) {
        foreach ($w in @($k.Wensen | Where-Object { $_ -and $script:WensNamen.Contains([string]$_) })) {
            $d = ([string]$w) -split ':'
            if ($d[0] -eq 'hookanders') { if ([string]$k.Hook) { $hooks[[string]$k.Hook] = $true }; continue }
            $per[$d[0] + '|' + [string]$k.Naam] = @{ As = $d[0]; R = [int]$d[1]; Duur = [double]$(if ($k.Duur) { $k.Duur } else { 0 }) }
        }
    }
    $som = [ordered]@{}; $kort = @()
    foreach ($p in $per.Values) {
        $som[$p.As] = [int]$som[$p.As] + $p.R
        if ($p.As -eq 'lengte' -and $p.R -lt 0 -and $p.Duur -gt 0) { $kort += $p.Duur }
    }
    $uit = [ordered]@{}
    foreach ($a in @($som.Keys)) { $v = [Math]::Max(-3, [Math]::Min(3, [int]$som[$a])); if ($v) { $uit[$a] = $v } }
    return @{ Wensen = [pscustomobject]$uit; KortVan = $(if ($kort.Count) { [Math]::Round(($kort | Measure-Object -Average).Average, 1) } else { 0 }); MijdHooks = @($hooks.Keys) }
}
# Wat Kliplab van je opmerkingen onthoudt, als regel voor het tabblad Viraal ('' = nog niets).
function Wens-Regel($geleerd) {
    if (-not $geleerd -or -not $geleerd.wensen) { return '' }
    $c = @($geleerd.wensen.PSObject.Properties | ForEach-Object { $_.Name + ':' + [Math]::Sign([int]$_.Value) })
    $t = Wens-Tekst $c
    if (-not $t) { return '' }
    return ('Van je opmerkingen bij het keuren: ' + $t + '. Wil je iets terug, typ dan bij een volgende clip het omgekeerde.')
}

# ---------- een clip opnieuw maken ----------
# De wensen voor het briefje aan maak-staand: wat je nu typte (2) en wat je eerder bij dezelfde clip typte (1).
function Briefje-Wensen($keuzes, [string]$naam, $nu) {
    $w = [ordered]@{}
    foreach ($k in @($keuzes)) {
        if (-not $k -or [string]$k.Naam -ne $naam -or -not ($k.PSObject.Properties.Name -contains 'Wensen')) { continue }
        foreach ($x in @($k.Wensen | Where-Object { $_ })) { $d = ([string]$x) -split ':'; if ($d[0] -ne 'hookanders') { $w[$d[0]] = [int]$d[1] } }
    }
    foreach ($x in @($nu | Where-Object { $_ })) { $d = ([string]$x) -split ':'; $w[$d[0]] = 2 * [int]$d[1] }
    return (@($w.Keys | ForEach-Object { $_ + ':' + $w[$_] }) -join ',')
}
