# Kliplab: een eigen titel voor elke clip, zonder Claude of andere AI.
# Gebruikt door maak-staand.ps1 (nieuwe clips) en voor clips die nog de oude vaste titel hebben
# ("Weer een moment uit de stream!").
#
# Zo komt de titel tot stand:
#  1. Een zin die in de clip gezegd wordt (uit de ondertitels), zoals clipkanalen dat doen: "Nee, niet SCHIETEN!".
#     Alleen hele zinnen die Whisper zeker verstond, zonder scheldwoorden, niet te lang en niet alleen "uh ja".
#     En alleen een zin waar iets in zit: een uitroep, een vraag of een sterk woord. Een vlakke zin ("Naar links
#     draaien.") wordt geen titel. Het belangrijkste woord (kernwoord of uitroep) in hoofdletters.
#  2. Geen bruikbare zin: een titel die past bij wat er gebeurt (de soort moment uit de momentzoeker: dood met
#     reactie, lachen of gillen, praten met andere spelers, druk gesprek), soms met de game erin.
# Zolang het kan is elke titel anders dan de titels die al in de clipsmap staan. Zijn ze allemaal gebruikt, dan komt de
# titel terug die het langst geleden is. Per clip ligt de keuze vast (zelfde clip = zelfde titel), zodat opnieuw maken
# niet steeds iets anders geeft.

$script:OudeVasteTitel = 'Weer een moment uit de stream!'

# Vulwoorden: een zin met alleen deze woorden zegt niets.
$script:TitelVul = @('uh', 'uhm', 'eh', 'ehm', 'ehh', 'hm', 'hmm', 'mm', 'mmm', 'ah', 'oh', 'o', 'ja', 'jaa', 'ok', 'oke', 'okay',
    'oké', 'nou', 'dus', 'zo', 'en', 'maar', 'of', 'de', 'het', 'een', 'is', 'ik', 'je', 'jij', 'we', 'wij', 'hij', 'ze', 'die', 'dat',
    'dit', 'er', 'in', 'op', 'te', 'van', 'met', 'om', 'aan', 'ook', 'wel', 'nog', 'al', 'toch', 'even', 'gewoon', 'he', 'hè', 'hé')
# Woorden waar een clipper op let (uitroepen, schrik).
$script:TitelSterk = @('help', 'dood', 'wow', 'omg', 'boem', 'nooit', 'kapot', 'rennen', 'ren', 'schiet', 'schieten', 'nee', 'neee',
    'nooo', 'jaaa', 'wat', 'waarom', 'hoe', 'wie', 'stop', 'wacht', 'weg', 'snel', 'gek', 'serieus', 'echt',
    'doodgemaakt', 'doodgeschoten', 'neergeschoten', 'ontploft', 'ergste', 'raar', 'bizar', 'bang', 'ruzie', 'grap')
# Sterke woorden die in een gewone zin niets zeggen. Ze maken van een vlakke zin geen titel ("Ja, dat is wat ik wist.")
# en komen niet in hoofdletters ("Dat is WAT ik wist").
$script:TitelZacht = @('wat', 'waarom', 'hoe', 'wie', 'echt', 'weg', 'snel')

# Een zin die hierop eindigt is niet af ("Het is een ultra hardcore server en."). De tweede lijst telt alleen als er
# ook geen ! of ? achter staat ("Ga je mee of?" is wel af). Niet in de lijst: woorden waar een gewone zin op kan
# eindigen ("Dan moet je erachter door.", "Zeg het maar.").
$script:TitelNooitEind = @('de', 'omdat', 'doordat', 'zodat', 'terwijl', 'hoewel', 'want', 'mijn', 'onze', 'tussen')
$script:TitelHalfEind = @('en', 'of', 'als', 'een', 'het', 'dus', 'te', 'met', 'naar', 'zonder', 'jouw', 'haar', 'die',
    'uh', 'uhm', 'eh', 'ehm', 'zoals')
# Past niet in een titel van een gezinsvriendelijk kanaal (staat wel gewoon in de ondertitels).
$script:TitelNiet = '(?i)(?<!\p{L})(neuk|seks|porno)'

# Vaste keuze per tekst (zelfde clip = zelfde keuze).
function ClipTitel-Getal([string]$tekst) {
    $som = 0; foreach ($ch in $tekst.ToCharArray()) { $som = ($som * 31 + [int]$ch) % 1000003 }
    return $som
}
# Sleutel om titels te vergelijken: kleine letters, alleen letters en cijfers.
function ClipTitel-Sleutel([string]$titel) {
    return ((([string]$titel).ToLower()) -replace '[^\p{L}\p{Nd}]', '')
}
function ClipTitel-Vorm([string]$w) { return ((([string]$w).ToLower()) -replace '[^\p{L}\p{Nd}*]', '') }

