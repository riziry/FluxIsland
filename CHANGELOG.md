# Changelog

All notable changes to Flux Island (called *Dynamic Island for Windows* up to 2.5.0) are listed here, newest first.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

Downloads for every version are on the [Releases page](https://github.com/riziry/FluxIsland/releases). Installed copies update themselves from Settings → About.

## [Unreleased]

### Added

- **More than one screen.** Settings → Size & position → *Screen* puts the island where you want it:
  - **A screen of your choice**, by name. While it isn't connected (a laptop away from its dock), the island waits on the main screen and goes back when the screen returns.
  - **Where the pointer is**: it moves to the screen you point at, a moment after you get there.
  - **Where you're working**: it moves to the screen of the window in front.
  - **It travels:** the island rises into the top edge, and drops onto the new screen with a little bounce. It's the new `screen` animation (Settings → Animation → What moves, or `animations { screen = … }`; calm motion makes it a fade).
  - It never moves while it's open, and works across screens with different scaling. Settings opens on the island's screen. Config: `island:monitor = primary | mouse | active | 2 | <part of a name>`.
- **Typing in plain words, smarter.** The calendar, the launcher's `schedule`, to-dos and timers understand more:
  - **Dates:** `in an hour`, `in half an hour`, `in two weeks`, `in 2 months`, `next month`, `next year`, `this friday`, `this weekend`, `day after tomorrow`, `the 15th`, `25th of december`, `end of the month`, `at noon`, `tonight at 8` (20:00); in Indonesian `dalam setengah jam`, `sejam lagi`, `bulan depan`, `akhir bulan`, `tanggal 15`.
  - **Repeats:** `every other monday`, `biweekly`, `every morning` (daily at 9), `setiap malam`.
  - **To-dos repeat:** `water plants every monday` comes back on its next day each time you tick it off, and its row says how often. The add field says when a task will be due as you type it.
  - **Timers in words:** the Timer page has a field above the quick starts: `tea 4 min`, `half an hour`, `25`, `until 5pm`, `masak mie sejam`. It says how it reads what you type, Enter starts it, and a name (`tea`) shows on the ring and in the note when it ends. The launcher takes `five minutes`, and after the word *timer* a name or an end (`timer 10 min pasta`, `timer until 5pm`); so does `--ipc timer tea 4 min`.
- **Copied pictures in the clipboard history.** Screenshots and pictures you copy join the Shelf's Clipboard tab (up to 12, in memory only). Click one to copy it again, drag it out as a .png, or pin it to the Shelf. A browser's *Copy image* keeps the picture, not its link, and a picture an app marks private isn't kept. Off: Settings → Timer, To-do, Calendar & Shelf, or `shelf:clip_images = false`.
- **Calm motion.** Settings → Animation → *Comfort*, or `animation:calm = true`: nothing bounces, flashes or shakes, pages fade instead of sliding, and the extras (confetti, the light show) stay off. It only ever turns animations down.
  - **Windows' Animation effects switch** (Accessibility → Visual effects) is followed: while it's off the island moves calmly, or not at all, as you choose (`animation:follow_windows = no | calm | off`; calm by default).
- **Screen readers.** Narrator, NVDA and JAWS read each note and notification aloud as it comes (not volume or brightness; `events:announce`). Settings' switches, sliders, menus and buttons are named after their rows, the page dock reads as tabs, and Home's caffeine and Do not disturb chips say what they are.
- **Saving power.** While Windows' energy saver is on, the island pauses the sound bars (and the audio capture behind them), turns off the blurred artwork, the album glow and the turning record, and calms its motion. Settings → Advanced → *Saving power* chooses when (never, with energy saver, on battery, always), has a switch for each of the three, and says when and why it's saving. Config: the new `power` section.
- **Do not disturb follows Windows'.** While Windows' own Do not disturb (Focus assist on Windows 10, or a focus session) is on, the island holds notifications too, with the same summary when it goes off. Settings → Notifications → *Follow Windows' Do not disturb* (`notifications:follow_windows`).
  - **A shortcut for it:** `Ctrl+Alt+Q` (Settings → Shortcuts), and `--ipc dnd [on|off]`.
- **Every shortcut on one page.** `?` or `F1` in the open island, *Keyboard shortcuts* in the island's menu, a shortcut of its own (none by default) or `--ipc shortcuts`: the global shortcuts as they're set now, the keys inside the island, the mouse, and the games' keys.
  - **Keys after a hover:** a hover never gives the island the keyboard (pressing a button on it doesn't either, so a song played never steals your typing). Click an empty spot on the open island and its keys (← →, 1–8, Space, Esc, `?`, F1) work.
- **What's new after an update.** The first start of a newer version puts a note on the island that opens Settings → About, which now lists what changed in this version (from this changelog). Off: the switch beside it, or `general:whats_new = false`.

### Changed

- **The Timer page, tidied.**
  - **Typing a timer** has a proper field with a pencil, under the Timer / Focus switch. While you type it says how it reads it ("4 min · tea ↵"), or "not a time yet".
  - **Quick starts** sit on one row. More than fit scroll sideways (wheel or drag), with a soft edge where the row goes on, and the picked one scrolls into view.
  - **A line under them** says the ring itself can be dragged or scrolled.
  - **Focus settings** no longer have their captions running into their numbers.
  - **A named countdown** says its name in the status pill ("● Tea", "Tea · paused") and on the timer bubble beside the closed island ("Tea ends 15:07").
- **The easter egg is now a light show.** Find it and the island runs about 10 seconds of concert lighting, with seven beams on dimmers hanging from under it:
  - **Warm-up:** the lamps sputter on one by one.
  - **Sweep:** warm white beams fan out and wave, the dimmers chasing and flickering.
  - **Storm:** the sky over your desktop goes dark blue, and lightning strikes out of the island with a flash and a jolt.
  - **Drop:** cool white and your theme's accent, with strobe hits on the beat and a mirror ball's glints.
  - **Finale:** every beam meets on one spot for one big flash and a confetti cannon. Then a blackout, with one last flicker.
  - A light runs around the island's rim, and the island's glow and bounce follow the rig. The color stays to one or two stage tones at a time.
  - While a song is playing the show follows its kick drum, otherwise it keeps its own beat.
  - The rig never flashes more than three times in any second, the usual limit for people sensitive to flashing light.
  - It's the new `lightshow` animation: `animations { lightshow = on, <pace>, , <brightness>% }` changes its speed and brightness, and `lightshow = off` brings back plain confetti.

### Fixed

- **A data file that can't be read is kept, not overwritten.** If `todos.json`, `settings.json`, `schedule.json`, `notifications.json`, `ai-chat.json` or an extension's data is there but can't be read (a hand edit gone wrong, a file cut short), the island used to start with it empty and save over it at the next change. Now the file is first renamed to `<name>.bad-<date-time>.json` beside the original, and a note on the island says so. Click the note to see the file in File Explorer. `--ext` commands print the same line.

## [3.0.0] - 2026-12-12

The extensions release: pages, floating windows, games and tiles made by you or by others, installed from GitHub or a folder after you've seen what each one can do. Nothing you set up in 2.x changes: your settings, config file and data carry over, and every new knob starts out doing what the island did before.

### Added

- **Extensions: your own pages, floating windows and games.** Make the island your own without touching its code, the way you would Hyprland, zsh or Neovim. See the [extensions guide](docs/extensions/README.md).
  - **What one is:** a folder with an `extension.json` and QML files. It can add a page to the open island, a floating window (dragged, resized, tucked into a screen edge, remembered), games on the Games page, Home tiles, and its own settings.
  - **Writing one:** its QML uses `import Flux`, the island's own controls, colors and animation under names that stay put, and gets `ext`. Through `ext` it reads its settings, keeps data between runs, and opens its page, window or games. It can also show notes and notifications, and run your commands.
  - **Starting:** Settings → Extensions → *Make one* (or `FluxIsland.exe --ext new <id> page|float|game`) makes a working starter and opens its folder. The island reloads it every time you save a file in it.
  - **Turning them on:** Settings → Extensions, or `extensions { load = … }` in the config file. Their settings go in `plugin { <extension> { key = value } }`. `--ext list` and `--ipc ext …` work from a terminal.
  - **Examples:** six in `extensions/examples`: a page, a sticky note, Snake (a game with a page of its own), Repo watch (a page whose Node helper runs `git`), Habits (tick off habits each day: this week, streaks and a weekly goal, with a settings page of its own) and Comet (a game: slip your ship between falling rocks and catch stars).
  - **Trust:** extensions run as part of the island, like Neovim or zsh plugins. One from GitHub is read before it's installed and goes in only if you say you trust it; each one is off until you turn it on.
- **Helper programs in any language.** An extension can bring a program (Node, Python, an .exe …) for what QML can't do: run tools, read files, talk to devices.
  - **How it talks:** JSON lines over stdin and stdout. It publishes `ext.state`, sends and receives messages, and can show notes and keep data.
  - **When it runs:** only while its page, window or game is on screen (plus a minute), unless it asks to run always. It's stopped on quit, started over when its files change, and given up on if it keeps crashing.
  - **Its own channel:** a helper's updates wake only its own extension.
- **Install extensions from GitHub.** Settings → Extensions → *Get one*, or `FluxIsland.exe --ext install owner/repo` (also `@branch` and `/folder`).
  - **Where it comes from:** a repository's latest release (its zip, checked by size and SHA-256 like the app's updates), or its branch.
  - **Read before it's installed:** it's downloaded and read, and Settings shows what it can do before anything goes in. From its `extension.json` and its code: a helper program that runs with your rights, other programs it starts, changes to Windows' settings, watching what you type or see, files it changes or reads, the internet (with the addresses in its code), the clipboard, links it opens, the island's insides used directly, code that's hard to read (eval, encoded text, minified lines), compiled programs and bundled packages that couldn't be read, and what it adds to the island. Each comes with where in its files it was seen, the most serious first. *Open its files* lets you read them yourself.
  - **You decide:** *Trust and install* (and turn it on, if you like), or *Don't install*, which throws the download away. Its Details keep what the read found.
  - **Updates and removal:** *Check now* / `--ext update` finds updates. An update that can do more than the copy you have shows what's new and asks again; one that can't goes straight in. Removing one keeps what it saved.
  - **From a terminal:** `--ext install` prints the same read and installs only with `--trust` (`--ext update` too, for an update that can do more).
- **Import an extension from a folder.** Settings → Extensions → Get more → *Import…* (or *Import one* on an empty list) opens Windows' folder picker: pick an extension's folder, or a folder holding one (a friend's, a zip you unpacked, one you wrote).
  - It's copied (without its `.git`) and read the same way as one from GitHub, and goes in only once you trust it. What's installed is the copy you saw, whatever happens to the folder later.
  - Importing the same folder again updates it. A folder holding several extensions says which ones to pick from.
  - No GitHub needed: it works with `extensions:github` off. From a terminal: `FluxIsland.exe --ext import <folder> [--trust]`, or `--ipc ext import [folder]` (no folder: the picker).
- **Writing extensions: a guide, a template and debugging.**
  - **The guide** is now a set in [docs/extensions](docs/extensions/README.md): a tutorial from an empty folder to a published release, and a page each for the manifest, the `ext` object, every `Flux` component, settings, pages, windows, games, helper programs, debugging, publishing and the rules.
  - **The template** (`extensions/template`, or `FluxIsland.exe --ext new <id> template`): a page, a floating window and a game wired up, a README, and a GitHub workflow that publishes a release when you push a version tag.
  - **Each extension's log**, under its row in Settings → Extensions (the arrow): its QML errors with the file and line, `console.log`, the new `ext.log` / `ext.warn` / `ext.error`, and its helper's starts, stops, stderr and stray output. The row counts its errors. The details also show where it lives and came from, its helper's status, what it keeps and its helper's state. *Log* on an error card, a click on an error's note, and `--ipc ext log <id>` open Settings right on it.
  - **A page, window or game that can't be built shows why** (Qt's words, the file and line) with Reload, Copy and Log buttons, instead of staying blank.
  - **Debug mode** (Settings → Extensions, `extensions:debug`, `--ipc ext debug`): an extension's errors pop up on the island, its pages, games and windows get a reload button with its error count, and every line to and from its helper is logged. `ext.debug` tells the extension.
  - **Editor support:** `FluxIsland.exe --ext sdk [folder]` writes the `Flux` components for your editor's QML language server (qmlls), and a `.qmlls.ini` in your extension's folder that points at them. New extensions get one by themselves.
  - **Reload** in Settings (and `--ipc ext reload <id>`) now starts an extension's helper over too, as saving its files does.
- **Every page's loading is yours to set, the island's own and extensions'.** Settings → Advanced → *Page loading*, or the config file:
  - **When it's built:** *Ahead* (as the island starts), *Near* (when the island is on it or next to it, as before), or *On visit* (only when you go to it). Config: `pages:build = ai:visit, games:visit`.
  - **Let go after a while:** a page can give its memory back some time after you leave it, and is built again on the next visit. Config: `pages:release = games:2m, system:90`. Kept, as before, unless you say so.
  - **Compiled ahead or not**, per page: `pages:precompile = ai:off`.
  - Each row says what the page does now and what its own default is, with a button to go back to it.
- **Extensions choose their own defaults** in `extension.json`, and work without any of them. See [Loading and performance](docs/extensions/performance.md).
  - **A page:** `build`, `release`, `preload`, `async`.
  - **What it keeps:** `data.max_kb` (16 KB to 4 MB, 256 KB as before) and `data.save_ms` (how soon a change is written).
  - **Its helper:** `stop_after` (how long it stays after its page, window or game goes; 60 s as before) and `restarts` (how many crashes a minute it gets; 3 as before).
  - **Its window:** `resizable`.
  - **Threads:** `Worker` in `import Flux` runs JavaScript on a thread of its own, so heavy work doesn't hold up the island.
  - Settings → Extensions shows each one's loading, data limit and helper timings in its details.
- **Switches for extensions** (Settings → Extensions, and `extensions { … }` in the config file):
  - `enabled`: extensions at all. Off, none is looked for, loaded or run, and what they keep stays for when they're back.
  - `helpers`: helper programs may run. `github`: installs and updates from GitHub (`--ext install` / `update` too). `watch`: development folders reload on save. `debug` moved here.
- **Settings → Extensions, redone like GNOME's Extensions app.**
  - **One switch** for all of them on top, then three tabs: **Installed** (installed ones and the ones you're writing, apart), **Get more** (from GitHub, updates) and **Develop** (a new one, the guide, reload on save, debug mode).
  - **Each extension is a row:** its picture, name and version, what it adds (Page, Window, Game, Tile, Helper), a line about it, its errors or an update, a gear to its settings and its switch.
  - **A click opens its own page:** who made it, its switch, *Open its page / window*, *Update*, *Reload*, *Open folder*, *On GitHub*, *Remove*, and three tabs: **Settings**, **Details** and **Log**. Esc goes back to the list.
  - **One being written comes off the list** from its page (*Remove from the list*, asked first): the island stops loading it from that folder and stops watching it, and nothing in the folder is touched. Its settings and data stay, for if you add it again.
  - A search finds an extension by its settings' names too.
- **Extensions get settings pages, like GNOME extensions' preferences.**
  - **Built for them** from what they declare in `extension.json`: settings in **groups** (a card each), and new kinds: **color** (a swatch with a few colors to pick, or a #hex), **folder** and **file** (Windows' picker), **list** (chips), plus **sliders** for numbers, **menus** for long choices, choices with their own labels, units ("8 steps/s"), placeholders, and rows that show only while another setting is on (`show_if`). Each row has a button back to its default.
  - **Or a page of their own:** `"prefs": "Prefs.qml"`, built from the same pieces Settings uses (`SettingsPage`, `SettingsGroup`, `SettingField` for a declared setting's row, `SettingRow` for one of their own, `SettingsForm` for all of them) in `import Flux`.
  - From an extension's own QML: `ext.setSetting(key, value)`, and `ext.openSettings()` to open its page. `FluxIsland.exe --ipc ext settings <id>` does that too.
  - Every setting is still in the config file's `plugin { <extension> { … } }`: a list is comma-separated, a color `#rrggbb`. An extension's `icon` (an icon name or an image in its folder) is its picture in Settings.
  - See [Settings](docs/extensions/settings.md). The examples show it off: Snake (groups, a slider, a color), Repo watch (a folder), Comet (all built from its manifest), Habits and the template (settings pages of their own).

### Changed

- **The Games page scrolls sideways** when there are more than four games.
- **The page dock always fits inside the island**, however many pages you have (extensions add theirs). Its tabs first draw a little closer; past that the row scrolls sideways, fading at the ends where there's more, and always keeps the page you're on in view.
- **The notification listener sleeps** while nothing needs it: with app notifications off (`notifications:enabled`) and no history kept (`notifications:history`), it no longer looks every 1.5 seconds. Notifications that arrived meanwhile aren't shown as new when it wakes.
- **A new README and guides.** The README is now a short tour: what the island does, the three ways to make it yours (Settings, the config file, extensions), how-tos and a FAQ, with new pictures of the themes and extensions. The rest moved into [the documentation](docs/README.md): a [user guide](docs/user-guide.md), [Make it yours](docs/customizing.md), [installing](docs/install.md), [troubleshooting](docs/troubleshooting.md) and [building from source](docs/building.md).

### Fixed

- **Your own Bézier curves take effect.** A curve from the config file's `curves { … }` given to an animation (`island = on, 1.2, snappy`) was quietly replaced by the default one; it now shapes the animation as it should. Curves by name (`soft`, `overshoot` …) always worked.

## [2.13.0] - 2026-12-09

### Added

- **A record beside the artwork on the Media page.** A vinyl record sits half out of the album art, like out of its sleeve, with the artwork as its label.
  - It rolls out when a song plays and slides partway back in when you pause, and the title and artist move along with it. With no song it's put away.
  - A new song: the record dips back into the sleeve and comes out with the new label.
  - While a song plays it turns, and when you pause it coasts to a stop. It turns only while the Media page is open; the island then redraws every frame, as it does for any animation.
  - Click it to play or pause, like the artwork.
  - Settings → Media → *Record beside the artwork*: **Off**, **Still** or **Spin** (the default). Config: `media:vinyl = off | still | spin`. With song animations off (`animations` → `track`) it doesn't roll or turn.

### Changed

- **Caffeine and Do Not Disturb on Home look and move better.** The marks beside the battery are now small round chips, centered with the battery instead of sitting high, with a redrawn mug.
  - Each grows in as it turns on and shrinks away as it turns off, and the battery glides over instead of jumping.
  - As it arrives (and when you point at it), the mug's steam rises and the moon rocks once.
  - Click one to turn it off.

### Fixed

- **A click in Settings closes the open island**, like a click anywhere else. The same goes for the setup and the floating To-do and AI chat. Clicks on any of the island's own windows used to count as on the island, so it stayed open. The window you click keeps the focus; the island doesn't hand it back to the app from before. Its right-click menu and a folder picker opened from it still keep it open.
- **The Media page's top row fits again with a long player name.** With "Mozilla Firefox · 2 players" and the lyrics timing showing, the sound bars were pushed off the edge. The player name now ends in "…" when space runs short.

## [2.12.0] - 2026-12-09

### Added

- **Overdue to-dos tell you.** When a to-do with a date runs past it, a note shows on the island and stays on the Notifications page (in red, like the to-do on the list). Clicking it opens the To-do list. A timed to-do gets its note 15 minutes after its time, so it doesn't land on top of its reminder. A whole-day one gets it the morning after, at the hour set for whole-day reminders (9:00 if those are off). Several at once make one note ("3 to-dos overdue"). Settings → Tools → *Overdue to-dos*: **Off**, **Once** (the default; once per due date, so a new date brings a new note) or **Daily** (again each morning until it's done). Config: `todo:overdue = off | once | daily`. A date that has already passed when you set it doesn't bring a note.

### Changed

- **The island costs less while it waits.** Measured on a Wi-Fi laptop with a 100 Hz screen, an idle island took about 2 % of a CPU core and woke its threads about 850 times a second. It also started a hidden `netsh` every 3 seconds to read the Wi-Fi name, which on recent Windows 11 says nothing without location access. Now:
  - The network is read when Windows says it changed, not every 3 seconds. The *Wi-Fi connected* and *Disconnected* notes come the same way, and `netsh` runs only after a change.
  - Checking for new Windows notifications costs about a quarter of the time it did: each notification's app is looked up once, not on every check. It still checks every 1.5 seconds whenever the screen is on and unlocked (also while you watch a video and touch nothing); only while the screen is locked or the display is off does it check about every 4.5 seconds, and again within 1.5 seconds once you are back.
  - The display's refresh no longer wakes the island 100 times a second (Qt's vblank thread is off). Animations still get every frame. `QT_D3D_NO_VBLANK_THREAD=0` brings it back.
  - A burst of events wakes the island once instead of twice each. The equalizer's thread sleeps until bars are on screen. With nothing playing, the media service says so once instead of every second.
- **Less memory, and Settings opens faster.** In tests on the same laptop, the island starts with about 15 MB and 15 threads less, and after you've visited Settings once it sits about 65 MB and 35 threads lower than before.
  - Settings builds only the section it opens on, and each other section the first time you go there: the first open takes about 140 ms instead of 350. A search fills in the sections you haven't opened yet as it goes.
  - Settings is let go two minutes after you close it. Each open window keeps its own drawing thread and graphics memory, and a hidden one did too.
  - The pages you haven't opened are now only got ready in the background a few seconds after start, not built. A page is built the first time you open it, about a frame's work, so pages you never use take no memory.
  - The surface the floating To-do and AI chat fly on is only made once you could need it: a floating window is out, or the island is on the To-do page.
  - Pages, overlays and the floating windows are read in when first needed, not at start: start-up does less, most of all on the first start after an update.

### Fixed

- **`--ipc settings-search` works when Settings hasn't been built yet.** The search went out before the window existed and was lost, so Settings opened without it (on the first open of a start, and now also after Settings was let go).
- **Programs started from the island no longer get the island's Qt settings.** Apps opened from the launcher, a Home tile, a hotkey, the terminal or a notification inherited `QT_PLUGIN_PATH` and `QML_IMPORT_PATH` (pointing at the island's own Qt), so another Qt app could load the wrong plugins and fail. They also inherited the switch that turns Qt's vblank thread off. The island now takes these out of its environment as soon as Qt has read them.
- **The wallpaper picker's *Choose folder* always has a window to open over.** Settings, the setup and the floating windows were remembered after they closed, so the dialog could be handed a window that no longer existed, and the fullscreen check kept ignoring a window that was gone.

## [2.11.0] - 2026-12-07

### Added

- **Animation has its own place in Settings, with a live preview.** Settings → *Animation* (it used to share a section with the mouse, which is now *Mouse & touchpad*) opens on a small stage where the island gets a note, opens, turns a page and closes, with your settings: the speed, *Springy*, the page transition and each animation's switch. It plays again a moment after you change any of them (*Replay* plays it whenever you like). It uses the island's own springs, so what you see there is what the island does. `--ipc settings animation` opens it.
- **Settings moves.** The highlight in the sidebar glides to the section you pick, stretching a little on the way. A section's title and cards come in one after another (the *Pages build up* switch covers this too), and the sidebar slides in as the window opens. Scrolled down, the page fades out under the top edge instead of being cut off. Ctrl+Tab and Ctrl+Shift+Tab (or Ctrl+↓ and Ctrl+↑) go to the next or previous section, and Enter in the search box opens the first section that matches.
- **A reworked setup.** Each step slides away the way you're going, and the next one comes in a block at a time from that side; *Back* reverses it. The bar at the top fills as you go, and a click on a step you've done takes you back to it. Enter goes on and Esc goes back a step (it used to skip the whole setup). The welcome's island grows from a small pill into "Now playing". Pill and Notch are drawn as they'd sit at the top of your screen, in your theme. Every theme is there to pick (Wallpaper too), with its name. A click anywhere on a page's tile turns it on or off. While you type your name, the greeting shows how the island will say it. The AI step says whether you're signed in. The last step ends with a tick, a ripple and a little confetti.
- **Search finds a setting by what it says.** Searching Settings used to look only at a short list of words for each section. It now reads every setting's name and description too, and marks the settings that match, so "accident" finds *Wait before opening* (whose description says "avoids opening by accident").
- **Updates are checked before they go in, and undone if they don't start.** A download must be the size GitHub lists and have the SHA-256 GitHub lists, and the package must be complete (the app, its bridge and the Qt runtime) and the version it says it is. After the swap, the old version waits for the new one to come up; if the new one can't start on this PC, the old one is put back and says *The update to v… didn't start*. What it set aside is deleted only once the new version is up.
- **A crash is written down, and the island comes back.** A crash writes what happened to `error.log` (and a small crash dump to the `crashes` folder), the next start says *Flux Island closed unexpectedly*, and Windows starts the island again by itself if it had been running for a minute.
- **A Windows that's too old gets a plain answer.** Windows 10 before version 1809 now says the island needs 1809 or newer, instead of failing on the Qt runtime with a misleading "its files don't belong together".

### Fixed

- **Slow connections can update.** The download had two minutes in all, so on a slow line the 60 MB update could never finish. Now only a connection that stops sending for 30 seconds is given up on.
- **The AI sign-in check no longer hangs.** A CLI that waited (on the network, or on a sign-in nobody finished) kept the check, and Settings → AI chat's *Checking…*, going for good. It now gets 12 seconds. A chat reply from a CLI that goes silent for five minutes is stopped with a note, rather than "thinking" until you press Stop.
- **The camera dot can't keep the island from starting.** The island needed Windows' camera activity monitor to start at all; on a Windows without it, now only the dot is missing.
- **Animations keep to the speed setting everywhere.** The pause before a long title glides back kept the same length at every speed; it now follows the speed and the song animation's pace. The bell's wiggle on the Notifications page and the logo in Settings use the island's own curves now.

- **Installing from the setup no longer freezes it.** The copy runs in the background, with *Installing…* and a turning ring on the button while the other buttons wait. If it fails, the setup says why and stays on the step with *Try again*. It used to say nothing and move on as if it had worked.
- **The setup's shortcuts are yours.** It listed the default keys even after you had changed them. It now shows them as they're set, each key on its own key cap.

## [2.10.0] - 2026-12-07

### Added

- **Pop the AI chat out.** The new button beside *New chat* moves the chat into its own window that stays on top of everything, like the floating To-do list. Drag it by its header, resize it from its sides and bottom, and it opens where you left it, also after a restart. Drop images anywhere on it to attach them. While it's out, the island drops its AI page, and asking for AI (hotkey, Home tile, `--ipc ai`) brings the window forward with the cursor in its box. *Back to island* (or a double-click on the header) docks the chat and opens the island on it; × just puts it back.
- **The AI chat moves.** A message you send rises out of the input bar and settles; the reply that streams in fades up under it. The provider switch glides to the one you pick, the send button turns into Stop and back, and the model and usage lists drop open under the chip or button that opened them (the usage bars fill as they open). Banners slide open instead of shoving the thread down. While it waits, a light passes over "… is thinking".
- **Smaller AI chat helpers.** Hover a message you sent for *Copy* and *Edit & resend*; ↑ in the empty box brings back your last question; Esc stops a reply. Scrolled up while a reply comes in? A round button takes you back to the end (with a dot when there's more). The error banner can be closed. The icon buttons say what they do when you rest the pointer on them.
- **Tuck the AI chat into a screen edge**, like the To-do window. Push it against the left or right edge until it squeezes and glows, then let go, or fling it toward the edge. It flies into a slim "AI chat" tab. The tab shows dots while a reply is being written and a dot when a reply came in while the chat was tucked away. Click the tab or pull it out to bring the chat back, with the cursor in the message box. The AI hotkey and Home tile bring it back too. Drag the tab up or down to move it along the edge. It stays tucked across restarts.
- **Two tabs on one edge sit one above the other.** A To-do or AI chat tucked onto an edge where the other one already is lands beside it instead of on top of it.

### Fixed

- **No extra line along the island's top.** The light on the island's top edge was a straight 1 px strip that stopped short of the round corners, so it read as a line laid on the island, closed or open. It's now a soft sheen that follows the island's own shape, corners included.
- **The light that runs along the border as the island opens no longer breaks on the right.** It used to flare on the right side, hang in the bottom-right corner and then vanish at once. It now crosses as one band, turns the corner and fades out evenly.
- **The floating To-do window has one clean edge.** Windows drew its own rounded border around the window, just outside the card's own rounder corners, so every corner showed two edges. While the card flew in from the island or out of its tab, that border also waited as an empty outline where the card was about to land. It's gone.
- **The floating To-do opens on the island's screen.** The first time (or after its monitor was unplugged), it was placed by the width of all screens together, so with a second monitor it could land on the wrong one, half off its edge. Spots on a monitor to the left of or above the main one are kept now too. They used to be thrown away at every start, and so were tab spots on those monitors.
- **The edge of the floating cards and tabs no longer shows what's behind them.** Their thin outline let the desktop show through, so a bright icon behind a corner of a tab showed up as a white arc. The outline now lies on the card itself.

## [2.9.0] - 2026-12-07

### Added

- **A new song comes in on the Media page.** Its artwork turns in over the old one, and its title and artist slide in the way you skipped: from the right after ⏭ (or when a song ends), from the left after ⏮. The song's color blends into the bars, the seek and volume bars and the glow under the artwork, and the island's background glow cross-fades to the new song instead of switching all at once. Some players report no song for a moment while they switch. The island now keeps the last song up through that gap, so it no longer flashes "Untitled". A sharper picture of the same song (players often send one a moment later) just cross-fades in. Settings → Mouse & animation → *The song moves with the music*, or `animations { track = … }`. The `fade` style makes the new song only cross-fade in.
- **Home moves with the music too.** The song's glow behind Home fades in as the song plays and fades out as it pauses, where it used to switch on and off at once. On the Now card, the play / pause button pops to its new symbol, and "Now playing" / "Paused" fades in instead of snapping over.
- **Long titles glide.** A title or artist too long for the Media page glides once to show its end after the song has settled in, and again when you point at it, instead of only ending in "…".
- **The time under the pointer.** Hovering over the Media page's seek bar shows, in a small bubble, the time a click would take the song to. While you drag, the bubble rides the knob.
- The skip buttons kick their arrow the way they go.
- `--ipc media playpause | next | prev`: the player's controls from a script.
- **Put your to-dos in order.** Press and hold a task (its text too), then drag it up or down. It lifts out of the list with a shadow, the others make way as it passes them, and it settles into its new place when you let go. Open tasks stay above done ones.
- **Undo on the To-do list.** Deleting a task, emptying its text or *Clear done* shows "Deleted …" with an **Undo** button at the bottom of the list for a few seconds. Undo puts the tasks back where they were.
- **Ticking a task off reads better.** The check fills and pops at once, the task is struck through, and only then does it glide down below the open ones, where it used to jump there as you clicked. Click again within that beat to take it back. When the last open task is ticked off, the bar fills and a light runs along it.
- **The notification center groups by day.** Notes sit under *Today*, *Yesterday*, a weekday or a date, and older ones show the time they came in. An app with no icon of its own gets its initial in a soft color of its own (also on the island's note), so the list is quicker to scan.
- **Read the whole message.** A message too long for its line opens with the chevron beside it, which also offers *Open <app>* and *Clear all from <app>*.
- **The notification center moves.** A new note drops in at the top as the others make room; one you remove slides off to the right and the gap closes; *Clear all* sends them off one after another before the bell gives a little swing. The unread dot fades once you've seen them. On the island, another message stacking on a note rolls in over the last one.

### Changed

- **A new logo**, in black and white instead of the violet, pink and cyan pill: a light screen with the island and its bubble along its top. It's the app icon (taskbar, tray, Start, the installer), the mark in Settings, and the README's banner and video, which now sit on a calm graphite background too.
- **The README shows everything.** New pictures and a new video cover the Calendar (week and month), the notification center, the Media page with synced lyrics and the next song sliding in, Focus sessions, the Shelf, dated to-dos and the launcher's `schedule …`. The demo they're recorded from plays two made-up songs with their own lyrics, so nothing from a real PC (or the network) gets in.

### Fixed

- **The page dock's highlight no longer stops halfway.** Going to a page with a long name, like Notifications or Calendar, left the highlight standing still for a moment while the tab widened, then sent it after. Meanwhile the label was drawn over the tabs beside it. Now the highlight sets off at once, its front end leading and its back end following, and lands on the tab as the label opens out of the tab's icon.
- **Home's Now card no longer slides in again every second while a timer runs.** The card took its time left ("12:34 left") as a sign of new content, so it came in afresh with each tick.

## [2.8.0] - 2026-12-07

### Added

- **A Calendar page**, in two views (*Week* | *Month*, remembered; `calendar:view`):
  - **Week**: a strip of the week, with a dot for each thing on a day, and the picked day's list at full width: your own entries and your to-dos that have that date (ones past their day show on today, as *Late*, in red), each with its time, and on today a *Now* line between what has started and what's to come.
  - **Month**: the month as a grid with the same dots; pick a day to see it in the week view.
  - ‹ › and the mouse wheel go a week or a month at a time; *Today* comes back. The week slides the way you went, the picked day's pill glides to it, and its list rises in.
  - Add to a day in plain words, in English or Indonesian: `lunch 12:30`, `gym every monday 7am`, `dentist tomorrow 3pm`, `rapat besok jam 3 sore`, `arisan lusa pukul 19.00`. Entries can repeat (every day, weekdays, weekly, monthly, yearly). As you type, the field reads back where it will land (*→ Wednesday 3:00 PM*). Click an entry to change it; empty it to remove it. Everything stays on your PC (`schedule.json`); nothing is synced with Google or Outlook.
  - **Reminders** on the island: 10 minutes before an entry with a time, and in the morning (9:00) for one without. Click the note to open the Calendar. Settings → Timer, To-do & Calendar, or `calendar { reminders, remind_before, day_reminder_hour, week_start }`.
  - **Home**'s Now card shows what starts within the hour (ahead of the song), filling its bar as it gets close, and otherwise today's next entry before the first to-do.
- **To-dos with a date.** End a task with one as you add it (`pay rent friday`, `call bank tomorrow 9am`), or use the calendar button on a row: Today, Tomorrow, Next week, or a day and time in words. The date shows beside the task (red once it's past) and on the Calendar, and it reminds you like an entry does.
- **Your schedule from the launcher**: `schedule dentist tomorrow 3pm`, `remind me to call mom at 6` or `jadwal rapat besok jam 3 sore` puts it on the calendar; `todo pay rent friday` adds a dated to-do. The result shows the day and time it read before you press Enter. A line that just ends in a day or time offers both.
- **A notification center.** The new Notifications page keeps the app notifications the island received, also the ones Do Not Disturb held back, and your calendar reminders, newest first. A dot on the dock's bell (and a count on its Home shortcut) shows what's unread. Click one to bring its app to the front, × removes it, Clear all empties it. Kept across restarts in `notifications.json` (up to 100; Settings → Notifications → Notification center, or `notifications { history, history_max }`). Muted apps aren't kept, and with *Show the message* off only the app's name is. When Do Not Disturb goes off, its note opens this page.
- **Every animation on its own, like Hyprland.** The things the island animates that you notice (the nudge when a notification arrives, the shine as it opens, the tab stretching over fullscreen apps, page changes, rolling digits, the bubbles, confetti …) can each be switched off, and in the config file given their own pace, curve and style:
  ```ini
  animations {
      bump   = off                     # no nudge when a notification arrives
      island = on, 1.2, snappy         # glide along your own curve, a little slower
      pages  = on, 0.8, , fade         # quicker page changes that cross-fade
      shake  = on, 1.0, default, 50%   # a gentler shake when a timer ends
  }
  curves {
      snappy = 0.05, 0.9, 0.1, 1.05    # a cubic Bézier, like Hyprland's bezier
  }
  ```
  - **Settings → Mouse & animation** has switches for the ones you see most: *When a note arrives* (nudge the island, slide the note in, stretch the tab over fullscreen apps) and *What else moves* (shine, lift under the pointer, bubbles, rolling digits, pages building up, the timer's shake, little extras), with **Reset** and a button to the file for the rest.
  - **Twenty moments in a tree** (`global` › `island` › `bump` …): a value a line leaves out comes from the moment above it, so `island = on, 1.4` slows the island and everything under it.
  - **Curves:** eleven by name (`linear`, `ease_out`, `soft`, `overshoot`, `bounce`, `elastic` …) or your own Béziers. The island and pages normally move on springs; give them a curve and they glide along it instead.
  - From a script: `--ipc set animations:bump off`. The full list is in [the config file guide](docs/config.md#animations).
- **The song on the closed island.** While music has the island and no lyric line is showing, the song and its artist sit between the artwork and the bars instead of an empty middle. The pill widens a little to fit them, and cuts a long title short with "…". Settings → Media → *Song on the closed island*, or `media:pill_track_info`.
- **Two more page transitions: Stack and Zoom.** Settings → Mouse & animation → *Page transition* now has four:
  - **Slide** (as before) and **Fade**.
  - **Stack**: the new page slides in over the old one, which sinks back and fades.
  - **Zoom**: the old page grows a little as it fades away, then the new one settles in from slightly smaller.

  In the config file: `animation:page_transition = stack`, or as the `pages` moment's style (`pages = on, 1.0, , zoom`).
- **This start's numbers in Settings → Advanced → Performance**: how long the island took to come on screen and how much memory it uses now.
- **Bubbles can be switched off.** Settings → Visibility & clock → *Bubbles beside the pill* has a switch for each: the clock bubble (as before) and now the timer bubble. With the timer bubble off, a running timer takes the island from the music. In the config file: `clock:bubble`, `timer:bubble`.

### Changed

- **A redesigned Timer page.** The ring is now the page's centre in every state, and the controls sit beside it:
  - **Set a timer on the ring**, like a kitchen timer: drag its knob round (one turn is an hour; keep going round for longer), scroll over it, or use − / +. While you set it, the ring says when the timer would end.
  - **Quick starts** are labelled as such: a click starts that timer at once.
  - **Focus mode draws the whole session round the ring**, a segment per phase (focus orange, breaks green), with its length in the middle. Point at a setting (Focus, Break, Long break, Rounds) and its phases light up; change it and the segments make room, or a new round grows in.
  - **Start keeps the ring where it is**: the arc winds back and fills as the time runs, while the controls beside it fade through to Pause, +1 min (or Skip) and Reset. A Focus phase that moves on gives the ring a small beat.
  - **When a timer runs out** with the page open, the ring stays full and turns green ("done") for a moment, then winds back to the dial.
  - The setup's *Ends at* time stays current while you look at it (it was worked out when the page opened). A paused countdown says *Resume when you're ready* instead of *Tap resume to continue*.
- **A faster start.** The island used to build every page, the launcher and the wallpaper picker as it started, so it came on screen about 0.35 s later than it needed to. Now it builds the closed island and Home only, and the rest when it's needed:
  - A page is built the first time you open it (at once, so it's there on the first frame) or move next to it. It comes in with its usual entrance.
  - A few seconds after start, the pages you haven't visited are built in the background, one at a time in dock order, so even a first visit is instant. AI chat and Games wait until you open them. Settings → Advanced → *Get pages ready ahead* turns this off, for less memory (a page then takes a moment to build the first time). In the config file: `pages:preload`.
  - The launcher and the wallpaper picker work the same way.
  - In our measurements, building the island's window went from about 0.4 s to 0.05 s, with 573 things on screen at start instead of 2,885.
- **Settings opens instantly after the first time.** The window is now kept once it has been built, instead of being built again (about 0.4 s) on every open. Its search box is cleared when you close it.
- **A redesigned launcher (Alt+Space).**
  - **It opens small**: a row of hints that teach what it understands (`/` files, `?` web, `>` run, a `5m` timer, Schedule, To-do; click one to start typing it), your most used apps, and *All apps* for the whole list. It used to open as a tall grid of every app.
  - **The arrow keys pick a frequent app** and Enter opens it, before you type anything. Nothing is picked until you press an arrow, so a stray Enter starts nothing.
  - **Results come in groups**, with a heading when there's more than one: what you asked for outright first (a sum, a timer, a command), then Apps, Schedule, the island's own pages, Files, other apps, and web search.
  - The letters you typed are lit in each title, icons sit on plates coloured by kind, and the selected row says what Enter will do: *Open*, *Copy*, *Start*, *Add*, *Run*, *Search*.
  - **Motion**: the search bar settles in first, then the rest; rows that stay while you type stay put, new ones slide in, and the selection glides from row to row.
  - A footer shows the keys (↑↓, ↵, Esc), how many results there are, and *Indexing files…* while the file list is still being built.
- **One set of curves.** Over a hundred animations that picked their own easing now take it from the same few named curves as the rest, so things that arrive, leave and move together ease the same way (nothing looks different by default).

### Fixed

- For contributors: starting the repository's `FluxIsland.exe` during a build, or after one that failed half-way, no longer stops with "its files don't belong together" and asks you to reinstall. The exe finds the bridge from its own build in `target\qt_cache` and runs, with a note on the island that it's an older build. A bridge held open by a running island is moved aside instead of silently left in place, and `target\qt_cache` keeps only the last 10 builds (it had grown to 185 MB).
- **The clock bubble going into the tab looked broken.** When the island tucked into the small tab (Smart or Auto-hide, or a fullscreen app), the bubble stayed full size and turned into a square block hanging off the thin tab, then vanished. It now shrinks with the pill and is drawn back into it as a drop. Coming back, the pill takes its shape first, then the bubble splits off.
- **Text cut short in wide fonts (JetBrains Mono, custom fonts):**
  - Home's greeting line cut the date mid-word when the weather sat beside it. It now uses a shorter date (*Sun, Dec 6*) when the long one doesn't fit, or only the greeting.
  - Choice buttons (Files / Clipboard on the Shelf, Timer / Focus, the choices in Settings) grow to fit their words instead of letting them spill out.
  - Home's shortcut labels (*Wallpapers*) step down a size instead of touching the tile's edges.
  - The closed island, notes and the lyric line now leave room for a wider font when they size themselves to their text.
- **Rolling digits and page cascades ran at the wrong speed.** They applied the speed setting twice: at *Slow* a digit rolled for 0.8 s instead of 0.6 s, at *Fast* it was cut to under half. They now follow the setting like everything else.
- Confetti ignored the speed setting and played even with animations off.
- The shine on the charging note looped for as long as the note showed; it now runs a few times and stops (nothing on the island loops endlessly).

## [2.7.0] - 2026-12-06

### Changed

- **Everything is called Flux Island now, files and folders too.** 2.6.0 renamed what you read; 2.7.0 renames the rest:

  |  | Up to 2.6.0 | From 2.7.0 |
  |---|---|---|
  | The app | `DynamicIsland.exe` | `FluxIsland.exe` |
  | Install folder | `%LOCALAPPDATA%\Programs\DynamicIsland` | `%LOCALAPPDATA%\Programs\FluxIsland` |
  | Settings, to-dos, chats | `%APPDATA%\DynamicIsland` | `%APPDATA%\FluxIsland` |
  | Config file | `dynamicisland.conf` | `fluxisland.conf` |
  | Downloads | `DynamicIsland-Setup-v….exe`, `DynamicIsland-v….zip` | `FluxIsland-Setup-v….exe`, `FluxIsland-v….zip` |

- **Coming from 2.6.0 or older? Run the new setup once.** The in-app update of those versions can't make this jump (it reports that the release zip has no `DynamicIsland.exe`). Download `FluxIsland-Setup-v2.7.0.exe` and run it. It closes the old island, then:
  - moves your settings, to-dos, chats and config file to `%APPDATA%\FluxIsland`. Paths saved inside (Shelf files, AI images) follow the move.
  - installs into the new folder, and removes the old install with its start-up and Apps & features entries.
  - keeps your desktop shortcut, pointed at the new app.
- Scripts and hotkey tools that run `DynamicIsland.exe --ipc …` need the new name, `FluxIsland.exe`. The commands themselves are unchanged.
- Started from the portable zip instead, Flux Island asks a running older island to quit, moves the data folder the same way, and takes over its start-with-Windows entry.
- **A new icon**: the Flux Island mark from the README and the video (a black pill with a violet-to-cyan rim, a pink square and a cyan dot), for the app, the tray, the installer and the shortcuts. The Settings window shows the same mark next to its name.
- The AI's default instructions now name Flux Island. If you never changed them, you get the new text. Instructions you wrote yourself stay as they are.
- Running the setup again no longer removes an existing desktop shortcut. To remove it from a script, use `--install --no-desktop`.
- For contributors: the debug switches are `FLUX_DEBUG`, `FLUX_QML_LOG`, `FLUX_DEV_QML` and so on (were `DI_*`), the bridge is `flux_qt_bridge.dll`, and QML images come from `image://flux/`.

### Fixed

- **Updating from inside the app could leave it unable to start.** The update replaced only the exe, not the UI that lives next to it (`di_qt_bridge.dll`) or the Qt runtime. So 2.5.0 and older, updated to 2.6.0 from Settings → About, didn't start again, without a word. Updates now replace the whole app folder, and put everything back if a file can't be replaced. If this happened to you, run the 2.7.0 setup.
- If the app's files come from different builds anyway, it now says so in a message, with a link to the setup, instead of not starting.

## [2.6.0] - 2026-12-06

### Added

- **A new README**, with a banner, a looping demo of the island, a 47-second promo video (`docs/media/flux-island-promo.mp4`, 1080p60) and sharper 2x screenshots, all rendered by the app itself from a demo profile.
- For contributors: `--ipc record <folder> [seconds]` saves the island window every frame (with `DI_DEBUG=1`), and `tools/media/` turns a scripted recording into the video, the README loop, the banner and the screenshots, using only Node and the Edge that comes with Windows. See [development.md](docs/development.md#screenshots-and-the-video).
- **Your own commands**, in the config file. Name a link, a folder, a settings page, a program with its arguments, or a terminal command, and run it from everywhere the island runs its own actions:
  ```ini
  commands {
      github     = https://github.com
      display    = ms-settings:display
      code       = "C:\Program Files\Microsoft VS Code\Code.exe" --new-window
      update-all = >winget upgrade --all
  }
  hotkeys:github = Ctrl+Alt+G
  pages:home_tiles = search, timer, github, update-all
  ```
  - **Launcher:** type the name; the exact name comes first, above apps, and Enter runs it.
  - **Home:** as a shortcut tile (config file, or Settings → Pages & Home → Home shortcuts), with a globe, terminal, folder or app icon from what it runs.
  - **Shortcut keys:** under its name in `hotkeys`.
  - **Command line:** `--ipc run <name>`.
  - Settings → Launcher & wallpapers lists them, with a button to edit the file. See [the config file guide](docs/config.md#your-own-commands).
- **Page transitions:** pages slide (as before) or cross-fade. Settings → Mouse & animation → Page transition, or `animation:page_transition = fade`.
- **Animation lengths in the config file:** `animation { fast_ms, normal_ms, slow_ms, emphasis_ms }` set the four lengths everything on the island is built from (the speed setting still scales them).

### Changed

- **New name: Flux Island.** The app was *Dynamic Island for Windows*; it's now **Flux Island** wherever you read its name: the tray, the window titles, Settings, the setup wizard, the installer, Apps & features, the Start menu shortcut and the exe's file properties. Your setup carries over:
  - The repository moved with the name, to [riziry/FluxIsland](https://github.com/riziry/FluxIsland). GitHub forwards the old address, so copies from before the rename still find new releases in Settings → About, and this version asks the new address directly.
  - Your settings, to-dos, chats and config file stay in `%APPDATA%\DynamicIsland`, and the app stays in `%LOCALAPPDATA%\Programs\DynamicIsland` as `DynamicIsland.exe`, so scripts, hotkey tools and `--ipc` keep working.
  - Installing replaces the old *Dynamic Island* Start menu and desktop shortcuts with *Flux Island* ones (and uninstalling removes either), so you don't end up with two.
  - Typing "dynamic island" in the launcher still finds Settings.
- **Consistent motion.** Every animation (the island, toasts, pages, Settings, the games) now uses the same small set of lengths and curves instead of each file picking its own, so things that appear together move together. The springy bounce is the same everywhere too, and with *Springy* off nothing overshoots.
- The Timer page's running countdown comes in the way other pages' content does, instead of appearing at once.
- **Faster start, less memory.** On a test PC the island is on screen 450 ms after launch instead of 670 ms, and uses about 35 MB less memory (208 MB instead of 243 MB, 6 s after start; under 210 MB once settled):
  - the wallpaper's accent color is worked out once per wallpaper and remembered, not at every start (100 ms saved);
  - the bundled fonts are loaded once, not again from each folder they're found in, and the italic files nobody uses aren't loaded at all.
- Dragging a slider in Settings (colors, depth, animation speed, how long things stay, battery levels, Shelf and to-do limits) no longer refreshes every page at each step and writes the settings file each time; it saves once, half a second after you let go.
- Demo mode (`DI_DEMO_MEDIA`, for screenshots): the equalizer bars follow a made-up beat instead of the PC's audio, so the demo song moves them and nothing you're playing shows up in a picture.

### Fixed

- **Animation speed and *Animations off* now apply to every animation.** Before, many (Settings, toasts, details inside pages, the games) kept their own fixed lengths, so they still moved with animations off.
- Config file: a quoted value keeps its backslashes, so `"C:\Program Files\App\app.exe"` reads as written (before, the backslashes were dropped). Two quoted parts on one line (`"C:\a b.exe" "D:\c d.txt"`) stay as written too.

## [2.5.0] - 2026-12-06

### Added

- **A config file you can edit by hand**, in the spirit of Hyprland's: `%APPDATA%\DynamicIsland\dynamicisland.conf`. Save it and the island picks up the change right away, no restart (only the renderer waits for one). Open it from Settings → Advanced → Config file → Edit, or `--ipc config open`.
  - The first start writes it from your current settings, with every key, its value and a comment saying what it does, so nothing changes until you edit it.
  - Sections (`island { scale = 1.2 }`) or single lines (`island:scale = 1.2`), `$variables`, `source = other.conf` to read another file (watched too, handy for themes you swap), and `"""` for texts over several lines (the AI system prompt reads as it is).
  - Choices are words, not numbers (`visibility = auto_hide`, `corners = rounded`), and `theme { accent = #7aa2f7 }` replaces single colors of any palette.
  - The Settings window, the tray and `--ipc set` write their changes into the file too, on the line that set it, keeping your comments. Only values the app itself changed are written, so your edits stay.
  - A line the island can't read is skipped, and a note on the island names it (click it to open the file); Settings → Advanced shows it too.
- **Files in the launcher.** Type a file or folder's name and it shows under the apps that match: every word you type, in any order, best match first (whole name, then its start, then a word in it), recent files a little higher. Enter opens it. Type `/` first to search only files (up to 20), with *Search in File Explorer* for words inside files.
  - The launcher keeps its own list of names in your Desktop, Documents, Downloads, Pictures, Music, Videos and OneDrive, or the folders you set in Settings → Launcher & wallpapers (config file: `launcher:file_folders`). It's built in the background at low priority shortly after the island starts, and again when you open the launcher if it's more than 10 minutes old. Hidden folders, folders starting with `.`, `node_modules`, Python and Unity caches, and build folders marked as caches (like Rust's `target`) are skipped.
  - Why not Windows' search index: on a real PC it knew 408 of the thousands of files in Documents, so it missed files you know are there.
  - Turn it off in Settings (or `launcher:files = false`): then nothing is listed or kept.
- **Timers from the launcher:** type a length and press Enter: `5 min`, `5m`, `1h30`, `1 h 30 min`, `90s`, `1.5 hours`, `5 min timer`, or in Indonesian `5 menit`, `1 jam 30 menit`, `30 detik`. Written like a time, it reads like one: `1:50` and `1.50 min` are 1 min 50 s, `1.30 jam` is 1 h 30 min (one digit after the dot, like `1.5 min`, or a comma, like `1,5 jam`, is still a decimal). The result spells out the length and says when it will end. Up to 10 hours, like the Timer page. (Before, only `timer 5` worked, in whole minutes.)
- `--ipc config` reloads the config file; `--ipc set` also takes its names (`set island:scale 1.2`, `set appearance:style notch`).
- **Documentation** in [`docs/`](docs/README.md): the config file in full, with every key, its values and its default ([config.md](docs/config.md), generated from the code so it always matches), every command line command with examples ([ipc.md](docs/ipc.md)), how the app is built inside ([architecture.md](docs/architecture.md)), and a guide for working on it ([development.md](docs/development.md)).

### Changed

- **Settings, reorganised to be easier to find your way in.**
  - Every setting is where you'd look for it: weather is under *Pages & Home*, lyrics, the sound bars, the glow and the album art under the new *Media*, the clock under *Visibility & clock*, the pointer and animation options under *Mouse & animation*, and the renderer, the config file and your data folder under the new *Advanced*.
  - Options that belong to another one sit indented under it, and fade out while it's off (the clock's 24-hour and seconds, the greeting's wording, the app notification options, …).
  - Choices explain themselves: the line under a choice says what the picked one does (Smart visibility, the island's background and border, where it opens, the wallpaper fit, …).
  - Appearance has a preview of the island, closed and open, that follows the theme, style, corners, background and border as you pick them.
  - Plainer words throughout, sliders show their value beside them, the window scrolls with a scroll bar, and a search that finds nothing says so.
  - New in Settings: the Focus session lengths and rounds, how long new songs and app notifications stay, and the commands for Win+F and Win+B.
  - The greeting's *Once per login* was really once per PC start; it's now called that.
- The code is reorganised for easier debugging: the files of several thousand lines are split by feature (the controller, its actions and events, AI, games, launcher, media, settings storage, the C++ bridge, and the Settings window, Games page and island window in QML). Each part of the island (toasts, the mini tab, media, lyrics, the timer, weather, battery, AI chat, the launcher, wallpapers, …) now also keeps its own state in its own file under `src/features/`, with its own tests, instead of everything living in one central controller. Nothing changes in how the island works.

### Fixed

- Opening a page from the launcher (a timer started there opens the Timer page) no longer leaves the page too low and cut off at the bottom, with the page dots out of sight. The open island kept the launcher's height for its pages when it had been on that page before.
- Opening a file, folder or link whose name has `&`, `^` or `%` in it works. They went through `cmd /c start`, which read `&` as "then run": a file called `a&b.txt` tried to run `b.txt`, and a typed address with `&` in it opened only up to there.
- The soft chime between Focus phases now plays. It never did: the path to its sound file was broken.
- `--ipc timer cancel` resets the timer the way the Cancel button does. It used to leave a paused timer's time on the Timer page.
- The thin highlight along the island's top no longer shows as a lone white line while the island opens or closes: it steps aside while the island changes size and comes back once it has settled.
- With a border on (Subtle, Accent or Gradient), the island's top edge no longer looks like an extra line laid on it, most visibly at the thickest border: the top of the border had bright knots at both ends where it joined the rest, and on a thick border the top highlight ran along it as a line of its own. The border is now one even line all round, and the highlight shows only on a thin border or none.
- The light sweep when the island opens crosses its top edge again, not just the corners and sides.

## [2.4.0] - 2026-12-05

### Added

- **Privacy dots.** A green dot on the island while an app uses the camera, and an orange one while an app uses the microphone, like a phone's status bar.
  - They show whatever the island is showing: beside the clock, the music or the timer, and beside the tab over fullscreen apps. The island grows a little to make room, so nothing moves under them. If you keep the island hidden while idle, it comes back as a small pill holding just the dots.
  - When an app starts using the camera or microphone, a short note names it ("Camera on · Used by Windows Camera").
  - Both are on by default. Turn them off in Settings → Notifications → Camera & microphone.
  - It watches the recording devices (an app capturing from a microphone) and Windows' camera activity reports (an app streaming from a camera), as they happen; an app shows after about two seconds of use, so a quick device check doesn't flash a dot. Nothing leaves your PC.
- **Lyrics on the Media page.** The new Lyrics button beside the equalizer turns lyrics on and off everywhere: on, the words scroll with the song on the Media page (the line being sung lights up, lines fade in and out at the edges) and show on the closed island; off, nothing is looked up or shown. Drag the words or use the wheel to read ahead or back; a moment after you stop, they follow the song again. Click a line to jump the song there. Songs with plain (untimed) lyrics show the words to scroll through, and instrumentals say so.
  - Lyrics come from [LRCLIB](https://lrclib.net/), free with no account. They are **off** until you turn them on (the button on the Media page, or Settings → Pages → Media lyrics: the same switch). Only the song's title, artist and length are sent.
  - Titles from video sites are cleaned up before the search ("(Official Video)", "[4K]", "| Visualizer", "(From … Movie)", "feat. …", "- Remastered 2011", "Artist - Topic"), and a video titled "Artist - Song" is looked up as that song by that artist.
  - Only lyrics of the song that's playing are used: each result's song name and artist are checked (LRCLIB's search also returns the artist's other songs). Timed lyrics of the same version (the same length) come first; when only another version is timed (YouTube Music often plays a video that runs longer than the album cut), its timing is used and can be nudged. The words show untimed only when no version has timing.
  - Each song is looked up once per session; skipping quickly past a song doesn't look it up at all.
- **Lyrics on the closed island.** With lyrics on, the line being sung also shows on the music pill while it plays, between the artwork and the bars. Each new line rolls up into place as the old one lifts away, and between lines (the intro, a solo) the pill shows the song's title, dimmed.
  - The pill widens once per song to fit its usual line, rather than changing width with every line. A line a little too long is drawn slightly smaller; a longer one glides once to show its end, finished before the next line, with its ends fading softly.
  - Over fullscreen apps the island stays a small tab, without lyrics.
  - On by default once lyrics are on; turn it off with *On the island* in Settings → Pages → Media lyrics.
- **Lyrics timing nudge.** With timed lyrics on screen, − / + beside the Lyrics button move this song's words earlier or later: a click is a quarter of a second, and holding keeps going, in whole seconds after a moment (for a video whose intro is longer than the timed version's). Click the number to put it back. Each song remembers its own.
- **Lyrics timing for every song** in Settings → Pages → Media lyrics (for example for Bluetooth headphones that lag), added to each song's own nudge.
- New camera and lyrics icons.

### Fixed

- The tab over fullscreen apps shows its handle again (the song's colour while music plays). It had been invisible: only a running timer's progress showed.
- **The song's position stays right with browsers.** Firefox (YouTube Music, for one) sometimes clears its timeline in the middle of a song for a minute or more, and re-sends an old position as if it were new. The island trusted both, so lyrics (and the seek bar) jumped back to the start or ran seconds late. It now keeps its own clock for the song: it ignores the blanks and the re-sent positions and follows the player's real moments (the song starting, a pause, a resume, a seek). Measured against YouTube Music's own clock, positions carried forward from those moments are within a few hundredths of a second.
- The island hears about a pause, a seek or the next song as it happens, instead of up to a second later.
- Caffeine stays on across restarts and updates (it used to switch off whenever the app restarted).
- Home: hovering the right edge of the weather made it flicker between the conditions and the place. With the weather on, the top row could also run past the island's edge, cutting off the temperature and the battery. The weather now keeps one size (high and low sit beside the temperature, the conditions and chance of rain under it), and the greeting shortens with "…" when space is short.
- Restarted in the middle of a song (an update, for example) while the player reports no timeline, the island carries on from where the song was when it quit, instead of starting the lyrics from the top. If it has nothing to go on, the lyrics view says it's waiting for the player's position (pausing and playing once gives it one).
- Media buttons pressed right after the player changed could be lost.

## [2.3.5] - 2026-12-05

### Added

- **Focus mode on the Timer page.** A **Timer | Focus** switch at the top of the page. Focus runs focus and break rounds back to back: 25 min of focus, 5 min breaks, 4 rounds, then a 15 min long break. Change any of them with the − / + buttons or the scroll wheel, and set the long break to *off* to skip it.
  - The whole session is drawn to scale as a bar, which also shows where you are while it runs.
  - **Skip** jumps to the next phase; **End** stops the session.
  - At each change of phase you hear a soft chime and see a short note on the island ("Time for a break", "Back to focus · round 3 of 4"). A note also marks the end of the session.
  - Breaks show in green everywhere: the ring, the closed pill, the timer bubble and Home's Now card.
  - New setting: *Focus: start the next phase by itself* (Settings → Timer, To-do & Shelf). Turn it off to have each phase wait, paused, until you resume it.
- **Weather.** Type a city in Settings → Pages → Home weather, and choose °C or °F.
  - Home shows the temperature and conditions, today's high and low, and the chance of rain when it's 20% or more. Hover it to see the place and the "feels like" temperature.
  - Hovering the clock bubble shows the weather next to the date.
  - The data comes from [Open-Meteo](https://open-meteo.com/), with no account or key needed. Nothing is fetched until you set a city, and only the city's name and coordinates are sent. It refreshes every 20 minutes, and soon after the PC wakes from sleep.
- **Clipboard history in the Shelf.** The Shelf now has **Files | Clipboard** tabs. An empty Shelf opens on the Clipboard tab.
  - It keeps your last 40 text copies. Click one to copy it again and paste it wherever you like: the island closes so the app you were in has focus again.
  - Drag a copy out as a `.txt` file, or pin it to the Shelf. Use × to forget one, or Clear to forget all.
  - **Passwords** (copies a password manager marks as private) are kept but hidden behind dots. Press the eye to see one; they hide again when the island closes. The "Copied" notification shows *Password copied* instead of the text. A password copied again from the history stays marked private, so Windows' own clipboard history (Win+V) and other clipboard tools still skip it. Passwords are never written to disk.
  - The history is kept in memory only. Turn it off in Settings → Timer, To-do & Shelf; turning it off forgets everything in it.
- New icons for focus, weather, passwords and showing / hiding them.

### Changed

- **Bubbles in notch style.** In notch style the clock and timer bubbles are now small notches of their own, hanging from the top edge of the screen with the same curved shoulders as the island. They slide out from under it along the top, joined by a thin film that stretches and snaps, instead of floating beside it as circles.
- **Switching between pill and notch style is animated.** The island rises to the screen edge, squares off its top corners and grows its shoulders, and does the reverse on the way back, instead of jumping. Dropping to the mini tab over fullscreen apps uses the same motion.
- The paused countdown on the Timer page dims instead of blinking (no constant redrawing while it waits).
- The Timer page's heading is now the Timer | Focus switch; the "ends at" chip shows when the whole Focus session would end.
- Home's Now card names the Focus phase and round, with a target icon for focus and a cup for breaks.

### Fixed

- The "Ends at" time of a running timer no longer flickers between two minutes near a minute boundary.
- Music keeps the island while it plays, even with a timer running: the timer moves to its bubble on the left instead of taking over the pill.

## [2.1.0] - 2026-12-04

### Added

- **Clock bubble.** While music or a timer has the island, the clock moves into a round bubble on its right (hours over minutes). Hover it to see the date; click it to open Home. It's on by default (Settings → Behavior).
- **Timer bubble.** A timer running while music plays gets its own bubble on the island's left, with its ring and the time left. Hover it to see when it ends (or how much is left while paused); click it to open the Timer page.
- The bubbles split off the island and merge back like drops of liquid. Hovering one only widens it, without opening the island.

### Changed

- Music holds the island only while it plays. About two seconds after it stops, the island goes back to normal, or to a running timer (resume the music from Home).
- The combined music + timer pill is gone: the timer bubble replaces it.
- Timer digits roll in the direction the time moved: up when you add time (± buttons, scroll wheel, +1 min), down as it counts down.
- Smaller, tidier type in the bubbles: the minutes sit a step below the hour.

## [2.0.0] - 2026-12-04

The first release of v2: [Dynamic Island v1](https://github.com/riziry/DynamicIsland) (C# / WPF) rebuilt from scratch with a Rust core, a Qt 6 Quick (QML) interface drawn on the GPU, and a small C++ bridge. It keeps v1's features, settings, data folder and look. See [Coming from v1](docs/install.md#coming-from-v1) for the full picture.

### Added

- **Real audio visualizer.** The Media page's equalizer bars follow what is actually playing (a live spectrum of the system audio), and the page has a volume slider with mute.
- **Floating To-do.** Pop the list out of the island into its own always-on-top window. Push or fling it into a screen edge and it tucks into a slim tab that shows how many tasks are open.
- **Morphing transitions.** The To-do card leaves from and returns into the island's shape, and the Home clock shrinks into the closed pill as the island closes.
- **Single-file installer** (`DynamicIsland-Setup-v<version>.exe`) for your Windows user, with no admin rights, plus a portable zip. The installer updates an existing copy in place and keeps your settings.
- **Scripting:** `--install` sets the app up without the wizard, and new `--ipc` commands (`todotoggle`, `todoclear`, `closesettings`, `closesetup`, `game`, `gameact`).
- License and third-party notices (Qt, the bundled fonts, the MinGW runtime) in the download.

### Changed

- Updates now come from this repository's releases ([riziry/FluxIsland](https://github.com/riziry/FluxIsland/releases)). v1 won't offer v2 as an update.
- The download is self-contained (it includes the Qt 6 runtime) instead of a single `.exe` that relied on .NET Framework.

---

## v1 (C# / WPF)

Dynamic Island v1 is the original app: native WPF, a single `.exe` that runs on the .NET Framework built into Windows. It lives in its own repository, [riziry/DynamicIsland](https://github.com/riziry/DynamicIsland), and is no longer developed; v2 replaces it and reads the same settings, to-dos and chats. Its releases are listed here for the full history.

### [1.2.0] - 2026-11-26

#### Added

- **Images in AI chat.** Attach photos to a message by dropping them on the open chat or pasting them from the clipboard; they show as thumbnails above the message box. Photos dropped on the open AI page become attachments instead of Shelf items.
- **Content motion.** Content glides out from the centre with the pill, and rows cascade in as the island opens. Toggle it with *Content motion* in Settings.
- **Blocks: swap with Next.** Trade the falling block for the next one, once per block (the Next preview dims once the swap is used).
- `--ipc show <page>` opens the island without taking keyboard focus (for screenshots while the PC is in use).

#### Changed

- Scrolling areas and panels lay out better on the pages.

### [1.1.0] - 2026-11-20

#### Added

- **Linux-style Win keys** (Settings → Shortcuts, off by default): Win+1…9 switch workspaces (virtual desktops, created on demand), Win+Shift+1…9 send the window there, Win+Enter opens a terminal, Win+F files, Win+B the browser, Win+Q closes the window, and Win+Space or Win+/ opens the launcher. The terminal, file manager and browser can be changed, and *Follow the moved window* switches along with it. Nothing in Windows is changed: turning it off gives the keys straight back.
- Search in Settings (Ctrl+F).
- An *Open on GitHub* card in Settings → About.
- A new app icon: a dark rounded tile with the island pill and a green "live" dot.

#### Changed

- The Settings window has a frosted-glass look: translucent tints over the acrylic backdrop.

#### Fixed

- Some app icons (Firefox's, for one) came out upside down.

### [1.0.1] - 2026-11-19

#### Added

- **Self-updater.** Settings → About shows the version and checks this app's GitHub releases; *Update* downloads the new version and restarts. A check also runs at start (it can be turned off), and a new version is announced on the island once.
- After an update, the island says *Updated to v…* (or that the update didn't apply).
- `--ipc update [check|install]` and `--ipc quit` for scripts.

### [1.0.0] - 2026-11-19

The first release.

- **On the closed island:** live activities (the playing song with artwork and an animated waveform, a running timer, or both), an idle clock and date, system events (volume and brightness with a draggable bar, charging and battery, Wi-Fi / Ethernet, Bluetooth, displays, microphone mute, clipboard copies, track changes), notifications from other apps (grouped per app, click to bring the app forward), Do not disturb with a summary afterwards, and smart visibility (a tiny tab over fullscreen video and games, or when a window sits under the island).
- **Pages:** Home, Media, AI chat (Claude, Gemini or GPT, through the official CLIs or an API key, with Markdown replies), Timer, To-do, Shelf, System, and Games (Blocks, Sudoku, Mines, Merge). Choose which pages show and in what order.
- **Launcher** (Alt+Space): apps, a calculator, websites, and web search with `?term`.
- **Wallpaper picker:** your local folder, plus Wallhaven, Konachan, Unsplash and Bing's images of the day, with Wallhaven filters and four fit modes.
- **Also:** Caffeine, a dozen themes (or one from your wallpaper, or your own colours), the bundled Inter and JetBrainsMono Nerd Font, spring animations with adjustable speed, global hotkeys, a setup wizard that can install the app for your user (Start menu, *Start with Windows*, Apps & features), an uninstaller, and a hidden easter egg in Settings.

[Unreleased]: https://github.com/riziry/FluxIsland/compare/v3.0.0...HEAD
[3.0.0]: https://github.com/riziry/FluxIsland/releases/tag/v3.0.0
[2.13.0]: https://github.com/riziry/FluxIsland/releases/tag/v2.13.0
[2.12.0]: https://github.com/riziry/FluxIsland/releases/tag/v2.12.0
[2.11.0]: https://github.com/riziry/FluxIsland/releases/tag/v2.11.0
[2.10.0]: https://github.com/riziry/FluxIsland/releases/tag/v2.10.0
[2.9.0]: https://github.com/riziry/FluxIsland/releases/tag/v2.9.0
[2.8.0]: https://github.com/riziry/FluxIsland/releases/tag/v2.8.0
[2.7.0]: https://github.com/riziry/FluxIsland/releases/tag/v2.7.0
[2.6.0]: https://github.com/riziry/FluxIsland/releases/tag/v2.6.0
[2.5.0]: https://github.com/riziry/FluxIsland/releases/tag/v2.5.0
[2.4.0]: https://github.com/riziry/FluxIsland/releases/tag/v2.4.0
[2.3.5]: https://github.com/riziry/FluxIsland/releases/tag/v2.3.5
[2.1.0]: https://github.com/riziry/FluxIsland/releases/tag/v2.1.0
[2.0.0]: https://github.com/riziry/FluxIsland/releases/tag/v2.0.0
[1.2.0]: https://github.com/riziry/DynamicIsland/releases/tag/v1.2.0
[1.1.0]: https://github.com/riziry/DynamicIsland/releases/tag/v1.1.0
[1.0.1]: https://github.com/riziry/DynamicIsland/releases/tag/v1.0.1
[1.0.0]: https://github.com/riziry/DynamicIsland/releases/tag/v1.0.0
