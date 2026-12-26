# Gl1tchDash: tells the skin when a full-screen app (a game, a full-screen video, a slideshow) is in front,
# and when another window covers the widget (the skin then pauses the pill's animations, which nobody can see).
# Started once by the skin. Full screen is checked every 3 s (two equal readings, so alt-tab doesn't flicker it).
# Covered is checked four times a second (three readings in a row, so a window dragged past doesn't count), and twice a
# second once it is covered; uncovered counts at once. It only talks to Rainmeter when an answer changes.
# While the widget is covered it shows a thin line in its place (the Marker skin), and brings the pill up while the
# mouse is on that line. Not over games or anything full screen.
# It also follows what's playing (Windows' own media session: the one behind the volume pop-up), so the skin needs no
# music plugin: it writes data\media.txt (title, artist, app, state, times, volume, picture) and carries out the
# commands the skin puts in data\media.ini ("toggle 5 40" = command, running number, volume).
# Exits on its own when Rainmeter closes; a second copy exits at once.

param([string]$Config = 'Gl1tchDash\Dash', [string]$DataDir = (Join-Path $PSScriptRoot '..\data'))

$created = $false
$mutex = New-Object Threading.Mutex($true, 'Local\Gl1tchDashGameWatch', [ref]$created)
if (-not $created) {
    # After "Restart widget" the copy from before may need a moment to notice that Rainmeter closed. Still taken: one is running.
    $mine = $false; try { $mine = $mutex.WaitOne(6000) } catch [Threading.AbandonedMutexException] { $mine = $true }
    if (-not $mine) { exit }
}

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
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr h, uint f);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint c);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out int v, int n);
    // The window seen at a point. Always-on-top overlays (recorders, screen sharing, the GPU maker's) lie over the whole
    // screen without hiding anything, so it looks past those. The skin itself counts as seen.
    static bool Overlay(IntPtr h) {
        int ex = GetWindowLong(h, -20); var c = new StringBuilder(64); GetClassName(h, c, 64);
        return (ex & 8) != 0 && (ex & (0x80000 | 0x8000000 | 0x80)) != 0 && c.ToString() != "RainmeterMeterWindow" && !c.ToString().StartsWith("Shell_");
    }
    public static IntPtr TopAt(int x, int y) {
        var p = new POINT(); p.X = x; p.Y = y;
        IntPtr h = GetAncestor(WindowFromPoint(p), 2);
        if (h == IntPtr.Zero || !Overlay(h)) return h;
        while ((h = GetWindow(h, 2)) != IntPtr.Zero) {
            RECT r; int cloak;
            if (!IsWindowVisible(h) || !GetWindowRect(h, out r) || x < r.L || x >= r.R || y < r.T || y >= r.B) continue;
            if ((GetWindowLong(h, -20) & 0x20) != 0 || Overlay(h)) continue;                       // clicks go through it
            if (DwmGetWindowAttribute(h, 14, out cloak, 4) == 0 && cloak != 0) continue;           // on another desktop, or suspended
            return h;
        }
        return IntPtr.Zero;
    }
    // Covered: none of three points across the middle of the widget shows a Rainmeter window.
    public static bool Covered(IntPtr skin, uint rmPid) {
        if (skin == IntPtr.Zero || !IsWindowVisible(skin)) return false;
        RECT r; if (!GetWindowRect(skin, out r)) return false;
        int y = r.T + Math.Min(26, (r.B - r.T) / 2);
        foreach (double f in new double[] { 0.25, 0.5, 0.75 }) {
            IntPtr w = TopAt(r.L + (int)((r.R - r.L) * f), y); if (w == IntPtr.Zero) return false;
            uint pid; GetWindowThreadProcessId(w, out pid);
            if (pid == rmPid) return false;
        }
        return true;
    }
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint a, bool i, uint pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr h, uint f, StringBuilder s, ref int n);
    // The app window in front of the middle of the widget.
    public static IntPtr Cover(IntPtr skin) {
        RECT r; if (!GetWindowRect(skin, out r)) return IntPtr.Zero;
        return TopAt((r.L + r.R) / 2, r.T + Math.Min(26, (r.B - r.T) / 2));
    }
    public static string PathOf(IntPtr h) {
        uint pid; GetWindowThreadProcessId(h, out pid);
        IntPtr o = OpenProcess(0x1000, false, pid); if (o == IntPtr.Zero) return "";
        var sb = new StringBuilder(1024); int n = 1024; bool ok = QueryFullProcessImageName(o, 0, sb, ref n); CloseHandle(o);
        return ok ? sb.ToString() : "";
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

# ---------------------------------------------------------------- the line shown while an app covers the widget
# Runs on its own thread so the pill comes up at once. It reads the mouse position only while the line shows or the
# pill is up, and moves the widget's window in front of the app and back behind it. Rainmeter's own settings
# (position, always on top) are never touched. The animations are MeasureRev's lists in Dash.ini.
Add-Type -ReferencedAssemblies System.Drawing @'
using System;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
public static class GwPeek {
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct POINT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct COPYDATA { public IntPtr dwData; public int cbData; public IntPtr lpData; }
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] static extern short GetAsyncKeyState(int k);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(POINT p);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint c);
    public static Func<int, int, IntPtr> TopAt;   // GwWin.TopAt
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int t, uint f);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string t);
    [DllImport("user32.dll")] static extern IntPtr SendMessageTimeout(IntPtr h, uint m, IntPtr w, ref COPYDATA l, uint f, uint ms, out IntPtr r);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string c, string t);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);

    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int i, int v);

    public static volatile bool Up;        // the pill is in front of the app
    public static volatile bool LineOn;    // the line shows
    static string cfg, mark, skinEnd, markEnd; static uint rm;
    const uint NOMOVE = 0x0002 | 0x0001 | 0x0010 | 0x0400;   // keep place and size, don't take the focus, don't ask the window (Rainmeter says no)

    static IntPtr Find(string end) {
        IntPtr h = IntPtr.Zero;
        while ((h = FindWindowEx(IntPtr.Zero, h, "RainmeterMeterWindow", null)) != IntPtr.Zero) {
            var sb = new StringBuilder(512); GetWindowText(h, sb, 512);
            if (sb.ToString().EndsWith(end, StringComparison.OrdinalIgnoreCase)) return h;
        }
        return IntPtr.Zero;
    }
    // Rainmeter takes bangs through WM_COPYDATA; starting Rainmeter.exe for each one would be too slow here.
    public static void Send(string bangs) {
        IntPtr w = FindWindow("DummyRainWClass", "Rainmeter control window"); if (w == IntPtr.Zero) return;
        var d = new COPYDATA(); d.dwData = (IntPtr)1; d.cbData = (bangs.Length + 1) * 2; d.lpData = Marshal.StringToHGlobalUni(bangs);
        IntPtr r; SendMessageTimeout(w, 0x004A, IntPtr.Zero, ref d, 2, 2000, out r); Marshal.FreeHGlobal(d.lpData);
    }
    static void Run(int list) { Send("[!UpdateMeasure MeasureRev \"" + cfg + "\"][!CommandMeasure MeasureRev \"Execute " + list + "\" \"" + cfg + "\"]"); }
    // Is the line's skin loaded? It isn't when the setting is off.
    public static bool Loaded() { return Find(markEnd) != IntPtr.Zero; }
    public static void Line(bool on) {
        if (on) Run(3); else if (Loaded()) Send("[!Hide \"" + mark + "\"]");
        LineOn = on;
    }
    static bool In(POINT p, RECT r, int mx, int mt, int mb) { return p.X >= r.L - mx && p.X < r.R + mx && p.Y >= r.T - mt && p.Y < r.B + mb; }

    public static void Start(string config, uint pid) {
        cfg = config; rm = pid; int cut = config.LastIndexOf('\\');
        mark = config.Substring(0, cut) + "\\Marker"; markEnd = "\\" + mark + "\\Marker.ini";
        skinEnd = "\\" + config + "\\" + config.Substring(cut + 1) + ".ini";
        Clean();
        var t = new Thread(Loop); t.IsBackground = true; t.Start();
    }
    static void Loop() {
        int over = 0; IntPtr m = IntPtr.Zero;
        while (true) {
            try {
                if (!LineOn) { over = 0; Thread.Sleep(200); continue; }
                Thread.Sleep(40);
                if (!IsWindow(m)) m = Find(markEnd);
                RECT r; POINT p;
                if (m == IntPtr.Zero || !IsWindowVisible(m) || !GetWindowRect(m, out r) || !GetCursorPos(out p)) { over = 0; continue; }
                // Let clicks through (WS_EX_TRANSPARENT). Rainmeter sets it only half a second after the mouse arrives, and removes it again.
                int ex = GetWindowLong(m, -20); if ((ex & 0x20) == 0) SetWindowLong(m, -20, ex | 0x20);
                // On the line for a moment, not just passing, and not while dragging something.
                if (In(p, r, 14, 6, 4) && GetAsyncKeyState(1) >= 0) over += 40; else over = 0;
                if (over >= 140) { over = 0; Peek(); }
            } catch { Thread.Sleep(500); }
        }
    }
    // Windows sometimes ignores the first "always on top" for a window that never had it, and says it worked.
    static void Raise(IntPtr s) {
        for (int i = 0; i < 4; i++) {
            SetWindowPos(s, (IntPtr)(-2), 0, 0, 0, 0, NOMOVE); SetWindowPos(s, (IntPtr)(-1), 0, 0, 0, 0, NOMOVE);
            if ((GetWindowLong(s, -20) & 8) != 0) return;
            Thread.Sleep(10);
        }
    }
    static bool Under(IntPtr s, IntPtr w) {
        return w != IntPtr.Zero && IsWindow(w) && (GetWindowLong(w, -20) & 8) == 0 && SetWindowPos(s, w, 0, 0, 0, 0, NOMOVE);
    }
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr c);
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr dc);
    [DllImport("gdi32.dll")] static extern int SetStretchBltMode(IntPtr dc, int m);
    [DllImport("gdi32.dll")] static extern bool StretchBlt(IntPtr d, int x, int y, int w, int h, IntPtr s, int sx, int sy, int sw, int sh, uint op);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern int GetPrivateProfileString(string sec, string key, string def, StringBuilder s, int n, string file);
    public static string Res = "";      // the skin's @Resources folder
    public static long SnapMs;          // how long the last snapshot took
    const int GW = 760, GH = 720;       // GlassW and GlassH in the skin
    static string Setting(string key) {
        var sb = new StringBuilder(64); GetPrivateProfileString("Variables", key, "", sb, 64, Res + "\\Variables.inc");
        string v = sb.ToString(); GetPrivateProfileString("Variables", key, v, sb, 64, Res + "\\Local.inc"); return sb.ToString().Trim();
    }
    static System.Drawing.Bitmap Grow(System.Drawing.Bitmap src, int w, int h) {
        var b = new System.Drawing.Bitmap(w, h, System.Drawing.Imaging.PixelFormat.Format24bppRgb);
        using (var g = System.Drawing.Graphics.FromImage(b)) using (var ia = new System.Drawing.Imaging.ImageAttributes()) {
            g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
            g.PixelOffsetMode = System.Drawing.Drawing2D.PixelOffsetMode.HighQuality;
            ia.SetWrapMode(System.Drawing.Drawing2D.WrapMode.TileFlipXY);
            g.DrawImage(src, new System.Drawing.Rectangle(0, 0, w, h), 0, 0, src.Width, src.Height, System.Drawing.GraphicsUnit.Pixel, ia);
        }
        return b;
    }
    // Average each pixel with its neighbours, across and then down; three rounds look like a proper soft blur.
    static void Soften(System.Drawing.Bitmap b, int rad, int rounds) {
        int w = b.Width, h = b.Height;
        var d = b.LockBits(new System.Drawing.Rectangle(0, 0, w, h), System.Drawing.Imaging.ImageLockMode.ReadWrite, System.Drawing.Imaging.PixelFormat.Format24bppRgb);
        var p = new byte[d.Stride * h]; var q = new byte[p.Length]; Marshal.Copy(d.Scan0, p, 0, p.Length);
        for (int i = 0; i < rounds * 2; i++) {
            bool across = i % 2 == 0;
            for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) for (int c = 0; c < 3; c++) {
                int sum = 0;
                for (int k = -rad; k <= rad; k++) {
                    int xx = across ? Math.Min(w - 1, Math.Max(0, x + k)) : x, yy = across ? y : Math.Min(h - 1, Math.Max(0, y + k));
                    sum += p[yy * d.Stride + xx * 3 + c];
                }
                q[y * d.Stride + x * 3 + c] = (byte)(sum / (2 * rad + 1));
            }
            var t = p; p = q; q = t;
        }
        Marshal.Copy(p, 0, d.Scan0, p.Length); b.UnlockBits(d);
    }
    // Glass theme: a blurred picture of the app where the widget is about to appear, so the glass shows the app and not the
    // wallpaper. Kept in the temp folder (the skin's own may sync to a cloud) and deleted once the widget is back.
    // Returns null in the other themes, or when it doesn't work: the glass then shows the wallpaper as before.
    static string Snap(IntPtr s) {
        if (Setting("ThemeCode") != "3" || Setting("GlassBlur") != "2") return null;
        var sw = System.Diagnostics.Stopwatch.StartNew(); IntPtr old = IntPtr.Zero;
        try {
            RECT v, r, l; if (!GetWindowRect(s, out v)) return null;
            old = SetThreadDpiAwarenessContext((IntPtr)(-4));       // real pixels, also on a scaled screen
            if (!GetWindowRect(s, out r)) return null;
            double k = (double)(r.R - r.L) / Math.Max(1, v.R - v.L);
            int w = (int)Math.Round(GW * k), h = (int)Math.Round(GH * k), x = (r.L + r.R) / 2 - w / 2, y = r.T, sm = GW / 12, sh = GH / 12;
            using (var small = new System.Drawing.Bitmap(sm, sh, System.Drawing.Imaging.PixelFormat.Format24bppRgb)) {
                using (var g = System.Drawing.Graphics.FromImage(small)) {
                    IntPtr scr = GetDC(IntPtr.Zero), dc = g.GetHdc();
                    SetStretchBltMode(dc, 4);                       // average the pixels while shrinking
                    StretchBlt(dc, 0, 0, sm, sh, scr, x, y, w, h, 0x00CC0020);
                    // The line itself is in the picture: cover it with what is right below it.
                    IntPtr m = Find(markEnd);
                    if (m != IntPtr.Zero && GetWindowRect(m, out l)) {
                        int a = Math.Max(0, (l.L - x) * sm / w - 1), b = Math.Min(sm, (l.R - x) * sm / w + 2), rows = Math.Max(1, (int)Math.Ceiling((double)(l.B - y) * sh / h));
                        int cell = h / sh;
                        for (int i = 0; i < rows; i++) StretchBlt(dc, a, i, b - a, 1, scr, x + a * w / sm, y + rows * cell + 1, (b - a) * w / sm, cell, 0x00CC0020);
                    }
                    g.ReleaseHdc(dc); ReleaseDC(IntPtr.Zero, scr);
                }
                Soften(small, 1, 3);
                using (var mid = Grow(small, GW / 3, GH / 3)) using (var big = Grow(mid, GW, GH)) {
                    string f = System.IO.Path.Combine(System.IO.Path.GetTempPath(), "gl1tchdash_peek_" + DateTime.Now.Ticks + ".png");
                    big.Save(f, System.Drawing.Imaging.ImageFormat.Png); return f;
                }
            }
        } catch { return null; }
        finally { if (old != IntPtr.Zero) SetThreadDpiAwarenessContext(old); SnapMs = sw.ElapsedMilliseconds; }
    }
    static void Glass(string file) {
        string c = "\" \"" + cfg + "\"]";
        Send((file == null ? "" : "[!SetVariable GlassPic1 \"" + file + c) + "[!SetVariable GlassUp \"" + (file == null ? "0" : "1") + c + "[!UpdateMeterGroup \"Glass" + c + "[!Redraw \"" + cfg + "\"]");
    }
    static void Clean() {
        foreach (string f in System.IO.Directory.GetFiles(System.IO.Path.GetTempPath(), "gl1tchdash_peek_*.png")) try { System.IO.File.Delete(f); } catch { }
    }
    static void Peek() {
        IntPtr s = Find(skinEnd); if (s == IntPtr.Zero) return;
        RECT r; POINT p; if (!GetWindowRect(s, out r)) return;
        int mx = (r.L + r.R) / 2, my = r.T + 26;
        IntPtr cover = TopAt(mx, my), above = GetWindow(s, 3);       // the app, and the window right above ours
        Up = true; string pic = null;
        try {
            pic = Snap(s); if (pic != null) Glass(pic);
            // Left open when the app came over it: comes back as it is. Closed: grows out of the line.
            bool open = r.B - r.T > 100;
            Run(open ? 5 : 1); Thread.Sleep(30);
            Raise(s);
            Line(false);
            int away = 0; IntPtr front = GetForegroundWindow();
            while (IsWindow(s)) {
                Thread.Sleep(open ? 20 : 50);
                // A click elsewhere: the button is down, was down since the last look, or another window came to the front.
                bool click = GetAsyncKeyState(1) != 0; IntPtr f = GetForegroundWindow(); if (f != front) { front = f; click = true; }
                if (!GetWindowRect(s, out r) || !GetCursorPos(out p)) continue;
                open = r.B - r.T > 100;
                bool inside = In(p, r, 8, 6, 8);
                if (!inside) { uint pid; GetWindowThreadProcessId(WindowFromPoint(p), out pid); inside = pid == rm; }   // its menu
                if (inside) { away = 0; continue; }
                if (open) { away = 0; if (click) break; continue; }   // open: until it closes, or a click elsewhere
                away += 50; if (away >= 900) break;
            }
            bool covered = cover != IntPtr.Zero && IsWindow(cover) && IsWindowVisible(cover) && !IsIconic(cover);
            if (covered && !open) { Run(2); Thread.Sleep(260); }
            // Back to the same place in the pile: right under the window that was above it, or under the app.
            if (!Under(s, above) && !Under(s, cover)) SetWindowPos(s, (IntPtr)(-2), 0, 0, 0, 0, NOMOVE);
            if (open) { Send("[!CommandMeasure MeasureTimer \"Execute 2\" \"" + cfg + "\"]"); Thread.Sleep(1300); }   // close it, so the next look shows the pill
            else if (covered) { Run(4); Thread.Sleep(120); }
            if (pic != null) Glass(null);      // the wallpaper again
            if (covered) Line(true);
        } finally { if (pic != null) Clean(); Up = false; }
    }
}
'@

