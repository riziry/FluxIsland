import QtQuick
import Flux

// A game on the Games page (extension.json → "games"). The page shows its title with `status`
// under it and `detail` on the right, sends it the keys (`key`), and sets `paused` while you're
// not looking. `finished(score, …)` ends a round: the page keeps the best score (`best`) and
// offers another go (`restart`). Guide: docs/extensions/games.md
//
// Reflex: a dot jumps somewhere; click it before the round's time runs out. Each catch is a point.
GameStage {
    id: game
    // a setting, with the manifest's default should it be missing
    readonly property int seconds: ext && ext.settings.seconds !== undefined ? ext.settings.seconds : 15

    property int score: 0
    property real timeLeft: seconds      // seconds left in the round
    property bool running: false
    property bool over: false
    property real dotX: 0.5              // where the dot is, 0..1 of the board
    property real dotY: 0.5

    status: over ? "Time's up" : (running ? "Catch the dot" : "Click the dot or press Space to start")
    detail: running || over ? score + " · " + Math.ceil(timeLeft) + " s" : "Best " + best

    function restart() {
        score = 0
        timeLeft = seconds
        running = false
        over = false
        dotX = 0.5
        dotY = 0.5
    }
    function hit() {
        if (over) return
        running = true
        score += 1
        dotX = 0.08 + Math.random() * 0.84
        dotY = 0.1 + Math.random() * 0.8
    }
    function key(event) {
        if (event.key === Qt.Key_Space) {
            if (over) restart()
            else if (!running) running = true
            return true
        }
        return false
    }

    Component.onCompleted: restart()

    // the clock: only while a round runs and you're looking
    Timer {
        interval: 100
        repeat: true
        running: game.running && !game.over && !game.paused
        onTriggered: {
            game.timeLeft = Math.max(0, game.timeLeft - 0.1)
            if (game.timeLeft <= 0) {
                game.over = true
                game.running = false
                game.finished(game.score, "Time's up", game.score === 1 ? "One catch" : game.score + " catches")
            }
        }
    }

    Rectangle {
        id: board
        anchors.fill: parent
        anchors.margins: 8
        radius: 12
        color: "#08ffffff"

        // the time left, as a bar along the bottom
        Rectangle {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: 6
            height: 3
            radius: 1.5
            width: (parent.width - 12) * (game.timeLeft / Math.max(1, game.seconds))
            color: Theme.accent
            opacity: game.running ? 0.8 : 0.3
        }

        Rectangle {
            id: dot
            readonly property real size: 34
            x: game.dotX * (board.width - size)
            y: game.dotY * (board.height - size)
            width: size
            height: size
            radius: size / 2
            color: "#7aa2f7"
            visible: !game.over
            scale: dotMouse.pressed ? 0.85 : (dotMouse.containsMouse ? 1.08 : 1.0)
            Behavior on x { NumberAnimation { duration: Motion.fast; easing.type: Motion.move } }
            Behavior on y { NumberAnimation { duration: Motion.fast; easing.type: Motion.move } }
            Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }
            MouseArea {
                id: dotMouse
                anchors.fill: parent
                anchors.margins: -6
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: game.hit()
            }
        }
    }
}
