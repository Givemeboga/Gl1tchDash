# Gl1tchDash: picks an accent colour from the current album cover.
# Reads the cover path from data\cover.ini, writes data\accent.txt as:
#   dark=r,g,b    (for the dark and glass themes)
#   light=r,g,b   (for the light theme)

param(
    [string]$DataDir = (Join-Path $PSScriptRoot '..\data'),
    [int]$Enabled = 1
)

$ErrorActionPreference = 'Stop'
if ($Enabled -eq 0) { exit }

function Read-Key([string]$Path, [string]$Key) {
    if (-not (Test-Path $Path)) { return '' }
    foreach ($line in [IO.File]::ReadAllLines($Path)) {
        if ($line.StartsWith("$Key=")) { return $line.Substring($Key.Length + 1).Trim().Trim('"') }
    }
    return ''
}
function Hsl-To-Rgb([double]$h, [double]$s, [double]$l) {
    $c = (1 - [math]::Abs(2 * $l - 1)) * $s
    $hp = $h / 60.0
    $x = $c * (1 - [math]::Abs(($hp % 2) - 1))
    $r = 0; $g = 0; $b = 0
    if ($hp -lt 1) { $r = $c; $g = $x } elseif ($hp -lt 2) { $r = $x; $g = $c }
    elseif ($hp -lt 3) { $g = $c; $b = $x } elseif ($hp -lt 4) { $g = $x; $b = $c }
    elseif ($hp -lt 5) { $r = $x; $b = $c } else { $r = $c; $b = $x }
    $m = $l - $c / 2
    return '{0},{1},{2}' -f [int](255 * ($r + $m)), [int](255 * ($g + $m)), [int](255 * ($b + $m))
}

try {
    $path = Read-Key (Join-Path $DataDir 'cover.ini') 'Path'
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { exit }
    Add-Type -AssemblyName System.Drawing
    $src = [System.Drawing.Image]::FromFile($path)
    $bmp = New-Object System.Drawing.Bitmap $src, 24, 24
    $src.Dispose()

    # Weight each pixel by how vivid it is, so the colour comes from the art, not the black/white parts.
    $sx = 0.0; $sy = 0.0; $wsum = 0.0; $ssum = 0.0
    for ($x = 0; $x -lt 24; $x++) {
        for ($y = 0; $y -lt 24; $y++) {
            $p = $bmp.GetPixel($x, $y)
            $sat = $p.GetSaturation(); $lum = $p.GetBrightness()
            $w = $sat * (1 - [math]::Abs($lum - 0.5) * 2) + 0.001
            $rad = $p.GetHue() * [math]::PI / 180
            $sx += [math]::Cos($rad) * $w; $sy += [math]::Sin($rad) * $w
            $wsum += $w; $ssum += $sat * $w
        }
    }
    $bmp.Dispose()
    $hue = [math]::Atan2($sy, $sx) * 180 / [math]::PI
    if ($hue -lt 0) { $hue += 360 }
    $sat = [math]::Min(0.85, [math]::Max(0.45, $ssum / $wsum))
    if (($wsum / 576) -lt 0.02) { $sat = 0.0 }   # greyscale cover -> neutral accent

    $text = "dark=$(Hsl-To-Rgb $hue $sat 0.72)`r`nlight=$(Hsl-To-Rgb $hue $sat 0.40)`r`n"
    $out = Join-Path $DataDir 'accent.txt'
    [IO.File]::WriteAllText("$out.tmp", $text, (New-Object Text.UTF8Encoding $false))
    Move-Item -Path "$out.tmp" -Destination $out -Force
} catch { }
