# Games

A game on the Games page, next to the island's own (Blocks, Sudoku, Mines, Merge). Its card shows
on the menu; clicking it opens the game in the page, with the island's header, back and restart
buttons, best score and game-over card around your board.

```json
"games": [
  { "id": "reflex", "title": "Reflex", "sub": "Catch the dot", "stage": "Game.qml", "height": 240, "color": "#7aa2f7", "icon": "target" }
]
```

One extension can have several games; each has its own `id`, card and best score.

## The stage

The game's root is a `GameStage`. It fills the board area under the header.

| | |
|---|---|
| `status` | The line under the game's title in the header: "Arrow keys to start", "Score 12", "Game over" |
| `detail` | The chip on the header's right: a score, a level, a time |
| `best` | The best score so far, kept by the island per game (read it; higher is better) |
| `paused` | Set by the island while the Games page isn't on screen or the island is closed: stop your clock |
| `function key(event)` | A key while the game is open (`event.key`: `Qt.Key_Left`, `Qt.Key_Space` …). Return true when you used it |
| `function restart()` | Start a new round: the header's restart button and the game-over card's *Play again* call it |
| `finished(score, title, subtitle)` | Call it when a round ends: the island keeps the best score and shows its game-over card with your `title` and `subtitle` |

```qml
GameStage {
    id: game
    property int score: 0
    status: "Score " + score
    detail: "Best " + Math.max(best, score)

    function restart() { score = 0 }
    function key(event) {
        if (event.key === Qt.Key_Space) { score += 1; return true }
        if (event.key === Qt.Key_Escape) { game.finished(score, "Done", score + " points"); return true }
        return false
    }
}
```

## The rules of a game

- **A loop runs only while it's played**: `running: alive && started && !paused`. A game sitting
  on its menu or behind another page costs nothing.
- **Keys come through `key(event)`**, not `Keys` handlers: the Games page owns the keyboard while a
  game is open, and gives each key to you first.
- **The page stays still**: while a game is open the island doesn't swipe between pages, so drags
  are yours.
- **Height**: the manifest's `height` is the Games page's height while your game is open
  (160–560). Fit the board to the stage (`width`/`height`), as `snake` does with its cell size.

## Settings and what it keeps

Games read `ext.settings` (a speed, a board size) and `ext.store` like any part of an extension:
`snake` keeps its last five runs there, and its page lists them. The best score is kept by the
island itself; you don't need to store it.

The [snake example](../../extensions/examples/snake) is a whole game in 140 lines, with settings,
keys, pause and a page.
