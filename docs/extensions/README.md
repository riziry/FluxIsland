# Writing extensions

An extension adds to Flux Island without touching its code: a **page** in the open island, a
**floating window** on the desktop, **games** on the Games page, **Home tiles**, its own
**settings**, and if it needs one, a **helper program** in any language. It's a folder with a
manifest (`extension.json`) and QML files. You write it in your own style, keep it in your own
repository and share it; the island stays as it is. Think of a Neovim or zsh plugin.

## Start here

1. **[Tutorial](tutorial.md)**: your first extension, from an empty folder to a published release,
   in small steps.
2. **[The template](../../extensions/template)**: a page, a window and a game already wired up,
   with a README and a GitHub workflow that publishes releases. `FluxIsland.exe --ext new <id>
   template` makes your copy.
3. **[Debugging](debugging.md)**: debug mode, each extension's log, error cards, and editor
   support. Turn debug mode on before you start.

## Reference

| Page | What's in it |
|---|---|
| [extension.json](manifest.md) | Every field of the manifest, ids, where extensions live, turning them on |
| [The `ext` object](api.md) | What an extension's QML can read and ask for: settings, storage, windows, toasts, its helper, its log |
| [The Flux SDK](sdk.md) | `import Flux`: the island's controls, palette and motion under names that stay put |
| [Settings](settings.md) | An extension's own settings: declared in its manifest (groups, sliders, colors, folders, lists …), its page in Settings → Extensions, the config file's `plugin` block, and a settings page of its own (`prefs`) |
| [Pages](pages.md) | A page in the open island, and Home tiles |
| [Floating windows](windows.md) | A window on the desktop that tucks into the screen's edge |
| [Games](games.md) | A game on the Games page: keys, pause, scores, the game-over card |
| [Helper programs](helpers.md) | The part in any language: JSON lines over stdin/stdout |
| [Loading and performance](performance.md) | When pages are built and let go, data limits, helper timings, threads (`Worker`), the switches; every default, and how to change it |
| [Debugging](debugging.md) | Debug mode, the log, error cards, editor support, common mistakes |
| [Publishing](publishing.md) | GitHub releases, installs, updates, versions |
| [Rules](rules.md) | Keeping the island light, trust, what's API and what isn't |

## The examples

In the repository's [extensions/examples](../../extensions/examples), each one small and commented:

| Example | Shows |
|---|---|
| `hello-page` | A page with a setting and something it remembers |
| `sticky-note` | A floating window that keeps what you type |
| `snake` | A game on the Games page, a page of its own and a Home tile |
| `repo-watch` | A page whose helper program (Node) runs `git`, with a folder setting |
| `habits` | A page that keeps ten weeks of ticks in `ext.store`, a Home tile, and a settings page of its own (`Prefs.qml`): a list, a slider, a color, `show_if`, and a History card with its own button |
| `comet` | A game alone (no page), with a frame loop that runs only while it's played, and its settings built from its manifest in two groups |

`FluxIsland.exe --ext new <id> page|float|game|helper` copies one of them under your id.

## In one minute

```powershell
FluxIsland.exe --ext new my-notes page
```

The island writes a working page to `%APPDATA%\FluxIsland\extensions\my-notes\`, turns it on, and
opens its folder. Open `Page.qml`, change a word, save: the page in the island changes with it.
Settings → Extensions shows it with a switch and a gear; a click opens its page: its settings, its details and its log.
