# Gl1tchDash: find a place by name for the settings view (Open-Meteo geocoding, no key).
# Reads Q from data\geo.ini (written by the InputText plugin), writes data\geo.txt:
# ok, city, lat, lon, label - always in that order, because Dash.ini reads them with one RegExp.
# "Paris, France" or "Springfield, Illinois" narrows the match by country or region.
# -For clock: the second clock (Settings > Extras). Reads Q2 instead and writes data\clock2.txt, with
# diff = seconds that place is ahead of this PC. An empty Q2 removes the clock (ok=1 and no city).
param([string]$DataDir = (Join-Path $PSScriptRoot '..\data'), [ValidateSet('weather', 'clock')][string]$For = 'weather')

$ErrorActionPreference = 'Stop'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}
$Inv = [Globalization.CultureInfo]::InvariantCulture

function Write-Result([int]$Ok, [string]$City, [string]$Lat, [string]$Lon, [string]$Label, [int]$Diff = 0) {
    $txt = "ok=$Ok`r`ncity=$City`r`nlat=$Lat`r`nlon=$Lon`r`nlabel=$Label`r`n"
    $path = Join-Path $DataDir 'geo.txt'
    if ($For -eq 'clock') {
        $path = Join-Path $DataDir 'clock2.txt'
        $txt = "ok=$Ok`r`ncity=$City`r`nlat=$Lat`r`nlon=$Lon`r`ndiff=$Diff`r`nlabel=$Label`r`n"
    }
    [IO.File]::WriteAllText("$path.tmp", $txt, (New-Object Text.UTF8Encoding $false))
    Move-Item -Path "$path.tmp" -Destination $path -Force
}

$q = ''
$ini = Join-Path $DataDir 'geo.ini'
if (Test-Path $ini) {
    foreach ($line in [IO.File]::ReadAllLines($ini)) { if ($line -match $(if ($For -eq 'clock') { '^Q2=(.*)$' } else { '^Q=(.*)$' })) { $q = $Matches[1].Trim().Trim('"').Trim() } }
}
if (-not $q -and $For -eq 'clock') { Write-Result 1 '' '' '' 'Second clock removed'; exit }
if (-not $q) { Write-Result 0 '' '' '' 'Type a city name first'; exit }

$parts = @($q.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$name = $parts[0]
$narrow = $(if ($parts.Count -gt 1) { $parts[1] } else { '' })
try {
    $u = 'https://geocoding-api.open-meteo.com/v1/search?name=' + [uri]::EscapeDataString($name) + '&count=10&language=en&format=json'
    $res = Invoke-RestMethod -Uri $u -Headers @{ 'User-Agent' = 'Gl1tchDash/2.0' } -TimeoutSec 15
    $list = @($res.results | ForEach-Object { $_ } | Where-Object { $_ })
    if ($narrow) {
        $list = @($list | Where-Object { $_.country -like "*$narrow*" -or $_.admin1 -like "*$narrow*" -or $_.country_code -eq $narrow })
    }
    if ($list.Count -eq 0) { Write-Result 0 '' '' '' ("No place called " + [char]0x201C + ($q -replace '"','') + [char]0x201D + " found"); exit }
    $p = $list[0]
    $lat = ([math]::Round([double]$p.latitude, 4)).ToString($Inv)
    $lon = ([math]::Round([double]$p.longitude, 4)).ToString($Inv)
    $where = @($p.name); if ($p.admin1 -and $p.admin1 -ne $p.name) { $where += $p.admin1 }; if ($p.country) { $where += $p.country }
    $label = ($where -join ', ') + ' · ' + ([math]::Round([double]$p.latitude, 2)).ToString($Inv) + ', ' + ([math]::Round([double]$p.longitude, 2)).ToString($Inv)
    $diff = 0
    if ($For -eq 'clock') {
        $z = Invoke-RestMethod -Uri "https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon&current=is_day&timezone=auto" -Headers @{ 'User-Agent' = 'Gl1tchDash/2.0' } -TimeoutSec 15
        $diff = [int]$z.utc_offset_seconds - [int][TimeZoneInfo]::Local.GetUtcOffset((Get-Date)).TotalSeconds
        $label = $where -join ', '
    }
    Write-Result 1 ([string]$p.name) $lat $lon $label $diff
} catch {
    Write-Result 0 '' '' '' "Couldn't reach the place search. Try again."
}
