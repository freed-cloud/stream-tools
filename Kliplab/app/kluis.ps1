# Kliplab-kluis: bestanden versleutelen zodat ze alleen via Kliplab te openen zijn.
# Formaat (.kliplab): "KLK1" | iv (16) | AES-256-CBC (PKCS7) | HMAC-SHA256 (32) over alles ervoor.
# De hoofdsleutel (32 willekeurige bytes) staat met Windows (DPAPI) versleuteld in %APPDATA%\Kliplab\kluis.sleutel:
# alleen dit Windows-account op deze pc kan hem lezen. Raakt die sleutel kwijt (Windows opnieuw geinstalleerd),
# dan zijn de bestanden in de kluis niet meer te openen.

$script:KluisBasis = if ($env:CLIPPOSTER_TESTROOT) { Join-Path (Join-Path $env:CLIPPOSTER_TESTROOT 'AppData') 'Kliplab' } elseif ($env:APPDATA) { Join-Path $env:APPDATA 'Kliplab' } else { Join-Path ([IO.Path]::GetTempPath()) 'Kliplab' }
$script:KluisSleutelPad = Join-Path $script:KluisBasis 'kluis.sleutel'
$script:KluisBekijkMap = Join-Path ([IO.Path]::GetTempPath()) 'Kliplab-bekijken'
$script:KluisMagic = [byte[]](0x4B, 0x4C, 0x4B, 0x31)   # KLK1

