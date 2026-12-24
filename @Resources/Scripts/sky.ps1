# Gl1tchDash: tonight's sky, worked out on this PC (no web service).
# Writes data\sky.txt (moon, planets, next events, the pill message) and draws the sky behind the clock: colours from the
# sun's real height, the moon in its real phase, the planets where they are now (one picture for dark themes, one for light).
# Formulas: Paul Schlyter's low-precision planet and moon positions, good to a few hundredths of a degree here.
# The pictures go to the temp folder, because the skin's own folder may sync to a cloud and they change every 10 minutes.
#   -At "2027-08-02 10:00" : pretend it's that (local) time, for testing

param(
    [string]$DataDir = (Join-Path $PSScriptRoot '..\data'),
    [double]$Lat = 41.3874,
    [double]$Lon = 2.1686,
    [int]$Clock24 = 0,
    [string]$At = '',
    [string]$PicDir = (Join-Path ([IO.Path]::GetTempPath()) 'Gl1tchDash')
)
$ErrorActionPreference = 'Stop'
$Inv = [Globalization.CultureInfo]::InvariantCulture

Add-Type -ReferencedAssemblies System.Drawing @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
public static class Sky {
    const double D2R = Math.PI / 180;
    public static double Lat, Lon;
    static double S(double d) { return Math.Sin(d * D2R); }
    static double C(double d) { return Math.Cos(d * D2R); }
    static double Mod(double a) { a %= 360; return a < 0 ? a + 360 : a; }
    public static string[] Names = { "Sun", "Moon", "Mercury", "Venus", "Mars", "Jupiter", "Saturn" };
    static double Day(DateTime u) { return (u - new DateTime(1999, 12, 31, 0, 0, 0, DateTimeKind.Utc)).TotalDays; }
    // Place on the orbit, in coordinates along the ecliptic
    static double[] Orbit(double N, double i, double w, double a, double e, double M) {
        M = Mod(M) * D2R; double E = M;
        for (int k = 0; k < 10; k++) E -= (E - e * Math.Sin(E) - M) / (1 - e * Math.Cos(E));
        double x = a * (Math.Cos(E) - e), y = a * Math.Sqrt(1 - e * e) * Math.Sin(E), r = Math.Sqrt(x * x + y * y), l = Math.Atan2(y, x) / D2R + w;
        return new[] { r * (C(N) * C(l) - S(N) * S(l) * C(i)), r * (S(N) * C(l) + C(N) * S(l) * C(i)), r * S(l) * S(i) };
    }
    static double[] Turn(double[] p, double dLon, double dLat) {
        double r = Math.Sqrt(p[0] * p[0] + p[1] * p[1] + p[2] * p[2]), lo = Math.Atan2(p[1], p[0]) / D2R + dLon, la = Math.Asin(p[2] / r) / D2R + dLat;
        return new[] { r * C(lo) * C(la), r * S(lo) * C(la), r * S(la) };
    }
    // Seen from the centre of the Earth, along the ecliptic. The moon in Earth radii, the rest in Sun distances.
    static double[] Pos(int b, double d) {
        double Ms = 356.0470 + 0.9856002585 * d, ws = 282.9404 + 4.70935e-5 * d;
        double[] sun = Orbit(0, 0, ws, 1, 0.016709 - 1.151e-9 * d, Ms);
        if (b == 0) return sun;
        if (b == 1) {
            double N = 125.1228 - 0.0529538083 * d, w = 318.0634 + 0.1643573223 * d, M = 115.3654 + 13.0649929509 * d;
            double[] p = Orbit(N, 5.1454, w, 60.2666, 0.054900, M);
            double D = N + w + M - Ms - ws, F = w + M, r = Math.Sqrt(p[0] * p[0] + p[1] * p[1] + p[2] * p[2]);
            double dl = -1.274 * S(M - 2 * D) + 0.658 * S(2 * D) - 0.186 * S(Ms) - 0.059 * S(2 * M - 2 * D) - 0.057 * S(M - 2 * D + Ms) + 0.053 * S(M + 2 * D) + 0.046 * S(2 * D - Ms) + 0.041 * S(M - Ms) - 0.035 * S(D) - 0.031 * S(M + Ms) - 0.015 * S(2 * F - 2 * D) + 0.011 * S(M - 4 * D);
            double db = -0.173 * S(F - 2 * D) - 0.055 * S(M - F - 2 * D) - 0.046 * S(M + F - 2 * D) + 0.033 * S(F + 2 * D) + 0.017 * S(2 * M + F);
            double dr = -0.58 * C(M - 2 * D) - 0.46 * C(2 * D);
            p = Turn(p, dl, db); double k = (r + dr) / r; return new[] { p[0] * k, p[1] * k, p[2] * k };
        }
        double Mj = 19.8950 + 0.0830853001 * d, Mt = 316.9670 + 0.0334442282 * d; double[] q;
        if (b == 2) q = Orbit(48.3313 + 3.24587e-5 * d, 7.0047 + 5e-8 * d, 29.1241 + 1.01444e-5 * d, 0.387098, 0.205635 + 5.59e-10 * d, 168.6562 + 4.0923344368 * d);
        else if (b == 3) q = Orbit(76.6799 + 2.46590e-5 * d, 3.3946 + 2.75e-8 * d, 54.8910 + 1.38374e-5 * d, 0.723330, 0.006773 - 1.302e-9 * d, 48.0052 + 1.6021302244 * d);
        else if (b == 4) q = Orbit(49.5574 + 2.11081e-5 * d, 1.8497 - 1.78e-8 * d, 286.5016 + 2.92961e-5 * d, 1.523688, 0.093405 + 2.516e-9 * d, 18.6021 + 0.5240207766 * d);
        else if (b == 5) q = Turn(Orbit(100.4542 + 2.76854e-5 * d, 1.3030 - 1.557e-7 * d, 273.8777 + 1.64505e-5 * d, 5.20256, 0.048498 + 4.469e-9 * d, Mj),
            -0.332 * S(2 * Mj - 5 * Mt - 67.6) - 0.056 * S(2 * Mj - 2 * Mt + 21) + 0.042 * S(3 * Mj - 5 * Mt + 21) - 0.036 * S(Mj - 2 * Mt) + 0.022 * C(Mj - Mt) + 0.023 * S(2 * Mj - 3 * Mt + 52) - 0.016 * S(Mj - 5 * Mt - 69), 0);
        else q = Turn(Orbit(113.6634 + 2.38980e-5 * d, 2.4886 - 1.081e-7 * d, 339.3939 + 2.97661e-5 * d, 9.55475, 0.055546 - 9.499e-9 * d, Mt),
            0.812 * S(2 * Mj - 5 * Mt - 67.6) - 0.229 * C(2 * Mj - 4 * Mt - 2) + 0.119 * S(Mj - 2 * Mt - 3) + 0.046 * S(2 * Mj - 6 * Mt - 69) + 0.014 * S(Mj - 3 * Mt + 32), -0.020 * C(2 * Mj - 4 * Mt - 2) + 0.018 * S(2 * Mj - 6 * Mt - 49));
        return new[] { q[0] + sun[0], q[1] + sun[1], q[2] };
    }
    // Height above the horizon and compass direction, in degrees, as seen from Lat/Lon (no air refraction)
    public static double[] AltAz(int b, DateTime u) {
        double d = Day(u); double[] p = Pos(b, d); double e = 23.4393 - 3.563e-7 * d;
        double x = p[0], y = p[1] * C(e) - p[2] * S(e), z = p[1] * S(e) + p[2] * C(e), ra = Math.Atan2(y, x), de = Math.Atan2(z, Math.Sqrt(x * x + y * y));
        double H = (280.46061837 + 360.98564736629 * (u - new DateTime(2000, 1, 1, 12, 0, 0, DateTimeKind.Utc)).TotalDays + Lon) * D2R - ra, f = Lat * D2R;
        double a = Math.Asin(Math.Sin(f) * Math.Sin(de) + Math.Cos(f) * Math.Cos(de) * Math.Cos(H));
        double az = Math.Atan2(-Math.Cos(de) * Math.Sin(H), Math.Sin(de) * Math.Cos(f) - Math.Cos(de) * Math.Cos(H) * Math.Sin(f));
        if (b == 1) { double r = Math.Sqrt(p[0] * p[0] + p[1] * p[1] + p[2] * p[2]); a -= Math.Asin(Math.Cos(a) / r); }   // the moon is close: we stand on the surface
        return new[] { a / D2R, Mod(az / D2R) };
    }
    public static double Alt(int b, DateTime u) { return AltAz(b, u)[0]; }
    // Moon ahead of the sun, 0 new, 90 first quarter, 180 full
    public static double Elong(DateTime u) { double d = Day(u); double[] m = Pos(1, d), s = Pos(0, d); return Mod((Math.Atan2(m[1], m[0]) - Math.Atan2(s[1], s[0])) / D2R); }
    public static double Lit(DateTime u) { return (1 - Angle(Pos(1, Day(u)), Pos(0, Day(u)), true)) / 2; }
    public static double MoonKm(DateTime u) { double[] p = Pos(1, Day(u)); return Math.Sqrt(p[0] * p[0] + p[1] * p[1] + p[2] * p[2]) * 6378.14; }
    public static double MoonLat(DateTime u) { double[] p = Pos(1, Day(u)); return Math.Atan2(p[2], Math.Sqrt(p[0] * p[0] + p[1] * p[1])) / D2R; }
    static double Angle(double[] a, double[] b, bool cos) {
        double c = (a[0] * b[0] + a[1] * b[1] + a[2] * b[2]) / Math.Sqrt((a[0] * a[0] + a[1] * a[1] + a[2] * a[2]) * (b[0] * b[0] + b[1] * b[1] + b[2] * b[2]));
        c = Math.Max(-1, Math.Min(1, c)); return cos ? c : Math.Acos(c) / D2R;
    }
    // Distance between two of them in the sky, from where we stand
    public static double Sep(int a, int b, DateTime u) {
        double[] p = AltAz(a, u), q = AltAz(b, u);
        return Angle(new[] { C(p[0]) * C(p[1]), C(p[0]) * S(p[1]), S(p[0]) }, new[] { C(q[0]) * C(q[1]), C(q[0]) * S(q[1]), S(q[0]) }, false);
    }
    // Next time body b goes above (up) or below its horizon; null when it doesn't within the hours given
    public static DateTime? Cross(int b, bool up, DateTime from, double hours, double h) {
        double p = Alt(b, from) - h; DateTime t = from, end = from.AddHours(hours);
        while (t < end) {
            DateTime n = t.AddMinutes(5); double c = Alt(b, n) - h;
            if (up ? (p < 0 && c >= 0) : (p >= 0 && c < 0)) return t.AddMinutes(5 * p / (p - c));
            p = c; t = n;
        }
        return null;
    }
    // Next time the moon is that far ahead of the sun
    public static DateTime NextPhase(double deg, DateTime from) {
        double p = Mod(Elong(from) - deg); DateTime t = from;
        for (int i = 0; i < 24 * 31; i++) {
            DateTime n = t.AddHours(1); double c = Mod(Elong(n) - deg);
            if (p > 300 && c < 60) return t.AddHours((360 - p) / (360 - p + c));
            p = c; t = n;
        }
        return from.AddDays(29.5);
    }

