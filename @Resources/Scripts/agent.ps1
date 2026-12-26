# Gl1tchDash data agent
# Fetches weather, security news, your team's next match, GitHub contributions and
# Ada's morning line, then writes everything to data\state.txt for Rainmeter.
# Works on Windows PowerShell 5.1 (built into Windows) and PowerShell 7.

param(
    [string]$DataDir = (Join-Path $PSScriptRoot '..\data'),
    [double]$Lat = 41.3874,
    [double]$Lon = 2.1686,
    [string]$City = 'Barcelona',
    [string]$GitHubUser = 'octocat',
    [int]$TeamId = 83,
    [string]$TeamName = 'Barça',
    [string]$League = 'esp.1',
    [int]$Clock24 = 0,
    [int]$TempF = 0,
    [string]$Model = 'qwen3:8b',
    [string]$OllamaUrl = 'http://localhost:11434',
    [string]$CalendarUrl = '',
    [string]$AppVersion = '',    # the widget's version (Variables.inc WidgetVersion), for the update check
    [int]$AdaOn = 1,             # 0 when Ada is turned off in Settings > Sections: no Ollama calls
    [string]$Clock2Lat = '',     # second clock (Settings > Extras): place, blank when there is none
    [string]$Clock2Lon = ''
)

$ErrorActionPreference = 'Stop'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}
$UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Gl1tchDash/2.0'
$Inv = [Globalization.CultureInfo]::InvariantCulture
if (-not (Test-Path $DataDir)) { New-Item -ItemType Directory -Path $DataDir | Out-Null }
# Rainmeter's !WriteKeyValue can't create a file, so the files it writes to must exist first.
# stats.inc is included by Dash.ini; the skin counts music minutes and finished focus sessions in it.
$emptyNotes = "[Notes]`r`n" + ((@('T', 'D', 'E', 'W', 'O', 'R', 'F') | ForEach-Object { $k = $_; 1..6 | ForEach-Object { "$k$_=" + $(if ('DERF'.Contains($k)) { '0' }) + "`r`n" } }) -join '')
foreach ($ini in @(@('ask.ini', "[Ask]`r`nQ=`r`n"), @('cover.ini', "[Cover]`r`nPath=`r`n"), @('media.ini', "[Media]`r`nCmd=`r`n"), @('stats.inc', "[Variables]`r`nStatMusic=0`r`nStatFocus=0`r`nFocusDay=0`r`nFocusDayN=0`r`nFocusDayMin=0`r`nWatchSeen=0`r`nGhFailSeen=0`r`nSkySeen=0`r`nReadIds=|`r`n"), @('geo.ini', "[Geo]`r`nQ=`r`n"), @('team.ini', "[Team]`r`nQ=`r`n"), @('notes.ini', $emptyNotes))) {
    $iniPath = Join-Path $DataDir $ini[0]
    if (-not (Test-Path $iniPath)) { [IO.File]::WriteAllText($iniPath, $ini[1], (New-Object Text.UnicodeEncoding $false, $true)) }
}
# notes.ini from a version with 4 notes and no reminders: same notes, new layout.
$notesFile = Join-Path $DataDir 'notes.ini'
$nl = [IO.File]::ReadAllLines($notesFile)
if (-not ($nl -match '^T6=')) {
    $old = @{}; foreach ($l in $nl) { $i = $l.IndexOf('='); if ($i -gt 0) { $old[$l.Substring(0, $i)] = $l.Substring($i + 1) } }
    $txt = ($emptyNotes -split "`r`n" | Where-Object { $_ } | ForEach-Object { if ($_ -match '^([TDE][1-4])=' -and $old.ContainsKey($Matches[1])) { "$($Matches[1])=$($old[$Matches[1]])" } elseif ($_ -match '^O([1-4])=') { "O$($Matches[1])=$($old["T$($Matches[1])"])" } else { $_ } }) -join "`r`n"
    [IO.File]::WriteAllText($notesFile, "$txt`r`n", (New-Object Text.UnicodeEncoding $false, $true))
}
$histFile = Join-Path $DataDir 'history.txt'
if (-not (Test-Path $histFile)) { [IO.File]::WriteAllText($histFile, "n=0`r`n" + ((1..5 | ForEach-Object { "q$_=`r`na$_=`r`nf$_=`r`n" }) -join ''), (New-Object Text.UTF8Encoding $false)) }
# Local.inc holds the user's own settings (not tracked by git); the theme button writes to it.
$localInc = Join-Path $DataDir '..\Local.inc'
if (-not (Test-Path $localInc)) {
    $txt = "; Gl1tchDash: your own settings, not tracked by git. Anything here overrides Variables.inc.`r`n" +
           "; Example: City=Paris / Lat=48.8566 / Lon=2.3522 / GitHubUser=yourname. Save, then right-click the widget > Restart widget.`r`n[Variables]`r`n"
    [IO.File]::WriteAllText($localInc, $txt, (New-Object Text.UnicodeEncoding $false, $true))
}

# Windows PowerShell 5.1 decodes a reply without a charset as Latin-1 ("AtlÃ©tico"), so read the bytes as UTF-8.
# Most of the run is waiting for web servers, so the pages that are always needed are all asked for at the start
# (Start-Get) and picked up where they are used (Get-Bytes). One that failed early is asked for once more there.
$early = @{}; $http = $null
try {
    Add-Type -AssemblyName System.Net.Http
    [Net.ServicePointManager]::DefaultConnectionLimit = 6
    $hh = New-Object Net.Http.HttpClientHandler; $hh.AutomaticDecompression = [Net.DecompressionMethods]'GZip, Deflate'
    $http = New-Object Net.Http.HttpClient $hh; $http.Timeout = [TimeSpan]::FromSeconds(25)
    [void]$http.DefaultRequestHeaders.TryAddWithoutValidation('User-Agent', $UA)
} catch { $http = $null }
function Start-Get([string[]]$Urls) { if ($http) { foreach ($u in $Urls) { if (-not $early.ContainsKey($u)) { $early[$u] = $http.GetByteArrayAsync($u) } } } }
function Get-Bytes([string]$Url, [int]$Timeout = 20) {
    $t = $early[$Url]
    if ($t) {
        $early.Remove($Url); $done = $false
        try { $done = $t.Wait($Timeout * 1000) } catch { }
        if ($done) { return , $t.Result }
        if (-not $t.IsFaulted) { throw 'No answer in time' }
    }
    return , (Invoke-WebRequest -Uri $Url -Headers @{ 'User-Agent' = $UA } -UseBasicParsing -TimeoutSec $Timeout).RawContentStream.ToArray()
}
function Get-Text([string]$Url, [int]$Timeout = 20) { return [Text.Encoding]::UTF8.GetString((Get-Bytes $Url $Timeout)) }
function Get-Json([string]$Url, [int]$Timeout = 20) { return (Get-Text $Url $Timeout | ConvertFrom-Json) }
function Clean([string]$s) {
    if ($null -eq $s) { return '' }
    return (($s -replace '[\r\n\t]+', ' ') -replace '\s{2,}', ' ').Trim()
}
function Write-Utf8([string]$Path, [string]$Text) {
    $tmp = "$Path.tmp"
    [IO.File]::WriteAllText($tmp, $Text, (New-Object Text.UTF8Encoding $false))
    Move-Item -Path $tmp -Destination $Path -Force
}
# Seconds since 1601 in local time: the scale of a Rainmeter Time measure.
function Stamp { return [string][int64]((Get-Date) - (New-Object DateTime 1601, 1, 1)).TotalSeconds }
$netOk = $false
# Clock setting: every time the agent writes uses $TF (12-hour "4:05 PM" or 24-hour "16:05").
$TF = $(if ($Clock24 -eq 1) { 'H:mm' } else { 'h:mm tt' })

# Health for the settings Status tab: per source state (ok/warn/bad/off), what it found, and the time of its last success.
$hPath = Join-Path $DataDir 'health.txt'
$hPrev = @{}
if (Test-Path $hPath) { foreach ($l in [IO.File]::ReadAllLines($hPath)) { if ($l -match '^(\w+)=(.*)$') { $hPrev[$Matches[1]] = $Matches[2] } } }
$health = [ordered]@{}
foreach ($k in 'inet', 'wx', 'news', 'match', 'gh', 'cal', 'ada') { $health["${k}_s"] = 'off'; $health["${k}_x"] = ''; $health["${k}_t"] = [string]$hPrev["${k}_t"] }
$health['size'] = ''
function Set-Health([string]$K, [string]$S, [string]$X, [bool]$Fresh) {
    $script:health["${K}_s"] = $S
    $script:health["${K}_x"] = $X
    if ($Fresh) { $script:health["${K}_t"] = (Get-Date).ToString($TF, $Inv) }
}
function Age([datetime]$When) {
    $d = (Get-Date) - $When
    if ($d.TotalMinutes -lt 60) { return ('{0}m' -f [math]::Max(1, [int]$d.TotalMinutes)) }
    if ($d.TotalHours -lt 24) { return ('{0}h' -f [int][math]::Floor($d.TotalHours)) }
    return ('{0}d' -f [int][math]::Floor($d.TotalDays))
}

# Previous values are kept when a source fails, so the widget never goes blank.
$state = [ordered]@{
    updated = ''; temp = '--'; cond = 'Weather unavailable'; hilo = ''; icon = 'cloudy'
    morning = ''
    m_title = 'No upcoming match found'; m_when = ''; m_comp = ''; m_opp = '?'
    m_f1 = '-'; m_f2 = '-'; m_f3 = '-'; m_f4 = '-'; m_f5 = '-'; m_last = ''
    n1_title = 'Security news unavailable'; n1_link = 'https://thehackernews.com'; n1_meta = ''; n1_tag = ''
    n2_title = ''; n2_link = 'https://thehackernews.com'; n2_meta = ''
    gh_file = ''; gh_streak = '0'; gh_today = '0'
    wx_line = ''; cal_line = ''; cal_title = ''; cal_kick = '0'; gh_stat = ''; gh_ci = 'none'; n1_aff = ''; n2_aff = ''; m_table = ''
    net_at = '0'; net_time = ''; wx_at = '0'; wx_time = ''; m_link = ''; cal_link = ''; m_won = ''; gh_anniv = '0'; n1_plain = ''
    watch = ''; watch_id = '0'
    wx_short = ''
}
$statePath = Join-Path $DataDir 'state.txt'
# Leftovers from interrupted writes (*.tmp) older than an hour.
Get-ChildItem -Path $DataDir -Filter '*.tmp' -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddHours(-1) } | Remove-Item -Force -ErrorAction SilentlyContinue
if (Test-Path $statePath) {
    foreach ($line in [IO.File]::ReadAllLines($statePath)) {
        $i = $line.IndexOf('=')
        if ($i -gt 0) {
            $k = $line.Substring(0, $i)
            if ($state.Contains($k)) { $state[$k] = $line.Substring($i + 1) }
        }
    }
}
# Day-only flags are worked out fresh on every run (carrying them over kept yesterday's trophy after midnight).
$state.m_won = ''; $state.gh_anniv = '0'

# ---------------------------------------------------------------- the addresses, all asked for at once
$aqUrl = 'https://air-quality-api.open-meteo.com/v1/air-quality?latitude={0}&longitude={1}&current=european_aqi' -f $Lat.ToString($Inv), $Lon.ToString($Inv)
$feeds = @(
    @('Hacker News', 'https://feeds.feedburner.com/TheHackersNews'), @('Krebs', 'https://krebsonsecurity.com/feed/'),
    @('Dark Reading', 'https://www.darkreading.com/rss.xml'), @('SANS', 'https://isc.sans.edu/rssfeed.xml'))
