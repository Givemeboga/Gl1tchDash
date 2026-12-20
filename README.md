# Gl1tchDash

A little desktop widget for Windows I made when I was bored. It's built with [Rainmeter](https://www.rainmeter.net).

It sits at the top of your screen as a tiny pill showing the time and weather. Click it and it pops open into a panel with your day at a glance.

<p align="center">
  <img src="docs/pill.png" alt="The closed pill" width="180"><br><br>
  <img src="docs/panel.png" alt="The open panel" width="683">
</p>

## What's inside

- 🕒 Clock, weather and a rain forecast that warns you before it starts
- 💻 CPU, memory, disk, battery and network (hover to see what's hogging it)
- 🎵 What's playing, with play/pause/skip
- ⚽ Your football team's next match and league table, with live score, cards, VAR and a match timeline on match day (Barça by default, but any club works)
- 🟩 Your GitHub contribution graph and streak
- 🔐 Security news, plus **Ada**, a local AI that explains stories and answers quick questions. She knows what's on your widget, and you can paste a CVE, an error code or a link for her to explain
- 📝 Quick notes: type `note: buy milk` in the Ask box, `notes` to see them
- 📅 Your next calendar events
- 🍅 A focus timer: click the clock to start one
- 🎮 Game mode: it goes quiet while a game or full-screen video runs, then tells you what you missed

There are also a few small surprises: the pill dozes off when you're away, snow falls in December, leaves fall in autumn, and it cheers when your team wins.

## Install

1. Install [Rainmeter](https://www.rainmeter.net).
2. Clone this into your Rainmeter skins folder:
   ```powershell
   git clone https://github.com/Givemeboga/Gl1tchDash "$env:USERPROFILE\Documents\Rainmeter\Skins\Gl1tchDash"
   ```
3. In Rainmeter, click **Refresh all**, then load **Gl1tchDash > Dash > Dash.ini**.
4. Open the panel, click the ⚙️ gear and set your city, team and GitHub name.

That's it.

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
