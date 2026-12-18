import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../components"
import "../components/listsync.js" as ListSync

// The Timer page: one ring on the left in every state, what you do with it on the right.
//   Timer setup: the ring is a dial (one turn = an hour): drag its knob, scroll, or − / +.
//   Focus setup: the ring is the whole session, a segment per phase (focus orange, breaks green).
//   Running:     the ring fills as the countdown runs.
// Start / Reset keep the ring where it is: its arc rewinds or fills, and only the controls beside
// it change places.
Item {
    id: timerPage
    readonly property var t: Backend.timer || ({})
    readonly property bool running: t.running || false
    readonly property bool paused: t.paused || false
    // the Timer | Focus switch (setup only: a running countdown shows whichever it is)
    readonly property bool focusMode: t.focusMode || false
    readonly property bool inSession: t.inSession || false
    readonly property bool onBreak: t.phase === "break" || t.phase === "long"
    readonly property bool motion: Motion.scale > 0.01
    // what the ring shows: "run" the countdown, "plain" the Timer dial, "focus" the session plan
    readonly property string face: running ? "run" : (focusMode ? "focus" : "plain")

    readonly property color orange: Backend.theme.orange || "#ff9f0a"
    readonly property color green: Backend.theme.green || "#30d158"
    readonly property color text1: Backend.theme.text || "#f5f5f7"
    readonly property color text2: Backend.theme.text2 || "#99f5f5f7"
    readonly property color text3: Backend.theme.text3 || "#66f5f5f7"
    readonly property string font: Backend.theme.fontFamily || "Segoe UI"
    // the running countdown's colour: orange for a timer or a focus phase, green on a break
    readonly property color tint: paused ? text3 : (onBreak ? green : orange)
    readonly property color liveTint: onBreak ? green : orange

    function soft(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

    // "25:00", "1:30:00" (as the backend writes durations)
    function fmtMins(m) {
        var h = Math.floor(m / 60), r = m % 60
        return h > 0 ? h + ":" + (r < 10 ? "0" : "") + r + ":00" : r + ":00"
    }

    // ---------------------------------------------------------------- the dial's value
    // While the knob is dragged the ring follows the pointer at once; the slice catches up.
    property bool dragging: false
    property int dragMins: 0
    readonly property int setupMins: dragging ? dragMins : (t.setupMins || 5)
    // one turn of the ring is an hour; past an hour it goes round again
    readonly property int laps: Math.floor((setupMins - 1) / 60)
    readonly property real dialFrac: (setupMins - laps * 60) / 60

    // the Focus setting under the pointer: its segments stand out on the ring
    property string hotField: ""

    // A countdown that ran out (not one that was reset): the ring stays full and turns green for a
    // moment before it winds back to the dial.
    property bool justDone: false
    property bool wasRunning: false
    property real lastRemSecs: 1e9
    onTChanged: {
        syncPlan()
        if (t.running) {
            lastRemSecs = t.remSecs !== undefined ? t.remSecs : 1e9
        } else if (wasRunning && lastRemSecs < 1.2 && motion) {
            justDone = true
            doneTimer.restart()
            pulse.restart()
        }
        wasRunning = t.running || false
    }
    Timer { id: doneTimer; interval: 1100; onTriggered: timerPage.justDone = false }

    // a countdown starting, or a Focus session moving to its next phase: the ring gives a small beat
    readonly property string phaseKey: running ? (t.phase || "plain") + (t.round || 0) : ""
    onPhaseKeyChanged: if (phaseKey !== "" && motion && dial.visible) pulse.restart()

    CascadeBeats { id: beats; pageKey: "timer"; count: 2 }

    // ---------------------------------------------------------------- shared pieces

    // Controls that take turns in one place fade through: the leaving set goes quickly, then the
    // arriving one comes in from its side (both at once overlapped into a jumble for a moment).
    component Swap: Item {
        id: sw
        property bool shown: true
        // where it waits while hidden
        property real offX: 0
        property real offY: 0
        property bool motion: true
        visible: opacity > 0.01
        opacity: shown ? 1.0 : 0.0
        Behavior on opacity {
            id: fade
            enabled: sw.motion
            SequentialAnimation {
                PauseAnimation { duration: fade.targetValue > 0.5 ? Motion.fast : 0 }
                NumberAnimation {
                    duration: fade.targetValue > 0.5 ? Motion.normal : Motion.fast
                    easing.type: fade.targetValue > 0.5 ? Motion.enter : Motion.exit
                }
            }
        }
        transform: Translate {
            id: shift
            x: sw.shown ? 0 : sw.offX
            y: sw.shown ? 0 : sw.offY
            Behavior on x {
                id: bx
                enabled: sw.motion
                SequentialAnimation {
                    PauseAnimation { duration: bx.targetValue === 0 ? Motion.fast : 0 }
                    NumberAnimation { duration: Motion.slow; easing.type: Motion.settle }
                }
            }
            Behavior on y {
                id: by
                enabled: sw.motion
                SequentialAnimation {
                    PauseAnimation { duration: by.targetValue === 0 ? Motion.fast : 0 }
                    NumberAnimation { duration: Motion.slow; easing.type: Motion.settle }
                }
            }
        }
    }

    // One arc of a ring: `startDeg` from 12 o'clock, clockwise, `sweepDeg` long.
    component Arc: Shape {
        id: arc
        property real startDeg: 0
        property real sweepDeg: 0
        property real stroke: 8
        property color col: "white"
        readonly property real r: Math.max(1, width / 2 - stroke / 2 - 0.5)
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: arc.sweepDeg > 0.05 ? arc.stroke : -1
            strokeColor: arc.sweepDeg > 0.05 ? arc.col : "transparent"
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: arc.width / 2
                centerY: arc.height / 2
                radiusX: arc.r
                radiusY: arc.r
                startAngle: arc.startDeg - 90
                sweepAngle: Math.max(0.01, Math.min(359.95, arc.sweepDeg))
            }
        }
    }

    // One Focus setting: a caption, its value, − / +; the wheel adjusts it too. Hovering it lights
    // its phases on the ring.
    component FocusCell: Rectangle {
        id: cell
        property string label: ""
        property string value: ""
        property string unit: ""
        property string field: ""
        property color dot: "transparent"
        property bool hot: false
        signal adjust(int delta)
        signal hover(bool on)
        Layout.fillWidth: true
        Layout.preferredHeight: 42
        radius: 12
        color: hot ? "#16ffffff" : "#0bffffff"
        border.width: 1
        border.color: hot ? "#22ffffff" : "#12ffffff"
        Behavior on color { ColorAnimation { duration: Motion.fast } }

        Row {
            x: 10
            y: 5
            spacing: 4
            Rectangle {
                width: 5
                height: 5
                radius: 2.5
                color: cell.dot
                visible: cell.dot.a > 0
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: cell.label
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 9
                font.weight: Font.Bold
                font.letterSpacing: 0.7
                color: Backend.theme.text3 || "#77f5f5f7"
            }
        }

        // the value under its caption (never over it: the cell leaves room for both)
        Row {
            x: 10
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 2
            spacing: 1
            RollingText {
                anchors.bottom: parent.bottom
                text: cell.value
                pixelSize: 18
                weight: Font.Light
                autoDirection: true
                duration: Motion.slow
                color: Backend.theme.text || "#f5f5f7"
            }
            Text {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 3
                text: cell.unit
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 10
                font.weight: Font.Medium
                color: Backend.theme.text3 || "#77f5f5f7"
            }
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0
            opacity: cell.hot ? 1.0 : 0.4
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            IconButton {
                size: 24
                glyph: "minus"
                iconSize: 10
                onClicked: cell.adjust(-1)
            }
            IconButton {
                size: 24
                glyph: "plus"
                iconSize: 10
                onClicked: cell.adjust(1)
            }
        }

        HoverHandler { onHoveredChanged: cell.hover(hovered) }
        WheelHandler {
            onWheel: function(event) {
                cell.adjust(event.angleDelta.y > 0 ? 1 : -1)
                event.accepted = true
            }
        }
    }

    // A Focus session drawn to scale on a line: one segment per phase. While a session runs,
    // finished phases are solid, the running one fills with its countdown and the rest are faint.
    component SessionStrip: Item {
        id: strip
        property var plan: []
        property int current: -1
        property real currentProgress: 0
        property real gap: 3
        property color focusColor: "orange"
        property color breakColor: "green"
        property bool motion: true
        implicitHeight: 6

        readonly property real totalMins: {
            let s = 0
            for (let i = 0; i < plan.length; i++) s += (plan[i].mins || 0)
            return Math.max(1, s)
        }
        readonly property real usable: Math.max(0, width - gap * Math.max(0, plan.length - 1))

        Row {
            anchors.fill: parent
            spacing: strip.gap

            Repeater {
                model: strip.plan.length
                delegate: Rectangle {
                    readonly property var seg: strip.plan[index] || ({})
                    readonly property color segColor: seg.phase === "focus" ? strip.focusColor : strip.breakColor
                    readonly property bool done: strip.current >= 0 && index < strip.current
                    readonly property bool live: index === strip.current
                    width: strip.usable * (seg.mins || 0) / strip.totalMins
                    height: strip.height
                    radius: height / 2
                    color: done
                        ? Qt.rgba(segColor.r, segColor.g, segColor.b, seg.phase === "break" ? 0.6 : 0.95)
                        : Qt.rgba(segColor.r, segColor.g, segColor.b, 0.16)

                    Rectangle {
                        visible: parent.live
                        height: parent.height
                        radius: parent.radius
                        width: Math.max(height, parent.width * Math.max(0, Math.min(1, strip.currentProgress)))
                        color: parent.segColor
                        Behavior on width {
                            enabled: strip.motion
                            NumberAnimation { duration: Motion.normal; easing.type: Motion.enter }
                        }
                    }
                }
            }
        }
    }

    // The session plan as ring segments, kept by key so a round added or taken away grows in or
    // fades out while the others glide to their new places.
    ListModel { id: planArcs }
    function syncPlan() {
        var plan = t.focusPlan || []
        var n = plan.length
        var total = 0
        for (var i = 0; i < n; i++) total += Math.max(0, plan[i].mins || 0)
        total = Math.max(1, total)
        var stroke = dial.stroke
        var r = Math.max(1, dial.width / 2 - stroke / 2 - 0.5)
        // a round cap reaches past each end of an arc: leave room for both caps plus a visible gap
        var capDeg = (stroke / 2) / r * 180 / Math.PI
        var gapDeg = n > 1 ? 2 * capDeg + 3.5 : 0
        var usable = Math.max(0, 360 - gapDeg * n)
        // the first arc starts half a gap after 12 o'clock, so the gaps sit evenly round the ring
        var a = n > 1 ? gapDeg / 2 : 0
        var out = []
        for (var j = 0; j < n; j++) {
            var p = plan[j]
            var sweep = n > 1 ? usable * Math.max(0, p.mins || 0) / total : 359.9
            out.push({ key: p.phase + p.round, phase: p.phase, at: a, len: Math.max(0.01, sweep) })
            a += sweep + gapDeg
        }
        ListSync.sync(planArcs, out, "key")
    }
    Component.onCompleted: { wasRunning = running; syncPlan() }

    // ---------------------------------------------------------------- layout
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 22
        anchors.rightMargin: 20
        anchors.topMargin: 10
        anchors.bottomMargin: 4
        spacing: 20

        // ============================================================ the ring
        Item {
            id: dial
            Layout.preferredWidth: 148
            Layout.preferredHeight: 148
            Layout.alignment: Qt.AlignVCenter
            readonly property real stroke: 8.5
            readonly property real cx: width / 2
            readonly property real cy: height / 2
            readonly property real r: Math.max(1, width / 2 - stroke / 2 - 0.5)
            opacity: beats.beat(0)
            transform: Translate { y: beats.lift(0) }
            onWidthChanged: timerPage.syncPlan()

            SequentialAnimation {
                id: pulse
                NumberAnimation { target: dial; property: "scale"; to: 1.045; duration: Motion.fast; easing.type: Motion.enter }
                NumberAnimation { target: dial; property: "scale"; to: 1.0; duration: Motion.emphasis; easing.type: Motion.settle }
            }

            // Soft halo in the ring colour while the countdown is live: two wide, faint strokes under
            // the ring (cheap vector shapes; a blur here re-ran on every tick of the countdown)
            Item {
                anchors.fill: parent
                opacity: (timerPage.running && !timerPage.paused) || timerPage.justDone ? 1.0 : 0.0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: Motion.slow } }
                Arc {
                    anchors.fill: parent
                    anchors.margins: -5
                    stroke: 18
                    sweepDeg: mainArc.sweepDeg
                    col: timerPage.soft(mainArc.col, 0.10)
                }
                Arc {
                    anchors.fill: parent
                    anchors.margins: -2
                    stroke: 12.5
                    sweepDeg: mainArc.sweepDeg
                    col: timerPage.soft(mainArc.col, 0.16)
                }
            }

            // the track
            Rectangle {
                anchors.fill: parent
                anchors.margins: 0.5
                radius: width / 2
                color: "transparent"
                border.width: dial.stroke
                border.color: Backend.theme.hairline || "#1affffff"
            }

            // past an hour on the dial: the turns already made, under the arc
            Rectangle {
                anchors.fill: parent
                anchors.margins: 0.5
                radius: width / 2
                color: "transparent"
                border.width: dial.stroke
                border.color: timerPage.soft(timerPage.orange, 0.3)
                opacity: timerPage.face === "plain" && timerPage.laps > 0 ? 1.0 : 0.0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: Motion.normal } }
            }

            // the dial's arc / the countdown
            Arc {
                id: mainArc
                anchors.fill: parent
                stroke: dial.stroke
                property real value: timerPage.justDone ? 1.0
                    : timerPage.face === "run" ? (timerPage.t.progress || 0)
                    : timerPage.face === "plain" ? timerPage.dialFrac
                    : 0.0
                Behavior on value {
                    enabled: timerPage.motion && !timerPage.dragging
                    NumberAnimation { duration: Motion.slow; easing.type: Motion.enter }
                }
                sweepDeg: 360 * Math.max(0, Math.min(1, value))
                col: timerPage.justDone ? timerPage.green : (timerPage.running ? timerPage.tint : timerPage.orange)
                Behavior on col { ColorAnimation { duration: Motion.slow } }
                opacity: timerPage.face === "focus" && !timerPage.justDone ? 0.0 : 1.0
                Behavior on opacity { NumberAnimation { duration: Motion.normal; easing.type: Motion.enter } }
            }

            // the session plan (Focus setup)
            Item {
                anchors.fill: parent
                opacity: timerPage.face === "focus" && !timerPage.justDone ? 1.0 : 0.0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: Motion.normal; easing.type: Motion.enter } }

                Repeater {
                    model: planArcs
                    delegate: Arc {
                        id: seg
                        required property string phase
                        required property real at
                        required property real len
                        anchors.fill: parent
                        stroke: dial.stroke
                        readonly property bool lit: timerPage.hotField === "" || timerPage.hotField === "rounds"
                            || timerPage.hotField === phase
                        readonly property color base: phase === "focus" ? timerPage.orange : timerPage.green
                        col: timerPage.soft(base, phase === "break" ? 0.62 : 0.95)
                        opacity: lit ? 1.0 : 0.25
                        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                        // glide to a new place when the plan changes; a new phase grows in from its start
                        property real a0: at
                        property real a1: len
                        Behavior on a0 { enabled: timerPage.motion; NumberAnimation { duration: Motion.slow; easing.type: Motion.settle } }
                        Behavior on a1 { enabled: timerPage.motion; NumberAnimation { duration: Motion.slow; easing.type: Motion.settle } }
                        property real grow: timerPage.motion ? 0.0 : 1.0
                        NumberAnimation on grow { running: timerPage.motion; from: 0; to: 1; duration: Motion.slow; easing.type: Motion.settle }
                        startDeg: a0
                        sweepDeg: a1 * grow
                    }
                }
            }

            // the knob (Timer setup): drag it round
            Rectangle {
                id: knob
                readonly property real ang: mainArc.sweepDeg * Math.PI / 180
                readonly property bool big: timerPage.dragging || dialMouse.inBand
                width: 16
                height: 16
                radius: 8
                x: dial.cx + dial.r * Math.sin(ang) - width / 2
                y: dial.cy - dial.r * Math.cos(ang) - height / 2
                color: timerPage.text1
                border.width: 2.5
                border.color: timerPage.orange
                scale: big ? 1.25 : 1.0
                Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }
                opacity: timerPage.face === "plain" && !timerPage.justDone ? 1.0 : 0.0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: Motion.normal } }
            }

            // what's in the middle
            Column {
                anchors.centerIn: parent
                spacing: 1

                RollingText {
                    id: bigTxt
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: timerPage.face === "run" ? (timerPage.t.remText || "0:00")
                        : timerPage.face === "focus" ? (timerPage.t.focusPlanText || "")
                        : (timerPage.dragging ? timerPage.fmtMins(timerPage.dragMins) : (timerPage.t.setupText || "5:00"))
                    pixelSize: text.length <= 5 ? 31 : (text.length <= 7 ? 25 : 19)
                    weight: Font.Light
                    spacing: -0.4
                    direction: -1
                    // counts down, but +1 min, the dial and the next phase roll it up
                    autoDirection: true
                    duration: Motion.slow
                    color: timerPage.text1
                    // dimmed while paused (a fixed dim, not an endless blink: no 60 fps repaint)
                    opacity: timerPage.running && timerPage.paused ? 0.5 : 1.0
                    Behavior on opacity { NumberAnimation { duration: Motion.normal } }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: {
                        if (timerPage.justDone) return "done"
                        if (timerPage.face === "run")
                            return timerPage.inSession
                                ? (timerPage.t.phaseLabel || "").toLowerCase() + " · " + (timerPage.t.totalText || "0:00")
                                : "of " + (timerPage.t.totalText || "0:00")
                        if (timerPage.face === "focus") return timerPage.t.focusSetupEnds || ""
                        if (dialMouse.inBand && !timerPage.dragging) return "drag to set"
                        return timerPage.t.setupEnds || ""
                    }
                    width: Math.min(implicitWidth, dial.width * 0.72)
                    elide: Text.ElideMiddle
                    font.family: timerPage.font
                    font.pixelSize: 10
                    font.weight: timerPage.justDone ? Font.DemiBold : Font.Normal
                    color: timerPage.justDone ? timerPage.green : timerPage.text3
                }
            }

            // Timer setup: press on the ring and drag round it (one turn = an hour, keep going for
            // more); the wheel steps a minute (5 past an hour)
            MouseArea {
                id: dialMouse
                anchors.fill: parent
                enabled: timerPage.face === "plain"
                hoverEnabled: true
                preventStealing: true
                acceptedButtons: Qt.LeftButton
                property bool inBand: false
                property int lap: 0
                property real prevDeg: 0
                cursorShape: inBand || timerPage.dragging ? Qt.PointingHandCursor : Qt.ArrowCursor

                function degAt(x, y) {
                    var a = Math.atan2(x - dial.cx, -(y - dial.cy)) * 180 / Math.PI
                    return a < 0 ? a + 360 : a
                }
                function bandAt(x, y) {
                    var d = Math.sqrt((x - dial.cx) * (x - dial.cx) + (y - dial.cy) * (y - dial.cy))
                    return d >= dial.r - 22 && d <= dial.r + 14
                }
                function apply(deg) {
                    var m = Math.round(deg / 6)
                    var total = lap * 60 + m
                    total = Math.max(1, Math.min(600, total))
                    if (total !== timerPage.dragMins) {
                        timerPage.dragMins = total
                        Backend.dispatch("timer:set", total)
                    }
                }

                onPositionChanged: function(mouse) {
                    if (!timerPage.dragging) {
                        inBand = bandAt(mouse.x, mouse.y)
                        return
                    }
                    var d = degAt(mouse.x, mouse.y)
                    // crossing 12 o'clock goes on to the next hour, or back to the one before
                    if (prevDeg > 270 && d < 90) lap++
                    else if (prevDeg < 90 && d > 270) lap--
                    prevDeg = d
                    apply(d)
                }
                onPressed: function(mouse) {
                    if (!bandAt(mouse.x, mouse.y)) {
                        mouse.accepted = false
                        return
                    }
                    lap = timerPage.laps
                    timerPage.dragMins = timerPage.t.setupMins || 5
                    timerPage.dragging = true
                    prevDeg = degAt(mouse.x, mouse.y)
                    apply(prevDeg)
                }
                onReleased: timerPage.dragging = false
                onCanceled: timerPage.dragging = false
                onExited: inBand = false
                onEnabledChanged: inBand = false
            }

            WheelHandler {
                enabled: timerPage.face === "plain"
                onWheel: function(event) {
                    Backend.dispatch("timer:adjust", event.angleDelta.y > 0 ? 1 : -1)
                    event.accepted = true
                }
            }
        }

        // ============================================================ beside the ring
        Item {
            id: side
            Layout.fillWidth: true
            Layout.preferredHeight: 166
            Layout.alignment: Qt.AlignVCenter
            opacity: beats.beat(1)
            transform: Translate { y: beats.lift(1) }

            // ---- setting up (Timer or Focus)
            Swap {
                id: setupSide
                width: parent.width
                height: parent.height
                shown: !timerPage.running
                offY: -10
                motion: timerPage.motion

                SegmentedControl {
                    id: modeSwitch
                    model: ["Timer", "Focus"]
                    segWidth: 62
                    segHeight: 24
                    currentIndex: timerPage.focusMode ? 1 : 0
                    onSelected: function(i) { Backend.dispatch("timer:mode", i === 1 ? "focus" : "timer") }
                }

                // the two setups trade places with a short slide (Timer sits left of Focus, like
                // the switch)
                Item {
                    anchors.top: modeSwitch.bottom
                    anchors.topMargin: 8
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom

                    // ---- Timer: quick starts, − / +, Start
                    Swap {
                        id: plainPanel
                        width: parent.width
                        height: parent.height
                        shown: !timerPage.focusMode
                        offX: -20
                        motion: timerPage.motion

                        // a field to type one in, and the quick starts on one row, in the room above
                        // − / + and Start
                        Item {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.bottom: plainActions.top
                            Column {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                spacing: 8

                                // type one in plain words: "tea 4 min", "half an hour", "until 5pm"
                                // (read back as it's typed, Enter starts it)
                                Rectangle {
                                    id: typedBox
                                    width: parent.width
                                    height: 28
                                    radius: 9
                                    readonly property string readBack: timerPage.t.typed || ""
                                    readonly property bool typing: typedInput.text.length > 0
                                    readonly property bool ready: typing && readBack.length > 0
                                    color: typedInput.activeFocus ? "#16ffffff" : (typedHover.hovered ? "#10ffffff" : "#0affffff")
                                    border.width: 1
                                    border.color: typedInput.activeFocus
                                        ? (ready ? timerPage.soft(timerPage.orange, 0.55) : (Backend.theme.accentEdge || "#550a84ff"))
                                        : "#14ffffff"
                                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                                    Behavior on border.color { ColorAnimation { duration: Motion.fast } }
                                    HoverHandler { id: typedHover; cursorShape: Qt.IBeamCursor }

                                    FluentIcon {
                                        id: typedGlyph
                                        anchors.left: parent.left
                                        anchors.leftMargin: 9
                                        anchors.verticalCenter: parent.verticalCenter
                                        glyph: "edit"
                                        iconSize: 11
                                        iconColor: typedInput.activeFocus ? timerPage.text1 : timerPage.text3
                                    }
                                    TextInput {
                                        id: typedInput
                                        anchors.left: typedGlyph.right
                                        anchors.leftMargin: 7
                                        anchors.right: typedRead.visible ? typedRead.left : parent.right
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        clip: true
                                        font.family: timerPage.font
                                        font.pixelSize: 12
                                        color: timerPage.text1
                                        selectionColor: Backend.theme.accent || "#0a84ff"
                                        Accessible.name: "Type a timer, like tea 4 minutes or until 5 pm"
                                        onTextChanged: Backend.dispatch("timer:typed", text)
                                        onAccepted: {
                                            if (typedBox.ready) {
                                                Backend.dispatch("timer:typedGo", text)
                                                text = ""
                                            }
                                        }
                                        Keys.onEscapePressed: { text = ""; focus = false }
                                        Text {
                                            visible: typedInput.text.length === 0
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width
                                            elide: Text.ElideRight
                                            text: "Type one: tea 4 min, until 5pm…"
                                            font: typedInput.font
                                            color: timerPage.text3
                                        }
                                    }
                                    // how it reads what's typed: "4 min · tea ↵", or why it can't start
                                    Text {
                                        id: typedRead
                                        anchors.right: parent.right
                                        anchors.rightMargin: 9
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.min(implicitWidth, parent.width * 0.55)
                                        elide: Text.ElideLeft
                                        visible: typedBox.typing
                                        text: typedBox.ready ? typedBox.readBack + "  ↵" : "not a time yet"
                                        font.family: timerPage.font
                                        font.pixelSize: 10
                                        font.weight: typedBox.ready ? Font.DemiBold : Font.Normal
                                        color: typedBox.ready ? timerPage.orange : timerPage.text3
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        visible: !typedInput.activeFocus
                                        cursorShape: Qt.IBeamCursor
                                        onClicked: {
                                            // the island doesn't take the keyboard until asked
                                            Backend.setKeyboardFocusAllowed(true, true)
                                            typedInput.forceActiveFocus()
                                        }
                                    }
                                }

                                // the quick starts: a preset starts at once (and becomes the dial's
                                // value). One row; more than fit scroll sideways, with a soft edge
                                // where the row goes on.
                                Item {
                                    id: presetRow
                                    width: parent.width
                                    height: 26
                                    readonly property var presets: timerPage.t.presets || []
                                    // keeps the picked one in view (the dial or a typed length can pick one past the edge)
                                    function reveal(cx, cw) {
                                        if (cx < presetFlick.contentX) presetFlick.contentX = Math.max(0, cx - 6)
                                        else if (cx + cw > presetFlick.contentX + presetFlick.width)
                                            presetFlick.contentX = Math.min(presetFlick.contentWidth - presetFlick.width, cx + cw - presetFlick.width + 6)
                                    }
                                    Flickable {
                                        id: presetFlick
                                        anchors.fill: parent
                                        contentWidth: presetChips.implicitWidth
                                        contentHeight: height
                                        flickableDirection: Flickable.HorizontalFlick
                                        boundsBehavior: Flickable.StopAtBounds
                                        clip: true
                                        Row {
                                            id: presetChips
                                            spacing: 5
                                            Repeater {
                                                model: presetRow.presets.length
                                                delegate: PillButton {
                                                    readonly property var preset: presetRow.presets[index] || ({})
                                                    text: preset.label || ""
                                                    pillHeight: 26
                                                    hPad: 10
                                                    fontSize: 11
                                                    selected: preset.mins === timerPage.setupMins
                                                    onClicked: Backend.dispatch("timer:preset", preset.mins)
                                                    onSelectedChanged: if (selected) presetRow.reveal(x, width)
                                                }
                                            }
                                        }
                                    }
                                    // the wheel scrolls the row (it would otherwise reach the page)
                                    WheelHandler {
                                        enabled: presetFlick.contentWidth > presetFlick.width + 1
                                        onWheel: function(event) {
                                            var d = event.angleDelta.x !== 0 ? event.angleDelta.x : event.angleDelta.y
                                            presetFlick.contentX = Math.max(0, Math.min(presetFlick.contentWidth - presetFlick.width,
                                                presetFlick.contentX - d * 0.5))
                                            event.accepted = true
                                        }
                                    }
                                    // soft edges where the row goes on past what shows (as the page
                                    // dock does: into the island's own color)
                                    Repeater {
                                        model: 2
                                        Rectangle {
                                            id: presetFade
                                            required property int index
                                            readonly property bool atRight: index === 1
                                            readonly property color base: Backend.theme.island || "#000000"
                                            readonly property color clear: Qt.rgba(base.r, base.g, base.b, 0)
                                            x: atRight ? presetRow.width - width : 0
                                            width: 24
                                            height: presetRow.height
                                            opacity: atRight
                                                ? (presetFlick.contentX < presetFlick.contentWidth - presetFlick.width - 1 ? 1 : 0)
                                                : (presetFlick.contentX > 1 ? 1 : 0)
                                            visible: opacity > 0.01
                                            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                                            gradient: Gradient {
                                                orientation: Gradient.Horizontal
                                                GradientStop { position: 0.0; color: presetFade.atRight ? presetFade.clear : presetFade.base }
                                                GradientStop { position: 1.0; color: presetFade.atRight ? presetFade.base : presetFade.clear }
                                            }
                                        }
                                    }
                                }

                                // the ring itself sets any length: say so (nothing else hints at it)
                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: "Or drag the ring, or scroll on it"
                                    font.family: timerPage.font
                                    font.pixelSize: 10
                                    color: timerPage.text3
                                }
                            }
                        }

                        RowLayout {
                            id: plainActions
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            spacing: 6

                            IconButton {
                                size: 32
                                glyph: "minus"
                                iconSize: 12
                                normalBg: "#12ffffff"
                                hoverBg: "#26ffffff"
                                iconColor: timerPage.text1
                                border.width: 1
                                border.color: "#18ffffff"
                                onClicked: Backend.dispatch("timer:adjust", -1)
                            }
                            IconButton {
                                size: 32
                                glyph: "plus"
                                iconSize: 12
                                normalBg: "#12ffffff"
                                hoverBg: "#26ffffff"
                                iconColor: timerPage.text1
                                border.width: 1
                                border.color: "#18ffffff"
                                onClicked: Backend.dispatch("timer:adjust", 1)
                            }

                            Item { Layout.fillWidth: true }

                            PillButton {
                                pillHeight: 34
                                hPad: 18
                                glyph: "play"
                                text: "Start"
                                primary: true
                                onClicked: Backend.dispatch("timer:start")
                            }
                        }
                    }

                    // ---- Focus: focus / break / long break / rounds, Start focus
                    Swap {
                        id: focusPanel
                        width: parent.width
                        height: parent.height
                        shown: timerPage.focusMode
                        offX: 20
                        motion: timerPage.motion

                        GridLayout {
                            id: cells
                            anchors.left: parent.left
                            anchors.right: parent.right
                            columns: 2
                            rowSpacing: 6
                            columnSpacing: 6

                            FocusCell {
                                label: "FOCUS"; field: "focus"; unit: "m"; dot: timerPage.orange
                                value: String(timerPage.t.focusMins || 25)
                                hot: timerPage.hotField === field
                                onAdjust: function(d) { Backend.dispatch("timer:focusAdjust", { field: "focus", delta: d }) }
                                onHover: function(on) { timerPage.hotField = on ? "focus" : (timerPage.hotField === "focus" ? "" : timerPage.hotField) }
                            }
                            FocusCell {
                                label: "BREAK"; field: "break"; unit: "m"; dot: timerPage.soft(timerPage.green, 0.7)
                                value: String(timerPage.t.breakMins || 5)
                                hot: timerPage.hotField === field
                                onAdjust: function(d) { Backend.dispatch("timer:focusAdjust", { field: "break", delta: d }) }
                                onHover: function(on) { timerPage.hotField = on ? "break" : (timerPage.hotField === "break" ? "" : timerPage.hotField) }
                            }
                            FocusCell {
                                label: "LONG BREAK"; field: "long"; dot: timerPage.green
                                unit: (timerPage.t.longBreakMins || 0) > 0 ? "m" : ""
                                value: (timerPage.t.longBreakMins || 0) > 0 ? String(timerPage.t.longBreakMins) : "off"
                                hot: timerPage.hotField === field
                                onAdjust: function(d) { Backend.dispatch("timer:focusAdjust", { field: "long", delta: d }) }
                                onHover: function(on) { timerPage.hotField = on ? "long" : (timerPage.hotField === "long" ? "" : timerPage.hotField) }
                            }
                            FocusCell {
                                label: "ROUNDS"; field: "rounds"; unit: "×"
                                value: String(timerPage.t.focusRounds || 4)
                                hot: timerPage.hotField === field
                                onAdjust: function(d) { Backend.dispatch("timer:focusAdjust", { field: "rounds", delta: d }) }
                                onHover: function(on) { timerPage.hotField = on ? "rounds" : (timerPage.hotField === "rounds" ? "" : timerPage.hotField) }
                            }
                        }

                        // the ring already shows the whole session and its length: just the button
                        PillButton {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            pillHeight: 34
                            hPad: 15
                            glyph: "focus"
                            text: "Start focus"
                            primary: true
                            onClicked: Backend.dispatch("timer:focusStart")
                        }
                    }
                }
            }

            // ---- running
            Swap {
                width: parent.width
                height: parent.height
                shown: timerPage.running
                offY: 10
                motion: timerPage.motion
                Column {
                    id: runSide
                    width: parent.width
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: timerPage.inSession ? 8 : 10

                    Rectangle {
                        implicitHeight: 22
                        implicitWidth: stRow.implicitWidth + 14
                        width: implicitWidth
                        height: implicitHeight
                        radius: 11
                        color: timerPage.paused ? "#16ffffff" : timerPage.soft(timerPage.liveTint, 0.18)
                        border.width: 1
                        border.color: timerPage.paused ? "#22ffffff" : timerPage.soft(timerPage.liveTint, 0.27)
                        Behavior on color { ColorAnimation { duration: Motion.slow } }
                        Behavior on width { enabled: timerPage.motion; NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }

                        Row {
                            id: stRow
                            anchors.centerIn: parent
                            spacing: 6
                            FluentIcon {
                                visible: timerPage.inSession
                                glyph: timerPage.onBreak ? "caffeine" : "focus"
                                iconSize: 11
                                iconColor: timerPage.paused ? timerPage.text2 : timerPage.liveTint
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Rectangle {
                                visible: !timerPage.inSession
                                width: 6
                                height: 6
                                radius: 3
                                color: timerPage.tint
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                // a named countdown says what it's for ("Tea"), else what it's doing
                                text: {
                                    const name = timerPage.t.label || ""
                                    const named = name.length > 0
                                    const base = timerPage.inSession
                                        ? (timerPage.t.phaseLabel || "Focus") + "  " + (timerPage.t.round || 1) + "/" + (timerPage.t.rounds || 1)
                                        : (named ? name.charAt(0).toUpperCase() + name.slice(1) : "Counting down")
                                    return timerPage.paused ? (timerPage.inSession || named ? base + " · paused" : "Paused") : base
                                }
                                width: Math.min(implicitWidth, runSide.width - 40)
                                elide: Text.ElideRight
                                font.family: timerPage.font
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: timerPage.paused ? timerPage.text2 : timerPage.liveTint
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }

                    Text {
                        text: timerPage.t.runEnds || ""
                        width: parent.width
                        font.family: timerPage.font
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        color: timerPage.text1
                        elide: Text.ElideRight
                    }

                    // where this phase sits in the whole session
                    SessionStrip {
                        visible: timerPage.inSession
                        width: parent.width - 4
                        height: 5
                        gap: 2.5
                        focusColor: timerPage.orange
                        breakColor: timerPage.green
                        motion: timerPage.motion
                        plan: timerPage.t.focusPlan || []
                        current: timerPage.t.planIndex !== undefined ? timerPage.t.planIndex : -1
                        currentProgress: timerPage.t.progress || 0
                    }

                    Row {
                        spacing: 12
                        topPadding: 2

                        Column {
                            spacing: 4
                            IconButton {
                                size: 44
                                glyph: timerPage.paused ? "play" : "pause"
                                iconSize: 16
                                normalBg: timerPage.soft(timerPage.liveTint, 0.18)
                                hoverBg: timerPage.liveTint
                                iconColor: timerPage.liveTint
                                hoverIconColor: "#000000"
                                border.width: 1
                                border.color: timerPage.soft(timerPage.liveTint, 0.27)
                                onClicked: Backend.dispatch("timer:pauseToggle")
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: timerPage.paused ? "Resume" : "Pause"
                                font.family: timerPage.font
                                font.pixelSize: 10
                                color: timerPage.text2
                            }
                        }

                        // +1 min on a plain timer; Skip (to the next phase) in a Focus session
                        Column {
                            spacing: 4
                            IconButton {
                                size: 44
                                glyph: timerPage.inSession ? "next" : "plus"
                                iconSize: timerPage.inSession ? 13 : 15
                                normalBg: "#14ffffff"
                                hoverBg: "#26ffffff"
                                iconColor: timerPage.text1
                                border.width: 1
                                border.color: "#1effffff"
                                onClicked: Backend.dispatch(timerPage.inSession ? "timer:skip" : "timer:addMin")
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: timerPage.inSession ? "Skip" : "+1 min"
                                font.family: timerPage.font
                                font.pixelSize: 10
                                color: timerPage.text2
                            }
                        }

                        Column {
                            spacing: 4
                            IconButton {
                                size: 44
                                glyph: "close"
                                iconSize: 14
                                normalBg: Backend.theme.redSoft || "#2eff453a"
                                hoverBg: Backend.theme.red || "#ff453a"
                                iconColor: Backend.theme.red || "#ff453a"
                                hoverIconColor: "#ffffff"
                                border.width: 1
                                border.color: "#3aff453a"
                                onClicked: Backend.dispatch("timer:cancel")
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: timerPage.inSession ? "End" : "Reset"
                                font.family: timerPage.font
                                font.pixelSize: 10
                                color: timerPage.text2
                            }
                        }
                    }
                }
            }
        }
    }
}