# Namen en woorden die de streamer kent (maak-staand.ps1 vult dit: de namenlijst, het kanaal en de games).
$script:TitelBekend = @{}
# Staat er midden in de zin een naam die niet in die lijst staat? Zo'n naam is vaak verkeerd verstaan (27 december:
# "Ja, wat denk je dat die denkt, Tarek?" stond als titel bij een clip; andere spraakmodellen hoorden daar "Tadik" of "dadelijk").
function ClipTitel-OnbekendeNaam($ruw) {
    $ruw = @($ruw)
    for ($i = 1; $i -lt $ruw.Count; $i++) {
        $w = ([string]$ruw[$i]) -replace '^\P{L}+', ''
        if ($w -cnotmatch '^\p{Lu}\p{L}*\p{Ll}') { continue }
        $v = ClipTitel-Vorm $w
        # Een uitroep ("Wat Help!") is geen naam.
        if ($script:TitelBekend.ContainsKey($v) -or $script:TitelSterk -contains $v -or $script:TitelVul -contains $v) { continue }
        return $true
    }
    return $false
}

# Titels per soort moment. {game} wordt de game; staat er geen game, dan worden die titels overgeslagen.
# Alleen beloftes die bij die soort echt kloppen (bij "dood met reactie" gaat er echt iets mis).
$script:TitelSjablonen = [ordered]@{
    'dood met reactie' = @(
        'Dit liep NIET goed af', 'Eén seconde niet opletten...', 'Hoe ging dit zo snel mis?!', 'De reactie zegt genoeg',
        'Daar ging het helemaal mis', 'Wie zag dit aankomen?', 'Dit had niemand verwacht', 'Zo snel kan het gaan in {game}',
        '{game} kent geen genade', 'Van rustig naar game over in seconden', 'Even niet opgelet en BAM',
        'Dit ging net iets te snel', 'Welke fout zie jij?', 'Zo wil je {game} niet spelen', 'En toen was het voorbij',
        'Dit was het plan niet', 'Wat ging hier mis?')
    'lachen of gillen' = @(
        'Hier kwam niemand meer bij', 'Probeer niet te lachen', 'Wie gilt hier zo hard?!', 'Dit gelach is besmettelijk',
        'Waarom was dit ZO grappig?', 'Niet normaal hoe hard hier gelachen werd', 'Het geluid van pure paniek',
        'Lachen, gillen en {game}', 'Deze lachbui in {game}...', 'Dit klinkt als pure chaos', 'Volume omlaag voor deze',
        'Gillen tot het niet meer kan', 'Hier ging iedereen stuk')
    'praten met anderen' = @(
        'Wat zei die speler nou?!', 'Toen een vreemde ons aansprak...', 'Praten met onbekenden in {game}',
        'Deze medespeler had iets te zeggen', 'Wie is deze speler?!', 'Een random speler komt erbij',
        'Dit gesprek had niemand verwacht', 'Spelers ontmoeten in {game}', 'Zo reageer je op een vreemde',
        'Onverwacht bezoek in {game}', 'Wat moet je hier nou op zeggen?', 'Wie kom je allemaal tegen in {game}?',
        'Even kletsen met een onbekende', 'Zou jij deze speler vertrouwen?')
    'druk gesprek met elkaar' = @(
        'Overleggen? Nou, zo dus', 'Teamwork op z''n best... of niet', 'Wie heeft er hier gelijk?',
        'Dit gesprek ging alle kanten op', 'Ruzie of teamwork? Zeg het maar', 'Zo maak je een plan in {game}',
        'Samen {game} spelen, zo gaat dat', 'Iedereen praat, niemand luistert', 'Het plan was zo goed...',
        'Dit was niet de afspraak', 'Eerlijk, wie heeft hier gelijk?', 'Overleg zoals alleen wij dat doen',
        'Aan wiens kant sta jij?', 'Zo gaat overleg bij ons')
    'algemeen' = @(
        'Dit moment wil je niet missen', 'Wacht tot je dit ziet', 'Hier ging het helemaal los', 'Kijk tot het einde...',
        'Dit gebeurt er als wij {game} spelen', 'Een typisch {game}-moment', 'Zo gaat het er hier aan toe',
        'Dit verwacht je niet in {game}', 'Gewoon weer een normale dag in {game}', 'Dit moest gedeeld worden',
        'Had jij dit zien aankomen?', 'Dit moet je gezien hebben', 'Dit was niet de bedoeling',
        'Wat zou jij gedaan hebben?', 'En toen gebeurde dit', 'Dit krijg je als wij samen gamen', 'Zeg jij het maar...')
    # Geen lach of gil gehoord: een titel die niets belooft wat de clip niet laat zien.
    'rustig' = @(
        'Zomaar een stukje {game}', 'Wat zou jij hier doen?', 'Zo spelen wij {game}', 'Kijk even met ons mee',
        'Een rustig moment in {game}', 'Hoe had jij dit gedaan?', 'Even meekijken met de stream', 'Tussendoor in {game}',
        'Wat vind jij hiervan?', 'Herken je dit?', 'Een stukje uit onze stream', 'Dit hoort er ook bij',
        'Zo ziet een avondje {game} eruit', 'Wat zou jouw volgende stap zijn?', 'Gewoon samen {game} spelen',
        'Kijk je even mee?', 'Zou jij dit ook zo doen?', 'Samen achter dezelfde game',
        'Wat zouden jullie kiezen?')
}
# Hookteksten zonder Claude: per soort moment en per soort hooktekst. Zo weet Kliplab welke soort hooktekst een clip kreeg
# en leert het welke soort in de eerste 3 seconden werkt. Net als bij de titels alleen beloftes die bij het moment kloppen.
$script:HookTeksten = @{
    'dood met reactie' = @{
        vraag      = @('Wie zag dit aankomen?', 'Hoe ging dit zo snel mis?', 'Welke fout zie jij?', 'Wat ging hier mis?', 'Had jij dit overleefd?')
        schok      = @('Dit liep NIET goed af', 'En toen was het over', 'Even niet opgelet en BAM', 'Daar ging het helemaal mis', 'Van rustig naar game over')
        uitspraak  = @('{game} kent geen genade', 'Zo wil je {game} niet spelen', 'Dit was gewoon oneerlijk', 'De reactie zegt genoeg', 'Dit telt niet, vinden wij')
        herkenning = @('Als je één seconde niet oplet', 'Elke gamer kent dit moment', 'Als het nét goed leek te gaan', 'Zo snel kan het gaan in {game}', 'Als je te zelfverzekerd wordt')
    }
    'lachen of gillen' = @{
        vraag      = @('Waarom was dit ZO grappig?', 'Wie gilt hier zo hard?', 'Hou jij het droog?', 'Hoor je dit gelach?', 'Wat gebeurde hier nou?')
        schok      = @('Hier kwam niemand meer bij', 'Volume omlaag voor deze', 'Dit klinkt als pure chaos', 'Hier ging iedereen stuk', 'Dit gelach stopte niet meer')
        uitspraak  = @('Probeer niet te lachen', 'Dit gelach is besmettelijk', 'Niemand houdt het hier droog', 'Zo klinkt {game} bij ons', 'Harder lachen kan bijna niet')
        herkenning = @('Als je niet meer kunt stoppen', 'Als je samen de slappe lach krijgt', 'Zo klinkt gamen met z''n allen', 'Als de buren je horen gamen', 'Iedereen kent zo''n lachbui')
    }
    'praten met anderen' = @{
        vraag      = @('Wat zei die speler nou?', 'Wie is deze speler?', 'Wat zou jij terugzeggen?', 'Kun je deze speler vertrouwen?', 'Wat moet je hier op zeggen?')
        schok      = @('Toen sprak iemand ons aan', 'Onverwacht bezoek in {game}', 'Dit gesprek had niemand verwacht', 'En ineens praat er iemand mee')
        uitspraak  = @('Deze speler had iets te zeggen', 'Vreemden maken {game} leuker', 'Zo reageer je op een vreemde', 'Praten helpt soms echt')
        herkenning = @('Als een vreemde begint te praten', 'Als iemand je microfoon hoort', 'Zo ontmoet je mensen in {game}', 'Elke gamer kent zo''n speler')
    }
    'druk gesprek met elkaar' = @{
        vraag      = @('Wie heeft hier gelijk?', 'Ruzie of teamwork?', 'Wat was het plan ook alweer?', 'Bij wie hoor jij?', 'Luistert er hier iemand?')
        schok      = @('Dit was NIET de afspraak', 'Iedereen praat, niemand luistert', 'Dit gesprek ging alle kanten op', 'Het plan hield niet lang stand')
        uitspraak  = @('Teamwork op z''n best... of niet', 'Overleggen? Zo dus', 'Een plan maken kunnen we niet', 'Samen {game} spelen is een vak')
        herkenning = @('Als niemand naar je luistert', 'Als iedereen de leiding heeft', 'Zo gaat overleg in {game}', 'Als het plan al vergeten is', 'Elk team heeft dit gesprek')
    }
    'algemeen' = @{
        vraag      = @('Had jij dit zien aankomen?', 'Wat zou jij hier doen?', 'Wat vind jij hiervan?', 'Hoe had jij dit gedaan?')
        schok      = @('Dit was niet de bedoeling', 'Dit verwacht je niet in {game}', 'Dit ging anders dan gedacht')
        uitspraak  = @('Dit moest gedeeld worden', 'Dit moment wil je niet missen', 'Zo spelen wij {game}')
        herkenning = @('Een typisch {game}-moment', 'Gewoon weer een dag in {game}', 'Zo gaat het er hier aan toe', 'Herken je dit?')
    }
    # Geen lach of gil gehoord: niets beloven wat de clip niet laat zien. Een schok past hier dus nooit.
    'rustig' = @{
        vraag      = @('Wat zou jij hier doen?', 'Hoe had jij dit gedaan?', 'Wat vind jij hiervan?', 'Kijk je even mee?')
        uitspraak  = @('Zo spelen wij {game}', 'Dit hoort er ook bij', 'Rustig aan kan ook in {game}')
        herkenning = @('Herken je dit?', 'Een rustig moment in {game}', 'Zo ziet gamen er meestal uit')
    }
}
# Kies een hooktekst: @{ Tekst; HookSoort }. Is er bij dit moment geen tekst (meer) van de gevraagde soort, dan de volgende
# soort. $gebruikt: sleutels die niet terug mogen komen. $liever: sleutels om te mijden als dat kan (clips die klaarstaan).
function Kliplab-HookTekst([string]$soort, [string]$hookSoort, [string]$game, [string]$naam, $gebruikt, $liever = @{}) {
    $volg = @('vraag', 'schok', 'uitspraak', 'herkenning'); $i = [Math]::Max(0, [Array]::IndexOf($volg, $hookSoort))
    if (-not $script:HookTeksten.ContainsKey($soort)) { $soort = 'algemeen' }
    $g = ($game -replace '\s+', ' ').Trim(); $start = ClipTitel-Getal ($naam + ' hooktekst')
    foreach ($streng in $true, $false) {
        for ($k = 0; $k -lt 4; $k++) {
            $hs = $volg[($i + $k) % 4]
            # Eerst alle teksten van de gevraagde soort proberen, ook als een andere clip hem al heeft: de soort telt voor het meten.
            if ($streng -and $k -gt 0) { break }
            $l = @(@($script:HookTeksten[$soort][$hs]) | Where-Object { $_ -and ($g -or $_ -notmatch '\{game\}') } | ForEach-Object { $_.Replace('{game}', $g) })
            for ($j = 0; $j -lt $l.Count; $j++) {
                $t = $l[($start + $j) % $l.Count]; $s = ClipTitel-Sleutel $t
                if ($gebruikt.ContainsKey($s) -or ($streng -and $liever.ContainsKey($s))) { continue }
                return @{ Tekst = $t; HookSoort = $hs }
            }
        }
    }
    return $null
}
# De momentzoeker kan een clip "lachen of gillen" noemen terwijl er in de clip zelf geen lach of gil gehoord is
# (keuze "rustig" uit viraal.py). Dan geen titel of hooktekst over een lachbui.
function ClipTitel-Soort([string]$soort, [string]$keuze) {
    if ($soort -eq 'lachen of gillen' -and $keuze -eq 'rustig') { return 'rustig' }
    return $soort
}
$script:TitelEmoji = @{
    'dood met reactie' = 0x1F480; 'lachen of gillen' = 0x1F602; 'praten met anderen' = 0x1F4AC; 'druk gesprek met elkaar' = 0x1F4AC
}
function ClipTitel-Emoji([string]$soort) {
    $code = 0x1F3AE
    if ($script:TitelEmoji.ContainsKey($soort)) { $code = $script:TitelEmoji[$soort] }
    return [char]::ConvertFromUtf32($code)
}

