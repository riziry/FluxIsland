import QtQuick

// A song's artwork that changes like a page turning: once the new picture has loaded it grows in
// over the old one, a touch from the side the song came from (`direction`, as in TrackTitle),
// while the old one sinks back and fades. A new picture for the same song (players often send a
// sharper one a moment later) only cross-fades. No artwork: a music note. `live` false (the page
// is off screen) or the `track` moment off: the picture is simply swapped. `blank` (no song for
// now, as in TrackTitle): the last picture stays up a little while before the note replaces it.
Item {
    id: ta
    property string source: ""
    // which song the picture belongs to (title and artist): a turn only for a new one
    property string song: ""
    property int direction: 1
    property bool live: true
    property bool blank: false
    property real radius: 16
    property int iconSize: 26

    readonly property bool motionOn: Motion.enabled("track")
    readonly property bool slides: Motion.style("track") !== "fade"

    property Slot cur: slotA
    property Slot old: slotB
    property bool started: false
    // the song whose picture is on show
    property string shownSong: ""

    component Slot: Item {
        id: sl
        property string src: ""
        property real shift: 0
        property real zoom: 1
        readonly property bool ready: src === "" || img.status === Image.Ready || img.status === Image.Error
        width: ta.width
        height: ta.height
        visible: opacity > 0.01
        transform: [
            Scale { origin.x: ta.width / 2; origin.y: ta.height / 2; xScale: sl.zoom; yScale: sl.zoom },
            Translate { x: sl.shift }
        ]
        RoundedImage {
            id: img
            anchors.fill: parent
            radius: ta.radius
            source: sl.src
            fillMode: Image.PreserveAspectCrop
            visible: sl.src.length > 0
            cache: false
        }
        FluentIcon {
            anchors.centerIn: parent
            visible: sl.src.length === 0
            glyph: "music"
            iconSize: ta.iconSize
            iconColor: Backend.theme.text2 || "#99f5f5f7"
        }
    }

    Slot { id: slotA }
    Slot { id: slotB; opacity: 0 }

    // the picture and the song can change in one slice: decide once both have
    onSourceChanged: Qt.callLater(sync)
    onBlankChanged: Qt.callLater(sync)
    Component.onCompleted: sync()

    property double blankSince: 0
    Timer {
        id: blankHold
        onTriggered: ta.sync()
    }

    function sync() {
        if (!blank)
            blankSince = 0
        if (started && source === cur.src) {
            blankHold.stop()
            // back to the picture on show before the new one had loaded: forget that one
            if (waiting) {
                waiting = false
                old.src = ""
            }
            return
        }
        if (blank && started && live) {
            if (blankSince === 0)
                blankSince = Date.now()
            var left = 700 - (Date.now() - blankSince)
            if (left > 0) {
                blankHold.interval = left
                blankHold.restart()
                return
            }
        }
        blankHold.stop()
        if (!started || !live || !motionOn) {
            started = true
            waiting = false
            flipAnim.stop()
            cur.src = source
            cur.opacity = 1
            cur.zoom = 1
            cur.shift = 0
            old.opacity = 0
            old.src = ""
            shownSong = song
            return
        }
        // load the new picture out of sight; turn once it's there (a turn still going ends first)
        flipAnim.complete()
        old.opacity = 0
        old.zoom = 1
        old.shift = 0
        old.src = source
        waiting = true
        if (old.ready) flip()
    }

    property bool waiting: false
    Connections {
        target: ta.old
        function onReadyChanged() { if (ta.waiting && ta.old.ready && ta.old.src === ta.source) ta.flip() }
    }
    // a picture that never loads doesn't hold the old one up forever
    Timer {
        id: giveUp
        interval: 1500
        running: ta.waiting
        onTriggered: if (ta.waiting) ta.flip()
    }

    function flip() {
        waiting = false
        var incoming = old
        var outgoing = cur
        cur = incoming
        old = outgoing
        // the new picture on top
        incoming.z = 1
        outgoing.z = 0
        var turn = song !== shownSong
        shownSong = song
        var d = turn && slides ? (direction < 0 ? -1 : 1) : 0
        incoming.zoom = turn ? 0.86 : 1
        incoming.shift = d * 10
        incoming.opacity = 0
        // a turn: the old picture sinks back and fades; the same song: it stays put under the new
        // one until that one covers it (two half-faded pictures would show the card through)
        outFade.to = turn ? 0 : 1
        outZoom.to = turn ? 0.9 : 1
        outShift.to = -d * 8
        flipAnim.start()
    }

    ParallelAnimation {
        id: flipAnim
        NumberAnimation { id: outFade; target: ta.old; property: "opacity"; duration: Motion.dur("track", 240); easing.type: Motion.exit }
        NumberAnimation { id: outZoom; target: ta.old; property: "zoom"; duration: Motion.dur("track", 260); easing.type: Motion.exit }
        NumberAnimation { id: outShift; target: ta.old; property: "shift"; duration: Motion.dur("track", 260); easing.type: Motion.exit }
        NumberAnimation { target: ta.cur; property: "opacity"; to: 1; duration: Motion.dur("track", 260); easing.type: Motion.enter }
        NumberAnimation { target: ta.cur; property: "zoom"; to: 1; duration: Motion.dur("track", 520); easing: Motion.curveSet("track") ? Motion.curve("track") : ({ type: Motion.pop, overshoot: 1.3 }) }
        NumberAnimation { target: ta.cur; property: "shift"; to: 0; duration: Motion.dur("track", 460); easing: Motion.curve("track", Easing.OutCubic) }
        onFinished: {
            ta.old.opacity = 0
            ta.old.src = ""
        }
    }
}