# The team's league, the European cups, and the domestic cups ESPN covers for that league.
$cups = @{ 'esp.1' = @('esp.copa_del_rey', 'esp.super_cup'); 'eng.1' = @('eng.fa', 'eng.league_cup'); 'ita.1' = @('ita.coppa_italia'); 'ger.1' = @('ger.dfb_pokal'); 'fra.1' = @('fra.coupe_de_france') }
$leagues = @(@($League, 'uefa.champions', 'uefa.europa') + @($cups[$League]) | Where-Object { $_ } | Select-Object -Unique)
function Team-Url([string]$Lg) { return "https://site.api.espn.com/apis/site/v2/sports/soccer/$Lg/teams/$TeamId/schedule" }
$tableUrl = "https://site.api.espn.com/apis/v2/sports/soccer/$League/standings"
$graphUrl = "https://github.com/users/$GitHubUser/contributions"
$repoUrl = "https://api.github.com/users/$GitHubUser/repos?per_page=100&sort=pushed"
$prUrl = "https://api.github.com/search/issues?q=author:$GitHubUser+type:pr+state:open&sort=updated&per_page=3"
$issueUrl = "https://api.github.com/search/issues?q=user:$GitHubUser+type:issue+state:open&sort=updated&per_page=3"
$userUrl = "https://api.github.com/users/$GitHubUser"
Start-Get (@($aqUrl, $graphUrl, $repoUrl, $prUrl, $issueUrl, $userUrl, $tableUrl) + @($feeds | ForEach-Object { $_[1] }) + @($leagues | ForEach-Object { "$(Team-Url $_)?fixture=true"; Team-Url $_ }))