# De woorden die in de clip vallen, met de tijden in de nieuwe clip (na de teaser). Elk woord houdt ook:
#  p       : hoe zeker Whisper was (0 tot 1), als dat bekend is
#  pauze   : seconden stilte voor dit woord in de opname. Kliplab knipt stiltes weg, dus aan de nieuwe tijden is
#            later niet meer te zien waar een zin ophield.
#  midden  : dit woord hoort bij de zin van het woord ervoor;  vervolg : na dit woord loopt de zin nog door.
#            Begint of stopt de clip midden in een zin, dan is dat hieraan te zien.
function Clip-Woorden($alle, [double]$start, [double]$eind, [double]$teaserLen) {
    $uit = New-Object System.Collections.ArrayList
    $alle = @(@($alle) | Where-Object { $null -ne $_ })
    $stop = '[.!?' + [char]0x2026 + ']$'
    $vorige = $null; $laatste = $null
    foreach ($w in $alle) {
        $ws = [double]$w.s; $we = [double]$w.e
        $pauze = 99.0; if ($null -ne $vorige) { $pauze = [Math]::Round($ws - [double]$vorige.e, 2) }
        $wie = $(if ($w.PSObject.Properties['wie'] -and $w.wie) { [int]$w.wie } else { 0 })
        $wieV = $(if ($null -ne $vorige -and $vorige.PSObject.Properties['wie'] -and $vorige.wie) { [int]$vorige.wie } else { 0 })
        $midden = ($null -ne $vorige -and $wie -eq $wieV -and $pauze -lt 0.8 -and ([string]$vorige.w).Trim() -notmatch $stop)
        if ($null -ne $laatste) { $laatste.vervolg = $midden; $laatste = $null }
        $vorige = $w
        if ($ws -lt $start - 0.05 -or $ws -ge $eind) { continue }
        $nieuw = [pscustomobject]@{ w = [string]$w.w; s = $teaserLen + [Math]::Max(0.0, $ws - $start); e = $teaserLen + ([Math]::Min($eind, $we) - $start)
            p = $(if ($w.PSObject.Properties.Name -contains 'p') { $w.p } else { $null }); pauze = $pauze; midden = $midden; vervolg = $false; wie = $wie }
        [void]$uit.Add($nieuw); $laatste = $nieuw
    }
    return , $uit
}

