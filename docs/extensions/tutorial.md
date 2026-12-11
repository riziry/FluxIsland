# Tutorial: your first extension

From nothing to a published extension, a step at a time. You'll make a small page that counts
something, give it a setting, remember its count between runs, add a floating window, and
publish it on GitHub. Each step works on its own, and you see it in the island as you save.

You need Flux Island running, a text editor, and for the last step a GitHub account. Knowing some
QML helps, but each step shows all the code it needs.

- [1. Make it](#1-make-it)
- [2. Turn on debug mode](#2-turn-on-debug-mode)
- [3. Change the page](#3-change-the-page)
- [4. Remember something](#4-remember-something)
- [5. Give it a setting](#5-give-it-a-setting)
- [6. Add a floating window](#6-add-a-floating-window)
- [7. When something breaks](#7-when-something-breaks)
- [8. Publish it](#8-publish-it)
- [Where next](#where-next)

## 1. Make it

Settings → Extensions → **Develop** → **New extension**: pick **Page**, type `cups` as its name, click **Make it**.
Or from a terminal:

```powershell
FluxIsland.exe --ext new cups page
```

The island writes a working extension to `%APPDATA%\FluxIsland\extensions\cups\`, turns it on and
opens its folder. Open the island: there's a new page, *Cups*, at the end of the dock.

The folder has:

| File | What |
|---|---|
| `extension.json` | The manifest: its id and name, what it adds, its settings |
| `Page.qml` | The page |
| `.qmlls.ini` | Points your editor's QML language server at the Flux components (see [Debugging](debugging.md#editor-support)) |

It's loaded as one **being written** (its folder is in `extensions:dev`): each time you save a file
in it, the island reads it again and rebuilds what's on screen.

## 2. Turn on debug mode

Settings → Extensions → Develop → **Debug mode**. While it's on:

- an error in your extension pops up on the island, with the file and line;
- your page gets a small reload button in its top right corner;
- everything your extension logs is kept in its log: Settings → Extensions → your extension → Log.

Leave it on while you work. Turn it off when you're done.

## 3. Change the page

Replace `Page.qml` with this, and save:

```qml
import QtQuick
import QtQuick.Layouts
import Flux

ExtPage {
    id: page
    property int cups: 0

    ColumnLayout {
        anchors.centerIn: parent
        spacing: 10
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: page.cups + (page.cups === 1 ? " cup" : " cups") + " today"
            font.family: Theme.font
            font.pixelSize: 24
            font.weight: Font.DemiBold
            color: Theme.text
        }
        Button {
            Layout.alignment: Qt.AlignHCenter
            text: "One more"
            glyph: "mug"
            primary: true
            onClicked: page.cups += 1
        }
    }
}
```

The page in the island shows the count and a button. A few things to notice:

- **`ExtPage`** is the root of every extension page. The island sizes it to the page's room.
- **`Theme`** is the island's palette right now, so the page follows the user's theme. `Button`
  is the island's own button. Both come from `import Flux` ([the SDK](sdk.md)).
- **`page.cups`**, not plain `cups`: always name your own things through an id. A page is built
  inside a slot of the island whose own names come first (see [Pages](pages.md#names)).

## 4. Remember something

Save again and the count is back to 0: the page was rebuilt. To keep something between rebuilds
and restarts, use **`ext.store`**. `ext` is your extension's API; the island hands it to every
file it loads for you ([the `ext` object](api.md)).

```qml
ExtPage {
    id: page
    // read: with a fallback for the first time
    readonly property int cups: ext ? ext.store.get("cups", 0) : 0
    ...
        Button {
            ...
            onClicked: page.ext.store.set("cups", page.cups + 1)
        }
```

Now the count survives saving, closing the island and restarting. Open the extension's details
in Settings: **What it keeps** shows `{"cups": 3}`. It's saved in
`%APPDATA%\FluxIsland\extension-data\cups.json`.

`cups` is now `readonly` and bound to the store: when you `set`, the island saves it and the
binding updates the page. There's no need to change `page.cups` yourself.

## 5. Give it a setting

Say the user wants a daily goal. Add a `settings` list to `extension.json`:

```json
{
  "id": "cups",
  "name": "Cups",
  ...
  "settings": [
    { "key": "goal", "type": "int", "label": "Daily goal", "desc": "Cups a day", "default": 8, "min": 1, "max": 20 }
  ]
}
```

Save it. Settings → Extensions → *Cups* (or the gear on its row) now has a **Daily goal** stepper. In the page, read it
from `ext.settings`:

```qml
    readonly property int goal: ext ? ext.settings.goal : 8
    ...
        Text {
            text: page.cups + " of " + page.goal
            color: page.cups >= page.goal ? Theme.green : Theme.text
            ...
        }
```

The user can also set it in the config file, where every setting lives:

```ini
plugin {
    cups {
        goal = 6
    }
}
```

[Settings](settings.md) has the other kinds: switches, choices and text.

## 6. Add a floating window

A window lives on the desktop, outside the island. Add `float` to `extension.json`:

```json
  "float": { "file": "Window.qml", "width": 260, "height": 200 },
```

Make `Window.qml`:

```qml
import QtQuick
import Flux

ExtFloat {
    id: win
    title: "Cups"
    readonly property int cups: ext ? ext.store.get("cups", 0) : 0

    Text {
        anchors.centerIn: parent
        text: win.cups
        font.family: Theme.font
        font.pixelSize: 48
        color: Theme.text
    }
}
```

And a button on the page that opens it:

```qml
        Button {
            text: "Window"
            glyph: "popout"
            onClicked: page.ext.openFloat()
        }
```

The window shows the same count, because both read the same store. Drag it by its top strip;
push it past the screen's edge and it tucks into a tab. The island remembers where it was.
[Floating windows](windows.md) has the rest.

## 7. When something breaks

Make a mistake on purpose: in `Page.qml`, write `colour: Theme.text` instead of `color`, and save.

- The page shows an **error card**: *Cups's page didn't load*, with Qt's words for it:
  `Page.qml:14:13: Cannot assign to non-existent property "colour"`. It has **Reload**, **Copy**
  and **Log** buttons.
- In debug mode the error also pops up on the island.
- Settings → Extensions → *Cups* shows **1 error**; its log has the line with the time.

Fix it and save: the page comes back. Errors that happen while the page runs (a `TypeError` in a
click handler, say) don't stop the page: they go to the log and, in debug mode, pop up. `console.log`
and `ext.log(...)` go to the same log. [Debugging](debugging.md) has the whole picture, and the
mistakes people make most.

## 8. Publish it

1. Make a GitHub repository for it, say `you/flux-cups`, with the extension's files at its top
   (`extension.json` next to the README).
2. Copy [the template's workflow](../../extensions/template/.github/workflows/release.yml) to
   `.github/workflows/release.yml` in your repository. (Starting from the template gives you this
   already: `FluxIsland.exe --ext new <id> template`.)
3. In `extension.json`, set `"version": "1.0.0"`, your `author`, and `"repo": "you/flux-cups"`.
4. Commit, tag and push:

   ```powershell
   git tag v1.0.0
   git push origin main v1.0.0
   ```

The workflow checks that the tag matches the version, zips the extension and makes a GitHub
release with the zip. Anyone can now install it:

```powershell
FluxIsland.exe --ext install you/flux-cups
```

or type `you/flux-cups` in Settings → Extensions → **Get more**. Before it's installed they see
what a read of its files found it can do, and install it if they trust it. Each later release
(`v1.1.0` …) shows up for them as an update. See [Publishing](publishing.md).

## Where next

- A game on the Games page: [Games](games.md), and the `snake` example.
- Something QML can't do (run a program, read files, talk to a device): a [helper program](helpers.md)
  in any language.
- Before you share it: [Rules](rules.md), to keep the island light for the people who install it.