    // Two of them on each of the next nights: { night, distance, first time both are up in the dark } while closer than max
    public static List<double[]> Close(int a, int b, double max, DateTime noon, int nights) {
        var o = new List<double[]>();
        for (int n = 0; n < nights; n++) {
            if (Sep(a, b, noon.AddDays(n + .5)) > 25) continue;
            double best = 99, first = -1;
            for (int q = 0; q < 96; q++) {
                double h = q / 4.0; DateTime u = noon.AddDays(n).AddHours(h);
                if (Alt(0, u) > -6 || Alt(a, u) < 6 || Alt(b, u) < 6) continue;
                if (first < 0) first = h; best = Math.Min(best, Sep(a, b, u));
            }
            if (first >= 0 && best < max) o.Add(new[] { n, best, first });
        }
        return o;
    }
    // Eclipse of the sun near a new moon, from here: { hours from then, distance between the centres }
    public static double[] SunMoon(DateTime n) {
        double best = 9, at = 0;
        for (int q = -240; q <= 240; q++) { DateTime u = n.AddMinutes(q); if (Alt(0, u) < 0) continue; double s = Sep(0, 1, u); if (s < best) { best = s; at = q / 60.0; } }
        return new[] { at, best };
    }

    // ------------------------------------------------------------ the pictures
    static readonly double[] Hs = { -18, -12, -6, 0, 7, 16 };
    static readonly int[] Top = { 0x070b1c, 0x0b1130, 0x141b3e, 0x273360, 0x1f4678, 0x174473 }, Mid = { 0x0b1024, 0x171d42, 0x43366a, 0x7a5272, 0x456a94, 0x1f5384 }, Low = { 0x111831, 0x292e56, 0x9a5558, 0xc27c56, 0x9c8878, 0x2a608f };
    static Color Mix(Color a, Color b, double t) { return Color.FromArgb((int)(a.R + (b.R - a.R) * t), (int)(a.G + (b.G - a.G) * t), (int)(a.B + (b.B - a.B) * t)); }
    static Color At(int[] set, double alt) {
        int i = 0; while (i < Hs.Length - 2 && alt > Hs[i + 1]) i++;
        double t = Math.Max(0, Math.Min(1, (alt - Hs[i]) / (Hs[i + 1] - Hs[i])));
        return Mix(Color.FromArgb(set[i] | unchecked((int)0xff000000)), Color.FromArgb(set[i + 1] | unchecked((int)0xff000000)), t);
    }
    static double Ramp(double v, double a, double b) { return Math.Max(0, Math.Min(1, (v - a) / (b - a))); }
    static int A(double f) { return (int)Math.Round(255 * Math.Max(0, Math.Min(1, f))); }
    static void Dot(Graphics g, Color c, double x, double y, double r) { using (var b = new SolidBrush(c)) g.FillEllipse(b, (float)(x - r), (float)(y - r), (float)(2 * r), (float)(2 * r)); }
    // The moon: lit = share of the disc in sunlight, tilt = direction of the sun on screen (0 right, 90 up)
    static void Moon(Graphics g, double x, double y, double r, double lit, double tilt, double a, bool light) {
        GraphicsState st = g.Save(); g.TranslateTransform((float)x, (float)y); g.RotateTransform((float)-tilt);
        float R = (float)r;
        using (var b = new SolidBrush(light ? Color.FromArgb(A(a * .35), 110, 118, 140) : Color.FromArgb(A(a * .5), 58, 64, 84))) g.FillEllipse(b, -R, -R, 2 * R, 2 * R);   // the night side
        var pts = new List<PointF>();
        for (int t = -90; t <= 90; t += 5) pts.Add(new PointF((float)(r * C(t)), (float)(r * S(t))));
        for (int t = 90; t >= -90; t -= 5) pts.Add(new PointF((float)((1 - 2 * lit) * r * C(t)), (float)(r * S(t))));
        using (var path = new GraphicsPath()) {
            path.AddPolygon(pts.ToArray());
            using (var b = new SolidBrush(light ? Color.FromArgb(A(a), 252, 250, 243) : Color.FromArgb(A(a), 238, 236, 226))) g.FillPath(b, path);
            g.SetClip(path, CombineMode.Intersect); g.RotateTransform((float)tilt);                    // the seas always sit the same way up
            double[,] sea = { { -.35, -.35, .30 }, { .18, -.42, .20 }, { .42, -.08, .22 }, { -.48, .12, .24 }, { -.12, .48, .17 }, { .30, .42, .12 } };
            for (int i = 0; i < 6; i++) Dot(g, Color.FromArgb(A(a * .42), 172, 170, 164), sea[i, 0] * r, sea[i, 1] * r, sea[i, 2] * r);
        }
        g.Restore(st);
        if (light) using (var p = new Pen(Color.FromArgb(A(a * .55), 120, 126, 146), 1f)) g.DrawEllipse(p, (float)(x - r), (float)(y - r), 2 * R, 2 * R);
    }
    static double Tilt(DateTime u) {
        double[] m = AltAz(1, u), s = AltAz(0, u); double d = s[1] - m[1];
        return Math.Atan2(C(m[0]) * S(s[0]) - S(m[0]) * C(s[0]) * C(d), C(s[0]) * S(d)) / D2R;
    }
    public static void MoonIcon(string file, DateTime u, int px, bool light) {
        using (var b = new Bitmap(px, px)) { using (var g = Graphics.FromImage(b)) { g.SmoothingMode = SmoothingMode.AntiAlias; Moon(g, px / 2.0, px / 2.0, px / 2.0 - 1.5, Lit(u), Tilt(u), 1, light); } b.Save(file, System.Drawing.Imaging.ImageFormat.Png); }
    }
    static PointF Place(double[] p, double left, double right) {
        double rel = Mod(p[1] - (Lat >= 0 ? 180 : 0) + 180) - 180; rel = Math.Max(-120, Math.Min(120, rel));
        return new PointF((float)(left + (right - left) * (rel + 120) / 240), (float)(68 - 50 * Math.Max(0, p[0]) / 90));
    }
    // What a click opens the card on: the moon, else the sun, else a planet, else the middle of the sky
    public static PointF Spot(DateTime u, double left, double right) {
        double sun = Alt(0, u);
        if (Alt(1, u) > 0 && Lit(u) > .015) return Place(AltAz(1, u), left, right);
        if (sun > -1) return Place(AltAz(0, u), left, right);
        foreach (int b in new[] { 3, 5, 6, 4 }) if (Alt(b, u) > 3) return Place(AltAz(b, u), left, right);
        return new PointF((float)((left + right) / 2), 44);
    }
    static readonly Color[] Tint = { Color.White, Color.White, Color.FromArgb(214, 203, 190), Color.FromArgb(255, 250, 236), Color.FromArgb(242, 140, 100), Color.FromArgb(248, 226, 184), Color.FromArgb(236, 217, 164) };
    static readonly double[] Size = { 0, 0, 1.4, 2.7, 1.9, 2.5, 2.0 };
    // W x H: the top of the panel. Left, right: the free space between the clock and the weather, where the sky objects go.
    public static void Draw(string file, DateTime u, int W, int H, double left, double right, double cloud, bool light, string font) {
        double sun = Alt(0, u);
        using (var bmp = new Bitmap(W, H, System.Drawing.Imaging.PixelFormat.Format32bppArgb)) {
            using (var g = Graphics.FromImage(bmp)) {
                g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAlias;
                Color grey = Mix(Color.FromArgb(24, 27, 38), Color.FromArgb(74, 84, 98), Ramp(sun, -10, 8));
                Color[] c = { At(Top, sun), At(Mid, sun), At(Low, sun) };
                for (int i = 0; i < 3; i++) { c[i] = Mix(c[i], grey, cloud * .6); if (light) c[i] = Mix(c[i], Mix(Color.FromArgb(208, 218, 248), Color.White, Ramp(sun, -12, 0)), .78 - .12 * Ramp(sun, -6, 8)); }
                double hz = H * .66;                                   // the horizon, a little below where the sky starts to fade
                for (int y = 0; y < H; y++) {
                    double t = Math.Min(1, y / hz), f = 1 - Ramp(y, H * .42, H * .97); f = f * f * (3 - 2 * f);
                    Color k = t < .55 ? Mix(c[0], c[1], t / .55) : Mix(c[1], c[2], (t - .55) / .45);
                    using (var p = new SolidBrush(Color.FromArgb(A(f * .97), k))) { g.SmoothingMode = SmoothingMode.None; g.FillRectangle(p, 0, y, W, 1); }
                }
                g.SmoothingMode = SmoothingMode.AntiAlias;
                double clear = 1 - .75 * cloud, dark = Ramp(-sun, 5, 13) * clear;
                var rnd = new Random(7);                               // the same stars every time
                for (int i = 0; i < 95; i++) {
                    double x = rnd.NextDouble() * W, y = rnd.NextDouble() * H * .72, r = .45 + .75 * Math.Pow(rnd.NextDouble(), 3), a = .25 + .65 * rnd.NextDouble();
                    a *= dark * (1 - Ramp(y, H * .3, H * .72)); if (a > .02) Dot(g, light ? Color.FromArgb(A(a * .8), 88, 98, 134) : Color.FromArgb(A(a), 255, 255, 255), x, y, r);
                }
                // South is in the middle (north, south of the equator): the way you look to see them
                Func<double[], PointF> At2 = p => Place(p, left, right);
                var busy = new List<RectangleF>(); PointF mp = PointF.Empty; bool moonUp = false; double mr = Lit(u) > .98 && MoonKm(u) < 363000 ? 14.5 : 11.5;
                double[] sp = AltAz(0, u);
                if (sp[0] > -1.5) {
                    PointF p = At2(sp); double a = Ramp(sp[0], -1.5, 1) * (1 - .7 * cloud); Color s = Mix(Color.FromArgb(255, 176, 106), Color.FromArgb(255, 232, 168), Ramp(sp[0], 0, 18));
                    for (int i = 9; i > 0; i--) Dot(g, Color.FromArgb(A(a * .045), s), p.X, p.Y, 9 + i * 3.2);
                    Dot(g, Color.FromArgb(A(a), light ? Mix(s, Color.FromArgb(244, 164, 60), .55) : s), p.X, p.Y, 9); busy.Add(new RectangleF(p.X - 11, p.Y - 11, 22, 22));
                }
                double[] m = AltAz(1, u);
                if (m[0] > 0 && Lit(u) > .015) {
                    mp = At2(m); moonUp = true; double a = (1 - .5 * Ramp(sun, -4, 6)) * (1 - .45 * cloud);
                    for (int i = 6; i > 0 && !light; i--) Dot(g, Color.FromArgb(A(a * .03 * Lit(u)), 220, 226, 255), mp.X, mp.Y, mr + i * 2.6);
                    Moon(g, mp.X, mp.Y, mr, Lit(u), Tilt(u), a, light); busy.Add(new RectangleF(mp.X - (float)mr - 1.5f, mp.Y - (float)mr - 1.5f, 2 * (float)mr + 3, 2 * (float)mr + 3));
                }
                using (var fonts = new System.Drawing.Text.PrivateFontCollection()) {
                    FontFamily fam = null; try { fonts.AddFontFile(font); fam = fonts.Families[0]; } catch { }
                    using (var ft = new Font(fam ?? FontFamily.GenericSansSerif, 10.5f, GraphicsUnit.Pixel)) foreach (int b in new[] { 3, 5, 6, 4, 2 }) {
                        double[] q = AltAz(b, u); double a = Ramp(-sun, b == 3 ? 0 : (b == 5 ? 2 : 6), b == 3 ? 4 : (b == 5 ? 7 : 11)) * clear * Ramp(q[0], 0, 4);
                        if (a < .05) continue;
                        PointF p = At2(q);
                        if (moonUp) { double dx = p.X - mp.X, dy = p.Y - mp.Y, l = Math.Sqrt(dx * dx + dy * dy); if (l < mr + 6) { if (l < .5) { dx = 1; dy = 0; l = 1; } p = new PointF((float)(mp.X + dx / l * (mr + 6)), (float)(mp.Y + dy / l * (mr + 6))); } }
                        Color k = light ? Mix(Tint[b], Color.FromArgb(120, 84, 40), .55) : Tint[b];
                        Dot(g, Color.FromArgb(A(a * .18), k), p.X, p.Y, Size[b] * 2.1); Dot(g, Color.FromArgb(A(a), k), p.X, p.Y, Size[b]);
                        busy.Add(new RectangleF(p.X - 4, p.Y - 4, 8, 8));
                    }
                    using (var ft = new Font(fam ?? FontFamily.GenericSansSerif, 10.5f, GraphicsUnit.Pixel)) foreach (int b in new[] { 3, 5, 6, 4 }) {
                        double[] q = AltAz(b, u); double a = Ramp(-sun, b == 3 ? 0 : (b == 5 ? 2 : 6), b == 3 ? 4 : (b == 5 ? 7 : 11)) * clear * Ramp(q[0], 0, 4); if (a < .3) continue;
                        PointF p = At2(q); SizeF z = g.MeasureString(Names[b], ft, 200, StringFormat.GenericTypographic);
                        foreach (var c1 in new[] { new PointF(p.X + 7, p.Y - z.Height / 2), new PointF(p.X - 7 - z.Width, p.Y - z.Height / 2), new PointF(p.X - z.Width / 2, p.Y - z.Height - 4) }) {   // right of the dot, else left, else above, else no name
                            var r = new RectangleF(c1.X, c1.Y, z.Width, z.Height); bool hit = r.Left < left - 8 || r.Right > right + 12;
                            foreach (var o in busy) if (o.IntersectsWith(r)) hit = true;
                            if (hit) continue;
                            using (var br = new SolidBrush(light ? Color.FromArgb(A(a * .9), 72, 78, 98) : Color.FromArgb(A(a * .85), 205, 210, 224))) g.DrawString(Names[b], ft, br, r.X, r.Y, StringFormat.GenericTypographic);
                            busy.Add(r); break;
                        }
                    }
                }
            }
            bmp.Save(file, System.Drawing.Imaging.ImageFormat.Png);
        }
    }
}
'@