# ---------------------------------------------------------------- weather
try {
    $u = 'https://api.open-meteo.com/v1/forecast?latitude={0}&longitude={1}&current=temperature_2m,weather_code,is_day&hourly=precipitation_probability&minutely_15=precipitation&forecast_minutely_15=12&daily=temperature_2m_max,temperature_2m_min,sunrise,sunset,uv_index_max&timezone=auto&forecast_days=2{2}' -f `
        $Lat.ToString($Inv), $Lon.ToString($Inv), $(if ($TempF -eq 1) { '&temperature_unit=fahrenheit' } else { '' })
    $w = Get-Json $u
    $code = [int]$w.current.weather_code
    $day = [int]$w.current.is_day
    $cond = 'Cloudy'; $icon = 'cloudy'
    if ($code -eq 0) { if ($day) { $cond = 'Sunny'; $icon = 'sunny' } else { $cond = 'Clear night'; $icon = 'night' } }
    elseif ($code -le 2) { $cond = 'Partly cloudy'; if ($day) { $icon = 'cloudy' } else { $icon = 'night' } }
    elseif ($code -eq 3) { $cond = 'Cloudy' }
    elseif ($code -in 45, 48) { $cond = 'Fog'; $icon = 'fog' }
    elseif ($code -ge 51 -and $code -le 57) { $cond = 'Drizzle'; $icon = 'rain' }
    elseif (($code -ge 61 -and $code -le 67) -or ($code -ge 80 -and $code -le 82)) { $cond = 'Rain'; $icon = 'rain' }
    elseif (($code -ge 71 -and $code -le 77) -or $code -in 85, 86) { $cond = 'Snow'; $icon = 'snow' }
    elseif ($code -ge 95) { $cond = 'Thunderstorm'; $icon = 'storm' }
    $state.temp = '{0}°' -f [math]::Round([double]$w.current.temperature_2m)
    $state.cond = $cond
    $state.icon = $icon
    $state.hilo = 'H {0}° L {1}°' -f [math]::Round([double]$w.daily.temperature_2m_max[0]), [math]::Round([double]$w.daily.temperature_2m_min[0])
    # Rain chance for the next 12 hours (data\rain.txt feeds the bars), sunrise/sunset, UV and air quality.
    $hourKey = (Get-Date).ToString('yyyy-MM-ddTHH:00', $Inv)
    $hi0 = [array]::IndexOf([string[]]@($w.hourly.time), $hourKey)
    $wx = @(); $short = @()
    if ($hi0 -ge 0) {
        $rain = @(); for ($k = 0; $k -lt 12; $k++) { $v = $w.hourly.precipitation_probability[$hi0 + $k]; $rain += $(if ($null -eq $v) { 0 } else { [int]$v }) }
        Write-Utf8 (Join-Path $DataDir 'rain.txt') ('r=' + ($rain -join ',') + "`r`n")
        $first = -1; for ($k = 0; $k -lt 12; $k++) { if ($rain[$k] -ge 50) { $first = $k; break } }
        # The header shows only what matters now ($short); the full line is in the weather's hover text
        if ($first -eq 0) { $wx += 'Rain likely now' } elseif ($first -gt 0) { $wx += 'Rain at ' + (Get-Date).Date.AddHours((Get-Date).Hour + $first).ToString($(if ($Clock24 -eq 1) { 'H:00' } else { 'h tt' }), $Inv) }
    }
    if ($wx.Count) { $short += $wx[0] -replace '^Rain at', 'Rain from' }
    # When rain should start in the next 3 hours (15-minute forecast), for the pill's "Rain in N min".
    # 0 when it's already raining or nothing is expected. Seconds since 1601, like a Rainmeter Time measure.
    $rainAt = '0'; $rainLen = 0
    try {
        $mt = @($w.minutely_15.time); $mp = @($w.minutely_15.precipitation)
        $nowL = Get-Date; $cur = -1
        for ($k = 0; $k -lt $mt.Count; $k++) { if ([datetime]::Parse($mt[$k], $Inv) -le $nowL) { $cur = $k } }
        $wet = ($cur -ge 0 -and $null -ne $mp[$cur] -and [double]$mp[$cur] -ge 0.1)
        if (-not $wet) {
            for ($k = $cur + 1; $k -lt $mt.Count; $k++) {
                if ($null -ne $mp[$k] -and [double]$mp[$k] -ge 0.2) {
                    $rainAt = [string][int64]([datetime]::Parse($mt[$k], $Inv) - (New-Object DateTime 1601, 1, 1)).TotalSeconds
                    # How long it lasts, as far as the 3-hour forecast shows (one dry quarter doesn't end it)
                    for ($e = $k; $e -lt $mt.Count; $e++) {
                        if ($null -ne $mp[$e] -and [double]$mp[$e] -ge 0.1) { $rainLen = ($e - $k + 1) * 15 }
                        elseif ($e + 1 -ge $mt.Count -or $null -eq $mp[$e + 1] -or [double]$mp[$e + 1] -lt 0.1) { break }
                    }
                    break
                }
            }
        }
    } catch { }
    Write-Utf8 (Join-Path $DataDir 'rainat.txt') "at=$rainAt`r`nlen=$rainLen`r`n"
    $sr = [datetime]::Parse($w.daily.sunrise[0], $Inv); $ss = [datetime]::Parse($w.daily.sunset[0], $Inv)
    $hm = $(if ($Clock24 -eq 1) { 'H:mm' } else { 'h:mm' })
    $wx += '↑ ' + $sr.ToString($hm, $Inv) + ' ↓ ' + $ss.ToString($hm, $Inv)
    $uv = [math]::Round([double]$w.daily.uv_index_max[0]); $wx += "UV $uv"
    if ($uv -ge 6 -and (Get-Date) -gt $sr -and (Get-Date) -lt $ss.AddHours(-3)) { $short += "High UV ($uv)" }
    try {
        $aq = Get-Json $aqUrl
        $a = [double]$aq.current.european_aqi
        $wx += 'Air ' + $(if ($a -le 20) { 'good' } elseif ($a -le 40) { 'fair' } elseif ($a -le 60) { 'moderate' } elseif ($a -le 80) { 'poor' } else { 'very poor' })
        if ($a -gt 60) { $short += $wx[-1] }
    } catch { }
    $state.wx_line = $wx -join ' · '; $state.wx_short = $short -join ' · '
    $state.wx_at = Stamp; $state.wx_time = (Get-Date).ToString($TF, $Inv); $netOk = $true
    Set-Health 'wx' 'ok' "Open-Meteo · $City" $true
} catch { Set-Health 'wx' 'bad' "Couldn't reach Open-Meteo" $false }

# ---------------------------------------------------------------- second clock (Settings > Extras)
# data\clock2.txt: diff = seconds that place is ahead of this PC. Asked on every run, so daylight saving
# changes on either side are picked up. geo.ps1 writes the same file when a city is chosen.
$clk2Path = Join-Path $DataDir 'clock2.txt'
if (-not (Test-Path $clk2Path)) { Write-Utf8 $clk2Path "ok=1`r`ncity=`r`nlat=`r`nlon=`r`ndiff=0`r`nlabel=`r`n" }   # the skin reads it either way
if ($Clock2Lat -and $Clock2Lon) {
    try {
        $z = Get-Json "https://api.open-meteo.com/v1/forecast?latitude=$Clock2Lat&longitude=$Clock2Lon&current=is_day&timezone=auto"
        $diff = [int]$z.utc_offset_seconds - [int][TimeZoneInfo]::Local.GetUtcOffset((Get-Date)).TotalSeconds
        Write-Utf8 (Join-Path $DataDir 'clock2.txt') "ok=1`r`ncity=`r`nlat=$Clock2Lat`r`nlon=$Clock2Lon`r`ndiff=$diff`r`nlabel=`r`n"
    } catch { }
}

# ---------------------------------------------------------------- security news
# Watchlist (Settings > Extras), up to 8 names. Read from the file, so a quote in it can't break the command line.
$watch = @()
try {
    foreach ($l in [IO.File]::ReadAllLines($localInc)) {
        if ($l -match '^\s*Watch=(.*)$') { $watch = @($Matches[1].Trim().Trim('"').Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_.Length -ge 2 } | Select-Object -First 8) }
    }
} catch { }
# Four sources, newest first. The same story from two of them becomes one entry ("Hacker News + Krebs").
# data\news.txt (written at the end) holds the 8 stories the news card pages through.
$top3 = @(); $stories = @()
function X-Text($n) { if ($n -is [Xml.XmlElement]) { return Clean $n.InnerText }; if ($n -is [array]) { return X-Text $n[0] }; return Clean ([string]$n) }
function Plain-Html([string]$h) { return Clean ([Net.WebUtility]::HtmlDecode(($h -replace '<[^>]+>', ' '))) }
# The words that say what a headline is about, to spot the same story in two sources.
function Key-Words([string]$t) {
    $stop = 'after', 'with', 'from', 'that', 'this', 'into', 'over', 'their', 'have', 'been', 'uses', 'using', 'used', 'more', 'than', 'about', 'what', 'when', 'your', 'could', 'attack', 'attacks', 'attackers', 'hackers', 'hacker', 'security', 'cyber', 'flaw', 'flaws', 'vulnerability', 'vulnerabilities', 'malware', 'data', 'exploit', 'exploited', 'critical'
    return @([regex]::Matches($t.ToLowerInvariant(), '[a-z0-9][a-z0-9\-]{3,}') | ForEach-Object { $_.Value } | Where-Object { $stop -notcontains $_ } | Select-Object -Unique)
}
$feedsOk = 0; $feedCount = 0
foreach ($f in $feeds) {
    try {
        $xml = Get-Bytes $f[1] 12
        $rss = New-Object Xml.XmlDocument; $rss.XmlResolver = $null
        $ms = New-Object IO.MemoryStream (, $xml); $rss.Load($ms)
        $feedsOk++
        foreach ($it in @($rss.rss.channel.item)) {
            $title = Plain-Html (X-Text $it.title); $link = X-Text $it.link
            if (-not $title -or $link -notmatch '^https?://' -or $title -match '(?i)^ISC Stormcast|\bwebinar\b') { continue }
            try { $when = [datetime]::Parse((X-Text $it.pubDate), $Inv) } catch { continue }
            if (((Get-Date) - $when).TotalDays -gt 7) { continue }
            $feedCount++
            if ($f[0] -eq 'SANS') { $title = $title -replace ',\s*\(\w{3}, \w{3} \d+\w*\)$', '' }
            $desc = Plain-Html (X-Text $it.description)
            $stories += @{ t = $title; l = $link; w = $when; src = @($f[0]); d = $desc; k = (Key-Words $title); tag = ''; aff = ''; id = '0' }
        }
    } catch { }
}
$state.watch = ''; $state.watch_id = '0'
if ($feedsOk -gt 0 -and $stories.Count -gt 0) {
    $merged = @()
    foreach ($st in ($stories | Sort-Object { $_.w } -Descending | Select-Object -First 40)) {
        $same = $null
        foreach ($m in $merged) {
            if ($m.src -contains $st.src[0]) { continue }
            $common = @($st.k | Where-Object { $m.k -contains $_ }).Count; $least = [math]::Min($st.k.Count, $m.k.Count)
            if ($common -ge 3 -and $common / $least -ge 0.5) { $same = $m; break }
            if ($common -ge 1 -and $st.t -match 'CVE-\d{4}-\d{4,}' -and $m.t -match $Matches[0]) { $same = $m; break }
        }
        if ($same) { $same.src += $st.src[0] } else { $merged += $st }
    }
    foreach ($st in $merged) {
        # A number that stays the same for the same story: for the watchlist message and for "already read".
        $h = [long]7; foreach ($ch in $st.l.ToCharArray()) { $h = ($h * 31 + [int]$ch) % 1000000007 }
        $st.id = [string]$h
        if ($st.t -match '(?i)actively exploited|exploited in|under attack|in the wild|zero-day|0-day') { $st.tag = 'Exploited' }
        elseif ($st.t -match '(?i)critical|\bRCE\b|remote code execution|wormable') { $st.tag = 'Critical' }
    }
    $stories = $merged
    Set-Health 'news' $(if ($feedsOk -ge 3) { 'ok' } else { 'warn' }) ('{0} of {1} sources · {2} stories' -f $feedsOk, $feeds.Count, $feedCount) $true
} else { $stories = @(); Set-Health 'news' 'bad' "Couldn't reach the news sources" $false }

# ---------------------------------------------------------------- your team: next match + form
function Get-Side($ev) {
    $c = @($ev.competitions)[0]
    $me = $null; $opp = $null
    foreach ($t in @($c.competitors)) {
        if ([string]$t.team.id -eq [string]$TeamId) { $me = $t } else { $opp = $t }
    }
    return @{ c = $c; me = $me; opp = $opp }
}
function Score($competitor) {
    $s = $competitor.score
    if ($null -eq $s) { return $null }
    if ($s -is [string] -or $s -is [int] -or $s -is [double]) { return [int]$s }
    if ($null -ne $s.value) { return [int]$s.value }
    if ($null -ne $s.displayValue) { return [int]$s.displayValue }
    return $null
}
function Short-Name([string]$n) {
    if ($n -eq 'Barcelona') { return 'Barça' }
    return $n
}
function Comp-Name([string]$n) {
    if ($n -match '(?i)champions') { return 'Champions League' }
    if ($n -match '(?i)conference') { return 'Conference League' }
    if ($n -match '(?i)europa') { return 'Europa League' }
    if ($n -match '(?i)copa del rey') { return 'Copa del Rey' }
    if ($n -match '(?i)supercopa|spanish super') { return 'Supercopa' }
    if ($n -match '(?i)laliga|la liga|primera') { return 'La Liga' }
    if ($n -match '(?i)premier league') { return 'Premier League' }
    if ($n -match '(?i)carabao|league cup') { return 'League Cup' }
    return ($n -replace '^(?i)(Spanish|English|Italian|German|French|Portuguese|Dutch|Belgian|Turkish|Scottish|Mexican|Brazilian|Argentine|Saudi) ', '')
}
$espnOk = $false; $fixturesMissed = 0
$future = @(); $past = @()
foreach ($lg in $leagues) {
    $base = Team-Url $lg
    try { $fxj = Get-Json "$base`?fixture=true"; $espnOk = $true; foreach ($e in @($fxj.events)) { if ($e) { $e | Add-Member -NotePropertyName _lg -NotePropertyValue $lg -Force; $future += $e } } } catch { $fixturesMissed++ }
    try { $past += @((Get-Json $base).events) } catch {}
}
try {
    $now = (Get-Date).ToUniversalTime()
    $next = $future | Where-Object { $_ -and $_.date -and ([datetime]::Parse($_.date, $Inv).ToUniversalTime() -gt $now.AddHours(-5)) } |
        Sort-Object { [datetime]::Parse($_.date, $Inv) } | Select-Object -First 1
    if ($next) {
        $s = Get-Side $next
        $kick = [datetime]::Parse($next.date, $Inv).ToLocalTime()
        $isHome = ($s.me.homeAway -eq 'home')
        $oppName = Clean ([string]$s.opp.team.displayName)
        # Long names ("Manchester United") don't fit the match card: use ESPN's short name ("Man United")
        $oppShort = Clean ([string]$s.opp.team.shortDisplayName)
        if ($oppName.Length -gt 14 -and $oppShort -and $oppShort.Length -lt $oppName.Length) { $oppName = $oppShort }
        if ($isHome) { $state.m_title = "$TeamName vs " + $oppName } else { $state.m_title = $oppName + " vs $TeamName" }
        $state.m_opp = Clean ([string]$s.opp.team.abbreviation)
        $left = $kick - (Get-Date)
        if ($left.TotalMinutes -le 0) { $rel = 'live' }
        elseif ($left.TotalHours -lt 24) { $rel = 'in {0}h {1}m' -f [int][math]::Floor($left.TotalHours), $left.Minutes }
        elseif ($left.TotalHours -lt 48) { $rel = 'in {0}d {1}h' -f [int][math]::Floor($left.TotalDays), $left.Hours }
        else { $d = [int][math]::Round($left.TotalDays); $rel = "in $d days" }
        $state.m_when = $kick.ToString('ddd d MMM · ' + $TF, $Inv) + ' · ' + $rel
        $venue = Clean ([string]$s.c.venue.fullName)
        $venue = $venue -replace '^Spotify ', ''
        $comp = Comp-Name ([string]$next.league.name)
        if ($venue) { $state.m_comp = "$comp · $venue" } else { $state.m_comp = $comp }
        # For live.ps1 and the skin's live window. kick = local seconds since 1601, the same scale as a Rainmeter Time measure.
        $kickSec = [int64]($kick - (New-Object DateTime 1601, 1, 1)).TotalSeconds
        $state.m_link = "https://www.espn.com/soccer/match/_/gameId/$($next.id)"
        Write-Utf8 (Join-Path $DataDir 'match.txt') ("id=$($next.id)`r`nleague=$($next._lg)`r`nkick=$kickSec`r`n")
    } elseif ($fixturesMissed -eq 0) {
        # Nothing scheduled (season over, or a new team): don't leave the last match on the card.
        $state.m_title = 'No upcoming match found'; $state.m_when = ''; $state.m_comp = ''; $state.m_opp = '?'; $state.m_link = ''
        Write-Utf8 (Join-Path $DataDir 'match.txt') "id=`r`nleague=`r`nkick=0`r`n"
    }
    $done = $past | Where-Object {
        $_ -and $_.date -and ([datetime]::Parse($_.date, $Inv).ToUniversalTime() -lt $now) -and
        ($null -ne (Score (Get-Side $_).me))
    } | Sort-Object { [datetime]::Parse($_.date, $Inv) } -Descending | Select-Object -First 5
    $form = @()
    foreach ($ev in $done) {
        $s = Get-Side $ev
        $a = Score $s.me; $b = Score $s.opp
        if ($a -gt $b) { $form += 'W' } elseif ($a -lt $b) { $form += 'L' } else { $form += 'D' }
    }
    if ($form.Count -gt 0) {
        [array]::Reverse($form)   # oldest -> newest, like the design
        for ($k = 0; $k -lt 5; $k++) { if ($k -lt $form.Count) { $state["m_f$($k + 1)"] = $form[$k] } else { $state["m_f$($k + 1)"] = '-' } }
        $last = Get-Side $done[0]
        $lh = $last.c.competitors | Where-Object { $_.homeAway -eq 'home' } | Select-Object -First 1
        $la = $last.c.competitors | Where-Object { $_.homeAway -eq 'away' } | Select-Object -First 1
        $state.m_last = 'Last: {0} {1}–{2}' -f (Short-Name (Clean ([string]$last.opp.team.shortDisplayName))), (Score $lh), (Score $la)
        if ($state.m_last -match 'Last:  ') { $state.m_last = 'Last: {0} {1}–{2}' -f (Clean ([string]$last.opp.team.displayName)), (Score $lh), (Score $la) }
        # A win today puts a trophy on the pill until midnight.
        $lastDay = [datetime]::Parse($done[0].date, $Inv).ToLocalTime().Date
        $wa = Score $last.me; $wb = Score $last.opp
        if ($lastDay -eq (Get-Date).Date -and $wa -gt $wb) { $state.m_won = "Won $wa–$wb" }
    }
} catch { }
# ESPN's schedule can take a while to list a match as finished: fall back on live.txt (full time, kick-off today).
if (-not $state.m_won) {
    try {
        $lf = Join-Path $DataDir 'live.txt'; $mf = Join-Path $DataDir 'match.txt'
        if ((Test-Path $lf) -and (Test-Path $mf)) {
            $lv = @{}; foreach ($ln in [IO.File]::ReadAllLines($lf)) { $i = $ln.IndexOf('='); if ($i -gt 0) { $lv[$ln.Substring(0, $i)] = $ln.Substring($i + 1) } }
            $mk = [regex]::Match([IO.File]::ReadAllText($mf), 'kick=(\d+)')
            if ($lv['state'] -eq 'post' -and $mk.Success -and $lv['bar'] -match '^\d+$') {
                $kd = (New-Object DateTime 1601, 1, 1).AddSeconds([double]$mk.Groups[1].Value).Date
                $sc = [regex]::Match([string]$lv['title'], '(\d+)\s*\S\s*(\d+)')
                if ($kd -eq (Get-Date).Date -and $sc.Success) {
                    $us = [int]$lv['bar']; $them = [int]$sc.Groups[1].Value + [int]$sc.Groups[2].Value - $us
                    if ($us -gt $them) { $state.m_won = "Won $us–$them" }
                }
            }
        }
    } catch { }
}
if ($espnOk) { Set-Health 'match' 'ok' $(if ($state.m_title -and $state.m_title -ne 'No upcoming match found') { "ESPN · $($state.m_title)" } else { 'ESPN · no match scheduled' }) $true }
else { Set-Health 'match' 'bad' "Couldn't reach ESPN" $false }
# Club badge for teams other than Barça (whose badge is drawn in Dash.ini): ESPN logo, 64 px.
if ($TeamId -ne 83) {
    $logo = Join-Path $DataDir "logo_$TeamId.png"
    if (-not (Test-Path $logo)) {
        try {
            Add-Type -AssemblyName System.Drawing
            $bytes = (Invoke-WebRequest -Uri "https://a.espncdn.com/i/teamlogos/soccer/500/$TeamId.png" -Headers @{ 'User-Agent' = $UA } -UseBasicParsing -TimeoutSec 20).Content
            $ms = New-Object IO.MemoryStream (, [byte[]]$bytes)
            $src = [System.Drawing.Image]::FromStream($ms)
            $dst = New-Object System.Drawing.Bitmap 64, 64
            $g = [System.Drawing.Graphics]::FromImage($dst)
            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $g.DrawImage($src, 0, 0, 64, 64); $g.Dispose()
            $dst.Save($logo, [System.Drawing.Imaging.ImageFormat]::Png)
            $dst.Dispose(); $src.Dispose(); $ms.Dispose()
        } catch { }
    }
}