# ---------------------------------------------------------------- next/previous on web players
# Browsers often don't offer Windows a next/previous (YouTube). The WebNowPlaying browser extension can press the site's
# own buttons: it connects to 127.0.0.1:8974 by itself, tells which tabs play, and takes "<tab> <n> <1 prev | 2 next> 0".
# Only browser extensions are let in (Origin), only from this PC. Without the extension nothing connects and nothing changes.
Add-Type @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
public static class WebTabs {
    class Tab { public string Id; public string[] F = new string[26]; public Stream S; }
    static readonly Dictionary<string, Tab> tabs = new Dictionary<string, Tab>();
    static int n = 0;
    public static string Status = "off";
    public static void Start(int port) {
        var l = new TcpListener(IPAddress.Loopback, port); l.Server.ExclusiveAddressUse = true;
        try { l.Start(4); } catch (Exception e) { Status = e.Message; return; }
        Status = "listening";
        var t = new Thread(() => { while (true) { try { var c = l.AcceptTcpClient(); var h = new Thread(() => Serve(c)); h.IsBackground = true; h.Start(); } catch { Thread.Sleep(1000); } } });
        t.IsBackground = true; t.Start();
    }
    static void Send(Stream s, byte op, byte[] d) {
        if (d.Length > 125) return;
        var b = new byte[d.Length + 2]; b[0] = (byte)(0x80 | op); b[1] = (byte)d.Length; d.CopyTo(b, 2);
        lock (s) { s.Write(b, 0, b.Length); s.Flush(); }
    }
    static void Fill(Stream s, byte[] b, int len) { int o = 0; while (o < len) { int k = s.Read(b, o, len - o); if (k <= 0) throw new EndOfStreamException(); o += k; } }
    static void Serve(TcpClient c) {
        Stream s = null;
        try {
            using (c) {
                c.NoDelay = true; var net = c.GetStream(); net.ReadTimeout = 5000; net.WriteTimeout = 3000; s = net;
                var head = new StringBuilder(); var one = new byte[1];
                while (!head.ToString().EndsWith("\r\n\r\n")) { if (head.Length > 8192) return; Fill(s, one, 1); head.Append((char)one[0]); }
                string key = null, origin = "";
                foreach (var line in head.ToString().Split('\n')) {
                    int i = line.IndexOf(':'); if (i < 0) continue; var k = line.Substring(0, i).Trim().ToLowerInvariant(); var v = line.Substring(i + 1).Trim();
                    if (k == "sec-websocket-key") key = v; else if (k == "origin") origin = v;
                }
                if (key == null || !(origin.StartsWith("chrome-extension://") || origin.StartsWith("moz-extension://"))) return;
                string acc; using (var sha = SHA1.Create()) acc = Convert.ToBase64String(sha.ComputeHash(Encoding.ASCII.GetBytes(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")));
                var rep = Encoding.ASCII.GetBytes("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: " + acc + "\r\n\r\n");
                s.Write(rep, 0, rep.Length); net.ReadTimeout = Timeout.Infinite;
                Send(s, 1, Encoding.ASCII.GetBytes("ADAPTER_VERSION 3.0.0;WNPLIB_REVISION 3"));
                var h = new byte[8]; var mask = new byte[4]; var junk = new byte[16384]; var text = new MemoryStream(); int kind = 0;
                while (true) {
                    Fill(s, h, 2); bool fin = (h[0] & 0x80) != 0, masked = (h[1] & 0x80) != 0; int op = h[0] & 15; long len = h[1] & 127;
                    if (len == 126) { Fill(s, h, 2); len = (h[0] << 8) | h[1]; } else if (len == 127) { Fill(s, h, 8); len = 0; for (int i = 0; i < 8; i++) len = (len << 8) | h[i]; }
                    if (len < 0 || len > 67108864) return;
                    if (masked) Fill(s, mask, 4); else Array.Clear(mask, 0, 4);
                    if (op == 8) return;
                    if (op == 1 || op == 2) { kind = op; text.SetLength(0); }
                    bool keep = (op == 9) || (op < 3 && kind == 1 && text.Length + len < 262144);   // pictures (binary) are read past, not kept
                    var ping = op == 9 ? new MemoryStream() : null; long at = 0;
                    while (at < len) { int k = (int)Math.Min(junk.Length, len - at); Fill(s, junk, k); if (keep) { for (int i = 0; i < k; i++) junk[i] ^= mask[(int)((at + i) & 3)]; (ping ?? text).Write(junk, 0, k); } at += k; }
                    if (op == 9) { Send(s, 10, ping.ToArray()); continue; }
                    if (op < 3 && fin && kind == 1) { Take(Encoding.UTF8.GetString(text.ToArray()), s); text.SetLength(0); }
                }
            }
        } catch { } finally {
            lock (tabs) { var gone = new List<string>(); foreach (var t in tabs) if (t.Value.S == s) gone.Add(t.Key); foreach (var k in gone) tabs.Remove(k); }
        }
    }
    static void Take(string m, Stream s) {
        var w = m.Split(new[] { ' ' }, 3); if (w.Length < 2) return;
        lock (tabs) {
            if (w[0] == "2") { tabs.Remove(w[1]); return; }
            if ((w[0] != "0" && w[0] != "1") || w.Length < 3) return;
            Tab t; if (!tabs.TryGetValue(w[1], out t)) { if (tabs.Count > 200) return; t = new Tab { Id = w[1] }; tabs[w[1]] = t; }
            t.S = s; int f = 0; var b = new StringBuilder(); var d = w[2];
            for (int i = 0; i < d.Length && f < 26; i++) {
                if (d[i] == '\\' && i + 1 < d.Length && d[i + 1] == '|') { b.Append('|'); i++; }
                else if (d[i] == '|') { if (b.Length > 0) t.F[f] = b.ToString() == "\u0001" ? "" : b.ToString(); f++; b.Clear(); }   // empty = unchanged
                else b.Append(d[i]);
            }
        }
    }
    static string Plain(string s) { var b = new StringBuilder(); foreach (var c in s ?? "") if (char.IsLetterOrDigit(c)) b.Append(char.ToLowerInvariant(c)); return b.ToString(); }
    // The tab showing this title (the site's title may be cleaned up by the extension, so either may contain the other).
    static Tab Find(string title) {
        var want = Plain(title); Tab best = null; double at = -1; if (want.Length == 0) return null;
        foreach (var t in tabs.Values) { var p = Plain(t.F[2]); if (p.Length == 0 || !(p.Contains(want) || want.Contains(p))) continue; double a; double.TryParse(t.F[25], out a); if (t.F[6] == "0") a += 1e15; if (a > at) { at = a; best = t; } }
        return best;
    }
    public static bool Can(string title, bool next) { lock (tabs) { var t = Find(title); return t != null && t.F[next ? 17 : 16] == "1"; } }
    public static bool Skip(string title, bool next) {
        Tab t; lock (tabs) { t = Find(title); if (t == null || t.F[next ? 17 : 16] != "1") return false; n = (n + 1) % 100; }
        try { Send(t.S, 1, Encoding.ASCII.GetBytes(t.Id + " " + n + " " + (next ? 2 : 1) + " 0")); return true; } catch { return false; }
    }
    public static int Count { get { lock (tabs) return tabs.Count; } }
}
'@

# ---------------------------------------------------------------- volume of one program (Windows' volume mixer)
Add-Type @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
public static class AppVol {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator { }
    [Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator { int EnumAudioEndpoints(int f, int s, out IntPtr d); [PreserveSig] int GetDefaultAudioEndpoint(int flow, int role, out IMMDevice dev); }
    [Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice { [PreserveSig] int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
    [Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionManager2 { int GetAudioSessionControl(IntPtr g, int f, out IntPtr c); int GetSimpleAudioVolume(IntPtr g, int f, out IntPtr v); [PreserveSig] int GetSessionEnumerator(out IAudioSessionEnumerator e); }
    [Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionEnumerator { [PreserveSig] int GetCount(out int n); [PreserveSig] int GetSession(int i, [MarshalAs(UnmanagedType.IUnknown)] out object s); }
    [Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionControl2 {
        [PreserveSig] int GetState(out int s); int GetDisplayName(out IntPtr n); int SetDisplayName(IntPtr n, IntPtr g); int GetIconPath(out IntPtr n); int SetIconPath(IntPtr n, IntPtr g);
        int GetGroupingParam(out Guid g); int SetGroupingParam(IntPtr a, IntPtr g); int RegisterAudioSessionNotification(IntPtr n); int UnregisterAudioSessionNotification(IntPtr n);
        int GetSessionIdentifier(out IntPtr s); int GetSessionInstanceIdentifier(out IntPtr s); [PreserveSig] int GetProcessId(out uint pid);
    }
    [Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ISimpleAudioVolume { [PreserveSig] int SetMasterVolume(float v, IntPtr g); [PreserveSig] int GetMasterVolume(out float v); [PreserveSig] int SetMute(bool m, IntPtr g); [PreserveSig] int GetMute(out bool m); }
    // want < 0 only reads. mute: 0/1 sets it, -1 leaves it. Returns volume 0-100 (+1000 when muted), or -1 when the program has no sound open.
    public static int Do(string name, int want, int mute) {
        object en = new MMDeviceEnumerator(); object mgr = null; IMMDevice dev = null; IAudioSessionEnumerator list = null; int found = -1;
        try {
            if (((IMMDeviceEnumerator)en).GetDefaultAudioEndpoint(0, 1, out dev) != 0) return -1;
            Guid g = typeof(IAudioSessionManager2).GUID;
            if (dev.Activate(ref g, 23, IntPtr.Zero, out mgr) != 0) return -1;
            if (((IAudioSessionManager2)mgr).GetSessionEnumerator(out list) != 0) return -1;
            int n; list.GetCount(out n);
            for (int i = 0; i < n; i++) {
                object s; if (list.GetSession(i, out s) != 0) continue;
                try {
                    uint pid; ((IAudioSessionControl2)s).GetProcessId(out pid); if (pid == 0) continue;
                    string pn; try { using (var p = Process.GetProcessById((int)pid)) pn = p.ProcessName; } catch { continue; }
                    if (!string.Equals(pn, name, StringComparison.OrdinalIgnoreCase)) continue;
                    var v = (ISimpleAudioVolume)s;
                    if (want >= 0) v.SetMasterVolume(Math.Min(100, want) / 100f, IntPtr.Zero);
                    if (mute >= 0) v.SetMute(mute == 1, IntPtr.Zero);
                    int st; ((IAudioSessionControl2)s).GetState(out st);
                    float f; bool m; v.GetMasterVolume(out f); v.GetMute(out m);
                    if (found < 0 || st == 1) found = (int)Math.Round(f * 100) + (m ? 1000 : 0);
                } finally { Marshal.ReleaseComObject(s); }
            }
        } finally { if (list != null) Marshal.ReleaseComObject(list); if (mgr != null) Marshal.ReleaseComObject(mgr); if (dev != null) Marshal.ReleaseComObject(dev); Marshal.ReleaseComObject(en); }
        return found;
    }
}
'@

$rmProc = Get-Process Rainmeter -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $rmProc) { exit }
$state = 0; $seen = 0; $count = 0; $tick = 0
$hid = 0; $hidCount = 0; $skin = [IntPtr]::Zero; $known = [IntPtr]::Zero
$suffix = '\' + $Config + '\' + ($Config -split '\\')[-1] + '.ini'

# ---------------------------------------------------------------- what's playing
$mediaTxt = Join-Path $DataDir 'media.txt'; $mediaIni = Join-Path $DataDir 'media.ini'
$Epoch = New-Object DateTime 1601, 1, 1
$media = [ordered]@{ title = ''; artist = ''; app = ''; state = 0; dur = 0; pos = 0; at = 0; vol = -1; mute = 0; next = 0; prev = 0; seek = 0; art = '' }
$winNext = 0; $winPrev = 0; $mgr = $null; $asTask = $null; $proc = ''; $propsAt = [datetime]::MinValue; $eager = [datetime]::MinValue; $track = ''; $volAt = 0; $sent = ''
try {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $asTask = @([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
    $MgrT = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
    $PropT = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties, Windows.Media.Control, ContentType = WindowsRuntime]
    # Called through reflection: PowerShell sees the stream only as a bare COM object and finds no overload.
    $asStream = [IO.WindowsRuntimeStreamExtensions].GetMethod('AsStreamForRead', [type[]]@([Windows.Storage.Streams.IInputStream, Windows.Storage.Streams, ContentType = WindowsRuntime]))
    $StreamT = [Windows.Storage.Streams.IRandomAccessStreamWithContentType, Windows.Storage.Streams, ContentType = WindowsRuntime]
} catch { }
# Waits at most a second, so a stuck player can't hold up game mode. $null when it didn't answer.
function Await($Op, $T) { $k = $asTask.MakeGenericMethod($T).Invoke($null, @($Op)); if ($k.Wait(1000)) { return $k.Result }; return $null }
function One-Line([string]$s) { return ($s -replace '\s+', ' ').Trim() }
# The name to show, and the program whose volume to change.
function Set-App([string]$id) {
    $base = ($id -split '!')[-1] -replace '(?i)\.exe$', ''
    $known = @{ chrome = 'Chrome', 'chrome'; msedge = 'Edge', 'msedge'; brave = 'Brave', 'brave'; opera = 'Opera', 'opera'; vivaldi = 'Vivaldi', 'vivaldi'; firefox = 'Firefox', 'firefox'; '308046B0AF4A39CB' = 'Firefox', 'firefox'
        spotify = 'Spotify', 'Spotify'; vlc = 'VLC', 'vlc'; 'Microsoft.ZuneMusic' = 'Media Player', 'Microsoft.Media.Player'; 'AppleInc.AppleMusicWin' = 'Apple Music', 'AppleMusic' }
    $hit = $null
    foreach ($k in $known.Keys) { if ($base -eq $k -or $base -like "$k.*" -or $id -like "*$k*") { $hit = $known[$k]; break } }
    if ($hit) { $media.app = $hit[0]; $script:proc = $hit[1] } else { $n = ($base -split '[\\/.]')[-1]; $media.app = One-Line $n; $script:proc = $n }
}
function Save-Art($Thumb) {
    # The picture goes to data\art_<fingerprint>.img; the skin shows it and cover.ps1 takes the accent colour from it.
    $ras = Await ($Thumb.OpenReadAsync()) $StreamT
    if (-not $ras) { return '' }
    $st = $asStream.Invoke($null, @($ras)); $ms = New-Object IO.MemoryStream
    try { $st.CopyTo($ms) } finally { $st.Dispose() }
    if ($ms.Length -lt 100) { return '' }
    $md = [Security.Cryptography.SHA1]::Create(); $h = -join ($md.ComputeHash($ms.ToArray())[0..7] | ForEach-Object { $_.ToString('x2') }); $md.Dispose()
    $b = $ms.GetBuffer(); $ext = $(if ($b[0] -eq 0x89) { 'png' } elseif ($b[0] -eq 0x42) { 'bmp' } elseif ($b[0] -eq 0x52) { 'webp' } else { 'jpg' })
    $file = Join-Path (Resolve-Path $DataDir).Path "art_$h.$ext"
    if (-not (Test-Path $file)) {
        [IO.File]::WriteAllBytes($file, $ms.ToArray())
        # keep the three newest (the meter may still show the previous one)
        Get-ChildItem -Path $DataDir -Filter 'art_*' | Sort-Object LastWriteTime -Descending | Select-Object -Skip 3 | Remove-Item -Force -ErrorAction SilentlyContinue
    }
    return $file
}
function Update-Media([bool]$ReadVolume) {
    if (-not $script:mgr) { if (-not $asTask) { return }; $script:mgr = Await ($MgrT::RequestAsync()) $MgrT; if (-not $script:mgr) { return } }
    $ses = $script:mgr.GetCurrentSession(); $now = Get-Date
    if (-not $ses) { foreach ($k in 'title', 'artist', 'app', 'art') { $media[$k] = '' }; foreach ($k in 'state', 'dur', 'pos', 'at', 'mute', 'next', 'prev', 'seek') { $media[$k] = 0 }; $media.vol = -1; $script:track = ''; return $null }
    $info = $ses.GetPlaybackInfo(); $tl = $ses.GetTimelineProperties()
    $state = $(if ([int]$info.PlaybackStatus -eq 4) { 1 } else { 2 })
    $media.next = [int][bool]$info.Controls.IsNextEnabled; $media.prev = [int][bool]$info.Controls.IsPreviousEnabled; $media.seek = [int][bool]$info.Controls.IsPlaybackPositionEnabled
    $script:winNext = $media.next; $script:winPrev = $media.prev
    if ($script:proc -in 'chrome', 'msedge', 'brave', 'opera', 'vivaldi', 'firefox') {
        if (-not $media.next) { $media.next = [int][WebTabs]::Can($media.title, $true) }
        if (-not $media.prev) { $media.prev = [int][WebTabs]::Can($media.title, $false) }
    }
    $dur = [int][math]::Round($tl.EndTime.TotalSeconds)
    $key = "$($ses.SourceAppUserModelId)|$dur"
    # Title and picture: on a change, then often for 12 s (browsers send the picture late), then every 3 s.
    if ($key -ne $script:track -or ($now - $script:propsAt).TotalSeconds -ge 3 -or $now -lt $script:eager) {
        $p = Await ($ses.TryGetMediaPropertiesAsync()) $PropT; $script:propsAt = $now
        if ($p) {
            $t = One-Line $p.Title; $a = (One-Line $p.Artist) -replace ' - Topic$', ''
            $isNew = ($t -ne $media.title -or $a -ne $media.artist -or $key -ne $script:track)
            if ($isNew) { Set-App $ses.SourceAppUserModelId; $script:eager = $now.AddSeconds(12); $ReadVolume = $true }
            $media.title = $t; $media.artist = $a; $script:track = $key
            if ($isNew -or $now -lt $script:eager) { try { $media.art = $(if ($p.Thumbnail) { Save-Art $p.Thumbnail } else { '' }) } catch { } }
        }
    }
    # Position: Windows gives one with the time it was true. The skin counts on from pos/at by itself, so only a jump is news.
    $pos = $tl.Position.TotalSeconds; if ($state -eq 1 -and $tl.LastUpdatedTime.Year -gt 2000) { $pos += ([DateTimeOffset]::Now - $tl.LastUpdatedTime).TotalSeconds }
    if ($dur -gt 0) { $pos = [math]::Max(0, [math]::Min($pos, $dur)) }
    $stamp = ($now - $Epoch).TotalSeconds
    $shown = $(if ($media.state -eq 1) { $media.pos + $stamp - $media.at } else { $media.pos })
    if ($state -ne $media.state -or $dur -ne $media.dur -or [math]::Abs($pos - $shown) -gt 1.6) { $media.pos = [double]$pos; $media.at = [double]$stamp }
    $media.state = $state; $media.dur = $dur
    if ($ReadVolume) { $v = [AppVol]::Do($script:proc, -1, -1); $media.mute = [int]($v -ge 1000); $media.vol = $(if ($v -ge 1000) { $v - 1000 } else { $v }) }
    return $ses
}
function Publish-Media([bool]$Always) {
    $ci = [Globalization.CultureInfo]::InvariantCulture
    $txt = -join ($media.Keys | ForEach-Object { $v = $media[$_]; "$_=" + $(if ($v -is [double]) { [math]::Round($v).ToString($ci) } else { "$v" }) + "`r`n" })
    if ($txt -eq $script:sent -and -not $Always) { return }
    try { [IO.File]::WriteAllText("$mediaTxt.tmp", $txt, (New-Object Text.UTF8Encoding $false)); Move-Item "$mediaTxt.tmp" $mediaTxt -Force; $script:sent = $txt } catch { return }
    [GwPeek]::Send("[!CommandMeasure MeasureMedia Update `"$Config`"]")
}
function Read-Command {
    for ($i = 0; $i -lt 5; $i++) { try { foreach ($l in [IO.File]::ReadAllLines($mediaIni)) { if ($l.StartsWith('Cmd=')) { return $l.Substring(4).Trim() } }; return '' } catch { Start-Sleep -Milliseconds 20 } }
    return ''
}
# For players without next/previous (YouTube in Chrome): the same buttons jump 10 seconds.
function Skip-Seconds($Ses, [int]$By) {
    if (-not $media.seek) { return }
    $stamp = ((Get-Date) - $Epoch).TotalSeconds
    $to = $media.pos + $By; if ($media.state -eq 1) { $to += $stamp - $media.at }
    $to = [math]::Max(0, $to); if ($media.dur -gt 0) { $to = [math]::Min($to, [math]::Max(0, $media.dur - 1)) }
    if (Await ($Ses.TryChangePlaybackPositionAsync([long]($to * 10000000))) ([bool])) { $media.pos = [double]$to; $media.at = [double]$stamp }
}
function Invoke-Media([string]$Cmd, [int]$Times = 1) {
    $w = $Cmd -split ' '
    try {
        $ses = $script:mgr.GetCurrentSession(); if (-not $ses) { return }
        switch -Regex ($w[0]) {
            '^toggle$' { [void](Await ($ses.TryTogglePlayPauseAsync()) ([bool])) }
            '^next$' { if ($media.next -and -not $script:winNext) { [void][WebTabs]::Skip($media.title, $true) } elseif ($media.next) { [void](Await ($ses.TrySkipNextAsync()) ([bool])) } else { Skip-Seconds $ses (10 * $Times) } }
            '^prev$' { if ($media.prev -and -not $script:winPrev) { [void][WebTabs]::Skip($media.title, $false) } elseif ($media.prev) { [void](Await ($ses.TrySkipPreviousAsync()) ([bool])) } else { Skip-Seconds $ses (-10 * $Times) } }
            '^seek:([\d.]+)$' { $pc = [double]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture); [void](Await ($ses.TryChangePlaybackPositionAsync([long]($media.dur * $pc / 100 * 10000000))) ([bool])) }
            '^vol$' { if ($w.Count -ge 3 -and [int]$w[2] -ge 0) { [void][AppVol]::Do($script:proc, [int]$w[2], 0) } }
            '^mute$' { [void][AppVol]::Do($script:proc, -1, 1 - $media.mute) }
        }
    } catch { }
}

if (-not (Test-Path $mediaIni)) { [IO.File]::WriteAllText($mediaIni, "[Media]`r`nCmd=`r`n", (New-Object Text.UnicodeEncoding $false, $true)) }
[WebTabs]::Start(8974)
[GwPeek]::TopAt = [Delegate]::CreateDelegate([Func[int, int, IntPtr]], [GwWin].GetMethod('TopAt'))
[GwPeek]::Res = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
[GwPeek]::Start($Config, [uint32]$rmProc.Id)
# A game in a window has a title bar like any app, so it's told by the folder it's installed in.
$gameDirs = '\\steamapps\\common\\|\\Epic Games\\(?!Launcher)|\\Riot Games\\(?!Riot Client)|\\XboxGames\\|\\EA Games\\|\\GOG Galaxy\\Games\\|\\Rockstar Games\\(?!Launcher)|\\Ubisoft Game Launcher\\games\\'
$fsw = New-Object IO.FileSystemWatcher (Resolve-Path $DataDir).Path, 'media.ini'
$lastCmd = Read-Command; $loop = [Diagnostics.Stopwatch]::StartNew(); $due = 0; $covDue = 0; $again = -1
$media.at = 0; $first = $true
while ($true) {
    # Wakes up at once when the skin writes a command, otherwise for the next check.
    $wait = [int][math]::Max(1, [math]::Min($due, $covDue) - $loop.ElapsedMilliseconds)
    if ($again -ge 0) { $wait = [int][math]::Max(1, [math]::Min($wait, $again - $loop.ElapsedMilliseconds)) }
    [void]$fsw.WaitForChanged([IO.WatcherChangeTypes]::All, $wait)
    $cmd = Read-Command
    if ($cmd -ne $lastCmd) {
        # Quick clicks can overwrite each other in the file; the running number says how many there were.
        $a = $lastCmd -split ' '; $b = $cmd -split ' '; $times = 1
        if ($a[0] -eq $b[0] -and $a.Count -gt 1 -and $b.Count -gt 1) { $times = [math]::Max(1, [math]::Min(12, [int]$b[1] - [int]$a[1])) }
        $lastCmd = $cmd; Invoke-Media $cmd $times; $again = $loop.ElapsedMilliseconds + 250; continue }
    if ($again -ge 0 -and $loop.ElapsedMilliseconds -ge $again) { $again = -1; try { [void](Update-Media $true) } catch { $mgr = $null }; Publish-Media $true }
    if ($loop.ElapsedMilliseconds -ge $covDue) {
        if ([GwPeek]::Up) { $hidCount = 3; $hid = 1 }   # the pill is up over the app: the line's thread is in charge, still covered
        else {
            $cov = $false
            try {
                if ($skin -eq [IntPtr]::Zero) {
                    $skin = [GwWin]::FindSkin($suffix)
                    # A new window = the skin was loaded again and forgot what it was told: say it again
                    if ($skin -ne [IntPtr]::Zero -and $skin -ne $known) { if ($known -ne [IntPtr]::Zero) { $hid = 0; $state = 0; $sent = '' }; $known = $skin }
                }
                $cov = [GwWin]::Covered($skin, [uint32]$rmProc.Id)
            } catch { }
            if ($cov) { $hidCount++ } else { $hidCount = 0 }
            $want = $(if ($hidCount -ge 3) { 1 } else { 0 })
            # The line first, it's quick: only while covered, and not by a game or anything full screen.
            try {
                $line = $false
                if ($want -eq 1 -and [GwPeek]::Loaded() -and -not [GwWin]::FullScreen()) { $line = [GwWin]::PathOf([GwWin]::Cover($skin)) -notmatch $gameDirs }
                if ($line -ne [GwPeek]::LineOn -and -not [GwPeek]::Up) { [GwPeek]::Line($line) }
            } catch { }
            if ($want -ne $hid) {
                $hid = $want
                [GwPeek]::Send("[!SetVariable Hid $hid `"$Config`"][!UpdateMeasureGroup PillQ `"$Config`"]")
            }
        }
        $covDue = $loop.ElapsedMilliseconds + $(if ($hid -eq 1) { 500 } else { 250 })
    }
    if ($loop.ElapsedMilliseconds -lt $due) { continue }
    $due = $loop.ElapsedMilliseconds + 1000
    try { $volAt = ($volAt + 1) % 3; [void](Update-Media ($volAt -eq 0)); Publish-Media $first; $first = $false } catch { $mgr = $null }
    if ($rmProc.HasExited) { break }
    $tick++
    if ($tick % 3 -eq 0) {
        $fs = 0
        try { if ([GwWin]::FullScreen() -and [GwWin]::Pid -ne $rmProc.Id) { $fs = 1 } } catch { }
        if ($fs -eq $seen) { $count++ } else { $seen = $fs; $count = 1 }
        if ($count -ge 2 -and $seen -ne $state) {
            $state = $seen
            [GwPeek]::Send("[!SetVariable GameMode $state `"$Config`"][!UpdateMeasure MeasureGameApply `"$Config`"]")
        }
    }
    if ($tick % 30 -eq 0) { $skin = [IntPtr]::Zero }   # look the window up again: it changes after a refresh
}
$mutex.ReleaseMutex()
