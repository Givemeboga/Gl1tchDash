# Gl1tchDash: tells the skin when a full-screen app (a game, a full-screen video, a slideshow) is in front.
# Started once by the skin. Sleeps 3 s between checks, makes one Windows call per check, and only talks
# to Rainmeter when the answer changes (two checks in a row, so alt-tab doesn't flicker it).
# Exits on its own when Rainmeter closes; a second copy exits at once.

param([string]$Config = 'Gl1tchDash\Dash')

$created = $false
$mutex = New-Object Threading.Mutex($true, 'Local\Gl1tchDashGameWatch', [ref]$created)
if (-not $created) { exit }

Add-Type @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class GwWin {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] public struct MONITORINFO { public int cbSize; public RECT rcMonitor; public RECT rcWork; public uint dwFlags; }
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint f);
    [DllImport("user32.dll")] static extern bool GetMonitorInfo(IntPtr m, ref MONITORINFO i);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
    public static uint Pid;
    public static bool FullScreen() {
        IntPtr h = GetForegroundWindow();
        if (h == IntPtr.Zero) return false;
        var sb = new StringBuilder(64); GetClassName(h, sb, 64);
        string c = sb.ToString();
        if (c == "Progman" || c == "WorkerW" || c == "Shell_TrayWnd" || c == "Shell_SecondaryTrayWnd") return false;
        uint p; GetWindowThreadProcessId(h, out p); Pid = p;
        const int WS_CAPTION = 0x00C00000;
        if ((GetWindowLong(h, -16) & WS_CAPTION) == WS_CAPTION) return false;   // normal (maximised) windows keep a title bar
        RECT r; if (!GetWindowRect(h, out r)) return false;
        var mi = new MONITORINFO(); mi.cbSize = Marshal.SizeOf(typeof(MONITORINFO));
        if (!GetMonitorInfo(MonitorFromWindow(h, 2), ref mi)) return false;
        return r.L <= mi.rcMonitor.L && r.T <= mi.rcMonitor.T && r.R >= mi.rcMonitor.R && r.B >= mi.rcMonitor.B;
    }
}
'@

$rmProc = Get-Process Rainmeter -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $rmProc) { exit }
$rm = $rmProc.Path
$state = 0; $seen = 0; $count = 0
while ($true) {
    Start-Sleep -Seconds 3
    if ($rmProc.HasExited) { break }
    $fs = 0
    try { if ([GwWin]::FullScreen() -and [GwWin]::Pid -ne $rmProc.Id) { $fs = 1 } } catch { }
    if ($fs -eq $seen) { $count++ } else { $seen = $fs; $count = 1 }
    if ($count -ge 2 -and $seen -ne $state) {
        $state = $seen
        & $rm '!SetVariable' 'GameMode' "$state" $Config
        & $rm '!UpdateMeasure' 'MeasureGameApply' $Config
    }
}
$mutex.ReleaseMutex()
