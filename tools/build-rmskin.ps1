# Gl1tchDash: builds the one-click installer, dist\Gl1tchDash_<version>.rmskin.
# A .rmskin is a zip with RMSKIN.ini and a Skins\ folder, followed by a 16-byte footer:
# the zip's size (8 bytes, little-endian), a flags byte (0) and "RMSKIN" + a zero byte.
# Only files tracked by git go in, so data\ and your own Local.inc never do.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\build-rmskin.ps1 -Version 1.0.0
# The release workflow (.github/workflows/release.yml) runs this for every v* tag.

param([string]$Version = '1.0.0')

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

# What goes in: the skin, its resources, README and LICENSE. Not the repo's own files or docs.
Push-Location $root
try { $files = @(git ls-files) } finally { Pop-Location }
if ($LASTEXITCODE -ne 0 -or $files.Count -eq 0) { throw 'git ls-files failed: run this from a clone of the repo.' }
$skip = '^(\.git|CLAUDE\.md$|docs/|tools/)'
$files = $files | Where-Object { $_ -notmatch $skip }

$dist = Join-Path $root 'dist'
if (-not (Test-Path $dist)) { New-Item -ItemType Directory -Path $dist | Out-Null }
$out = Join-Path $dist "Gl1tchDash_$Version.rmskin"
$zipPath = "$out.zip"
if (Test-Path $zipPath) { Remove-Item $zipPath }

# MergeSkins: new files go over the old ones and the rest stays, so an update keeps Local.inc (settings) and
# data\ (notes, history, stats). Without it Rainmeter moves the whole old folder to @Backup, and VariableFiles
# doesn't help: it only works for a file that is in the package too, which Local.inc never is.
$ini = "[rmskin]`r`nName=Gl1tchDash`r`nAuthor=Givemeboga`r`nVersion=$Version`r`nMinimumRainmeter=4.5.0`r`nMinimumWindows=10.0`r`n" +
       "LoadType=Skin`r`nLoad=Gl1tchDash\Dash\Dash.ini`r`nMergeSkins=1`r`n"

$zip = [IO.Compression.ZipFile]::Open($zipPath, 'Create')
try {
    $e = $zip.CreateEntry('RMSKIN.ini')
    $w = New-Object IO.StreamWriter($e.Open(), (New-Object Text.UTF8Encoding $false))
    $w.Write($ini); $w.Close()
    foreach ($f in $files) {
        # The working-tree copy: Dash.ini and Variables.inc are UTF-16 there, as Rainmeter wants them.
        if ($f -eq '@Resources/Variables.inc') {
            # Stamp the version, so the widget's update check knows what it is.
            $vt = [IO.File]::ReadAllText((Join-Path $root $f), [Text.Encoding]::Unicode)
            $vt = [regex]::Replace($vt, '(?m)^WidgetVersion=[^\r\n]*', "WidgetVersion=$Version")
            $e = $zip.CreateEntry("Skins/Gl1tchDash/$f")
            $w = New-Object IO.StreamWriter($e.Open(), (New-Object Text.UnicodeEncoding $false, $true))
            $w.Write($vt); $w.Close()
            continue
        }
        if ($f -eq 'Dash/Dash.ini') {
            $dt = [IO.File]::ReadAllText((Join-Path $root $f), [Text.Encoding]::Unicode)
            $dt = [regex]::Replace($dt, '(?m)^Version=[^\r\n]*', "Version=$Version")
            $e = $zip.CreateEntry("Skins/Gl1tchDash/$f")
            $w = New-Object IO.StreamWriter($e.Open(), (New-Object Text.UnicodeEncoding $false, $true))
            $w.Write($dt); $w.Close()
            continue
        }
        [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, (Join-Path $root $f), "Skins/Gl1tchDash/$f", 'Optimal') | Out-Null
    }
} finally { $zip.Dispose() }

$bytes = [IO.File]::ReadAllBytes($zipPath)
$footer = [BitConverter]::GetBytes([int64]$bytes.Length) + [byte[]](0) + [Text.Encoding]::ASCII.GetBytes("RMSKIN") + [byte[]](0)
[IO.File]::WriteAllBytes($out, [byte[]]($bytes + $footer))
Remove-Item $zipPath
'{0} ({1} files, {2:N0} KB)' -f $out, ($files.Count + 1), ((Get-Item $out).Length / 1KB)
