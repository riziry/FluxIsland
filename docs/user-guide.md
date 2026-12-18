# User guide

Everything Flux Island does, and how to use it. New here? The [README](../README.md) has the short
version and the download. Making it look and behave your way is in [Make it yours](customizing.md).

- [The closed island](#the-closed-island)
- [More than one screen](#more-than-one-screen)
- [Pill or notch](#pill-or-notch)
- [The pages](#the-pages)
- [Floating To-do and AI chat](#floating-to-do-and-ai-chat)
- [Launcher](#launcher)
- [Wallpaper picker](#wallpaper-picker)
- [And also](#and-also)
- [Mouse and touchpad](#mouse-and-touchpad)
- [Keyboard shortcuts](#keyboard-shortcuts)
- [Setting up the extras](#setting-up-the-extras)
- [Comfort: motion, screen readers, battery](#comfort-motion-screen-readers-battery)
- [Settings](#settings)
- [Where your data lives](#where-your-data-lives)

---

## The closed island

<p align="center">
  <img src="screenshots/pill-idle.png" width="201" alt="Closed and idle: the date and time">
  &nbsp;&nbsp;
  <img src="screenshots/pill-music-timer.png" width="358" alt="Music with a timer running: the line being sung on the island, the timer in a bubble on the left, the clock in a bubble on the right">
</p>

- **Live activities**: the playing song (artwork, and bars that move with the music), a running
  timer, or both at once. When nothing is going on, an idle clock and date.
  - While music or a timer has the island, the clock splits off into a round bubble on its right
    (hours over minutes). Hover it to see the date and the weather; click it to open Home. In notch
    style the bubble is a small notch of its own, hanging from the screen edge.
  - A timer running under music gets its own bubble on the left, with its ring and the time left.
    Hover it to see when it ends; click it to open the timer.
  - Music keeps the island only while it plays. A couple of seconds after it stops, the island goes
    back to normal (resume it from Home).
  - With lyrics on (see [Media](#the-pages)), the line being sung shows on the music pill too: each
    new line rolls up into place, and between lines the pill shows the song's title.
- **System events**: volume and brightness (drag the bar to change them), charging and battery
  levels, Wi-Fi/Ethernet, Bluetooth devices, displays, microphone mute, clipboard copies and track
  changes.
- **Privacy dots**: a green dot while an app uses the camera and an orange one while an app uses the
  microphone, like a phone's status bar. A short note names the app when it starts.
- **Notifications from other apps**: WhatsApp, Discord, browsers, mail, or anything else that shows
  a Windows notification. You get the app icon, the sender and two lines of the message. Several
  messages from the same app are grouped on one card with a counter. Click a card to bring the app
  forward. (Windows has to allow it once: see [Setting up the extras](#notifications-from-other-apps).)
- **Do not disturb**: holds app notifications and gives you a summary when you turn it off.
  `Ctrl+Alt+Q`, the island's menu or Home's moon chip switch it. It also goes on while Windows' own
  Do not disturb is on (Focus assist on Windows 10, or a focus session); Settings → Notifications
  → *Follow Windows' Do not disturb* turns that off.
- **Smart visibility**: tucks into a tiny tab over fullscreen video and games, or when a window sits
  under it.

## More than one screen

The island sits on your main screen. Settings → Size & position → *Screen* puts it on another one,
or lets it move:

- **A screen of your choice**, by name. While that screen isn't connected (a laptop away from its
  dock), the island waits on the main screen and goes back when it returns.
- **Where the pointer is**: it moves to the screen you point at, a moment after you get there.
- **Where you're working**: it moves to the screen of the window in front.

When it moves, it rises into the top edge and drops onto the new screen (the `screen` animation in
Settings → Animation). It never moves while it's open. Settings opens on the island's screen. In the config file:
`island:monitor = primary | mouse | active | 2 | <part of a screen's name>` (numbers count from the left).

<p align="center">
  <img src="screenshots/event-notify.png" width="485" alt="A Discord message shown on the island">
  <br>
  <img src="screenshots/event-volume.png" width="399" alt="Volume event with a draggable bar">
  <img src="screenshots/event-charging.png" width="399" alt="Charging event in notch style, with the battery level">
</p>

## Pill or notch

The island floats just below the top of the screen as a pill, or hangs from the screen edge as a
notch, its bubbles hanging beside it as small notches of their own. Switching morphs one into the
other: the island rises to the edge, squares its top corners and grows its shoulders. Settings →
Appearance → *Style*.

<p align="center"><img src="screenshots/pill-notch.png" width="413" alt="Notch style: the island, singing along, and its two bubbles hanging from the top edge of the screen"></p>

## The pages

Hover or click the island to open it. Swipe on the touchpad, scroll over the page dots, or press
← → to change page. You choose which pages show and in what order (Settings → Pages & Home); a
hidden page still opens from a Home shortcut or a hotkey. [Extensions](customizing.md#3-with-extensions)
can add pages of their own.

| Page | What it does |
|---|---|
| **Home** | Greeting, clock, battery, the weather (type a city in Settings → Pages & Home; from Open-Meteo, no account needed), a "Now" card (running timer, what's on the calendar within the hour, the playing song, today's next entry or to-do) and up to 5 shortcuts you choose. Click the date for the Calendar. |
| **Media** | Artwork, title, artist, the source app, a seek bar that shows the time under the pointer, play/pause/skip, a volume slider (click the speaker to mute), blurred ambient artwork, a record that turns beside the artwork, and equalizer bars that follow the actual audio. **Lyrics** (the Lyrics button; from LRCLIB, no account needed): the words scroll with the song and the line being sung lights up; drag or wheel to read ahead, click a line to jump there, and nudge a song's timing with − / + if its lyrics run early or late. Works with any app that shows media controls in Windows. |
| **Calendar** | **Week** (a strip of the week and the picked day's list) or **Month** (a grid). Add in plain words, in English or Indonesian: `lunch 12:30`, `gym every monday 7am`, `dentist tomorrow 3pm`, `call mom in an hour`, `rent on the 15th`, `review next month`, `standup every other monday`, `movie tonight at 8`, `rapat besok jam 3 sore`, `bayar kos tanggal 15`; the field reads back where it will land as you type. Reminders show on the island 10 minutes ahead. Everything stays on your PC: nothing is synced with Google or Outlook. |
| **Notifications** | The notification center: app notifications the island received (also while Do Not Disturb held them back) and calendar reminders, newest first, with a dot on the dock while some are unread. Click one to bring its app to the front, × to remove it, or Clear all. |
| **AI chat** | Claude, Gemini or GPT. Sign in through the official CLIs in your browser, or use an API key. Markdown replies (tables, code blocks with copy, task lists…), with the model name under every answer. |
| **Timer** | A ring you set like a kitchen timer: drag its knob round (one turn is an hour), scroll, use − / +, or pick a quick start. Or type it in the field under the Timer / Focus switch, in plain words: `tea 4 min`, `half an hour`, `25`, `until 5pm`, `masak mie sejam`; the field says how it reads it, Enter starts it, and a name (`tea`) shows on the page, on the timer bubble and in the note when it ends. **Focus** mode runs focus and break rounds back to back (25 / 5 min, four rounds and a long break by default; all adjustable), with the whole session drawn round the ring and a chime at each change. |
| **To-do** | Add, edit in place, tick off, drag to reorder, *Undo* a delete. Give a task a date as you type it (`pay rent friday`, `call bank tomorrow 9am`, `renew lease in 2 months`) or with the calendar button on its row: dated tasks show on the Calendar and remind you. The field says when it will be due as you type. A task can repeat: `water plants every monday`, `vitamins every morning`, `review every other friday`; ticked off, it comes back on its next day instead of being done. Pop it out into a [floating window](#floating-to-do-and-ai-chat). |
| **Shelf** | Drop files on the island to park them, and drag them out later (Copy or Move). The **Clipboard** tab keeps your last 40 copies, pictures and screenshots too (up to 12): click one to copy it again, drag it out as a .txt or .png, or pin it to the Shelf. Passwords stay hidden behind dots until you press the eye, and a picture an app marks private isn't kept. Kept in memory only, never saved. |
| **System** | CPU, memory and disk gauges that change colour under load, a CPU history chart, uptime and process count. |
| **Games** | Blocks, Sudoku (three levels), Mines and Merge, with best scores kept, plus the games your extensions bring. Past four games the row scrolls sideways. |

<table>
  <tr>
    <td align="center"><img src="screenshots/home.png" width="400" alt="Home page: greeting, clock, battery, a running timer in the Now card and five shortcuts"><br><sub>Home</sub></td>
    <td align="center"><img src="screenshots/media.png" width="400" alt="Media page: artwork, title, artist, seek bar, controls and volume over blurred artwork"><br><sub>Media</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/media-lyrics.png" width="400" alt="Media page with lyrics: the line being sung lit up between the lines before and after it"><br><sub>Media, with synced lyrics</sub></td>
    <td align="center"><img src="screenshots/calendar.png" width="400" alt="Calendar page, week view: the week as a strip with dots, and today's list"><br><sub>Calendar (week)</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/calendar-month.png" width="400" alt="Calendar page, month view: the month as a grid with a dot under each day that has something on it"><br><sub>Calendar (month)</sub></td>
    <td align="center"><img src="screenshots/notifications.png" width="400" alt="Notifications page: messages and a calendar reminder, newest first, with Clear all"><br><sub>Notifications</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/timer.png" width="400" alt="Timer page counting down with a ring, Pause, +1 min and Reset"><br><sub>Timer</sub></td>
    <td align="center"><img src="screenshots/focus.png" width="400" alt="Timer page in a Focus session: round 1 of 4, the session's plan along the top, Pause, Skip and End"><br><sub>Focus session</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/todo.png" width="400" alt="To-do page: open tasks, some with a date, and a progress bar"><br><sub>To-do</sub></td>
    <td align="center"><img src="screenshots/shelf.png" width="400" alt="Shelf page: two pictures and a text file parked on the island, with Copy or Move"><br><sub>Shelf</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/ai.png" width="400" alt="AI chat page with provider tabs, model picker and suggestions"><br><sub>AI chat</sub></td>
    <td align="center"><img src="screenshots/system.png" width="400" alt="System page: CPU, memory and disk gauges and a CPU history chart"><br><sub>System</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/games.png" width="400" alt="Games page: Blocks, Sudoku, Mines and Merge, with an extension's game peeking in from the right"><br><sub>Games</sub></td>
    <td align="center"><img src="screenshots/sudoku.png" width="400" alt="Sudoku in the Games page"><br><sub>Sudoku</sub></td>
  </tr>
</table>

## Floating To-do and AI chat

- The **pop-out** button on the To-do page (or at the top of AI chat) lifts it out of the island
  into its own window that stays on top of other apps. Drag it by its header, resize it from its
  edges; it remembers where it was. AI chat's window is the same conversation as on the island:
  drop images on it to attach them, and *Back to island* puts it back.
- **Tuck it away**: drag the window into the left or right screen edge and keep pushing a little
  (it squeezes and glows), or fling it toward an edge. It becomes a slim tab there: "To-do" with
  your open-task count, or "AI chat" with dots while a reply is being written.
- **Get it back**: click the tab or pull it out. `Ctrl+Alt+T` and `Ctrl+Alt+C` bring them back too.

<p align="center">
  <img src="screenshots/todo-float.png" width="300" alt="The floating To-do window">
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="screenshots/todo-tab.png" alt="Tucked into a screen edge: a slim tab with the To-do label and the open-task count">
</p>

## Launcher

Press **Alt+Space** to search installed apps and your files, calculate (`12*7`), start a timer
(`5 min`, `1h30`, `90s`, `five minutes`, `5 menit`; with a name or an end after the word *timer*:
`timer 10 min pasta`, `timer until 5pm`), open websites, or search the web with `?term`.

- **Your schedule**: `schedule dentist tomorrow 3pm` (or `remind me to call mom at 6`, `jadwal rapat
  besok jam 3 sore`) puts it on the calendar, and `todo pay rent friday` adds a to-do with that
  date. The result spells out the day and time before you press Enter.
- **Files and folders** show under the apps that match, found by name. Type `/` first to search
  only files. The launcher keeps its own list of the names in your Desktop, Documents, Downloads,
  Pictures, Music, Videos and OneDrive (or the folders you choose in Settings → Launcher &
  wallpapers); nothing leaves your PC.
- **Your own commands** from the [config file](customizing.md#your-own-commands-and-shortcuts)
  show up here too: type the name and press Enter.

<p align="center">
  <img src="screenshots/launcher.png" width="627" alt="The launcher answering 12*7 = 84">
  <br>
  <img src="screenshots/launcher-schedule.png" width="627" alt="The launcher reading schedule dentist tomorrow 3pm as a calendar entry for tomorrow at 15:00">
</p>

## Wallpaper picker

`Ctrl+Alt+W`, or Wallpapers in the island's right-click menu.

- **Local**: your wallpaper folder, with the current one marked. Shuffle, or switch the folder.
- **Online**: Wallhaven, Konachan (safe only), Unsplash and Bing's images of the day. Click one to
  download and apply it.
- **Wallhaven filters**: General / Anime / People and SFW / Sketchy / NSFW chips (NSFW needs your
  Wallhaven API key, see [below](#wallhaven-nsfw)).
- Fit modes: Fill, Fit, Center, Span.

## And also

- **Caffeine**: keeps the PC and screen awake while it's on.
- **Themes**: a dozen palettes, a theme from your wallpaper, or your own colours. See
  [Make it yours](customizing.md#themes-and-colors).
- **Smooth motion**: spring animations everywhere, with adjustable speed (or off), and pages that
  slide, cross-fade, stack or zoom.
- **Quick to start**: the island builds only what its first frame shows; the other pages are
  built when you first open them.
- **What's new**: after an update, a note on the island opens Settings → About, which lists what
  changed in this version (turn the note off there, or `general:whats_new = false`).
- **Setup wizard** on first start (run it again from the tray menu → *Setup wizard…*), and a hidden
  easter egg somewhere in Settings.

## Mouse and touchpad

| Do this | To |
|---|---|
| Hover or click the island | Open it (hover can be turned off: Settings → Mouse & touchpad) |
| Hover the clock or timer bubble | See the date and weather, or when the timer ends |
| Click the clock or timer bubble | Open Home, or the Timer page |
| Swipe on the touchpad, scroll over the page dots, or press ← → | Change page |
| Hover the page dots | See every page as an icon dock; click one to jump there |
| Right-click the island (or the tray icon) | The menu: Settings, Wallpapers, Keyboard shortcuts, Do not disturb, Setup wizard, Quit |
| Scroll over the closed island | Change the volume |
| Middle-click the island | Play / pause |
| Drop files on the island | Add them to the Shelf |
| Click an event or notification | Act on it (open the app, the page…) |
| Esc | Close the island |

## Keyboard shortcuts

All of them can be changed in Settings → Shortcuts, or in the config file's `hotkeys` section.

| Shortcut | Action |
|---|---|
| `Ctrl+Alt+I` | Open / close the island |
| `Alt+Space` | Launcher |
| `Ctrl+Alt+C` | AI chat |
| `Ctrl+Alt+T` | To-do |
| `Ctrl+Alt+Y` | Timer |
| `Ctrl+Alt+P` | Pause / resume the timer |
| `Ctrl+Alt+M` | System page |
| `Ctrl+Alt+H` | Shelf |
| `Ctrl+Alt+W` | Wallpaper picker |
| `Ctrl+Alt+D` | Dismiss the current event |
| `Ctrl+Alt+S` | Settings |
| `Ctrl+Alt+Q` | Do not disturb on / off |

Inside the open island: `1`–`8` jump to a page, `Space` plays/pauses (or pauses the timer), and
`?` or `F1` shows every shortcut on the island (also *Keyboard shortcuts* in the island's menu, or a
shortcut of its own in Settings → Shortcuts). These keys reach the island once it has the keyboard:
opened with `Ctrl+Alt+I` (or another shortcut), or, after a hover opened it, once you click an empty
spot on it. A hover never takes the keyboard, and neither does pressing a button on the island, so
playing a song never steals your typing.
Games have their own keys (Blocks: ← → ↑ ↓ Space P; Sudoku: 1–9, arrows, Backspace).

## Setting up the extras

### Notifications from other apps

The island reads the Windows notification center. Windows has to allow it once: **Windows
Settings → Privacy & security → Notifications → Let apps access your notifications** (on). An app
only shows up on the island if its own Windows notifications are on. In Settings → Notifications
→ *Apps* you can hide the message text and mute apps.

### AI chat

Settings → AI chat:
- **Browser sign-in** (recommended): uses your own Claude, Google or ChatGPT account through the
  official CLI. If the CLI is missing, *Sign in* installs it first.
- **API key**: paste a key instead. Keys are encrypted for your Windows user (DPAPI).
- **System instructions**: tell the assistant how to answer, for every provider.

### Lyrics and weather

Both are off until you turn them on, and need no account: **lyrics** with the Lyrics button on
the Media page (from LRCLIB), **weather** by typing a city in Settings → Pages & Home (from
Open-Meteo).

### Wallhaven NSFW

Wallhaven only returns NSFW results to a signed-in account:
1. On wallhaven.cc → Settings → **Browsing**, allow NSFW.
2. Copy your API key from Settings → **Account**.
3. Paste it in Settings → Launcher & wallpapers → *Online (Wallhaven)* → *API key*, then turn on
   the **NSFW** chip in the picker.

NSFW thumbnails are blurred until you hover them (this can be turned off).

## Comfort: motion, screen readers, battery

- **Calm motion** (Settings → Animation → *Comfort*): nothing bounces, flashes or shakes, pages
  fade instead of sliding, and the extras (confetti, the light show) stay off. It only ever turns
  animations down. The island also follows Windows' own switch (Windows Settings → Accessibility →
  Visual effects → *Animation effects*): while that's off it moves calmly, or not at all, as you
  choose there.
- **Screen readers**: Narrator, NVDA and JAWS read each note and notification aloud as it comes
  (not volume or brightness; Settings → Notifications → *Read notes aloud*). Settings' switches,
  sliders and menus are named after their rows, and the page dock reads as tabs.
- **Saving power** (Settings → Advanced → *Saving power*): while Windows' energy saver is on (or on
  battery, or always, as you choose), the island pauses the sound bars and the audio capture behind
  them, turns off the blurred artwork, the album glow and the turning record, and calms its motion.
  Each of the three has its own switch. In the config file: the `power` section.

## Settings

Open Settings from the island's right-click menu, the tray icon, the Home shortcut, or
`Ctrl+Alt+S`. The search box (`Ctrl+F`) finds any option by what it says.

<p align="center"><img src="screenshots/settings.png" width="675" alt="Settings, Appearance section: a preview of the island closed and open, and the theme palettes"></p>

| Group | Sections |
|---|---|
| | General (your name, start with Windows, the greeting) |
| Island | Appearance (theme, style, corners, background, border, font, with a live preview) · Size & position (and which screen) · Visibility & clock · Mouse & touchpad · Animation (calm motion, speed, springiness, page transitions and each animation on its own, with a live preview) · Notifications (and screen readers) |
| Pages | Pages & Home (where it opens, page order, Home shortcuts, weather) · Media · Timer, To-do & Calendar · AI chat · Launcher & wallpapers · Extensions |
| System | Shortcuts · Advanced (saving power, renderer, config file, data folder, how each page loads, setup) · About (version, updates, what's new) |

Everything here is also in a plain text file: see [Make it yours](customizing.md).

## Where your data lives

`%APPDATA%\FluxIsland\`:
- `fluxisland.conf`: the [config file](config.md), the settings you can edit by hand.
- `settings.json`: all settings. API keys are DPAPI-encrypted.
- `todos.json`, `schedule.json`: your to-dos and calendar entries.
- `notifications.json` and `notify-icons\`: the notification center (Settings → Notifications →
  Clear empties it).
- `ai-chat.json`: the current AI conversation.
- `extensions\`, `extension-data\`: installed extensions, and what each keeps.
- `error.log`, `crashes\`: what went wrong, for [troubleshooting](troubleshooting.md).
- `*.bad-<date-time>.json`: a data file the island couldn't read, renamed rather than overwritten
  (see [troubleshooting](troubleshooting.md)).

Downloaded wallpapers go to your wallpaper folder (by default `Pictures\Wallpapers`). Back up the
folder (or just `fluxisland.conf`) to keep your setup.
