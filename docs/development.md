# Development

Working on Flux Island: the edit–build–test loop, the debug switches, the tests, and the traps worth knowing about. How the code is organised is in [architecture.md](architecture.md).

- [Setting up](#setting-up)
- [The loop](#the-loop)
- [Running your build](#running-your-build)
- [Debug switches](#debug-switches)
- [Logs](#logs)
- [Tests](#tests)
- [Checking a refactor didn't change anything](#checking-a-refactor-didnt-change-anything)
- [Trying QML without the app](#trying-qml-without-the-app)
- [Driving the app from the command line](#driving-the-app-from-the-command-line)
- [Screenshots and the video](#screenshots-and-the-video)
- [Traps](#traps)
- [Releasing](#releasing)
- [Crashes](#crashes)
- [CI](#ci)
- [The QML smoke test](#the-qml-smoke-test)

---

## Setting up

You need Rust with the GNU toolchain, Qt 6 for MinGW 64-bit, and the matching MinGW: see [Building from source](building.md). The build finds Qt under `%USERPROFILE%\Qt` or `C:\Qt`; set `QT_DIR` and `MINGW_BIN` if yours is elsewhere.

`cargo test` also needs MinGW's `bin` folder on `PATH` (for `dlltool`):

```powershell
$env:PATH = "$env:USERPROFILE\Qt\Tools\mingw1510_64\bin;$env:PATH"
```

## The loop

| You changed | Check it with |
|---|---|
| Rust | `cargo check`, then `cargo test --bin FluxIsland` |
| QML only | Start the app with `FLUX_DEV_QML=1` (it reads `qml/` from disk): restart it to see the change, no rebuild |
| C++ (`cpp/`) or the bridge API | A full build: `build.ps1 build` (debug) or `build.bat` (release) |
| Something you need to see running | `build.bat`, then start `FluxIsland.exe` in the repository folder |

`build.ps1` modes (run with `powershell -NoProfile -ExecutionPolicy Bypass -File build.ps1 <mode>`):

| Mode | Does |
|---|---|
| `check` | Type-check only |
| `build` | Debug build |
| `deploy-debug` | Debug build plus the Qt runtime next to it |
| `release` | What `build.bat` runs: closes the running island, release build, Qt runtime into `target\release`, copies `FluxIsland.exe` to the repository root, and updates an installed copy |
| `setup` | The installer (needs the release zip in `dist\`) |

`build.rs` caches the compiled bridge (`flux_qt_bridge.dll`) in `target\qt_cache` until the C++, the QML or the version changes, so Rust-only builds stay quick.

## Running your build

- Only one island runs at a time (a named mutex, shared with v1). Close the running one first: `FluxIsland.exe --ipc quit`. A second start just opens the running island.
- `FluxIsland.exe` in the repository root has no Qt next to it: it loads the bridge and the runtime from `target\release`.
- Point `APPDATA` at a scratch folder to run with throwaway settings, so your own aren't touched:

```powershell
$env:APPDATA = "$env:TEMP\flux-sandbox"; .\FluxIsland.exe
```

## Debug switches

Environment variables the app (or its tests) read:

| Variable | Does |
|---|---|
| `FLUX_DEBUG=1` | Writes trace lines to `error.log` (see [Logs](#logs)) and allows `--ipc snap` and `--ipc record` |
| `FLUX_QML_LOG=<file>` | Writes every Qt / QML message (warnings, binding loops, `console.log`) to that file |
| `FLUX_DEV_QML=1` | Loads `qml/` from the disk instead of the copy built into the bridge (start from the repository folder) |
| `FLUX_DEMO_MEDIA=1` · `none` | A made-up song with generated artwork instead of your real media sessions, with equalizer bars that follow a made-up beat instead of the PC's audio · nothing playing at all |
| `FLUX_DEMO_MEDIA_PAUSE=<file>` | With the demo song: paused while that file exists |
| `QT_DIR` · `MINGW_BIN` | Where Qt and MinGW are, when the build can't find them |
| `QT_D3D_NO_VBLANK_THREAD=0` | Brings back Qt's own vblank thread, which the island turns off to save idle wake-ups (see [Rules that keep it fast](architecture.md#rules-that-keep-it-fast)) |
| `FLUX_SIM_APPDATA` · `FLUX_SIM_OUT` | For `scenario_trace` and `dump_slices_for_qml_sims`: the data folder to read and where to write |
| `FLUX_TEMPLATE_OUT` | For `real_settings_round_trip`: where to write the generated config file |
| `FLUX_WRITE_DOCS=1` | For `config_reference_is_current`: rewrite the reference in [config.md](config.md) |

## Logs

Everything goes to `%APPDATA%\FluxIsland\error.log`: errors always, and with `FLUX_DEBUG=1` timestamped trace lines (`T`) too. Some that help:

| Trace | From |
|---|---|
| `privacy: camera [...] microphone [...]` | Every camera / microphone reading |
| `pill lyric Some(3) t=12.40 pos=12.118 "…"` | Each line the closed pill switches to, against the song's position (lyrics timing) |
| `lyrics: using …` | Which LRCLIB record a song got |
| `game fx …` | Each game effect sent to QML |
| `file index: FileIndex(20211 entries, 2302 folders, 416ms)` | Each time the launcher's file index is rebuilt |
| `online_walls loaded …` · `online_thumb ok …` | Wallpaper lists and thumbnails |
| `config: line 12: …` · `config reloaded: scale, …` | Config file problems and what a reload changed (written even without `FLUX_DEBUG`) |
| `startup +50 ms Qt up (on_ready) · private 43 MB` | The startup timeline: time since the process started and its private memory, at each step (settings loaded, controller built, each service, first slices, first tick = QML loaded) |
| `slow slice: island 7 ms` | A slice that took over 5 ms to build when every slice is published (startup, config reload) |
| `command github: https://github.com` | One of the user's commands running |

For QML problems, `FLUX_QML_LOG` catches what `error.log` doesn't: binding loops, `TypeError`s, missing properties.

## Tests

```powershell
cargo test --bin FluxIsland            # everything that needs no network, devices or setup
cargo test --bin FluxIsland timer      # only tests whose name contains "timer"
```

**Unit tests** sit next to the code they test. Each subsystem in `src/features/` has its own (toasts and their queue, the mini tab, track changes and the pause grace, lyrics lookups and the pill's line, Focus sessions, battery notes, privacy notes, …); the config file has parser, write-back and watcher tests; `services/media/clock.rs` replays the timelines Firefox really sends.

**`config_reference_is_current`** fails when the key reference in [config.md](config.md) no longer matches `src/config/schema.rs`. After adding or changing a key:

```powershell
$env:FLUX_WRITE_DOCS = "1"; cargo test --bin FluxIsland config_reference_is_current
```

**`qml_animations_go_through_motion`** and **`qml_asks_only_for_moments_that_exist`** (in `src/motion.rs`) read every QML file. The first fails on a length in plain milliseconds or a curve picked by hand (`Easing.Linear` excepted: clocks run at an even pace), which would ignore the speed setting, *Off* and the config file. The second fails on a moment name that `motion::MOMENTS` doesn't have, which would quietly play with the defaults. A line with a reason to differ says so: `// motion: fixed (…)`, like the confetti's gravity curves.

**Live probes** are `#[ignore]`d: they talk to the network, open a device or read what's playing. Run one by name with `-- --ignored --nocapture`:

| Probe | What it shows |
|---|---|
| `live_media_service` | The island's media service, as the app runs it |
| `live_raw_log` | Every change of the current player's raw timeline, as Windows reports it |
| `live_vs_player` | The island's song position against YouTube Music's own clock (read through UI Automation; the tab must be in front). `PROBE_SECS=60` sets how long. |
| `live_lyrics_candidates` | What's playing, every LRCLIB record the lookup sees for it, and the one it picks |
| `live_lyrics` · `live_weather` | One real LRCLIB / Open-Meteo request |
| `live_file_index` | Builds the launcher's file index of your folders: how many names, how long it took, and a search (`PROBE_FILES=<words>`) |
| `live_privacy_mic` | Opens the default microphone for a few seconds (the audio is thrown away) and prints what the watcher sees |
| `live_privacy_camera` | The camera activity monitor's reports for a few seconds (open the Camera app meanwhile) |
| `real_settings_round_trip` | Renders a config file from your real `settings.json` (read only) into `FLUX_TEMPLATE_OUT` and checks it reads back as the same settings |

```powershell
cargo test --bin FluxIsland live_lyrics_candidates -- --ignored --nocapture
```

## Checking a refactor didn't change anything

`scenario_trace` (`src/controller/scenario.rs`) drives a real controller through about 180 steps (QML actions, `--ipc` commands and service events: navigation, the timer and Focus, every kind of toast, media and lyrics, weather, launcher, AI, to-dos, Shelf, Settings, Do Not Disturb, fullscreen) and writes everything it would have sent to QML, every slice and signal in order, to `<FLUX_SIM_OUT>/trace.txt`. Clock text and ages are blanked and numbers rounded, so two runs of the same code give the same file.

To compare before and after a change:

1. Copy your data folder somewhere: `settings.json`, `todos.json`, `fluxisland.conf`. Each run writes to its copy, so use a fresh copy per run.
2. Get the code from before the change into its own folder (`git archive HEAD | tar -x -C <folder>`), with the same `scenario.rs` and `qt.rs`. Build it with its own `CARGO_TARGET_DIR`.
3. Run both, one right after the other (the idle pill's width follows the clock text, so runs minutes apart can differ):

```powershell
$env:FLUX_SIM_APPDATA = "<copy>"; $env:FLUX_SIM_OUT = "<out>"
cargo test --bin FluxIsland scenario_trace -- --ignored
```

4. Diff the two `trace.txt` files. A pure refactor leaves them identical, or differs only in pushes that happened in between and left the same final state.

`dump_slices_for_qml_sims` (`src/controller/sim_dump.rs`) writes every slice as a JSON file (`island.json`, `media.json`, …, and `island_open.json` with the island open on Home), for the QML sims below.

## Trying QML without the app

A QML file can run on its own in Qt's `qml.exe`, against a stand-in for `Backend`:

1. Copy `qml/` to a scratch folder.
2. Write a `mock/Backend.qml` (`pragma Singleton`, a `QtObject` with the slice properties, filled from `dump_slices_for_qml_sims` output, and a `dispatch()` that logs) and a `mock/qmldir` (`singleton Backend 1.0 Backend.qml`).
3. Add `import "../mock"` after the first `import QtQuick` of the copied files.
4. Run it: `QT_QPA_PLATFORM=offscreen` for logic and layout (`console.log` with `QT_FORCE_STDERR_LOGGING=1`), `grabToImage()` to save frames. The offscreen platform has no GPU effects (shadows, masks, `MultiEffect` draw nothing); for those, run on the normal platform with the window placed off-screen.

Click-level checks can use Qt's `qmltestrunner -input tst_*.qml` with the same mock (`QT_QUICK_CONTROLS_STYLE=Basic`, like the app).

## Driving the app from the command line

The [command line](ipc.md) puts a running island into any state, which beats clicking for repeatable checks:

```bat
FluxIsland.exe --ipc simulate notify     :: a sample toast of each kind
FluxIsland.exe --ipc fs on               :: pretend a fullscreen app is up (the mini tab)
FluxIsland.exe --ipc timer focus         :: a Focus session; timer next ends a phase now
FluxIsland.exe --ipc gameact blocks:drop :: a game action, as the UI would send it
FluxIsland.exe --ipc set island:scale 1.3
```

## Screenshots and the video

The pictures in `docs/screenshots/` and the video, README loop and banner in `docs/media/` are rendered by the app itself, from a demo profile, so they keep their transparency and nothing from your own PC (what's behind the windows, your media, notifications, clipboard, files) can get in.

**All of them at once** (`tools/media/`; needs Node, and a release build in `target\release`):

```bat
node tools\media\record.mjs %TEMP%\flux-media
node tools\media\render.mjs %TEMP%\flux-media --publish
```

- `record.mjs` needs your own island closed (only one runs at a time). It writes a demo profile to `<work>\appdata`: user "Sam", to-dos (some with dates), a week of calendar entries and a notification center list dated around today, lyrics on, three example extensions on (Habits with a few days ticked, Comet, Snake, copied from `extensions/examples`), and no notes from the real PC, no file index, weather, reminders or update checks. It starts a demo instance at 2x scale (`QT_SCALE_FACTOR=2`, `FLUX_DEBUG=1`, `FLUX_DEMO_MEDIA=1`) and plays the storyboard in `tools/media/jobs.mjs` while the island records itself (`--ipc record`, ~62 frames a second into `<work>\take`). Then it snaps what the take passes too quickly (AI, Media with and without lyrics, the month calendar, a Focus session, the Shelf with a few generated pictures, the launcher's calculator, the Habits page, the Games menu with the extensions' games, and Home in four palettes), and Settings at 1.5x (Appearance, Extensions, and Habits' own settings page), and quits the demo.
- Demo mode (`FLUX_DEMO_MEDIA`) plays two made-up songs (`src/services/media/demo.rs`) with generated artwork and their own timed words, so lyrics need no network; `--ipc media next|prev|playpause` and the Media page's buttons work on them, and the position stops while paused (`FLUX_DEMO_MEDIA_PAUSE=<file>` pauses while that file exists).
- `render.mjs` runs the jobs in `jobs.mjs` in headless Edge: `promo` (1080p60 H.264 MP4, captions, title and end cards), `readme` (the animated WebP loop), `stills` (the banner, the GitHub social card, and 2x screenshots cropped from steady moments of the take and from the snaps). Name one to run only that. `--publish` copies the results into `docs/media/` and `docs/screenshots/`.
- The logo and the calm graphite wallpaper behind the island come from `tools/media/brand.mjs`. The same mark is drawn by `tools/make-icon.ps1` (`FluxIsland.ico`) and `qml/components/BrandMark.qml` (Settings): change the three together.
- Nothing is downloaded or installed: Edge draws (canvas), encodes (WebCodecs, the software H.264 encoder: the hardware one was measured mislabeling its color range) and `mux.mjs` writes the MP4 and WebP containers.
- To change what's shown, edit `jobs.mjs`: the storyboard (seconds into the take, `--ipc` commands), the edit (which stretches of the take make the video), the camera zoom, the captions and the cards. Captions and zoom use take times, so they stay in step with the storyboard.

**One picture by hand:**

1. Start a demo instance: `FLUX_DEBUG=1`, `APPDATA` pointing at a folder with sample data (a made-up user name, a few to-dos, setup done), and `FLUX_DEMO_MEDIA=1` for the made-up song (or `none`). `QT_SCALE_FACTOR=2` gives 2x pictures. Close your own island first.
2. Put the island in the state you want with `--ipc` commands.
3. `FluxIsland.exe --ipc snap <folder> <name>` saves every visible window as a cropped PNG (`<name>-island.png`, `<name>-settings.png`, …, from each window's `objectName`). `--ipc record <folder> [seconds]` saves the island window every frame instead, uncropped, with `frames.txt` listing each frame's time.

Don't take Settings → About: it shows the data folder's path, with your Windows user name in it.

## Traps

- **Old Rust with new QML.** The repository-root `FluxIsland.exe` loads the bridge (`flux_qt_bridge.dll`, which carries the QML) from `target\release`. `build.rs` puts each new bridge there *before* the exe is compiled, and a plain `cargo build --release` refreshes it without copying the exe to the root (`build.ps1 release` / `build.bat` do). The exe and the bridge carry the same build id (`FLUX_BRIDGE_ID`), and every bridge ever built stays in `target\qt_cache\<id>\` (the newest 10): an exe whose id doesn't match `target\release` loads its own bridge from there instead. So a root exe started mid-build, or after a build that failed half-way, runs as the build it is, and the island says *This is an older build* when `target\release` holds a newer one. Only an exe with no bridge of its own anywhere stops with "its files don't belong together". If a running island holds the old bridge open, `build.rs` moves it aside (`qt_cache\replaced\`) instead of silently keeping it. When something is "still broken" after a change, check what the running process loaded: `(Get-Process FluxIsland).Modules` lists the files with their times, and `error.log` says when the exe used its own bridge.
- **An older island running.** Flux Island also holds the single-instance mutex of the islands before the rename (`DynIsland_SingleInstance`: v1, and v2 up to 2.6.0). Started while one of those runs, it asks it to quit over its old `--ipc` window, and says so if it doesn't. Only then does it move `%APPDATA%\DynamicIsland` (see `src/migrate.rs`).
- **Settings sliders fire on every mouse move.** A new slider setting needs the cheap path in `set_setting` (`actions/settings.rs`): only the slices that show it, and a debounced save. Otherwise dragging it rewrites `settings.json` and every slice on every move.
- **Firefox (and other browsers) report the song's timeline loosely**: sometimes blank for minutes, sometimes an old position re-sent. Never read the raw timeline elsewhere; `services/media/clock.rs` (`PlayClock`) is where those reports are judged.
- **A `color` in QML never equals a string** (`c !== "transparent"` is always true): test `c.a > 0` or use `Qt.colorEqual`.
- **A Loader's size lags its item's**: positioning a Loader by its own `implicitWidth` causes binding loops; measure `loader.item.implicitWidth`.
- **A Windows API newer than 1809 can't be imported.** An imported function Windows doesn't have stops the exe before `main`, with a loader error nobody can act on. Look newer ones up when they're needed (`create_activity_monitor` in `services/privacy.rs` does it for the camera monitor), so an older Windows only loses that feature. To see what the exe imports: `objdump -p FluxIsland.exe` (MinGW's). `compat.rs` turns a Windows older than 1809 away with a plain message.
- **A helper program is waited for with a time limit**: `proc::output_with_timeout`, never `Command::output()`, which waits as long as the program takes. The AI chat's CLI is stopped after five silent minutes.

## Releasing

1. Bump `version` in `Cargo.toml`: the app, the exe's version resource and the bridge all read it from there.
2. Move the CHANGELOG's *Unreleased* notes under the new version (`## [<version>] - <date>`). Settings → About shows that section as *What's new* (built into the exe, links made absolute to GitHub), so write it for people; the test `this_builds_changelog_has_its_version` fails while it's missing.
3. Run `release.bat`. It closes a running island, does a release build, checks the exe reports the new version, and writes `dist\FluxIsland-v<version>.zip` (the portable folder, with `LICENSE.txt` and the third-party notices) and `dist\FluxIsland-Setup-v<version>.exe` (the installer from `setup/`, with that zip built in). Before packing, it crashes the fresh build once on purpose in a throwaway data folder and stops unless the crash was written down (see [Crashes](#crashes)). Before the installer, it runs the updater's own check on the zip (`FluxIsland.exe --check-package <zip> <version>`: FluxIsland.exe, the bridge and the Qt runtime are there, and the exe says that version) and stops if the zip wouldn't pass, so a release installed copies can't take never goes out. The check prints the zip's SHA-256.
4. On GitHub, make a release tagged `v<version>` with both files. Installed copies find it through the updater (`REPO` in `src/app_info.rs`), which picks the release's `.zip`.

Pushing the tag also runs CI's `package` job (below), which builds the same two files on a clean Windows runner and keeps them as the run's artifacts: a second build to compare against, or the files to attach when your own PC isn't at hand. CI checks that the tag is the version in `Cargo.toml`. It doesn't publish anything.

### What the updater checks

`src/updater.rs`, from *Install update* to the new version running:

1. **The download.** No limit on how long it takes, only on a stalled connection (30 s without data). Its size must be the size GitHub lists for the asset, and its SHA-256 the `digest` GitHub lists (GitHub has published one for every asset since 2025; an older release without one is checked by size only, and `error.log` says so).
2. **The package** (`check_package`, the same code as `--check-package`): complete, and stamped with the release's version, which must be newer than the running one.
3. **The swap** (`swap_in`): every file that differs is replaced; a file in use moves aside to `.old` first. If anything fails half-way, everything moves back. What it did is written to `update-pending.txt` next to the exe.
4. **The restart, watched.** The old process closes its windows, lets go of the single-instance lock, starts the new build and waits up to 90 s (`relaunch_and_watch`). The new build's first tick (Qt and the QML loaded) removes `update-pending.txt` (`confirm_update`), and only then are the `.old` files deleted. If the new build exits with a failure before that (it crashed, or Windows couldn't load it), the old process puts every file back from `update-pending.txt` and starts the old build again, which says *The update to v… didn't start*. That version isn't announced on the island again (About still offers it).

The watcher's three outcomes (it comes up, it dies first, it quits cleanly) have tests that use real child processes (`a_new_build_that_…`).

## Crashes

`src/crash.rs`, installed first thing in `main`:

- **A panic** (release builds abort on one) writes `PANIC v… in thread '…' at file:line: message` to `error.log`.
- **A native crash** (an access violation in Qt, the bridge, an injected hook …) writes `CRASH v…: exception 0xC0000005 (access violation) at … in Qt6Quick.dll (+0x…)` and a minidump to `%APPDATA%\FluxIsland\crashes\` (the newest three are kept). Open it in Visual Studio or WinDbg with the matching build's files.
- Either one leaves `last-crash.txt`: the next start shows *Flux Island closed unexpectedly* once and removes it.
- Windows starts the island again after a crash (`RegisterApplicationRestart`), but only for a process that had run a minute, so a build that crashes at start can't loop.

**The entry point is ours.** `main.rs` has `#![no_main]` and its own `extern "C" fn main`: the one rustc generates on this target has no unwind table, and 64-bit Windows walks the stack with those tables to find exception handlers. In the release build every native crash on the main thread (where Qt runs) walked into that frame, the walk failed, and Windows ended the process before the filter ran. Debug builds didn't show it, so `release.bat` checks the release build itself.

To see it work, crash a throwaway run: `FLUX_DEBUG=1` and `APPDATA` pointing at a scratch folder, then `FluxIsland.exe --crash-test native` (an access violation) or `--crash-test panic`. No Windows error dialog appears.

## CI

`.github/workflows/ci.yml`, on every push to `main`, every pull request, version tags and by hand, on `windows-latest`:

- **test:** `cargo test --bin FluxIsland`, then the QML smoke test.
- **package** (tags and by hand): `release.bat` on a clean runner, the zip checked with `--check-package`, both files kept as artifacts.

The runner gets Qt and its MinGW from `jurplel/install-qt-action` into `C:\Qt`, where `build.rs` and `build.ps1` look anyway (`.github/actions/setup`). The Qt version and the MinGW tool's name are at the top of `ci.yml`: change them together, as a pair the Qt installer offers. The first run after changing them is what proves the names.

## The QML smoke test

`node tools/qml-smoke/run.mjs` loads the real UI (`qml/Main.qml`) in Qt offscreen, with a stand-in `Backend` filled from `dump_slices_for_qml_sims`, and drives it through every island page and overlay, the floating To-do and AI windows, every Settings section (plus a search that has to find a setting by its description), and every setup step. Any QML error fails it, with its file and line: a `TypeError` or `ReferenceError` in a binding, a binding loop, an unknown type or property, a file that doesn't load. It takes about 15 s.

- `--appdata <dir>`: a copy of a data folder instead of a first start's (`<dir>\FluxIsland\settings.json` …). Your own data folder is never read.
- `--keep`: keep the work folder (the sim and `qml.log`).

A new page, section or window belongs in `tools/qml-smoke/smoke.qml`, and a new Backend invokable in the stand-in in `run.mjs`.