# Zinnen uit de ondertitels: een zin stopt bij . ! ? of bij een pauze van 0,8 s of meer (in de opname, als die
# bekend is; anders in de clip).
function ClipTitel-Zinnen($woorden) {
    $uit = New-Object System.Collections.ArrayList
    $huidig = New-Object System.Collections.ArrayList
    $vorige = $null
    foreach ($w in @($woorden)) {
        if ($null -eq $w) { continue }
        $t = ([string]$w.w).Trim(); if (-not $t) { continue }
        $stil = 0.0
        if ($vorige) { $stil = [double]$w.s - [double]$vorige.e }
        if ($w.PSObject.Properties.Name -contains 'pauze') { $stil = [double]$w.pauze }
        $ander = ($vorige -and $w.PSObject.Properties['wie'] -and $vorige.PSObject.Properties['wie'] -and $w.wie -ne $vorige.wie)     # iemand anders praat
        if ($vorige -and $huidig.Count -and ($stil -ge 0.8 -or $ander)) { [void]$uit.Add(@($huidig.ToArray())); $huidig.Clear() }
        [void]$huidig.Add($w); $vorige = $w
        if ($t -match '[.!?' + [char]0x2026 + ']$') { [void]$uit.Add(@($huidig.ToArray())); $huidig.Clear() }
    }
    if ($huidig.Count) { [void]$uit.Add(@($huidig.ToArray())) }
    return , @($uit.ToArray())
}