[Sky]::Lat = $Lat; [Sky]::Lon = $Lon
$local = $(if ($At) { [datetime]::Parse($At, $Inv) } else { Get-Date })
$now = $local.ToUniversalTime()
$TF = $(if ($Clock24 -eq 1) { 'H:mm' } else { 'h:mm tt' })
function T($u) { return ([datetime]$u).ToLocalTime().ToString($TF, $Inv) }
function Sec($l) { return [string][int64]($l - (New-Object DateTime 1601, 1, 1)).TotalSeconds }
function Alt([int]$b, $u) { return [Sky]::Alt($b, $u) }

# ---------------------------------------------------------------- tonight: from now or sunset until sunrise
$h0 = -0.833
$super = 363000    # km: a full moon closer than this is called a supermoon
$start = $now; $noNight = $false
if ((Alt 0 $now) -ge $h0) { $x = [Sky]::Cross(0, $false, $now, 24, $h0); if ($x) { $start = $x } else { $noNight = $true } }
$end = [Sky]::Cross(0, $true, $start, 24, $h0); if (-not $end) { $end = $start.AddHours(24) }
# Nearly morning: show the coming evening instead
if ($start -eq $now -and ($end - $now).TotalMinutes -lt 75) { $x = [Sky]::Cross(0, $false, $end.AddMinutes(10), 24, $h0); if ($x) { $start = $x; $x = [Sky]::Cross(0, $true, $start, 24, $h0); $end = $(if ($x) { $x } else { $start.AddHours(24) }) } }

