# Gl1tchDash

Rainmeter desktop widget for Windows. A collapsed pill that opens (ActionTimer animation) into a two-column panel: clock, weather, system stats, now playing, Barça next match, GitHub contribution graph, security news, Ask Ada box. README.md is the user-facing doc.

## Layout

- `Dash/Dash.ini`: the skin. **UTF-16 LE with BOM.** Uses DynamicVariables everywhere.
- `@Resources/Variables.inc`: user settings (City/Lat/Lon, GitHubUser, TeamId, OllamaModel, OllamaUrl, ThemeCode 0=auto/1=dark/2=light/3=glass, AlbumAccent, AutoCollapse, RefreshSeconds). **UTF-16 LE with BOM.**
- `@Resources/Scripts/*.ps1`: do all networking, because Rainmeter can't call web APIs well. Started by RunCommand measures in Dash.ini (`MeasureAgent`, `MeasureAskRun`, `MeasureExplainRun`, `MeasureCoverRun`); Dash.ini reads their output with WebParser `file://` measures.
  - `agent.ps1`: Open-Meteo, The Hacker News RSS, ESPN fixtures, GitHub contributions (draws `data/gh_<timestamp>.png`), status line (cached per part of day in `data/morning.txt`). Writes `data/state.txt` as key=value lines in a fixed order that must match the RegExp in `[MeasureState]`. Runs every `RefreshSeconds`.
  - `ask.ps1 -Mode ask|explain`: Ollama `/api/generate`. Ask reads `Q` from `data/ask.ini` (written by the InputText plugin's `!WriteKeyValue`, UTF-16) and writes `data/answer.txt`. Explain uses `n1_title` from state.txt and writes `data/explain.txt`.
  - `cover.ps1`: accent colour from the album cover path in `data/cover.ini`, writes `data/accent.txt` (`dark=r,g,b` / `light=r,g,b`).
  - `glass.ps1 -Enabled -CenterX -Top -ScreenW -ScreenH -Width -Height`: for `GlassBlur=2`, crops the wallpaper area behind the widget (760×720, centred, from the top), blurs it, writes `data/glass_<time>.png` + `data/glass.txt` (`file=`, `sig=`). Skips the work when the sig (wallpaper, mtime, style, screen, position, size) is unchanged. Started by `MeasureGlassRun` (from `MeasureGlassMode` on refresh, and after every `MeasureAgent` run).
  - `live.ps1 -DataDir -TeamId [-EventId -League]`: ESPN `soccer/<league>/summary?event=<id>`, writes `data/live.txt` (state=pre|in|half|post|none, label, title, when, pill). Keeps the last file on a network error. `-EventId/-League` override match.txt for testing.
- `@Resources/data/`: generated files only (git-ignored).

## Git

- Repo: https://github.com/Givemeboga/Gl1tchDash (**private**: Variables.inc has the user's city and coordinates; replace them before making it public). Branch `main`, created 2026-12-18.
- `.gitattributes`: `* -text` (no line-ending conversion); Dash.ini and Variables.inc use `working-tree-encoding=UTF-16LE-BOM eol=crlf`, so git stores them as UTF-8 text (readable diffs) and checks them out as UTF-16 LE with BOM. A fresh clone was verified byte-identical for all files.
- Keep line endings clean when editing the UTF-16 files: write CRLF only. Stray `CR CR LF` (91 lines, from a generator) and a lone LF were cleaned up before the first push.
- Commits: author Givemeboga, no AI attribution (user rule). Commit or push only when the user asks.

## Rules and gotchas

- Not a git repo before 2026-12-18; now it is (see Git).
- `.ps1` files must be **UTF-8 with BOM** and work on Windows PowerShell 5.1. Without the BOM, 5.1 reads `°`, `ç`, `·`, `–` as ANSI and state.txt fills with mojibake (`18Â°`, `BarÃ§a`). Some editors drop the BOM on save, so check after editing.
- `$home` is a reserved variable in PowerShell; don't use it.
- Edit Dash.ini and Variables.inc so they stay UTF-16 LE. After any change, the user right-clicks the widget > Refresh skin.
- **Never use a regex Substitute that can match empty text** (`"^0?$"`, `"^$"`, `".*"`) with `RegExpSubstitute=1`: Rainmeter loops forever and freezes (happened 2026-12-18; Rainmeter had to be force-closed). Plain-mode `"":"x"` is safe.
- Restart Rainmeter from the user's terminal (run_in_terminal), not from this app's shell: a Rainmeter started here would write its settings into the app's private %APPDATA% copy.
- Rainmeter section names are case-insensitive: a measure must not share a name with a meter style (`[SIcon]` vs `[sIcon]` broke the weather icon).
- Don't change the visual design without asking. No AI attribution in files or commits.
- Test scripts the way Rainmeter runs them: `powershell -NoProfile -ExecutionPolicy Bypass -File @Resources/Scripts/agent.ps1 -DataDir @Resources/data` (Windows PowerShell 5.1, not pwsh).
- Rainmeter file logging is off (`Logging=0` in `%APPDATA%\Rainmeter\Rainmeter.ini`); read errors in Rainmeter > About > Log.

## Status (2026-12-18)

Works: layout, weather, Barça match/form, news, GitHub graph, Ollama morning line, Explain with Ada, Ask Ada (scripts tested from the command line).

Fixed this session:
- `OllamaModel` was `llama3.2:3b`, which isn't installed. Now `qwen3:8b` since 2026-12-19 (installed: `llama3.1:8b`, `qwen3:8b`). Script defaults match.
- Added the missing UTF-8 BOM to all three .ps1 files (state.txt had mojibake).
- Ollama timeouts raised (agent 150 s, ask 170 s): a cold model load takes about 80 s on this laptop, warm replies about 2 s.
- Morning prompt now speaks to "you" and includes the current time.
- ask.ps1 reports a timeout separately from "can't reach Ollama".
- Dash.ini: measure `[SIcon]` renamed to `[SWeatherIcon]` (it collided with style `[sIcon]`); `MeasureWNPCover` maps `0` to empty (no player meant `Dash\0.png` errors).
- agent.ps1 keeps the previous `gh_*.png` for one more run, so the meter never points at a deleted file.
- `[SGhFile]` falls back to `..\Icons\blank.png` (1×1 transparent) instead of the missing `none.png`.
- `MeasureAccent` starts `Disabled=1`; `MeasureCoverRun`'s FinishAction enables it, so it isn't read before cover.ps1 has written `data/accent.txt`.

- Ask Ada never worked in the widget: `!WriteKeyValue` can't create files, and `data/ask.ini` / `data/cover.ini` never existed (log: `!WriteKeyValue: File not found`). agent.ps1 now creates both (UTF-16 LE, empty key) when missing.
- Open/close animation reworked to feel like the iPhone Dynamic Island (`[MeasureTimer]`): damped-spring frames with ~5% overshoot, width leads height, a 2-frame "press" squeeze before opening, panel content fades in while the shape settles, close over-squeezes the pill ~3% then settles before the pill content fades in. ActionList4 springs the height when an Ask answer grows the panel (624 → 680); `PrevH` holds the height it grows from. Frames were generated from a spring equation (parameters are in the comment above `ActionList1`); to retune, regenerate all frames rather than hand-editing a few. Backup of the pre-island file: not kept in the project.
- The panel grows from the centre of the shape: `[MeasureAnchor]` (Calc, `Round(#BoxW#/2)`) runs `!SetAnchor` via OnChangeAction, so the anchor is always the horizontal centre of the drawn box; every frame that changes BoxW, and `MeasurePillW`, call `!UpdateMeasure MeasureAnchor`. `!SetAnchor` writes Rainmeter.ini, which is why it only fires on change. Widget placed at top centre (WindowX = 853 on the 1707-wide screen).
- Why not `!SetAnchor 50%`: Rainmeter counts hidden meters' X/Y when sizing the window, so the closed skin is a mostly transparent 646×657 box (MeterRefresh X=646, MeterAnswerFoot Y=657) with the pill at its top-left. Percent anchors apply to that box, not to the pill. Note `!Move` sets the window's top-left, not the anchor.

- Theme set to glass (`ThemeCode=3`, user's choice).
- FrostedGlass 1.2.0 installed (user approved): only the x64 `FrostedGlass.dll` from `FrostedGlass.Plugin_1.2.0.rmskin` (github.com/KazukiGames82/RmPlugin-FrostedGlass, SHA-256 F0D7EE64…08C5A, not code-signed) copied to `%APPDATA%\Rainmeter\Plugins`. The copy was run in the user's own terminal, because files this app writes under %APPDATA% are only visible to the app. Glass theme uses `Type Blur` + `Corner=Round` (Acrylic renders opaque on never-focused widget windows).
- The plugin blurs the whole skin window, so the window must match the drawn shape. Hidden meters still count their X/Y toward the window size, so every Panel/Explain/H2 meter's X/Y is multiplied by `#Lay#` (1 from reveal until Close0) and Answer meters by `#AnsOn#` (1 after the answer height has grown). `MeterChipText` is hidden when there's no chip. Measured: 170×53 closed, 683×625 open, centre fixed at x=853. When adding a panel meter, wrap its X/Y the same way or the window (and blur) grows.
- Blur is behind a setting, `GlassBlur` in Variables.inc (0 = own translucent tint, 1 = FrostedGlass `Blur`, 2 = blurred wallpaper copy), chosen with `[#GlassType[#GlassBlur]]` (GlassType2=None); set to 2. `MeasureFrosted` has `Backdrop=22,22,30,40` + `BorderColor=backdrop`; without a Backdrop the plugin's tint is opaque.
- On 2026-12-18 Windows drew no transparency at all on this laptop: the taskbar was flat too, and the blur came out as flat #202020. That was with EnableTransparency=1 (checked in the user's own terminal), on AC, Energy Saver off (GetSystemPowerStatus), RTX 5070 Laptop GPU. Toggling Transparency effects off/on did not help: with GlassBlur=1 the panel, taskbar and Start menu all stayed flat (the user confirmed this by eye). So it's a Windows/system issue, not the skin. GlassBlur set back to 0. Untried: sign out or restart, and checking whether Lenovo Vantage/LegionSpace power modes force transparency off. DWM rounds the blur at ~8 px, not the shape's 24–26 px.

After a refresh (18:02), the About > Log shows no Gl1tchDash errors except the two missing plugins below.

Left to do / not verified:
- WebNowPlaying **3.0.0-alpha.4** installed 2026-12-18 (user asked): x64 DLL `WebNowPlaying-3.0.0-alpha.4-x64.dll` (SHA-256 C3D436AB…6C94B, not code-signed) copied to `%APPDATA%\Rainmeter\Plugins\WebNowPlaying.dll` in the user's terminal; Rainmeter loads it (module list) and the log no longer shows error 126. Not alpha.5: its DLL imports MSVCP140D/VCRUNTIME140D/ucrtbased (debug CRT, not on this PC). Not 2.0.7: .NET plugin the author says broke after KB5048292. Skin options used (Title/Artist/Cover/Duration/Position/Progress/State/Player, bangs PlayPause/Next/Previous) all exist in v3. Verified 2026-12-18 with YouTube in Chrome: title, channel, thumbnail, time, progress and play/pause work; cover.ps1 picked an accent from the thumbnail (`%LOCALAPPDATA%\Temp\libwnp-cover-0.png`); log clean. The player shows as "Chrome" (it comes through the Windows media session, desktop players). To check what Windows reports, query GlobalSystemMediaTransportControlsSessionManager (WinRT) from PowerShell 5.1. Next/Previous did nothing until the WebNowPlaying Chrome extension was installed (user installed it, Default profile; it connects to the plugin on 127.0.0.1:8974): before that Chrome reported IsNextEnabled/IsPreviousEnabled = False for the video. With the extension, next and previous both verified in the widget. WNP v3 returns "0" (and Player "default") when there is no player, not an empty string, so the WNP measures use `RegExpSubstitute=1` with `"^0$"` / `"^(0|default)$"` (title -> "Nothing playing", player -> "Media", artist -> "", position/duration -> "0:00"). Verified during a track change.
- `GlassBlur=2` (now the setting, user asked for another way to blur): a blurred copy of the wallpaper, no Windows transparency needed. Verified on screen 2026-12-18: aligned with the wallpaper (closed, mid-animation, open), rounded corners correct, log clean.
  - `[MeterGlassMask]` (Shape, same rect as MeterBg) is a Container; `[MeterGlassImg]` sits in it with `ImageCrop=(GlassW/2-BoxW/2),0,BoxW+1,BoxH+1`, so the meter is never larger than the shape (window size unchanged) and the blur stays fixed on screen while the shape morphs. Every `[!UpdateMeter MeterBg]` in the frames is preceded by `[!UpdateMeterGroup Glass]`.
  - Image path comes from variable `GlassFile` (default `..\Icons\blank.png`), set by `[MeasureGlassFile]` (WebParser, starts disabled) after glass.ps1 finishes.
  - Wallpaper source: `BackgroundHistoryPath0` in `HKCU\...\Explorer\Wallpapers` first. `TranscodedWallpaper` was stale on this laptop (an old Legion picture, not the ships wallpaper on screen).
  - The FrostedGlass `Corner=Round` option draws a black ~8 px-rounded frame around the shape whenever Windows transparency isn't drawn, so Corner is set per mode: `GlassCorner0/1/2` = None/Round/None; dark and light themes set None.
  - Not handled: moving the widget or changing the wallpaper updates the image only at the next refresh/data refresh; multi-monitor or a monitor other than primary is untested.
- Ada text reworked (user asked for better wording):
  - 2026-12-19, second pass (user said the text was "weird and incoherent"): llama3.1:8b mixed up the facts (said the match was over, invented a Chrome zero-day from the prompt's example, stated the clock time in a line cached for hours). Compared prompts and models on the same facts: `qwen3:8b` with `think=false` was clearly cleaner, so `OllamaModel=qwen3:8b`. Both scripts send `think=false` for thinking models (qwen3, deepseek-r1, gpt-oss, magistral) and strip any `<think>` block. Cold load ~37 s, warm ~1 s.
  - agent.ps1 status line: the script writes the weather sentence ("Cloudy and 13°, up to 22° later" before 15:00 / "dropping to 11° tonight" after 17:00) and the match sentence ("Barça play Real Sociedad today at 9:00 PM"; "tonight" when it's after noon and kick-off is 18:00+). The model only rewrites the security headline into one plain sentence (glossary in the prompt, under 16 words, dropped if over 130 chars). Cached per part of day, key `<date> <part>|ollama4|`, and only when the model answered, so a cold Ollama is retried next refresh.
  - ask.ps1 Ask: answer first, about 200 chars, today's date in the system prompt. A trailing "Run ..." command is removed unless the question asks how to do something (keyword check), because both models add commands to "what is" questions. Explain: `format=json` with `what` and `do`; each part is trimmed on its own by `Fit`, which cuts before a clause ("that", "via", a comma, ...) so the "do" sentence always fits and nothing ends mid-phrase. Glossary in the prompt (the model invented a meaning for ClickFix). `$maxLen` 220 ask / 200 explain; boxes are 636×36 and 273×62.
- Glass tint raised from alpha 120 to 170 (`Bg` in the theme's IfTrueAction3) for readability over the blurred wallpaper (user asked).
- `[MeterThemeToggle]` (icon `Icons/theme.png`, x=624 left of refresh) toggles ThemeCode 3 <-> 1 live: `!SetVariable` + `!WriteKeyValue` into Variables.inc (stays UTF-16), then updates MeasureLightReg (now `DynamicVariables=1`) and MeasureGlassMode. No refresh, panel stays open. Verified both ways on screen.
- Live score (user asked, 2026-12-19): agent.ps1 tags schedule events with their league (`_lg`), keeps the next match until 5 h after kick-off (was 2 h), and writes `data/match.txt` (id, league, kick = local seconds since 1601, the scale of a Rainmeter Time measure). Dash.ini: `MeasureMatchKick` (WebParser, enabled by MeasureAgent's FinishAction) -> `MeasureLiveWindow` (Calc vs `MeasureNow`, kick-10 min .. kick+5 h) enables `MeasureLiveTick` (UpdateDivider=60) which runs `MeasureLiveRun` (live.ps1). `MeasureLiveState` IfMatch `^(in|half|post)$` switches MeterMatchLabel/Title/When to the live child measures, sets `LiveOn=1` and `MatchLabelColor=Crit` (label uses `FontColor=[#[#MatchLabelColor]]`); IfNotMatch / window end restore them. Pill chip state 4 (live score, highest priority, `#Crit#`). Verified 2026-12-19 with a finished match (Espanyol 1-1 Celta, via a test match.txt), a pretend in-play file (card + pill chip), and the reset back to the normal card. Not yet seen during a real live match (Barça vs Real Sociedad, 19 Dec 21:00).
- Windows blur (`GlassBlur=1`): not working, because Windows isn't drawing any transparency (see above). Retry once the Start menu looks frosted.
- Ask Ada clicked through in the widget 2026-12-19: works. Bug fixed then: the answer drew below the panel because ActionTimer actions use the variable values from the measure's last update (once a second), so ActionList4 saw the old PanelH (624) right after Command1 set 680. Command1 now does `[!UpdateMeasure MeasureTimer]` before `Execute 4`. Do the same whenever a bang sets a variable and starts an ActionTimer list in the same action.
- Explain not yet clicked through in the widget itself (script works standalone).
- Auto-collapse: not verified.
