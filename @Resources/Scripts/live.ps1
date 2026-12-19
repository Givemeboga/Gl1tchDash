# Gl1tchDash: live score for the next match.
# agent.ps1 writes data\match.txt (id, league, kick). The skin runs this script every minute
# from 10 minutes before kick-off until 5 hours after, and reads data\live.txt:
#   state = pre | in | half | post | none
#   label = text for the card label ("Live", "Half time", "Full time")
#   title = "Barça 1 – 0 Real Sociedad" (our side is shown as -TeamName)
#   when  = clock line under the title ("34'", "Second half starts soon", "Final score")
#   pill  = short chip for the closed pill ("BAR 1–0 RSO · 34'")
#   bar   = our team's goals (the skin pops the pill when it goes up)

param(
    [string]$DataDir = (Join-Path $PSScriptRoot '..\data'),
    [int]$TeamId = 83,
    [string]$TeamName = 'Barça',
    [string]$EventId = '',
    [string]$League = ''
)

$ErrorActionPreference = 'Stop'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}
$UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Gl1tchDash/2.0'

function Write-Utf8([string]$Path, [string]$Text) {
    $tmp = "$Path.tmp"
    [IO.File]::WriteAllText($tmp, $Text, (New-Object Text.UTF8Encoding $false))
    Move-Item -Path $tmp -Destination $Path -Force
}
function Clean([string]$s) { if ($null -eq $s) { return '' }; return (($s -replace '[\r\n\t]+', ' ') -replace '\s{2,}', ' ').Trim() }

$out = Join-Path $DataDir 'live.txt'
function Write-Live($state, $label, $title, $when, $pill, $bar = '') {
    Write-Utf8 $out ("state=$state`r`nlabel=$label`r`ntitle=$title`r`nwhen=$when`r`npill=$pill`r`nbar=$bar`r`n")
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
    $hs = [string]$homeT.score; if (-not $hs) { $hs = '0' }
    $as = [string]$awayT.score; if (-not $as) { $as = '0' }
    $hn = $(if ([string]$homeT.team.id -eq [string]$TeamId) { $TeamName } else { Clean ([string]$homeT.team.displayName) })
    $an = $(if ([string]$awayT.team.id -eq [string]$TeamId) { $TeamName } else { Clean ([string]$awayT.team.displayName) })
    $ha = Clean ([string]$homeT.team.abbreviation)
    $aa = Clean ([string]$awayT.team.abbreviation)
    $title = "$hn $hs – $as $an"
    $bar = $(if ([string]$homeT.team.id -eq [string]$TeamId) { $hs } elseif ([string]$awayT.team.id -eq [string]$TeamId) { $as } else { '' })
    $clock = Clean ([string]$c.status.displayClock)
    if (-not $clock) { $clock = Clean ([string]$st.shortDetail) }

    if ($st.name -eq 'STATUS_HALFTIME') {
        Write-Live 'half' 'Half time' $title 'Second half starts soon' "$ha $hs–$as $aa · HT" $bar
    } elseif ($st.state -eq 'in') {
        Write-Live 'in' 'Live' $title $clock "$ha $hs–$as $aa · $clock" $bar
    } elseif ($st.state -eq 'post' -and $st.completed) {
        $d = Clean ([string]$st.shortDetail)
        $when = switch -Regex ($d) { '^FT$' { 'Final score' } 'AET' { 'After extra time' } 'Pen' { 'Decided on penalties' } default { $d } }
        Write-Live 'post' 'Full time' $title $when "$ha $hs–$as $aa · FT" $bar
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
