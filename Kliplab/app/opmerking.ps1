# Kliplab: begrijpen wat je bij het keuren typt ("te lang, ondertitels groter"), zonder Claude of andere AI.
# Gebruikt door telefoon.ps1 (keuren op de pc en op de telefoon). Wat je typt wordt een lijst wensen; maak-staand.ps1
# past die toe. Herkent Kliplab niets, dan zegt hij dat eerlijk en bewaart hij alleen de tekst.
#
# Een wens is "onderwerp:richting", bijvoorbeeld "lengte:-1" (korter) of "tekst:1" (grotere ondertitels).
# In drie stappen:
#  1. Opmerking-Normaal: typefouten, spraaktekst ("onder titels", "duurde later") en getallen in woorden goedzetten.
#  2. Per zinsdeel eerst het onderwerp (zoom, ondertitels, begin...), dan de richting (minder, te groot, langer...).
#  3. Zin-Wensen: wat je met een hele zin zegt zonder die woorden ("we waren nog aan het lachen", "maar 30 seconden").
# Tijden ("45 seconden", "eerste 4 seconden eraf") leest Lees-Tijden. Bij twijfel liever niets dan het verkeerde.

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
    'ondertitels:-1' = 'geen ondertitels';         'stijlanders:1' = 'een andere stijl'
    'webcam:-1'   = 'vaker het hele spelbeeld';    'webcam:1'   = 'webcam vaker groot'
    'chat:-1'     = 'geen chatbericht in beeld'
    'denkna:1'    = 'zelf bedenken wat er beter kan'
}
$script:OpmerkingMax = 200      # zoveel tekens (ook in de telefoonapp en op de server)
$script:OpmerkingVoorbeeld = 'langer, stopt te vroeg, ondertitels groter of maak er 45 seconden van'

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
    effecten = 'effect\w*|(?:on)?rustig\w*|drukke|druk|drukker|drukte|flits\w*|bewerking|edits?|chaotisch'
    begin    = 'voor(?:dat)? er|beg[io]n\w*|start\w*|intro|aanloop|opening|eerste (?:\w+ )?(?:second\w*|stuk\w*|deel)'
    einde    = 'eind\w*|gestopt|stopt|stop|stoppen|slot|afgekapt|afgebroken|abrupt|kapt|laatste (?:\w+ )?(?:second\w*|stuk\w*|deel)'
}
$script:WensLelijk = '(?<!niet )\b(?:irritant\w*|stor\w*|vervelend\w*|lelijk\w*|stom\w*|slecht\w*|overbodig\w*|hinderlijk\w*)\b|\bniet (?:goed|mooi|leuk|nodig|fijn)\b'
$script:WensGroter = '\bgroter\w*\b|\bte klein\b|\b(?:heel|erg|super|mega|enorm|veel te) ?klein\b|\bminder klein\b|\bniet (?:zo|te) klein\b'
$script:WensKleiner = '\bkleiner\w*\b|\bte groot\b|\b(?:super|mega|enorm|gigantisch|belachelijk|reuze) ?groot\b|\bminder groot\b|\bniet (?:zo|te) groot\b'

# Meer of minder? 1, -1 of 0 (niet duidelijk).
function Wens-Richting([string]$z) {
    if ($z -match '\b(?:minder (?:klein|zacht)|te (?:weinig|klein|zacht)|niet genoeg|niet (?:zo|te) (?:klein|zacht|weinig))\b') { return 1 }
    if ($z -match '\b(?:minder|geen|zonder|teveel|niet meer|kleiner|zachter|rustiger|weglaten|weghalen)\b') { return -1 }
    if ($z -match '\bte (?:veel|vaak|drukke?|druk|hard|groot|snel|heftig|fel|luid|erg|lang|onrustig|chaotisch)\b') { return -1 }
    if ($z -match '\bniet (?:zo |te |zo te )?(?:veel|vaak|zoveel|groot|hard|druk|fel|luid|lang)\b') { return -1 }
    if ($z -match '\b(?:mag|kan|moet|mogen|kunnen|moeten|laat|haal)\b.*\b(?:weg|uit)\b') { return -1 }
    # "Slowmo weg", "eerste seconden eraf". Niet "ondertitels vallen weg" of "het geluid is weg": dat is een klacht.
    if ($z -match '\b(?:weg|eraf|eruit)$' -and $z -notmatch '\b(?:is|zijn|was|waren|val\w*|viel\w*|raak\w*|gaat|gaan|ging\w*)\b') { return -1 }
    if ($z -match '\b(?:meer|vaker|groter|harder|sterker|drukker)\b') { return 1 }
    return 0
}

# ---------- stap 1: typefouten, spraaktekst en getallen ----------
# Woorden waar Kliplab op let. Een woord dat er bijna op lijkt ("ondertitles", "langr") wordt dat woord, behalve als het
# zelf een gewoon woord is ("kleine" is geen "kleiner").
$script:WensWoorden = @('ondertitels', 'ondertiteling', 'geluidseffecten', 'effecten', 'webcam', 'camera', 'gezicht', 'gezichten', 'seconden', 'seconde', 'minuut',
    'inzoomen', 'zoomen', 'langer', 'korter', 'groter', 'kleiner', 'sneller', 'minder', 'eerder', 'zachter', 'harder', 'rustiger', 'drukker', 'begin', 'einde', 'beginnen', 'begint', 'stoppen',
    'afgekapt', 'afgebroken', 'abrupt', 'langdradig', 'irritant', 'reactie', 'gesprek', 'filmpje', 'moment', 'duurde', 'duurt', 'grappig', 'letters', 'klein', 'groot', 'inkorten', 'verder', 'saaie', 'bewerking', 'gameplay', 'verhaal')
$script:WensGewoon = @('kleine', 'grote', 'lange', 'korte', 'snelle', 'harde', 'zachte', 'rustige', 'drukke', 'later', 'eerste', 'minste', 'anders', 'andere', 'ander', 'beginnen', 'begon', 'langs', 'lager', 'hanger',
    'groots', 'kleins', 'zomen', 'komen', 'verderop', 'winter', 'lander', 'banger', 'zanger', 'ranger', 'eindes', 'binder', 'vinder', 'hinder', 'zonder', 'onder', 'wonder', 'effect', 'gezichts', 'momenten', 'letter',
    'grapje', 'grappige', 'irritante', 'abrupte', 'langdradige', 'reacties', 'gesprekken', 'filmpjes', 'camping', 'harden', 'harses', 'sorter', 'beginner', 'begind', 'zoomend', 'zoomt', 'ingezoomd', 'korten', 'worden', 'grootst', 'bewerkingen', 'verhalen', 'gebeurt', 'gebeurd', 'duurder', 'durfde', 'eender', 'meerder', 'ergens', 'stopen', 'eerdere', 'langere', 'kortere', 'grotere', 'kleinere', 'zachtere', 'hardere', 'snellere', 'rustigere', 'gestopt', 'geklein', 'grootte', 'grotere', 'grond', 'krom', 'saai', 'laatste', 'plaatste', 'verdere', 'derde', 'worden')
# Hoeveel letters verschillen twee woorden (ook twee letters omgewisseld telt als 1)? Stopt boven $max.
function Woord-Verschil([string]$a, [string]$b, [int]$max) {
    if ([Math]::Abs($a.Length - $b.Length) -gt $max) { return ($max + 1) }
    $v2 = $null; $v1 = [int[]](0..$b.Length)
    for ($i = 1; $i -le $a.Length; $i++) {
        $nu = New-Object 'int[]' ($b.Length + 1); $nu[0] = $i; $laag = $i
        for ($j = 1; $j -le $b.Length; $j++) {
            $k = [int]($a[$i - 1] -cne $b[$j - 1])
            $w = [Math]::Min([Math]::Min($v1[$j] + 1, $nu[$j - 1] + 1), $v1[$j - 1] + $k)
            if ($v2 -and $j -gt 1 -and $a[$i - 1] -ceq $b[$j - 2] -and $a[$i - 2] -ceq $b[$j - 1]) { $w = [Math]::Min($w, $v2[$j - 2] + 1) }
            $nu[$j] = $w; if ($w -lt $laag) { $laag = $w }
        }
        if ($laag -gt $max) { return ($max + 1) }
        $v2 = $v1; $v1 = $nu
    }
    return $v1[$b.Length]
}
function Woord-Goed([string]$w) {
    if ($w.Length -lt 5 -or $script:WensWoorden -ccontains $w -or $script:WensGewoon -ccontains $w) { return $w }
    $max = $(if ($w.Length -ge 9) { 2 } else { 1 })
    $beste = $w; $d = $max + 1
    foreach ($g in $script:WensWoorden) {
        if ($g[0] -cne $w[0]) { continue }                # de eerste letter klopt bijna altijd
        $v = Woord-Verschil $w $g $max
        if ($v -lt $d) { $d = $v; $beste = $g }
    }
    return $beste
}
$script:WensGetal = [ordered]@{ een = 1; twee = 2; drie = 3; vier = 4; vijf = 5; zes = 6; zeven = 7; acht = 8; negen = 9; tien = 10; elf = 11; twaalf = 12; dertien = 13; veertien = 14; vijftien = 15
    zestien = 16; zeventien = 17; achttien = 18; negentien = 19; twintig = 20; vijfentwintig = 25; dertig = 30; vijfendertig = 35; veertig = 40; vijfenveertig = 45; vijftig = 50; vijfenvijftig = 55; zestig = 60; paar = 4 }
