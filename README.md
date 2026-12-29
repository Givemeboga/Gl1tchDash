# Gl1tchDash

A little desktop widget for Windows I made when I was bored. It's built with [Rainmeter](https://www.rainmeter.net).

It sits at the top of your screen as a tiny pill showing the time and weather. Click it and it pops open into a panel with your day at a glance. No account or API key needed.

<p align="center">
  <img src="docs/open.webp" alt="The pill opens into the panel, then closes again" width="727"><br><br>
  <img src="docs/panel.png" alt="The open panel" width="683">
</p>

## What's inside

- 🕒 Clock and weather, with a warning before it rains (hover the weather for sunrise, UV and air quality)
- 💻 CPU, memory, disk, battery and network (hover to see what's hogging it, your ping and your VPN)
- 🎵 What's playing in Spotify, your browser or any other app, with play/pause/skip (click the progress bar to jump). Scroll over the pill for the PC's volume, or over the music card for that app's own volume
- ⚽ Your football team's next match and league table, with live score, cards, VAR and a match timeline on match day (Barça by default, but any club works)
- 🟩 Your GitHub contribution graph and streak. Click “1 PR · 9 issues” to see what's open. If a build fails, the pill tells you
- 🔐 Security news from four sources (page through them with ‹ ›), plus **Ada**, a local AI that explains stories and answers quick questions. She knows what's on your widget, and you can paste a CVE, an error code or a link for her to explain. Click **Today in 3 lines** for her short version of the day's top stories. If hackers are already using a flaw in something you have installed, the story says so
- 📝 Quick notes: type `note: buy milk` in the Ask box, `notes` to see them. End one with a time (`note: call mum at 18:00`) and the pill reminds you
- 📅 Your next calendar events, and a second clock for another city
- 🍅 A focus timer: click the clock to start one, click again to pause, and watch the beads fade minute by minute. You choose how long the breaks are, and every 4th one is longer
- 🧩 Don't care about football or GitHub? Turn any section off in **Settings > Sections** and the panel shrinks to fit
- 👀 A software watchlist: name the things you use, and a security story about one of them goes to the top
- 🔔 Windows notifications for goals, rain and events, only while another window covers the pill
- 🌙 A real sky behind the clock: sunrise and sunset colours, stars at night, the moon in its true phase and the planets where they are now. Click the moon for tonight's planets, times and what's coming (full moons, eclipses, shooting stars). The pill mentions special nights. All worked out on your PC
- ➖ When an app covers the widget, a thin line marks its place: hover over it and the pill comes up. The line takes a colour when something is waiting. Never over games or full-screen video
- 🎨 Dark, light or glass theme, 12 or 24-hour clock, °C or °F
- 🎮 Game mode: it goes quiet while a game or full-screen video runs, then tells you what you missed

The second clock, watchlist, notifications, pill messages and the line are in **Settings > Extras**.

On battery the animations slow down to save power. On Sunday evening Ada sums up your week; click her line to see it day by day.

There are also a few small surprises: the pill dozes off when you're away, snow falls in December, leaves fall in autumn, and it cheers when your team wins.

## A closer look

**The pill talks.** When something's up, a little chip appears next to the time: a win, rain on the way, a full moon, a note's reminder, game mode, or what you missed while playing. When there are several, they take turns. Don't want some of them? Turn them off in **Settings > Extras**.

<p align="center"><img src="docs/alerts.png" alt="Pill messages: a win, rain in 20 minutes, a supermoon, a note reminder, a failed build, missed alerts" width="490"></p>

**The sky is real.** The colours behind the clock follow the sun, and the moon and planets sit where you'd find them outside. Click the moon to see what's up tonight, when to look and what's coming next.

<p align="center"><img src="docs/sky.png" alt="A starry sky with the moon next to Jupiter behind the clock, and the Tonight's sky card" width="683"></p>

**Ada knows your widget.** Ask her if it'll rain or when the match is, and she answers from what's on screen. Paste a CVE, an error code or a link and she explains it, and the ‹ › arrows bring back your last answers.

<p align="center"><img src="docs/ada.png" alt="Ada explaining a CVE, tagged exploited and installed" width="683"></p>

**Quick notes.** Type `note: water the plants` in the Ask box. Type `notes` to see them, tick them off, or click one to edit it. For a reminder, end the note with a time: `at 18:00`, `on friday at 9:00` or `in 20 minutes`.

<p align="center"><img src="docs/notes.png" alt="Quick notes under the Ask box, two with a reminder" width="683"></p>

**League table.** Click your team's position on the match card to see the table for a few seconds.

<p align="center"><img src="docs/table.png" alt="Mini league table" width="340"></p>

**Point at things.** Hover the stats, weather or match for details, like the programs using the most CPU. Don't like it? Turn **Hover details** off in the settings.

<p align="center"><img src="docs/settings.png" alt="Settings, Display tab" width="683"></p>

## Install

1. Install [Rainmeter](https://www.rainmeter.net).
2. Download `Gl1tchDash_x.y.z.rmskin` from [Releases](https://github.com/Givemeboga/Gl1tchDash/releases) and double-click it, then click **Install**.
3. Click the pill and answer three quick questions: your city, your football team and your GitHub name. Say **No thanks** to football or GitHub and that section stays hidden. You can change it all later with the ⚙️ gear.

That's it. The widget tells you when a new version is out, and installing it keeps your settings and notes.

Did an update to 1.1.0 or older reset your settings? Rainmeter keeps the version it replaced in `Documents\Rainmeter\Skins\@Backup`. Look there for `Gl1tchDash\@Resources\Local.inc` (settings) and `Gl1tchDash\@Resources\data\notes.ini` (notes), copy them to the same place in `Skins\Gl1tchDash`, then restart the widget.

<details>
<summary>Or with git</summary>

```powershell
git clone https://github.com/Givemeboga/Gl1tchDash "$env:USERPROFILE\Documents\Rainmeter\Skins\Gl1tchDash"
```

Then in Rainmeter click **Refresh all** and load **Gl1tchDash > Dash > Dash.ini**. To update, run `git pull` in that folder and restart the widget. To build the installer yourself: `powershell -ExecutionPolicy Bypass -File tools\build-rmskin.ps1 -Version 1.2.0` (it lands in `dist\`).
</details>

## Optional extras

- **Ada:** install [Ollama](https://ollama.com) and run `ollama pull qwen3:8b` (a 5 GB download). Ada runs on your PC; she only goes online to read a link or CVE you paste.
  Without it, the widget works fine and Ada just stays quiet.
- **Calendar:** paste your calendar's private iCal link in **Settings > General**. In Google Calendar it's called *Secret address in iCal format*. The link stays on your PC.
- **Next and previous for web players:** what's playing comes from Windows itself, so no plugin is needed. When an app doesn't offer next and previous (YouTube in Chrome, for example), those buttons skip 10 seconds instead. For real next and previous, add the [WebNowPlaying browser extension](https://github.com/keifufu/WebNowPlaying).

## Good to know

- Your settings live in `@Resources\Local.inc`, which git ignores, so your location never ends up in a commit.
- Made and tested on Windows 11 with one screen. A second screen should work, but I haven't tried it.
- If something looks off, right-click the widget and choose **Restart widget**.

## License

[MIT](LICENSE): do whatever you like with it.

The fonts are [Geist](https://vercel.com/font) by Vercel, under the SIL Open Font License (`@Resources\Fonts\OFL-LICENSE.txt`). Data comes from Open-Meteo, The Hacker News, Krebs on Security, Dark Reading, SANS, CISA, the CVE Program, ESPN and GitHub.
