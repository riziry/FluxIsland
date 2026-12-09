# Extensions

An extension adds to the island without touching its code: a **page** in the open island, a
**floating window** on the desktop, **games** on the Games page, **Home tiles**, and its own
**settings**. It's a folder with a manifest (`extension.json`) and QML files. Write one in your own
style, keep it in your own repository, and share it; the island stays as it is.

- [Start one](#start-one)
- [Where extensions live](#where-extensions-live)
- [extension.json](#extensionjson)
- [The QML side: `import Flux` and `ext`](#the-qml-side-import-flux-and-ext)
- [Pages](#pages) · [Floating windows](#floating-windows) · [Games](#games) · [Home tiles](#home-tiles) · [Settings](#settings)
- [Rules that keep the island light](#rules-that-keep-the-island-light)
- [Trust](#trust)
- [Command line](#command-line)
- [When something's wrong](#when-somethings-wrong)

## Start one

Settings → Extensions → **Make one**: give it a name, pick *Page*, *Window* or *Game*, and click
**Make it**. Or from a terminal:

```powershell
FluxIsland.exe --ext new my-notes page      # page | float | game
```

You get a working extension, turned on, in `%APPDATA%\FluxIsland\extensions\my-notes\`, and its
folder opens. It's loaded as one **being written**: each time you save a file in it, the island
reads it again and rebuilds what's on screen, so you see your change as you make it.

The starters are the examples in the repository
([extensions/examples](../extensions/examples)): `hello-page` (a page with a setting and something
it remembers), `sticky-note` (a floating window), `snake` (a game with a page of its own).

## Where extensions live

| Where | What |
|---|---|
| `%APPDATA%\FluxIsland\extensions\<folder>\` | Installed extensions, one folder each (the folder's name doesn't matter, the manifest's `id` does) |
| any folder named in `extensions:dev` | An extension you're writing: loaded from there and reloaded on every save. One there wins over an installed copy with the same id |

Found isn't on: an extension runs only when it's listed in `extensions:load` (Settings →
Extensions switches it). The config file:

```ini
extensions {
    load = snake, my-notes
    dev = C:\code\my-notes
}
```

## extension.json

```json
{
  "id": "snake",
  "name": "Snake",
  "version": "1.0.0",
  "api": 1,
  "author": "you",
  "description": "Eat, grow, don't bite yourself.",
  "repo": "you/flux-snake",
  "page":     { "file": "Page.qml", "label": "Snake", "icon": "games", "height": 200, "keyboard": false },
  "float":    { "file": "Float.qml", "width": 320, "height": 380, "tuck": true },
  "games":    [ { "id": "classic", "title": "Snake", "sub": "Eat & grow", "stage": "Snake.qml", "height": 272, "color": "#9ece6a", "icon": "games" } ],
  "tiles":    [ { "id": "snake", "label": "Snake", "icon": "games", "opens": "page" } ],
  "settings": [ { "key": "speed", "type": "int", "label": "Speed", "desc": "Steps a second", "default": 8, "min": 4, "max": 16 } ]
}
```

| Field | |
|---|---|
| `id` | Lower-case letters, digits and `-`, starting with a letter, up to 32. It names the page too (`pages:order = home, snake`). Names the island uses (its pages, tiles, hotkey actions) can't be taken |
| `name`, `version`, `author`, `description`, `repo` | What Settings → Extensions shows |
| `api` | The extension API it's written for: `1`. One asking for more than this build has isn't loaded ("needs a newer Flux Island") |
| `page` | `file` (its QML), `label` (the dock's name, default `name`), `icon` (a [FluentIcon name](#icons), default `extension`), `height` (120..560, default 240), `width` (the open island's width on it, 380..640; 0: the usual), `keyboard` (it takes the keyboard as it opens: typing, a game) |
| `float` | `file`, `width` and `height` the first time (200..900 × 160..1200; the user's resize is kept), `tuck` (pushed into a screen edge it tucks into a tab; default true) |
| `games` | Each: `id`, `title`, `sub` (under the title on its card), `stage` (its QML), `height` (the Games page's height while it's open, 160..560), `color` (its card), `icon` |
| `tiles` | Each: `id` (what `pages:home_tiles` calls it), `label`, `icon`, `opens` (`"page"` or `"float"`) |
| `settings` | See [Settings](#settings) |

Files are relative to the folder and stay inside it. A manifest with a problem isn't loaded; the
problem shows on its row in Settings → Extensions (and `--ext list` prints it).

## The QML side: `import Flux` and `ext`

Every file the island loads for an extension gets **`ext`**, its API, and can `import Flux`, the
island's controls under names that stay put across versions:

```qml
import QtQuick
import Flux

ExtPage {
    id: page
    readonly property int taps: ext ? ext.store.get("taps", 0) : 0
    Button {
        anchors.centerIn: parent
        text: "Tapped " + page.taps + " times"
        onClicked: page.ext.store.set("taps", page.taps + 1)
    }
}
```

### `ext`

| | |
|---|---|
| `ext.id`, `ext.name`, `ext.version` | Who it is |
| `ext.dir`, `ext.url("logo.png")` | Its folder as a URL, a file in it |
| `ext.settings` | Its settings, each as its type, with the manifest's defaults |
| `ext.onScreen` | Its page / window / game is the one being looked at (stop timers when it isn't) |
| `ext.store.get(key, fallback)`, `ext.store.set(key, value)`, `ext.store.remove(key)`, `ext.data` | What it keeps between runs: JSON values, written a moment after they change, at most 256 KB in all (`%APPDATA%\FluxIsland\extension-data\<id>.json`) |
| `ext.openPage()`, `ext.openFloat()`, `ext.closeFloat()`, `ext.openGame(id)` | Show its page, window or one of its games |
| `ext.toast({ title, subtitle, glyph })` | A note on the island (a click opens the extension) |
| `ext.notify(title, body)` | A notification: kept on the Notifications page, shown on the island |
| `ext.run(name)` | One of your commands (the config file's `commands`) |

`ext` is there from the first line (it's set as the file is made); bindings that read
`ext.settings` or `ext.store` follow their changes.

### `Flux`

| Name | What |
|---|---|
| `ExtPage`, `ExtFloat`, `GameStage` | The roots of a page, a window's content, a game |
| `Theme` | The island's palette right now: `text` `text2` `text3` `accent` `accentSoft` `onAccent` `red` `redSoft` `orange` `orangeSoft` `green` `greenSoft` `yellow` `surface` `raised` `hover` `hairline`, `font`, `monoFont` |
| `Motion` | Animation lengths and curves that follow the user's speed and on/off settings: `Motion.fast` `normal` `slow`, `Motion.ms(n)`, `Motion.enter` `exit` `move` `settle` `pop` `wave` |
| `Card` | A panel as the island's cards look |
| `Icon` (`glyph`, `iconSize`, `iconColor`) | One of the island's icons |
| `Button` (`text`, `glyph`, `primary`, `danger`), `IconButton` (`glyph`, `size`, `iconSize`) | Buttons |
| `Toggle` (`checked`, `toggled(v)`), `Slider`, `Stepper` (`value`, `from`, `to`, `step`, `changed(v)`), `Segmented` (`model`, `currentIndex`, `selected(i)`) | Controls |
| `CascadeBeats` (`pageKey: ext.id`, `count`; `beat(i)`, `lift(i)`) | A page's parts arriving one after another, like the island's own pages |
| `RoundedImage`, `RollingText` | A picture with real round corners; digits that roll as they change |

<a id="icons"></a>Icon names: `home music ai sparkles timer focus todo shelf folder system games search
caffeine walls settings play pause prev next stop plus minus close check trash edit pin copy
download file sun moon cloud bolt battery bell calendar chevron-left chevron-right chevron-up
chevron-down arrow-left arrow-right refresh undo shuffle user palette layers keyboard info app
terminal calculator globe clock database shield gauge send blocks sudoku flag mine star extension`,
and more in `qml/components/FluentIcon.qml`.

Anything else of the island's (`Backend`, its other components) isn't part of the API: it can
change in any version, and an extension that uses it may break with the next update.

## Pages

The page's root is an `ExtPage`, sized to the page's room: the manifest's `height` and the
island's width. It's built the first time the island is on it (or next to it), and kept. Name your
own things (`page.taps`, `page.ext`), not bare names: a page is built in a slot whose own
properties (`key`, `url`, `rev`, `info` …) come first for an unqualified name.

## Floating windows

The content's root is an `ExtFloat`; its `title` shows on the window's strip. The island draws the
window around it: the card, the strip it's dragged by, close, the resize edges, and the tuck into
a tab when it's pushed past a screen's outer edge (or flung there). It remembers where the window
was and whether it was tucked. A window exists only while it's open: each one costs a render
thread and graphics memory, so open it when it's wanted.

## Games

A game's root is a `GameStage`. The Games page shows its card (the manifest's `title`, `sub`,
`color`, `icon` and the best score) and, while it's open, the title with your `status` and
`detail`, and the back and restart buttons.

| | |
|---|---|
| `status`, `detail` | The two chips in the header ("Score 12", "Best 40") |
| `best` | The best score so far, kept by the island (higher is better) |
| `paused` | Set while the page isn't on screen: stop your clock |
| `function key(event)` | A key while it's open (`event.key`: `Qt.Key_Left` …); return true when you used it |
| `function restart()` | Start a new round (the restart button, the game-over card's "Play again") |
| `finished(score, title, subtitle)` | A round ended: the island keeps the best score and shows its game-over card |

## Home tiles

A tile from `tiles` joins the ones Settings → Pages & Home offers; a click opens the extension's
page or window. One whose `id` the island or one of your commands already uses is left out.

## Settings

Each one is a row in Settings → Extensions (under the extension, while it's on) and a line in the
config file, in a block of its own under `plugin`:

```ini
plugin {
    snake {
        speed = 7
        walls = on
    }
}
```

| `type` | Row | Value |
|---|---|---|
| `bool` | a switch | true / false (`on` / `off` in the file) |
| `int`, `number` | a stepper | kept between `min` and `max` |
| `choice` | segments | one of `choices` |
| `text` | a text box | a string |

`label` and `desc` say what it is; `default` is what it is until someone changes it. A value the
file gets wrong falls back to the default and is named on the extension's row.

## Rules that keep the island light

The island runs all day; an extension is part of it.

- **No animation that runs forever.** Animate what changes, and stop. A game's loop runs only
  while it's played (`running: started && !paused`).
- **Stop when nobody's looking.** Timers and polling only while `ext.onScreen` (a game: while
  `!paused`).
- **`ext.store` is for what must survive a restart**, not for every frame: each change is written
  to disk (a moment later), and 256 KB is the most it keeps.
- **A floating window costs a window** (~15–25 MB and its own threads). Don't open one just in case.
- **Animate through `Motion`**, so the user's speed and "animations off" reach your extension too.

## Trust

An extension runs as part of the island, like a plugin in Neovim or zsh: it can do whatever the
island can. There's no sandbox. Install and turn on only extensions whose source you trust, the
way you would a script. An extension is off until you turn it on.

## Command line

```powershell
FluxIsland.exe --ext new <id> [page|float|game]   # a starter, loaded at once if the island runs
FluxIsland.exe --ext list                         # what's found, what's on, what's wrong
FluxIsland.exe --ext path                         # where installed extensions live
```

`--ipc ext …` talks to the running island: `load <id>`, `unload <id>`, `reload [id]`,
`dev <folder>` (load a folder as one being written), `new <id> [kind]`, `open <id>` (its page, or
its window), `float <id>`, `game <id> <game>`, `folder [id]`. See [ipc.md](ipc.md).

## When something's wrong

- **It isn't listed, or it's listed with a problem:** Settings → Extensions or `--ext list` says
  what's wrong with its manifest.
- **Its page is empty:** a QML error. Start the island with `FLUX_QML_LOG=<file>` to have every QML
  warning written down, with the file and line.
- **A setting doesn't take:** its row says when the config file's value isn't one it accepts.

Coming later: a helper program in any language (Python, Node, …) that talks to the extension's QML,
and installing extensions straight from GitHub.
