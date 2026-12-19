# Gl1tchDash data agent
# Fetches weather, security news, Barca's next match, GitHub contributions and
# Ada's morning line, then writes everything to data\state.txt for Rainmeter.
# Works on Windows PowerShell 5.1 (built into Windows) and PowerShell 7.

param(
    [string]$DataDir = (Join-Path $PSScriptRoot '..\data'),
    [double]$Lat = 41.3874,
    [double]$Lon = 2.1686,
    [string]$City = 'Barcelona',
    [string]$GitHubUser = 'octocat',
    [int]$TeamId = 83,
    [string]$Model = 'qwen3:8b',
    [string]$OllamaUrl = 'http://localhost:11434'
)

$ErrorActionPreference = 'Stop'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}
$UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Gl1tchDash/2.0'
$Inv = [Globalization.CultureInfo]::InvariantCulture
if (-not (Test-Path $DataDir)) { New-Item -ItemType Directory -Path $DataDir | Out-Null }
# Rainmeter's !WriteKeyValue can't create a file, so the files it writes to must exist first.
# stats.inc is included by Dash.ini; the skin counts music minutes and finished focus sessions in it.
foreach ($ini in @(@('ask.ini', "[Ask]`r`nQ=`r`n"), @('cover.ini', "[Cover]`r`nPath=`r`n"), @('stats.inc', "[Variables]`r`nStatMusic=0`r`nStatFocus=0`r`n"))) {
    $iniPath = Join-Path $DataDir $ini[0]
    if (-not (Test-Path $iniPath)) { [IO.File]::WriteAllText($iniPath, $ini[1], (New-Object Text.UnicodeEncoding $false, $true)) }
}
# Local.inc holds the user's own settings (not tracked by git); the theme button writes to it.
$localInc = Join-Path $DataDir '..\Local.inc'
if (-not (Test-Path $localInc)) {
    $txt = "; Gl1tchDash: your own settings, not tracked by git. Anything here overrides Variables.inc.`r`n" +
           "; Example: City=Paris / Lat=48.8566 / Lon=2.3522 / GitHubUser=yourname. Save, then right-click > Refresh skin.`r`n[Variables]`r`n"
    [IO.File]::WriteAllText($localInc, $txt, (New-Object Text.UnicodeEncoding $false, $true))
}

function Get-Json([string]$Url) {
    return Invoke-RestMethod -Uri $Url -Headers @{ 'User-Agent' = $UA } -TimeoutSec 20
}
function Clean([string]$s) {
    if ($null -eq $s) { return '' }
    return (($s -replace '[\r\n\t]+', ' ') -replace '\s{2,}', ' ').Trim()
}
function Write-Utf8([string]$Path, [string]$Text) {
    $tmp = "$Path.tmp"
    [IO.File]::WriteAllText($tmp, $Text, (New-Object Text.UTF8Encoding $false))
    Move-Item -Path $tmp -Destination $Path -Force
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
}
$statePath = Join-Path $DataDir 'state.txt'
if (Test-Path $statePath) {
    foreach ($line in [IO.File]::ReadAllLines($statePath)) {
        $i = $line.IndexOf('=')
        if ($i -gt 0) {
            $k = $line.Substring(0, $i)
            if ($state.Contains($k)) { $state[$k] = $line.Substring($i + 1) }
        }
    }
}