# De tekst in kleine letters, met typefouten en spraaktekst goedgezet. Tijden worden "30 seconden".
function Opmerking-Normaal([string]$tekst) {
    $s = ([string]$tekst).ToLowerInvariant().Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', ''
    $s = $s -replace '\btext\b', 'tekst' -replace '\bonder[ -]titel', 'ondertitel' -replace '\bweb[ -]cam', 'webcam' -replace '\bin[ -](zoom|kort)', 'in$1' -replace '\b(?:hoek|huk|hoop) ?tekst\b', 'hooktekst'
    $s = $s -replace '\b(de|die|andere|deze|betere|nieuwe) (?:hoek|huk)\b', '$1 hook' -replace '\bgeluids[ -]effect', 'geluidseffect' -replace '\bklij?ne?r\b', 'kleiner' -replace '\bklij?n\b', 'klein' -replace '\bword\b', 'wordt'
    $s = $s -replace '\b(een|1|twee|2) (?:hele|volle) minu', '$1 minu' -replace '\bover (?:het|de) (?:hele |halve )?(?:beeld|scherm|spel|game)\b', 'in beeld' -replace '\bniet te (\w+) (?:en|of|maar) (?:ook )?niet te (\w+)\b', 'goed'
    $s = $s -replace '\banderhalve minuut\b', '90 seconden' -replace '\b(?:een )?halve minuut\b', '30 seconden'
    $s = [regex]::Replace($s, '\b(' + (@($script:WensGetal.Keys) -join '|') + ')\b(?= ?(?:sec|minu|tel))', { param($m) [string]$script:WensGetal[$m.Value] })
    $s = $s -replace '\b(?:een )?(4 sec)', '$1' -replace '\b(\d+) ?(?:sec\w*|s|tellen|tel)\b', '$1 seconden'
    $s = [regex]::Replace($s, '\b(\d) ?(?:min|minuut|minuten)\b(?: (?:en )?(\d+) seconden)?', { param($m) [string](60 * [int]$m.Groups[1].Value + $(if ($m.Groups[2].Success) { [int]$m.Groups[2].Value } else { 0 })) + ' seconden' })
    $s = [regex]::Replace($s, '\b(\d):(\d\d)\b', { param($m) [string](60 * [int]$m.Groups[1].Value + [int]$m.Groups[2].Value) + ' seconden' })
    # "Stop bij 25", "begin bij 5 en stop bij 25 seconden": ook dat zijn seconden.
    $s = $s -replace '\b((?:begin|beginnen|start|starten|stop|stoppen|eindig|eindigen) (?:maar |pas )?(?:bij|op|na|vanaf) \d{1,3})(?= ?(?:$|[,.!;]|(?:en|tot)\b))', '$1 seconden'
    $s = [regex]::Replace($s, '[a-z]{5,}', { param($m) Woord-Goed $m.Value })
    # "Dit moment duurde later": langer. ("Het begint later" blijft later.)
    $s = $s -replace '\b(duur\w*(?: \w+){0,3}) later\b', '$1 langer'
    return $s
}
# ---------- tijden ----------
$script:TijdOver = '\b(?:zoom\w*|inzoom\w*|ondertitel\w*|tekst|hook\w*|effect\w*|geluid\w*|muziek|webcam|chat\w*)\b'      # gaat niet over het stuk zelf
$script:TijdSaai = '\b(?:saai\w*|langdradig\w*|vervel\w*|overbodig|onnodig|onzin|nutteloos|(?:gebeurt|gebeurd|is|zit|komt)(?: \w+){0,2} (?:niks|niets|weinig))\b'
# "Van 5 tot 25 seconden". Geeft '' (lees het zoals altijd), 'stuk' (dat stuk wil je houden), 'weg' (dat stuk moet eruit)
# of 'niets' (het gaat over iets anders). $voor en $na: wat er in dezelfde zin omheen staat.
function Tijd-Bereik([string]$voor, [int]$a, [int]$b, [string]$na) {
    $z = $voor + '#' + $na
    if ($b -le $a) { return '' }
    if ($z -match $script:TijdOver) { return 'niets' }
    if ($z -match '\b(?:niet|waarom|te|duur\w*|duren|lang|langer|korter|lengte)\b') { return '' }
    if ($na -match '^(?: \w+){0,4} (?:eraf|weg\w*|eruit|knippen|skippen|overslaan|minder)\b' -or $z -match $script:TijdSaai -or $voor -match '\b(?:skip|sla|zonder|haal)\b') { return 'weg' }
    # Zo kort is een clip nooit, dus "van 5 tot 25" is een stuk. "Van 20 tot 30 seconden" kan ook de lengte zijn: dan moet
    # erbij staan dat het om een stuk gaat, of er staat verder niets.
    if ($b - $a -ge 8 -and ($a -lt 8 -or $z -match '\b(?:alleen|knip|gebruik|neem|pak|hou|houd|houden|bewaar|stuk\w*|deel|gedeelte)\b' -or $z -match '^\W*#\W*$')) { return 'stuk' }
    return ''
}
$script:TijdBereik = '\b(?:van|vanaf|tussen) (?:seconden? )?(\d{1,3})(?: seconden)? (?:tot(?: en met)?|t m|en) (?:seconden? )?(\d{1,3})(?: seconden\b|(?= ?(?:$|[.,;!?])))'
# Seconden die je noemt. Geeft @{ Duur; Max; Voor; Na }: Duur = zo lang moet de clip worden (Max: hooguit), Voor en Na =
# zoveel seconden erbij aan het begin en het eind (negatief = eraf). 0 = niet genoemd. Erbij = alleen "10 seconden langer".
# Stop = op die seconde van de clip moet hij stoppen ("stop bij 25 seconden"). Dat is geen lengte: het stuk ervoor blijft.
# Midden = je wilt een stuk uit het midden weg; dat kan nog niet.
# "Maar 30 seconden" is geen wens voor 30 seconden: dan is de clip juist te kort.
function Lees-Tijden([string]$tekst) {
    $s = (Opmerking-Normaal $tekst) -replace '\b(?:ook|iets|wel|graag|nog|zo\W?n|ongeveer|gewoon|echt|even|ietsje|de|het|er)\b', ' ' -replace '[^\w,.;!?]+', ' ' -replace '\s+', ' '
    $uit = @{ Duur = 0; Max = $false; Voor = 0; Na = 0; Erbij = 0; Stop = 0; Midden = $false; TeKort = $false; TeLang = $false }
    $s = $s -replace '\bseconden en (?=(?:laat \w+ )?(?:stop|eindig|begin|start|knip|kap))', 'seconden, '
    $s = $s -replace '\b(van|vanaf|tussen) (\d{1,3}) (\d{1,3}) seconden\b', '$1 $2 tot $3 seconden'            # "van 5-25 seconden"
    foreach ($m in @([regex]::Matches($s, $script:TijdBereik))) {
        $a = [int]$m.Groups[1].Value; $b = [int]$m.Groups[2].Value
        $soort = Tijd-Bereik ($s.Substring(0, $m.Index) -replace '^.*(?:[.;!?,]|\b(?:en|maar)\b)', '') $a $b (($s.Substring($m.Index + $m.Length) -split '[.;!?,]|\b(?:en|maar)\b')[0])
        if (-not $soort) { continue }
        if ($soort -eq 'stuk') { $uit.Voor = -$a; $uit.Stop = $b } elseif ($soort -eq 'weg') { if ($a -le 1) { $uit.Voor = -$b } else { $uit.Midden = $true } }
        $s = $s.Substring(0, $m.Index) + ('#' * $m.Length) + $s.Substring($m.Index + $m.Length)       # al gelezen (even lang, de plekken blijven kloppen)
    }
    foreach ($m in [regex]::Matches($s, '\b(\d{1,3}) seconden\b')) {
        $n = [int]$m.Groups[1].Value
        if ($n -lt 1 -or $n -gt 300) { continue }
        $voor = $s.Substring(0, $m.Index) -replace '^.*[.;!?,]', ''; $na = ($s.Substring($m.Index + $m.Length) -split '[.;!?,]')[0]
        $z = $voor + '#' + $na
        if ($voor -match '\b(?:sla|skip|laat)\b.*\beerste $') { $uit.Voor = -$n; continue }
        # "Stop bij 25 seconden", "alles na 25 seconden mag weg", "begin bij 5 seconden tot 25 seconden". Niet bij "hij stopt al na
        # 12 seconden" (dat is een klacht) of "stop na 10 seconden met zoomen".
        $zs = ($voor -replace '^.*\b(?:en|maar)\b', '') + '#' + ($na -split '\b(?:en|maar)\b')[0]
        if ($n -ge 8 -and $zs -notmatch '\b(?:niet|waarom|al|te|zoom\w*|inzoom\w*|ondertitel\w*|tekst|hook\w*|effect\w*|geluid\w*|muziek|webcam|chat\w*)\b' -and (
                $voor -match '\b(?:stop|stoppen|eindig|eindigen|ophouden|klaar zijn|knip\w*|afknippen|kap|afkappen)(?: (?:maar|dan|gewoon|hem|m|clip|filmpje|af)){0,3} (?:bij|op|na|vanaf|rond) $' -or
                ($voor -match '\b(?:na|vanaf) $' -and $na -match '^ (?:(?:mag|moet|kan|hij|ie|hem|clip|filmpje|alles|rest) ){0,3}(?:stoppen|eindigen|ophouden|afgelopen zijn|weg|eraf|eruit)\b') -or
                $voor -match '\b(?:begin|start)\w* .*\bseconden tot $')) { $uit.Stop = $n; continue }
        # "Vanaf 25 seconden is het saai", "na 25 seconden gebeurt er niks": daar mag hij stoppen. "Tot 8 seconden gebeurt er
        # niks", "pas vanaf 8 seconden wordt het leuk": wat ervoor zit mag weg.
        if ($zs -notmatch '\b(?:niet|waarom|al|te)\b' -and $zs -notmatch $script:TijdOver) {
            if ($n -ge 8 -and $voor -match '\b(?:na|vanaf) $' -and $voor -notmatch '\b(?:pas|begin\w*|start\w*)\b' -and $na -notmatch '\bpas\b' -and $na -match $script:TijdSaai) { $uit.Stop = $n; continue }
            if ($voor -match '^\W*tot $' -and $na -match $script:TijdSaai) { $uit.Voor = -$n; continue }
            if ($voor -match '\b(?:na|vanaf|bij) $' -and $zs -match '\bpas\b' -and $na -match '^(?: \w+){0,3} (?:leuk\w*|grappig\w*|goed|interessant\w*|spannend\w*)\b') { $uit.Voor = -$n; continue }
        }
        # Eraf, weg, saai, gebeurt niks: aan het begin of het eind.
        $eraf = $na -match '^(?: \w+){0,4} (?:eraf|weg\w*|eruit|af|knippen|skippen|overslaan|saai|niks|niets|weinig|korter|minder|overbodig|onnodig|nutteloos|onzin)\b' -or $voor -match '\b(?:haal|knip|skip|zonder|minder)\b'
        if ($voor -match '\b(?:eerste|begin|start)(?: \w+)? $' -and $eraf) { $uit.Voor = -$n; continue }
        if ($voor -match '\b(?:laatste|einde?)(?: \w+)? $' -and $eraf) { $uit.Na = -$n; continue }
        if ($na -match '^ (?:van|aan|bij|in|op) (?:begin|start)\b') { if ($eraf) { $uit.Voor = -$n } else { $uit.Voor = $n }; continue }
        if ($na -match '^ (?:van|aan|bij|in|op) einde?\b') { if ($eraf) { $uit.Na = -$n } else { $uit.Na = $n }; continue }
        if ($na -match '^ (?:eerder|vroeger)\b') { if ($z -match '\b(?:stop\w*|eind\w*|klaar|ophouden|afkappen)\b') { $uit.Na = -$n } else { $uit.Voor = $n }; continue }
        if ($na -match '^ later\b') { if ($z -match '\b(?:begin\w*|start\w*)\b') { $uit.Voor = -$n } else { $uit.Na = $n }; continue }
        if ($na -match '^ (?:ervoor|daarvoor|vooraf|aanloop)\b') { $uit.Voor = $n; continue }
        if ($na -match '^ (?:door\w*|erna|daarna|verder|achteraan|uitloop)\b') { $uit.Na = $n; continue }
        if ($na -match '^ (?:langer|meer|erbij|extra|bij)\b' -or $voor -match '\bextra $') {
            if ($z -match '\b(?:aan|bij|op) einde?\b') { $uit.Na = $n } elseif ($z -match '\b(?:aan|bij|in) (?:begin|start)\b') { $uit.Voor = $n } else { $uit.Erbij = $n }
            continue
        }
        if ($na -match '^ (?:korter|minder|eraf|inkorten)\b') { $uit.Erbij = -$n; continue }
        # "De clip van 30 seconden was eigenlijk 50 seconden": het laatste telt. Te lang of te kort: geen wens voor die lengte.
        if ($na -match '^ (?:\w+ )?(?:te|veel te) lang' -or $z -match '\bte lang\b') { $uit.TeLang = $true; continue }
        if ($na -match '^ (?:\w+ )?te (?:kort|weinig)') { $uit.TeKort = $true; continue }
        # "Het moment begint pas na 8 seconden", "begin bij 12 seconden": wat ervoor zit mag weg. Niet bij "de zoom begint na 5
        # seconden" of "begint na 10 seconden saai te worden".
        if ($voor -match '\b(?:begin\w*|start\w*|gebeur\w* (?:\w+ )?pas) (?:pas |dan |maar )?(?:na|op|bij|vanaf|rond) $' -and $z -notmatch '\b(?:niet|mooie?|goede?|leuke?|zoom\w*|ondertitel\w*|tekst|hook\w*|effect\w*|geluid\w*|muziek|webcam|saai\w*|langdradig|vervel\w*|irritant|stop\w*|eind\w*)\b') { $uit.Voor = -$n; continue }
        if ($n -lt 8) { continue }                              # zo kort is een clip nooit: dan bedoelde je iets anders
        $wil = $voor -match '\b(?:mag|moet|kan|maak|maken|liever|naar|tot|wil|minstens|minimaal|max\w*|hooguit|hoogstens|doe|lengte|liefst|beter|was|duurde|eigenlijk|in|had|moest|knip|kort)\b' -or $voor -match '\bniet langer dan $' -or $na -match '^ (?:is )?(?:maken|zijn|genoeg|worden|lang|max\w*|duren|lijkt|zou|was|van maken)\b' -or $z -match '^\W*#\W*$'
        if ($z -match '\b(?:maar|slechts|pas|al|nu|maximaal \w+ is)\W+(?:\w+ )?#' -and $voor -notmatch '\b(?:mag|moet|maak|kan|hoeft|liever|doe)\b') { $uit.TeKort = ($voor -notmatch '\bal\W*$'); $uit.TeLang = -not $uit.TeKort; continue }
        if ($wil) { $uit.Duur = $n; $uit.Max = [bool]($z -match '\b(?:max\w*|hooguit|hoogstens|genoeg|niet langer dan|hoeft)\b'); $uit.TeKort = $false; $uit.TeLang = $false }
    }
    return $uit
}
# ---------- stap 3: wat je met een hele zin zegt ----------
# Elke regel: wens = patroon op de opgeschoonde zin. Het patroon moet duidelijk zijn, want hierna komt er geen controle meer.
$script:WensZinnen = @(
    # Het moment loopt door na het eind van de clip.
    @('einde:1', '\b(?:mis\w*|gemist|ontbreek\w*|wil\w*|laat|had|graag|jammer|zien|zie|hoor\w*)\b.*\b(?:afloop|clou|punchline|reactie|reageer\w*|vervolg|ontknoping|daarna|erna|afloopt|verder ?ga\w*|verder)\b'),
    @('einde:1', '\b(?:afloop|clou|punchline|reactie|vervolg|ontknoping|einde|stuk\w* (?:daarna|erna))\b.*\b(?:mis\w*|gemist|ontbreek\w*|niet in|niet bij|weggevallen|weggeknipt|hoort erbij)\b'),
    @('einde:1', '\bwat (?:er )?(?:daarna|erna|hierna)\b|\b(?:daarna|erna|hierna) (?:komt|kwam|gebeur\w*|word\w*|werd|was)\b|\bhoe (?:het|dit|dat) (?:afl\w+|verder)\b'),
    @('einde:1', '\b(?:ging\w*|gaat|gaan|loopt|liep|liepen|praat\w*|lach\w*|gesprek|verhaal|moment)\b(?! ?niet).*\b(?:door|verder)$|\b(?:ging\w*|gaat|loopt|liep) (?:\w+ )?(?:door|verder)\b(?! op)'),
    @('einde:1', '\b(?:waren|zijn|was|is|zitten|zaten|praten|praatten|lachen|lachten|bezig)\b.*\b(?:als|toen|terwijl|en|wanneer) (?:hij|ie|de clip|clip|het|t|filmpje|het filmpje)\b.*\b(?:stop\w*|afgelopen|klaar|voorbij|ophoud\w*)\b|\b(?:knipt|stopt|gestopt|kapt)\b.*\bterwijl\b'),
    @('einde:1', '\b(?:waren|zijn|was|is|ben)\b(?: \w+){0,2} (?:niet|lang niet) (?:\w+ )?(?:klaar|uitgelachen|uitgepraat|afgelopen|voorbij|af|uit|uitgesproken)\b'),
    @('einde:1', '\b(?:stop\w*|eindig\w*|houdt|knipt|kapt|breekt)\b.*\b(?:midden in|net voor\w*|halverwege|net als|precies als|hier al|ineens|opeens|plots\w*|te vroeg|te snel|nu al|juist als)\b'),
    @('einde:1', '\b(?:begon|begin\w*|wilde|ging|gaat|wou)\b.*\b(?:net|juist|pas)\b.*\b(?:klaar|afgelopen|voorbij|stopt)\b'),
    @('einde:1', '\bwaarom (?:stopt|houdt|eindigt)\b|\bwaar (?:is|blijft) (?:de |het |haar |zijn |onze )?(?:reactie|einde?|clou|afloop|vervolg)\b|\bgaat uit\b.*\bterwijl\b|\b(?:ineens|opeens|plots\w*) (?:klaar|afgelopen|voorbij|stil|over)\b|\bte (?:vroeg|abrupt) (?:klaar|afgelopen|voorbij|geknipt|gestopt|over)\b|\bdoor ?(?:lopen|laten lopen|laten gaan|filmen)\b|\blaat\b.*\b(?:door\w*|uitlopen|uitpraten|uitlachen)\b|\b(?:daarna|erna|achteraf)\b.*\b(?:niet|nergens)\b'),
    # De aanleiding mist.
    @('begin:1', '\b(?:snap\w*|begrijp\w*|weet|weten|volg\w*)\b.*\b(?:niet|niemand|niks|geen)\b.*\b(?:waar\w*|wat|waarom|hoe)\b|\b(?:niemand|geen mens)\b (?:\w+ )?(?:snap\w*|begrijp\w*)|\bniet te (?:volgen|snappen|begrijpen)\b'),
    @('begin:1', '\b(?:mis\w*|geen|zonder|meer) (?:\w+ )?(?:context|aanleiding|aanloop|uitleg|inleiding|voorgeschiedenis)\b|\b(?:stuk\w*|deel|wat|gedeelte) (?:\w+ )?(?:ervoor|daarvoor|vooraf|hiervoor)\b|\bwat (?:er |hier)?(?:voor|daarvoor|ervoor) (?:gebeur\w*|kwam|zat|was)\b|\bvooraf ?g\w+|\bhoe (?:het|dit) (?:begon|zo kwam)\b'),
    @('begin:1', '\b(?:begint|valt|start|begon)\b.*\b(?:midden in|halverwege)\b|\b(?:begon|startte)\b.*\beerder\b'),
    # Het duurt te lang voor er iets gebeurt.
    @('begin:-1', '\b(?:gebeurt|gebeurd|is|zit)\b.*\b(?:eerst|begin)\b.*\b(?:niks|niets|weinig|saai|niet veel)\b|\bte lang\w* (?:wachten|aanloop)\b|\b(?:sneller|eerder|meteen|direct|gelijk) (?:naar|tot|bij|ter) \w+'),
    @('begin:-1', '\bduur\w*\b.*\b(?:eeuw\w*|lang|even|uren)\b.*\b(?:voor|voordat|tot|totdat)\b|\b(?:langzame|trage|slome|saaie|lange) (?:start|begin|intro|opening|aanloop)\b'),
    # Het gaat te lang door.
    @('begin:-1', '\b(?:begin|start)\w* (?:\w+ )?(?:pas|direct|meteen) (?:als|wanneer|bij|waar|op|met)\b|\b(?:sla|skip)\b.*\b(?:begin|eerste|intro|aanloop)\b'),
    @('begin:-1', '\b(?:intro|begin|aanloop|eerste (?:stuk\w*|deel|seconden))\b.*\b(?:overbodig|onnodig|nutteloos|onzin|niet nodig|voegt niks|voegt niets|hoeft niet|knippen|eraf|(?<!(?:val|is|viel|was)\w* )weg)\b'),
    @('einde:-1', '\b(?:einde?|laatste (?:stuk\w*|deel|seconden))\b.*\b(?:overbodig|onnodig|nutteloos|onzin|niet nodig|voegt niks|voegt niets|hoeft niet)\b'),
    @('einde:-1', '\b(?:na|daarna|erna|einde?)\b.*\b(?:gebeurt|gebeurd|is|zit|komt)\b.*\b(?:niks|niets|weinig|niet veel)\b|\beinde?\b.*\b(?:sleept|sleep\w*|rekt|kabbelt)\b'),
    @('lengte:-1', '\bblijft (?:maar |steeds |eindeloos )?door\w*|\bgaat\b.*\b(?:te lang|eindeloos|eeuwig)\b.*\bdoor\w*|\b(?:langdradig\w*|eindeloos|langgerekt|gerekt|uitgerekt)\b|\b(?:kan|mag|moet) (?:\w+ )?(?:helft|korter|bondiger)\b|\b(?:helft) (?:korter|minder|eraf|weg)\b|\bkort en krachtig\b|\bhalveer\w*\b|\b(?:niemand|geen mens)\b.*\b(?:uitkijkt|kijkt (?:\w+ )*uit|kijkt dit|tot einde?)\b'),
    @('lengte:-1', '\b(?:saaie|dode|stille|lege) (?:stuk\w*|deel|delen|moment\w*)\b.*\b(?:eruit|weg|knippen|uit|eraf|skippen)\b|\b(?:tempo|vaart) (?:\w+ )?(?:hoger|omhoog|erin)\b|\bte (?:traag|sloom|langzaam)\b'),
    # Er had meer in gemoeten.
    @('lengte:1', '\b(?:hele|heel|volledige?|complete?|rest van)\b(?: \w+)? (?:gesprek|verhaal|moment|stuk|fragment|scene|ruzie|discussie|grap|ding)\b(?!.*\b(?:weg|eruit|saai|mooi|goed|leuk\w*|top|grappig)\b)|\brest van (?:het|de|dit) \w+'),
    @('lengte:1', '\b(?:dubbel zo|twee ?keer zo|2 ?x zo|2 keer zo|anderhalf keer zo|zo veel mogelijk|zo) lang gem\w+|\bdubbel zo lang\b|\btwee keer zo lang\b|\b(?:doe|plak|zet|gooi|pak)\b.*\b(?:stuk\w*|deel|beetje|meer)\b.*\b(?:bij|erbij|aan vast|achteraan)\b'),
    @('lengte:-1', '\b(?:knip|snij|haal)\b.*\b(?:stuk\w*|deel|helft)\b.*\b(?:uit|eruit|af|eraf|weg)\b'),
    @('lengte:1', '\b(?:niet|in)(?: helemaal)? ?(?:compleet|volledig)\b|\bonvolledig\b|\b(?:mis\w*|gemist|ontbreekt|weggeknipt|weggelaten)\b.*\b(?:stuk\w*|deel|helft|veel|gedeelte)\b|\b(?:stuk\w*|deel|helft|veel|gedeelte)\b.*\b(?:mis\w*|gemist|ontbreekt|weggeknipt|weggelaten)\b'),
    @('lengte:1', '\bmeer (?:van )?(?:het |dit |dat )(?:gesprek|verhaal|moment|stuk|fragment)\b|\b(?:duur\w*|was|is|ging) (?:\w+ ){0,3}langer\b|\b(?:zo|te) snel (?:voorbij|afgelopen|klaar|over)\b|\b(?:rest|vervolg)\b.*\b(?:gebleven|kwijt|weg)\b|\b(?:is dit|is dat) alles\b|\bzit (?:er )?niet (?:\w+ )?in\b|\b(?:veel|nog) meer (?:van )?(?:te|laten) zien\b|\b(?:verleng\w*|uitbreiden|zo voorbij|te weinig (?:van|te zien))\b'),
    # Beeld en geluid.
    @('zoom:-1', '\b(?:duizelig|misselijk|zeeziek|hoofdpijn)\b|\bte dichtbij\b|\b(?:stop\w*|ophouden|niet meer|hoeft niet|nergens voor nodig)\b.*zoom|\bzoom\w*\b.*\b(?:hoeft niet|niet nodig|achterwege)\b|\b(?:in|uit)zoom\w* (?:\w+ )?(?:stop\w*|niet)\b|\bsteeds dichterbij\b'),
    @('effecten:-1', '\btoeters\b|\bte veel (?:gedoe|poespas|gebeurt|beweging|onrust|flitsen|bewerkt|bewerking|drukte|animatie\w*)\b|\b(?:schokkerig\w*|overdreven|knippert\w*|poespas)\b|\b(?:bewegen|bewegingen|beweegt|geflits)\b.*\b(?:irritant|storend|vervelend|te veel|minder|onrustig|druk)\b|\brustig\w* (?:montage|bewerk\w*|gemonteerd|edit\w*|versie)\b|\b(?:flits\w*|effect\w*)\b.*\b(?:hoeven|hoeft|niet nodig|achterwege|vermoeiend)\b|\bnormale? (?:versie|bewerking)\b'),
    @('effecten:1', '\bmeer (?:pit|peper|actie in de (?:bewerking|montage)|leven in|vaart en|spektakel|edits)\b|\bspectaculairder\b|\b(?:saai|kaal) (?:gemaakt|bewerkt|gemonteerd|ge-?edit)\b'),
    @('geluid:-1', '\b(?:geluiden|geluidjes|geluidje|bonk\w*|piep\w*|boem|knal\w*)\b.*\b(?:weg|weglaten|eruit|uit|niet|minder|zachter|irritant|storend|raar)\b|\b(?:geen|zonder|minder) (?:\w+ )?(?:geluiden|geluidjes|bonk\w*|piep\w*|knal\w*)\b|\bschrik\w* van\b.*\bgeluid'),
    @('webcam:1', '\b(?:wij|we|ons|mij|mezelf|onszelf|ik|onze|mijn)\b.*\b(?:groter|dichterbij|meer in beeld|te klein)\b|\b(?:zie\w*|zien)\b.*\b(?:ons|mij|onze gezicht\w*|mijn gezicht|gezicht\w*)\b.*\b(?:niet|nauwelijks|amper|slecht|bijna niet|klein)\b|\bons (?:meer|vaker|beter) (?:zien|laten zien|in beeld)\b'),
    @('webcam:-1', '\b(?:webcam|camera|gezicht\w*)\b.*\b(?:in de weg|ervoor|eroverheen|voor het spel)\b|\b(?:webcam|camera) (?:mag|kan|moet|mogen) (?:\w+ )?(?:weg|eraf|uit)\b|\b(?:zonder|geen) webcam\b|\b(?:zie\w*|zien)\b.*\b(?:niet|nauwelijks|amper|slecht|te weinig)\b.*\b(?:spel|game|gameplay|speelveld)\b|\b(?:spel|game|gameplay)\b.*\b(?:niet|nauwelijks|amper|slecht) (?:\w+ )?(?:te )?zien\b'),
    @('zoom:1', '\b(?:ga|kom|mag|moet)\b.*\b(?:dichter op|dichterbij)\b|\binzoom\w*\b.*\b(?:op|als|bij|wanneer)\b(?!.*\b(?:niet|geen|irritant|vervelend|te|steeds|elke|hoeft|minder|storend|lelijk|stom)\b)|^zoom (?:\w+ )?(?:in|op)\b'),
    @('slowmo:-1', '\b(?:slow ?-?mo\w*|vertrag\w*|vertraagd\w*)\b.*\b(?:eruit|weg|uit|weghalen|niet|achterwege|onnodig|overbodig)\b'),
    @('webcam:1', '\b(?:onze gezicht\w*|gezicht\w*|webcam|wij|ons)\b.*,? ?\b(?:maak|maken) (?:die|ons|hem|ze|m) (?:\w+ )?groter\b'),
    # Het bericht uit de chat dat bovenin staat (chat.ps1). Niet "je ziet de chat niet": dan wil je hem juist wel.
    @('chat:-1', '\b(?:geen|zonder|weg met) (?:\w+ )?(?:chat\w*|bericht\w*)\b(?!.*\b(?:zien|lezen|gezien|gelezen)\b)|\b(?:chat(?!t)\w*|bericht\w*)\b.*\b(?:eruit|eraf|weghalen|verwijder\w*|weglaten|hoeft niet|past niet|klopt niet|hoort (?:\w+ )?niet|slaat nergens|(?<!\b(?:val|is|viel|was)\w* )weg)\b|\b(?:haal|gooi|verwijder|laat)\b.*\b(?:chat(?!t)\w*|bericht\w*)\b.*\b(?:weg|eruit|eraf|uit)\b|\b(?:verkeerde?|foute?|raar|raare|rare|stom|stomme) (?:chat(?!t)\w*|bericht\w*)\b'),
    @('chat:-1', '\b(?:naam|namen)\b.*\b(?:kijkers?|volgers?|chatters?)\b.*\b(?:weg|weghalen|eruit|eraf|verwijder\w*|niet in beeld)\b|\b(?:haal|gooi|verwijder)\b.*\b(?:naam|namen) van\b.*\b(?:kijkers?|volgers?|chatters?)\b'),
    # Tekst.
    @('ondertitels:-1', '\b(?:zonder|geen) (?:\w+ )?ondertitel\w*\b(?! (?:in|bij|te zien|meer|nodig hebben))|\bondertitel\w* (?:\w+ )?(?:mag|mogen|kan|kunnen|moet|moeten|hoeft|hoeven)(?: \w+)? (?:uit|weg|eraf|eruit|niet)\b(?! (?:zo|te|groot|groter|klein|kleiner))|\bondertitel\w* (?:uitzetten|weghalen|verwijderen|weglaten)\b|\b(?:haal|zet)\b.*\bondertitel\w*\b.*\b(?:weg|uit|eraf|eruit)\b|^ondertitel\w* (?:weg|uit|eraf|eruit)$'),
    @('tekst:1', '\b(?:kan|kun|kon)\b.*\b(?:tekst|ondertitel\w*|letters)\b.*\bniet (?:goed )?lezen\b|\b(?:tekst|ondertitel\w*|letters)\b.*\b(?:dikker|duidelijker)\b'),
    @('hookanders:1', '\b(?:tekst|zin|zinnetje|woorden)\b.*\b(?:boven\w*|begin|erboven)\b.*\b(?:niet|nergens|raar|stom|slecht|saai|anders|andere|beter)\b|\b(?:andere|ander|betere?|nieuwe?|leukere?) (?:\w+ )?(?:openingszin|zin|zinnetje|tekst (?:boven\w*|erboven|(?:in|aan|op) het begin)|openingstekst|hook\w*)\b'),
    @('hookanders:1', '\bweg met\b.*\bhook\w*\b|\b(?:verander|vervang|wijzig|pas)\b.*\bhook\w*\b|\bhook\w*\b.*\b(?:past|klopt|werkt|pakt|trekt)\b.*\bniet\b'),
    @('stijlanders:1', '\b(?:iets anders|heel anders|totaal anders|anders maken|opnieuw maar anders|andere aanpak|gooi het over)\b|\b(?:andere?|nieuwe?|verander\w*) (?:\w+ )?(?:stijl|look|vormgeving|montage|bewerking|versie|sfeer)\b|\b(?:stijl|look|vormgeving|sfeer)\b.*\b(?:anders|niet|andere)\b')
)
# Zo is het goed ("mooi einde", "niet korter maken", "ik vind de webcam mooi groot zo"): dan is er geen wens.
$script:WensTevreden = '\bniet te \w+ (?:en |of )?niet te \w+\b|\b(?:precies|lang|kort) genoeg\b|\b(?:goed zo|prima zo|mooi zo|top zo|zo laten|zo houden|niks aan doen|niets aan doen|blijf\w* zo)\b|\b(?:mooi|mooie|leuk|leuke|goed|goede|prima|top|perfect|perfecte|fijn|fijne) (?:\w+ )?(?:einde?|begin|start|lengte|webcam|zoom\w*|ondertitel\w*|effect\w*|hook\w*|tekst|bewerking|stijl|groot|klein|kort|lang)\b|\bniet (?:groter|kleiner|korter|langer|harder|zachter|sneller|eerder|later|minder|veranderen)\b'
function Zin-Wensen([string]$tekst) {
    $uit = [ordered]@{}
    # Hele zinnen: hier knipt een komma, "maar" of "want", maar niet "en".
    $s = (Opmerking-Normaal $tekst) -replace '\b(blijft|gaat) maar\b', '$1' -replace '\b(?:want|maar|alleen|omdat)\b', ',' -replace '\b(?:ook|iets|wat(?= (?:meer|minder|\w+er\b))|nog|heel|echt|gewoon|eigenlijk|juist|gewoonweg|hoor|dus|van mij|wel|best|toch|helemaal|al die|al dat|ietsje|een beetje|beetje)\b', ' '
    foreach ($z in @($s -split '[.,;:!?\r\n]+' | ForEach-Object { ($_ -replace '[^\p{L}\p{Nd} -]', ' ' -replace '\s+', ' ').Trim() } | Where-Object { $_ })) {
        if ($z -match $script:WensTevreden) { continue }
        foreach ($r in $script:WensZinnen) { if ($z -match $r[1]) { $o = ($r[0] -split ':')[0]; if (-not $uit.Contains($o)) { $uit[$o] = $r[0] } } }
    }
    # "Ik mis het stukje daarna" gaat over het eind, niet ook nog over de hele lengte.
    if ($uit.Contains('lengte') -and ($uit['einde'] -eq 'einde:1' -or $uit['begin'] -eq 'begin:1') -and $uit['lengte'] -eq 'lengte:1') { $uit.Remove('lengte') }
    return @($uit.Values)
}
# ---------- laatste stap: lijkt het op een zin die Kliplab kent? ----------
# opmerking-voorbeelden.txt heeft per regel een zin en de wens die erbij hoort (niets = geen wens, "leuke clip").
# Vergelijkt woorden en stukjes van woorden; zeldzame woorden tellen zwaarder. Lijkt niets er genoeg op, of lijken twee
# verschillende wensen er even veel op, dan: niets.
function Lijkt-Delen([string]$tekst) {
    $s = (Opmerking-Normaal $tekst) -replace '\b(?:de|het|een|er|dat|die|dit|is|van|ook|nog|wel|even|echt|gewoon|eigenlijk|hoor|dus|aub|graag|t|hem|hij|deze)\b', ' ' -replace '[^\w]+', ' '
    $d = @{}
    foreach ($w in @($s -split ' ' | Where-Object { $_.Length -gt 1 })) {
        $d['=' + $w] = 1.6
        $x = '_' + $w + '_'; for ($i = 0; $i -le $x.Length - 3; $i++) { $d[$x.Substring($i, 3)] = 0.5 }
    }
    return $d
}
$script:LijktKennis = $null
function Lijkt-Laad {
    $z = New-Object System.Collections.ArrayList; $df = @{}
    $p = Join-Path $PSScriptRoot 'opmerking-voorbeelden.txt'
    foreach ($r in $(if (Test-Path -LiteralPath $p) { [IO.File]::ReadAllLines($p) } else { @() })) {
        if (-not $r.Trim() -or $r.StartsWith('#')) { continue }
        $d = $r.Split('|'); $deel = Lijkt-Delen $d[0]
        foreach ($k in $deel.Keys) { $df[$k] = 1 + [int]$df[$k] }
        [void]$z.Add(@{ Wens = $(if ($d.Count -gt 1) { $d[1].Trim() } else { '' }); Deel = $deel; Lang = 0.0 })
    }
    $k = @{ Zinnen = $z; Df = $df; Aantal = [double]$z.Count }
    foreach ($x in $z) { $l = 0.0; foreach ($t in $x.Deel.Keys) { $g = $x.Deel[$t] * [Math]::Log(1 + $k.Aantal / $df[$t]); $l += $g * $g }; $x.Lang = [Math]::Sqrt($l) }
    return $k
}
function Lijkt-Op([string]$tekst) {
    if ($null -eq $script:LijktKennis) { $script:LijktKennis = Lijkt-Laad }
    $k = $script:LijktKennis
    if (-not $k.Zinnen.Count) { return @() }
    $q = Lijkt-Delen $tekst; $gew = @{}; $l = 0.0
    foreach ($t in $q.Keys) { $df = 1; if ($k.Df.ContainsKey($t)) { $df = $k.Df[$t] }; $gew[$t] = $q[$t] * [Math]::Log(1 + $k.Aantal / $df); $l += $gew[$t] * $gew[$t] }
    if ($l -le 0) { return @() }
    $l = [Math]::Sqrt($l); $per = @{}
    foreach ($x in $k.Zinnen) {
        $som = 0.0
        foreach ($t in $q.Keys) { if ($x.Deel.ContainsKey($t)) { $som += $gew[$t] * $x.Deel[$t] * [Math]::Log(1 + $k.Aantal / $k.Df[$t]) } }
        $v = $som / ($l * $x.Lang)
        if ($v -gt [double]$per[$x.Wens]) { $per[$x.Wens] = $v }
    }
    $rij = @($per.GetEnumerator() | Sort-Object Value -Descending)
    $script:LijktLaatst = $rij | Select-Object -First 3
    if (-not $rij.Count -or $rij[0].Value -lt $script:LijktGrens -or ($rij.Count -gt 1 -and $rij[0].Value - $rij[1].Value -lt 0.06)) { return @() }
    return @($rij[0].Key -split ' ' | Where-Object { $_ })
}
$script:LijktGrens = 0.45
# Dit herkent Kliplab wel, maar kan hij (nog) niet zelf. Dan hoor je waarom, en wat wel kan.
$script:WensKanNiet = @(
    @('\bniet (?:\w+ )?(?:posten|plaatsen|uploaden|online)\b|\bprive\b', 'Wil je deze clip niet online, kies dan Afkeuren. Dan post Kliplab hem niet vanzelf.'),
    @('\bmuziek\w*|\bliedje|\bnummer eronder', 'Muziek eronder zetten kan Kliplab niet zelf. Dat doe je bij het posten in TikTok of Instagram.'),
    @('\b(?:hoor\w*|horen|verstaan|verstaanbaar|praat\w*|stem\w*|microfoon|gesprek)\b.*\b(?:niet|slecht|zacht|zachtjes|amper|nauwelijks|moeilijk)\b|\bte (?:zacht|stil)\b|\b(?:spel|game)\w* ?geluid\w*|\bgeluid (?:\w+ )?te hard\b', 'Stemmen en spelgeluid zitten samen in de opname, dus Kliplab kan ze niet los harder of zachter zetten. Dat regel je in OBS voor de volgende stream.'),
    @('\b(?:naam|namen|woord\w*|ondertitel\w*|tekst)\b.*\b(?:verkeerd\w*|fout\w*|klop\w* niet|niet klop\w*|spel\w*fout\w*|anders geschreven)\b|\bspelfout\w*|\btypefout\w*', 'Een naam of woord dat fout in de ondertitels staat, zet je goed bij Instellingen, in het vak Namen in ondertitels. Daarna schrijft Kliplab het goed.'),
    @('\b(?:gelijk|synchroon|sync)\b|\bloop\w*\b.*\b(?:voor|achter)\b', 'De tijd van de ondertitels kan Kliplab nog niet verschuiven.'),
    @('\b(?:ondertitel\w*|tekst|letters)\b.*\b(?:hoger|lager|omhoog|omlaag|naar (?:boven|beneden)|in de weg|andere plek|verplaats\w*)\b', 'Ondertitels verplaatsen kan Kliplab nog niet, wel kleiner of groter maken: typ "ondertitels kleiner".'),
    @('\b(?:webcam\w*|camera|cam|gezicht\w*|hoofd\w*)\b.*\b(?:half|halve|deels|afgesneden|afgeknipt|valt eraf|buiten beeld)\b|\b(?:half|halve)\b.*\b(?:webcam\w*|camera|cam|gezicht\w*|hoofd\w*)\b', 'Kliplab zoekt je webcam bij Opnieuw maken opnieuw. Staat hij dan nog half in beeld, typ dan "hele beeld laten zien".'),
    @('\btitel\w*', 'De titel los aanpassen kan Kliplab nog niet. Bij het posten op Instagram en TikTok kun je hem zelf veranderen.'),
    @('\b(?:verkeerde|andere|foute|geen) (?:game|spel)\b|\b(?:game|spel) klopt niet\b', 'De game kies je zelf op de pc: kies de clip bij Clips, dan Aanpassen > Game kiezen.'),
    @('\b(?:kleur\w*|donker\w*|licht\w*|helder\w*|contrast)\b', 'De kleuren en het licht kan Kliplab nog niet los aanpassen. Een andere stijl wel: typ "andere stijl".'),
    @('\b(?:blur\w*|onherkenbaar|wazig|niet in beeld|niet zien)\b', 'Iemand onherkenbaar maken kan Kliplab niet. Keur de clip dan liever af.')
)
function Opmerking-KanNiet([string]$tekst) {
    $s = Opmerking-Normaal $tekst
    if ((Lees-Tijden $tekst).Midden) { return 'Een stuk uit het midden halen kan Kliplab nog niet. Het begin of het eind eraf wel: typ bijvoorbeeld "eerste 5 seconden eraf" of "stop bij 25 seconden".' }
    foreach ($r in $script:WensKanNiet) { if ($s -match $r[0]) { return $r[1] } }
    return ''
}

