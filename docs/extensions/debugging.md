# Debugging

What the island tells you about your extension, where, and the mistakes people make most.

- [Debug mode](#debug-mode)
- [The log](#the-log)
- [Error cards](#error-cards)
- [Reloading](#reloading)
- [Editor support](#editor-support)
- [Its helper](#its-helper)
- [Common mistakes](#common-mistakes)

## Debug mode

Settings → Extensions → Develop → **Debug mode**, or in the config file:

```ini
extensions {
    debug = true
}
```

(or `FluxIsland.exe --ipc ext debug on|off`). While it's on:

| | |
|---|---|
| Errors pop up | An error in an extension's QML or helper shows on the island, with the file and line (one every 3 seconds per extension at most; the rest are in its log). A click opens its log |
| Reload buttons | A small button in the top right corner of each extension page and game, and on each extension window's strip. It reloads that extension from disk. It shows how many errors it has had so far. Right-click it to open its log |
| Helper traffic | Every line to and from its helper goes to its log |
| `ext.debug` | Is true, if your extension wants to show extra things while you work |

Errors are counted and logged whether debug mode is on or not. Debug mode only makes them louder.

## The log

Settings → Extensions → the extension → **Log** (or **Log** on an error card, a click on an error's note, a right-click on the reload button, `FluxIsland.exe --ipc ext log <id>`: each opens Settings right there): the last 200 lines since the island started. Its **Details** tab has where it lives, where it
came from, its helper, **what it keeps** (`ext.store`) and its helper's state (`ext.state`).

| Lands in the log | Level |
|---|---|
| A QML error in its files (a property that doesn't exist, a `TypeError`, a missing import), with the file and line | error |
| `console.log` / `console.info` · `console.warn` · `console.error` from its files, with the file and line | log · warning · error |
| `ext.log(...)` · `ext.warn(...)` · `ext.error(...)` | log · warning · error |
| Its helper: started, stopped, stopped by itself | log · error |
| Its helper's stderr, and stdout lines that aren't JSON | warning |
| Its helper's `{"type":"log"}` lines | log |
| Every line to and from its helper (debug mode) | log |
| Its files changed and it reloaded | log |

The row shows the error count ("3 errors"); a click opens the log. **Copy log** puts the whole log
on the clipboard (for an issue report); **Clear log** starts it over.

File names in the log are relative to the extension's folder: `Page.qml:14: …`.

## Error cards

When a page's, window's or game's file can't be built at all (a syntax error, a type that doesn't
exist, a missing import), its place shows a card instead: *"Cups's page didn't load"*, with Qt's
own words for what's wrong and where, and **Reload**, **Copy** and **Log** buttons. The rest of the
island carries on as usual. Fix the file and save (or click Reload).

Errors while it runs (in a click handler, a binding) don't take the page down: they go to the log.

## Reloading

| The extension is | It reloads |
|---|---|
| In a development folder (`extensions:dev`) | Each time you save a file in that folder |
| Installed | With the reload button (debug mode), its details' **Reload**, or `FluxIsland.exe --ipc ext reload <id>` |

A reload re-reads the manifest, takes its page, window and games down and builds them from disk.
Its helper starts over. What it keeps in `ext.store` stays; everything else in its QML starts fresh.

A new extension (`--ext new`, Settings → Extensions → Develop → New extension) is put in a development folder for you.
Another folder becomes one with `FluxIsland.exe --ipc ext dev <folder>`.

## Editor support

Your editor's QML language server (qmlls: in VS Code with the Qt extension, in Qt Creator, and
others) can complete and check `import Flux` if it can find the module's files. The island has
them built in; it writes a copy for editors:

```powershell
FluxIsland.exe --ext sdk               # writes %APPDATA%\FluxIsland\sdk, prints its import path
FluxIsland.exe --ext sdk C:\code\cups  # the same, and a .qmlls.ini in that extension's folder
```

The `.qmlls.ini` tells qmlls where the module is:

```ini
[General]
importPaths="C:/Users/you/AppData/Roaming/FluxIsland/sdk/qml/sdk"
no-cmake-calls=true
```

New extensions get one by themselves. It names a folder on your PC, so keep it out of git (the
template's `.gitignore` does). Settings → Extensions → **Editor support** writes the copy too. It's
written again when the island is updated.

For another tool, add the import path (`<sdk>\qml\sdk`) wherever it takes QML import paths.

The language server doesn't know `ext` (the island hands it to your file as it's made), so it may
flag `ext` as unknown; that's expected.

## Its helper

| Symptom | Look at |
|---|---|
| `ext.state` stays `{}` | Its log: did it start? Is `run` right (the program installed, the file in the folder)? Does it print with a newline and flush? |
| "helper: isn't a JSON line" in the log | Something printed to stdout that isn't one of the JSON messages: send debug output to stderr |
| "helper stopped by itself" | It crashed or quit; its stderr just above says why. Three in a minute and it's not started again until you save one of its files or turn it off and on |
| Nothing arrives from Python | Run it with `python -u`, or `print(..., flush=True)` |

Debug mode logs every line both ways, which usually shows where it goes wrong.

## Common mistakes

| What you see | Why, and the fix |
|---|---|
| `Cannot assign to non-existent property "colour"` | A misspelt property, or one that type doesn't have |
| `ReferenceError: cups is not defined` | A bare name for your own property: write `page.cups` (see [Pages](pages.md#names)) |
| `TypeError: Cannot read property 'settings' of null` | A binding read `ext` before it was there: `ext ? ext.settings.x : fallback` |
| `module "Flux" is not installed` (in your editor) | The editor can't find the SDK: `FluxIsland.exe --ext sdk <folder>` |
| `ExtPage is not a type` | The file doesn't `import Flux` |
| The page is blank, no error | Its root isn't `ExtPage`, or its content has no size: anchor it to the root |
| I saved and nothing changed | The extension isn't in a development folder: use Reload, or `--ipc ext dev <folder>` |
| It isn't listed, or listed in red | Its manifest: the row (and `FluxIsland.exe --ext list`) says what's wrong |
| A setting doesn't take | Its row says when the config file's value isn't one it accepts |
| "An extension keeps too much" | `ext.store` is over 256 KB: keep less, or keep files of your own through a helper |

## Outside the island

- `FluxIsland.exe --ext list` prints every extension found, whether it's on, and what's wrong with
  each.
- Starting the island with `FLUX_QML_LOG=<file>` writes every QML message from the whole island to
  that file, not only your extension's.
- `%APPDATA%\FluxIsland\error.log` has the island's own notes, and your helper's stderr.
