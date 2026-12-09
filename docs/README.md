# Documentation

The [README](../README.md) is the tour: what the island does, installing it, using it, and the settings. These pages go deeper.

| Page | For | What's in it |
|---|---|---|
| [Config file](config.md) | Anyone who'd rather type than click | `fluxisland.conf`: syntax, variables, `source`, colors, shortcuts, mistakes, and every key with its values and default |
| [Command line](ipc.md) | Scripts, AutoHotkey, launchers | Every `--ipc` command and flag, with examples |
| [Extensions](extensions/README.md) | Anyone making a page, a floating window or a game | A tutorial, the template, `extension.json`, the `ext` object and the `Flux` SDK, settings, pages, windows, games, helper programs, debugging, publishing, the rules that keep the island light |
| [Architecture](architecture.md) | People changing the code | The three layers, threads, slices and actions, the subsystems in `src/features/` and the coordinator in `src/controller/`, the QML side, how to add a setting, a subsystem or a command |
| [Development](development.md) | People changing the code | The build loop, debug switches and logs, unit tests and live probes, checking a refactor, QML sims, screenshots, known traps, releasing |

Also: [CHANGELOG](../CHANGELOG.md) for what changed in each version.

The key reference in [config.md](config.md) is generated from the code (`src/config/schema.rs`), and a test fails when it falls behind, so it always matches the version it ships with.
