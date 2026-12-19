# Gl1tchDash

A desktop widget for Windows, built with [Rainmeter](https://www.rainmeter.net). It sits at the top of your screen as a small pill with the time and weather. Click it and it springs open into a panel with your day at a glance, including a local AI assistant that runs on your own PC.

<p align="center">
  <img src="docs/pill.png" alt="The closed pill: time, weather and a chevron" width="180"><br><br>
  <img src="docs/panel.png" alt="The open panel: clock, weather, status line, system stats, now playing, next match, GitHub contributions, security news and the Ask Ada box" width="683">
</p>

## What's in the panel

- **Clock and weather**, plus a one-line status: today's weather and the next match. A faint animation behind the clock follows the weather (rain, snow, sun, cloud, fog, storm, night). It plays for a few seconds when you open the panel, then holds still to save CPU.
- **Your next events** under the date, from your calendar's private iCal link (see `CalendarUrl`). From 30 minutes before, the pill says `Standup in 12m`.
- **Weather details:** rain chance for the next 12 hours (small bars beside the temperature, or "No rain next 12 h" when it's dry), sunrise and sunset, UV and air quality.
- **System:** CPU, memory, free space on C: (amber under 20 GB, red under 10 GB), battery with time left or "charging", and network.
- **Now playing:** title (on two lines when it's long), artist, cover art and controls for Spotify, browser players and anything in the Windows media controls. The accent colour can follow the album cover, and small bars in the closed pill move with the music.
- **Next match:** your team's next fixture (FC Barcelona by default; pick any club in Settings), league position and gap (`1st · +8`), recent form (green W, grey D, red L) and last result. Long club names use their short form ("Man United"). On match day the pill's glow fades between the club's colours and it counts down in a club-colour chip (`Barça in 2h 14m`), then the card becomes a **live score** and the pill shows it too (e.g. `BAR 2–1 RSO · 67'`), with a red pulse at kick-off and a `GOAL` pop when your team scores. After a win the pill shows a trophy and the score until midnight.
- **GitHub:** your contribution graph for the last 24 weeks and your current streak, plus the last CI run (✓ or ✗), your open pull requests and issues, and your stars. After 18:00, if you haven't committed yet, it says so.
- **Security news:** the latest from The Hacker News, with **Explain with Ada** for a plain-English summary and what to do about it. Hover the top headline to see it in one plain sentence. When a story is about an actively exploited flaw ([CISA's list](https://www.cisa.gov/known-exploited-vulnerabilities-catalog)) in software installed on your PC, a red line says so: `Affects you · Google Chrome 158`.
- **Ask Ada:** type a quick question and press Enter.
- **Focus timer:** click the clock to start a 25-minute session. The pill counts down, music and news are hidden until it ends, then the pill says "Break time". Click the clock again (or right-click > Start or stop a focus timer) to stop early.
- **Ada notices you:** the first time you hover the pill each day it says good morning (or afternoon, or evening) with your streak. After 1 AM it reminds you it's late, at most every 30 minutes.
- **Typed answers:** Ask Ada answers and explanations appear a few letters at a time.
- **Sunday recap:** on Sunday evening Ada's line sums up your week: commits, your team's results, hours of music and focus sessions.
- **Dozing:** after 10 idle minutes (with no music on) the pill dims and its glow slows down. Hover it, or use the PC for a minute, and it springs awake.
- **Seasonal:** light snow over the panel from 1 to 26 December, falling leaves in autumn (22 September to 30 November), petals in spring (20 March to 30 April) and a sun flare around the June solstice (20 to 22 June). On your GitHub account's anniversary the greeting says "3 years on GitHub today" with green sparks. On New Year's Eve the pill counts down from 23:00, then shows sparks and "Happy" with the new year.
- **Pill glow:** a soft outline around the closed pill breathes faster as the CPU gets busier, and turns amber when it's high.

Ada is a local model running in [Ollama](https://ollama.com). Nothing you ask leaves your PC, and no accounts or API keys are needed anywhere.

Click the top of the panel to close it. It also closes by itself a few seconds after the mouse leaves.

Most parts are clickable: the weather opens the full forecast, CPU and memory open Task Manager, disk, battery and network open their Windows settings, the match opens it on ESPN, your next event opens your calendar, and the GitHub line opens your pull requests.

If the widget can't reach the internet for a while, an amber "Offline · last data 10:45 AM" appears beside the Ask box and the weather says "as of" with the time it was fetched, so old data never looks current. Otherwise the time of the last update is in the refresh button's tooltip and in Settings > Status.

## Install

1. Install **Rainmeter 4.5 or newer** from https://www.rainmeter.net.
2. Put this folder in `Documents\Rainmeter\Skins\`, named `Gl1tchDash`:
   ```powershell
   git clone https://github.com/Givemeboga/Gl1tchDash "$env:USERPROFILE\Documents\Rainmeter\Skins\Gl1tchDash"
   ```
   (or download the ZIP and extract it there).
3. Right-click the Rainmeter tray icon > **Refresh all**, then **Skins > Gl1tchDash > Dash > Dash.ini**.
4. Set your location (see [Settings](#settings)), then right-click the widget > **Restart widget (safe refresh)**.
5. Drag the pill to the top centre of the screen. The panel opens from the pill's centre, outwards and down.

The first data refresh takes a few seconds. Until then you'll see "Loading…".

## Optional add-ons

The widget works without these; each one turns on a section.

| For | Install |
|---|---|
| Ada (status line, Explain, Ask) | [Ollama](https://ollama.com), then a model: `ollama pull qwen3:8b` (the default). `llama3.1:8b` also works; set `OllamaModel` to any name from `ollama list`. |
| Now playing + controls | The [WebNowPlaying plugin](https://github.com/keifufu/WebNowPlaying-Rainmeter/releases) **3.0.0-alpha.4**: copy the x64 DLL to `%APPDATA%\Rainmeter\Plugins\WebNowPlaying.dll` and restart Rainmeter. For music in a browser, also install the **WebNowPlaying** browser extension. |
| Real Windows blur behind the glass theme (`GlassBlur=1`) | The [FrostedGlass plugin](https://github.com/KazukiGames82/RmPlugin-FrostedGlass/releases) (x64 DLL into `%APPDATA%\Rainmeter\Plugins`), and Windows **Transparency effects** turned on. Not needed for the other glass modes. |

Why WebNowPlaying alpha.4: version 2.0.7 stopped working after a Windows update (per its author), and alpha.5 is a debug build that needs Visual Studio's debug runtime.

Without them: music shows "Nothing playing", the top headline has no plain-English tooltip, and Ask/Explain say they can't reach Ollama.

## Settings

The easiest way: open the panel and click the **gear** at the bottom right. It has three tabs:

- **General:** your city (press Enter and it finds the coordinates, e.g. "Paris, France"), your football team (type a club, e.g. "Arsenal": it finds the ESPN team, its league and colours), your GitHub user and calendar link.
- **Display:** theme, 12- or 24-hour clock, °C or °F, how soon the panel closes by itself and how long a focus session lasts.
- **Status:** whether each source last answered (internet, weather, news, match, GitHub, calendar, Ada, now playing, glass background) and when, the size of the data folder, and **Refresh now**.

Changes apply right away and are saved to `Local.inc`. **Done** goes back to the normal view.

Defaults are in `@Resources\Variables.inc`. Put your own values in **`@Resources\Local.inc`**: anything there overrides the defaults, and git ignores the file, so your location never ends up in a commit. Right-click the widget > **Edit settings** opens it. Save, then right-click > **Restart widget (safe refresh)**. Use it instead of Rainmeter's own Refresh skin: with WebNowPlaying, a refresh can crash Rainmeter while a browser has media open, and a restart doesn't.

The file is created on first run. A typical one:

```ini
[Variables]
City=Paris
Lat=48.8566
Lon=2.3522
GitHubUser=yourname
```

| Setting | What it does | Default |
|---|---|---|
| `City`, `Lat`, `Lon` | Weather location ([find coordinates](https://open-meteo.com/en/docs)) | Barcelona |
| `GitHubUser` | Account for the contribution graph | `octocat` |
| `OllamaModel`, `OllamaUrl` | Ada's model and where Ollama runs | `qwen3:8b`, `http://localhost:11434` |
| `ThemeCode` | 0 follow Windows, 1 dark, 2 light, 3 glass. The half-circle button at the bottom right of the panel switches glass ↔ dark and saves it. | 3 |
| `GlassBlur` | Glass theme only: 0 plain tint, 1 Windows blur (FrostedGlass), 2 blurred copy of your wallpaper | 2 |
| `AlbumAccent` | 1 = accent colour follows the album cover | 1 |
| `AutoCollapse`, `AutoCollapseMs` | Close the panel this long after the mouse leaves | 1, 6000 |
| `RefreshSeconds` | How often weather, news, match and GitHub refresh | 900 |
| `FocusMinutes` | Length of a focus session | 25 |
| `CalendarUrl` | Private iCal link of your calendar (Google: Settings > your calendar > Secret address in iCal format; Outlook: Publish calendar > ICS). Put it in `Local.inc`: it gives read access to your calendar. | empty (no events shown) |
| `TeamId`, `TeamName`, `TeamLeague` | Your team: ESPN team id, the name the widget writes, and the ESPN league slug used for the table (the Champions League, Europa League and the country's cup are checked too). Easiest set from Settings > General. | 83, `Barça`, `esp.1` |
| `TeamR1`…`TeamB2` | The club's two colours (match-day glow and chip) | Barça blue and garnet |
| `Clock24`, `TempF` | 1 = 24-hour clock; 1 = °F | 0, 0 |

## How it works

Rainmeter can't call web APIs well, so small PowerShell scripts do the networking and write plain text files that the skin reads.

```
Rainmeter (Dash.ini) ──runs──> Scripts\agent.ps1 ──writes──> data\state.txt, match.txt, rain.txt, kev.txt, gh_*.png
                     ──runs──> Scripts\ask.ps1   ──writes──> data\answer.txt, explain.txt
                     ──runs──> Scripts\live.ps1  ──writes──> data\live.txt
                     ──runs──> Scripts\cover.ps1 ──writes──> data\accent.txt
                     ──runs──> Scripts\glass.ps1 ──writes──> data\glass_*.png
```

| Script | Job |
|---|---|
| `agent.ps1` | Every `RefreshSeconds`: weather ([Open-Meteo](https://open-meteo.com)), news ([The Hacker News](https://thehackernews.com) RSS), fixtures (ESPN), your public GitHub contributions (drawn to a PNG), the status line and `data\health.txt` (for the Status tab). Weather and match sentences come straight from the data; Ollama turns the top headline into one plain sentence (the headline's tooltip), four times a day. If a source is down, the last good value stays. |
| `ask.ps1` | Sends your question, or the top headline for Explain, to Ollama on your PC. Answers are trimmed to fit their box. |
| `live.ps1` | Match day only: from 10 minutes before kick-off until 5 hours after, the widget runs it once a minute for the live score and your team's goal count (for the `GOAL` pop). |
| `team.ps1` | Settings view: finds a club on ESPN across 20 leagues and returns its id, league and colours. |
| `geo.ps1` | Settings view: looks up a city name with [Open-Meteo geocoding](https://open-meteo.com/en/docs/geocoding-api) and returns its coordinates. |
| `cover.ps1` | Finds the cover picture (downloading the thumbnail when the player only gives a web address, as YouTube does) and picks a vivid accent colour from it. |
| `glass.ps1` | `GlassBlur=2` only: blurs the part of your wallpaper behind the widget. |

The scripts use Windows PowerShell 5.1, which comes with Windows. Rainmeter runs them hidden with `-ExecutionPolicy Bypass` for that one call, so your system policy isn't changed. Generated files go to `@Resources\data\`, which git ignores.

## Privacy

- Ada runs entirely on your PC. Keep Ollama on `localhost` (its default), and don't expose port 11434 to your network.
- Your last question is kept in `@Resources\data\ask.ini` until you ask the next one.
- The widget only reads public data: the weather for your coordinates, a news feed, football fixtures and your public GitHub page.

## Troubleshooting

| Problem | Try |
|---|---|
| Blank sections | Right-click > **Refresh data now**, then look in `@Resources\data\state.txt`. Errors show in Rainmeter > **About** > **Log**. |
| "Nothing playing" while music plays | Check WebNowPlaying is listed in Rainmeter > About > **Plugins**, and for a browser, that the extension says "Connected". |
| Ada can't reach Ollama | Run `ollama serve`, and check `ollama list` shows the model named in `OllamaModel`. The first answer after starting can take a minute while the model loads. |
| Glass background out of place | It follows the wallpaper and the widget's position within a few seconds. If it doesn't, right-click > **Restart widget (safe refresh)**. A slideshow or Spotlight wallpaper may show an older picture. |
| Rainmeter uses more CPU than you'd like | The closed pill animates at 8 frames a second (15 while music plays, for the bars), and the weather animation in the open panel plays for 10 seconds after opening, then holds still. That's about 2–6% of one CPU core here. To slow the pill down, raise `FxMs` in `[Variables]` and the `66` in `[MeasureFx]` of `Dash.ini`. |
| Panel goes off the screen edge | Move the pill towards the top centre: the panel grows to both sides of it. |

## License

[MIT](LICENSE): use, change and share it freely; keep the copyright notice.

The bundled fonts are not covered by the MIT license: [Geist and Geist Mono](https://vercel.com/font) by Vercel are under the SIL Open Font License (`@Resources\Fonts\OFL-LICENSE.txt`). Data comes from Open-Meteo, The Hacker News, ESPN and GitHub, under their own terms.
