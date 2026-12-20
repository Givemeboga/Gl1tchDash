# Gl1tchDash: tells the skin when a full-screen app (a game, a full-screen video, a slideshow) is in front,
# and when another window covers the widget (the skin then pauses the pill's animations, which nobody can see).
# Started once by the skin. Checks every second (full screen every 3 s, two equal readings so alt-tab doesn't
# flicker it; covered after 3 readings, uncovered at once) and only talks to Rainmeter when an answer changes.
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
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(POINT p);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string t);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string c, string t);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    public static uint Pid;
    // The skin's window: Rainmeter titles it with the skin's file path.
    public static IntPtr FindSkin(string suffix) {
        IntPtr h = IntPtr.Zero;
        while ((h = FindWindowEx(IntPtr.Zero, h, "RainmeterMeterWindow", null)) != IntPtr.Zero) {
            var sb = new StringBuilder(512); GetWindowText(h, sb, 512);
            if (sb.ToString().EndsWith(suffix, StringComparison.OrdinalIgnoreCase)) return h;
        }
        return IntPtr.Zero;
    }
    // Covered: none of three points across the middle of the widget shows a Rainmeter window.
    public static bool Covered(IntPtr skin, uint rmPid) {
        if (skin == IntPtr.Zero || !IsWindowVisible(skin)) return false;
        RECT r; if (!GetWindowRect(skin, out r)) return false;
        int y = r.T + Math.Min(26, (r.B - r.T) / 2);
        foreach (double f in new double[] { 0.25, 0.5, 0.75 }) {
            var p = new POINT(); p.X = r.L + (int)((r.R - r.L) * f); p.Y = y;
            IntPtr w = WindowFromPoint(p); if (w == IntPtr.Zero) return false;
            uint pid; GetWindowThreadProcessId(w, out pid);
            if (pid == rmPid) return false;
        }
        return true;
    }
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
$state = 0; $seen = 0; $count = 0; $tick = 0
$hid = 0; $hidCount = 0; $skin = [IntPtr]::Zero
$suffix = '\' + $Config + '\' + ($Config -split '\\')[-1] + '.ini'
while ($true) {
    Start-Sleep -Seconds 1
    if ($rmProc.HasExited) { break }
    $tick++
    if ($tick % 3 -eq 0) {
        $fs = 0
        try { if ([GwWin]::FullScreen() -and [GwWin]::Pid -ne $rmProc.Id) { $fs = 1 } } catch { }
        if ($fs -eq $seen) { $count++ } else { $seen = $fs; $count = 1 }
        if ($count -ge 2 -and $seen -ne $state) {
            $state = $seen
            & $rm '!SetVariable' 'GameMode' "$state" $Config
            & $rm '!UpdateMeasure' 'MeasureGameApply' $Config
        }
    }
    $cov = $false
    try {
        if ($skin -eq [IntPtr]::Zero -or $tick % 30 -eq 0) { $skin = [GwWin]::FindSkin($suffix) }   # the window changes after a refresh
        $cov = [GwWin]::Covered($skin, [uint32]$rmProc.Id)
    } catch { }
    if ($cov) { $hidCount++ } else { $hidCount = 0 }
    $want = $(if ($hidCount -ge 3) { 1 } else { 0 })
    if ($want -ne $hid) {
        $hid = $want
        & $rm '!SetVariable' 'Hid' "$hid" $Config
        & $rm '!UpdateMeasure' 'MeasurePillState' $Config
    }
}
$mutex.ReleaseMutex()