# Is dit een halve zin? De clip begint of stopt er middenin, of het laatste woord vraagt om een vervolg.
function ClipTitel-IsHalf($zin) {
    $zin = @($zin); if (-not $zin.Count) { return $true }
    $a = $zin[0]; $z = $zin[$zin.Count - 1]
    if ($a.PSObject.Properties.Name -contains 'midden' -and $a.midden) { return $true }
    if ($z.PSObject.Properties.Name -contains 'vervolg' -and $z.vervolg) { return $true }
    $eind = ''; foreach ($w in $zin) { $v = ClipTitel-Vorm ([string]$w.w); if ($v) { $eind = $v } }
    if ($script:TitelNooitEind -contains $eind) { return $true }
    return (([string]$z.w).Trim() -notmatch '[!?]$' -and $script:TitelHalfEind -contains $eind)
}

# Is deze tekst af genoeg voor een titel? Op 41 echte clips (20 tot en met 24 december) waren alle 7 citaten zonder
# . ! of ? aan het eind half of onzin ("Losgeslagen 25, net zoals", "Krik in die bek"). Ook niet af: een zin die
# wegsterft ("Beetje net zoals..."), een streepje waar de spreker opnieuw begint ("Close the - raise the gate!") en
# een woord dat in stukken is geknipt ("knock -out").
function ClipTitel-IsAf([string]$tekst) {
    $t = $tekst.Trim()
    if ($t -notmatch '[.!?]$' -or $t -match ('(\.\.|' + [char]0x2026 + ')[!?]?$')) { return $false }
    if ($t -match '\s-' -or $t -match $script:TitelNiet) { return $false }
    $eind = ClipTitel-Vorm (@($t -split '\s+')[-1])
    if ($script:TitelNooitEind -contains $eind) { return $false }
    return ($t -match '[!?]$' -or $script:TitelHalfEind -notcontains $eind)
}

