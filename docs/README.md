# Documentation

The [README](../README.md) is the short tour and the download. These pages go further.

### Using it

| Page | What's in it |
|---|---|
| [User guide](user-guide.md) | Everything the island does: the closed island, every page, the floating windows, the launcher, mouse and keyboard, setting up notifications, AI, lyrics and weather, where your data lives |
| [Make it yours](customizing.md) | Themes, the island's look and place, pages, motion, your own commands and shortcuts, the config file, extensions, scripts |
| [Installing, updating, removing](install.md) | The installer and the portable zip, updates, uninstalling, silent installs, the old name, coming from v1 |
| [Troubleshooting](troubleshooting.md) | Common problems, getting a log, reporting a problem |

### Going further

| Page | What's in it |
|---|---|
| [Config file](config.md) | `fluxisland.conf`: syntax, variables, `source`, colors, shortcuts, your own commands, animations, mistakes, and every key with its values and default |
| [Command line](ipc.md) | Every `--ipc` command and flag, with examples for scripts and AutoHotkey |
| [Extensions](extensions/README.md) | Making a page, a floating window or a game: a tutorial, the template, `extension.json`, settings and settings pages, the `ext` object and the `Flux` SDK, helper programs, debugging, publishing |

### Changing the code

| Page | What's in it |
|---|---|
| [Building from source](building.md) | What you need, the build, before a pull request, the README's pictures, releasing |
| [Architecture](architecture.md) | The three layers and where things are, threads, slices and actions, the subsystems and the coordinator, the QML side, how to add a setting, a subsystem or a command, the rules that keep it fast |
| [Development](development.md) | The build loop, debug switches and logs, unit tests and live probes, checking a refactor, QML sims, known traps, releasing, CI |

Also: the [CHANGELOG](../CHANGELOG.md) for what changed in each version.

The key reference in [config.md](config.md) is generated from the code (`src/config/schema.rs`), and
a test fails when it falls behind, so it always matches the version it ships with.