# ---------------------------------------------------------------- GitHub contributions -> PNG
try {
    $html = Get-Text $graphUrl
    $levels = @{}
    $tips = @{}
    foreach ($m in [regex]::Matches($html, '<tool-tip\b[^>]*\bfor="([^"]+)"[^>]*>(\d+|No) contributions?')) {
        $tips[$m.Groups[1].Value] = $(if ($m.Groups[2].Value -eq 'No') { 0 } else { [int]$m.Groups[2].Value })
    }
    $ghCounts = @{}
    foreach ($m in [regex]::Matches($html, '<td\b[^>]*\bdata-date="(\d{4}-\d{2}-\d{2})"[^>]*>')) {
        $tag = $m.Value
        $lv = [regex]::Match($tag, 'data-level="(\d)"')
        if ($lv.Success) { $levels[$m.Groups[1].Value] = [int]$lv.Groups[1].Value }
        $id = [regex]::Match($tag, '\bid="([^"]+)"')
        if ($id.Success -and $tips.ContainsKey($id.Groups[1].Value)) { $ghCounts[$m.Groups[1].Value] = $tips[$id.Groups[1].Value] }
    }
    if ($levels.Count -gt 0) {
        $lastDay = [datetime]::ParseExact(($levels.Keys | Sort-Object | Select-Object -Last 1), 'yyyy-MM-dd', $Inv)
        # Streak: consecutive days with contributions, ending today (or yesterday if nothing yet today).
        $dayKey = { param($dt) $dt.ToString('yyyy-MM-dd', $Inv) }
        $todayDone = [int]($levels[(& $dayKey $lastDay)] -gt 0)
        $cur = $(if ($todayDone) { $lastDay } else { $lastDay.AddDays(-1) })
        $streak = 0
        while ($levels.ContainsKey((& $dayKey $cur)) -and $levels[(& $dayKey $cur)] -gt 0) { $streak++; $cur = $cur.AddDays(-1) }
        $state.gh_streak = [string]$streak
        $state.gh_today = [string]$todayDone
        $weeks = 24
        $start = $lastDay.AddDays( - [int]$lastDay.DayOfWeek).AddDays( - 7 * ($weeks - 1))
        Add-Type -AssemblyName System.Drawing
        $cell = 18; $gap = 6; $r = 4
        $bmp = New-Object System.Drawing.Bitmap ($weeks * ($cell + $gap) - $gap), (7 * ($cell + $gap) - $gap)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $g.Clear([System.Drawing.Color]::Transparent)
        $palette = @(
            [System.Drawing.Color]::FromArgb(46, 128, 128, 128),
            [System.Drawing.Color]::FromArgb(95, 46, 160, 67),
            [System.Drawing.Color]::FromArgb(150, 46, 160, 67),
            [System.Drawing.Color]::FromArgb(210, 46, 160, 67),
            [System.Drawing.Color]::FromArgb(255, 57, 189, 82))
        for ($c = 0; $c -lt $weeks; $c++) {
            for ($d = 0; $d -lt 7; $d++) {
                $day = $start.AddDays($c * 7 + $d)
                if ($day -gt $lastDay) { continue }
                $key = $day.ToString('yyyy-MM-dd', $Inv)
                $lvl = 0; if ($levels.ContainsKey($key)) { $lvl = [math]::Min(4, $levels[$key]) }
                $x = $c * ($cell + $gap); $y = $d * ($cell + $gap)
                $path = New-Object System.Drawing.Drawing2D.GraphicsPath
                $path.AddArc($x, $y, 2 * $r, 2 * $r, 180, 90)
                $path.AddArc($x + $cell - 2 * $r, $y, 2 * $r, 2 * $r, 270, 90)
                $path.AddArc($x + $cell - 2 * $r, $y + $cell - 2 * $r, 2 * $r, 2 * $r, 0, 90)
                $path.AddArc($x, $y + $cell - 2 * $r, 2 * $r, 2 * $r, 90, 90)
                $path.CloseFigure()
                $brush = New-Object System.Drawing.SolidBrush $palette[$lvl]
                $g.FillPath($brush, $path)
                $brush.Dispose(); $path.Dispose()
            }
        }
        $g.Dispose()
        $name = 'gh_{0}.png' -f (Get-Date).ToString('yyyyMMddHHmmss', $Inv)
        $bmp.Save((Join-Path $DataDir $name), [System.Drawing.Imaging.ImageFormat]::Png)
        $bmp.Dispose()
        # Keep the previous image too: Rainmeter still shows it until it re-reads state.txt.
        Get-ChildItem -Path $DataDir -Filter 'gh_*.png' | Where-Object { $_.Name -ne $name -and $_.Name -ne $state.gh_file } | Remove-Item -Force -ErrorAction SilentlyContinue
        $state.gh_file = $name
        $ghGraphOk = $true
    }
} catch { }

# ---------------------------------------------------------------- GitHub status (public API, no token)
try {
    $gh = @{ 'User-Agent' = $UA; 'Accept' = 'application/vnd.github+json' }
    $repos = @((Get-Json $repoUrl) | ForEach-Object { $_ } | Where-Object { $_ })   # 5.1 returns a JSON array as one object
    $stars = 0; foreach ($r in $repos) { $stars += [int]$r.stargazers_count }
    $prFound = Get-Json $prUrl
    $isFound = Get-Json $issueUrl
    $prs = [int]$prFound.total_count; $iss = [int]$isFound.total_count
    $fail = @{ id = '0'; repo = ''; name = ''; link = '' }
    $bits = @(); $ci = 'none'
    $lastRepo = $repos | Where-Object { -not $_.fork } | Select-Object -First 1
    if ($lastRepo) {
        try {
            $run = @((Invoke-RestMethod -Uri "https://api.github.com/repos/$GitHubUser/$($lastRepo.name)/actions/runs?per_page=1" -Headers $gh -TimeoutSec 20).workflow_runs) | Select-Object -First 1
            if ($run) {
                if ($run.status -ne 'completed') { $ci = 'run'; $bits += 'CI …' }
                elseif ($run.conclusion -eq 'success') { $ci = 'ok'; $bits += 'CI ✓' }
                elseif ($run.conclusion -in 'failure', 'timed_out', 'startup_failure') { $ci = 'fail'; $bits += 'CI ✗'; $fail = @{ id = [string]$run.id; repo = [string]$lastRepo.name; name = ("$($run.name) · $($run.display_title)" -replace '\s+', ' '); link = [string]$run.html_url } }
            }
        } catch { }
    }
    $bits += $(if ($prs -eq 1) { '1 PR' } else { "$prs PRs" })
    $bits += $(if ($iss -eq 1) { '1 issue' } else { "$iss issues" })
    $bits += "★ $stars"
    $state.gh_stat = $bits -join ' · '
    $state.gh_ci = $ci

    # The three to show when you click that line: your pull requests first, then issues on your repositories (newest activity first).
    $rows = @(@($prFound.items | Where-Object { $_ } | ForEach-Object { @{ k = 'PR'; i = $_ } }) + @($isFound.items | Where-Object { $_ } | ForEach-Object { @{ k = '●'; i = $_ } })) | Select-Object -First 3
    $rows = @($rows); $gl = @()
    for ($n = 1; $n -le 3; $n++) {
        if ($n -gt $rows.Count) { $gl += "k$n=", "t$n=", "s$n=", "l$n=https://github.com/$GitHubUser"; continue }
        $it = $rows[$n - 1].i
        $repo = ([string]$it.repository_url -split '/repos/')[-1]; $short = $repo -replace ('(?i)^' + [regex]::Escape($GitHubUser) + '/'), ''
        $days = [int][math]::Floor(((Get-Date).ToUniversalTime() - ([DateTimeOffset]::Parse([string]$it.created_at, [Globalization.CultureInfo]::InvariantCulture)).UtcDateTime).TotalDays)
        $extra = $(if ($days -lt 1) { 'today' } elseif ($days -eq 1) { '1 day' } elseif ($days -lt 60) { "$days days" } else { "$([int][math]::Floor($days / 30)) months" })
        if ($rows[$n - 1].k -eq 'PR') {
            try {
                $checks = @((Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/commits/refs/pull/$($it.number)/head/check-runs?per_page=50" -Headers $gh -TimeoutSec 15).check_runs | Where-Object { $_ })
                if ($checks | Where-Object { $_.conclusion -in 'failure', 'timed_out', 'cancelled', 'action_required' }) { $extra = "checks fail · $extra" }
                elseif ($checks | Where-Object { $_.status -ne 'completed' }) { $extra = "checks running · $extra" }
                elseif ($checks.Count) { $extra = "checks pass · $extra" }
            } catch { }
        }
        $gl += "k$n=$($rows[$n - 1].k)", ("t$n=" + (([string]$it.title -replace '\s+', ' ') -replace '"', '”')), "s$n=$short #$($it.number) · $extra", "l$n=$($it.html_url)"
    }
    $left = $prs + $iss - $rows.Count
    $gl += $(if ($left -gt 0) { "more=$left more on github.com ↗" } elseif ($rows.Count) { 'more=Open github.com ↗' } else { 'more=Nothing open right now' })
    $gl += $(if ($iss -gt 3 -or $prs -eq 0) { "more_link=https://github.com/issues?q=is%3Aopen+user%3A$GitHubUser" } else { "more_link=https://github.com/pulls" })
    $gl += "fail=$($fail.id)", "fail_repo=$($fail.repo)", ('fail_name=' + ($fail.name -replace '"', '”')), "fail_link=$($fail.link)"
    [IO.File]::WriteAllText((Join-Path $DataDir 'ghlist.txt'), (($gl -join "`r`n") + "`r`n"), (New-Object Text.UTF8Encoding $false))
    $netOk = $true
    $ghApiOk = $true
} catch { }
# GitHub anniversary: on the day the account was created, the greeting says "N years on GitHub today".
try {
    $ghUser = Get-Json $userUrl
    $born = [datetime]::Parse([string]$ghUser.created_at, $Inv).ToLocalTime()
    $td = Get-Date
    if ($born.Month -eq $td.Month -and $born.Day -eq $td.Day -and $td.Year -gt $born.Year) { $state.gh_anniv = [string]($td.Year - $born.Year) }
} catch { }
if ($ghGraphOk -and $ghApiOk) { Set-Health 'gh' 'ok' "Graph, streak and status · $GitHubUser" $true }
elseif ($ghGraphOk) { Set-Health 'gh' 'warn' 'Graph OK · status line failed (60 calls an hour limit?)' $true }
elseif ($ghApiOk) { Set-Health 'gh' 'warn' 'Status OK · graph failed' $true }
else { Set-Health 'gh' 'bad' "Couldn't reach GitHub" $false }

# ---------------------------------------------------------------- does a news story affect this PC?
# CISA's list of actively exploited flaws (cached as cve|vendor|product, refreshed twice a day),
# matched against the news titles, then against the programs Windows lists as installed.
try {
    $kevPath = Join-Path $DataDir 'kev.txt'
    if (-not (Test-Path $kevPath) -or ((Get-Date) - (Get-Item $kevPath).LastWriteTime).TotalHours -gt 12) {
        try {
            $raw = (Invoke-WebRequest -Uri 'https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json' -Headers @{ 'User-Agent' = $UA } -UseBasicParsing -TimeoutSec 30).Content
            $sbK = New-Object Text.StringBuilder
            foreach ($m in [regex]::Matches($raw, '"cveID":\s*"([^"]+)",\s*"vendorProject":\s*"([^"]*)",\s*"product":\s*"([^"]*)"')) {
                [void]$sbK.Append($m.Groups[1].Value).Append('|').Append($m.Groups[2].Value).Append('|').Append($m.Groups[3].Value).Append("`n")
            }
            if ($sbK.Length -gt 1000) { Write-Utf8 $kevPath $sbK.ToString() }
        } catch { }
    }
    if (Test-Path $kevPath) {
        $kev = @{}; $products = @{}
        foreach ($line in [IO.File]::ReadAllLines($kevPath)) {
            $p = $line.Split('|'); if ($p.Count -lt 3) { continue }
            $kev[$p[0]] = $p
            if ($p[2].Length -ge 4 -and $p[2] -notmatch '(?i)^(multiple|unknown)') { $products[$p[2]] = $p[1] }
        }
        $installed = $null
        foreach ($st in @($stories | Select-Object -First 25)) {
            $title = $st.t
            $prod = ''
            $cve = [regex]::Match($title, 'CVE-\d{4}-\d{4,}')
            if ($cve.Success -and $kev.ContainsKey($cve.Value)) { $prod = $kev[$cve.Value][2] }
            elseif ($title -match '(?i)exploit|zero-day|0-day|in the wild|under attack') {
                foreach ($pn in ($products.Keys | Sort-Object Length -Descending)) {
                    if ($title -match ('(?i)\b' + [regex]::Escape($pn) + '\b')) {
                        # A one-word name can be an everyday word ("Edge devices"): then the maker must be named too.
                        if ($pn -notmatch '\s' -and $pn -notmatch '^(Chrome|Chromium|Windows|WinRAR|Firefox|7-Zip|Acrobat|Excel|Outlook)$' -and
                            $title -notmatch ('(?i)\b' + [regex]::Escape($products[$pn]) + '\b')) { continue }
                        $prod = $pn; break
                    }
                }
                if (-not $prod -and $title -match '(?i)\bChrome\b') { $prod = 'Chrome' }
            }
            if (-not $prod) { continue }
            if ($prod -match '(?i)^Windows') {
                $os = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue)
                $st.aff = $(if ([int]$os.CurrentBuildNumber -ge 22000) { 'Windows 11' } else { 'Windows 10' }); continue
            }
            if ($null -eq $installed) {
                $installed = @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
                    Where-Object { $_.DisplayName } | Select-Object DisplayName, DisplayVersion)
            }
            $terms = @($prod)
            if ($prod -match '(?i)chrom') { $terms = 'Google Chrome', 'Microsoft Edge', 'Brave', 'Opera', 'Vivaldi' }
            $hit = $null
            foreach ($term in $terms) {
                $hit = $installed | Where-Object { $_.DisplayName -match ('(?i)\b' + [regex]::Escape($term) + '\b') } | Select-Object -First 1
                if ($hit) { break }
            }
            if ($hit) {
                $name = (($hit.DisplayName -replace '\s*\(.*?\)', '') -replace '\s+\d[\d.]*$', '').Trim()
                $ver = ([string]$hit.DisplayVersion -split '\.')[0]
                $txt = $(if ($ver -and $name -notmatch [regex]::Escape($ver)) { "$name $ver" } else { $name })
                if ($txt.Length -gt 30) { $txt = $txt.Substring(0, 30).Trim() }
                $st.aff = $txt
            }
        }
    }
} catch { }

