# Building from source

For changing the island itself. (To add a page, a window or a game, you don't need any of this:
write an [extension](extensions/README.md).) The day-to-day loop, tests and traps are in
[development.md](development.md); how the code fits together is in [architecture.md](architecture.md).

## What you need

| Tool | Notes |
|---|---|
| **Rust**, GNU toolchain | `rustup toolchain install stable-x86_64-pc-windows-gnu`, then `rustup override set stable-x86_64-pc-windows-gnu` in the repository folder. The Qt bridge is built with MinGW, so the Rust side uses the matching GNU toolchain. |
| **Qt 6 for MinGW 64-bit** | From the [Qt Online Installer](https://www.qt.io/download-qt-installer-oss): *Qt 6.x → MinGW 64-bit*. It includes Qt Quick, Controls, Layouts, Shapes and Effects; also tick **Qt SVG** if your installer lists it separately. |
| **MinGW-w64** | The matching *MinGW 64-bit* toolchain from the same installer (*Build Tools*). |
| **Node** (optional) | For the QML smoke test and the README pictures. |

The build finds the newest Qt 6 under `%USERPROFILE%\Qt` or `C:\Qt`, and the MinGW next to it. If
yours live elsewhere, set `QT_DIR` (e.g. `D:\Qt\6.12.1\mingw_64`) and `MINGW_BIN` (e.g.
`D:\Qt\Tools\mingw1510_64\bin`).

## Build

```bat
git clone https://github.com/riziry/FluxIsland.git
cd FluxIsland
build.bat
```

`build.bat` closes a running island, builds the release binary, puts the Qt runtime into
`target\release`, and copies `FluxIsland.exe` to the repository root (it finds the runtime in
`target\release` from there). If the app is installed, the installed copy is updated too.

Other modes (a type-check, a debug build, the installer) are `build.ps1 <mode>`: see
[development.md → The loop](development.md#the-loop).

- **What `build.rs` does**: bundles `qml/` into a Qt resource, runs `moc`, `rcc` and `g++` to build
  `flux_qt_bridge.dll` (cached in `target\qt_cache` until the C++, QML, name or version changes),
  and embeds the icon, version and DPI manifest in the exe.
- **QML without rebuilding**: set `FLUX_DEV_QML=1` and start the app from the repository folder.
  It then loads `qml/` from disk, so a restart picks up your QML edits.
- **Names**: the app's name as people see it is `[package.metadata.app] name` in `Cargo.toml`,
  next to the version. The identifiers (`FluxIsland.exe`, the data and install folders, the release
  files, the IPC window) are spelled out where they're used; `src/migrate.rs` moves an install from
  before the 2.7 rename over to them.

## Before a pull request

- `cargo test --bin FluxIsland` passes, and so does `node tools/qml-smoke/run.mjs` if you touched
  QML (it opens every page, window and Settings section and fails on any QML error).
- Keep the island cheap when idle: it's an always-on overlay, so nothing that repaints every frame
  (endless animations, live blurs) unless something is actually moving. The rules are in
  [architecture.md → Rules that keep it fast](architecture.md#rules-that-keep-it-fast).
- New user-facing changes go under *Unreleased* in [CHANGELOG.md](../CHANGELOG.md).
- Say what you tested, and on which Windows version.

## The README's pictures and video

Everything in `docs/screenshots/` and `docs/media/` is made by the app itself, from a demo profile
with made-up data, so nothing from your own PC can get in. With your island closed and a release
build in `target\release`:

```bat
node tools\media\record.mjs %TEMP%\flux-media
node tools\media\render.mjs %TEMP%\flux-media --publish
```

Details: [development.md → Screenshots and the video](development.md#screenshots-and-the-video).

## Releasing

Bump `version` in `Cargo.toml` (the only place), run `release.bat`, and attach the zip and the
setup from `dist\` to a GitHub release tagged `v<version>`. The details, and what the updater
checks: [development.md → Releasing](development.md#releasing).
