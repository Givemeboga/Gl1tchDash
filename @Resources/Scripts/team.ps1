# Gl1tchDash: find a football club by name for the settings view (ESPN, no key).
# Reads Q from data\team.ini (written by the InputText plugin), writes data\team.txt:
# ok, id, name, abbr, league, r1, g1, b1, r2, g2, b2, label - always in that order (one RegExp in Dash.ini).
param([string]$DataDir = (Join-Path $PSScriptRoot '..\data'))

$ErrorActionPreference = 'Stop'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}
$UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Gl1tchDash/2.0'

function Write-Result([int]$Ok, $T, [string]$Label) {
    if (-not $T) { $T = @{ id = ''; name = ''; abbr = ''; league = ''; c1 = @(0, 0, 0); c2 = @(0, 0, 0) } }
    $txt = "ok=$Ok`r`nid=$($T.id)`r`nname=$($T.name)`r`nabbr=$($T.abbr)`r`nleague=$($T.league)`r`n" +
           "r1=$($T.c1[0])`r`ng1=$($T.c1[1])`r`nb1=$($T.c1[2])`r`nr2=$($T.c2[0])`r`ng2=$($T.c2[1])`r`nb2=$($T.c2[2])`r`nlabel=$Label`r`n"
    $path = Join-Path $DataDir 'team.txt'
    [IO.File]::WriteAllText("$path.tmp", $txt, (New-Object Text.UTF8Encoding $false))
    Move-Item -Path "$path.tmp" -Destination $path -Force
}
function Get-Rgb([string]$Hex, $Fallback) {
    if ($Hex -match '^[0-9a-fA-F]{6}$') { return @([Convert]::ToInt32($Hex.Substring(0, 2), 16), [Convert]::ToInt32($Hex.Substring(2, 2), 16), [Convert]::ToInt32($Hex.Substring(4, 2), 16)) }
    return $Fallback
}
# Compare names without accents or case: "Atletico" finds "Atlético Madrid".
function Plain([string]$s) {
    $n = $s.Normalize([Text.NormalizationForm]::FormD)
    return (-join ($n.ToCharArray() | Where-Object { [Globalization.CharUnicodeInfo]::GetUnicodeCategory($_) -ne 'NonSpacingMark' })).ToLowerInvariant().Trim()
}

$q = ''
$ini = Join-Path $DataDir 'team.ini'
if (Test-Path $ini) {
    foreach ($line in [IO.File]::ReadAllLines($ini)) { if ($line -match '^Q=(.*)$') { $q = $Matches[1].Trim().Trim('"').Trim() } }
}
if (-not $q) { Write-Result 0 $null 'Type a club name first'; exit }
$pq = Plain $q

# Top leagues ESPN covers. The league is where the club's table position and fixtures come from.
$leagues = [ordered]@{
    'esp.1' = 'La Liga'; 'eng.1' = 'Premier League'; 'ita.1' = 'Serie A'; 'ger.1' = 'Bundesliga'; 'fra.1' = 'Ligue 1'
    'por.1' = 'Primeira Liga'; 'ned.1' = 'Eredivisie'; 'bel.1' = 'Belgian Pro League'; 'tur.1' = 'Süper Lig'; 'sco.1' = 'Scottish Premiership'
    'usa.1' = 'MLS'; 'mex.1' = 'Liga MX'; 'bra.1' = 'Brasileirão'; 'arg.1' = 'Liga Profesional'; 'ksa.1' = 'Saudi Pro League'
    'eng.2' = 'Championship'; 'esp.2' = 'La Liga 2'; 'ita.2' = 'Serie B'; 'ger.2' = '2. Bundesliga'; 'fra.2' = 'Ligue 2'
}
$best = $null; $bestScore = 0
try {
    # Five leagues are asked for at a time: a club from a smaller league took ten seconds one by one.
    Add-Type -AssemblyName System.Net.Http
    [Net.ServicePointManager]::DefaultConnectionLimit = 5
    $http = New-Object Net.Http.HttpClient; $http.Timeout = [TimeSpan]::FromSeconds(12); [void]$http.DefaultRequestHeaders.TryAddWithoutValidation('User-Agent', $UA)
    $keys = @($leagues.Keys); $get = @{}; $answered = $false
    for ($li = 0; $li -lt $keys.Count; $li++) {
        $lg = $keys[$li]
        if ($li % 5 -eq 0) { foreach ($x in $keys[$li..([math]::Min($li + 4, $keys.Count - 1))]) { $get[$x] = $http.GetByteArrayAsync("https://site.api.espn.com/apis/site/v2/sports/soccer/$x/teams") } }
        try { $res = [Text.Encoding]::UTF8.GetString($get[$lg].Result) | ConvertFrom-Json; $answered = $true } catch { if ($li -ge 4 -and -not $answered) { break }; continue }
        foreach ($t in @($res.sports[0].leagues[0].teams | ForEach-Object { $_.team })) {
            if (-not $t) { continue }
            $names = @($t.displayName, $t.shortDisplayName, $t.name, $t.location, $t.abbreviation) | Where-Object { $_ } | ForEach-Object { Plain ([string]$_) }
            $score = 0
            foreach ($n in $names) {
                if ($n -eq $pq) { $score = [math]::Max($score, 3) }
                elseif ($n.StartsWith($pq)) { $score = [math]::Max($score, 2) }
                elseif ($n.Contains($pq)) { $score = [math]::Max($score, 1) }
            }
            if ($pq -eq 'barca' -and [string]$t.id -eq '83') { $score = 3 }
            if ($score -gt $bestScore) { $bestScore = $score; $best = @{ t = $t; lg = $lg } }
        }
        if ($bestScore -eq 3) { break }
    }
} catch { $answered = $false }
if (-not $best -and -not $answered) { Write-Result 0 $null "Couldn't reach ESPN. Try again."; exit }
if (-not $best) { Write-Result 0 $null ("No club called " + [char]0x201C + ($q -replace '"', '') + [char]0x201D + " found"); exit }

$t = $best.t
$c1 = Get-Rgb ([string]$t.color) @(60, 60, 70)
$c2 = Get-Rgb ([string]$t.alternateColor) @(235, 235, 235)
$name = [string]$t.shortDisplayName; if (-not $name) { $name = [string]$t.displayName }
$abbr = [string]$t.abbreviation
# ESPN lists Barcelona in red and gold; the widget has always used blaugrana and "Barça".
if ([string]$t.id -eq '83') { $name = 'Barça'; $abbr = 'FCB'; $c1 = @(0, 77, 152); $c2 = @(165, 0, 68) }
$out = @{ id = [string]$t.id; name = ($name -replace '"', ''); abbr = $abbr; league = $best.lg; c1 = $c1; c2 = $c2 }
Write-Result 1 $out ("{0} · {1}" -f ([string]$t.displayName -replace '"', ''), $leagues[$best.lg])
