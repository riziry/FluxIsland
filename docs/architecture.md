# Architecture

How Flux Island is put together, for anyone changing its code. For building and testing it, see [development.md](development.md).

- [The three layers](#the-three-layers)
- [Threads](#threads)
- [How state reaches the screen](#how-state-reaches-the-screen)
- [Inside the core: subsystems and the coordinator](#inside-the-core-subsystems-and-the-coordinator)
- [One change, end to end](#one-change-end-to-end)
- [The QML side](#the-qml-side)
- [The bridge](#the-bridge)
- [Storage](#storage)
- [Adding things](#adding-things)
- [Rules that keep it fast](#rules-that-keep-it-fast)

---

## The three layers

```
 Windows (media sessions, audio, notifications, power, Bluetooth, network, hotkeys, IPC …)
        │ services (src/services/), each on its own thread
        ▼
 ┌────────────────────────────────────────┐   slices (JSON)     ┌──────────────────┐
 │ Rust core                              │ ──────────────────▶ │ C++ bridge       │
 │  src/features/    subsystems + state   │                     │ cpp/             │
 │  src/controller/  the coordinator      │ ◀────────────────── │ flux_qt_bridge.dll │
 └────────────────────────────────────────┘   actions           └────────┬─────────┘
                                                                          │ Backend.*
                                                                          ▼
                                                                ┌──────────────────┐
                                                                │ Qt Quick (QML)   │
                                                                │ qml/             │
                                                                └──────────────────┘
```

- **The Rust core** owns every bit of state and everything that talks to Windows. It never draws.
- **The C++ bridge** (`cpp/`, built into `flux_qt_bridge.dll` and loaded at runtime) runs Qt, exposes the core's state to QML as the `Backend` object, hands QML's actions back to Rust, and does the Win32 work an always-on-top overlay needs (click-through, no focus stealing, staying above the taskbar).
- **QML** (`qml/`) draws everything and animates it. It holds no state of its own beyond what's on screen (hover, an animation in flight): what to show always comes from a slice.

### Where things are

| Path | Contents |
|---|---|
| `src/main.rs` · `src/win_msg.rs` · `src/ipc.rs` | Entry point, single-instance guard, the hidden Win32 window for hotkeys, clipboard, power and IPC |
| `src/features/` | The subsystems, one file each, each owning its state and building its slice (see [below](#subsystems-srcfeatures)) |
| `src/controller/` | The coordinator: holds the subsystems and the island's navigation (`shell.rs`), routes background events (`events/`) and QML actions / `--ipc` (`actions/`, one file per prefix) to them, publishes slices (`publish.rs`, `island_view.rs`), runs the adaptive tick (`tick.rs`) and the config file's hot reload (`config_sync.rs`) |
| `src/services/` | Media sessions and the audio visualizer, volume, brightness, battery, Bluetooth, network, the notification listener, hotkeys, camera / microphone use |
| `src/extensions/` | Extensions on disk: manifests, the registry, what each keeps, starters, the SDK files, helper programs, installs from GitHub |
| `src/ai/` · `src/markdown.rs` | Claude / Gemini / GPT through their CLIs or APIs, DPAPI key storage, usage limits, Markdown for replies |
| `src/launcher/` · `src/dragdrop.rs` | App index, file search, calculator, timer lengths, local and online wallpapers, drag and drop, file pickers |
| `src/games/` | Blocks, Sudoku, Mines, Merge (one file each), their keys and actions, the Games slice |
| `src/store/` · `src/config/` · `src/theme.rs` · `src/motion.rs` · `src/physics.rs` | Settings, to-dos and calendar on disk; the config file (its keys in `schema.rs`, parser, write-back, watcher); palettes and wallpaper colors; the animation moments; spring physics |
| `src/weather.rs` · `src/lyrics.rs` · `src/when.rs` | Open-Meteo, LRCLIB, and plain-words dates ("tomorrow 3pm") |
| `src/installer.rs` · `src/updater.rs` · `src/migrate.rs` · `src/app_info.rs` | Per-user install / uninstall, the GitHub release updater (with rollback), the move from before the 2.7 rename, version and name |
| `cpp/` · `src/qt.rs` | The Qt bridge: the `Backend` object and `image://flux/` provider, window plumbing (click-through, no-activate focus, topmost), the tray, the C API Rust calls, screenshots |
| `qml/` | The UI: the island window, closed pill, toasts, dock, Settings, the setup wizard, the floating windows and their edge tabs, `pages/`, `settings/` (one file per section), `island/` (the pages carousel), `overlays/`, `components/`, and `sdk/Flux` (what extensions import) |
| `extensions/` | The example extensions and the template (also what `--ext new` copies) |
| `build.rs` · `build.ps1` · `build.bat` · `release.bat` · `setup/` | Native build (bridge, resources), Qt runtime deployment, release packaging, the single-file installer |
| `tools/` | `qml-smoke/` (every screen offscreen, fails on any QML error), `media/` (the README's pictures and video), `make-icon.ps1` |
| `fonts/` · `third-party/` | Bundled fonts with their licenses · notices for what ships in the release |

## Threads

- **The main thread** runs Qt's event loop. The bridge calls into Rust on it: `on_ready` once, `on_tick` on a timer, `on_action` for each QML action. All app state lives on this thread, so it needs no locks.
- **Services** (`src/services/`: media sessions, audio, brightness, Bluetooth, network, notifications, privacy, hotkeys …) run on their own threads, or on Windows callbacks. They never touch the app's state: they send an `AppEvent` through an `EventSink` (a channel), which also wakes the main thread.
- **Workers** for slow jobs (weather, lyrics, wallpaper lists and thumbnails, AI replies, CPU temperature, app icons, the launcher's file index) are plain threads that send their result back as an `AppEvent` the same way. Each result carries a generation number (`gen`), so an answer to a question that's no longer current (another song, another city) is dropped.

The tick is adaptive: 16 ms while a game needs it, 50 ms while something is on screen (the island open, a toast, the mini tab, a hover), 100 ms while lyrics ride on the pill, 200 ms when idle. Events wake the main thread at once whatever the tick, one wake for a burst of them.

## How state reaches the screen

**Slices, down.** The core publishes its state as 18 JSON objects ("slices"). Each becomes a property of `Backend` in QML; a property changes only when its slice is published again.

| Id | `Backend.` | Built by | What's in it |
|---|---|---|---|
| 0 | `theme` | `features/theme.rs` | Palette colors, fonts, motion settings (`motion.moments`: every animation moment resolved, from `src/motion.rs`) |
| 1 | `settings` | `controller/publish.rs` | Every setting, plus lists and statuses Settings shows |
| 2 | `island` | `controller/island_view.rs` | The closed pill (mode, size, bubbles, privacy dots, lyric line), the open island (page, size), Home |
| 3 | `activeEvent` | `features/toasts.rs` | The toast on screen |
| 4 | `media` | `features/media.rs` | The playing song, its position, volume |
| 5 | `timer` | `features/timer.rs` | The countdown and the Focus session |
| 6 | `todos` | `features/todos.rs` | The to-do list |
| 7 | `shelf` | `features/shelf.rs` | Shelf files and clipboard history |
| 8 | `stats` | `features/system.rs` | System page gauges |
| 9 | `ai` | `features/ai_chat.rs` | The chat, models, provider status, usage |
| 10 | `games` | `src/games/` | The active game's board |
| 11 | `launcher` | `features/launcher.rs` | Query, results, frequent and all apps |
| 12 | `wallpapers` | `features/wallpapers.rs` | Local and online pictures, filters |
| 13 | `windows` | `features/windows.rs` | Which windows are open, installer and updater state |
| 14 | `lyrics` | `features/lyrics.rs` | The song's lyrics (the Media page works out the current line itself) |
| 15 | `calendar` | `features/calendar.rs` | The Calendar page: the month's 42 cells, the picked day's entries, what's next |
| 16 | `notifications` | `features/notif_center.rs` | The notification center: kept notifications (each with its day, for the page's sections), unread count |
| 17 | `extensions` | `features/extensions.rs` | Extensions ([extensions](extensions/README.md)): every one found (for Settings), and the loaded ones' pages, floating windows, games, and per extension its settings, data and reload count (`ext`) |

Publishing costs a JSON round trip and re-evaluates every binding on that property, so big slices (island, timer, media) are pushed when something visible changed, not on every tick.

**Per-extension channels, beside the slices.** Three things about one extension travel by a channel of their own, so they wake only that extension's QML (or only Settings), not every binding on the `extensions` slice:

| Channel | Rust → bridge | QML | What |
|---|---|---|---|
| Helper state | `qt::set_ext_state` | `Backend.extState(id)`, `extStateChanged(id)` | `ext.state`: what its helper program publishes |
| Helper messages | `qt::emit_ext_message` | `extMessage(id, name, data)` | `ext.message(name, data)` |
| Log | `qt::ext_log` (its helper's lines, starts and stops) | `Backend.extLog(id)`, `extLogErrors(id)`, `extLogAdd`, `extLogClear`, `extLogText`, `extLogChanged(id)` (at most 4/s) | Each extension's log, kept in the bridge (200 lines). Its QML's errors and `console.*` reach it in the bridge itself: an always-installed Qt message handler (`cpp/c_api.cpp`) routes a message whose file (or text) is under a loaded extension's folder (`routeExtLog`). Not in the slice on purpose: the extension's own QML binds to that slice, so an error re-raised by every slice update would feed itself. In debug mode an error is also dispatched as `extensions:error` (queued) for a toast |

**Actions, up.** QML calls `Backend.dispatch("prefix:name", payload)`. The controller routes it by prefix to one file in `controller/actions/`:

| Prefix | File | Actions |
|---|---|---|
| `island:` `clipboard:` `event:` `osd:` | `island.rs` | hover, hoverOpen, leaveCollapse, click, middleClick, wheelVolume, pin, openPage, collapse, escape, spaceKey, dragEnter, dragLeave, dropFiles, rect · suppressSelf · dismiss · drag |
| `page:` `home:` `tray:` | `pages.rs` | go, index, step · tile · open, launcher, wallpapers, settings, wizard, dnd, caffeine, quit |
| `media:` `lyrics:` | `media.rs` | playPause, prev, next, seek, nextSession, setVolume, toggleMute · nudge, nudgeReset |
| `timer:` | `timer.rs` | adjust, set (the dial), preset, start, pauseToggle, addMin, cancel, mode, focusAdjust, focusStart, skip |
| `todo:` | `todo.rs` | add, toggle, edit, delete, clearDone, undo (the last delete or clearDone back), move ({from, to} within its group), schedule, float, floatGeom, tuck, untuck |
| `cal:` | `calendar.rs` | select, pick (a day, in the week view), step (a week / a month), view, month, today, preview, add, edit, delete |
| `notif:` | `calendar.rs` | open, dismiss, dismissApp, clear, seen |
| `shelf:` `clip:` | `shelf.rs` | setMode, toggleKeep, copyPaths, clear, remove, open, reveal, dragOut · copy, reveal, remove, clear, toShelf, dragOut |
| `ai:` | `ai.rs` | send, cancel, newChat, clearError, setProvider, setMethod, cycleMethod, setModel, fetchModels, fetchUsage, signIn, updateCli, setApiKey, checkStatus, pickImages, attachPaths (dropped on the floating window), removeImage, toggleBig, openUrl, float ({value, open}), floatGeom, tuck, untuck |
| `game:` | `games.rs` | action, key, extOver (an extension's game ended a round) |
| `ext:<id>:` `extensions:` | `ext.rs` | An extension's `ext` object: store, setting, openSettings, send, openPage, float, floatGeom, tuck, untuck, game, toast, notify, run · Settings → Extensions: load, reload, openFolder, install, update, checkUpdates, remove, new, sdk, show (its page at a tab), showLog, setting (on or off), pick (a folder/file setting), error (debug mode's toast, from the bridge) |
| `launcher:` | `launcher.rs` | query, moveSel, setSel, exec (-1: nothing picked), openApp, browseAll |
| `wall:` | `wallpaper.rs` | setTab, setProvider, setSort, search, toggleCat, togglePurity, loadMore, retryOnline, downloadOnline, applyLocal, shuffleLocal, cycleFit, openFolder, browseFolder, openPage |
| `settings:` | `settings.rs` | set, open, close, section, and the Settings window's buttons (reset…, toggle…, movePage, setHotkey, setMoment, resetMoments, …) |
| `wizard:` `updater:` | `setup.rs` | open, setStep, install, finish · check, install |

`--ipc` commands ([ipc.md](ipc.md)) go through `controller/actions/ipc.rs`; many simply dispatch the same action.

**Signals** for one-off moments that aren't state: `partyTriggered`, `miniPingTriggered(color)`, `shakeTriggered`, `focusInputRequested(target)`, `settingsSearchRequested(query)`.

**Images** go through an image provider: Rust stores a picture under a key (`qt::set_image("media_art", …)`) and QML shows `image://flux/media_art?v=3`. The `?v=` revision changes when the picture does, so QML reloads it then and only then.

## Inside the core: subsystems and the coordinator

The core has two halves with one rule between them: **a subsystem owns its state; the coordinator owns none of theirs.**

### Subsystems (`src/features/`)

Each file is one part of the island, with its state in a struct whose fields are private:

| File | Owns |
|---|---|
| `toasts.rs` | The toast on screen, the queue behind it, priorities, `ToastEvent` and its builder |
| `presence.rs` | Fullscreen / overlap detection results and the mini tab (peek, reveal) |
| `media.rs` | The playing song: snapshot, position between reports, who holds the pill, artwork revision |
| `lyrics.rs` | LRCLIB lookups and their cache, timing nudges, the line on the closed pill |
| `timer.rs` | The countdown and Focus sessions |
| `weather.rs` | Home's weather reading and when to fetch the next |
| `power.rs` | The battery reading and the low / critical / charging notes |
| `privacy_dots.rs` | Which apps use the camera and microphone |
| `notifications.rs` | App notifications: muting, Do Not Disturb, the listener's status |
| `toggles.rs` | Caffeine and party mode |
| `ai_chat.rs` | The AI page: the chat service, streaming, model and usage caches, attachments |
| `launcher.rs` | The launcher's query, results and selection, the index of installed apps, and the file index (when it's built and refreshed) |
| `wallpapers.rs` | The picker: local folder, online lists, downloads, the wallpaper's color seed |
| `clipboard.rs` | Clipboard history and the "Copied" note |
| `shelf.rs` | The Shelf's file list (cached: thumbnails are slow) |
| `windows.rs` | Settings / setup wizard / floating To-do windows |
| `system.rs` | The System page's stats |
| `pages.rs` | The page registry (`PageInfo`: the built-in pages, then the loaded extensions'; each one's label, icon, height, width, keyboard, and its default `PageLoad`: build start/near/visit, release seconds, preload, async; `effective_load` lays the user's `pages:build` / `release` / `precompile` lists over it, and the island slice's `pages[].load` carries the result to each `PageSlot`), page order, hidden pages, Home's shortcuts |
| `extensions.rs` | Extensions: what was found (`src/extensions/`: manifests, folders, the starter, the dev-folder watcher), which run, their data (`ext.store`), their floating windows, reloads, the Extensions slice |
| `todos.rs` | To-do edits (due dates too) and the To-do slice |
| `calendar.rs` | The Calendar page's month and picked day, what's on each day, reminders, Home's next-up card |
| `notif_center.rs` | The notification center: the kept list (notifications.json, icons in notify-icons), unread |
| `theme.rs` | Theme tokens, fonts and the Theme slice |

How a subsystem talks to the rest:

- **What it needs comes in as arguments**: the settings (`&AppSettings`), the time (`now: Instant`), facts about the island (`island_open: bool`), an `&EventSink` to start a worker. It never sees `AppController`, and no file in `features/` mentions it.
- **What it wants done elsewhere goes back as a return value**: `bool` for "something on screen changed, publish me", or a small type that says what happened (`Route` for where a toast goes, `FocusStep`, `PowerUpdate`, `LyricsFollow`, a `ToastEvent` to show).
- **It builds its own slice** (`fn slice(&self, …) -> Value`), so what QML sees of it is in the same file as the state.
- **It has its own unit tests**, which need nothing but the struct.

Long-running services (`src/services/`) and libraries (`src/lyrics.rs`, `src/weather.rs`, `src/when.rs` (dates and times typed in words), `src/ai/`, `src/launcher/` with its app index, file index, calculator and timer lengths, `src/games/`) stay separate from the subsystems that use them: `features/lyrics.rs` decides *when* to look lyrics up and what to do with them; `src/lyrics.rs` knows *how* to ask LRCLIB.

### The coordinator (`src/controller/`)

`AppController` holds one of each subsystem plus three things of its own:

- `Shell` (`shell.rs`): the island's navigation (open or closed, pinned, hovered, the page, the overlay) and its window handles. Opening and closing touch many subsystems, so they live here.
- `Services` (`services.rs`): the handles for asking services things (set the volume, seek, register hotkeys).
- `Schedule` (`tick.rs`): when the periodic jobs last ran, the debounced settings write, the current tick rate.

| File | What's in it |
|---|---|
| `mod.rs` | The struct, `new()`, and queries that span subsystems (`want_mini`, `lyrics_on_pill`, `ordered_pages`) |
| `tick.rs` | `on_ready`, `on_tick` (each subsystem gets its turn, then the tick rate is chosen), `on_action` |
| `publish.rs` | One `push_*` per slice: ask the subsystem, hand the JSON to the bridge. The Settings slice is composed here. |
| `island_view.rs` | The Island slice, the one view made from nearly every subsystem |
| `toast.rs` | `post_toast` (asks `Toasts::route`, then shows, queues, pings or drops), OSDs, battery notes, the welcome |
| `media.rs` · `timer.rs` | Glue: lyrics follow the song; countdowns chime, ping and tell |
| `events/` | `AppEvent`s from services, one file per domain (the match is exhaustive: a new event won't compile until it has a home) |
| `actions/` | QML actions and `--ipc`, one file per prefix |
| `config_sync.rs` | The config file: start the watcher, hot reload, the "config file has a mistake" note |

A handler in `actions/` or `events/` stays short: read the payload, ask the subsystem that owns the state, publish what changed, and carry out what the subsystem handed back.

## One change, end to end

A new song starts playing in Firefox:

1. The media service (`services/media/`) notices on its thread and sends `AppEvent::MediaUpdated(snapshot)`.
2. `on_tick` (or the wake-up the event caused) drains the channel; `events/mod.rs` sends it to `events/media.rs`.
3. `MediaState::apply` takes the snapshot and answers `MediaChange { visible: true, new_track: true }`. The new artwork went to the image store with a new revision.
4. The handler publishes the Media and Island slices, and, since it's a new track and Settings shows song changes, asks `MediaState::track_toast` for the note and posts it.
5. `post_toast` asks `Toasts::route`: over a quiet fullscreen app it becomes a ping of the album color on the mini tab; with the island open it's dropped (song notes don't queue); otherwise `Toasts::show` puts it on screen and the ActiveEvent and Island slices go out.
6. On the next tick, `LyricsState::follow` sees a new song key and drops the old lyrics. With lyrics turned on, it starts a lookup on a worker 1.2 s later (quick skips aren't looked up), which answers with `AppEvent::LyricsLoaded`.
7. QML's bindings on `Backend.media`, `Backend.island` and `Backend.activeEvent` update, and the island springs to its new shape.

## The QML side

| Path | What it is |
|---|---|
| `Main.qml` | Creates the windows: the island, Settings, the wizard, the floating To-do and its morph overlay |
| `IslandWindow.qml` | The always-on-top island: its shape (springs), shadow, rim, bubbles, the closed pill and the open stage |
| `ClosedPill.qml` · `EventToast.qml` · `PageDock.qml` | What the closed island shows · toasts · the page dots / icon dock |
| `island/ExpandedStage.qml` | The open island's page carousel |
| `pages/` | One file per page; `pages/games/` one per game board |
| `overlays/` | The launcher and the wallpaper picker |
| `settings/` | One file per Settings section, plus the live island preview |
| `Todo*.qml` | The floating To-do window, its edge tab, the shared card and the morph between island and window |
| `components/` | Shared pieces: `IslandShape`, `LiquidBubble`, `RollingText`, `CascadeBeats`, `RoundedImage`, `FluentIcon`, setting rows, buttons, sliders … |

Conventions worth knowing before touching a page:

- **Lists that are re-published often** (most slices) bind `model: arr.length` and read `arr[index]` in the delegate, or sync a keyed `ListModel` with `components/listsync.js`. Binding a model straight to a slice's array rebuilds every row on every push (flicker, lost hover, no row animations).
- **Motion comes from `components/Motion.qml`** (a singleton): lengths `Motion.instant` · `fast` · `normal` · `slow` · `emphasis`, curves `Motion.enter` · `exit` · `move` · `settle` · `wave` · `pop`. They follow Settings (the speed scales them, *Animations off* makes them 0, *Springy* off turns `pop` into a plain ease) and the config file's `animation` lengths. A one-off length goes through `Motion.ms(n)` (or `Motion.ms(n, floor)`), never a bare number or a bare `Easing.OutCubic`: those ignore all of that.
- **Animation moments** are the animations people notice on their own (the bump when a note arrives, the shine, page changes …). Each can be switched off and given a pace, curve and style (Settings → Animation, the config file's `animations`; the list and the inheritance live in `src/motion.rs`). An animation that belongs to one asks `Motion` by name: `enabled: Motion.enabled("shine")`, `duration: Motion.dur("shine", 760)` (a length as designed; `Motion.paced(name, ms)` for one that already follows the speed), `easing: Motion.curve("shine", Easing.InOutCubic)` (the designed curve as the fallback), `Motion.style(name)`, `Motion.strength(name)`, `Motion.pace(name)` for springs. A new moment is a row in `motion::MOMENTS` (its parent, whether a curve applies, its styles); the config file, its docs and the Settings switch helper pick it up from there.
- **Pages in the carousel** sit in `ExpandedStage.qml`'s `PageSlot`, which builds the page when it's first needed and does the transition (slide, fade, stack or zoom: `Motion.pageTransition`); a page only lays out its content.
- **Text whose width changes inside a Layout** sizes with `implicitWidth`, not `width`.
- **Images with rounded corners** use `RoundedImage.qml`: `clip: true` on a rounded Rectangle clips square.

## The bridge

| File | What it does |
|---|---|
| `cpp/qt_bridge.h` | The C API both sides share, and the `IslandBridge` class QML sees as `Backend` |
| `cpp/bridge.cpp` | The image provider, the tick timers, QML → Rust dispatch, slices from Rust, the visualizer levels, window drags, the clipboard |
| `cpp/c_api.cpp` | The `extern "C"` functions Rust calls: run the app, slices, signals, ticks, tray state, screenshots, wake, quit |
| `cpp/island_window.cpp` | Window behaviour on Windows: click-through outside the island and its bubbles (hit testing), keyboard focus, staying topmost, overlay windows, cursor and screen info |
| `cpp/tray.cpp` | The tray icon and its menu (also the island's right-click menu) |
| `src/qt.rs` | The Rust side of that API: `set_slice`, `set_image`, the `emit_*` signals, `QtHandler` |

`build.rs` compiles every `cpp/*.cpp` and bundles `qml/` into the DLL as a Qt resource. With `FLUX_DEV_QML=1` the app loads `qml/` from disk instead.

## Storage

`src/store/` reads and writes `%APPDATA%\FluxIsland\` in v1's formats (so v1 data carries over): `settings.json` (every setting; API keys DPAPI-encrypted by `store/secure.rs`), `todos.json`, `schedule.json` (the calendar's entries), `ai-chat.json`; the notification center keeps its own `notifications.json`. `src/config/` lays the hand-editable `fluxisland.conf` over the settings and writes changes back into it; see [config.md](config.md). Settings are saved on change; sliders and other rapid changes are debounced (`Schedule::save_due`).

## Adding things

**A setting**
1. A field in `AppSettings` (`src/store/settings.rs`) with its default, and its `settings.json` name.
2. A row in `src/config/schema.rs` so the config file knows it, then `FLUX_WRITE_DOCS=1 cargo test config_reference_is_current` to update [config.md](config.md).
3. A row in the Settings section it belongs to (`qml/settings/`); it sends `settings:set` with the JSON name.
4. If changing it must refresh something more than the usual slices, a case in `set_setting` (`actions/settings.rs`) and in `after_settings_changed` (`config_sync.rs`, for config file edits). Values changed by dragging need the cheap path there, or every mouse move rewrites `settings.json` and every slice.

**A subsystem**
1. `src/features/<name>.rs`: a struct with private fields, methods that take what they need and return what changed, a `slice()` if it has a page, unit tests. Add it to `features/mod.rs`.
2. A field for it in `AppController` (`controller/mod.rs`) and its construction in `new()`.
3. Its slice, if it's a new one: a `SliceId` in `src/qt.rs`, a property and its storage in `cpp/qt_bridge.h` / `bridge.cpp`, and a `push_*` in `publish.rs` (also in `push_all_slices`).
4. Its events: an `AppEvent` variant in `src/services/mod.rs` and a home in `events/mod.rs`'s match.
5. Its actions: a prefix in `dispatch_qml_action` and a file in `actions/`.
6. Its work on the tick, if any, in `on_tick`; and a reason to tick faster in `choose_tick_rate` if it animates.

**A toast:** build it with `ToastEvent::system(key, priority, duration_ms).glyph(..).accent(..).title(..).subtitle(..)` (or `ToastEvent::new` for another kind) and `self.post_toast(ev)`. The key matters: a newer toast with the same key replaces the one on screen in place.

**An `--ipc` command:** a case in `handle_ipc` (`actions/ipc.rs`) and a row in [ipc.md](ipc.md). Prefer dispatching an existing action over a second copy of its logic.

**A page:** a row in `BUILT_IN` (`features/pages.rs`: label, icon, height, min width, keyboard) and its `ALL_PAGES` key, a `PageSlot` in `qml/island/ExpandedStage.qml` (named by `url`), and its page file. Everything that asks "is this a page?" goes through the registry (`AppController::page_known`), which also holds the loaded extensions' pages; they come in through `features/extensions.rs`, never by editing these lists ([extensions](extensions/README.md)).

**Something users can run** (a page, a tile, a hotkey action): the user's own commands from the config file (`commands { … }`, kept in `AppSettings::commands`, never in `settings.json`) run through one place, `run_user_command` (`actions/mod.rs`), which the launcher, Home tiles, hotkeys and `--ipc run` all call. `launcher::parse_command_line` decides what a line is (link, path, program + arguments, `>` terminal). A new built-in name for a tile or hotkey must not collide with users' command names: `config::reserved_name` reserves the hotkey ids and Home tile ids.

## Rules that keep it fast

The island is an always-on transparent window, so every animated frame costs a full repaint. These rules took an idle island with music playing from about 10 % of a CPU core to about 3 %:

- No endless animations on the island. Something moves only while there's a reason.
- No live blurs next to anything that animates: shadows and glows use `RectangularShadow` (one quad), not `MultiEffect` blur.
- The rounded clip layer is on only while the island is open or changing shape.
- The equalizer's audio capture runs only while bars are on screen and music plays.
- Slices are published when something visible changed: the media service re-sends a snapshot every second, the timer pushes when its shown second changes, Home's progress at ~4 Hz.
- Before adding an effect, check that it doesn't repaint every frame while nothing moves.

While nothing happens, the island should cost next to nothing, including the work it starts elsewhere. Measured per thread on a Wi-Fi laptop with a 100 Hz screen, idle took about 2 % of a core, ~850 thread wake-ups a second, and a `netsh` started every 3 s. What keeps it down:

- **Wait for Windows to say something changed; don't ask on a timer.** The network watcher (`services/net_bt.rs`) reads the adapters when Windows reports an address or route change (`NotifyUnicastIpAddressChange`, `NotifyRouteChange2`), plus once a minute as a safety net. It starts `netsh` for the Wi-Fi name only after such a change, never on a timer. A worker with nothing to do sleeps until it's needed: the visualizer thread parks until bars come on screen.
- **Poll cheaply where Windows has no event.** The notification listener's change event is documented as broken for desktop apps, so the list is polled. A poll costs one call plus an id per notification. A notification's app is looked up once, when it's new: that lookup crosses processes (~1.5 ms each) and used to run for every notification on every poll. The poll runs every 1.5 s whenever the screen can be seen, and about every 4.5 s only while nobody can see it (`services::nobody_watching`: the session locked or the display off, both heard by the message window). Never "no input for a while": someone watching a video touches nothing and still sees every notification.
- **Don't send what didn't change.** The media service says "nothing playing" once, not every 0.9 s.
- **One wake per burst.** `EventSink::send` wakes the main thread only if no wake is already on its way (`services::WAKE_PENDING`; `drain_events` clears it before draining), so a burst of events costs one tick. A window drag's many `WindowTopologyChanged` events become one `update_topology`.
- **No vblank thread.** Qt's Direct3D backend runs a time-critical thread per screen that waits for every refresh for as long as the app runs, drawing or not (~100 wake-ups a second on a 100 Hz screen, plus the GPU driver's, up to ~1 % of a core). `flux_qt_run` sets `QT_D3D_NO_VBLANK_THREAD=1` unless it's already set. Qt then times update requests itself, and the render thread still presents on vsync. In a test with Qt's `qml.exe`, an animation got the same 100 frames a second with steadier gaps. Programs started from the island inherit its environment, so this switch is taken out again after the island's first frame, and the Qt paths `qt.rs` sets (`QT_PLUGIN_PATH`, `QML_IMPORT_PATH`, `QML2_IMPORT_PATH`) right after `engine.load`, once Qt has read them. Another Qt app started from the island would otherwise look in this Qt's plugins first.
- Measure with per-thread CPU time **and context switches** (`NtQuerySystemInformation` gives both), and match threads to their owners by name (`GetThreadDescription`) or creation order. Wake-ups matter as much as CPU time on a laptop, and child processes' costs don't show in the island's own numbers.

And for startup (on screen in ~450 ms, ~208 MB, measured before pages were built lazily):

- Build only what the first frame shows. The open island's pages are `PageSlot`s (`qml/island/ExpandedStage.qml`): Home is built at start; any other page the first time the open island is on it (at once, so the frame that shows it has it) or next to it (across frames, an asynchronous `Loader`). Once built, a page stays. In the QML test harness this took creating the island's window from ~400 ms to ~45 ms (573 items instead of 2,885).
- **Compile only what's built.** A type written inline (`Component { MediaPage {} }`) is compiled with the file that names it, even if it's never built. So the pages, the launcher and wallpaper overlays and the floating windows are named by file (`url:` / `source:` / `setSource`), and each is compiled the first time it's built. Compiling at start took ~72 → ~40 ms with a warm cache, and ~285 → ~115 ms on the first start after an update (empty cache). A page named by file gets its context from the slot, so unqualified names reach the `PageSlot`'s properties first: keep pages to their own names and `Backend` (`qmllint` lists the unqualified ones).
- **The background preload compiles; it doesn't build.** From 3 s after start, one page every 0.3 s in dock order (off with `pages:preload`). Building them ahead held ~20 MB for pages that may never open (compiling them, ~8 MB); a page compiled ahead builds on its first visit in ~2–14 ms, about a frame.
- **Settings builds one section.** Each section sits in a `SectionSlot` (`SettingsWindow.qml`) and is built the first time it's opened. A search builds the rest across frames and reads each one's words as it arrives; "Nothing matches" waits for all of them. A section shows by its own `shown` (`win.showSec` with its keywords), never by `item.visible`, which reads false while the slot is hidden. The first open went from ~350 ms and 3,662 items to ~140 ms and 282.
- **A window that exists costs a render thread and a graphics device** (~15–25 MB and ~15–20 threads with this GPU driver), even hidden, while it has been shown. So Settings is let go after it has been closed for two minutes (`Main.qml`). The morph surface (`CardMorphOverlay.qml`) isn't shown until a card could ride it: a floating window is out, or the island is on the To-do page. Until its first frame is out, its hand-offs decline and the windows fall back to settling in place.
- The launcher overlay is built a few seconds after start (it takes the keyboard on Alt+Space, so it must be there); the wallpaper picker the first time it opens.
- To measure: the QML harness (`tools/qml-smoke`) on the normal platform with the windows moved off-screen. Load the bundled fonts first, as the bridge does. Without them, the first `Text` asking for the theme's font pays for a system-wide font fallback search (~250 ms) that the app never pays.
- A page built while it's already on screen still plays its entrance: `CascadeBeats` starts its clock in `Component.onCompleted`. A slice change can arrive half-applied (`isExpanded` before `currentPage`), so a `PageSlot` builds the page it's on straight away but checks again a moment later (`Qt.callLater`) before building a neighbour; otherwise opening the island on one page also builds the neighbours of the page it was on.
- Settings → Advanced → Performance shows this start's time to the first tick (`app_info::startup_ms`) and the memory in use, from the settings slice's `perf`.
- Nothing slow before Qt is up: `AppController::new` takes a few milliseconds. Work that can wait (the app list, the file index) goes to a thread or a later tick; results that rarely change are cached (the wallpaper's accent color, in `wallpaper-seed.txt`, keyed by the file's size and date: worked out again only for a new wallpaper).
- Fonts are loaded once, by file name, wherever they're found (`cpp/c_api.cpp`).
- With `FLUX_DEBUG=1`, `error.log` has a `startup +N ms …` line for each step, with the memory at that point (see [development.md](development.md#logs)).
