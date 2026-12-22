# Gl1tchDash: the 3 programs using the most CPU and memory right now -> data\top.txt
# Run when you hover CPU or Memory (and when the panel opens), so it costs nothing the rest of the time.
# CPU is measured over one second and shown as a share of the whole processor, like Task Manager.

param([string]$DataDir = (Join-Path $PSScriptRoot '..\data'))

# Network details for the Network row's tooltip -> data\net.txt (name = Wi-Fi name and signal, or "Ethernet"; vpn).
try {
    $name = ''; $vpn = ''
    foreach ($n in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($n.OperationalStatus -ne 'Up') { continue }
        $all = "$($n.Description) $($n.Name)"
        if (-not $vpn -and $all -match '(?i)tailscale|wireguard|openvpn|nordlynx|nordvpn|proton|mullvad|zerotier|surfshark|expressvpn|windscribe|anyconnect|fortinet|globalprotect|pangp|cloudflare') {
            $vpn = (Get-Culture).TextInfo.ToTitleCase($Matches[0].ToLower())
            $vpn = $(switch ($vpn) { 'Wireguard' { 'WireGuard' } 'Openvpn' { 'OpenVPN' } 'Nordlynx' { 'NordVPN' } 'Nordvpn' { 'NordVPN' } 'Proton' { 'Proton VPN' } 'Zerotier' { 'ZeroTier' } 'Expressvpn' { 'ExpressVPN' } 'Anyconnect' { 'AnyConnect' } 'Globalprotect' { 'GlobalProtect' } 'Pangp' { 'GlobalProtect' } 'Cloudflare' { 'Cloudflare WARP' } default { $vpn } })
            continue
        }
        if (-not $vpn -and $n.NetworkInterfaceType -eq 'Ppp') { $vpn = $n.Name; continue }
        $gw = @($n.GetIPProperties().GatewayAddresses | Where-Object { [string]$_.Address -notin '0.0.0.0', '::' })
        if ($name -or $gw.Count -eq 0) { continue }
        if ([string]$n.NetworkInterfaceType -eq 'Wireless80211') {
            $name = 'Wi-Fi'
            [Console]::OutputEncoding = [Text.Encoding]::UTF8
            $w = @(& netsh.exe wlan show interfaces 2>$null)   # labels are translated, "SSID" and the % aren't
            foreach ($l in $w) { if ($l -match '^\s*SSID\s*:\s*(.+?)\s*$') { $name = $Matches[1] } }
            foreach ($l in $w) { if ($l -match ':\s*(\d+)\s*%') { $name += " · $($Matches[1])%"; break } }
        } elseif ($n.NetworkInterfaceType -ne 'Loopback') { $name = 'Ethernet' }
    }
    $nt = "name=$(($name -replace '[\r\n"]', ''))`r`nvpn=$(($vpn -replace '[\r\n"]', ''))`r`n"
    $nf = Join-Path $DataDir 'net.txt'
    [IO.File]::WriteAllText("$nf.tmp", $nt, (New-Object Text.UTF8Encoding $false))
    Move-Item "$nf.tmp" $nf -Force
} catch { }

$cores = [Environment]::ProcessorCount
$a = @{}
foreach ($p in Get-Process) { try { $a[$p.Id] = $p.TotalProcessorTime.TotalSeconds } catch { } }
$t0 = Get-Date
Start-Sleep -Milliseconds 1000
$secs = ((Get-Date) - $t0).TotalSeconds
$cpu = @{}; $mem = @{}
foreach ($p in Get-Process) {
    if ($p.Id -eq 0 -or $p.Id -eq $PID) { continue }
    $n = $p.ProcessName
    try { if ($a.ContainsKey($p.Id)) { $cpu[$n] = [double]$cpu[$n] + ($p.TotalProcessorTime.TotalSeconds - $a[$p.Id]) } } catch { }
    $mem[$n] = [double]$mem[$n] + $p.WorkingSet64
}
$c = $cpu.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 3 | ForEach-Object { '{0} {1:0.0}%' -f $_.Key, ($_.Value / $secs / $cores * 100) }
$m = $mem.GetEnumerator() | Where-Object { $_.Key -ne 'Memory Compression' } | Sort-Object Value -Descending | Select-Object -First 3 | ForEach-Object { '{0} {1:0.0} GB' -f $_.Key, ($_.Value / 1GB) }
$txt = 'cpu=' + (@($c) -join ' · ') + "`r`nmem=" + (@($m) -join ' · ') + "`r`n"
$out = Join-Path $DataDir 'top.txt'
[IO.File]::WriteAllText("$out.tmp", $txt, (New-Object Text.UTF8Encoding $false))
Move-Item "$out.tmp" $out -Force