# De beste zinnen om als titel te gebruiken, de beste eerst. Elke zin: Tekst (al opgemaakt), Score en Pakkend.
# Pakkend = er zit iets in waar iemand voor stopt: een uitroep, een vraag, een kernwoord of een sterk woord. Van de
# titels van 24 tot en met 29 december was een groot deel een vlakke zin uit het gesprek ("Naar links draaien.",
# "There's another one."). Die zegt een kijker die jullie niet kent niets, en is vaak ook nog verkeerd verstaan.
function ClipTitel-Citaten($woorden, $kern) {
    $kl = @(@($kern) | ForEach-Object { ClipTitel-Vorm ([string]$_) } | Where-Object { $_ })
    $kand = @()
    foreach ($zin in (ClipTitel-Zinnen $woorden)) {
        $zin = @($zin)
        if (ClipTitel-IsHalf $zin) { continue }
        $ruw = @($zin | ForEach-Object { ([string]$_.w).Trim() })
        $tekst = ($ruw -join ' ').Trim()
        if (-not (ClipTitel-IsAf $tekst)) { continue }
        $vormen = @($ruw | ForEach-Object { ClipTitel-Vorm $_ } | Where-Object { $_ })
        if ($vormen.Count -lt 2 -or $vormen.Count -gt 9) { continue }
        if ($tekst.Length -lt 8 -or $tekst.Length -gt 60) { continue }
        if ($tekst -match '\*') { continue }                       # afgeplakt scheldwoord: niet in de titel
        # Twijfelt Whisper, dan liever geen citaat (een verkeerd verstane zin als titel is gênant).
        $ps = @($zin | Where-Object { $_.PSObject.Properties.Name -contains 'p' -and $null -ne $_.p } | ForEach-Object { [double]$_.p })
        $zeker = 1.0; if ($ps.Count) { $zeker = ($ps | Measure-Object -Average).Average }
        if ($zeker -lt 0.55) { continue }
        if (ClipTitel-OnbekendeNaam $ruw) { continue }
        $inhoud = @($vormen | Where-Object { $script:TitelVul -notcontains $_ -and $_.Length -ge 2 } | Select-Object -Unique)
        $sterk = @($vormen | Where-Object { $script:TitelSterk -contains $_ -or $kl -contains $_ })
        $uitroep = $tekst -match '!$'; $vraag = $tekst -match '\?$'
        # Een zin moet iets zeggen: twee eigen woorden, of een uitroep met een sterk woord ("Nee nee NEE!").
        if ($inhoud.Count -lt 2 -and -not ($uitroep -and $sterk.Count)) { continue }
        $pakkend = [bool]($uitroep -or $vraag -or @($vormen | Where-Object { ($kl -contains $_ -or $script:TitelSterk -contains $_) -and $script:TitelZacht -notcontains $_ }).Count)
        $score = 0.0
        if ($uitroep) { $score += 3 } elseif ($vraag) { $score += 2 }
        $score += 2 * @($vormen | Where-Object { $kl -contains $_ } | Select-Object -Unique).Count
        $score += @($vormen | Where-Object { $script:TitelSterk -contains $_ } | Select-Object -Unique).Count
        if ($vormen.Count -ge 3 -and $vormen.Count -le 7) { $score += 1 }
        $score += 2 * ($zeker - 0.55)
        # Opmaak: hoofdletter vooraan, een woord in hoofdletters (eerst een kernwoord, anders een sterk woord).
        $groot = ''
        foreach ($v in $vormen) { if ($kl -contains $v -and $v.Length -ge 3 -and $script:TitelZacht -notcontains $v) { $groot = $v; break } }
        if (-not $groot) { foreach ($v in $vormen) { if ($script:TitelSterk -contains $v -and $v.Length -ge 3 -and $script:TitelZacht -notcontains $v) { $groot = $v; break } } }
        $delen = @()
        $gedaan = $false
        foreach ($r in $ruw) {
            if (-not $gedaan -and $groot -and (ClipTitel-Vorm $r) -eq $groot) { $delen += $r.ToUpper(); $gedaan = $true }
            else { $delen += $r }
        }
        $op = ($delen -join ' ').Trim()
        $op = $op.Substring(0, 1).ToUpper() + $op.Substring(1)
        $op = $op.TrimEnd(',', ';', ':', '-', ' ')
        $kand += [pscustomobject]@{ Tekst = $op; Score = [Math]::Round($score, 3); Pakkend = $pakkend }
    }
    return , @($kand | Sort-Object -Property @{ Expression = 'Score'; Descending = $true }, @{ Expression = 'Tekst'; Descending = $false })
}

# Hooktekst uit je eigen woorden: de sterkste zin uit de clip, of '' als er geen is. Strenger dan bij de titel, want hij
# staat groot in beeld en een verkeerd verstane zin is daar het ergst: elk woord minstens 60% zeker en samen 85%.
# Alleen een zin die later in de clip valt ($vanaf seconden): in het begin staat hij al in de ondertitels, en zo
# wacht de kijker op het moment dat het gezegd wordt.
function Kliplab-EigenWoorden($woorden, $kern, [double]$vanaf = 4.0) {
    $beste = $null
    foreach ($zin in (ClipTitel-Zinnen $woorden)) {
        $zin = @($zin)
        if ($zin.Count -lt 2 -or $zin.Count -gt 6 -or [double]$zin[0].s -lt $vanaf) { continue }
        $ps = @($zin | ForEach-Object { if ($_.PSObject.Properties.Name -contains 'p' -and $null -ne $_.p) { [double]$_.p } else { 0.0 } })
        $m = $ps | Measure-Object -Average -Minimum
        if ($m.Minimum -lt 0.6 -or $m.Average -lt 0.85) { continue }
        foreach ($c in (ClipTitel-Citaten $zin $kern)) { if ($c -and $c.Pakkend -and (-not $beste -or $c.Score -gt $beste.Score)) { $beste = $c } }
    }
    if ($beste) { return [string]$beste.Tekst }
    return ''
}

# Titels die al in de clipsmap staan (eerste regel van elke "- tekst.txt", ook in Gepost en de andere submappen,
# behalve _Oude versies), als sleutels. De waarde is wanneer de titel het laatst gebruikt is (ticks).
# $behalve: de naam van de clip zelf (bij opnieuw maken telt zijn eigen oude titel niet mee).
function Kliplab-GebruikteTitels([string]$map, [string]$behalve = '') {
    $set = @{}
    if (-not $map -or -not (Test-Path -LiteralPath $map)) { return $set }
    foreach ($f in (Get-ChildItem -LiteralPath $map -Filter '* - tekst.txt' -File -Recurse -ErrorAction SilentlyContinue)) {
        if ($behalve -and $f.Name -like ($behalve + ' - tekst.txt')) { continue }
        try {
            foreach ($l in [IO.File]::ReadAllLines($f.FullName, [Text.Encoding]::UTF8)) {
                $l = ($l.Trim([char]0xFEFF) -replace '#\S+', '').Trim()
                if (-not $l -or $l -match '^YOUTUBE-TITEL') { continue }
                # Kliplab zette tot 1.35.2 "(deel 4)" achter een titel die al gebruikt was: dat is dezelfde titel.
                foreach ($k in @((ClipTitel-Sleutel $l), (ClipTitel-Sleutel ($l -replace '\(deel \d+\)', ''))) | Select-Object -Unique) {
                    if ($k -and (-not $set.ContainsKey($k) -or $set[$k] -lt $f.LastWriteTimeUtc.Ticks)) { $set[$k] = $f.LastWriteTimeUtc.Ticks }
                }
                break
            }
        } catch { }
    }
    return $set
}

