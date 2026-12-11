import QtQuick
import Flux

// The game on the Games page. The page shows "Snake" with `status` under it and `detail` on the
// right, sends the keys here (`key`), and sets `paused` while you're not looking. `finished(...)`
// ends a round: the page keeps the best score and offers another go (`restart`).
GameStage {
    id: game
    readonly property int cols: 26
    readonly property int rows: 13
    readonly property real cell: Math.floor(Math.min(width / cols, height / rows))
    // (its settings, with the manifest's defaults should the setting not be there)
    readonly property int speed: ext && ext.settings.speed !== undefined ? ext.settings.speed : 8
    readonly property bool walls: ext && ext.settings.walls === true
    // (a color setting left empty: its own green)
    readonly property color tint: ext && ext.settings.color ? ext.settings.color : "#9ece6a"

    // head first, each { x, y }
    property var body: []
    property var food: ({ x: 0, y: 0 })
    // 0 up · 1 right · 2 down · 3 left; a turn waits for the next step (two quick keys can't fold it back)
    property int dir: 1
    property var turns: []
    property bool alive: false
    property bool started: false
    property int score: 0

    status: !started ? "Arrow keys to start" : (alive ? "Score " + score : "Game over")
    detail: "Best " + Math.max(best, score)

    function restart() {
        body = [{ x: 8, y: 6 }, { x: 7, y: 6 }, { x: 6, y: 6 }]
        dir = 1
        turns = []
        score = 0
        alive = true
        started = false
        placeFood()
    }

    function placeFood() {
        var free = []
        for (var y = 0; y < rows; ++y)
            for (var x = 0; x < cols; ++x)
                if (!body.some(function(b) { return b.x === x && b.y === y })) free.push({ x: x, y: y })
        food = free[Math.floor(Math.random() * free.length)]
    }

    function key(event) {
        var d = -1
        switch (event.key) {
        case Qt.Key_Up: case Qt.Key_W: d = 0; break
        case Qt.Key_Right: case Qt.Key_D: d = 1; break
        case Qt.Key_Down: case Qt.Key_S: d = 2; break
        case Qt.Key_Left: case Qt.Key_A: d = 3; break
        case Qt.Key_Space:
            if (!alive) restart()
            return true
        default:
            return false
        }
        if (!alive) return true
        var last = turns.length ? turns[turns.length - 1] : dir
        // not straight back into itself, and at most two turns waiting
        if (d !== last && (d + 2) % 4 !== last && turns.length < 2) turns = turns.concat([d])
        started = true
        return true
    }

    function step() {
        if (turns.length) {
            dir = turns[0]
            turns = turns.slice(1)
        }
        var h = body[0]
        var nx = h.x + (dir === 1 ? 1 : dir === 3 ? -1 : 0)
        var ny = h.y + (dir === 2 ? 1 : dir === 0 ? -1 : 0)
        if (nx < 0 || ny < 0 || nx >= cols || ny >= rows) {
            if (walls) return die()
            nx = (nx + cols) % cols
            ny = (ny + rows) % rows
        }
        var eats = nx === food.x && ny === food.y
        // (the tail moves out of the way this step, unless the snake grows)
        var rest = eats ? body : body.slice(0, body.length - 1)
        if (rest.some(function(b) { return b.x === nx && b.y === ny })) return die()
        body = [{ x: nx, y: ny }].concat(rest)
        if (eats) {
            score += 1
            placeFood()
        }
    }

    function die() {
        alive = false
        if (ext) {
            // the page lists the last few runs
            var runs = ext.store.get("runs", [])
            ext.store.set("runs", [score].concat(runs).slice(0, 5))
        }
        game.finished(score, "Game over", score === 1 ? "One bite" : score + " bites")
    }

    Component.onCompleted: restart()

    Timer {
        interval: Math.round(1000 / Math.max(1, game.speed))
        repeat: true
        running: game.alive && game.started && !game.paused
        onTriggered: game.step()
    }

    Rectangle {
        id: board
        anchors.centerIn: parent
        width: game.cols * game.cell
        height: game.rows * game.cell
        radius: 8
        color: "#08ffffff"
        border.width: 1
        border.color: game.walls ? "#30ffffff" : "#12ffffff"

        Rectangle {
            x: game.food.x * game.cell + 2
            y: game.food.y * game.cell + 2
            width: game.cell - 4
            height: game.cell - 4
            radius: width / 2
            color: Theme.red
        }
        Repeater {
            model: game.body.length
            Rectangle {
                readonly property var seg: game.body[index] || ({ x: 0, y: 0 })
                x: seg.x * game.cell + 1
                y: seg.y * game.cell + 1
                width: game.cell - 2
                height: game.cell - 2
                radius: index === 0 ? 5 : 3
                color: index === 0 ? Qt.lighter(game.tint, 1.25) : game.tint
                opacity: 1 - Math.min(0.5, index * 0.02)
            }
        }
    }
}