# ---------------------------------------------------------------- moon
$lit = [Sky]::Lit($now); $el = [Sky]::Elong($now); $pct = [int][math]::Round($lit * 100)
$phase = $(if ($lit -lt 0.015) { 'New moon' } elseif ($lit -gt 0.98) { $(if ([Sky]::MoonKm($now) -lt $super) { 'Supermoon' } else { 'Full moon' }) } elseif ([math]::Abs($el - 90) -lt 6) { 'First quarter' } elseif ([math]::Abs($el - 270) -lt 6) { 'Last quarter' } elseif ($el -lt 90) { 'Waxing crescent' } elseif ($el -lt 180) { 'Waxing gibbous' } elseif ($el -lt 270) { 'Waning gibbous' } else { 'Waning crescent' })
$title = $phase + $(if ($lit -ge 0.015) { " $([char]0xB7) $pct% lit" })
if ((Alt 1 $now) -gt $h0) { $x = [Sky]::Cross(1, $false, $now, 26, $h0); $sub = $(if ($x) { "Up now, sets $(T $x)" } else { 'Up all day' }) }
else { $x = [Sky]::Cross(1, $true, $now, 26, $h0); $sub = $(if ($x) { "Rises $(T $x)" } else { "Doesn't rise today" }) }
if ($lit -gt 0.9 -and [Sky]::MoonKm($now) -lt 362000) { $sub += ", close to Earth" }

