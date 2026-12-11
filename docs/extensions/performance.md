# Loading and performance

Everything here has a default that suits most extensions, so a first extension needs none of it.
When you know what yours needs (a page that's heavy, one you want ready at once, a helper that
should linger, more room for data), change it in `extension.json`. People who use your extension
can change the loading of any page, yours or the island's, in the config file or Settings →
Advanced → Page loading.

| What | Default | Where you change it |
|---|---|---|
| When a page is built | `near`: when the island is on it or next to it | `page.build` · user: `pages:build` |
| How long a page is kept after you leave it | kept | `page.release` · user: `pages:release` |
| Compiled ahead in the background | yes | `page.preload` · user: `pages:precompile` |
| Built across frames | yes | `page.async` |
| How much it keeps (`ext.store`) | 256 KB | `data.max_kb` |
| How soon a change to its data is written | 0.4 s | `data.save_ms` |
| How long its helper stays after its UI goes | 60 s | `helper.stop_after` |
| How many crashes a minute its helper gets | 3 | `helper.restarts` |
| Its window can be resized | yes | `float.resizable` |
| Work off the UI thread | none | `Worker` in [the SDK](sdk.md#worker) |

- [Pages: when they're built and kept](#pages-when-theyre-built-and-kept)
- [Data](#data)
- [Helper programs](#helper-programs)
- [Threads: `Worker`](#threads-worker)
- [Windows](#windows)
- [For the people using it: overrides and switches](#for-the-people-using-it-overrides-and-switches)

## Pages: when they're built and kept

```json
"page": { "file": "Page.qml", "build": "visit", "release": 120, "preload": true, "async": true }
```

| Field | Values | Default | |
|---|---|---|---|
| `build` | `start` · `near` · `visit` | `near` | **start**: built as the island starts, ready at once (it costs memory from the start). **near**: built when the island is on it or right next to it, so it's ready before you swipe there. **visit**: built only when it's the page on screen (the first look waits a frame or two) |
| `release` | seconds, 0–86400 | 0 | Let it go this long after it was last on screen, to free its memory; it's built again on the next visit. 0 keeps it once built. While the island is on it or right next to it, it's never let go |
| `preload` | true / false | true | Compiled ahead in the background a few seconds after start (when `pages:preload` is on), so a first visit only builds it. Pages in a development folder are never compiled ahead (each save must read them fresh) |
| `async` | true / false | true | Built across frames, so swiping to it never hitches. `false` builds it in one go: right for a page that must be complete the moment it shows |

**Which to pick:**

- A light page you open often: the defaults.
- A heavy page you open now and then (a big list, a chart, a game board): `"build": "visit", "release": 120`.
  It costs nothing until it's opened, and gives its memory back two minutes after.
- A page that must be there instantly, every time: `"build": "start"`.

Whatever you pick, **a page that's built keeps running**: its timers and animations go on while
it's off screen unless you stop them. Use `ext.onScreen` ([the `ext` object](api.md#who-it-is)).
A released page starts fresh when it's built again: keep what must survive in `ext.store`.

## Data

```json
"data": { "max_kb": 1024, "save_ms": 2000 }
```

| Field | Range | Default | |
|---|---|---|---|
| `max_kb` | 16–4096 | 256 | The most `ext.store` keeps, in KB. A change past it isn't written (the last good copy stays), its log says so, and a note shows |
| `save_ms` | 100–10000 | 400 | A change is written this long after the last one, so a burst of changes is one write |

The whole store is written at once, so keep it small: settings-like values, a list, a high score.
For a lot of data (files, a cache), have a [helper](helpers.md) keep its own files.

## Helper programs

```json
"helper": { "run": "node helper.js", "start": "open", "stop_after": 300, "restarts": 5 }
```

| Field | Range | Default | |
|---|---|---|---|
| `start` | `open` · `always` | `open` | `open`: it runs while its page, window or game is on screen. `always`: as long as the extension is on |
| `stop_after` | seconds, 0–3600 | 60 | With `start: open`: it stops this long after its UI was last on screen. 0 stops it as soon as the UI goes; longer keeps it warm (no start-up wait when you come back) |
| `restarts` | 1–20 | 3 | It may stop by itself this many times within a minute before the island gives up on it (until its files change or it's turned on again) |

## Threads: `Worker`

Your QML runs on the island's UI thread: a long loop in it (sorting thousands of things, parsing a
big text, a game's search) holds up the island while it runs. Move it to a `Worker`, JavaScript on
a thread of its own:

```qml
import Flux

ExtPage {
    id: page
    property var sorted: []
    Worker {
        id: worker
        source: page.ext ? page.ext.url("sort.mjs") : ""
        onMessage: function(answer) { page.sorted = answer.items }
    }
    Button { text: "Sort"; onClicked: worker.sendMessage({ items: page.bigList }) }
}
```

```js
// sort.mjs: plain JavaScript (no QML, no ext)
WorkerScript.onMessage = function (msg) {
  const items = msg.items.slice().sort((a, b) => a.name.localeCompare(b.name));
  WorkerScript.sendMessage({ items });
};
```

What goes back and forth is copied (plain values, lists, objects), so send it what it needs, not
everything. For work JavaScript can't do at all (run programs, read files), use a
[helper program](helpers.md), which is a process of its own.

## Windows

```json
"float": { "file": "Window.qml", "width": 280, "height": 200, "tuck": true, "resizable": false }
```

`resizable: false` takes away the resize edges (a fixed-size widget). A window costs a window either
way (its own render thread and graphics memory): it exists only while it's open.

## For the people using it: overrides and switches

**Any page's loading**, the island's own and extensions', can be changed by the user. Settings →
Advanced → **Page loading** lists every page with its build mode and release time, says what its
default is, and has a button to go back to it. In the config file, each is a list of `page:value`:

```ini
pages {
    build = ai:visit, games:visit, my-notes:start
    release = games:2m, system:90, snake:keep
    precompile = ai:off
}
```

A value given there wins over the page's own default (an extension's manifest, or the island's).
Home is always built at start and kept.

**Switches**, in Settings → Extensions (*Use extensions* and *Helper programs* on top, *Installs from
GitHub* under Get more, *Reload on save* and *Debug mode* under Develop) and the config file:

```ini
extensions {
    enabled = true    # extensions at all: off, none is looked for, loaded or run
    helpers = true    # helper programs may run
    github = true     # installs and updates from GitHub
    watch = true      # development folders reload on save
    debug = false     # debug mode
}
```

With `enabled = false` the island is as it is without any extension: nothing is scanned, no page,
window, game, tile or helper of theirs exists, and what they keep stays on disk for when they're
back.
