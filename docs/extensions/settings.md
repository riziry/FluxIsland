# Settings

An extension's own settings, declared in its manifest. Each one is a row in Settings → Extensions
(under the extension, while it's on), a line in the config file, and a value in `ext.settings`.

```json
"settings": [
  { "key": "speed", "type": "int", "label": "Speed", "desc": "Steps a second", "default": 8, "min": 4, "max": 16 },
  { "key": "walls", "type": "bool", "label": "Walls", "desc": "Hitting the edge ends the round", "default": false },
  { "key": "paper", "type": "choice", "label": "Paper", "choices": ["yellow", "pink", "blue"], "default": "yellow" },
  { "key": "greeting", "type": "text", "label": "Greeting", "default": "Hello" }
]
```

| Field | |
|---|---|
| `key` | Its name: lower-case letters, digits, `-` and `_`, at most 32. Unique within the extension |
| `type` | One of the kinds below |
| `label`, `desc` | The row's title (default: the key) and the line under it |
| `default` | Its value until someone changes it |
| `min`, `max`, `step` | `int` and `number`: its range, and how far one press of the stepper goes |
| `choices` | `choice`: its options, as strings |

| `type` | Row in Settings | `ext.settings.<key>` |
|---|---|---|
| `bool` | a switch | true / false |
| `int` | a stepper | a whole number, kept between `min` and `max` |
| `number` | a stepper | a number, kept between `min` and `max` |
| `choice` | segments | one of `choices` |
| `text` | a text box | a string |

## In the config file

Every setting is in `fluxisland.conf` too, in the extension's block under `plugin`, so people can
set up an extension without opening Settings (and keep it with their dotfiles):

```ini
plugin {
    snake {
        speed = 7
        walls = on
    }
}
```

A `bool` is `on`/`off`, `true`/`false` or `yes`/`no`. Settings writes changes back to the file; the
file's changes reach a running island as soon as it's saved.

A value the file gets wrong (a word where a number goes, a choice that isn't one) falls back to the
default, and the extension's row in Settings says which and why.

## Reading them

```qml
// with the manifest's default, should the setting be missing
readonly property int speed: ext && ext.settings.speed !== undefined ? ext.settings.speed : 8
```

`ext.settings` is a new object whenever a setting changes, so bindings like this follow it. A
helper program gets them in its `hello` and a `settings` message on every change
([Helper programs](helpers.md)).

Settings are for what the user chooses. What the extension itself keeps (a score, a list, a
position) goes in [`ext.store`](api.md#what-it-keeps).
