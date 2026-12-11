# Settings

An extension's own settings, the way GNOME extensions have theirs. You declare them in the
manifest, and each one is:

- a row on the extension's page in Settings → Extensions (its **Settings** tab, also opened by the
  gear on its row),
- a line in the config file, in its `plugin` block,
- a value in `ext.settings`, and in its helper's `hello` and `settings` messages.

The island builds the page from what you declare. If you want a page of your own (buttons, a
preview, rows laid out your way), add a [settings page](#a-settings-page-of-your-own) as well.

## Declaring them

```json
"settings": [
  { "group": "Game", "desc": "How it plays" },
  { "key": "speed", "type": "int", "style": "slider", "label": "Speed", "default": 8, "min": 4, "max": 16, "unit": "steps/s" },
  { "key": "walls", "type": "bool", "label": "Walls", "desc": "Hitting the edge ends the round", "default": false },
  { "key": "mode", "type": "choice", "label": "Mode", "choices": ["easy", { "value": "hard", "label": "Very hard" }], "show_if": "walls" },
  { "group": "Look" },
  { "key": "color", "type": "color", "label": "Snake color", "desc": "Empty: its own green", "default": "" },
  { "key": "repo", "type": "folder", "label": "Repository", "placeholder": "a folder with .git in it" },
  { "key": "ignore", "type": "list", "label": "Leave out", "default": ["node_modules", "target"] }
]
```

An entry with `group` and no `key` is a **group title**: the settings after it, up to the next
title, share a card with that title (and `desc` under it). Settings before the first title get a
card without one.

| Field | |
|---|---|
| `key` | Its name: lower-case letters, digits, `-` and `_`, at most 32. Unique within the extension |
| `type` | One of the kinds below |
| `label`, `desc` | The row's title (default: the key) and the line under it |
| `default` | Its value until someone changes it |
| `min`, `max`, `step` | `int` and `number`: its range, and how far one step goes |
| `unit` | `int` and `number`: shown after the value (`"s"`, `"%"`, `"px"`) |
| `choices` | `choice`: its options, each a string (shown capitalized) or `{ "value", "label" }` |
| `style` | How it's shown, see below |
| `placeholder` | `text`, `list`, `folder`, `file`: what the empty box says |
| `show_if` | Shown only while another setting is so, see below |
| `filter` | `file`: the files the picker offers, `"Images \| *.png;*.jpg"` |

### Kinds

| `type` | Row in Settings | `ext.settings.<key>` | In the config file |
|---|---|---|---|
| `bool` | a switch | true / false | `on` / `off`, `true` / `false`, `yes` / `no` |
| `int` | a stepper (or a slider) | a whole number, kept between `min` and `max` | `7` |
| `number` | a number box (or a slider) | a number, kept between `min` and `max` | `0.75` |
| `choice` | segments, or a menu | one of the choices' values | `hard` |
| `text` | a text box | a string | `Hello there` |
| `color` | a swatch with a few colors to pick, and its #hex | `"#rrggbb"` or `"#aarrggbb"`, or `""` | `#ff8800` |
| `folder` | a box, and Windows' folder picker | a path | `D:\code\island` |
| `file` | a box, and Windows' file picker | a path | `C:\music\ding.wav` |
| `list` | chips (× takes one out) and a box to add more | an array of strings | `node_modules, target` (a comma splits them) |

A `color` whose `default` is `""` can be set back to none (the swatch with a slash): read that as
"the extension picks". Its default is otherwise a color, and the picker always has one.

### `style`

| `style` | For | |
|---|---|---|
| (none) | | `int`: a stepper · `number`: a box · `choice`: segments for up to 4 short options, a menu for more |
| `slider` | `int`, `number` | A slider, with the value (and `unit`) beside it. Needs `min` and `max`. The setting changes when the slider is let go |
| `segments` | `choice` | Always segments |
| `menu` | `choice` | Always a menu |

### `show_if`

A row that only matters while another setting is so:

| `show_if` | Shown while |
|---|---|
| `"walls"` | `walls` is on |
| `"!walls"` | `walls` is off |
| `"mode=hard"` | `mode` is `hard` |
| `"mode!=easy"` | `mode` isn't `easy` |

It's hidden, not reset: its value stays, and so does its line in the config file.

Each row has a button that puts it back to its `default` (it shows once the value isn't that).

## In the config file

Every setting is in `fluxisland.conf` too, in the extension's block under `plugin`, so people can
set up an extension without opening Settings (and keep it with their dotfiles):

```ini
plugin {
    snake {
        speed = 7
        walls = on
        color = #e0af68
        ignore = node_modules, target, dist
    }
}
```

Settings writes changes back to the file; the file's changes reach a running island as soon as
it's saved.

- A key that isn't there has its `default`.
- A key left empty (`color =`) is empty for the kinds that can be (`text`, `color`, `folder`,
  `file`, an empty `list`); the others take their `default`.
- A value the file gets wrong (a word where a number goes, a choice that isn't one, `red` for a
  color) falls back to the default, and the extension's page says which and why.

## Reading them

```qml
// with the manifest's default, should the setting be missing
readonly property int speed: ext && ext.settings.speed !== undefined ? ext.settings.speed : 8
readonly property color tint: ext && ext.settings.color ? ext.settings.color : "#9ece6a"
```

`ext.settings` is a new object whenever a setting changes, so bindings like these follow it. A
helper program gets them in its `hello` and a `settings` message on every change
([Helper programs](helpers.md)).

To change one from your own QML (a toggle on your page, say): `ext.setSetting("walls", true)`. It's
checked and kept in range as Settings would, and written to the config file. `ext.openSettings()`
opens your extension's page in Settings, on its settings (a gear button on your page).

Settings are for what the user chooses. What the extension itself keeps (a score, a list, a
position) goes in [`ext.store`](api.md#what-it-keeps).

## A settings page of your own

For more than rows (a button that resets something, a preview, your own layout), give the
manifest a `prefs` file, like GNOME's `prefs.js`:

```json
"prefs": "Prefs.qml"
```

Its root is a `SettingsPage`. It's shown on the extension's Settings tab instead of the page the
island builds, and gets `ext` like your other QML. Lay it out with the components Settings itself
uses:

```qml
import QtQuick
import Flux

SettingsPage {
    id: prefs

    SettingsGroup {
        title: "Game"
        desc: "How it plays"
        SettingField { key: "speed" }      // a declared setting: its row, made for you
        SettingField { key: "walls" }
    }

    SettingsGroup {
        title: "Your scores"
        SettingRow {                       // a row of your own: anything on its right
            title: "Start over"
            desc: "Forgets every round you played"
            Button {
                text: "Clear"
                danger: true
                onClicked: prefs.ext.store.remove("runs")
            }
        }
    }

    // or every declared setting, in its groups, as the island would build them
    // SettingsForm {}
}
```

| Component | |
|---|---|
| `SettingsPage` | The root. `ext`; lays its children out top to bottom, 18 px apart |
| `SettingsGroup` | A card: `title` (shown in capitals), `desc`, and its rows |
| `SettingField` | A declared setting's row, by `key`: the control its kind and `style` take, `show_if`, the back-to-default button, the config file. A key the manifest doesn't declare shows as an error row |
| `SettingsForm` | All the declared settings in their groups (`keys: ["speed", "walls"]`: only those) |
| `SettingRow` | A row: `title`, `desc`, and controls as its children, on the right. `level: 1` nests it under the row above; `available: false` dims it |
| `TextField` | A text box: `value`, `placeholder`, `mono`, `committed(text)` |
| `ColorField` | A color: `value`, `allowNone`, `picked(color)` |
| `ChoiceMenu` | A menu: `model` (strings or `{ value, label }`), `currentValue`, `selected(value)` |
| `ListField` | A list of words: `value`, `placeholder`, `changed(list)` |

And the rest of the SDK: `Toggle`, `Stepper`, `Slider`, `Segmented`, `Button`, `IconButton`
([the SDK](sdk.md)). With your own controls, change a setting with `ext.setSetting(key, value)`:
only settings the manifest declares are kept, so declare every one your page sets, even the ones
it shows its own way.

- The page is built only while the extension is on. Off, its Settings tab shows the page built
  from `settings` (if it declares any) and says the rest shows once it's on.
- It reloads with the rest of your files while you write it, and a mistake in it shows why
  (Reload, Copy, Log), as a page does.
- Keep timers and helpers out of it: it's open while someone changes settings, nothing more.
