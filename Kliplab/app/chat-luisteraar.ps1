# Kliplab - leest tijdens het streamen de chat van je Twitch-kanaal mee en bewaart de berichten (zie chat.ps1).
# Alleen lezen: zonder inloggen, zonder iets in de chat te zetten. De clip-hulp start dit vanzelf als je live bent
# en zet elke paar minuten een teken in Hulp\Chat\live.txt. Komt dat teken niet omdat de clip-hulp lang bezig is, dan kijkt
# dit zelf of je nog live bent en opneemt (Chat-Verleng). Is er 12 minuten geen teken, dan stopt dit vanzelf.
#
# Gebruik:  chat-luisteraar.ps1 -Kanaal playingparentsnl -Map "<DataMap>\Hulp\Chat"

param([string]$Kanaal, [string]$Map, [int]$StopNaMinuten = 12, [string]$Server = 'irc.chat.twitch.tv', [int]$Poort = 6697,
    [int]$HulpPid = 0, [string]$Opnames = '', [string]$Instellingen = '', [string]$KliplabServer = '')

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'chat.ps1')
. (Join-Path $PSScriptRoot 'game-herkenning.ps1')   # Kliplab-VolgTwitch: ben je live, en met welke game?
$k = Chat-Kanaal $Kanaal
if (-not $k -or -not $Map) { exit 1 }

# Maar 1 luisteraar tegelijk.
$slot = New-Object System.Threading.Mutex($false, 'Local\Kliplab-Chat')
$heeftSlot = $false
try { $heeftSlot = $slot.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $heeftSlot = $true }
if (-not $heeftSlot) { exit 0 }

New-Item -ItemType Directory -Force -Path $Map | Out-Null
$hartslag = Chat-HartslagPad $Map
if ($Opnames -match '^[A-Za-z]:$') { $Opnames += '\' }      # opnames direct op een schijf (D:\)
$isLive = { [bool](Kliplab-VolgTwitch (Split-Path $Map -Parent) $KliplabServer $k) }
$script:volgendeKijk = Get-Date
function Nog-Live {
    $f = Get-Item -LiteralPath $hartslag -ErrorAction SilentlyContinue
    if (-not $f) { return $false }
    $oud = ((Get-Date) - $f.LastWriteTime).TotalMinutes
    # Het teken is te laat (normaal komt het elke 5 minuten): zelf kijken, hooguit een keer per minuut.
    if ($oud -ge $StopNaMinuten / 2 -and $oud -lt $StopNaMinuten -and (Get-Date) -ge $script:volgendeKijk) {
        $script:volgendeKijk = (Get-Date).AddMinutes(1)
        if (Chat-Verleng $Map $Instellingen $HulpPid $Opnames $isLive) { return $true }
        return (Test-Path -LiteralPath $hartslag)
    }
    return ($oud -lt $StopNaMinuten)
}

$wacht = 5
try {
    while (Nog-Live) {
        $tcp = $null
        try {
            $tcp = New-Object System.Net.Sockets.TcpClient
            $tcp.Connect($Server, $Poort)
            $ssl = New-Object System.Net.Security.SslStream($tcp.GetStream(), $false)
            $ssl.AuthenticateAsClient($Server)
            $lees = New-Object System.IO.StreamReader($ssl, [Text.Encoding]::UTF8)
            $schrijf = New-Object System.IO.StreamWriter($ssl, (New-Object System.Text.UTF8Encoding($false)))
            $schrijf.NewLine = "`r`n"; $schrijf.AutoFlush = $true
            $schrijf.WriteLine('CAP REQ :twitch.tv/tags')
            $schrijf.WriteLine('NICK justinfan' + (Get-Random -Minimum 10000 -Maximum 99999))   # meekijken zonder account
            $schrijf.WriteLine('JOIN #' + $k)
            $stil = 0
            $taak = $lees.ReadLineAsync()
            while ($true) {
                if (-not $taak.Wait(20000)) {
                    # 20 seconden niets: kijken of je nog live bent. Twitch stuurt zelf elke 5 minuten een PING;
                    # blijft het 11 minuten stil, dan is de verbinding weg en beginnen we opnieuw.
                    $stil += 20
                    if (-not (Nog-Live) -or $stil -ge 660) { break }
                    continue
                }
                $stil = 0
                $regel = $taak.Result
                if ($null -eq $regel) { break }                       # verbinding gesloten
                $wacht = 5
                if ($regel.StartsWith('PING')) { $schrijf.WriteLine('PONG :tmi.twitch.tv') }
                elseif ($regel -match '^:tmi\.twitch\.tv RECONNECT') { break }
                else {
                    $b = Chat-Regel $regel
                    if ($b) { try { Chat-Schrijf $Map $b } catch { } }
                }
                if (-not (Nog-Live)) { break }
                $taak = $lees.ReadLineAsync()
            }
        } catch { }
        finally { if ($tcp) { try { $tcp.Close() } catch { } } }
        if (-not (Nog-Live)) { break }
        Start-Sleep -Seconds $wacht
        $wacht = [Math]::Min(60, $wacht * 2)
    }
} finally {
    try { $slot.ReleaseMutex() } catch { }
}
