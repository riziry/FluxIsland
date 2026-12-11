# Installing, updating, removing

- [What you need](#what-you-need)
- [With the installer](#with-the-installer-recommended)
- [Portable zip](#portable-zip)
- [Updating](#updating)
- [Uninstalling](#uninstalling)
- [For scripts and admins](#for-scripts-and-admins)
- [The old name: Dynamic Island for Windows](#the-old-name-dynamic-island-for-windows)
- [Coming from v1](#coming-from-v1)
- [Linux](#linux)

---

## What you need

- Windows 10 (version 1809 or newer) or Windows 11, 64-bit.
- Nothing else: the download brings everything it runs on (about 44 MB).
- Optional, to sign in to AI chat without an API key: the official CLIs (`claude`, `agy`,
  `codex`). Settings → AI chat installs them for you.

## With the installer (recommended)

1. Download **`FluxIsland-Setup-v<version>.exe`** from the
   [latest release](https://github.com/riziry/FluxIsland/releases/latest) and run it.
2. It installs for your Windows user only, with no admin rights, into
   `%LOCALAPPDATA%\Programs\FluxIsland`, with a Start menu entry, *Start with Windows* and an entry
   in **Apps & features**. Then it starts the island.
3. The **setup wizard** asks for your name, the look, which pages you want, and whether you want
   notifications and AI. Press **Finish**.

> The installer and the app aren't code-signed yet, so Windows SmartScreen may say it "protected
> your PC" the first time. Choose **More info → Run anyway**. The source of every release is
> this repository; the release notes list each file's SHA-256.

## Portable zip

1. Download **`FluxIsland-v<version>.zip`** from the same release and extract the whole folder.
   `FluxIsland.exe` needs the files around it (`flux_qt_bridge.dll`, the Qt libraries, `fonts\`).
2. Run `FluxIsland.exe`. Keep running it from the folder, or let the setup wizard's *Install* step
   install it as above.

Run the wizard again any time from the tray icon menu (**Setup wizard…**) or Settings → Advanced →
Setup.

## Updating

- **In the app**: Settings → About shows when there's a new version (it also looks once at start;
  turn that off with `general:auto_check_updates = false`). **Update** downloads it, checks its
  size and checksum, swaps the whole app folder and starts the new version. If the new version
  can't start on your PC, the island puts the previous one back by itself and says why.
- **With the installer**: run a newer `FluxIsland-Setup-v<version>.exe`. It closes the running
  island, updates it in place and starts it again.

Your settings, to-dos, calendar, chats and extensions stay either way.

## Uninstalling

Windows Settings → **Apps → Installed apps → Flux Island → Uninstall**, or run
`FluxIsland.exe --uninstall`. You're asked whether to keep your settings, to-dos and chats (in
`%APPDATA%\FluxIsland`), for if you come back.

## For scripts and admins

- `FluxIsland-Setup-v<version>.exe --silent` installs without questions or windows, and returns 0
  on success.
- `FluxIsland.exe --install [--desktop | --no-desktop] [--no-startup]` does the wizard's Install
  step without the UI: it copies the app to `%LOCALAPPDATA%\Programs\FluxIsland`, adds the Start
  menu and Apps & features entries, and points *Start with Windows* at the installed copy.
- `FluxIsland.exe --silent` starts without the hello note.
- A running island takes commands from the command line: see [ipc.md](ipc.md).

## The old name: Dynamic Island for Windows

Flux Island was called *Dynamic Island for Windows* up to version 2.5, and its files and folders
kept that name through 2.6. Since 2.7 everything is called Flux Island: `FluxIsland.exe`,
`%APPDATA%\FluxIsland`, `%LOCALAPPDATA%\Programs\FluxIsland`.

**On 2.6 or older?** The in-app update can't make that jump: download the new setup and run it
once. It moves your settings, to-dos and chats over and replaces the old install. (This repository
was `riziry/DynamicIslandv2`; GitHub forwards the old address.)

## Coming from v1

[Dynamic Island v1](https://github.com/riziry/DynamicIsland) was a WPF app in C#. Flux Island is
a rewrite from scratch that keeps v1's features, settings and look.

1. **Quit v1 first** (its tray icon → Quit). The two never run at once.
2. Run the installer (or choose **Install** in the portable zip's setup wizard). It installs Flux
   Island and removes v1's install and its Apps & features entry.
3. Your settings, to-dos and AI chat carry over: on its first start Flux Island moves
   `%APPDATA%\DynamicIsland` to `%APPDATA%\FluxIsland` and reads the same files.

v1 won't offer Flux Island as an update, because it follows the v1 repository. From here on,
updates come from [this repository's releases](https://github.com/riziry/FluxIsland/releases).

|  | v1 | Flux Island |
|---|---|---|
| Made with | C# 5, WPF, .NET Framework 4.8 | Rust and Qt 6 Quick, with a small C++ bridge |
| Drawing | WPF | Qt Quick on the GPU (with a software fallback) |
| Download | A single `.exe` | An installer or a portable zip, with everything it needs |
| Data | `%APPDATA%\DynamicIsland` | `%APPDATA%\FluxIsland`, same files (moved on the first start) |

New since v1: a real audio visualizer, synced lyrics, the calendar and notification center, Focus
sessions, weather, clipboard history, file search in the launcher, floating To-do and AI chat
windows, bubbles and morphing between pill and notch, a config file for everything, and
extensions.

## Linux

An Arch Linux version is in development. It isn't ready to try yet, so for now Flux Island runs on
Windows only.
