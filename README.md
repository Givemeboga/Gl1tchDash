# Gl1tchDash

A minimal desktop widget for Windows (Rainmeter). It rests as a small pill showing the time, the weather and what's playing. Click it and it grows into a panel with:

- clock, weather, and a one-line summary of your day written by Ada (your local Ollama model)
- CPU, memory, disk, battery and network
- now playing (Spotify, browser players), with controls
- Barça's next match, recent form and last result
- your GitHub contribution graph (last 24 weeks)
- security news from The Hacker News, with **Explain with Ada**
- an **Ask Ada** box for quick questions

Click the clock area to close it. It also closes by itself a few seconds after your mouse leaves.

## Install

1. Install **Rainmeter 4.5 or newer**: https://www.rainmeter.net
2. Copy the `Gl1tchDash` folder into `Documents\Rainmeter\Skins\`.
3. Right-click the Rainmeter tray icon, choose **Refresh all**, then **Skins > Gl1tchDash > Dash > Dash.ini**.
4. Drag the pill where you want it. Its centre stays put and the panel grows out evenly to both sides and down, so it looks best at the top centre of the screen.

The first data refresh takes a few seconds; until then you'll see "Loading…".

## Optional add-ons

| Feature | What to install |
|---|---|
| Now playing + controls | **WebNowPlaying** Rainmeter plugin from https://github.com/keifufu/WebNowPlaying-Rainmeter/releases. On current Windows 11 use **3.0.0-alpha.4**: 2.0.7 no longer works after a Windows update (per the author), and 3.0.0-alpha.5 is a debug build that needs Visual Studio's debug runtime. Desktop apps that show in the Windows media controls (Spotify etc.) work without anything else; music in a browser also needs the **WebNowPlaying** browser extension. |
| Real Windows blur for the glass theme (`GlassBlur=1`) | **FrostedGlass** plugin 1.1.8+ (https://github.com/KazukiGames82/FrostedGlass/releases), and Windows "Transparency effects" working. Not needed for `GlassBlur=0` or `2`. |
| Ada (morning line, Explain, Ask) | **Ollama** running locally, plus a model, e.g. `ollama pull qwen3:8b` (the default; `llama3.1:8b` also works). Set `OllamaModel` in Variables.inc to a name from `ollama list`. |

Without them the widget still works: the music section says "Nothing playing", glass falls back to a translucent panel, and Ada falls back to a plain summary or a short "can't reach Ollama" message.

## Settings

Defaults live in `@Resources\Variables.inc`. Put your own values in `@Resources\Local.inc`: anything there overrides the defaults, and git ignores the file, so your location never ends up in the repo. Right-click the widget > **Edit settings** opens it; save, then right-click > **Refresh skin**. The file is created on first run if missing, for example:

```ini
[Variables]
City=Paris
Lat=48.8566
Lon=2.3522
GitHubUser=yourname
```

| Setting | Meaning |
|---|---|
| `City`, `Lat`, `Lon` | Weather location (Open-Meteo, no key needed) |
| `GitHubUser` | Account for the contribution graph |
| `TeamId` | ESPN team id (83 = FC Barcelona) |
| `OllamaModel`, `OllamaUrl` | Which local model Ada uses |
| `ThemeCode` | 0 follow Windows, 1 dark, 2 light, 3 glass. The half-circle button next to refresh (bottom right of the open panel) switches between glass and black and saves it in Local.inc. |
| `GlassBlur` | Glass theme only: 0 plain translucent tint, 1 Windows blur (FrostedGlass), 2 blurred copy of your wallpaper |
| `AlbumAccent` | 1 = accent colour follows the album cover |
| `AutoCollapse`, `AutoCollapseMs` | Auto-close after the mouse leaves |
| `RefreshSeconds` | How often weather, news, match and GitHub refresh |

## How it works

```
Rainmeter (Dash.ini)  --runs-->  Scripts\agent.ps1  --writes-->  data\state.txt  --read by-->  Rainmeter
                      --runs-->  Scripts\ask.ps1    --writes-->  data\answer.txt / explain.txt
                      --runs-->  Scripts\cover.ps1  --writes-->  data\accent.txt
                      --runs-->  Scripts\glass.ps1  --writes-->  data\glass_*.png
                      --runs-->  Scripts\live.ps1   --writes-->  data\live.txt
```

- `agent.ps1` fetches Open-Meteo, The Hacker News RSS, ESPN fixtures and your public GitHub contributions page, draws the contribution graph to a PNG, and writes the status line: weather and match from the data, plus one plain sentence about the top security story from Ollama (refreshed four times a day). If a source is down it keeps the last good value.
- `ask.ps1` sends your question (or the top headline) to Ollama on `localhost` only. Answers are kept short enough to fit their box; Explain asks the model for two parts (what is happening, what to do).
- `cover.ps1` picks a vivid colour from the album cover.
- `live.ps1` gets the live score on match day. From 10 minutes before kick-off until 5 hours after, the widget runs it once a minute; the match card then shows Live / Half time / Full time with the score and minute, and the closed pill shows a score chip (e.g. `BAR 2–1 RSO · 67'`). The rest of the time it doesn't run.
- `glass.ps1` (only with `GlassBlur=2`) blurs the part of your wallpaper behind the widget; the skin shows it inside the panel shape. It reruns on refresh and with each data refresh, so after changing the wallpaper or moving the widget, right-click > Refresh skin to update it straight away. It reads a picture wallpaper only: with a slideshow or Spotlight it may show an older picture.

The scripts are plain PowerShell (built into Windows); Rainmeter runs them hidden with `-ExecutionPolicy Bypass` for that one call only, so your system policy isn't changed.

## Privacy & security notes

- Ada runs entirely on your machine. Keep Ollama bound to `localhost` (the default); don't expose port 11434 on your network.
- Questions you type are stored in `data\ask.ini` until the next question.
- No accounts or API keys are used anywhere.

## Troubleshooting

- **Blank sections:** right-click > **Refresh data now**, then check `@Resources\data\state.txt`.
- **Nothing playing:** check the WebNowPlaying plugin is installed (Rainmeter > About > Plugins) and the browser extension shows "Connected".
- **Ada says it can't reach Ollama:** run `ollama serve`, and `ollama list` to confirm the model name matches `OllamaModel`.
- **Panel opens off-screen:** drag the pill further from the screen edge, or into the top-right corner.

Fonts: Geist and Geist Mono (SIL Open Font License, see `@Resources\Fonts\OFL-LICENSE.txt`).
