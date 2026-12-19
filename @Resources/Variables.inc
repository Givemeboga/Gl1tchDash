; =====================================================================
;  Gl1tchDash default settings. Put your own values (City, Lat, Lon,
;  GitHubUser, ...) in Local.inc next to this file: it overrides these
;  and is not tracked by git. Then right-click the widget > Refresh skin.
; =====================================================================
[Variables]
; ---- Weather location (find coordinates on open-meteo.com) ----
City=Barcelona
Lat=41.3874
Lon=2.1686

; ---- GitHub username for the contribution graph ----
GitHubUser=octocat

; ---- Football team (ESPN team id; 83 = FC Barcelona) ----
TeamId=83

; ---- Ada (local Ollama) ----
OllamaModel=qwen3:8b
OllamaUrl=http://localhost:11434

; ---- Theme: 0 = follow Windows (dark/light), 1 = dark, 2 = light, 3 = glass ----
ThemeCode=3

; ---- Glass theme only: what shows behind the panel. 0 = plain translucent tint, 1 = Windows blur (FrostedGlass plugin; needs Windows "Transparency effects" working), 2 = blurred copy of your wallpaper (works without Windows transparency) ----
GlassBlur=2

; ---- Take the accent colour from the album cover: 1 = on, 0 = off ----
AlbumAccent=1

; ---- Close the panel automatically after the mouse leaves: 1 = on, 0 = off ----
AutoCollapse=1
AutoCollapseMs=6000

; ---- How often to refresh weather, news, match and GitHub (seconds) ----
RefreshSeconds=900

; ---- Calendar: your private iCal link (Google: Settings > Secret address in iCal format). Put it in Local.inc, not here. ----
CalendarUrl=

; ---- Focus timer length in minutes (click the clock in the open panel to start or stop) ----
FocusMinutes=25
