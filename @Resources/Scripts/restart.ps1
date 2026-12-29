# Gl1tchDash: restart Rainmeter (right-click > Restart widget).
# Quits and starts again, which also reloads plugins and included files.
$exe = (Get-Process Rainmeter -ErrorAction SilentlyContinue | Select-Object -First 1).Path
if (-not $exe) { $exe = Join-Path $env:ProgramFiles 'Rainmeter\Rainmeter.exe' }
Start-Process $exe -ArgumentList '!Quit'
for ($i = 0; $i -lt 60 -and (Get-Process Rainmeter -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 500 }
Start-Sleep -Milliseconds 500
# Look again after 3 s: a start right after a quit sometimes does not stay open
for ($i = 0; $i -lt 3; $i++) {
    Start-Process $exe
    Start-Sleep -Seconds 3
    if (Get-Process Rainmeter -ErrorAction SilentlyContinue) { break }
}