# The order of the card: a story on the watchlist (newest, up to 3 days old), then known-exploited flaws in
# something installed here, then the newest.
if ($stories.Count -gt 0) {
    if ($watch.Count -gt 0) {
        foreach ($st in $stories) {
            if (((Get-Date) - $st.w).TotalDays -gt 3) { continue }
            foreach ($t in $watch) { if (($st.t + ' ' + $st.d) -match ('(?i)(?<!\w)' + [regex]::Escape($t) + '(?!\w)')) { $state.watch = $t; $state.watch_id = $st.id; $st.tag = "Watching: $t"; break } }
            if ($state.watch) { break }
        }
    }
    $pin = @($stories | Where-Object { $_.id -eq $state.watch_id })
    $hot = @($stories | Where-Object { $_.aff -and ((Get-Date) - $_.w).TotalDays -le 3 -and $_.id -ne $state.watch_id })
    $first = @(@($pin) + @($hot) | ForEach-Object { $_.id })
    $stories = @($pin) + @($hot) + @($stories | Where-Object { $first -notcontains $_.id })
    $stories = @($stories | Select-Object -First 8)
    $top3 = @($stories | Select-Object -First 3)
    for ($n = 1; $n -le 2; $n++) {
        $st = $(if ($stories.Count -ge $n) { $stories[$n - 1] } else { @{ t = ''; l = ''; src = @(); aff = ''; tag = '' } })
        $state["n$($n)_title"] = $st.t; $state["n$($n)_link"] = $st.l; $state["n$($n)_aff"] = $st.aff
        $state["n$($n)_meta"] = $st.src -join ' + '
    }
    $state.n1_tag = $stories[0].tag
}

# ---------------------------------------------------------------- calendar (private iCal link in Local.inc)
# Calendars name time zones the internet's way ("Europe/Paris"); .NET Framework only knows Windows' names.
$zones = @{}
foreach ($z in 'Romance Standard Time=Paris,Madrid,Brussels,Copenhagen', 'W. Europe Standard Time=Berlin,Amsterdam,Rome,Vienna,Zurich,Stockholm,Oslo,Luxembourg,Monaco,Malta', 'Central Europe Standard Time=Prague,Budapest,Belgrade,Bratislava,Ljubljana',
    'Central European Standard Time=Warsaw,Zagreb,Sarajevo,Skopje', 'GMT Standard Time=London,Dublin,Lisbon', 'GTB Standard Time=Athens,Bucharest', 'FLE Standard Time=Helsinki,Kiev,Kyiv,Riga,Sofia,Tallinn,Vilnius', 'Turkey Standard Time=Istanbul', 'Russian Standard Time=Moscow',
    'W. Central Africa Standard Time=Tunis,Algiers,Lagos', 'Morocco Standard Time=Casablanca', 'Egypt Standard Time=Cairo', 'South Africa Standard Time=Johannesburg', 'E. Africa Standard Time=Nairobi', 'Israel Standard Time=Jerusalem', 'Arab Standard Time=Riyadh,Kuwait', 'Arabian Standard Time=Dubai',
    'India Standard Time=Kolkata,Calcutta', 'SE Asia Standard Time=Bangkok,Jakarta,Ho_Chi_Minh', 'Singapore Standard Time=Singapore,Manila,Kuala_Lumpur', 'China Standard Time=Shanghai,Hong_Kong', 'Tokyo Standard Time=Tokyo', 'Korea Standard Time=Seoul',
    'AUS Eastern Standard Time=Sydney,Melbourne', 'E. Australia Standard Time=Brisbane', 'W. Australia Standard Time=Perth', 'New Zealand Standard Time=Auckland', 'Eastern Standard Time=New_York,Toronto,Detroit', 'Central Standard Time=Chicago', 'Mountain Standard Time=Denver', 'US Mountain Standard Time=Phoenix',
    'Pacific Standard Time=Los_Angeles,Vancouver', 'E. South America Standard Time=Sao_Paulo', 'Argentina Standard Time=Buenos_Aires', 'SA Pacific Standard Time=Bogota,Lima', 'UTC=UTC,GMT,Etc') { $n, $c = $z -split '='; foreach ($x in $c.Split(',')) { $zones[$x] = $n } }