# ---------------------------------------------------------------- planets you can see tonight
$dirs = 'north', 'northeast', 'east', 'southeast', 'south', 'southwest', 'west', 'northwest'
function Where-Is([int]$b, $u) {
    $p = [Sky]::AltAz($b, $u); $dir = $dirs[[int][math]::Floor((($p[1] + 22.5) % 360) / 45)]
    if ($p[0] -gt 70) { return 'Almost overhead' }
    if ($p[0] -gt 45) { return "High in the $dir" }
    if ($p[0] -gt 20) { return "Halfway up, $dir" }
    return "Low in the $dir"
}
$colors = @{ 2 = '214,203,190'; 3 = '255,250,236'; 4 = '242,140,100'; 5 = '248,226,184'; 6 = '236,217,164' }
$rows = @()
if (-not $noNight) {
    foreach ($b in 3, 5, 6, 4, 2) {
        # dark enough: Venus and Jupiter show in twilight, the others need a darker sky
        $need = $(if ($b -eq 3 -or $b -eq 5) { -4 } else { -7 }); $low = $(if ($b -eq 2) { 3 } else { 5 })
        $a = $null; $z = $null; $u = $start
        while ($u -le $end) {
            if ((Alt 0 $u) -lt $need -and (Alt $b $u) -gt $low) { if (-not $a) { $a = $u }; $z = $u } elseif ($a) { break }
            $u = $u.AddMinutes(5)
        }
        if (-not $a -or ($z - $a).TotalMinutes -lt 15) { continue }
        $upNow = ($a - $now).TotalMinutes -lt 1; $dusk = ($a - $start).TotalMinutes -lt 75; $dawn = ($end - $z).TotalMinutes -lt 75
        $when = $(if ($dawn -and ($upNow -or $dusk)) { 'all night' } elseif ($dawn) { "from $(T $a)" } elseif ($upNow -or $dusk) { "until $(T $z)" } else { "$(T $a) to $(T $z)" })
        $rows += [pscustomobject]@{ b = $b; name = [Sky]::Names[$b]; where = (Where-Is $b $a); when = $when; at = $a }
    }
}
$rows = @($rows | Sort-Object @{ e = { [math]::Round(($_.at - $start).TotalMinutes / 45) } }, @{ e = { [array]::IndexOf(@(3, 5, 6, 4, 2), $_.b) } } | Select-Object -First 4)

