# extension.json

Every extension is a folder with an `extension.json` at its top: who it is and what it adds.
Everything else in the folder (QML files, pictures, a helper program) is named from here.

```json
{
  "id": "snake",
  "name": "Snake",
  "version": "1.0.0",
  "api": 1,
  "author": "you",
  "description": "Eat, grow, don't bite yourself.",
  "repo": "you/flux-snake",
  "icon": "games",
  "page":     { "file": "Page.qml", "label": "Snake", "icon": "games", "height": 200, "keyboard": false },
  "float":    { "file": "Float.qml", "width": 320, "height": 380, "tuck": true },
  "games":    [ { "id": "classic", "title": "Snake", "sub": "Eat & grow", "stage": "Snake.qml", "height": 272, "color": "#9ece6a", "icon": "games" } ],
  "tiles":    [ { "id": "snake", "label": "Snake", "icon": "games", "opens": "page" } ],
  "settings": [ { "group": "Game" }, { "key": "speed", "type": "int", "style": "slider", "label": "Speed", "default": 8, "min": 4, "max": 16 } ],
  "prefs":    "Prefs.qml",
  "helper":   { "run": "node helper.js", "start": "open" }
}
```

`id` and `api` are required; the rest has defaults. An extension adds at least one of a page, a window, games or tiles (or it has nothing to show).

## Who it is

| Field | |
|---|---|
| `id` | Lower-case letters, digits and `-`, starting with a letter, at most 32 characters. It's how the island knows it: the page's key (`pages:order = home, snake`), its settings block (`plugin { snake { … } }`), its data file. The island's own names (its pages, tiles and hotkey actions: `home`, `media`, `search` …) can't be taken. Changing it later makes it a different extension to the island (its settings and data stay with the old id) |
| `name` | What people see: Settings, the dock's tooltip, toasts (default: the id) |
| `version` | Yours to pick; [Publishing](publishing.md) compares it with your release tags |
| `api` | Required: the extension API it's written for, `1` today. An extension that asks for more than the running island has isn't loaded: Settings says it needs a newer Flux Island |
| `author`, `description` | Shown in Settings → Extensions: its row, and its page |
| `repo` | `owner/name` on GitHub: its page gets an *On GitHub* button |
| `icon` | Its picture in Settings → Extensions: an icon name ([the SDK](sdk.md#icon)), or an image in its folder (`icon.png`; also `.svg`, `.jpg`, `.webp`, `.ico`). Default `extension` |

## What it adds

### `page`

A page in the open island. See [Pages](pages.md).

| Field | |
|---|---|
| `file` | Its QML (root: `ExtPage`) |
| `label` | Its name in the dock and Settings → Pages (default: `name`) |
| `icon` | An icon name (default `extension`); see [the SDK](sdk.md#icon) |
| `height` | The page's height, 120 to 560 (default 240); the dock below it adds its own |
| `width` | The open island is at least this wide on it, 380 to 640; 0 or none: the island's usual width |
| `keyboard` | It takes the keyboard as it opens (typing, a game). Default false |
| `build` | When it's built: `near` (default: when the island is on it or next to it), `visit` (only when it's on screen), `start` (as the island starts). See [Loading and performance](performance.md) |
| `release` | Let it go this many seconds after it was last on screen (0, the default: kept) |
| `preload` | Compiled ahead in the background (default true) |
| `async` | Built across frames (default true; false: in one go) |

### `float`

A floating window. See [Floating windows](windows.md).

| Field | |
|---|---|
| `file` | Its content's QML (root: `ExtFloat`) |
| `width`, `height` | Its size the first time, 200 to 900 by 160 to 1200 (default 320 × 380). A size the user gives it by dragging is kept |
| `tuck` | Pushed past a screen's outer edge, it tucks into a tab there. Default true |
| `resizable` | The user can resize it by its edges. Default true |

### `games`

A list: each one a game on the Games page. See [Games](games.md).

| Field | |
|---|---|
| `id` | Its id within the extension (lower-case letters, digits, `-` and `_`). The best score is kept under `<extension>/<id>` |
| `title`, `sub` | Its card's title and the line under it |
| `stage` | Its QML (root: `GameStage`) |
| `height` | The Games page's height while it's open, 160 to 560 |
| `color` | Its card's color, `#rrggbb` |
| `icon` | Its card's icon |

### `tiles`

A list: each one a tile Home can show. See [Pages](pages.md#home-tiles).

| Field | |
|---|---|
| `id` | What `pages:home_tiles` calls it (lower-case letters, digits, `-` and `_`). One the island or one of your commands already uses is left out |
| `label`, `icon` | What the tile shows |
| `opens` | `"page"` or `"float"`: what a click opens |

### `settings`

A list of the extension's own settings, with group titles between them: each a row on its page in
Settings → Extensions, and a key in the config file's `plugin` block. Kinds: `bool`, `int`,
`number`, `choice`, `text`, `color`, `folder`, `file`, `list`. See [Settings](settings.md).

### `prefs`

A settings page of its own (a QML file, root `SettingsPage`), shown on its Settings tab instead of
the one the island builds from `settings`. See [Settings](settings.md#a-settings-page-of-your-own).

### `helper`

A program in any language that works alongside the QML. See [Helper programs](helpers.md).

| Field | |
|---|---|
| `run` | What to start, in the extension's folder: a program and its arguments (`node helper.js`, `python main.py`, `bin\tool.exe`) |
| `start` | `open` (default): while its page, window or game is on screen, and `stop_after` after. `always`: as long as the extension is on |
| `stop_after` | With `start: open`: seconds it keeps running after its UI was last on screen, 0 to 3600 (default 60) |
| `restarts` | How many times it may stop by itself within a minute before it's given up on, 1 to 20 (default 3) |

### `data`

What it keeps (`ext.store`). See [Loading and performance](performance.md#data).

| Field | |
|---|---|
| `max_kb` | The most it keeps, 16 to 4096 KB (default 256) |
| `save_ms` | A change is written this long after the last one, 100 to 10000 ms (default 400) |

## Files and limits

- Paths are relative to the extension's folder, with `/` or `\`, stay inside it (no `..`), and name `.qml` files that are there (`icon`: an image).
- A number outside its range is brought into it.
- A manifest that can't be read (bad JSON, a missing file, a taken id) isn't loaded. Its row (and
  its page) in Settings → Extensions says what's wrong, in red, and `FluxIsland.exe --ext list` prints it. The
  island starts as usual.

## Where extensions live

| Where | What |
|---|---|
| `%APPDATA%\FluxIsland\extensions\<folder>\` | Installed extensions, one folder each. The folder's name doesn't matter; the manifest's `id` does |
| Any folder listed in `extensions:dev` | An extension you're writing: loaded from there, and reloaded each time you save a file in it. One there wins over an installed copy with the same id |

Found isn't on. An extension runs only while its id is in `extensions:load`; Settings →
Extensions switches it. In the config file:

```ini
extensions {
    load = snake, my-notes
    dev = C:\code\my-notes
    debug = true
}
```

That section also has the switches for extensions as a whole (`enabled`), their helper programs
(`helpers`), installs from GitHub (`github`) and reload on save (`watch`); see
[Loading and performance](performance.md#for-the-people-using-it-overrides-and-switches).

`FluxIsland.exe --ext path` prints the installed extensions' folder; `--ext list` lists every one
found, whether it's on, and what's wrong with it.