function Ics-Zone([string]$Prop, [string]$Val) {
    if ($Val.EndsWith('Z')) { return [TimeZoneInfo]::Utc }
    $m = [regex]::Match($Prop, 'TZID=(?:"([^"]+)"|([^;:]+))')
    if ($m.Success) {
        $id = $m.Groups[1].Value + $m.Groups[2].Value
        foreach ($n in $id, $zones[($id -split '/')[-1]]) { if ($n) { try { return [TimeZoneInfo]::FindSystemTimeZoneById($n) } catch { } } }
        $z = @([TimeZoneInfo]::GetSystemTimeZones() | Where-Object { $_.DisplayName -eq $id })[0]; if ($z) { return $z }   # Outlook sometimes writes the long name
    }
    return [TimeZoneInfo]::Local
}
# The time as written (in its own zone); $null for an all-day date, which isn't shown.
function Ics-Wall([string]$Val) { if ($Val -match '^\d{8}$') { return $null }; return [datetime]::ParseExact(($Val -replace 'Z$', ''), 'yyyyMMddTHHmmss', $Inv) }
function Ics-Local([datetime]$Wall, $Zone) {
    $w = [DateTime]::SpecifyKind($Wall, 'Unspecified'); if ($Zone.IsInvalidTime($w)) { $w = $w.AddHours(1) }   # the hour skipped when summer time starts
    return [TimeZoneInfo]::ConvertTime($w, $Zone, [TimeZoneInfo]::Local)
}
function Read-IcsTime([string]$Prop, [string]$Val) { $w = Ics-Wall $Val; if ($null -eq $w) { return $null }; return (Ics-Local $w (Ics-Zone $Prop $Val)) }
# The days of one month a monthly rule means: BYDAY=2TU (second Tuesday), -1FR (last Friday), BYMONTHDAY=15, or the start's own day.
function Month-Days([datetime]$First, $R, [datetime]$Start, $Map) {
    $len = [DateTime]::DaysInMonth($First.Year, $First.Month); $out = @()
    if ($R.BYMONTHDAY) { foreach ($d in $R.BYMONTHDAY.Split(',')) { $n = [int]$d; if ($n -lt 0) { $n = $len + 1 + $n }; if ($n -ge 1 -and $n -le $len) { $out += $n } } }
    elseif ($R.BYDAY) {
        foreach ($d in $R.BYDAY.Split(',')) {
            if ($d -notmatch '^([+-]?\d+)?([A-Z]{2})$' -or -not $Map.ContainsKey($Matches[2])) { continue }
            $pos = $(if ($Matches[1]) { [int]$Matches[1] } elseif ($R.BYSETPOS) { [int]($R.BYSETPOS.Split(',')[0]) } else { 0 }); $wd = $Map[$Matches[2]]
            $all = @(1..$len | Where-Object { [int]$First.AddDays($_ - 1).DayOfWeek -eq $wd })
            if ($pos -eq 0) { $out += $all } elseif ($pos -gt 0 -and $pos -le $all.Count) { $out += $all[$pos - 1] } elseif ($pos -lt 0 -and -$pos -le $all.Count) { $out += $all[$pos] }
        }
    } elseif ($Start.Day -le $len) { $out += $Start.Day }
    return @($out | Sort-Object -Unique | ForEach-Object { $First.AddDays($_ - 1) + $Start.TimeOfDay })
}
if ($CalendarUrl) {
    try {
        $url = $CalendarUrl -replace '^webcal://', 'https://'
        $host2 = ([uri]$url).Host
        $state.cal_link = $(if ($host2 -match 'google') { 'https://calendar.google.com/' } elseif ($host2 -match 'office365|office\.com|outlook\.office') { 'https://outlook.office.com/calendar/' } elseif ($host2 -match 'outlook|live\.com|hotmail') { 'https://outlook.live.com/calendar/' } elseif ($host2 -match 'icloud') { 'https://www.icloud.com/calendar/' } elseif ($host2) { "https://$host2/" } else { '' })
        $ics = Get-Text $url
        if ($ics -notmatch 'BEGIN:VCALENDAR') { throw 'Not a calendar' }
        $ics = $ics -replace '\r?\n[ \t]', ''
        $now = Get-Date; $horizon = $now.AddDays(7)
        $occ = New-Object Collections.ArrayList
        $moved = @{}
        $map = @{ SU = 0; MO = 1; TU = 2; WE = 3; TH = 4; FR = 5; SA = 6 }
        foreach ($ev in [regex]::Matches($ics, '(?s)BEGIN:VEVENT(.*?)END:VEVENT')) {
            try {   # an odd event is skipped; it mustn't hide the others
                $p = @{}
                foreach ($l in (($ev.Groups[1].Value -replace '(?s)BEGIN:VALARM.*?END:VALARM', '') -split '\r?\n')) {
                    $m = [regex]::Match($l, '^([A-Z-]+)((?:;(?:"[^"]*"|[^":])*)?):(.*)$')
                    if ($m.Success) { $k = $m.Groups[1].Value; if ($k -eq 'EXDATE') { $p['EXDATE'] += @(, @($m.Groups[2].Value, $m.Groups[3].Value)) } elseif (-not $p.ContainsKey($k)) { $p[$k] = @($m.Groups[2].Value, $m.Groups[3].Value) } }
                }
                if (-not $p.DTSTART -or ($p.STATUS -and $p.STATUS[1] -eq 'CANCELLED')) { continue }
                $wall = Ics-Wall $p.DTSTART[1]
                if ($null -eq $wall) { continue }
                $zone = Ics-Zone $p.DTSTART[0] $p.DTSTART[1]
                $title = $(if ($p.SUMMARY) { Clean ($p.SUMMARY[1] -replace '\\n', ' ' -replace '\\(.)', '$1' -replace '"', "'") } else { '' })
                if (-not $title) { $title = 'Event' }
                $uid = $(if ($p.UID) { $p.UID[1] } else { "$title$wall" })
                if ($p['RECURRENCE-ID']) {
                    $rid = Read-IcsTime $p['RECURRENCE-ID'][0] $p['RECURRENCE-ID'][1]
                    if ($rid) { $moved["$uid|$($rid.ToString('s'))"] = 1 }
                }
                $ex = @{}
                foreach ($e in @($p['EXDATE'])) { if ($e) { foreach ($v in $e[1].Split(',')) { $t = Read-IcsTime $e[0] $v; if ($t) { $ex[$t.ToString('s')] = 1 } } } }
                $times = @()
                if ($p.RRULE -and -not $p['RECURRENCE-ID']) {
                    # Counted in the event's own time zone, so 9:00 stays 9:00 there when summer time starts or ends
                    $r = @{}; foreach ($kv in $p.RRULE[1].Split(';')) { $a = $kv.Split('='); if ($a.Count -eq 2) { $r[$a[0]] = $a[1] } }
                    $iv = 1; if ($r.INTERVAL) { $iv = [math]::Max(1, [int]$r.INTERVAL) }
                    $until = $horizon
                    if ($r.UNTIL) { $uz = $(if ($r.UNTIL.EndsWith('Z')) { [TimeZoneInfo]::Utc } else { $zone }); $u2 = Ics-Local (Ics-Wall ($r.UNTIL -replace '^(\d{8})$', '${1}T235959')) $uz; if ($u2 -lt $until) { $until = $u2 } }
                    $count = 0; if ($r['COUNT']) { $count = [int]$r['COUNT'] }   # not $r.COUNT: that is the hashtable's size
                    $made = 0; $days = @(); if ($r.BYDAY) { foreach ($d in $r.BYDAY.Split(',')) { $c = $d -replace '^[+-]?\d+', ''; if ($map.ContainsKey($c)) { $days += $map[$c] } } }
                    $m1 = $wall.Date.AddDays(1 - $wall.Day)
                    # Without a COUNT nothing before today matters: skip straight to it
                    $n = 0
                    if (-not $count) {
                        $gone = ($now - $wall).TotalDays - 2
                        if ($gone -gt 0) { $n = [int][math]::Floor($gone / $(switch ($r.FREQ) { 'DAILY' { 1 } 'WEEKLY' { 7 } 'MONTHLY' { 31 } default { 366 } }) / $iv) }
                    }
                    for ($g = 0; $g -lt 3000; $g++, $n++) {
                        $first = $null; $cands = @()
                        switch ($r.FREQ) {
                            'DAILY' { $first = $wall.AddDays($n * $iv); $cands = @($first | Where-Object { -not $days.Count -or $days -contains [int]$_.DayOfWeek }) }
                            'WEEKLY' { $first = $wall.AddDays(7 * $n * $iv); $cands = @($first); if ($days.Count) { $ws = $(if ($r.WKST -eq 'SU') { 0 } else { 1 }); $first = $first.AddDays( - (([int]$first.DayOfWeek - $ws + 7) % 7)); $cands = @($days | ForEach-Object { $first.AddDays(($_ - $ws + 7) % 7) } | Sort-Object) } }
                            'MONTHLY' { $first = $m1.AddMonths($n * $iv); $cands = Month-Days $first $r $wall $map }
                            'YEARLY' { $first = $wall.AddYears($n * $iv); $cands = @($first) }
                        }
                        if (-not $first -or (Ics-Local $first $zone) -gt $until) { break }
                        foreach ($c in $cands) { if ($c -ge $wall -and ($count -eq 0 -or $made -lt $count)) { $made++; $lt = Ics-Local $c $zone; if ($lt -le $until) { $times += $lt } } }
                        if ($count -and $made -ge $count) { break }
                    }
                } else { $times = @(Ics-Local $wall $zone) }
                foreach ($t in $times) {
                    if ($t -gt $now -and $t -lt $horizon -and -not $ex.ContainsKey($t.ToString('s'))) { [void]$occ.Add([pscustomobject]@{ T = $t; Title = $title; Key = "$uid|$($t.ToString('s'))"; Override = [bool]$p['RECURRENCE-ID'] }) }
                }
            } catch { }
        }
        $next = @($occ | Where-Object { $_.Override -or -not $moved.ContainsKey($_.Key) } | Sort-Object T | Select-Object -First 2)
        $state.cal_line = ''; $state.cal_title = ''; $state.cal_kick = '0'
        if ($next.Count) {
            $fmt = {
                param($o)
                $tt = $o.T.ToString($TF, $Inv)
                $dd = ($o.T.Date - $now.Date).Days
                $when = $(if ($dd -eq 0) { $tt } elseif ($dd -eq 1) { "tomorrow $tt" } else { $o.T.ToString('ddd ', $Inv) + $tt })
                $tl = $o.Title; if ($tl.Length -gt 26) { $tl = $tl.Substring(0, 25).Trim() + '…' }
                "$tl $when"
            }
            $line = & $fmt $next[0]
            if ($next.Count -gt 1) { $line += ' · then ' + (& $fmt $next[1]) }
            $state.cal_line = $line
            $tl0 = $next[0].Title; if ($tl0.Length -gt 18) { $tl0 = $tl0.Substring(0, 17).Trim() + '…' }
            $state.cal_title = $tl0
            $state.cal_kick = [string][int64]($next[0].T - (New-Object DateTime 1601, 1, 1)).TotalSeconds
        }
        Set-Health 'cal' 'ok' $(if ($next.Count) { "Next: $($next[0].Title)" } else { 'Nothing in the next 7 days' }) $true
    } catch { Set-Health 'cal' 'bad' "Couldn't read the calendar" $false }
} else { $state.cal_line = ''; $state.cal_title = ''; $state.cal_kick = '0'; Set-Health 'cal' 'off' 'Not set up' $false }

# ---------------------------------------------------------------- league table
try {
    $st = Get-Json $tableUrl
    # Some leagues are split into groups (MLS: East and West): use the one with our team.
    $group = @($st.children | Where-Object { @($_.standings.entries | ForEach-Object { [string]$_.team.id }) -contains [string]$TeamId })[0]
    if (-not $group) { $state.m_table = ''; Write-Utf8 (Join-Path $DataDir 'table.txt') ("league=`r`n" + ((1..6 | ForEach-Object { "r$_=||||`r`n" }) -join '') + "us=0`r`n") }
    $rows = @()
    foreach ($e in @($group.standings.entries | Where-Object { $_ })) {
        $rk = 0; $pt = 0; $gp = 0; $gd = '0'
        foreach ($s in $e.stats) {
            if ($s.name -eq 'rank') { $rk = [int]$s.value } elseif ($s.name -eq 'points') { $pt = [int]$s.value }
            elseif ($s.name -eq 'gamesPlayed') { $gp = [int]$s.value } elseif ($s.name -eq 'pointDifferential') { $gd = [string]$s.displayValue }
        }
        $nm = Clean ([string]$e.team.shortDisplayName); if (-not $nm) { $nm = Clean ([string]$e.team.displayName) }
        if ([string]$e.team.id -eq [string]$TeamId) { $nm = $TeamName }
        $rows += [pscustomobject]@{ Id = [string]$e.team.id; Rank = $rk; Pts = $pt; GP = $gp; GD = $gd; Name = $nm }
    }
    $me = $rows | Where-Object { $_.Id -eq [string]$TeamId } | Select-Object -First 1
    if ($me -and $me.Rank -gt 0) {
        $ord = "$($me.Rank)" + $(if ($me.Rank % 100 -in 11, 12, 13) { 'th' } else { switch ($me.Rank % 10) { 1 { 'st' } 2 { 'nd' } 3 { 'rd' } default { 'th' } } })
        if ($me.Rank -eq 1) { $other = $rows | Where-Object { $_.Rank -eq 2 } | Select-Object -First 1; $gap = $(if ($other) { '+' + ($me.Pts - $other.Pts) } else { '' }) }
        else { $other = $rows | Where-Object { $_.Rank -eq 1 } | Select-Object -First 1; $gap = $(if ($other) { '-' + ($other.Pts - $me.Pts) } else { '' }) }
        $state.m_table = $(if ($gap) { "$ord · $gap" } else { "$ord · $($me.Pts) pts" })
        # Mini table for the card (data\table.txt): top 6 when we're in the top 4,
        # otherwise the top 2, a gap row and the rows around us.
        $sorted = @($rows | Sort-Object Rank)
        if ($me.Rank -le 4) { $pick = @($sorted | Select-Object -First 6) }
        else {
            $i = [array]::IndexOf($sorted, $me)
            $lo = [Math]::Max(3, [Math]::Min($i - 1, $sorted.Count - 3))
            $pick = @($sorted[0], $sorted[1], $null) + @($sorted[$lo..([Math]::Min($lo + 2, $sorted.Count - 1))])
        }
        $lgName = Comp-Name (Clean ([string]$st.name)); if (-not $lgName) { $lgName = Clean ([string]$st.abbreviation) }
        $tt = 'league=' + $lgName + "`r`n"; $us = 0
        for ($k = 0; $k -lt 6; $k++) {
            $r0 = $(if ($k -lt $pick.Count) { $pick[$k] } else { $null })
            if ($r0) {
                if ($r0.Id -eq [string]$TeamId) { $us = $k + 1 }
                $tt += "r$($k + 1)=$($r0.Rank)|$($r0.Name)|$($r0.GP)|$($r0.GD)|$($r0.Pts)`r`n"
            } elseif ($k -lt $pick.Count) { $tt += "r$($k + 1)=|···|||`r`n" } else { $tt += "r$($k + 1)=||||`r`n" }
        }
        $tt += "us=$us`r`n"
        Write-Utf8 (Join-Path $DataDir 'table.txt') $tt
    }
} catch { }

