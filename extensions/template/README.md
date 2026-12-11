# My extension

A [Flux Island](https://github.com/riziry/FluxIsland) extension: a page in the island, a floating
window and a game on the Games page. It's the template to start yours from: everything is wired
up and works as it is, so you change it one piece at a time and see each change as you save.

## Start

Pick one:

- **On GitHub:** *Use this template* (if this repository is set up as a template), then clone your
  copy anywhere.
- **From Flux Island:** `FluxIsland.exe --ext new <your-id> template` writes this template into the
  extensions folder under your id, turns it on, and reloads it as you save.

A clone outside the extensions folder is loaded as one you're writing:

```powershell
FluxIsland.exe --ipc ext dev C:\code\my-extension
```

(or add the folder to `extensions:dev` in `fluxisland.conf`). From then on, each save rebuilds
what changed.

## Make it yours

1. In `extension.json`, give it an `id` of its own (lower-case letters, digits and `-`), a `name`,
   your `author` name, and your repository in `repo` (`you/your-repo`).
2. Keep what you need: delete `page`, `float` or `games` from `extension.json` (and its file) for
   the parts you don't want.
3. Change the QML. The comments in each file say what the island gives it.
4. Leave the loading and limits alone at first: the defaults suit most extensions. When yours
   needs it (a heavy page, more data, a helper that should linger), see
   [Loading and performance](https://github.com/riziry/FluxIsland/blob/main/docs/extensions/performance.md).

| File | What it is |
|---|---|
| `extension.json` | The manifest: what the extension adds, its settings, its Home tile |
| `Page.qml` | The page in the open island (`ExtPage`) |
| `Window.qml` | The inside of the floating window (`ExtFloat`) |
| `Game.qml` | The game on the Games page (`GameStage`) |
| `Prefs.qml` | Its settings page in Settings → Extensions (`SettingsPage`); delete it (and `prefs`) for the page Settings builds from `settings` |
| `.github/workflows/release.yml` | Publishes a release when you push a version tag |

## While you write it

- **Debug mode** (Settings → Extensions → Debug mode, or `extensions:debug = true` in the config):
  errors pop up on the island, a reload button sits on your page and window, and your helper's
  messages are logged.
- **The log:** Settings → Extensions → your extension → Log. Its QML errors (with file
  and line), `console.log`, `ext.log(...)` and its helper's output.
- **Your editor:** `FluxIsland.exe --ext sdk .` in this folder writes a `.qmlls.ini` that points the
  QML language server (qmlls) at the Flux components: completion and go to definition.

## Publish

1. Set `version` in `extension.json`, say `1.0.0`.
2. Commit, then tag that version and push the tag:

   ```powershell
   git tag v1.0.0
   git push origin v1.0.0
   ```

3. The workflow in `.github/workflows/release.yml` checks that the tag matches the manifest's
   version, zips the extension and puts the zip on a GitHub release.

People install it with `FluxIsland.exe --ext install you/your-repo`, or by typing `you/your-repo`
in Settings → Extensions → Get more. Each later release shows up there as an update.

## The guide

Everything an extension can do: [docs/extensions](https://github.com/riziry/FluxIsland/blob/main/docs/extensions/README.md)
(the manifest, the `ext` object, the Flux components, pages, windows, games, helper programs in any
language, debugging, publishing).