# Een oplopend nummer voor "net gebruikt", ook als de klok van Windows even stilstaat (die telt in stapjes van 15 ms).
$script:TitelTeller = [long]0
function ClipTitel-Nu {
    $script:TitelTeller = [Math]::Max([DateTime]::UtcNow.Ticks, $script:TitelTeller + 1)
    return $script:TitelTeller
}

# De titel voor een clip. Geeft Titel (met emoji), Bron ('citaat' of 'soort') en Sleutel.
# $gebruikt: hashtable met sleutels van titels die al bestaan (Kliplab-GebruikteTitels); de nieuwe titel komt
# er meteen bij, zodat de volgende clip in dezelfde ronde weer iets anders krijgt. De waarde is wanneer hij het laatst
# gebruikt is; $true = liever nooit meer (Andere-Hook in maak-staand.ps1).
function Kliplab-ClipTitel {
    param($Woorden, $Kern, [string]$Game = '', [string]$Soort = '', [string]$Naam = '', $Gebruikt = $null, [switch]$GeenCitaat)
    if ($null -eq $Gebruikt) { $Gebruikt = @{} }
    $emoji = ClipTitel-Emoji $Soort
    $kies = $null; $bron = ''
    # -GeenCitaat: voor de hooktekst in beeld. Wat er gezegd wordt staat al in de ondertitels, en een zin die
    # verkeerd verstaan is staat dan groot in beeld.
    foreach ($c in $(if ($GeenCitaat) { @() } else { ClipTitel-Citaten $Woorden $Kern })) {
        if (-not $c.Pakkend) { continue }
        $t = '"' + $c.Tekst + '"'
        if (-not $Gebruikt.ContainsKey((ClipTitel-Sleutel $t))) { $kies = $t; $bron = 'citaat'; break }
    }
    if (-not $kies) {
        $g = ($Game -replace '\s+', ' ').Trim()
        $eigen = @(); if ($Soort -and $script:TitelSjablonen.Contains($Soort)) { $eigen = @($script:TitelSjablonen[$Soort]) }
        $eigen = @($eigen | Where-Object { $g -or $_ -notmatch '\{game\}' } | ForEach-Object { $_.Replace('{game}', $g) })
        $alg = @($script:TitelSjablonen['algemeen'] | Where-Object { $g -or $_ -notmatch '\{game\}' } | ForEach-Object { $_.Replace('{game}', $g) })
        if ($Soort -eq 'rustig') { $alg = @() }   # de algemene titels beloven te veel ("Hier ging het helemaal los")
        # Eerst de titels die bij deze soort horen, dan de algemene; elk vanaf een vaste plek per clip.
        $start = ClipTitel-Getal ($Naam + ' titel')
        $volgorde = @()
        foreach ($l in @(, $eigen) + @(, $alg)) {
            $l = @($l); if (-not $l.Count) { continue }
            for ($i = 0; $i -lt $l.Count; $i++) { $volgorde += $l[($start + $i) % $l.Count] }
        }
        foreach ($t in $volgorde) {
            if (-not $Gebruikt.ContainsKey((ClipTitel-Sleutel $t))) { $kies = $t; break }
        }
        # Alles al gebruikt: de titel die het langst geleden gebruikt is. Geen "(deel 2)" erachter: dan zoekt een kijker
        # naar deel 1, en dat bestaat niet.
        if (-not $kies) {
            $kies = $volgorde[0]; $oudste = [long]::MaxValue
            foreach ($t in $volgorde) {
                $w = $Gebruikt[(ClipTitel-Sleutel $t)]
                $w = $(if ($w -is [bool]) { [long]::MaxValue } else { [long]$w })
                if ($w -lt $oudste) { $oudste = $w; $kies = $t }
            }
        }
        $bron = 'soort'
    }
    $sleutel = ClipTitel-Sleutel $kies
    $Gebruikt[$sleutel] = ClipTitel-Nu
    return [pscustomobject]@{ Titel = ($kies + ' ' + $emoji); Bron = $bron; Sleutel = $sleutel }
}