# ---------------------------------------------------------------- special nights in the next 45 days
# pill = short text (blank: only listed), big = 1 is worth mentioning before the others
$ev = New-Object Collections.ArrayList
function Add-Event($u, $text, $pill, $big) { [void]$ev.Add([pscustomobject]@{ at = $u.ToLocalTime(); text = $text; pill = $pill; big = $big }) }
$back = $now.AddHours(-40)
$full = [Sky]::NextPhase(180, $back); $new = [Sky]::NextPhase(0, $back)
foreach ($k in 0, 1) {
    $f = $(if ($k) { [Sky]::NextPhase(180, $full.AddDays(5)) } else { $full })
    $lat1 = [math]::Abs([Sky]::MoonLat($f)); $km = [Sky]::MoonKm($f)
    if ($lat1 -lt 0.88 -and (Alt 1 $f) -gt 0) { Add-Event $f $(if ($lat1 -lt 0.42) { 'Total lunar eclipse' } else { 'Partial lunar eclipse' }) 'Lunar eclipse' 3 }
    elseif ($km -lt $super) {
        # The closest full moon of its year?
        $y = $f.ToLocalTime().Year; $top = $true; $u = (Get-Date -Year $y -Month 1 -Day 1 -Hour 0 -Minute 0 -Second 0).ToUniversalTime()
        while ($true) { $u = [Sky]::NextPhase(180, $u); if ($u.ToLocalTime().Year -ne $y) { break }; if ([Sky]::MoonKm($u) -lt $km - 50) { $top = $false }; $u = $u.AddDays(5) }
        Add-Event $f $(if ($top) { "Supermoon, the biggest full moon of $y" } else { 'Supermoon, a closer and bigger full moon' }) 'Supermoon' 2
    }
    else { Add-Event $f 'Full moon' 'Full moon' 2 }
    $n = $(if ($k) { [Sky]::NextPhase(0, $new.AddDays(5)) } else { $new })
    # Solar eclipse: does the moon touch the sun, seen from here?
    $sm = [Sky]::SunMoon($n); $best = $sm[1]; $bt = $n.AddHours($sm[0])
    $rs = 0.2666; $rm = 0.2725 * 6378.14 / [Sky]::MoonKm($n) * 180 / [math]::PI * 1.012
    if ($best -lt ($rs + $rm - 0.03)) { $cov = [int][math]::Min(100, [math]::Round(100 * ($rs + $rm - $best) / (2 * $rs))); Add-Event $bt "Solar eclipse, about $cov% of the sun's width" 'Solar eclipse' 4 }
    else { Add-Event $n 'New moon, darkest night for stars' '' 0 }
}
# Close pairs, looked at only while both are up in the dark. One night each: the closest.
$pairs = @(@(1, 3, 5), @(1, 5, 5), @(1, 4, 4.5), @(1, 6, 5), @(3, 5, 2), @(3, 4, 2), @(3, 6, 2), @(4, 5, 2), @(4, 6, 2), @(5, 6, 2))
$noon = $local.Date.AddHours(12); if ($local.Hour -lt 12) { $noon = $noon.AddDays(-1) }
$near = @{}
foreach ($p in $pairs) { foreach ($c in [Sky]::Close($p[0], $p[1], $p[2], $noon.ToUniversalTime(), 46)) { $near["$($p[0])|$($p[1])|$([int]$c[0])"] = @{ sep = $c[1]; first = $noon.AddDays($c[0]).AddHours($c[2]).ToUniversalTime(); p = $p; d = [int]$c[0] } } }
foreach ($e in $near.Values) {
    $k = "$($e.p[0])|$($e.p[1])|"; $a = $near["$k$($e.d - 1)"]; $z = $near["$k$($e.d + 1)"]
    if (($a -and $a.sep -le $e.sep) -or ($z -and $z.sep -lt $e.sep)) { continue }
    $n1 = [Sky]::Names[$e.p[1]]; $close = $(if ($e.sep -lt 2.2) { 'beside' } else { 'near' })
    if ($e.p[0] -eq 1) { Add-Event $e.first "$n1 $close the moon" "$n1 $close the moon" 1 } else { $n0 = [Sky]::Names[$e.p[0]]; Add-Event $e.first "$n0 $close $n1" "$n0 $close $n1" 1 }
}
# Meteor showers peak on about the same night every year (month, evening, name, shooting stars an hour, needs the north)
foreach ($m in @(@(1, 3, 'Quadrantids', 80, 1), @(4, 22, 'Lyrids', 18, 1), @(5, 5, 'Eta Aquariids', 40, 0), @(8, 12, 'Perseids', 100, 1), @(10, 21, 'Orionids', 20, 0), @(11, 17, 'Leonids', 15, 0), @(12, 13, 'Geminids', 120, 0), @(12, 22, 'Ursids', 10, 1))) {
    if ($m[4] -and $Lat -lt 5) { continue }
    foreach ($y in 0, 1) { $t = Get-Date -Year ($noon.Year + $y) -Month $m[0] -Day $m[1] -Hour 23 -Minute 0 -Second 0; if ($t -ge $noon -and ($t - $noon).TotalDays -lt 45) { Add-Event $t.ToUniversalTime() "$($m[2]) shooting stars, up to $($m[3]) an hour" $(if ($m[3] -ge 40) { "$($m[2]) tonight" } else { '' }) 2 } }
}
$list = @($ev | Sort-Object at)
# "Tonight" runs from noon to noon; what's later goes in the "next" lines.
# A full moon in the early hours belongs to both nights: the one it falls in and the evening of the same date.
$tonight = @($list | Where-Object { ($_.at -ge $noon -and $_.at -lt $noon.AddDays(1)) -or ($_.pill -in 'Full moon', 'Supermoon' -and $_.at -ge $noon.AddHours(-12) -and $_.at -lt $noon) } | Sort-Object big -Descending)
$next = @($list | Where-Object { $_.at -ge $noon.AddDays(1) -and ($_.at - $noon).TotalDays -lt 45 } | Select-Object -First 3)
function Night($t) { return $(if ($t.Hour -lt 12) { $t.AddDays(-1) } else { $t }).ToString('ddd d MMM', $Inv) }