# "Top", "ziet er goed uit": je bent tevreden en vraagt niets. Alleen als er verder niets in staat.
function Opmerking-Tevreden([string]$tekst) {
    if (@(Lees-Opmerking $tekst).Count -or (Opmerking-KanNiet $tekst)) { return $false }
    $s = ((Opmerking-Normaal $tekst) -replace '[^\p{L}\p{Nd}]+', ' ').Trim()
    $goed = 'top|goed|goede|mooi|mooie|leuk|leuke|super|geweldig|geweldige|perfect|perfecte|prima|heerlijk|grappig|grappige|lachen|gaaf|vet|nice|goud|ok|oke|haha\w*'
    return ($s -match "\b(?:$goed)\b" -and $s -match "^(?:(?:$goed|ziet|er|uit|zo|is|dit|dat|deze|hij|die|clip|filmpje|echt|heel|erg|een|gewoon|vind|ik|het|hem|wel|top|ding|gedaan|gemaakt|gelukt|super|hoor|man) ?)+$")
}
# "Saai filmpje", "kan beter": je vindt de clip niets, maar zegt niet waarom. Dan denkt Kliplab er zelf over na (denkna).
$script:WensVaag = '\b(?:saai\w*|suf\w*|flauw\w*|slap|slecht\w*|stom\w*|waardeloos|vreselijk|verschrikkelijk|bagger|ruk|boeit|tegenvallend|valt tegen|langweilig|boring)\b|\b(?:niet|nooit) (?:\w+ ){0,2}(?:leuk\w*|grappig\w*|goed|spannend|boeiend\w*|interessant|bijzonder|beste|mooi\w*|top|sterk|geslaagd|gelukt)\b|\bgeen (?:\w+ )?(?:leuk\w*|goede?|grappig\w*|sterke?|mooie?|topper|succes)\b|\b(?:niks|niets) (?:aan|bijzonders|mee|van)\b|\bklopt (?:\w+ )?(?:niet|niks|niets)\b|\b(?:kan|kon|moet|mag|gewoon|veel) (?:\w+ )?beter\b|\bmaak\w*\b.*\bbeter\b|\bbedenk\b.*\b(?:iets|zelf|wat)\b'
function Opmerking-Vaag([string]$tekst) {
    $s = Opmerking-Normaal $tekst
    if ($s -match $script:WensTevreden -or (Opmerking-KanNiet $tekst)) { return $false }
    $s = $s -replace '\b(?:niet|nooit) (?:\w+ )?(?:saai\w*|slecht\w*|stom\w*|flauw\w*|verkeerd|beter)\b', ' ' -replace '\b(?:niks|niets) (?:op )?aan (?:te )?(?:doen|veranderen|merken)\b', ' '
    return ($s -match $script:WensVaag)
}