# Clips die nog de oude vaste titel hebben ("Weer een moment uit de stream!"): de eerste regel van hun tekst
# vervangen door een eigen titel (op basis van de soort moment en de game uit info.json). Alleen clips die nog in
# de clipsmap zelf staan (niet in Gepost); de rest van de tekst (hashtags, regels als RECLAME) blijft zoals hij was.
# Geeft het aantal vervangen titels.
function Kliplab-VervangOudeTitels([string]$map) {
    if (-not $map -or -not (Test-Path -LiteralPath $map)) { return 0 }
    $oud = @(Get-ChildItem -LiteralPath $map -Filter '* - tekst.txt' -File -ErrorAction SilentlyContinue | Sort-Object Name)
    $oud = @($oud | Where-Object {
        try { ([IO.File]::ReadAllText($_.FullName, [Text.Encoding]::UTF8)).Trim([char]0xFEFF).TrimStart().StartsWith($script:OudeVasteTitel) } catch { $false }
    })
    if (-not $oud.Count) { return 0 }
    $gebruikt = Kliplab-GebruikteTitels $map
    $aantal = 0
    foreach ($f in $oud) {
        $naam = $f.Name -replace '\s-\stekst\.txt$', ''
        $info = $null
        $ip = Join-Path $f.DirectoryName ($naam + ' - info.json')
        try { if (Test-Path -LiteralPath $ip) { $info = Get-Content -LiteralPath $ip -Raw -Encoding UTF8 | ConvertFrom-Json } } catch { }
        $soort = ''; $game = ''
        if ($info) { $soort = ClipTitel-Soort ([string]$info.soort) ([string]$info.keuze); $game = [string]$info.game }
        $r = Kliplab-ClipTitel -Woorden @() -Kern @() -Game $game -Soort $soort -Naam $naam -Gebruikt $gebruikt
        try {
            $tekst = ([IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8)).Trim([char]0xFEFF)
            $regels = $tekst -split "`r?`n"
            $i = 0; while ($i -lt $regels.Count -and -not $regels[$i].Trim()) { $i++ }
            if ($i -ge $regels.Count) { continue }
            # Alleen de oude titel en de emoji erachter; hashtags op dezelfde regel blijven staan.
            $rest = ($regels[$i].Trim().Substring($script:OudeVasteTitel.Length) -replace '^[^#]*', '').Trim()
            $regels[$i] = ($r.Titel + $(if ($rest) { ' ' + $rest } else { '' }))
            [IO.File]::WriteAllText($f.FullName, ($regels -join "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
            $aantal++
        } catch { }
    }
    return $aantal
}

# Clips die al klaarstaan met een halve zin als titel ("Het is een ultra hardcore server en"): die krijgen een titel die
# past bij de soort moment. Alleen titels die Kliplab zelf uit de clip haalde (tussen aanhalingstekens, met de emoji van
# Kliplab erachter); een titel die je zelf typte blijft staan. De oude titel staat daarna in info.json (oudeTitel).
# Of een zin slecht verstaan is, is achteraf niet te zien: dat stond niet in de gegevens van de clip.
# $behalve: namen van clips die blijven zoals ze zijn (goedgekeurd of al gepost). Geeft per clip: Naam, Oud en Nieuw.
function Kliplab-HerstelHalveTitels([string]$map, $behalve = @{}) {
    if (-not $map -or -not (Test-Path -LiteralPath $map)) { return }
    $emoji = @(@($script:TitelEmoji.Values) + 0x1F3AE | Select-Object -Unique | ForEach-Object { [regex]::Escape([char]::ConvertFromUtf32($_)) }) -join '|'
    $gebruikt = $null
    foreach ($f in @(Get-ChildItem -LiteralPath $map -Filter '* - tekst.txt' -File -ErrorAction SilentlyContinue | Sort-Object Name)) {
        $naam = $f.Name -replace '\s-\stekst\.txt$', ''
        if ($behalve -and $behalve.ContainsKey($naam)) { continue }
        try {
            $tekst = ([IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8)).Trim([char]0xFEFF)
            $m = [regex]::Match($tekst, '^"([^"\r\n]+)" (?:' + $emoji + ')(?=\s|$)')
            if (-not $m.Success -or (ClipTitel-IsAf $m.Groups[1].Value)) { continue }
            # Zonder info.json is niet bekend wat er gebeurt: dan niets doen.
            $ip = Join-Path $f.DirectoryName ($naam + ' - info.json')
            if (-not (Test-Path -LiteralPath $ip)) { continue }
            $info = [IO.File]::ReadAllText($ip, [Text.Encoding]::UTF8) | ConvertFrom-Json
            if (-not $info) { continue }
            if ($null -eq $gebruikt) { $gebruikt = Kliplab-GebruikteTitels $map }
            $r = Kliplab-ClipTitel -Woorden @() -Kern @() -Game ([string]$info.game) -Soort (ClipTitel-Soort ([string]$info.soort) ([string]$info.keuze)) -Naam $naam -Gebruikt $gebruikt
            $oud = $m.Value
            $info | Add-Member -NotePropertyName oudeTitel -NotePropertyValue $oud -Force
            $utf8 = New-Object System.Text.UTF8Encoding($false)
            # Eerst de oude titel bewaren, dan pas de tekst: mislukt het bewaren, dan verandert er niets.
            [IO.File]::WriteAllText($ip, ($info | ConvertTo-Json -Depth 4), $utf8)
            [IO.File]::WriteAllText($f.FullName, ($r.Titel + $tekst.Substring($m.Length)), $utf8)
            [pscustomobject]@{ Naam = $naam; Oud = $m.Groups[1].Value; Nieuw = $r.Titel }
        } catch { }
    }
}
