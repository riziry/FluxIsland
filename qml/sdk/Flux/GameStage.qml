import QtQuick

// A game on the Games page. The page shows the game's title with `status` under it and `detail` on
// the right (a score, a level, a time), sends it the keys while it's open (`key`), and pauses it
// (`paused`) while the page isn't the one on screen. When a round ends, call `finished(score, …)`:
// the page keeps the best score (`best`) and shows its game-over card, whose button calls `restart()`.
Item {
    property var ext: null
    property string status: ""
    property string detail: ""
    // the best score so far (kept by the island, per game)
    property int best: 0
    // the page isn't on screen (or the island closed): stop the clock
    property bool paused: false

    signal finished(int score, string title, string subtitle)

    // A key while the game is open (`event.key`: Qt.Key_Left, Qt.Key_Space …). Return true when
    // the game used it.
    function key(event) { return false }
    // Start a new round.
    function restart() {}
}