# ---------------------------------------------------------------- Ada's line (once per part of the day)
# One security headline in one plain sentence ('' when Ollama doesn't answer or the answer is unusable).
function Plain-News([string]$Headline) {
    $system = 'Rewrite a security news headline as one short sentence in plain English for a developer: what is happening, in under 16 words. ' +
              'Keep a product or malware name only if it helps. Use only what the headline says. Present tense, no preamble, no quotes, no markdown, no advice. ' +
              'Terms: ClickFix = fake error or CAPTCHA pages that trick people into pasting a command; RCE = attackers can run code remotely; ' +
              'zero-day = exploited before a fix exists; worming = spreads to other machines on its own; backdoor or RAT = gives attackers remote control; ' +
              'infostealer = steals saved passwords and cookies; supply-chain = malicious code in a trusted package or update. ' +
              'Example: "Chrome Zero-Day CVE-2026-1234 Actively Exploited in the Wild" -> A Chrome flaw is being exploited before most people have patched it.'
    try {
        $body = @{ model = $Model; system = $system; prompt = "Headline: $Headline"; stream = $false; options = @{ num_predict = 60; temperature = 0.3 } }
        if ($Model -match '(?i)qwen3|deepseek-r1|gpt-oss|magistral') { $body.think = $false }   # thinking models: answer directly
        $body = $body | ConvertTo-Json -Depth 4
        $res = Invoke-RestMethod -Method Post -Uri "$OllamaUrl/api/generate" -Body ([Text.Encoding]::UTF8.GetBytes($body)) -ContentType 'application/json; charset=utf-8' -TimeoutSec 150
        $news = (Clean (([string]$res.response) -replace '(?s)<think>.*?</think>', '' -replace '\*+', '')).Trim('"', ' ')
        $news = ($news -replace '^(?i)(Sure[,!.]?|Here.*?:)\s*', '' -replace '^.*?->\s*', '').Trim()
        if ($news -and $news -notmatch '[.!?]$') { $news += '.' }
        if ($news.Length -gt 130) { $news = '' }
    } catch { $news = '' }
    return $news
}
$now = Get-Date
$part = if ($now.Hour -ge 5 -and $now.Hour -lt 12) { 'morning' } elseif ($now.Hour -ge 12 -and $now.Hour -lt 17) { 'afternoon' } elseif ($now.Hour -ge 17 -and $now.Hour -lt 22) { 'evening' } else { 'night' }
$today = $now.ToString('yyyy-MM-dd', $Inv)
$cacheKey = "$today $part|ollama7|$Clock24$TempF$TeamId|"
$cachePath = Join-Path $DataDir 'morning.txt'
$cached = ''
if (Test-Path $cachePath) { $cached = [IO.File]::ReadAllText($cachePath) }
if ($cached.StartsWith($cacheKey)) {
    # Cached as "<line><TAB><plain news sentence>"
    $c = $cached.Substring($cacheKey.Length).Split("`t")
    $state.morning = $c[0]
    if ($c.Count -gt 1) { $state.n1_plain = $c[1] }
    # The top headline changed since: say the new one plainly too.
    if ($AdaOn -and $state.n1_title -and ($c.Count -lt 3 -or $c[2] -ne $state.n1_title)) {
        $state.n1_plain = Plain-News $state.n1_title
        if ($state.n1_plain) { Write-Utf8 $cachePath "$cacheKey$($c[0])`t$($state.n1_plain)`t$($state.n1_title)" }
    }
} else {
    # Say when the match is in words, so the model doesn't have to work out "tomorrow" itself.
    $matchWhen = ''
    if ($state.m_when -match '^\w{3} (\d{1,2}) (\w{3}) · ([\d:]+(?: [AP]M)?)') {
        try {
            $md = [datetime]::ParseExact("$($Matches[1]) $($Matches[2]) $($now.Year)", 'd MMM yyyy', $Inv)
            if ($md -lt $now.Date.AddDays(-30)) { $md = $md.AddYears(1) }
            $days = ($md - $now.Date).Days
            $dayWord = if ($days -eq 0 -and $now.Hour -ge 12 -and [datetime]::ParseExact($Matches[3], $TF, $Inv).Hour -ge 18) { 'tonight' } elseif ($days -eq 0) { 'today' } elseif ($days -eq 1) { 'tomorrow' } elseif ($days -lt 7) { 'on ' + $md.ToString('dddd', $Inv) } else { 'on ' + $md.ToString('dddd d MMMM', $Inv) }
            $matchWhen = "$dayWord at $($Matches[3])"
        } catch { }
    }
    # Weather and match are plain facts, so the script writes those sentences itself (small models
    # garbled them); the model only turns the security headline into one plain sentence.
    $parts = @()
    if ($state.cond) {
        $wx = "$($state.cond)"
        $tNow = 0; $hi = $null; $lo = $null
        [void][int]::TryParse(($state.temp -replace '[^\d-]', ''), [ref]$tNow)
        if ($state.hilo -match 'H (-?\d+)° L (-?\d+)°') { $hi = [int]$Matches[1]; $lo = [int]$Matches[2] }
        if ($null -ne $hi -and $now.Hour -ge 5 -and $now.Hour -lt 15 -and $hi -gt $tNow + 1) { $wx += ", up to $hi° later" }
        elseif ($null -ne $lo -and ($now.Hour -ge 17 -or $now.Hour -lt 5) -and $lo -lt $tNow - 1) { $wx += ", dropping to $lo° tonight" }
        # A bare condition ("Cloudy.") only repeats the header: say it only when there is nothing else to say.
        if ($wx -ne $state.cond -or -not ($state.m_title -and $matchWhen)) { $parts += "$wx." }
    }
    if ($state.m_title -and $matchWhen) {
        # The match card names the opponent
        $parts += "$TeamName play $matchWhen."
    }
    $news = ''
    if ($state.n1_title -and $AdaOn) { $news = Plain-News $state.n1_title }
    # The plain news sentence goes with the headline in the news card (n1_plain), not in this line
    $line = ($parts -join ' ').Trim()
    $state.morning = $line
    $state.n1_plain = $news
    # Cache only when the model answered, so a cold Ollama is retried at the next refresh.
    if ($news) { Write-Utf8 $cachePath "$cacheKey$line`t$news`t$($state.n1_title)" }
}
# ---------------------------------------------------------------- daily digest: the top 3 stories, one plain line each
# data\digest.txt, written once a day (from 5 AM, when Ada and the news both answer). ok=0 hides the link in the skin.
$digPath = Join-Path $DataDir 'digest.txt'
$dig = @{}
if (Test-Path $digPath) { foreach ($l in [IO.File]::ReadAllLines($digPath)) { $i = $l.IndexOf('='); if ($i -gt 0) { $dig[$l.Substring(0, $i)] = $l.Substring($i + 1) } } }
$digDay = $now.AddHours(-5).ToString('yyyy-MM-dd', $Inv)
if ($AdaOn -and $dig['day'] -ne $digDay -and $top3.Count -eq 3 -and $state.n1_plain) {
    $lines = @()
    foreach ($st in $top3) {
        $x = $(if ($st.t -eq $state.n1_title -and $state.n1_plain) { $state.n1_plain } else { Plain-News $st.t })
        if (-not $x) { break }
        $lines += $x
    }
    if ($lines.Count -eq 3) {
        $dig = @{ day = $digDay }
        for ($i = 1; $i -le 3; $i++) { $dig["t$i"] = $lines[$i - 1]; $dig["l$i"] = $top3[$i - 1].l; $dig["h$i"] = $top3[$i - 1].t; $dig["i$i"] = $top3[$i - 1].id }
    }
}
$digOk = $(if ($AdaOn -and $dig['day'] -eq $digDay) { 1 } else { 0 })
$dt = "ok=$digOk`r`nday=$($dig['day'])`r`n"
for ($i = 1; $i -le 3; $i++) { $dt += "t$i=$($dig["t$i"])`r`nl$i=$($dig["l$i"])`r`nh$i=$($dig["h$i"])`r`n" }
for ($i = 1; $i -le 3; $i++) { $dt += "i$i=$(if ($dig["i$i"]) { $dig["i$i"] } else { 0 })`r`n" }
Write-Utf8 $digPath $dt
# The news card: 8 stories (title, link, source and age, tag, affects-you, id, a short text for the tooltip), then the
# longer texts Ada explains from. Kept as it was when no source answered.
$newsPath = Join-Path $DataDir 'news.txt'
if ($stories.Count -gt 0 -or -not (Test-Path $newsPath)) {
    $nt = "n=$($stories.Count)`r`n"; $long = ''
    for ($i = 1; $i -le 8; $i++) {
        $st = $(if ($i -le $stories.Count) { $stories[$i - 1] } else { $null })
        if ($null -eq $st) { $nt += "t$i=$(if ($i -eq 1) { 'Security news unavailable' })`r`nl$i=`r`nm$i=`r`ng$i=`r`na$i=`r`ni$i=0`r`nd$i=`r`n"; continue }
        $short = $st.d; if ($short.Length -gt 180) { $short = $short.Substring(0, 180); $short = $short.Substring(0, [math]::Max(100, $short.LastIndexOf(' '))).TrimEnd(',', ';', '.') + '…' }
        if ($i -eq 1 -and $state.n1_plain) { $short = $state.n1_plain }
        $body = $st.d; if ($body.Length -gt 600) { $body = $body.Substring(0, 600) }
        # Text in a bang must not hold a straight quote (it would end the argument)
        $nt += "t$i=$($st.t -replace '"', "'")`r`nl$i=$($st.l -replace '"', '%22')`r`nm$i=$($st.src -join ' + ') · $(Age $st.w)`r`ng$i=$($st.tag)`r`na$i=$($st.aff)`r`ni$i=$($st.id)`r`nd$i=$($short -replace '"', "'")`r`n"
        $long += "s$i=$(Clean $body)`r`n"
    }
    Write-Utf8 $newsPath ($nt + $long)
}
# ---------------------------------------------------------------- Sunday recap
# The skin keeps running totals in stats.inc; week.txt holds the totals at the start of the week.
try {
    $monday = $now.Date.AddDays( - (([int]$now.DayOfWeek + 6) % 7))
    $weekKey = $monday.ToString('yyyy-MM-dd', $Inv)
    $statMusic = 0; $statFocus = 0
    $statsPath = Join-Path $DataDir 'stats.inc'
    if (Test-Path $statsPath) {
        foreach ($line in [IO.File]::ReadAllLines($statsPath)) {
            if ($line -match '^StatMusic=(\d+)') { $statMusic = [int]$Matches[1] }
            if ($line -match '^StatFocus=(\d+)') { $statFocus = [int]$Matches[1] }
        }
    }
    $weekPath = Join-Path $DataDir 'week.txt'
    $wk = @{}
    if (Test-Path $weekPath) { foreach ($line in [IO.File]::ReadAllLines($weekPath)) { $i = $line.IndexOf('='); if ($i -gt 0) { $wk[$line.Substring(0, $i)] = $line.Substring($i + 1) } } }
    if ($wk['week'] -ne $weekKey) {
        # New week: keep the day snapshots (s_<date>), start the totals again
        $keep = @{}; foreach ($k in $wk.Keys) { if ($k -like 's_*') { $keep[$k] = $wk[$k] } }
        $wk = $keep; $wk['week'] = $weekKey; $wk['music'] = [string]$statMusic; $wk['focus'] = [string]$statFocus
    }
    # Day snapshots: music minutes and focus sessions at the first run of each day (kept 15 days),
    # so the weekly card can show them per day.
    $todayKey = $now.ToString('yyyy-MM-dd', $Inv)
    if (-not $wk.ContainsKey("s_$todayKey")) { $wk["s_$todayKey"] = "$statMusic,$statFocus" }
    $cut = $now.Date.AddDays(-15).ToString('yyyy-MM-dd', $Inv)
    foreach ($k in @($wk.Keys)) { if ($k -like 's_*' -and $k.Substring(2) -lt $cut) { $wk.Remove($k) } }
    if ($now.DayOfWeek -eq [DayOfWeek]::Sunday -and $now.Hour -ge 17) {
        $bits = @()
        if ($ghCounts -and $ghCounts.Count -gt 0) {
            $commits = 0
            foreach ($k in $ghCounts.Keys) { if ($k -ge $weekKey) { $commits += $ghCounts[$k] } }
            $wk['commits'] = [string]$commits
        }
        # GitHub or ESPN sometimes don't answer: fall back on this week's last known numbers.
        if ($wk['commits']) { $c = [int]$wk['commits']; $bits += $(if ($c -eq 1) { '1 commit' } else { "$c commits" }) }
        $w = 0; $d = 0; $l = 0
        foreach ($ev in $past) {
            if (-not $ev -or -not $ev.date) { continue }
            $evDate = [datetime]::Parse($ev.date, $Inv).ToLocalTime()
            if ($evDate -lt $monday -or $evDate -gt $now) { continue }
            $s = Get-Side $ev; $a = Score $s.me; $b = Score $s.opp
            if ($null -eq $a -or $null -eq $b) { continue }
            if ($a -gt $b) { $w++ } elseif ($a -lt $b) { $l++ } else { $d++ }
        }
        $games = $w + $d + $l
        if ($games -gt 0) { $wk['res'] = "$w,$d,$l" }
        elseif (@($past).Count -eq 0 -and $wk['res'] -match '^(\d+),(\d+),(\d+)$') { $w = [int]$Matches[1]; $d = [int]$Matches[2]; $l = [int]$Matches[3]; $games = $w + $d + $l }
        if ($games -gt 0) {
            if ($w -eq $games) { $bits += "$TeamName won $w of $games" }
            else {
                $res = @()
                if ($w) { $res += $(if ($w -eq 1) { '1 win' } else { "$w wins" }) }
                if ($d) { $res += $(if ($d -eq 1) { '1 draw' } else { "$d draws" }) }
                if ($l) { $res += $(if ($l -eq 1) { '1 loss' } else { "$l losses" }) }
                $bits += "$TeamName " + ($res -join ', ')
            }
        }
        $mins = [math]::Max(0, $statMusic - [int]$wk['music'])
        if ($mins -ge 60) { $bits += ('{0} h of music' -f [math]::Round($mins / 60)) } elseif ($mins -gt 0) { $bits += "$mins min of music" }
        $foc = [math]::Max(0, $statFocus - [int]$wk['focus'])
        if ($foc -gt 0) { $bits += $(if ($foc -eq 1) { '1 focus session' } else { "$foc focus sessions" }) }
        if ($bits.Count -gt 0) { $state.morning = 'Your week: ' + ($bits -join ', ') + '.' }
        # ---- weekly card (data\weekcard.txt): per-day bars Monday..Sunday, totals, change vs last week
        $snap = @{}
        foreach ($k in $wk.Keys) { if ($k -like 's_*' -and $wk[$k] -match '^(\d+),(\d+)$') { $snap[$k.Substring(2)] = @([int]$Matches[1], [int]$Matches[2]) } }
        $snapKeys = @($snap.Keys | Sort-Object)
        # Value for a day = next snapshot after it (or now) minus its own snapshot; no snapshot = the widget didn't run that day
        function Day-Delta([string]$day, [int]$idx) {
            if (-not $snap.ContainsKey($day)) { return 0 }
            $next = @($snapKeys | Where-Object { $_ -gt $day } | Select-Object -First 1)
            $end = $(if ($next.Count -gt 0 -and $next[0]) { $snap[$next[0]][$idx] } else { @($statMusic, $statFocus)[$idx] })
            return [math]::Max(0, $end - $snap[$day][$idx])
        }
        $days = 0..6 | ForEach-Object { $monday.AddDays($_).ToString('yyyy-MM-dd', $Inv) }
        $cDay = @($days | ForEach-Object { if ($ghCounts -and $ghCounts.ContainsKey($_)) { [int]$ghCounts[$_] } else { 0 } })
        $mDay = @($days | ForEach-Object { Day-Delta $_ 0 })
        $fDay = @($days | ForEach-Object { Day-Delta $_ 1 })
        function Bars($vals) { $mx = ($vals | Measure-Object -Maximum).Maximum; if (-not $mx) { $mx = 1 }; ($vals | ForEach-Object { [math]::Round(26 * $_ / $mx) }) -join ',' }
        $minus = [char]0x2212
        function Signed($v, [string]$unit) { if ($v -gt 0) { "+$v$unit" } elseif ($v -lt 0) { "$minus$([math]::Abs($v))$unit" } else { '' } }
        function Hours($min) { $h = [math]::Round($min / 60, 1); if ($h -eq [math]::Floor($h)) { [string][int]$h } else { $h.ToString('0.0', $Inv) } }
        $lastMon = $monday.AddDays(-7).ToString('yyyy-MM-dd', $Inv)
        $ct = $(if ($wk['commits']) { [int]$wk['commits'] } else { ($cDay | Measure-Object -Sum).Sum })
        $cd = ''
        if ($ghCounts -and $ghCounts.Count -gt 0) {
            $prev = 0; foreach ($k in $ghCounts.Keys) { if ($k -ge $lastMon -and $k -lt $weekKey) { $prev += $ghCounts[$k] } }
            $cd = Signed ($ct - $prev) ''
        }
        $mt = [math]::Max(0, $statMusic - [int]$wk['music']); $ft = [math]::Max(0, $statFocus - [int]$wk['focus'])
        $md = ''; $fd = ''
        if ($snap.ContainsKey($lastMon) -and $snap.ContainsKey($weekKey)) {
            $pm = $snap[$weekKey][0] - $snap[$lastMon][0]; $pf = $snap[$weekKey][1] - $snap[$lastMon][1]
            $dm = $mt - $pm
            if ([math]::Abs($dm) -ge 30) { $md = Signed ([double](Hours ([math]::Abs($dm)))) ' h'; if ($dm -lt 0) { $md = "$minus$(Hours ([math]::Abs($dm))) h" } }
            $fd = Signed ($ft - $pf) ''
        }
        $mtTxt = $(if ($mt -ge 60) { "$(Hours $mt) h" } else { "$mt min" })
        $resList = @()
        foreach ($ev in $past) {
            if (-not $ev -or -not $ev.date) { continue }
            $evDate = [datetime]::Parse($ev.date, $Inv).ToLocalTime()
            if ($evDate -lt $monday -or $evDate -gt $now) { continue }
            $s = Get-Side $ev; $a = Score $s.me; $b = Score $s.opp
            if ($null -eq $a -or $null -eq $b) { continue }
            $resList += ('{0} {1}{2}{3}' -f $(if ($a -gt $b) { 'W' } elseif ($a -lt $b) { 'L' } else { 'D' }), $a, [char]0x2013, $b)
        }
        if ($resList.Count -gt 0) { $wk['rl'] = $resList -join ' · ' }
        $resTxt = $(if ($resList.Count -gt 0) { $resList -join ' · ' } elseif ($wk['rl']) { $wk['rl'] } else { 'no match this week' })
        $best = ''
        $bi = 0; for ($i = 1; $i -lt 7; $i++) { if ($cDay[$i] -gt $cDay[$bi]) { $bi = $i } }
        if ($cDay[$bi] -gt 0) { $best = 'Best day: {0} · {1}' -f $monday.AddDays($bi).ToString('dddd', $Inv), $(if ($cDay[$bi] -eq 1) { '1 commit' } else { "$($cDay[$bi]) commits" }) }
        $sun = $monday.AddDays(6)
        $range = $(if ($monday.Month -eq $sun.Month) { '{0}{1}{2}' -f $monday.Day, [char]0x2013, $sun.ToString('d MMM', $Inv) } else { '{0}{1}{2}' -f $monday.ToString('d MMM', $Inv), [char]0x2013, $sun.ToString('d MMM', $Inv) })
        $card = "range=$range`r`nc=$(Bars $cDay)`r`nm=$(Bars $mDay)`r`nf=$(Bars $fDay)`r`nct=$ct`r`ncd=$cd`r`nmt=$mtTxt`r`nmd=$md`r`nft=$ft`r`nfd=$fd`r`nres=$resTxt`r`nbest=$best`r`n"
        Write-Utf8 (Join-Path $DataDir 'weekcard.txt') $card
    }
    Write-Utf8 $weekPath ((($wk.Keys | Sort-Object | ForEach-Object { "$_=$($wk[$_])" }) -join "`r`n") + "`r`n")
} catch { }

