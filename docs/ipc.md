# Command line

A running island takes commands from the command line. That's handy for scripts, AutoHotkey, Task Scheduler, a Stream Deck button, or a build that should tell you when it's done.

```bat
FluxIsland.exe --ipc <command> [arguments]
```

- The command goes to the island that's already running. If none is, nothing happens and the exit code is `1`; otherwise it's `0`.
- Each argument is one word of the command line: quote an argument that has spaces in it (`--ipc event "Build done" "2 minutes"`). Commands that take free text (`todo`, `launcher`, `ai send`, …) join the rest of the line, so they need no quotes.
- The commands are the same as in v1 and every version since. A script written for one of them only needs the new exe name: `FluxIsland.exe` instead of `DynamicIsland.exe` (renamed in 2.7).
- A program can also send a command itself: a `WM_COPYDATA` message with `dwData` = `0x4649` and the UTF-8 parts joined by U+001F, to the window of class `FluxIslandMsgHost`.
- Starting `FluxIsland.exe` while it's already running (without `--ipc`) opens the island.

---

- [Opening and closing](#opening-and-closing)
- [Launcher and wallpapers](#launcher-and-wallpapers)
- [Timer and Focus](#timer-and-focus)
- [To-do and Shelf](#to-do-and-shelf)
- [AI chat](#ai-chat)
- [Games](#games)
- [Settings and the config file](#settings-and-the-config-file)
- [Toggles](#toggles)
- [Showing something on the island](#showing-something-on-the-island)
- [Testing and screenshots](#testing-and-screenshots)
- [The app itself](#the-app-itself)
- [Other flags](#other-flags)
- [Examples](#examples)

Pages are named `home`, `media`, `calendar`, `notifications`, `ai`, `timer`, `todo`, `shelf`, `system` and `games`.

## Opening and closing

| Command | Does |
|---|---|
| `toggle` | Open the island, or close it if it's open |
| `expand [page]` | Open it (on `page`, else where it would open on a click), pinned: it stays open until you close it |
| `show [page]` | Open it as a hover would: it closes when the pointer leaves |
| `page <page>` | Open it on that page |
| `collapse` | Close it |
| `dismiss` | Take the event on screen away |

`expand todo` while the To-do list is popped out brings its window forward instead.

## Launcher and wallpapers

| Command | Does |
|---|---|
| `launcher [text]` | Open the launcher, with `text` already typed (`launcher /budget` searches files only) |
| `wallpaper [local\|online]` | Open the wallpaper picker, on that tab |
| `wallsearch <words>` | Open the online tab and search for `words` |
| `shortcuts` | Show every keyboard shortcut on the island (also `?` or F1 in the open island) |
| `run <name>` | Run one of [your commands](config.md#your-own-commands) from the config file |

## Timer and Focus

| Command | Does |
|---|---|
| `timer <seconds>` | Start a countdown (`timer 300` = 5 minutes); it ends any Focus session |
| `timer <words>` | A countdown said in words, with a name if you like: `timer tea 4 min`, `timer half an hour`, `timer until 5pm` (the name shows on the Timer page and in the note when it ends) |
| `timer toggle` | Pause or resume |
| `timer cancel` | Stop it |
| `timer focus` | Start a Focus session (lengths and rounds from Settings or the [config file](config.md#timer)) |
| `timer skip` | Focus session: go to the next phase now, quietly |
| `timer next` | Focus session: end this phase now, as if its time had run out (chime and note) |

## Media

| Command | Does |
|---|---|
| `media playpause` | Play or pause what's playing (`media toggle` too) |
| `media next` | The next song |
| `media prev` | The previous song (`media previous` too) |

They act on the player the Media page shows, like its buttons. In demo mode (`FLUX_DEBUG=1` and `FLUX_DEMO_MEDIA`) they switch between the two made-up songs.

## To-do and Shelf

| Command | Does |
|---|---|
| `todo <text>` | Add a to-do |
| `todotoggle <n>` | Tick to-do number `n` on or off (0 is the first) |
| `todoclear` | Remove the completed to-dos |
| `shelf <path> [path …]` | Put files or folders on the Shelf |
| `shelf clear` | Empty the Shelf |

## AI chat

| Command | Does |
|---|---|
| `ai` | Open the AI page |
| `ai new` | Start a new chat |
| `ai send <text>` | Open the AI page and send `text` |
| `ai attach <image> [image …]` | Attach images to the next message, and open the page |

## Games

| Command | Does |
|---|---|
| `game [blocks\|sudoku\|mines\|merge\|menu]` | Open the Games page, on that game |
| `gameact <action> [right]` | Run a game action as a click or key would: `blocks:drop`, `merge:move:1`, `mines:cell:40` (`right` = right-click), `sd:pad:5`, … |

## Settings and the config file

| Command | Does |
|---|---|
| `settings [section]` | Open Settings, on a section |
| `settings-search <words>` | Open Settings and search for `words` |
| `closesettings` | Close Settings |
| `setup [step]` | Open the setup wizard (on step 0–7) |
| `closesetup` | Close the wizard without marking setup as done |
| `set <key> <value>` | Change one setting: its [config file](config.md) name (`set island:scale 1.2`, `set appearance:style notch`) or its `settings.json` name (`set Scale 1.2`). It's saved and written into the config file. Lists can only be set in the file. An animation moment takes its whole line: `set animations:bump off`, `set animations:pages on, 0.8, , fade` (an empty line hands it back to its parent). |
| `theme <palette>` | Switch the palette (`tokyonight`, `nord`, `wallpaper`, `custom`, …) |
| `config` | Read the config file again now (it also reloads by itself when saved) |
| `config open` | Open the config file in your editor |

Settings sections: `general`, `look`, `size`, `visibility`, `mouse`, `motion`, `events`, `pages`, `media`, `tools`, `ai`, `launcher`, `extensions`, `shortcuts`, `advanced`, `about`. Older and everyday names work too: `theme` and `appearance` open *look*, `notifications` opens *events*, `animation` opens *motion*, `weather` and `home` open *pages*, `timer`, `todo` and `shelf` open *tools*, `hotkeys` opens *shortcuts*, `config` opens *advanced*. `about` also checks for updates.

## Extensions

See the [extensions guide](extensions/README.md). `<id>` is an extension's id (its manifest's `id`).

| Command | Does |
|---|---|
| `ext load <id>` · `ext unload <id>` | Turn an extension on or off (as Settings → Extensions does) |
| `ext reload [id]` | Look for extensions again; with an id, build its QML again from its files |
| `ext dev <folder>` | Load the extension in `folder` as one being written: it's reloaded every time you save a file in it |
| `ext new <id> [page\|float\|game\|helper\|template]` | Make a starter extension (`template`: the full one, with a README and a release workflow), load it as one being written, open its folder |
| `ext open <id>` | Its page (or, without one, its floating window) |
| `ext float <id>` | Open its floating window |
| `ext game <id> <game>` | One of its games on the Games page |
| `ext folder [id]` | Open its folder (none: the folder installed extensions live in) |
| `ext install <owner/repo[@branch][/folder]>` | Get one from GitHub and read it: Settings → Extensions opens on what it can do, and installs it only if you trust it |
| `ext import [folder]` | Import one from a folder on your PC (no folder: Windows' folder picker): it's copied and read, and Settings asks as for one from GitHub |
| `ext update [id]` | Update one installed from GitHub; without an id, look for updates |
| `ext remove <id>` | Remove an installed one (what it kept stays) |
| `ext debug [on\|off]` | Debug mode for writing extensions (`extensions:debug`; no argument: switch it) |
| `ext log <id>` | Settings → Extensions on its page, at its log |
| `ext settings <id>` | Settings → Extensions on its page, at its settings |
| `ext sdk` | Write the Flux SDK's files for editors and open their folder |

From a terminal, without a running island: `FluxIsland.exe --ext new <id> [page|float|game|helper|template]`, `--ext sdk [folder]` (the SDK for editors; with an extension's folder, its `.qmlls.ini` too), `--ext install <target> [--trust]` (prints what a read of it found; installs only with `--trust`), `--ext import <folder> [--trust]` (the same, from a folder), `--ext update [id] [--trust]`, `--ext remove <id>`, `--ext list`, `--ext path`.

## Toggles

| Command | Does |
|---|---|
| `caffeine [on\|off]` | Keep the PC awake (no argument: switch it) |
| `dnd [on\|off]` | Do Not Disturb (no argument: switch what shows). Off while Windows' own is on (and followed) leaves it on, and the note says so |
| `winkey <action>` | Run a Linux-style Win-key action: `terminal`, `files`, `browser`, `close` (the window in front), `launcher`, `desk<N>` (go to virtual desktop N), `move<N>` (move the window in front to desktop N) |

`dnd` sets the island's own switch, like `set notifications:do_not_disturb true`; while `notifications:follow_windows` is on, Windows' Do not disturb turns it on too.

## Showing something on the island

| Command | Does |
|---|---|
| `event [title] [subtitle]` | Show a note on the island, for as long as system events stay (Settings → Notifications). Quote a title or subtitle with spaces. |
| `welcome` | Show the welcome greeting |
| `party` | The easter egg |

## Testing and screenshots

| Command | Does |
|---|---|
| `simulate <kind>` | Show a sample event: `volume`, `brightness`, `charging`, `track`, `notify`, `urgent` (stays until clicked), `drop` |
| `fs on\|off` | Act as if a fullscreen app is up (`on`) or not (`off`); anything else goes back to detecting it |
| `minipeek [off]` | Make the mini tab peek for 4 seconds (`off` stops it) |
| `miniping` | Ping the mini tab in the accent color |
| `snap <folder> [name]` | Save every visible window as a cropped PNG with transparency (`<folder>\<name>-<window>.png`). Only when the app was started with `FLUX_DEBUG=1`. See [development.md](development.md#screenshots-and-the-video). |
| `record <folder> [seconds]` | Save the island window every frame for that long (10 s by default, at most 120) as `<folder>\frame-00001.png`, …, uncropped with transparency, plus `frames.txt` with each frame's time in ms. For video; `tools/media/` turns a recording into the README media. Only with `FLUX_DEBUG=1`. |

## The app itself

| Command | Does |
|---|---|
| `update` | Check GitHub for a newer version. A newer one gets a note on the island (once per version), Settings → About shows the result, and a failed check goes to `error.log`. |
| `update install` | Download the newer version, install it and restart |
| `quit` | Save and quit |

## Other flags

| Flag | Does |
|---|---|
| `--silent` | Start without the "Flux Island is on" note (start with Windows uses it) |
| `--install [--desktop \| --no-desktop] [--no-startup]` | The setup wizard's Install step without the wizard: copies the app to `%LOCALAPPDATA%\Programs\FluxIsland`, adds the Start menu and Apps & features entries, a desktop shortcut with `--desktop` (one that's already there stays unless `--no-desktop`), and points start-with-Windows at the installed copy unless `--no-startup`. An install from before 2.7 (`DynamicIsland`) is moved over: data folder, start-up entry, Apps & features entry, old folder removed. Exit code 0 on success. |
| `--uninstall` | Remove the installed app (asks whether to keep your data) |

The installer (`FluxIsland-Setup-v<version>.exe`) takes `--silent` too: it installs without questions or windows.

## Examples

A build that tells you when it's done (in a `.bat` file):

```bat
call build.bat
if %errorlevel%==0 (
    FluxIsland.exe --ipc event "Build finished" "All good"
) else (
    FluxIsland.exe --ipc event "Build failed" "See the console"
)
```

AutoHotkey v2: a Focus session on F9, and the launcher with a web search on Ctrl+F9:

```ahk
F9:: Run('FluxIsland.exe --ipc timer focus')
^F9:: Run('FluxIsland.exe --ipc launcher ?')
```

PowerShell: add every line of a text file as a to-do:

```powershell
Get-Content .\tasks.txt | ForEach-Object { & FluxIsland.exe --ipc todo $_ }
```

A scheduled task at 22:00 that dims things down for the night:

```bat
FluxIsland.exe --ipc set notifications:do_not_disturb true
FluxIsland.exe --ipc theme oled
```

`FluxIsland.exe` here is the installed copy (`%LOCALAPPDATA%\Programs\FluxIsland\FluxIsland.exe`); use the full path if that folder isn't on your `PATH`.