function Wens-Schoon([string]$tekst) {
    $s = Opmerking-Normaal $tekst
    $s = $s -replace '\b(?:ook|iets|wat|nog|heel|echt|gewoon|veel(?= te\b)|een beetje|beetje)\b', ' '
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
            if ($r -lt 0 -or $z -match $script:WensLelijk -or $z -match '\b(?:ander\w*|beter|past niet|klopt niet|slaat|te lang|cringe|clickbait|saai\w*|wissel\w*)\b') { return 'hookanders:1' }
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
# De opmerking als lijst wensen (zonder dubbele): eerst per zinsdeel, dan wat je met een hele zin of met een tijd zegt.
# Spreekt hij zichzelf tegen, dan telt het laatste.
function Lees-Opmerking([string]$tekst) {
    $uit = [ordered]@{}
    if (-not ([string]$tekst).Trim()) { return @() }
    $t = Lees-Tijden $tekst
    foreach ($w in @(Deel-Wensen $tekst)) { $uit[($w -split ':')[0]] = $w }
    foreach ($w in @(Zin-Wensen $tekst)) { $o = ($w -split ':')[0]; if (-not $uit.Contains($o)) { $uit[$o] = $w } }
    # Een tijd is het duidelijkst, die wint.
    if ($t.Voor) { $uit['begin'] = 'begin:' + [Math]::Sign($t.Voor) }
    if ($t.Na) { $uit['einde'] = 'einde:' + [Math]::Sign($t.Na) } elseif ($t.Stop) { $uit['einde'] = 'einde:-1'; $uit.Remove('lengte') }
    if ($t.Midden) { $uit.Remove('lengte') }              # een stuk uit het midden kan niet, en zomaar korter vroeg je niet
    if ($t.Erbij) { $uit['lengte'] = 'lengte:' + [Math]::Sign($t.Erbij) }
    elseif ($t.TeKort) { $uit['lengte'] = 'lengte:1' } elseif ($t.TeLang) { $uit['lengte'] = 'lengte:-1' }
    elseif ($t.Duur) { if ($t.Max -or $t.Duur -le 25) { $uit['lengte'] = 'lengte:-1' } else { $uit['lengte'] = 'lengte:1' } }
    # "Het gesprek ging nog door, je mist het einde": langer en later stoppen is een wens. Zonder ondertitels geen maat.
    if ($uit.Contains('ondertitels')) { $uit.Remove('tekst') }
    if ($uit.Contains('hookanders')) { $uit.Remove('hook') }
    if (-not $uit.Count) { foreach ($w in @(Lijkt-Op $tekst)) { $uit[($w -split ':')[0]] = $w } }
    if (-not $uit.Count -and (Opmerking-Vaag $tekst)) { $uit['denkna'] = 'denkna:1' }
    return @($uit.Values | Where-Object { $script:WensNamen.Contains($_) })
}
function Deel-Wensen([string]$tekst) {
    $uit = [ordered]@{}
    $open = @(); $vorigeR = 0; $vorigeSoort = ''; $laatsteOw = @()
    foreach ($z in @(Wens-Schoon $tekst)) {
        # "niet langer", "niet kleiner": zo is het goed.
        if ($z -match '\bniet (?:groter|kleiner|korter|langer|harder|zachter|sneller|eerder|later|minder)\b') { $open = @(); $vorigeR = 0; continue }
        $rest = $z
        if ($rest -match '\bgeluid\w*\b.*\b(?:bij|van|met|tijdens)\b.*zoom') { $rest = ($rest -replace '\w*zoom\w*', ' ') -replace '\bgeluid\b', 'geluidje' }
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
            # "Onze gezichten zijn het leukst, maak die groter": die = waar het net over ging.
            if (-not $w -and $r -and $laatsteOw.Count -and ($z -match '\b(?:die|ze|deze)\b' -or $z -match $script:WensGroter -or $z -match $script:WensKleiner -or $z -match '^(?:is |zijn |gebeurt |wel |alleen )*te (?:vaak|veel)$')) {
                foreach ($o in $laatsteOw) { $w = Wens-Van $o ($o + ' ' + $z) $r; if ($w) { $uit[($w -split ':')[0]] = $w } }
            }
            if (-not $w) {
                if ($z -match '\b(?:korter\w*|inkorten|langdradig|te lang\w*|minder lang|geen lange|niet (?:zo|te) lang)\b|\bduurt\b.*\blang\b') { $uit['lengte'] = 'lengte:-1' }
                elseif ($z -match '\blangere?\b(?! in beeld)|\b(?:te kort\w*|minder kort|verlengen|niet (?:zo|te) kort|te snel (?:voorbij|afgelopen|klaar))\b') { $uit['lengte'] = 'lengte:1' }
            }
            $open = @(); $vorigeR = 0; continue
        }
        $iets = $false; $laatsteOw = @($ow | Where-Object { $_ -in 'tekst', 'webcam', 'hook', 'zoom', 'geluid', 'effecten' })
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
# De tijden die je noemde in gewone taal, bijvoorbeeld "45 seconden lang".
function Tijd-Tekst($t) {
    if (-not $t) { return '' }
    $sec = { param($n) $(if ([Math]::Abs($n) -eq 1) { '1 seconde' } else { [string][Math]::Abs($n) + ' seconden' }) }
    $u = @()
    if ($t.Duur) { $u += $(if ($t.Max) { 'hooguit ' } else { 'ongeveer ' }) + (& $sec $t.Duur) + ' lang' }
    if ($t.Erbij) { $u += (& $sec $t.Erbij) + $(if ($t.Erbij -gt 0) { ' langer' } else { ' korter' }) }
    if ($t.Voor) { $u += (& $sec $t.Voor) + $(if ($t.Voor -gt 0) { ' eerder beginnen' } else { ' van het begin eraf' }) }
    if ($t.Na) { $u += (& $sec $t.Na) + $(if ($t.Na -gt 0) { ' langer doorgaan aan het eind' } else { ' van het eind eraf' }) }
    elseif ($t.Stop) { $u += 'stoppen bij ' + (& $sec $t.Stop) }
    return ($u -join ', ')
}
# De wensen in gewone taal, met de tijd erbij als je die noemde (in plaats van "langere clips" dan "45 seconden lang").
function Wens-Uitgelegd($wensen, $t) {
    $w = @($wensen | Where-Object { $_ })
    if ($t) {
        if ($t.Duur -or $t.Erbij) { $w = @($w | Where-Object { $_ -notlike 'lengte:*' }) }
        if ($t.Voor) { $w = @($w | Where-Object { $_ -notlike 'begin:*' }) }
        if ($t.Na -or $t.Stop) { $w = @($w | Where-Object { $_ -notlike 'einde:*' }) }
    }
    return (@(@((Tijd-Tekst $t), (Wens-Tekst $w)) | Where-Object { $_ }) -join ', ')
}
# Voor het briefje aan maak-staand: "duur:45,max:1,voor:-4,na:10,erbij:15,stop:25".
function Briefje-Tijden([string]$tekst) {
    $t = Lees-Tijden $tekst
    return (@(foreach ($k in 'Duur', 'Voor', 'Na', 'Erbij', 'Stop') { if ($t[$k]) { $k.ToLowerInvariant() + ':' + $t[$k] } }) + $(if ($t.Duur -and $t.Max) { 'max:1' }) -join ',')
}
function Wens-Tekst($wensen) { return (@(@($wensen) | Where-Object { $_ -and $script:WensNamen.Contains([string]$_) } | ForEach-Object { $script:WensNamen[[string]$_] }) -join ', ') }
# Wat Kliplab met je opmerking doet, in gewone taal (op de pc onder de knoppen, op de telefoon bij de clip).
function Opmerking-Uitleg([string]$tekst, $wensen, [string]$keuze) {
    if (-not ([string]$tekst).Trim()) { return '' }
    $opnieuw = 'hook', 'rustig', 'opnieuw' -contains $keuze
    if ($keuze -eq 'opnieuw' -and (Opmerking-Tevreden $tekst)) { return 'Je lijkt tevreden, dus er is geen nieuwe versie gemaakt. Kies Goed als hij zo mag. Toch een andere versie? Kies Opnieuw maken zonder tekst, of typ wat er anders moet.' }
    $w = $(if ($opnieuw) { Wens-Uitgelegd $wensen (Lees-Tijden $tekst) } else { Wens-Tekst $wensen })
    if (@($wensen) -contains 'denkna:1') {
        if ($opnieuw) { return 'Je zegt niet wat er anders moet, dus Kliplab denkt er zelf over na en komt met een andere versie.' }
        return 'Je opmerking is bewaard. Wil je een betere versie van deze clip, kies dan Opnieuw maken: dan denkt Kliplab zelf na over wat er beter kan.'
    }
    if (@($wensen) -contains 'chat:-1') {
        $h = ' Nooit een chatbericht in beeld? Zet dan het vinkje uit bij Viraal > Clip-recept.'
        if ($opnieuw) { return ('Begrepen: ' + $w + '. Dat van het chatbericht geldt alleen voor deze clip.' + $h) }
        return ('Kies Opnieuw maken, dan gaat het chatbericht uit deze clip.' + $h)
    }
    if (-not $w) {
        $kan = Opmerking-KanNiet $tekst
        if ($kan -like 'Wil je deze clip niet online*' -and $keuze -eq 'afkeuren') { return 'Afgekeurd: Kliplab post deze clip niet vanzelf.' }
        if ($kan) { return $kan }
        return ('Dit begreep Kliplab niet. Je opmerking is wel bewaard' + $(if ($opnieuw) { ', en Kliplab bedenkt nu zelf een andere versie' } else { '' }) + '. Zeg het eens anders, bijvoorbeeld: ' + $script:OpmerkingVoorbeeld + '.')
    }
    if ($opnieuw) { return ('Begrepen: ' + $w + '. In de nieuwe versie, en Kliplab let er voortaan op.') }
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
            if ($d[0] -in 'stijlanders', 'denkna', 'chat') { continue }                  # gaat alleen over die ene clip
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
        foreach ($x in @($k.Wensen | Where-Object { $_ })) { $d = ([string]$x) -split ':'; if ($d[0] -notin 'hookanders', 'stijlanders', 'denkna', 'chat') { $w[$d[0]] = [int]$d[1] } }
    }
    foreach ($x in @($nu | Where-Object { $_ })) { $d = ([string]$x) -split ':'; $w[$d[0]] = 2 * [int]$d[1] }
    return (@($w.Keys | ForEach-Object { $_ + ':' + $w[$_] }) -join ',')
}
# ---------- wat er met je opmerking gebeurde ----------
# Zelf nagedacht (denkna): wat viraal.py aan het stuk veranderde ("begin:6", "staart:8", "af", "ander"), in gewone taal.
function Denk-Tekst($redenen, [double]$oudDuur, [double]$nieuwDuur) {
    $u = @()
    foreach ($r in @($redenen | Where-Object { $_ })) {
        $d = ([string]$r) -split ':'; $sec = $(if ($d.Count -gt 1) { $d[1] + ' seconden' } else { '' })
        switch ($d[0]) {
            'begin' { $u += 'in de eerste ' + $sec + ' gebeurde weinig, die zijn eraf' }
            'staart' { $u += 'de laatste ' + $sec + ' voegden weinig toe, die zijn eraf' }
            'af' { $u += 'het gesprek was nog niet klaar, dat staat er nu helemaal op' }
            'ander' { $u += 'vlakbij zat een sterker stuk, dat staat er nu op' }
        }
    }
    if (-not $u.Count) { return 'Nagedacht: een beter stuk zat er niet in, dus het moment is hetzelfde. Wel een andere stijl en hooktekst.' }
    $van = $(if ($oudDuur -gt 0 -and $nieuwDuur -gt 0) { ' (van ' + [Math]::Round($oudDuur) + ' naar ' + [Math]::Round($nieuwDuur) + ' seconden)' } else { '' })
    return ('Nagedacht: ' + ($u -join '; ') + $van + '. Ook een andere stijl en hooktekst.')
}
# Na het opnieuw maken: wat is er echt veranderd? $oud en $nieuw = info.json van de vorige en de nieuwe versie,
# $wensen = "lengte:2" enz. uit het briefje. Geeft gewone taal, ook als iets niet lukte ($reden).
function Wens-Gedaan($wensen, [double]$oudDuur, [double]$nieuwDuur, [string]$reden = '') {
    $w = @($wensen | Where-Object { $_ }); $u = @()
    $lengte = @($w | Where-Object { $_ -match '^(?:lengte|begin|einde):' }).Count
    if ($lengte -and $oudDuur -gt 0 -and $nieuwDuur -gt 0) {
        $o = [Math]::Round($oudDuur); $n = [Math]::Round($nieuwDuur)
        if ($o -eq $n) { $u += 'de clip is even lang gebleven (' + $n + ' seconden)' } else { $u += 'van ' + $o + ' naar ' + $n + ' seconden' }
    }
    # Even lang gebleven en alleen om minder gevraagd: dan is er niets van het begin of het eind af.
    $niets = $lengte -and $oudDuur -gt 0 -and [Math]::Round($oudDuur) -eq [Math]::Round($nieuwDuur) -and -not @($w | Where-Object { $_ -match '^(?:lengte|begin|einde):[1-9]' }).Count
    $rest = Wens-Tekst @($w | Where-Object { $_ -notmatch '^lengte:' -and -not ($niets -and $_ -match '^(?:begin|einde):') })
    if ($rest) { $u += $rest }
    $t = $(if ($u.Count) { 'Gedaan: ' + ($u -join ', ') + '.' } else { '' })
    if ($reden) { $t = ($t + ' ' + $reden).Trim() }
    return $t
}