# ---------------------------------------------------------------- the pill: on special days, from sunset (an eclipse of the sun: from the morning)
$pill = ''; $from = '0'; $to = '0'; $day = '0'
$p = @($tonight | Where-Object { $_.pill })[0]
$sunEcl = @($list | Where-Object { $_.pill -eq 'Solar eclipse' -and $_.at.Date -eq $local.Date })[0]
$set = [Sky]::Cross(0, $false, $noon.ToUniversalTime(), 24, $h0)
if ($sunEcl -and $local -lt $sunEcl.at.AddHours(1.5)) { $pill = "Solar eclipse at $($sunEcl.at.ToString($TF, $Inv))"; $from = Sec $local.Date.AddHours(6); $to = Sec $sunEcl.at.AddHours(1.5); $day = [string]([int]($local.Date - (New-Object DateTime 1601, 1, 1)).TotalDays) }
elseif ($p -and $set) {
    $late = $p.pill -match 'near|beside|Lunar' -and ($p.at - $noon).TotalHours -gt 11
    $pill = $p.pill + $(if ($late) { " at $($p.at.ToString($(if ($Clock24 -eq 1) { 'H:mm' } else { 'h tt' }), $Inv))" } elseif ($p.pill -notmatch 'tonight') { ' tonight' })
    $from = Sec $set.ToLocalTime(); $to = Sec $noon.AddHours($(if ($late) { 16 } else { 13.5 })); $day = [string]([int]($noon.Date - (New-Object DateTime 1601, 1, 1)).TotalDays)
}
# The sentence after Ada's line, in the evening and at night: the longest that still fits behind her own words
$st = @{}
try { foreach ($l in [IO.File]::ReadAllLines((Join-Path $DataDir 'state.txt'))) { $i = $l.IndexOf('='); if ($i -gt 0) { $st[$l.Substring(0, $i)] = $l.Substring($i + 1) } } } catch { }
$ada = [string]$st['morning']; $line = ''
if (((Alt 0 $now) -lt 3 -and $local.Hour -ne 12) -and $ada -notmatch '^Your week:') {
    $head = $(if ($p -and $p.pill -and $local.Hour -ge 12) { $pill } elseif ((Alt 1 $now) -gt 0 -and $lit -gt 0.03) { $phase + $(if ($local.Hour -ge 4 -and $local.Hour -lt 12) { ' this morning' } else { ' tonight' }) } else { '' })
    if ($head -eq 'Supermoon tonight' -and $tonight[0].text -match 'biggest') { $head = "Supermoon tonight, the biggest of $($tonight[0].at.Year)" }
    $see = @($rows | Where-Object { (Alt $_.b $now) -gt 5 -and $_.b -ne 2 } | Select-Object -First 2)
    $say = @($see | ForEach-Object { $q = [Sky]::AltAz($_.b, $now); "$($_.name) is $(if ($q[0] -gt 55) { 'high up' } elseif ($q[0] -lt 20) { 'low in the ' + $dirs[[int][math]::Floor((($q[1] + 22.5) % 360) / 45)] } else { 'in the ' + $dirs[[int][math]::Floor((($q[1] + 22.5) % 360) / 45)] })" })
    if ($head -match 'Jupiter|Saturn|Venus|Mars') { $say = @($say | Where-Object { $head -notlike "*$(($_ -split ' ')[0])*" }) }
    $try = @()
    if ($head -and $say.Count -gt 1) { $try += "$head. $($say[0]), $($say[1] -replace ' is ', ' ')." }
    if ($head -and $say.Count) { $try += "$head. $($say[0])." }
    if ($head) { $try += "$head." }
    if ($say.Count) { $try += "$($say[0])." }
    $line = [string]@($try | Where-Object { $_.Length + $ada.Length -lt 108 })[0]
}