function Kluis-Hoofdsleutel {
    if ($script:KluisHoofd) { return $script:KluisHoofd }
    if (Test-Path -LiteralPath $script:KluisSleutelPad) {
        $sec = ConvertTo-SecureString ((Get-Content -LiteralPath $script:KluisSleutelPad -Raw).Trim())
        $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
        try { $script:KluisHoofd = [Convert]::FromBase64String([Runtime.InteropServices.Marshal]::PtrToStringBSTR($b)) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
    } else {
        $k = New-Object byte[] 32
        [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($k)
        New-Item -ItemType Directory -Force -Path (Split-Path $script:KluisSleutelPad) | Out-Null
        ConvertTo-SecureString ([Convert]::ToBase64String($k)) -AsPlainText -Force | ConvertFrom-SecureString | Set-Content -LiteralPath $script:KluisSleutelPad -Encoding ASCII
        $script:KluisHoofd = $k
    }
    return $script:KluisHoofd
}
function Kluis-Afgeleid([string]$doel) {
    $h = New-Object Security.Cryptography.HMACSHA256(, (Kluis-Hoofdsleutel))
    try { return $h.ComputeHash([Text.Encoding]::ASCII.GetBytes('kliplab-kluis-' + $doel)) } finally { $h.Dispose() }
}
function Test-KluisBestand([string]$pad) {
    try {
        $fs = [IO.File]::OpenRead($pad)
        try { $b = New-Object byte[] 4; return ($fs.Read($b, 0, 4) -eq 4 -and [Linq.Enumerable]::SequenceEqual($b, $script:KluisMagic)) } finally { $fs.Dispose() }
    } catch { return $false }
}

# Versleutelt $bron naar $doel (eerst naar een tijdelijk bestand, dan hernoemen). $bron blijft staan.
function Kluis-Versleutel([string]$bron, [string]$doel) {
    $aes = [Security.Cryptography.Aes]::Create(); $aes.KeySize = 256; $aes.Mode = 'CBC'; $aes.Padding = 'PKCS7'
    $aes.Key = Kluis-Afgeleid 'enc'; $aes.GenerateIV()
    $tmp = $doel + '.bezig'
    $in = [IO.File]::OpenRead($bron); $uit = [IO.File]::Create($tmp)
    try {
        $kop = [byte[]]($script:KluisMagic + $aes.IV)
        $uit.Write($kop, 0, $kop.Length)
        $cs = New-Object Security.Cryptography.CryptoStream($uit, $aes.CreateEncryptor(), 'Write')
        $in.CopyTo($cs, 1MB); $cs.FlushFinalBlock(); $cs.Dispose()
    } finally { $in.Dispose(); $uit.Dispose(); $aes.Dispose() }
    # HMAC over kop + versleutelde inhoud, achteraan toevoegen
    $mac = New-Object Security.Cryptography.HMACSHA256(, (Kluis-Afgeleid 'mac'))
    $fs = [IO.File]::Open($tmp, 'Open', 'ReadWrite')
    try { $h = $mac.ComputeHash($fs); [void]$fs.Seek(0, 'End'); $fs.Write($h, 0, 32) } finally { $fs.Dispose(); $mac.Dispose() }
    Move-Item -LiteralPath $tmp -Destination $doel -Force
}

# Klopt het kluisbestand (niet veranderd of beschadigd, en van deze pc en dit Windows-account)? Gooit anders een fout.
function Kluis-Controleer([string]$bron) {
    $lengte = (Get-Item -LiteralPath $bron).Length
    if ($lengte -lt 4 + 16 + 16 + 32 -or -not (Test-KluisBestand $bron)) { throw 'Dit is geen Kliplab-kluisbestand.' }
    $data = $lengte - 32
    $mac = New-Object Security.Cryptography.HMACSHA256(, (Kluis-Afgeleid 'mac'))
    $in = [IO.File]::OpenRead($bron)
    try {
        $buf = New-Object byte[] (1MB); $over = $data
        while ($over -gt 0) { $n = $in.Read($buf, 0, [int][Math]::Min($buf.Length, $over)); if ($n -le 0) { break }; [void]$mac.TransformBlock($buf, 0, $n, $null, 0); $over -= $n }
        [void]$mac.TransformFinalBlock((New-Object byte[] 0), 0, 0)
        $verwacht = New-Object byte[] 32; [void]$in.Read($verwacht, 0, 32)
        $d = 0; for ($i = 0; $i -lt 32; $i++) { $d = $d -bor ($mac.Hash[$i] -bxor $verwacht[$i]) }
        if ($d -ne 0) { throw 'Dit kluisbestand is beschadigd of veranderd, of hoort bij een andere pc of Windows-account.' }
    } finally { $in.Dispose(); $mac.Dispose() }
    return $data
}

# Ontsleutelt $bron naar $doel. Controleert eerst of het bestand niet veranderd of beschadigd is.
function Kluis-Ontsleutel([string]$bron, [string]$doel) {
    $data = Kluis-Controleer $bron
    $aes = [Security.Cryptography.Aes]::Create(); $aes.KeySize = 256; $aes.Mode = 'CBC'; $aes.Padding = 'PKCS7'; $aes.Key = Kluis-Afgeleid 'enc'
    $in = [IO.File]::OpenRead($bron)
    $tmp = $doel + '.bezig'
    try {
        $iv = New-Object byte[] 16; [void]$in.Seek(4, 'Begin'); [void]$in.Read($iv, 0, 16); $aes.IV = $iv
        $uit = [IO.File]::Create($tmp)
        try {
            $cs = New-Object Security.Cryptography.CryptoStream($uit, $aes.CreateDecryptor(), 'Write')
            $buf = New-Object byte[] (1MB); $over = $data - 20
            while ($over -gt 0) { $n = $in.Read($buf, 0, [int][Math]::Min($buf.Length, $over)); if ($n -le 0) { break }; $cs.Write($buf, 0, $n); $over -= $n }
            $cs.FlushFinalBlock(); $cs.Dispose()
        } finally { $uit.Dispose() }
    } finally { $in.Dispose(); $aes.Dispose() }
    Move-Item -LiteralPath $tmp -Destination $doel -Force
}

# ---------------------------------------------------------------- de kluis voor geposte clips
# Zet een gewone video in de kluis: <naam>.mp4 wordt <naam>.mp4.kliplab. Het origineel gaat pas weg als de
# versleutelde versie gecontroleerd is. Geeft het nieuwe pad terug.
function Kluis-Opbergen([string]$pad) {
    $doel = $pad + '.kliplab'
    if (Test-Path -LiteralPath $doel) { $doel = $pad + '.' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.kliplab' }
    Kluis-Versleutel $pad $doel
    try { [void](Kluis-Controleer $doel) } catch { Remove-Item -LiteralPath $doel -ErrorAction SilentlyContinue; throw }
    Remove-Item -LiteralPath $pad
    return $doel
}
# Alle gewone video's in $map (zonder submappen) in de kluis. Geeft het aantal terug.
function Kluis-MapOpbergen([string]$map, [int]$max = 0) {
    $n = 0
    foreach ($f in @(Get-ChildItem -LiteralPath $map -File -Filter '*.mp4' -ErrorAction SilentlyContinue)) {
        if ($max -and $n -ge $max) { break }
        try { $fs = [IO.File]::Open($f.FullName, 'Open', 'Read', 'None'); $fs.Dispose() } catch { continue }   # nog in gebruik
        [void](Kluis-Opbergen $f.FullName); $n++
    }
    return $n
}
# Bekijken: tijdelijk ontsleutelen naar een eigen tijdelijke map en openen. Kluis-Opruimen haalt die weer weg.
function Kluis-Bekijkpad([string]$pad) {
    New-Item -ItemType Directory -Force -Path $script:KluisBekijkMap | Out-Null
    $naam = [IO.Path]::GetFileName($pad) -replace '(\.\d{8}-\d{6})?\.kliplab$', ''
    $doel = Join-Path $script:KluisBekijkMap $naam
    Kluis-Ontsleutel $pad $doel
    return $doel
}
function Kluis-Opruimen {
    if (Test-Path -LiteralPath $script:KluisBekijkMap) {
        foreach ($f in @(Get-ChildItem -LiteralPath $script:KluisBekijkMap -File -ErrorAction SilentlyContinue)) { Remove-Item -LiteralPath $f.FullName -ErrorAction SilentlyContinue }
    }
}
# Uit de kluis terugzetten als gewone video naast het kluisbestand.
function Kluis-Terugzetten([string]$pad) {
    $doel = $pad -replace '(\.\d{8}-\d{6})?\.kliplab$', ''
    if (Test-Path -LiteralPath $doel) { throw ('Er staat al een video met deze naam: ' + (Split-Path -Leaf $doel)) }
    Kluis-Ontsleutel $pad $doel
    Remove-Item -LiteralPath $pad
    return $doel
}