# ---------------------------------------------------------------- weather
try {
    $u = 'https://api.open-meteo.com/v1/forecast?latitude={0}&longitude={1}&current=temperature_2m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=1' -f `
        $Lat.ToString($Inv), $Lon.ToString($Inv)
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
} catch { }

# ---------------------------------------------------------------- security news
try {
    $resp = Invoke-WebRequest -Uri 'https://feeds.feedburner.com/TheHackersNews' -Headers @{ 'User-Agent' = $UA } -UseBasicParsing -TimeoutSec 20
    [xml]$rss = $resp.Content
    $items = @($rss.rss.channel.item)
    $critRx = '(?i)critical|zero-day|0-day|actively exploited|\bRCE\b|remote code execution|wormable'
    for ($n = 0; $n -lt 2 -and $n -lt $items.Count; $n++) {
        $it = $items[$n]
        $title = Clean ([string]$it.title)
        $age = ''
        try { $age = ' · ' + (Age ([datetime]::Parse([string]$it.pubDate, $Inv))) } catch {}
        $p = "n$($n + 1)_"
        $state[$p + 'title'] = $title
        $state[$p + 'link'] = Clean ([string]$it.link)
        $state[$p + 'meta'] = 'The Hacker News' + $age
        if ($n -eq 0) {
            if ($title -match '(?i)actively exploited|zero-day|0-day') { $state.n1_tag = 'Exploited' }
            elseif ($title -match $critRx) { $state.n1_tag = 'Critical' }
            else { $state.n1_tag = '' }
        }
    }
} catch { }

# ---------------------------------------------------------------- Barca: next match + form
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
    if ($n -match '(?i)copa') { return 'Copa del Rey' }
    if ($n -match '(?i)super') { return 'Supercopa' }
    if ($n -match '(?i)laliga|la liga|primera') { return 'La Liga' }
    return $n
}
$leagues = 'esp.1', 'uefa.champions', 'esp.copa_del_rey', 'esp.super_cup'
$future = @(); $past = @()
foreach ($lg in $leagues) {
    $base = "https://site.api.espn.com/apis/site/v2/sports/soccer/$lg/teams/$TeamId/schedule"
    try { foreach ($e in @((Get-Json "$base`?fixture=true").events)) { if ($e) { $e | Add-Member -NotePropertyName _lg -NotePropertyValue $lg -Force; $future += $e } } } catch {}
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
        if ($isHome) { $state.m_title = 'Barça vs ' + $oppName } else { $state.m_title = $oppName + ' vs Barça' }
        $state.m_opp = Clean ([string]$s.opp.team.abbreviation)
        $left = $kick - (Get-Date)
        if ($left.TotalMinutes -le 0) { $rel = 'live' }
        elseif ($left.TotalHours -lt 24) { $rel = 'in {0}h {1}m' -f [int][math]::Floor($left.TotalHours), $left.Minutes }
        else { $rel = 'in {0}d {1}h' -f [int][math]::Floor($left.TotalDays), $left.Hours }
        $state.m_when = $kick.ToString('ddd d MMM · h:mm tt', $Inv) + ' · ' + $rel
        $venue = Clean ([string]$s.c.venue.fullName)
        $venue = $venue -replace '^Spotify ', ''
        $comp = Comp-Name ([string]$next.league.name)
        if ($venue) { $state.m_comp = "$comp · $venue" } else { $state.m_comp = $comp }
        # For live.ps1 and the skin's live window. kick = local seconds since 1601, the same scale as a Rainmeter Time measure.
        $kickSec = [int64]($kick - (New-Object DateTime 1601, 1, 1)).TotalSeconds
        Write-Utf8 (Join-Path $DataDir 'match.txt') ("id=$($next.id)`r`nleague=$($next._lg)`r`nkick=$kickSec`r`n")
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
    }
} catch { }

# ---------------------------------------------------------------- GitHub contributions -> PNG
try {
    $html = (Invoke-WebRequest -Uri "https://github.com/users/$GitHubUser/contributions" -Headers @{ 'User-Agent' = $UA } -UseBasicParsing -TimeoutSec 20).Content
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
    }
} catch { }

