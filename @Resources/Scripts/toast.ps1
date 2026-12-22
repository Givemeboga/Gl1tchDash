# Gl1tchDash: one Windows notification, sent while another window covers the widget (Settings > Extras).
# -Kind goal | theirgoal | rain | cal | note | build. The text comes from the files in data\, never from the command line,
# so an event title with quotes in it can't change the command.

param([string]$DataDir = (Join-Path $PSScriptRoot '..\data'), [string]$Kind = 'rain', [int]$Clock24 = 0, [switch]$Show)

$ErrorActionPreference = 'Stop'
$Inv = [Globalization.CultureInfo]::InvariantCulture
function Read-File([string]$Name) {
    $h = @{}; $p = Join-Path $DataDir $Name
    if (Test-Path $p) { foreach ($l in [IO.File]::ReadAllLines($p)) { $i = $l.IndexOf('='); if ($i -gt 0) { $h[$l.Substring(0, $i)] = $l.Substring($i + 1) } } }
    return $h
}
# Minutes until a time in seconds since 1601 (local), like the skin's own countdowns.
function Mins([string]$At) { return [math]::Max(1, [math]::Ceiling(([double]$At - ((Get-Date) - (New-Object DateTime 1601, 1, 1)).TotalSeconds) / 60)) }
function Min-Text($M) { if ($M -eq 1) { '1 minute' } else { "$M minutes" } }

$title = ''; $body = ''; $link = ''
$st = Read-File 'state.txt'
if ($Kind -eq 'goal' -or $Kind -eq 'theirgoal') {
    $lv = Read-File 'live.txt'
    if (-not $lv['title']) { exit }
    # "theirgoal" is run for every red match alert: only a goal counts here, not a red card.
    if ($Kind -eq 'theirgoal' -and $lv['at'] -notmatch '(?i)goal') { exit }
    $title = $(if ($Kind -eq 'goal') { 'Goal! ' } else { 'Goal against: ' }) + $lv['title']
    $body = $lv['when']; $link = $st['m_link']
} elseif ($Kind -eq 'rain') {
    $r = Read-File 'rainat.txt'
    if (-not $r['at'] -or $r['at'] -eq '0') { exit }
    $title = 'Rain in ' + (Min-Text (Mins $r['at']))
    $len = [int]$r['len']
    $body = $(if ($len -ge 120) { 'Lasting 2 hours or more' } elseif ($len -ge 75) { 'Lasting about an hour and a half' } elseif ($len -ge 45) { 'Lasting about an hour' } elseif ($len -gt 0) { "Lasting about $len minutes" } else { '' })
} elseif ($Kind -eq 'cal') {
    if (-not $st['cal_title'] -or $st['cal_kick'] -eq '0') { exit }
    $title = "$($st['cal_title']) in $(Min-Text (Mins $st['cal_kick']))"
    $body = (New-Object DateTime 1601, 1, 1).AddSeconds([double]$st['cal_kick']).ToString($(if ($Clock24 -eq 1) { 'H:mm' } else { 'h:mm tt' }), $Inv); $link = $st['cal_link']
}
if ($Kind -eq 'note') {
    # the reminder that came due last and hasn't been seen
    $n = Read-File 'notes.ini'; $now = ((Get-Date) - (New-Object DateTime 1601, 1, 1)).TotalSeconds; $best = 0
    foreach ($i in 1..6) { $r = [double]('0' + $n["R$i"]); if ($n["E$i"] -eq '1' -and $n["D$i"] -ne '1' -and $n["F$i"] -ne '1' -and $r -gt $best -and $r -le $now + 5) { $best = $r; $title = $n["T$i"]; $body = 'Reminder · ' + $n["W$i"] } }
} elseif ($Kind -eq 'build') {
    $g = Read-File 'ghlist.txt'
    if ($g['fail'] -ne '0' -and $g['fail_repo']) { $title = "Build failed: $($g['fail_repo'])"; $body = $g['fail_name']; $link = $g['fail_link'] }
}
if (-not $title) { exit }

$esc = { param($s) [Security.SecurityElement]::Escape([string]$s) }
$act = $(if ($link -match '^https://') { ' activationType="protocol" launch="' + (& $esc $link) + '"' } else { '' })
$xml = "<toast$act><visual><binding template=`"ToastGeneric`"><text>$(& $esc $title)</text><text>$(& $esc $body)</text></binding></visual></toast>"
if ($Show) { $xml; exit }   # test: print it, don't send it

[void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
[void][Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
$doc = New-Object Windows.Data.Xml.Dom.XmlDocument
$doc.LoadXml($xml)
# A notification needs the name of an installed app: Rainmeter's own Start menu entry.
$app = '{6D809377-6AF0-444B-8957-A3773F02200E}\Rainmeter\Rainmeter.exe'
if (-not (Test-Path (Join-Path $env:ProgramFiles 'Rainmeter\Rainmeter.exe'))) {
    $a = Get-StartApps | Where-Object { $_.Name -eq 'Rainmeter' } | Select-Object -First 1
    if ($a) { $app = $a.AppID }
}
$toast = New-Object Windows.UI.Notifications.ToastNotification $doc
$toast.Tag = $Kind; $toast.Group = 'Gl1tchDash'
$toast.ExpirationTime = [DateTimeOffset]::Now.AddMinutes(30)
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($app).Show($toast)
