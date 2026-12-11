# The `ext` object

Every QML file the island loads for an extension (its page, its window's content, its games) gets
**`ext`**: the extension's API. It's set as the file is made, so it's there from the first line,
and bindings that read it follow its changes.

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

Write `ext ? … : fallback` where a binding reads it at the very start, and reach it through your
root's id (`page.ext`) from nested items.

## Who it is

| | |
|---|---|
| `ext.id` | Its id (the manifest's) |
| `ext.name`, `ext.version` | From the manifest |
| `ext.dir` | Its folder, as a `file:///` URL |
| `ext.url(path)` | A file in its folder as a URL: `Image { source: page.ext.url("logo.png") }` |
| `ext.onScreen` | Its page, window or game is the one being looked at. Stop timers and polling while it's false |
| `ext.debug` | Debug mode is on (`extensions:debug`): show extra things while you write it, if you like |

## Its settings

| | |
|---|---|
| `ext.settings` | Its [settings](settings.md), by key, each as its type (`ext.settings.speed` is a number, a `bool` is true/false). Every key is there: a value nobody set is the manifest's `default` |
| `ext.setSetting(key, value)` | Change one (a declared one: others aren't kept), as its row in Settings would: checked, kept in range, written to the config file, told to its helper |
| `ext.openSettings()` | Open Settings → Extensions on its page, at its settings (a gear button on your page) |

The object is replaced when a setting changes, so a binding that reads `ext.settings.speed` updates
by itself.

## What it keeps

| | |
|---|---|
| `ext.store.get(key, fallback)` | A value it kept, or `fallback` |
| `ext.store.set(key, value)` | Keep a JSON value (a number, string, bool, list or object) under `key`. `null` removes it |
| `ext.store.remove(key)` | Remove it |
| `ext.data` | Everything it keeps, as one object (read only) |

It's saved to `%APPDATA%\FluxIsland\extension-data\<id>.json` a moment after it changes, survives
restarts, updates and turning the extension off and on, and stays when the extension is removed
(for if it comes back). At most 256 KB in all, unless its manifest's `data.max_kb` says otherwise:
a change past that isn't saved, its log says so, and a note shows. A change is written 0.4 s after
the last one (`data.save_ms`); see [Loading and performance](performance.md#data).
Every file of the extension sees the same store (the page and the window agree).

Keep what must survive a restart there, not what changes every frame: each `set` reaches the
island and, a moment later, the disk.

## Showing things

| | |
|---|---|
| `ext.openPage()` | Open the island on its page (or, without a page, open its window) |
| `ext.openFloat()`, `ext.closeFloat()` | Open or close its floating window |
| `ext.openGame(id)` | Open one of its games (by the `id` in its manifest) on the Games page |
| `ext.toast({ title, subtitle, glyph })` | A short note on the island. A click opens the extension. `glyph`: an [icon name](sdk.md#icon) |
| `ext.notify(title, body)` | A notification: shown on the island like an app's, and kept on the Notifications page |
| `ext.run(name)` | Run one of the user's commands (the config file's `commands` section) by name |

## Its helper program

For an extension with a [helper](helpers.md):

| | |
|---|---|
| `ext.state` | The state the helper publishes (`{"type":"state"}` / `"patch"`): an object, `{}` until it says something |
| `ext.send(name, data)` | A message to the helper: it gets `{"type":"message","name":…,"data":…}` |
| `ext.message(name, data)` | A signal: a message from the helper |

```qml
Connections {
    target: page.ext
    function onMessage(name, data) {
        if (name === "done") page.ext.toast({ title: "Done", subtitle: data.what })
    }
}
```

## Its log

| | |
|---|---|
| `ext.log(...)`, `ext.warn(...)`, `ext.error(...)` | A line in its log, like `console.log`: any number of values, objects as JSON. `ext.error` counts as an error (and pops up in debug mode) |

`console.log` from its files lands in the same log, with the file and line. See
[Debugging](debugging.md).

## What isn't API

`ext` and `import Flux` are the API: they keep working across versions. The island's other
objects (`Backend`, its components by their own names, its pages) are its insides: they change
when the island needs them to, and an extension that uses them may break with the next update.
