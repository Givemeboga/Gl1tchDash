# Gl1tchDash: restart Rainmeter (right-click > Restart widget).
# A safe stand-in for "Refresh skin": with the WebNowPlaying plugin, a refresh can crash
# Rainmeter while a browser has media open, but quitting and starting again does not.
$exe = (Get-Process Rainmeter -ErrorAction SilentlyContinue | Select-Object -First 1).Path
if (-not $exe) { $exe = Join-Path $env:ProgramFiles 'Rainmeter\Rainmeter.exe' }
Start-Process $exe -ArgumentList '!Quit'
for ($i = 0; $i -lt 60 -and (Get-Process Rainmeter -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 500 }
Start-Sleep -Milliseconds 500
Start-Process $exe
