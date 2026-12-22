# Gl1tchDash

A little desktop widget for Windows I made when I was bored. It's built with [Rainmeter](https://www.rainmeter.net).

It sits at the top of your screen as a tiny pill showing the time and weather. Click it and it pops open into a panel with your day at a glance.

<p align="center">
  <img src="docs/pill.png" alt="The closed pill" width="258"><br><br>
  <img src="docs/panel.png" alt="The open panel" width="683">
</p>

## What's inside

- 🕒 Clock, weather and a rain forecast that warns you before it starts
- 💻 CPU, memory, disk, battery and network (hover to see what's hogging it, your ping and your VPN)
- 🎵 What's playing, with play/pause/skip (click the progress bar to jump). Scroll over the pill to change the volume
- ⚽ Your football team's next match and league table, with live score, cards, VAR and a match timeline on match day (Barça by default, but any club works)
- 🟩 Your GitHub contribution graph and streak
- 🔐 Security news, plus **Ada**, a local AI that explains stories and answers quick questions. She knows what's on your widget, and you can paste a CVE, an error code or a link for her to explain. Click **Today in 3 lines** for her short version of the day's top stories
- 📝 Quick notes: type `note: buy milk` in the Ask box, `notes` to see them
- 📅 Your next calendar events, and a second clock for another city
- 🍅 A focus timer: click the clock to start one, then watch the beads fade minute by minute. After the break, one click starts the next one
- 🧩 Don't care about football or GitHub? Turn any section off in **Settings > Sections** and the panel shrinks to fit
- 👀 A software watchlist: name the things you use, and a security story about one of them goes to the top
- 🔔 Windows notifications for goals, rain and events, only while another window covers the pill
- 🎮 Game mode: it goes quiet while a game or full-screen video runs, then tells you what you missed

The second clock, watchlist and notifications are in **Settings > Extras**.

On battery the animations slow down to save power. On Sunday evening Ada sums up your week; click her line to see it day by day.

There are also a few small surprises: the pill dozes off when you're away, snow falls in December, leaves fall in autumn, and it cheers when your team wins.

## A closer look

**The pill talks.** When something's up, a little chip appears next to the time: a win, rain on the way, game mode, or what you missed while playing.

<p align="center"><img src="docs/alerts.png" alt="Pill alerts: a win, rain in 20 minutes, game mode, missed alerts" width="460"></p>

**Ada knows your widget.** Ask her if it'll rain or when the match is, and she answers from what's on screen. Paste a CVE, an error code or a link and she explains it, and the ‹ › arrows bring back your last answers.

<p align="center"><img src="docs/ada.png" alt="Ada explaining a CVE, tagged exploited and installed" width="683"></p>

**Quick notes.** Type `note: water the plants` in the Ask box. Type `notes` to see them and tick them off.

<p align="center"><img src="docs/notes.png" alt="Quick notes under the Ask box" width="683"></p>

**League table.** Click your team's position on the match card to see the table for a few seconds.

<p align="center"><img src="docs/table.png" alt="Mini league table" width="340"></p>

**Point at things.** Hover the stats, weather or match for details, like the programs using the most CPU. Don't like it? Turn **Hover details** off in the settings.

<p align="center"><img src="docs/settings.png" alt="Settings, Display tab" width="683"></p>

## Install

1. Install [Rainmeter](https://www.rainmeter.net).
2. Download `Gl1tchDash_x.y.z.rmskin` from [Releases](https://github.com/Givemeboga/Gl1tchDash/releases) and double-click it, then click **Install**.
3. Open the panel, click the ⚙️ gear and set your city, team and GitHub name.

That's it. The widget tells you when a new version is out, and installing it keeps your settings.

<details>
<summary>Or with git</summary>

```powershell
git clone https://github.com/Givemeboga/Gl1tchDash "$env:USERPROFILE\Documents\Rainmeter\Skins\Gl1tchDash"
```

Then in Rainmeter click **Refresh all** and load **Gl1tchDash > Dash > Dash.ini**. To build the installer yourself: `powershell -ExecutionPolicy Bypass -File tools\build-rmskin.ps1 -Version 1.0.0` (it lands in `dist\`).
</details>

## Optional extras

- **Ada:** install [Ollama](https://ollama.com) and run `ollama pull qwen3:8b`. Ada runs on your PC; she only goes online to read a link or CVE you paste.
- **Now playing:** install the [WebNowPlaying plugin](https://github.com/keifufu/WebNowPlaying-Rainmeter/releases) **3.0.0-alpha.4**. Copy the x64 DLL to `%APPDATA%\Rainmeter\Plugins\WebNowPlaying.dll`. For browser music, also add its browser extension.

Without them, the widget works fine and those parts just stay quiet.

## Good to know

- Your settings live in `@Resources\Local.inc`, which git ignores, so your location never ends up in a commit.
- If something looks off, right-click the widget and choose **Restart widget**.

## License

[MIT](LICENSE): do whatever you like with it.

The fonts are [Geist](https://vercel.com/font) by Vercel, under the SIL Open Font License (`@Resources\Fonts\OFL-LICENSE.txt`). Data comes from Open-Meteo, The Hacker News, ESPN and GitHub.
