import QtQuick
import Flux

// Comet: rocks fall down the lanes; slip your ship from lane to lane (← →, A D, or a click on
// either side of it) to let them pass. Each rock that passes is a point, a star you catch is five,
// and a rock that hits you takes a life (then you're safe for a moment). It gets faster as you
// score. The loop runs only while a round is played and you're looking (`paused`).
GameStage {
    id: game

    // its settings, with the manifest's defaults should one be missing
    readonly property string difficulty: ext && ext.settings.difficulty ? ext.settings.difficulty : "normal"
    readonly property int lanes: ext && ext.settings.lanes !== undefined ? ext.settings.lanes : 5
    readonly property int startLives: ext && ext.settings.lives !== undefined ? ext.settings.lives : 3
    readonly property bool starsOn: !ext || ext.settings.stars !== false
    readonly property color shipColor: ext && ext.settings.ship ? ext.settings.ship : "#7dcfff"
    readonly property bool glow: !ext || ext.settings.trail !== false

    // the round
    property bool started: false
    property bool alive: true
    property int score: 0
    property int dodged: 0
    property int lives: startLives
    property int lane: 2
    // falling things: { lane, y (0..1 of the board's height, their top), size (px), star }
    property var things: []
    property real spawnIn: 0
    property double last: 0
    property double clock: 0
    // after a hit, safe until then (ms)
    property double safeUntil: 0
    readonly property bool hurt: clock < safeUntil

    // how fast (boards a second) and how often (seconds between rocks), quicker as you score
    readonly property real baseSpeed: difficulty === "easy" ? 0.36 : (difficulty === "hard" ? 0.62 : 0.48)
    readonly property real baseGap: difficulty === "easy" ? 0.95 : (difficulty === "hard" ? 0.48 : 0.7)
    readonly property real pace: Math.min(2.4, 1 + score / 80)
    // at most this many on the board (the slots drawn below)
    readonly property int pool: 24

    status: !started ? "← → or click a side to move · Space to start"
          : (alive ? "Score " + score : "Hit!")
    detail: started && alive ? lives + (lives === 1 ? " life" : " lives") : "Best " + best

    function restart() {
        started = false
        alive = true
        score = 0
        dodged = 0
        lives = startLives
        lane = Math.floor(lanes / 2)
        things = []
        spawnIn = 0.5
        safeUntil = 0
    }
    function start() {
        if (started || !alive) return
        started = true
        last = Date.now()
        clock = last
    }
    function move(d) {
        if (!alive) return
        start()
        lane = Math.max(0, Math.min(lanes - 1, lane + d))
    }
    function key(event) {
        if (event.key === Qt.Key_Left || event.key === Qt.Key_A) { move(-1); return true }
        if (event.key === Qt.Key_Right || event.key === Qt.Key_D) { move(1); return true }
        if (event.key === Qt.Key_Space) {
            if (!alive) restart()
            else start()
            return true
        }
        return false
    }
    // fewer lanes than where the ship is: it moves in
    onLanesChanged: lane = Math.max(0, Math.min(lanes - 1, started ? lane : Math.floor(lanes / 2)))
    Component.onCompleted: restart()

    function over() {
        alive = false
        if (ext) ext.store.set("rounds", ext.store.get("rounds", 0) + 1)
        game.finished(score, "Hit!", (dodged === 1 ? "1 rock" : dodged + " rocks") + " dodged")
    }

    // one frame: everything falls, what reaches the ship counts, a new one may start at the top
    function step() {
        var t = Date.now()
        var dt = Math.min(0.05, (t - last) / 1000)
        last = t
        clock = t
        var h = Math.max(1, board.height)
        var shipTop = ship.y / h
        var shipBottom = (ship.y + ship.height) / h
        var fall = baseSpeed * pace * dt
        var out = []
        for (var i = 0; i < things.length; ++i) {
            var th = things[i]
            var y = th.y + fall
            var bottom = y + th.size / h
            if (th.lane === lane && bottom >= shipTop + 0.02 && y <= shipBottom) {
                if (th.star) {
                    score += 5
                    continue
                }
                if (t >= safeUntil) {
                    lives -= 1
                    safeUntil = t + 1200
                    flash.restart()
                    if (lives <= 0) {
                        things = out
                        over()
                        return
                    }
                    continue
                }
            }
            if (y >= 1) {
                if (!th.star) {
                    score += 1
                    dodged += 1
                }
                continue
            }
            out.push({ lane: th.lane, y: y, size: th.size, star: th.star })
        }
        spawnIn -= dt
        if (spawnIn <= 0 && out.length < pool) {
            spawnIn = baseGap / pace * (0.7 + Math.random() * 0.6)
            var size = Math.min(30, board.laneW * 0.62)
            out.push({ lane: Math.floor(Math.random() * lanes), y: -size / h, size: size, star: starsOn && Math.random() < 0.14 })
        }
        things = out
    }

    Timer {
        interval: 16
        repeat: true
        running: game.started && game.alive && !game.paused
        // (back from a pause: no jump)
        onRunningChanged: if (running) game.last = Date.now()
        onTriggered: game.step()
    }

    Rectangle {
        id: board
        anchors.fill: parent
        anchors.margins: 8
        radius: 12
        color: "#08ffffff"
        clip: true
        readonly property real laneW: width / Math.max(1, game.lanes)

        // the lanes
        Repeater {
            model: Math.max(0, game.lanes - 1)
            Rectangle {
                required property int index
                x: (index + 1) * board.laneW
                width: 1
                height: board.height
                color: "#0dffffff"
            }
        }

        // rocks and stars (a fixed set of slots: none is made or thrown away while you play)
        Repeater {
            model: game.pool
            Item {
                id: slot
                required property int index
                readonly property var th: game.things[index] || null
                visible: th !== null
                width: th ? th.size : 0
                height: width
                x: th ? th.lane * board.laneW + (board.laneW - width) / 2 : 0
                y: th ? th.y * board.height : 0
                Rectangle {
                    visible: slot.th !== null && !slot.th.star
                    anchors.fill: parent
                    radius: width / 2
                    color: "#4b5063"
                    Rectangle {
                        x: parent.width * 0.22
                        y: parent.height * 0.25
                        width: parent.width * 0.28
                        height: width
                        radius: width / 2
                        color: "#3a3e4d"
                    }
                    Rectangle {
                        x: parent.width * 0.58
                        y: parent.height * 0.52
                        width: parent.width * 0.18
                        height: width
                        radius: width / 2
                        color: "#3a3e4d"
                    }
                }
                Icon {
                    visible: slot.th !== null && slot.th.star
                    anchors.centerIn: parent
                    glyph: "star"
                    iconSize: Math.round(parent.width * 0.8)
                    iconColor: Theme.yellow
                }
            }
        }

        // the ship
        Item {
            id: ship
            width: Math.min(36, board.laneW * 0.66)
            height: 24
            x: game.lane * board.laneW + (board.laneW - width) / 2
            y: board.height - 16 - height
            opacity: game.hurt ? (Math.floor(game.clock / 120) % 2 ? 0.35 : 0.9) : 1
            Behavior on x { NumberAnimation { duration: Motion.fast; easing.type: Motion.move } }

            // its engine
            Rectangle {
                visible: game.glow && game.started && game.alive
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.bottom
                anchors.topMargin: -2
                width: 8
                height: 11
                radius: 4
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Theme.orange }
                    GradientStop { position: 1.0; color: Qt.rgba(1, 0.6, 0.2, 0) }
                }
            }
            // its wings, its body (a capsule pointing up) and its window
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 12
                width: parent.width
                height: 8
                radius: 4
                color: Qt.darker(game.shipColor, 1.35)
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 12
                height: parent.height
                radius: 6
                color: game.shipColor
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 5
                    width: 6
                    height: 6
                    radius: 3
                    color: "#1a1b26"
                }
            }
        }

        // a click on either side of the ship moves it that way
        MouseArea {
            anchors.fill: parent
            onClicked: function(m) { game.move(m.x < ship.x + ship.width / 2 ? -1 : 1) }
        }

        // a hit
        Rectangle {
            id: hitFlash
            anchors.fill: parent
            radius: 12
            color: Theme.red
            opacity: 0
        }
        NumberAnimation {
            id: flash
            target: hitFlash
            property: "opacity"
            from: 0.28
            to: 0
            duration: Motion.slow
            easing.type: Motion.exit
        }
    }
}
