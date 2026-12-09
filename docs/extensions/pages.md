# Pages

A page in the open island, next to Home, Media and the rest. The dock shows its icon; the user
reaches it by swiping, clicking the dock, a hotkey for the next page, `--ipc expand <id>`, or a
Home tile.

```json
"page": { "file": "Page.qml", "label": "Cups", "icon": "mug", "height": 200 }
```

```qml
import QtQuick
import Flux

ExtPage {
    id: page
    Text {
        anchors.centerIn: parent
        text: "Hello from " + (page.ext ? page.ext.name : "")
        color: Theme.text
        font.family: Theme.font
    }
}
```

## Its room

The root is an `ExtPage`, sized to the page: the manifest's `height` (the dock below it adds its
own), and the open island's width, which is at least the manifest's `width` if it gives one. Lay things out with anchors or layouts
that fill it; leave about 16–20 px at the sides like the island's own pages.

## When it's built

- It's built the first time the island is on it or right next to it, and kept from then on: going
  to another page or closing the island doesn't take it down. Its state (properties, scroll
  positions) survives that.
- `ext.onScreen` is true while it's the page being looked at in the open island. Use it to start
  and stop anything that runs (timers, animations, polling).
- In a development folder, saving one of its files takes it down and builds it again from disk.
  What it must keep across that goes in `ext.store`.

```qml
Timer {
    interval: 1000
    repeat: true
    running: page.ext && page.ext.onScreen
    onTriggered: page.now = new Date()
}
```

## Its order and visibility

It joins the island's pages at the end. People move or hide it like the island's own: Settings →
Pages, or the config file by its id:

```ini
pages {
    order = home, cups, media, calendar
    hidden = shelf
}
```

## The keyboard

A `TextInput` or `TextEdit` takes the keyboard when it's clicked, as anywhere in the island. With
`"keyboard": true`, the island takes the keyboard as soon as it opens on the page, so typing works
without a click first (the launcher's way).

## Names

Name your own things through your root's id: `page.cups`, `page.ext`, not bare `cups`. A page is
built inside a slot of the island's, and that slot's own names (`key`, `url`, `rev`, `info`,
`item`, `win` …) come first for a bare name. A bare `key` in your page is the slot's, not yours.

## Entrance

The island's pages bring their parts in one after another as they open. `CascadeBeats` does the
same for yours ([the SDK](sdk.md#cascadebeats)).

## Home tiles

A tile is a shortcut on Home that opens the extension's page or window:

```json
"tiles": [ { "id": "cups", "label": "Cups", "icon": "mug", "opens": "page" } ]
```

Tiles join the ones Settings → Pages & Home offers; the user picks which Home shows (config:
`pages:home_tiles = search, cups, timer`). A tile whose `id` the island or one of the user's commands
already uses is left out.
