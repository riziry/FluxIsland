# The Flux SDK

`import Flux` gives an extension the island's own look: its controls, its palette and its motion,
under names that stay put across versions. Use them and your extension looks like part of the
island, follows the user's theme, and slows down or stands still with the user's animation
settings.

```qml
import QtQuick
import QtQuick.Layouts
import Flux
```

Your editor can know them too: see [Debugging → Editor support](debugging.md#editor-support).

- [Roots](#roots): `ExtPage`, `ExtFloat`, `GameStage`
- [Theme](#theme) · [Motion](#motion)
- [Card](#card) · [Icon](#icon) · [Button](#button) · [IconButton](#iconbutton)
- [Toggle](#toggle) · [Slider](#slider) · [Stepper](#stepper) · [Segmented](#segmented)
- [CascadeBeats](#cascadebeats) · [RoundedImage](#roundedimage) · [RollingText](#rollingtext) · [Worker](#worker)
- [Settings pages](#settings-pages): `SettingsPage`, `SettingsGroup`, `SettingField`, `SettingsForm`, `SettingRow`, `TextField`, `ColorField`, `ChoiceMenu`, `ListField`

**The controls don't change themselves.** A `Toggle` says the user flipped it (`toggled(v)`); you
set `checked`, usually from what you keep. That way what's shown is always what's true:

```qml
Toggle {
    checked: page.ext.store.get("on", false)
    onToggled: function(v) { page.ext.store.set("on", v) }
}
```

## Roots

| Type | Is the root of | Has |
|---|---|---|
| `ExtPage` | A page ([Pages](pages.md)) | `ext` |
| `ExtFloat` | A floating window's content ([Floating windows](windows.md)) | `ext`, `title` (shown on the window's strip) |
| `GameStage` | A game ([Games](games.md)) | `ext`, `status`, `detail`, `best`, `paused`, `finished(score, title, subtitle)`, `key(event)`, `restart()` |

## Theme

A singleton: the island's palette right now. It follows the theme, a palette taken from the
wallpaper, and the config file's `theme { … }`.

| Property | |
|---|---|
| `Theme.text`, `Theme.text2`, `Theme.text3` | Words: main, secondary, faint |
| `Theme.accent`, `Theme.accentSoft`, `Theme.onAccent` | The accent, a faint fill of it, words on it |
| `Theme.red` / `redSoft`, `Theme.orange` / `orangeSoft`, `Theme.green` / `greenSoft`, `Theme.yellow` | Signal colors and faint fills of them |
| `Theme.surface`, `Theme.raised`, `Theme.hover`, `Theme.hairline` | A card on the island, a raised one, under the pointer, a line between things |
| `Theme.font`, `Theme.monoFont` | Font families |

## Motion

A singleton: lengths and curves that follow the user's speed setting, and are 0 with animations
off. Animate through it, never with bare numbers.

| | |
|---|---|
| `Motion.instant`, `fast`, `normal`, `slow`, `emphasis` | Durations in ms (70, 140, 220, 340, 520 at normal speed) |
| `Motion.ms(n)` | `n` ms, scaled the same way |
| `Motion.enter`, `exit`, `move`, `settle`, `wave`, `pop` | Easing curves: arriving, leaving, from place to place, a soft landing, back and forth, a little overshoot |
| `Motion.on` | Animations are on at all |

```qml
Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.enter } }
```

## Card

A panel the way the island's cards look: a faint fill, a hairline, rounded. Put your items inside.

| Property | Default | |
|---|---|---|
| `radius` | 14 | |
| `hovered` | false | Set it (from a `MouseArea`/`HoverHandler`) to light it up |

## Icon

One of the island's line icons.

| Property | Default | |
|---|---|---|
| `glyph` | `""` | Its name |
| `iconSize` | 14 | |
| `iconColor` | `Theme.text` | |
| `strokeWeight` | 2.0 | |

Names: `activity ai app arrow-down arrow-left arrow-right attach battery bell blocks bluetooth bolt
caffeine calculator calendar camera check checkbox checkbox-checked chevron-down chevron-left
chevron-right chevron-up clock close cloud cloud-moon cloud-sun copy database dock download drag
drop edit eraser ethernet extension eye eye-off file flag focus fog folder games gauge globe home
info keyboard layers lock lyrics maximize media mic mic-off mine minimize minus monitor moon motion
mug music new-chat next palette pause pin play plus popout prev puzzle rain refresh search send
settings shelf shield shuffle snow sparkles star steam stop storm sudoku sun swap system target
terminal timer todo trash undo user volume-1 volume-3 volume-x wallpaper walls wifi wifi-off`.

## Button

A pill-shaped button with words and an optional icon.

| Property | Default | |
|---|---|---|
| `text`, `glyph` | `""` | Its words, its icon |
| `primary` | false | The one call to action: filled with the accent |
| `danger` | false | Something that deletes or can't be undone: red |
| `selected` | false | A chosen option among several: tinted, quieter than `primary` |
| `busy` | false | Working on it: a turning arc in place of the icon (pair with `enabled: false`) |
| `animateWidth` | false | Its width eases to fit new words |
| `pillHeight`, `fontSize`, `hPad` | 30, 12, 14 | Its size |
| **signal** `clicked()` | | |

## IconButton

A round button with an icon only.

| Property | Default | |
|---|---|---|
| `glyph` | `""` | |
| `size`, `iconSize` | 28, 13 | |
| `iconColor`, `hoverIconColor` | `Theme.text2`, `Theme.text` | |
| `normalBg`, `hoverBg` | transparent, `Theme.hover` | |
| `tooltipText` | `""` | A tip after the pointer rests on it |
| **signal** `clicked()` | | |

## Toggle

An on/off switch.

| Property | |
|---|---|
| `checked` | Whether it's on (you set it) |
| **signal** `toggled(bool value)` | The user flipped it: `value` is what they want |

## Slider

| Property | Default | |
|---|---|---|
| `from`, `to`, `value` | 0, 1, 0.5 | Its range and where it is (you set `value`) |
| `stepSize` | 0 | Snap to steps (0: none) |
| `fillColor`, `trackColor` | `Theme.accent`, `Theme.hover` | |
| **signal** `moved(real newValue)` | | While it's dragged |
| **signal** `committed(real finalValue)` | | When it's let go (save here) |

## Stepper

− value + for a whole number in a range; holding a button repeats.

| Property | Default | |
|---|---|---|
| `value`, `from`, `to`, `step` | 0, 0, 100, 1 | (you set `value`) |
| `format` | `String(v)` | A function that shows a value: `function(v) { return v + " min" }` |
| **signal** `changed(int newValue)` | | |

## Segmented

A row of options, one chosen.

| Property | Default | |
|---|---|---|
| `model` | `[]` | Its options' labels (strings) |
| `currentIndex` | 0 | The chosen one (you set it) |
| `segWidth`, `segHeight` | 80, 30 | Each option's size |
| **signal** `selected(int index)` | | |

## CascadeBeats

A page's parts arriving one after another as the island opens on it, like the island's own pages.
It does nothing (every beat stays at 1) with animations off.

| | Default | |
|---|---|---|
| `pageKey` | `""` | Your page's key: `ext.id` |
| `count` | 4 | How many parts |
| `beat(i)` | | 0 → 1 for part `i`: bind its `opacity` |
| `lift(i)` | | A few px → 0: bind its `Translate { y }` |

```qml
CascadeBeats { id: beats; pageKey: page.ext ? page.ext.id : ""; count: 2 }
Text { opacity: beats.beat(0); transform: Translate { y: beats.lift(0) } }
Card { opacity: beats.beat(1); transform: Translate { y: beats.lift(1) } }
```

## RoundedImage

A picture with real round corners (a rounded `Rectangle` with `clip` clips square).

| Property | |
|---|---|
| `source`, `fillMode`, `sourceSize`, `asynchronous`, `cache` | As `Image` |
| `radius` | Its corners (default 8) |
| `status`, `paintedWidth`, `paintedHeight` | Read only, as `Image` |

## RollingText

Text whose digits roll as they change: a score, a count, a time.

| Property | Default | |
|---|---|---|
| `text` | `""` | |
| `pixelSize`, `weight`, `color`, `fontFamily` | 14, normal, `Theme.text`, the island's | |
| `direction` | 1 | 1: rolls up, -1: down |
| `autoDirection` | false | Up when the number grows, down when it shrinks |

## Worker

JavaScript on a thread of its own, for work that would hold up the island if your page did it (Qt's `WorkerScript` under a name that stays put). See [Loading and performance](performance.md#threads-worker).

| | |
|---|---|
| `source` | A `.mjs` file in your folder: `page.ext.url("worker.mjs")` |
| `sendMessage(obj)` | Send it work (copied: plain values, lists, objects) |
| **signal** `message(obj)` | Its answer (`onMessage: function(answer) {…}`) |
| `ready` | It's loaded and can take messages |

The worker file is plain JavaScript (no QML, no `ext`): `WorkerScript.onMessage = function(m) {…}` and `WorkerScript.sendMessage(answer)`.

## Settings pages

What Settings → Extensions is made of, for an extension's own settings page (its manifest's
`prefs`). How to put one together, with an example: [Settings](settings.md#a-settings-page-of-your-own).

| Type | | Properties |
|---|---|---|
| `SettingsPage` | The page's root | `ext` (the island sets it) |
| `SettingsGroup` | A card of rows | `title` (shown in capitals), `desc` |
| `SettingField` | A declared setting's row, its control picked by its kind and `style` | `key`; `level` (nested under the row above) |
| `SettingsForm` | Every declared setting, a card per group | `keys` (only these) |
| `SettingRow` | A row: words on the left, its children (controls) on the right | `title`, `desc`, `descError` (red), `level`, `available` (false: dimmed, inert), `valueText` (a value beside the control) |
| `TextField` | A text box | `value`, `placeholder`, `mono`, `password`; **signal** `committed(text)` (Enter, Tab or clicking away, with new words) |
| `ColorField` | A swatch (a click offers a few colors) and its #hex | `value`, `allowNone`; **signal** `picked(color)` |
| `ChoiceMenu` | A button with a list under it | `model` (strings or `{ value, label }`), `currentValue`, `menuWidth`; **signal** `selected(value)` |
| `ListField` | Words as chips, and a box to add one | `value` (a list), `placeholder`, `fieldWidth`; **signal** `changed(list)` |

Like the other controls, these don't change themselves: set `value` from `ext.settings` and
answer the signal with `ext.setSetting(key, value)`. `SettingField` does both for you.