# ---------------------------------------------------------------- the pictures
if (-not (Test-Path $PicDir)) { New-Item -ItemType Directory -Path $PicDir | Out-Null }
$cloud = 0.0
if ($st['icon'] -match 'rain|storm|snow|fog') { $cloud = 1.0 } elseif ($st['icon'] -match 'cloudy') { $cloud = 0.75 }
$font = Join-Path $PSScriptRoot '..\Fonts\Geist-Regular.ttf'
$id = (Get-Date).ToString('yyyyMMddHHmmss', $Inv)
$pic = @{}; foreach ($k in 'd', 'l') { $pic[$k] = Join-Path $PicDir "sky_${id}_$k.png"; [Sky]::Draw($pic[$k], $now, 682, 150, 266, 466, $cloud, ($k -eq 'l'), $font); $pic["m$k"] = Join-Path $PicDir "sky_${id}_m$k.png"; [Sky]::MoonIcon($pic["m$k"], $now, 40, ($k -eq 'l')) }

$sb = New-Object Text.StringBuilder
function Put($k, $v) { [void]$sb.Append($k).Append('=').Append(([string]$v -replace '["\r\n]', '')).Append("`r`n") }
Put 'pic0' $pic.d; Put 'pic1' $pic.l; Put 'moon0' $pic.md; Put 'moon1' $pic.ml
$spot = [Sky]::Spot($now, 266, 466); Put 'hx' ([int]$spot.X); Put 'hy' ([int]$spot.Y)
Put 'title' $title; Put 'sub' $sub
Put 'line' $line; Put 'pill' $pill; Put 'from' $from; Put 'to' $to; Put 'day' $day
if (-not $rows.Count) { $rows = @([pscustomobject]@{ b = 0; name = 'No bright planets tonight'; where = ''; when = '' }) }
foreach ($i in 0..3) { $r = $(if ($i -lt $rows.Count) { $rows[$i] }); Put "n$($i+1)" $r.name; Put "w$($i+1)" $r.where; Put "t$($i+1)" $r.when; Put "c$($i+1)" $(if ($r -and $r.b) { $colors[[int]$r.b] + ',255' } else { '0,0,0,0' }) }
$x = @(); if ($tonight.Count) { $x += $(if ($tonight[0].text -match '^Solar') { 'Today: ' } else { 'Tonight: ' }) + $tonight[0].text.Substring(0, 1).ToLower() + $tonight[0].text.Substring(1) }
if ($x.Count -and $tonight[0].text -cmatch '^(Venus|Mars|Jupiter|Saturn|Mercury|Quad|Lyr|Eta|Pers|Ori|Leo|Gem|Urs)') { $x[0] = 'Tonight: ' + $tonight[0].text }
foreach ($e in $next) { $x += "$(Night $e.at): " + $e.text }
Put 'x1' $x[0]; Put 'x2' $x[1]
$tip = @($rows | Where-Object { $_.b } | Select-Object -First 3 | ForEach-Object { "$($_.name): $($_.where.Substring(0,1).ToLower() + $_.where.Substring(1)), $($_.when)" }) -join ([string][char]0xA6)
Put 'tip' $(if ($tip) { $tip } else { 'No bright planets tonight' })
$out = Join-Path $DataDir 'sky.txt'; [IO.File]::WriteAllText("$out.tmp", $sb.ToString(), (New-Object Text.UTF8Encoding $false)); Move-Item "$out.tmp" $out -Force
# Keep the pictures of the run before: the skin shows them until it has read sky.txt again.
if (-not $At) { Get-ChildItem $PicDir -Filter 'sky_*.png' | Sort-Object Name -Descending | Select-Object -Skip 8 | Remove-Item -Force -ErrorAction SilentlyContinue }
