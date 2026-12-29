; =====================================================================
;  Gl1tchDash default settings. Put your own values (City, Lat, Lon,
;  GitHubUser, ...) in Local.inc next to this file: it overrides these
;  and is not tracked by git. Most can also be changed in the widget: gear button > Settings.
; =====================================================================
[Variables]
; ---- Weather location (find coordinates on open-meteo.com) ----
City=Barcelona
Lat=41.3874
Lon=2.1686

; ---- GitHub username for the contribution graph ----
GitHubUser=octocat

; ---- Football team. Easiest: Settings (gear) > General > Football team. TeamId = ESPN team id (83 = FC Barcelona),
;      TeamName = how the widget writes it, TeamLeague = ESPN league slug (table and fixtures), TeamR1..B2 = the two club colours (match-day glow and chip) ----
TeamId=83
TeamName=Barça
TeamLeague=esp.1
TeamR1=0
TeamG1=77
TeamB1=152
TeamR2=165
TeamG2=0
TeamB2=68

; ---- Clock: 0 = 12-hour (4:05 PM), 1 = 24-hour (16:05). Temperature: 0 = °C, 1 = °F ----
Clock24=0
TempF=0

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
; Break after a focus session, and the longer one after every 4th session of the day (minutes)
BreakMinutes=5
LongBreak=15
; Game mode: 1 = go quiet while a full-screen app (game, video) is in front, 0 = off
GameSet=1
; Hover details: 1 = show extra info when you point at parts of the widget, 0 = off
HoverTips=1
; Sections shown in the panel (Settings > Sections): 1 shown, 0 hidden. A hidden section also stops its pill alerts.
ShowMusic=1
ShowFoot=1
ShowGh=1
ShowNews=1
ShowAda=1
; Second clock under the date (Settings > Extras): city and its position, empty = none
Clock2City=
Clock2Lat=
Clock2Lon=
; Software watchlist: up to 8 names separated by commas; a security story that names one goes to the top
Watch=
; Windows notifications (goals, rain, events) while another window covers the widget: 1 on, 0 off
Notify=1
; A thin line at the widget's place while an app covers it; the pill comes up while the mouse is on it: 1 on, 0 off
Marker=1
; Messages the closed pill may show: 1 on, 0 off (MsgBat: battery and memory, MsgSky: full moon, eclipses, close planets)
MsgRain=1
MsgMatch=1
MsgCal=1
MsgBat=1
MsgGreet=1
MsgNews=1
MsgGh=1
MsgSky=1
; First run: 0 asks three questions the first time the panel opens; finishing sets it to 1 in Local.inc
SetupDone=0
; The last What's new panel you closed (0 = none)
SeenNew=0
; The widget's version, for the update check (the installer build stamps the release's version here)
WidgetVersion=1.1.0
