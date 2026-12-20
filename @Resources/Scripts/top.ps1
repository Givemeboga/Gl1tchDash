# Gl1tchDash: the 3 programs using the most CPU and memory right now -> data\top.txt
# Run when you hover CPU or Memory (and when the panel opens), so it costs nothing the rest of the time.
# CPU is measured over one second and shown as a share of the whole processor, like Task Manager.

param([string]$DataDir = (Join-Path $PSScriptRoot '..\data'))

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
