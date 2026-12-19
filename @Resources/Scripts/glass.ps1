# Gl1tchDash: blurred-wallpaper background for the glass theme (GlassBlur=2).
# Cuts the part of the wallpaper that sits behind the widget, blurs it, and writes
# data\glass_<time>.png plus data\glass.txt (file=..., sig=...). The skin masks the
# image into its rounded shape, so it works even when Windows draws no transparency.
#   -CenterX/-Top      : the widget's horizontal centre and top edge, relative to the screen
#   -Width/-Height     : size of the blurred area, centred on the widget, from the top

param(
    [string]$DataDir = (Join-Path $PSScriptRoot '..\data'),
    [int]$Enabled = 1,
    [int]$CenterX = 0,
    [int]$Top = 0,
    [int]$ScreenW = 0,
    [int]$ScreenH = 0,
    [int]$Width = 760,
    [int]$Height = 720,
    [int]$Radius = 24,
    [int]$Clock24 = 0
)

$ErrorActionPreference = 'Stop'
if ($Enabled -ne 1) { exit }
if (-not (Test-Path $DataDir)) { New-Item -ItemType Directory -Path $DataDir | Out-Null }

function Write-Utf8([string]$Path, [string]$Text) {
    $tmp = "$Path.tmp"
    [IO.File]::WriteAllText($tmp, $Text, (New-Object Text.UTF8Encoding $false))
    Move-Item -Path $tmp -Destination $Path -Force
}

function Resize-Bitmap($Src, [int]$W, [int]$H, $Mode) {
    $dst = New-Object System.Drawing.Bitmap $W, $H
    $g = [System.Drawing.Graphics]::FromImage($dst)
    $g.InterpolationMode = $Mode
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $ia = New-Object System.Drawing.Imaging.ImageAttributes
    $ia.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)   # mirror at the edges, no dark borders
    $g.DrawImage($Src, (New-Object System.Drawing.Rectangle 0, 0, $W, $H), 0, 0, $Src.Width, $Src.Height, [System.Drawing.GraphicsUnit]::Pixel, $ia)
    $ia.Dispose(); $g.Dispose()
    return $dst
}

try {
    Add-Type -AssemblyName System.Drawing
    $desk = Get-ItemProperty 'HKCU:\Control Panel\Desktop'
    # The newest wallpaper-history entry is the picture on screen; TranscodedWallpaper can be stale.
    $hist = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Wallpapers' -ErrorAction SilentlyContinue
    $wp = ''
    if ($hist -and [string]$hist.BackgroundHistoryPath0 -and (Test-Path -LiteralPath ([string]$hist.BackgroundHistoryPath0))) { $wp = [string]$hist.BackgroundHistoryPath0 }
    if (-not $wp) { $wp = [string]$desk.WallPaper }
    if (-not $wp -or -not (Test-Path -LiteralPath $wp)) { $wp = Join-Path $env:APPDATA 'Microsoft\Windows\Themes\TranscodedWallpaper' }
    if (-not (Test-Path -LiteralPath $wp)) { exit }
    $style = [int]$desk.WallpaperStyle
    if ($ScreenW -le 0 -or $ScreenH -le 0) {
        Add-Type -AssemblyName System.Windows.Forms
        $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $ScreenW = $b.Width; $ScreenH = $b.Height
    }
    $cx = $CenterX

    # Nothing to do if the wallpaper, the position and the size are unchanged.
    $sig = '{0}|{1}|{2}|{3}x{4}|{5},{6}|{7}x{8}|{9}|v1' -f $wp, (Get-Item -LiteralPath $wp).LastWriteTimeUtc.Ticks, $style, $ScreenW, $ScreenH, $cx, $Top, $Width, $Height, $Radius
    $txt = Join-Path $DataDir 'glass.txt'
    $oldFile = ''
    if (Test-Path $txt) {
        $oldSig = ''
        foreach ($line in [IO.File]::ReadAllLines($txt)) {
            if ($line.StartsWith('file=')) { $oldFile = $line.Substring(5) }
            if ($line.StartsWith('sig=')) { $oldSig = $line.Substring(4) }
        }
        if ($oldSig -eq $sig -and $oldFile -and (Test-Path (Join-Path $DataDir $oldFile))) { exit }
    }

    # Read into memory so the wallpaper file is never locked.
    $ms = New-Object IO.MemoryStream (, [IO.File]::ReadAllBytes($wp))
    $img = [System.Drawing.Image]::FromStream($ms)
    $iw = $img.Width; $ih = $img.Height

    # Where Windows draws the wallpaper on screen: 10 fill, 6 fit, 2 stretch, 0 centre, 22 span.
    $sx = $ScreenW / $iw; $sy = $ScreenH / $ih
    switch ($style) {
        6 { $s = [math]::Min($sx, $sy); $sx = $s; $sy = $s }
        2 { }
        0 { $sx = 1; $sy = 1 }
        default { $s = [math]::Max($sx, $sy); $sx = $s; $sy = $s }
    }
    $dx = ($ScreenW - $iw * $sx) / 2
    $dy = ($ScreenH - $ih * $sy) / 2

    # Render the area behind the widget with a margin, so the blur has real pixels at its edges.
    $pad = $Radius * 2
    $pw = $Width + 2 * $pad; $ph = $Height + 2 * $pad
    $ox = $cx - [math]::Floor($Width / 2) - $pad
    $oy = $Top - $pad
    $crop = New-Object System.Drawing.Bitmap $pw, $ph
    $g = [System.Drawing.Graphics]::FromImage($crop)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $ia = New-Object System.Drawing.Imaging.ImageAttributes
    $ia.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)
    $g.DrawImage($img, (New-Object System.Drawing.Rectangle 0, 0, $pw, $ph),
        [single](($ox - $dx) / $sx), [single](($oy - $dy) / $sy), [single]($pw / $sx), [single]($ph / $sy),
        [System.Drawing.GraphicsUnit]::Pixel, $ia)
    $ia.Dispose(); $g.Dispose(); $img.Dispose(); $ms.Dispose()

    # Blur: shrink hard, then grow back smoothly in two steps.
    $f = [math]::Max(2, [int]($Radius / 2))
    $small = Resize-Bitmap $crop ([math]::Max(1, [int]($pw / $f))) ([math]::Max(1, [int]($ph / $f))) ([System.Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear)
    $mid = Resize-Bitmap $small ([int]($pw / 3)) ([int]($ph / 3)) ([System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic)
    $big = Resize-Bitmap $mid $pw $ph ([System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic)
    $out = $big.Clone((New-Object System.Drawing.Rectangle $pad, $pad, $Width, $Height), [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $crop.Dispose(); $small.Dispose(); $mid.Dispose(); $big.Dispose()

    $name = 'glass_{0}.png' -f (Get-Date).ToString('yyyyMMddHHmmssfff', [Globalization.CultureInfo]::InvariantCulture)
    $out.Save((Join-Path $DataDir $name), [System.Drawing.Imaging.ImageFormat]::Png)
    $out.Dispose()
    $when = (Get-Date).ToString($(if ($Clock24 -eq 1) { 'H:mm' } else { 'h:mm tt' }), [Globalization.CultureInfo]::InvariantCulture)
    Write-Utf8 $txt "file=$name`r`nsig=$sig`r`ntime=$when`r`n"

    # Keep the previous image too: Rainmeter still shows it until it re-reads glass.txt.
    Get-ChildItem -Path $DataDir -Filter 'glass_*.png' | Where-Object { $_.Name -ne $name -and $_.Name -ne $oldFile } | Remove-Item -Force -ErrorAction SilentlyContinue
} catch { }
