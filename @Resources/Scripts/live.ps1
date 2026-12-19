# Gl1tchDash: live score and match events for the next match.
# agent.ps1 writes data\match.txt (id, league, kick). The skin runs this script every minute
# from 10 minutes before kick-off until 5 hours after, and reads data\live.txt (fixed order):
#   state = pre | in | half | post | none
#   label = text for the card label ("Live", "Half time", "Full time")
#   title = "Barça ▮ 2 – 0 Real Sociedad" (our side is shown as -TeamName, ▮ = a red card)
#   when  = clock + latest big moment ("45'+2' · Red card 38' Gerard Martín · VAR")
#   pill  = short chip for the closed pill ("BAR 1–0 RSO · 34'")
#   bar   = our team's goals (the skin pops the pill when it goes up)
#   s1    = our possession ("64% ball"), s2 = shots home–away ("Shots 14–5")
#   tip   = every event and the stats, lines separated by ¦ (the skin turns them into new lines)
#   tl    = timeline picture in data\ (tl_<time>.png), blank when there's nothing to draw
#   aid / ak / at = newest alert: id, kind (1 red card or their goal, 2 VAR or penalty), chip text

param(
    [string]$DataDir = (Join-Path $PSScriptRoot '..\data'),
    [int]$TeamId = 83,
    [string]$TeamName = 'Barça',
    [string]$Ink = '255,255,255',
    [string]$EventId = '',
    [string]$League = ''
)

$ErrorActionPreference = 'Stop'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}
$UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Gl1tchDash/2.0'
$Inv = [Globalization.CultureInfo]::InvariantCulture

function Write-Utf8([string]$Path, [string]$Text) {
    $tmp = "$Path.tmp"
    [IO.File]::WriteAllText($tmp, $Text, (New-Object Text.UTF8Encoding $false))
    Move-Item -Path $tmp -Destination $Path -Force
}
function Clean([string]$s) { if ($null -eq $s) { return '' }; return (($s -replace '[\r\n\t]+', ' ') -replace '\s{2,}', ' ').Trim() }

$out = Join-Path $DataDir 'live.txt'
function Write-Live($state, $label, $title, $when, $pill, $bar = '', $s1 = '', $s2 = '', $tip = '', $tl = '', $aid = '', $ak = '0', $at = '') {
    Write-Utf8 $out ("state=$state`r`nlabel=$label`r`ntitle=$title`r`nwhen=$when`r`npill=$pill`r`nbar=$bar`r`ns1=$s1`r`ns2=$s2`r`ntip=$tip`r`ntl=$tl`r`naid=$aid`r`nak=$ak`r`nat=$at`r`n")
}

# "45'+2'" -> 45 + a little for added time, so stoppage marks sit just past the half line
function Get-Minute([string]$d) {
    if ($d -match "^(\d+)'?(?:\+(\d+))?") {
        $m = [double]$Matches[1]
        if ($Matches[2]) { $m += [Math]::Min([double]$Matches[2], 5) * 0.4 }
        return $m
    }
    return 0
}

# Which match: from the arguments (for testing) or from data\match.txt
if (-not $EventId) {
    $mf = Join-Path $DataDir 'match.txt'
    if (-not (Test-Path $mf)) { Write-Live 'none' '' '' '' ''; exit }
    foreach ($line in [IO.File]::ReadAllLines($mf)) {
        if ($line.StartsWith('id=')) { $EventId = $line.Substring(3) }
        if ($line.StartsWith('league=')) { $League = $line.Substring(7) }
    }
}
if (-not $EventId -or -not $League) { Write-Live 'none' '' '' '' ''; exit }