# ---------------------------------------------------------------- Ada's line (once per part of the day)
$now = Get-Date
$part = if ($now.Hour -ge 5 -and $now.Hour -lt 12) { 'morning' } elseif ($now.Hour -ge 12 -and $now.Hour -lt 17) { 'afternoon' } elseif ($now.Hour -ge 17 -and $now.Hour -lt 22) { 'evening' } else { 'night' }
$today = $now.ToString('yyyy-MM-dd', $Inv)
$cacheKey = "$today $part|ollama4|"
$cachePath = Join-Path $DataDir 'morning.txt'
$cached = ''
if (Test-Path $cachePath) { $cached = [IO.File]::ReadAllText($cachePath) }
if ($cached.StartsWith($cacheKey)) {
    $state.morning = $cached.Substring($cacheKey.Length)
} else {
    # Say when the match is in words, so the model doesn't have to work out "tomorrow" itself.
    $matchWhen = ''
    if ($state.m_when -match '^\w{3} (\d{1,2}) (\w{3}) · ([\d:]+ [AP]M)') {
        try {
            $md = [datetime]::ParseExact("$($Matches[1]) $($Matches[2]) $($now.Year)", 'd MMM yyyy', $Inv)
            if ($md -lt $now.Date.AddDays(-30)) { $md = $md.AddYears(1) }
            $days = ($md - $now.Date).Days
            $dayWord = if ($days -eq 0 -and $now.Hour -ge 12 -and [datetime]::ParseExact($Matches[3], 'h:mm tt', $Inv).Hour -ge 18) { 'tonight' } elseif ($days -eq 0) { 'today' } elseif ($days -eq 1) { 'tomorrow' } elseif ($days -lt 7) { 'on ' + $md.ToString('dddd', $Inv) } else { 'on ' + $md.ToString('dddd d MMMM', $Inv) }
            $matchWhen = "$dayWord at $($Matches[3])"
        } catch { }
    }
    # Weather and match are plain facts, so the script writes those sentences itself (small models
    # garbled them); the model only turns the security headline into one plain sentence.
    $parts = @()
    if ($state.cond) {
        $wx = "$($state.cond) and $($state.temp)"
        $tNow = 0; $hi = $null; $lo = $null
        [void][int]::TryParse(($state.temp -replace '[^\d-]', ''), [ref]$tNow)
        if ($state.hilo -match 'H (-?\d+)° L (-?\d+)°') { $hi = [int]$Matches[1]; $lo = [int]$Matches[2] }
        if ($null -ne $hi -and $now.Hour -ge 5 -and $now.Hour -lt 15 -and $hi -gt $tNow + 1) { $wx += ", up to $hi° later" }
        elseif ($null -ne $lo -and ($now.Hour -ge 17 -or $now.Hour -lt 5) -and $lo -lt $tNow - 1) { $wx += ", dropping to $lo° tonight" }
        $parts += "$wx."
    }
    if ($state.m_title -and $matchWhen) {
        $teams = $state.m_title -replace ' vs ', ' play '
        $parts += "$teams $matchWhen."
    }
    $news = ''
    if ($state.n1_title) {
        $system = 'Rewrite a security news headline as one short sentence in plain English for a developer: what is happening, in under 16 words. ' +
                  'Keep a product or malware name only if it helps. Use only what the headline says. Present tense, no preamble, no quotes, no markdown, no advice. ' +
                  'Terms: ClickFix = fake error or CAPTCHA pages that trick people into pasting a command; RCE = attackers can run code remotely; ' +
                  'zero-day = exploited before a fix exists; worming = spreads to other machines on its own; backdoor or RAT = gives attackers remote control; ' +
                  'infostealer = steals saved passwords and cookies; supply-chain = malicious code in a trusted package or update. ' +
                  'Example: "Chrome Zero-Day CVE-2026-1234 Actively Exploited in the Wild" -> A Chrome flaw is being exploited before most people have patched it.'
        try {
            $body = @{ model = $Model; system = $system; prompt = "Headline: $($state.n1_title)"; stream = $false; options = @{ num_predict = 60; temperature = 0.3 } }
            if ($Model -match '(?i)qwen3|deepseek-r1|gpt-oss|magistral') { $body.think = $false }   # thinking models: answer directly
            $body = $body | ConvertTo-Json -Depth 4
            $res = Invoke-RestMethod -Method Post -Uri "$OllamaUrl/api/generate" -Body ([Text.Encoding]::UTF8.GetBytes($body)) -ContentType 'application/json; charset=utf-8' -TimeoutSec 150
            $news = (Clean (([string]$res.response) -replace '(?s)<think>.*?</think>', '' -replace '\*+', '')).Trim('"', ' ')
            $news = ($news -replace '^(?i)(Sure[,!.]?|Here.*?:)\s*', '' -replace '^.*?->\s*', '').Trim()
            if ($news -and $news -notmatch '[.!?]$') { $news += '.' }
            if ($news.Length -gt 130) { $news = '' }
        } catch { $news = '' }
    }
    if ($news) { $parts += $news }
    $line = ($parts -join ' ').Trim()
    $state.morning = $line
    # Cache only when the model answered, so a cold Ollama is retried at the next refresh.
    if ($news) { Write-Utf8 $cachePath "$cacheKey$line" }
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
        $wk = @{ week = $weekKey; music = [string]$statMusic; focus = [string]$statFocus }
        Write-Utf8 $weekPath ("week=$weekKey`r`nmusic=$statMusic`r`nfocus=$statFocus`r`n")
    }
    if ($now.DayOfWeek -eq [DayOfWeek]::Sunday -and $now.Hour -ge 17) {
        $bits = @()
        if ($ghCounts -and $ghCounts.Count -gt 0) {
            $commits = 0
            foreach ($k in $ghCounts.Keys) { if ($k -ge $weekKey) { $commits += $ghCounts[$k] } }
            $bits += $(if ($commits -eq 1) { '1 commit' } else { "$commits commits" })
        }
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
        if ($games -gt 0) {
            if ($w -eq $games) { $bits += "Barça won $w of $games" }
            else {
                $res = @()
                if ($w) { $res += $(if ($w -eq 1) { '1 win' } else { "$w wins" }) }
                if ($d) { $res += $(if ($d -eq 1) { '1 draw' } else { "$d draws" }) }
                if ($l) { $res += $(if ($l -eq 1) { '1 loss' } else { "$l losses" }) }
                $bits += 'Barça ' + ($res -join ', ')
            }
        }
        $mins = [math]::Max(0, $statMusic - [int]$wk['music'])
        if ($mins -ge 60) { $bits += ('{0} h of music' -f [math]::Round($mins / 60)) } elseif ($mins -gt 0) { $bits += "$mins min of music" }
        $foc = [math]::Max(0, $statFocus - [int]$wk['focus'])
        if ($foc -gt 0) { $bits += $(if ($foc -eq 1) { '1 focus session' } else { "$foc focus sessions" }) }
        if ($bits.Count -gt 0) { $state.morning = 'Your week: ' + ($bits -join ', ') + '.' }
    }
} catch { }

# ---------------------------------------------------------------- write
$state.updated = (Get-Date).ToString('h:mm tt', $Inv)
$sb = New-Object Text.StringBuilder
foreach ($k in $state.Keys) { [void]$sb.Append($k).Append('=').Append((Clean ([string]$state[$k]))).Append("`r`n") }
Write-Utf8 $statePath $sb.ToString()