# ---------------------------------------------------------------- write
# net_at: last run where a web source answered; the widget warns when it gets old (offline).
if ($netOk) { $state.net_at = Stamp; $state.net_time = (Get-Date).ToString($TF, $Inv) }
$state.updated = (Get-Date).ToString($TF, $Inv)
# Ollama: is it running, and is the model installed?
if (-not $AdaOn) { Set-Health 'ada' 'off' 'Turned off in Settings > Sections' $false }
else { try {
    $tags = Get-Json "$OllamaUrl/api/tags" 4
    $models = @($tags.models | ForEach-Object { [string]$_.name })
    if ($models -contains $Model -or $models -contains "${Model}:latest") { Set-Health 'ada' 'ok' "Ollama · $Model ready" $true }
    else { Set-Health 'ada' 'warn' "Ollama runs, but $Model isn't installed" $true }
} catch {
    $installed = (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\Ollama\ollama app.exe')) -or (Get-Command ollama -ErrorAction SilentlyContinue)
    if ($installed -or $OllamaUrl -notmatch '^https?://(localhost|127\.0\.0\.1)(:|/|$)') { Set-Health 'ada' 'bad' 'Not running · start Ollama' $false }
    else { Set-Health 'ada' 'warn' 'Not installed · get it at ollama.com' $false }
} }
# ---------------------------------------------------------------- update check (GitHub releases, about once a day)
# data\update.txt: new (1 when a newer release exists), latest, url, checked. A failed check is retried next run.
try {
    $upPath = Join-Path $DataDir 'update.txt'
    $up = @{}
    if (Test-Path $upPath) { foreach ($line in [IO.File]::ReadAllLines($upPath)) { $i = $line.IndexOf('='); if ($i -gt 0) { $up[$line.Substring(0, $i)] = $line.Substring($i + 1) } } }
    $due = $true
    if ($up['checked']) { try { $due = ((Get-Date) - [datetime]::ParseExact($up['checked'], 'yyyy-MM-dd HH:mm', $Inv)).TotalHours -ge 20 } catch { } }
    if ($due -and $AppVersion) {
        try {
            $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/Givemeboga/Gl1tchDash/releases/latest' -Headers @{ 'User-Agent' = $UA } -UseBasicParsing -TimeoutSec 15
            $up['latest'] = ([string]$rel.tag_name).TrimStart('v'); $up['url'] = [string]$rel.html_url
            $up['checked'] = (Get-Date).ToString('yyyy-MM-dd HH:mm', $Inv)
        } catch { }
    }
    $new = 0
    try { if ($AppVersion -and $up['latest'] -and ([version]$up['latest'] -gt [version]$AppVersion)) { $new = 1 } } catch { }
    Write-Utf8 $upPath ("new=$new`r`nlatest=$($up['latest'])`r`nurl=$($up['url'])`r`nchecked=$($up['checked'])`r`n")
} catch { }
if ($netOk) { Set-Health 'inet' 'ok' 'Online' $true } else { Set-Health 'inet' 'bad' 'Offline' $false }
$bytes = (Get-ChildItem -Path $DataDir -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
$health['size'] = 'Data folder {0:N1} MB · old files cleared each run' -f ($bytes / 1MB)
$hb = New-Object Text.StringBuilder
foreach ($k in $health.Keys) { [void]$hb.Append($k).Append('=').Append((Clean ([string]$health[$k]) -replace '"', '')).Append("`r`n") }
Write-Utf8 $hPath $hb.ToString()
$sb = New-Object Text.StringBuilder
foreach ($k in $state.Keys) { [void]$sb.Append($k).Append('=').Append((Clean ([string]$state[$k]))).Append("`r`n") }
Write-Utf8 $statePath $sb.ToString()