try {
    # Read as UTF-8: Windows PowerShell 5.1 would decode accents as Latin-1.
    $r = Invoke-WebRequest -Uri "https://site.api.espn.com/apis/site/v2/sports/soccer/$League/summary?event=$EventId" -Headers @{ 'User-Agent' = $UA } -UseBasicParsing -TimeoutSec 15
    $s = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) | ConvertFrom-Json
    $c = @($s.header.competitions)[0]
    $st = $c.status.type
    $homeT = $c.competitors | Where-Object { $_.homeAway -eq 'home' } | Select-Object -First 1
    $awayT = $c.competitors | Where-Object { $_.homeAway -eq 'away' } | Select-Object -First 1
    $hid = [string]$homeT.team.id; $aid0 = [string]$awayT.team.id
    $hs = [string]$homeT.score; if (-not $hs) { $hs = '0' }
    $as = [string]$awayT.score; if (-not $as) { $as = '0' }
    $hn = $(if ($hid -eq [string]$TeamId) { $TeamName } else { Clean ([string]$homeT.team.displayName) })
    $an = $(if ($aid0 -eq [string]$TeamId) { $TeamName } else { Clean ([string]$awayT.team.displayName) })
    $ha = Clean ([string]$homeT.team.abbreviation)
    $aa = Clean ([string]$awayT.team.abbreviation)
    $bar = $(if ($hid -eq [string]$TeamId) { $hs } elseif ($aid0 -eq [string]$TeamId) { $as } else { '' })
    # "Our" side for the timeline (above the line): our team, or home when neither is ours
    $ourId = $(if ($aid0 -eq [string]$TeamId) { $aid0 } else { $hid })
    $theirId = $(if ($ourId -eq $hid) { $aid0 } else { $hid })
    $short = @{}; $short[$hid] = $hn; $short[$aid0] = $an
    $abbr = @{}; $abbr[$hid] = $ha; $abbr[$aid0] = $aa
    # Names commentary may use for each team ("Penalty Barcelona.", "(Racing de Santander)")
    $names = @{}
    foreach ($t in @($homeT, $awayT)) {
        foreach ($n in @($t.team.displayName, $t.team.shortDisplayName, $t.team.name, $t.team.location)) {
            $n = Clean ([string]$n); if ($n) { $names[$n] = [string]$t.team.id }
        }
    }
    function Team-Of([string]$n) {
        $n = Clean $n
        if ($names.ContainsKey($n)) { return $names[$n] }
        foreach ($k in $names.Keys) { if ($n.StartsWith($k) -or $k.StartsWith($n)) { return $names[$k] } }
        return ''
    }

    # ---------------------------------------------------------------- events
    # Each: t (seconds, for order), min (position), disp ("38'"), kind, team, who, extra, id
    $ev = New-Object System.Collections.ArrayList
    $n = 0
    foreach ($k in @($s.keyEvents)) {
        if (-not $k) { continue }
        $ty = [string]$k.type.type
        $kind = switch -Regex ($ty) {
            '^own-goal$' { 'goal'; break }
            '^penalty---scored$' { 'goal'; break }
            '^goal' { 'goal'; break }
            'red' { 'red'; break }
            '^yellow-card$' { 'yellow'; break }
            '^penalty---(saved|missed)$' { 'penmiss'; break }
            '^substitution$' { 'sub'; break }
            default { '' }
        }
        if (-not $kind) { continue }
        $who = ''
        $ps = @($k.participants)
        if ($ps.Count -gt 0 -and $ps[0]) { $who = Clean ([string]$ps[0].athlete.displayName) }
        $extra = switch -Regex ($ty) { 'own-goal' { 'own goal' } 'penalty---scored' { 'penalty' } 'free-kick' { 'free kick' } 'header' { 'header' } 'saved' { 'saved' } 'missed' { 'missed' } default { '' } }
        $txt = Clean ([string]$k.text)
        if ($kind -eq 'sub') {
            # "Substitution, Barcelona. Karim Adeyemi replaces Lamine Yamal because of an injury."
            if ($txt -match '\. (.+?) replaces (.+?)(?: because of an injury)?\.?$') { $who = "$($Matches[1]) on for $($Matches[2])" }
            if ($txt -match 'injury') { $extra = 'injury' }
        }
        $d = Clean ([string]$k.clock.displayValue)
        $null = $ev.Add([pscustomobject]@{ t = [double]$k.clock.value; o = $n++; min = (Get-Minute $d); disp = $d; kind = $kind; team = [string]$k.team.id; who = $who; extra = $extra; id = "k$($k.id)" })
    }
    foreach ($cm in @($s.commentary)) {
        if (-not $cm) { continue }
        $txt = Clean ([string]$cm.text)
        $d = Clean ([string]$cm.time.displayValue)
        if (-not $d) { continue }
        $kind = ''; $team = ''; $extra = ''
        if ($txt -match 'VAR checking') {
            $kind = 'varcheck'
            if ($txt -match '\((.+?)\)') { $team = Team-Of $Matches[1] }
        } elseif ($txt -match '^VAR Decision:\s*(.+?)\.?$') {
            $kind = 'var'; $dec = $Matches[1]
            if ($dec -match '\(([^)]+)\)$') { $team = Team-Of $Matches[1]; $dec = ($dec -replace '\s*\([^)]+\)$', '') }
            if ($dec -match '^(No Penalty|Penalty|No Goal|Goal)\s+(.+)$') {
                $tm = Team-Of $Matches[2]
                if ($tm) {
                    $team = $tm
                    $dec = switch ($Matches[1]) { 'No Penalty' { "No penalty for $($short[$tm])" } 'Penalty' { "Penalty for $($short[$tm])" } 'No Goal' { "No goal for $($short[$tm])" } 'Goal' { "Goal stands for $($short[$tm])" } }
                }
            }
            $extra = $dec
        } elseif ($txt -match '^Penalty ([^.]+)\. ') {
            $kind = 'pen'; $team = Team-Of $Matches[1]
            if (-not $team) { continue }
        } else { continue }
        $null = $ev.Add([pscustomobject]@{ t = [double]$cm.time.value; o = $n++; min = (Get-Minute $d); disp = $d; kind = $kind; team = $team; who = ''; extra = $extra; id = "c$($cm.sequence)" })
    }
    $ev = @($ev | Sort-Object t, o)

    function Ev-Line($e) {
        $tn = $(if ($e.team -and $short.ContainsKey($e.team)) { $short[$e.team] } else { '' })
        switch ($e.kind) {
            'goal' { $x = "Goal $($e.disp) $($e.who)"; if ($e.extra) { $x += " · $($e.extra)" }; if ($e.team -ne $ourId -and $abbr.ContainsKey($e.team)) { $x += " ($($abbr[$e.team]))" }; return $x }
            'red' { return "Red card $($e.disp) $($e.who)" }
            'yellow' { return "Yellow card $($e.disp) $($e.who)" }
            'varcheck' { return "VAR $($e.disp) · checking…" }
            'var' { return "VAR $($e.disp) · $($e.extra)" }
            'pen' { return "Penalty $($e.disp) to $tn" }
            'penmiss' { return "Penalty $($e.disp) $($e.extra) · $($e.who)" }
            'sub' { $x = "Sub $($e.disp) $($e.who)"; if ($e.extra) { $x += " ($($e.extra))" }; return $x }
        }
        return ''
    }

    # Latest big moment for the line under the score. Yellows only when nothing bigger
    # happened in the 5 minutes before; subs never.
    $major = 'goal', 'red', 'varcheck', 'var', 'pen', 'penmiss'
    $line = ''
    $lastMajor = $null
    foreach ($e in $ev) { if ($major -contains $e.kind) { $lastMajor = $e } }
    $lastYellow = $null
    foreach ($e in $ev) { if ($e.kind -eq 'yellow') { $lastYellow = $e } }
    $pick = $lastMajor
    if ($lastYellow -and (-not $lastMajor -or ($lastYellow.t -gt $lastMajor.t -and ($lastYellow.min - $lastMajor.min) -ge 5))) { $pick = $lastYellow }
    if ($pick) {
        # A VAR check that already has its decision: show the decision (or what came of it)
        $line = Ev-Line $pick
        if ($pick.kind -eq 'red') {
            foreach ($e in $ev) { if ($e.kind -eq 'var' -and $e.extra -match 'upgrad|red' -and [Math]::Abs($pick.min - $e.min) -le 3) { $line += ' · VAR' } }
        }
    }

    # Red cards per team, shown as ▮ after the team name in the title
    $rc = @{}; $rc[$hid] = 0; $rc[$aid0] = 0
    foreach ($e in $ev) { if ($e.kind -eq 'red' -and $rc.ContainsKey($e.team)) { $rc[$e.team]++ } }
    $hm = $(if ($rc[$hid] -gt 0) { '▮' * $rc[$hid] } else { '' })
    $am = $(if ($rc[$aid0] -gt 0) { '▮' * $rc[$aid0] } else { '' })
    $title = "$hn$hm $hs – $as $an$am"

    # ---------------------------------------------------------------- stats
    $stat = @{}
    foreach ($bt in @($s.boxscore.teams)) {
        if (-not $bt) { continue }
        $h = @{}
        foreach ($x in @($bt.statistics)) { if ($x) { $h[[string]$x.name] = [string]$x.displayValue } }
        $stat[[string]$bt.team.id] = $h
    }
    function Stat($id, $name) { if ($stat.ContainsKey($id) -and $stat[$id].ContainsKey($name)) { return $stat[$id][$name] }; return '' }
    $s1 = ''; $s2 = ''
    $pos = Stat $ourId 'possessionPct'
    if ($pos) { $s1 = ('{0:0}% ball' -f [double]::Parse($pos, $Inv)) }
    $hsh = Stat $hid 'totalShots'; $ash = Stat $aid0 'totalShots'
    if ($hsh -and $ash) { $s2 = "Shots $hsh–$ash" }

    # ---------------------------------------------------------------- tooltip
    $tipLines = New-Object System.Collections.ArrayList
    foreach ($e in $ev) {
        if ($e.kind -eq 'sub' -and $e.team -ne $ourId) { continue }
        $x = Ev-Line $e
        if ($e.kind -in 'red', 'yellow', 'sub' -and $e.team -and $e.team -ne $ourId -and $abbr.ContainsKey($e.team)) { $x += " ($($abbr[$e.team]))" }
        if ($x) { $null = $tipLines.Add($x) }
    }
    $bits = @()
    $hp = Stat $hid 'possessionPct'; $ap = Stat $aid0 'possessionPct'
    if ($hp -and $ap) { $hpr = [Math]::Round([double]::Parse($hp, $Inv)); $bits += ('Ball {0}–{1}%' -f $hpr, (100 - $hpr)) }
    if ($hsh -and $ash) { $bits += "Shots $hsh–$ash" }
    $hot = Stat $hid 'shotsOnTarget'; $aot = Stat $aid0 'shotsOnTarget'
    if ($hot -and $aot) { $bits += "On target $hot–$aot" }
    $hco = Stat $hid 'wonCorners'; $aco = Stat $aid0 'wonCorners'
    if ($hco -and $aco) { $bits += "Corners $hco–$aco" }
    if ($bits.Count) { $null = $tipLines.Add($bits -join ' · ') }
    $tip = ((@("$ha $hs–$as $aa") + @($tipLines)) -join '¦') -replace '"', '”'

    # ---------------------------------------------------------------- alert for the pill
    # Red cards, VAR checks, penalties given, and goals by the other side (ours have their own pop)
    $aidv = ''; $ak = '0'; $at = ''
    foreach ($e in $ev) {
        $k = 0; $x = ''
        $sc = "$hs–$as"
        switch ($e.kind) {
            'red' { $k = 1; $nm = (($e.who -split ' ') | Select-Object -Last 1); $x = "▮ Red · $nm $($e.disp)" }
            'varcheck' { $k = 2; $x = "VAR check · $sc" }
            'pen' { $k = 2; $x = "Penalty to $($short[$e.team])" }
            'goal' { if ($e.team -and $e.team -ne $ourId -and $bar -ne '') { $k = 1; $x = "Goal $($abbr[$e.team]) · $sc $($e.disp)" } }
        }
        if ($k -gt 0) { $aidv = $e.id; $ak = [string]$k; $at = $x }
    }

    # ---------------------------------------------------------------- timeline picture
    $tl = ''
    $playing = ($st.state -eq 'in' -or $st.name -eq 'STATUS_HALFTIME' -or ($st.state -eq 'post' -and $st.completed))
    if ($playing) {
        Add-Type -AssemblyName System.Drawing
        $S = 3                                  # drawn at 3x, shown at 200x26
        $W = 200; $H = 26
        $nowMin = $(if ($st.state -eq 'post') { 90 } elseif ($st.name -eq 'STATUS_HALFTIME') { 45 } else { Get-Minute (Clean ([string]$c.status.displayClock)) })
        $span = [Math]::Max(90, [Math]::Ceiling($nowMin))
        $maxEv = 0; foreach ($e in $ev) { if ($e.min -gt $maxEv) { $maxEv = $e.min } }
        $span = [Math]::Max($span, [Math]::Ceiling($maxEv))
        $pad = 5
        function X-Of($m) { return $pad + ([Math]::Min($m, $span) / $span) * ($W - 2 * $pad) }
        $ic = $Ink.Split(',') | ForEach-Object { [int]$_ }
        function Col($a, $r, $g, $b) { return [System.Drawing.Color]::FromArgb($a, $r, $g, $b) }
        $bmp = New-Object System.Drawing.Bitmap ($W * $S), ($H * $S)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
        $g.Clear([System.Drawing.Color]::Transparent)
        $g.ScaleTransform($S, $S)
        $mid = 13
        $g.FillRectangle((New-Object System.Drawing.SolidBrush (Col 50 $ic[0] $ic[1] $ic[2])), $pad, ($mid - 1), ($W - 2 * $pad), 2)
        $g.FillRectangle((New-Object System.Drawing.SolidBrush (Col 150 $ic[0] $ic[1] $ic[2])), $pad, ($mid - 1), ((X-Of $nowMin) - $pad), 2)
        $hx = X-Of 45
        $g.FillRectangle((New-Object System.Drawing.SolidBrush (Col 70 $ic[0] $ic[1] $ic[2])), ($hx - 0.5), ($mid - 5), 1, 10)
        if ($span -gt 90) { $ex = X-Of 90; $g.FillRectangle((New-Object System.Drawing.SolidBrush (Col 70 $ic[0] $ic[1] $ic[2])), ($ex - 0.5), ($mid - 5), 1, 10) }
        $inkB = New-Object System.Drawing.SolidBrush (Col 255 $ic[0] $ic[1] $ic[2])
        $redB = New-Object System.Drawing.SolidBrush (Col 255 229 72 77)
        $yelB = New-Object System.Drawing.SolidBrush (Col 255 239 193 42)
        $ambB = New-Object System.Drawing.SolidBrush (Col 255 239 159 39)
        $dimB = New-Object System.Drawing.SolidBrush (Col 120 $ic[0] $ic[1] $ic[2])
        $tagF = New-Object System.Drawing.Font('Segoe UI', 5.2, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $tagInk = New-Object System.Drawing.SolidBrush (Col 255 30 30 34)
        # Draw small marks first so goals and cards sit on top; nudge overlaps sideways
        $used = @{ up = @(); dn = @() }
        $order = @{ sub = 0; var = 1; varcheck = 1; pen = 1; penmiss = 1; yellow = 2; red = 3; goal = 4 }
        foreach ($e in ($ev | Sort-Object { $order[$_.kind] }, t)) {
            if ($e.kind -eq 'sub' -and $e.team -ne $ourId) { continue }
            if ($e.kind -in 'pen', 'var') { continue }   # the goal / VAR check mark tells it already
            $side = $(if ($e.team -eq $theirId) { 'dn' } else { 'up' })
            $x = X-Of $e.min
            $wid = $(if ($e.kind -eq 'varcheck') { 13 } else { 7 })
            foreach ($u in $used[$side]) { if ([Math]::Abs($u - $x) -lt $wid) { $x = $u + $wid } }
            $used[$side] += $x
            $y = $(if ($side -eq 'up') { 1 } else { $mid + 3 })
            switch ($e.kind) {
                'goal' { $g.FillEllipse($inkB, ($x - 4), ($y + 0.5), 8, 8) }
                'red' { $g.FillRectangle($redB, ($x - 3), $y, 6, 9) }
                'yellow' { $g.FillRectangle($yelB, ($x - 3), $y, 6, 9) }
                'penmiss' { $g.DrawEllipse((New-Object System.Drawing.Pen ($inkB, 1.2)), ($x - 3.5), ($y + 1), 7, 7) }
                'sub' { $g.FillRectangle($dimB, ($x - 0.75), ($y + 2), 1.5, 6) }
                'varcheck' {
                    $g.FillRectangle($ambB, ($x - 7), ($y + 0.5), 14, 8)
                    $g.DrawString('VAR', $tagF, $tagInk, ($x - 6.6), ($y + 0.6))
                }
            }
        }
        if ($st.state -eq 'in' -and $st.name -ne 'STATUS_HALFTIME') {
            $nx = X-Of $nowMin
            $g.FillEllipse($redB, ($nx - 3.5), ($mid - 3.5), 7, 7)
        }
        $g.Dispose()
        $tl = 'tl_{0}.png' -f (Get-Date).ToString('yyyyMMddHHmmss', $Inv)
        $bmp.Save((Join-Path $DataDir $tl), [System.Drawing.Imaging.ImageFormat]::Png)
        $bmp.Dispose()
        # Keep the new picture and the one the skin may still show
        $prev = ''
        if (Test-Path $out) { foreach ($l in [IO.File]::ReadAllLines($out)) { if ($l.StartsWith('tl=')) { $prev = $l.Substring(3) } } }
        Get-ChildItem -Path $DataDir -Filter 'tl_*.png' | Where-Object { $_.Name -ne $tl -and $_.Name -ne $prev } | Remove-Item -Force -ErrorAction SilentlyContinue
    }

    $clock = Clean ([string]$c.status.displayClock)
    if (-not $clock) { $clock = Clean ([string]$st.shortDetail) }

    if ($st.name -eq 'STATUS_HALFTIME') {
        $when = $(if ($line) { "HT · $line" } else { 'Second half starts soon' })
        Write-Live 'half' 'Half time' $title $when "$ha $hs–$as $aa · HT" $bar $s1 $s2 $tip $tl $aidv $ak $at
    } elseif ($st.state -eq 'in') {
        $when = $(if ($line) { "$clock · $line" } else { $clock })
        Write-Live 'in' 'Live' $title $when "$ha $hs–$as $aa · $clock" $bar $s1 $s2 $tip $tl $aidv $ak $at
    } elseif ($st.state -eq 'post' -and $st.completed) {
        $d = Clean ([string]$st.shortDetail)
        $when = switch -Regex ($d) { '^FT$' { 'Final score' } 'AET' { 'After extra time' } 'Pen' { 'Decided on penalties' } default { $d } }
        Write-Live 'post' 'Full time' $title $when "$ha $hs–$as $aa · FT" $bar $s1 $s2 $tip $tl $aidv $ak $at
    } elseif ($st.state -eq 'pre') {
        Write-Live 'pre' '' '' '' ''
    } else {
        # Postponed, cancelled, delayed: let the normal card show
        Write-Live 'none' '' '' '' ''
    }
} catch {
    # Network or API error: keep the last good file so the score doesn't flicker away
    if (-not (Test-Path $out)) { Write-Live 'none' '' '' '' '' }
}
