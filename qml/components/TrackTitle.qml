import QtQuick

// A song's title over its artist. A new song slides in the way it came (`direction`: +1 next or
// the song ran out, −1 previous) while the old one slides out the other way, the artist a beat
// behind the title; with the `track` moment's style "fade" they only cross-fade. A title or
// artist too long for the room glides once to show its end, a moment after the song arrives
// and again when pointed at.
//
// `live`: the page is on screen. Off screen a new song is simply there.
// `blank`: the player has no song right now (`title` is a stand-in). Players switching songs can
// report nothing for a moment, so the last song stays up a little while before giving way to it:
// one slide from the old song to the new, not two through "Untitled".
Item {
    id: tt
    property string title: ""
    property string artist: ""
    property int direction: 1
    property bool live: true
    property bool blank: false
    property color titleColor: Backend.theme.text || "#f5f5f7"
    property color artistColor: Backend.theme.text2 || "#99f5f5f7"
    property int titleSize: 17
    property int artistSize: 12
    property int spacing: 4

    readonly property bool motionOn: Motion.enabled("track")
    readonly property bool slides: Motion.style("track") !== "fade"

    implicitHeight: slotA.implicitHeight

    property Slot cur: slotA
    property Slot old: slotB
    property string shownKey: ""
    property bool started: false
    property double rolledAt: 0

    component Slot: Column {
        id: sl
        property real shift: 0
        property real shift2: 0
        property alias title: tLine.text
        property alias artist: aLine.text
        width: tt.width
        spacing: tt.spacing
        function glide() { tLine.glide(); aLine.glide() }
        function stopGlide() { tLine.stop(); aLine.stop() }

        GlideText {
            id: tLine
            width: sl.width
            moment: "track"
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: tt.titleSize
            font.weight: Font.DemiBold
            color: tt.titleColor
            transform: Translate { x: sl.shift }
        }
        GlideText {
            id: aLine
            width: sl.width
            moment: "track"
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: tt.artistSize
            color: tt.artistColor
            transform: Translate { x: sl.shift2 }
        }
    }

    Slot { id: slotA; visible: opacity > 0.01 }
    Slot { id: slotB; opacity: 0; visible: opacity > 0.01 }

    // title and artist come in one slice: wait for both before deciding it's a new song
    onTitleChanged: Qt.callLater(sync)
    onArtistChanged: Qt.callLater(sync)
    onBlankChanged: Qt.callLater(sync)
    Component.onCompleted: sync()

    property double blankSince: 0
    Timer {
        id: blankHold
        onTriggered: tt.sync()
    }

    function sync() {
        var key = title + "\u0001" + artist
        if (!blank)
            blankSince = 0
        if (key === shownKey) {
            blankHold.stop()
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
        shownKey = key
        if (!started || !live || !motionOn) {
            // the first song, or off screen: no slide
            started = true
            rollAnim.stop()
            old.opacity = 0
            cur.opacity = 1
            cur.shift = 0
            cur.shift2 = 0
            cur.title = title
            cur.artist = artist
            if (live) glideLater.restart()
            return
        }
        // the rest of the same change (players can send the title and the artist apart): no
        // second slide, the words just land in the one coming in
        if (rollAnim.running && Date.now() - rolledAt < 450) {
            cur.title = title
            cur.artist = artist
            glideLater.restart()
            return
        }
        roll()
    }

    function roll() {
        rollAnim.stop()
        glideLater.stop()
        var incoming = old
        var outgoing = cur
        outgoing.stopGlide()
        incoming.stopGlide()
        incoming.title = title
        incoming.artist = artist
        cur = incoming
        old = outgoing
        var d = slides ? (direction < 0 ? -1 : 1) : 0
        outA.to = -d * 18
        outB.to = -d * 18
        // the new lines wait off to the side (the artist starts a beat late, from there)
        incoming.opacity = 0
        incoming.shift = d * 22
        incoming.shift2 = d * 22
        rolledAt = Date.now()
        rollAnim.start()
        glideLater.restart()
    }

    // Fade-through: the old song is all but gone before the new one shows (two titles crossing
    // in the same place read as one jumbled line), then the new one slides the rest of the way in.
    ParallelAnimation {
        id: rollAnim
        NumberAnimation { id: outA; target: tt.old; property: "shift"; duration: Motion.dur("track", 200); easing.type: Motion.exit }
        NumberAnimation { id: outB; target: tt.old; property: "shift2"; duration: Motion.dur("track", 200); easing.type: Motion.exit }
        NumberAnimation { target: tt.old; property: "opacity"; to: 0; duration: Motion.dur("track", 150); easing: Motion.curve("track", Easing.OutQuad) }
        SequentialAnimation {
            PauseAnimation { duration: Motion.dur("track", 110) }
            ParallelAnimation {
                NumberAnimation { target: tt.cur; property: "opacity"; to: 1; duration: Motion.dur("track", 280); easing.type: Motion.enter }
                NumberAnimation { target: tt.cur; property: "shift"; to: 0; duration: Motion.dur("track", 440); easing: Motion.curve("track", Easing.OutCubic) }
                SequentialAnimation {
                    PauseAnimation { duration: Motion.dur("track", 60) }
                    NumberAnimation { target: tt.cur; property: "shift2"; to: 0; duration: Motion.dur("track", 440); easing: Motion.curve("track", Easing.OutCubic) }
                }
            }
        }
    }

    // the page coming on screen (it may have been built before, out of sight): the same moment
    // later; leaving it, back to the start
    onLiveChanged: {
        if (live) {
            glideLater.restart()
        } else {
            glideLater.stop()
            slotA.stopGlide()
            slotB.stopGlide()
        }
    }

    // a long title shows its end once the song has settled in
    Timer {
        id: glideLater
        interval: 1600
        onTriggered: if (tt.live) tt.cur.glide()
    }

    // and again when pointed at
    HoverHandler {
        onHoveredChanged: if (hovered && tt.live) tt.cur.glide()
    }
}
