# Floating windows

A window on the desktop, outside the island: a note, a mini player, a checklist, a monitor. The
island draws the window; your QML fills it.

```json
"float": { "file": "Window.qml", "width": 280, "height": 260, "tuck": true }
```

```qml
import QtQuick
import Flux

ExtFloat {
    id: win
    title: "Note"
    Text {
        anchors.centerIn: parent
        text: "Inside the window"
        color: Theme.text
    }
}
```

## What the island draws

- **The card**: the island's dark glass, rounded, with a hairline.
- **The strip at the top**: the extension's icon and your `title`, and a close button (in debug
  mode, a reload button too). The window is dragged by it.
- **Resizing** from the right edge, the bottom edge and the corner. The size the user gives it is
  kept; the manifest's `width` and `height` are only for the first time. `"resizable": false`
  keeps it at its size (a fixed widget).
- **Tucking**: pushed past a screen's outer edge (or flung toward it), the window tucks into a slim
  tab on that edge; a click or a pull on the tab brings it back. `"tuck": false` turns that off.

Your content fills the card below the strip, with 8 px around it.

## Opening and closing

| From | |
|---|---|
| Its QML | `ext.openFloat()`, `ext.closeFloat()` |
| A Home tile | `"opens": "float"` |
| `ext.openPage()` | Opens the window when the extension has no page |
| A terminal | `FluxIsland.exe --ipc ext float <id>` |

The island remembers whether it was open, where, how big, and whether it was tucked, and puts it
back that way at the next start.

## While it's out

- `ext.onScreen` is true while the window is out, and false while it's tucked into its tab. Stop
  timers and work while it's false.
- The window exists only while it's open: closing it takes your QML down. What must survive goes
  in `ext.store` (the `sticky-note` example saves its text a moment after you stop typing, and on
  close).

## It costs a window

Each open window has its own render thread and graphics memory (about 15–25 MB). Open one because
the user asked for it, not just in case; a page is the cheaper home for most things.
