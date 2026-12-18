import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "../components"

Item {
    id: mediaPage
    readonly property var m: Backend.media || ({})
    property bool previewDragging: false
    property real previewFrac: 0.0
    CascadeBeats { id: beats; pageKey: "media"; count: 4 }

    // The song's color. `artTint` eases from one song's to the next, and what's tinted by it (the
    // bars, the seek and volume fills, the glow under the artwork) follows. Things that ease their
    // own color (icons, buttons) take `songColor`: an animation chasing another one restarts every
    // frame and stalls until the first is done.
    // A moment with no song (players switching songs can report nothing in between) keeps the
    // last song's color, as the title and artwork do.
    property color songColor: Backend.theme.accent || "#0a84ff"
    Binding {
        target: mediaPage
        property: "songColor"
        when: mediaPage.m.hasMedia || false
        value: mediaPage.m.artColor || (Backend.theme.accent || "#0a84ff")
        restoreMode: Binding.RestoreNone
    }
    property color artTint: songColor
    Behavior on artTint {
        enabled: beats.openHere
        ColorAnimation { duration: Motion.dur("track", 600) }
    }

    // ---- The record beside the artwork (Settings → Media, config media:vinyl) ---------------
    // 0 off · 1 still · 2 turns while a song plays (only while this page is on screen)
    readonly property int vinylSetting: Backend.settings.MediaVinyl !== undefined ? Backend.settings.MediaVinyl : 2
    // (saving power stops a turning record: it redraws every frame)
    readonly property int vinylMode: (vinylSetting === 2 && Backend.theme.vinylSpin === false) ? 1 : vinylSetting
    readonly property bool vinylOn: vinylMode > 0
    // a song is there; a moment with none (players switching songs) doesn't put the record away
    readonly property bool hasNow: m.hasMedia || false
    property bool vinylHas: false
    onHasNowChanged: {
        if (hasNow) {
            vinylGone.stop()
            vinylHas = true
        } else {
            vinylGone.restart()
        }
    }
    Timer {
        id: vinylGone
        interval: 700
        onTriggered: mediaPage.vinylHas = false
    }
    // The label: the song's artwork. A new song swaps it while the record is tucked in (it dips
    // into the sleeve and comes back out); a sharper picture for the same song just replaces it.
    readonly property string songKey: (m.title || "") + "\u0001" + (m.artist || "")
    readonly property string artNow: m.artUrl || ""
    property string vinylArt: ""
    property bool vinylSwap: false
    onSongKeyChanged: {
        if (!hasNow)
            return
        if (vinylOn && vinylArt !== "" && beats.openHere && Motion.enabled("track")) {
            vinylSwap = true
            vinylSwapTimer.restart()
        }
        Qt.callLater(syncVinylArt)
    }
    onArtNowChanged: Qt.callLater(syncVinylArt)
    function syncVinylArt() {
        if (!vinylSwap && hasNow)
            vinylArt = artNow
    }
    Timer {
        id: vinylSwapTimer
        interval: Motion.dur("track", 320)
        onTriggered: {
            mediaPage.vinylSwap = false
            mediaPage.syncVinylArt()
        }
    }
    Component.onCompleted: {
        vinylHas = hasNow
        vinylArt = artNow
    }

    // Which way a new song comes in: +1 (next, or the song ran out), −1 just after ‹ was clicked
    // here (the artwork and title slide in from the left then).
    property int songDir: 1
    Timer {
        id: songDirReset
        interval: 4000
        onTriggered: mediaPage.songDir = 1
    }
    function skip(dir) {
        songDir = dir
        songDirReset.restart()
        Backend.dispatch(dir > 0 ? "media:next" : "media:prev")
    }

    // ---- Lyrics ----------------------------------------------------------------------------
    readonly property var ly: Backend.lyrics || ({})
    readonly property var lyLines: ly.lines || []
    // The Lyrics button is the one switch for lyrics (the same setting as Settings → Media →
    // Lyrics): on, they are looked up and shown here and on the closed island; off,
    // nothing is looked up or shown anywhere.
    readonly property bool showLyrics: Backend.settings.Lyrics || false
    // 0 = transport & volume, 1 = lyrics (eased cross-fade)
    property real lyricsT: showLyrics ? 1.0 : 0.0
    Behavior on lyricsT {
        enabled: beats.motionOn
        NumberAnimation { duration: Motion.slow; easing.type: Motion.enter }
    }
    // The line being sung. A small lead: a line that lights up a beat early reads as in time,
    // one that's late reads as lagging. While the seek bar is dragged, follow the preview.
    // − / + of the lyrics timing nudge: a click is a quarter second; held, it repeats and after a
    // moment steps whole seconds
    component NudgeKey: Rectangle {
        id: nk
        property string glyph: "plus"
        property real dir: 1
        property int reps: 0
        width: 18
        height: 18
        radius: 9
        color: nkMa.containsMouse ? "#24ffffff" : "transparent"
        scale: nkMa.pressed ? 0.88 : 1.0
        Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        FluentIcon {
            anchors.centerIn: parent
            glyph: nk.glyph
            iconSize: 9
            iconColor: nkMa.containsMouse ? (Backend.theme.text || "#f5f5f7") : (Backend.theme.text2 || "#99f5f5f7")
        }
        function fire() {
            Backend.dispatch("lyrics:nudge", nk.dir * (nk.reps >= 8 ? 1.0 : 0.25))
            nk.reps += 1
        }
        Timer {
            id: nkRepeat
            interval: nk.reps <= 1 ? 420 : 110
            repeat: true
            onTriggered: nk.fire()
        }
        MouseArea {
            id: nkMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: { nk.reps = 0; nk.fire(); nkRepeat.restart() }
            onReleased: nkRepeat.stop()
            onCanceled: nkRepeat.stop()
        }
    }

    // `lyOffset` is how much later the words come in all (this song's nudge + the timing for
    // every song from Settings).
    readonly property real lyOffset: ly.offset || 0
    readonly property real lyricPos: (previewDragging ? previewFrac * (m.durationSecs || 0) : (m.positionSecs || 0)) + 0.3 - lyOffset
    readonly property int curLine: lineAt(lyLines, lyricPos)
    function lineAt(lines, p) {
        let lo = 0, hi = lines.length
        while (lo < hi) {
            const mid = (lo + hi) >> 1
            if ((lines[mid].t || 0) <= p) lo = mid + 1
            else hi = mid
        }
        return lo - 1
    }

    function fmtSecs(sec) {
        var s = Math.max(0, Math.floor(sec))
        var mn = Math.floor(s / 60)
        var r = s % 60
        return mn + ":" + (r < 10 ? "0" + r : r)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 22
        anchors.rightMargin: 22
        anchors.topMargin: 15
        anchors.bottomMargin: 4
        spacing: 11

        // Beat 1: Floating Colored-Shadow Album Art + Track Metadata + Live Waveform Pill
        RowLayout {
            Layout.fillWidth: true
            spacing: 15
            opacity: beats.beat(0)
            transform: Translate { y: beats.lift(0) }

            Item {
                // Room for what the record shows out of the sleeve where it rests, so the title
                // and artist move along with it as it rolls out (play) and back in (pause). Not
                // for its dip on a new song: the words stay put while the new title slides in.
                // (3 px less: its round edge leaves room of its own)
                Layout.preferredWidth: 74 + (mediaPage.vinylOn ? Math.max(0, vinyl.rest - (74 - vinyl.width) / 2 - 3) : 0)
                Layout.preferredHeight: 74

                MultiEffect {
                    visible: (mediaPage.m.artUrl || "").length > 0
                    source: artCard
                    x: 0
                    y: 0
                    width: 74
                    height: 74
                    autoPaddingEnabled: true
                    shadowEnabled: true
                    shadowBlur: 0.85
                    shadowVerticalOffset: 4
                    shadowColor: mediaPage.artTint
                    opacity: (mediaPage.m.playing || false) ? 0.65 : 0.25
                    Behavior on opacity { NumberAnimation { duration: Motion.slow } }
                }

                // The record, half out of the artwork like out of its sleeve while a song plays
                // (it rolls out), further in while paused, tucked away with no song. A new song:
                // it dips back in and comes out with the new label. Spins while playing here.
                VinylDisc {
                    id: vinyl
                    readonly property real full: 74 / 2
                    // where it rests (the words beside it follow this), and where it is
                    readonly property real restAt: !mediaPage.vinylHas ? 0
                        : ((mediaPage.m.playing || false) ? full : full * 0.6)
                    property real rest: restAt
                    Behavior on rest {
                        enabled: beats.openHere && Motion.enabled("track")
                        NumberAnimation { duration: Motion.dur("track", 620); easing.type: Motion.settle }
                    }
                    property real slide: mediaPage.vinylSwap ? 0 : restAt
                    Behavior on slide {
                        enabled: beats.openHere && Motion.enabled("track")
                        NumberAnimation { duration: Motion.dur("track", 620); easing.type: Motion.settle }
                    }
                    visible: mediaPage.vinylOn && opacity > 0.01
                    opacity: mediaPage.vinylHas ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.normal } }
                    width: 66
                    height: 66
                    x: (74 - width) / 2 + slide
                    y: (74 - height) / 2
                    // rolls as it slides, like a wheel: the distance over the radius
                    roll: slide / (width / 2) * 180 / Math.PI
                    spinning: mediaPage.vinylMode === 2 && (mediaPage.m.playing || false) && mediaPage.vinylHas
                        && beats.openHere && Motion.enabled("track")
                    art: mediaPage.vinylArt
                    tint: mediaPage.songColor
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.dispatch("media:playPause")
                    }
                }
                // the sleeve's shadow on the record
                RectangularShadow {
                    visible: vinyl.visible
                    anchors.fill: artCard
                    scale: artCard.scale
                    radius: 16
                    blur: 8
                    offset.x: 2
                    color: "#99000000"
                }

                Rectangle {
                    id: artCard
                    // (the box is wider than the card when the record is on)
                    width: 74
                    height: 74
                    radius: 16
                    color: Backend.theme.raised || "#17171b"
                    border.width: 1
                    border.color: "#28ffffff"
                    // (no clip: the artwork rounds itself, and a new song's picture turns in a
                    // touch from the side, which a square clip would cut off at the corners)
                    scale: artMa.pressed ? 0.90 : ((mediaPage.m.playing || false) ? 1.0 : 0.93)

                    Behavior on scale { NumberAnimation { duration: Motion.slow; easing.type: Motion.pop } }

                    TrackArt {
                        anchors.fill: parent
                        radius: 16
                        iconSize: 26
                        source: mediaPage.m.artUrl || ""
                        song: (mediaPage.m.title || "") + "\u0001" + (mediaPage.m.artist || "")
                        direction: mediaPage.songDir
                        live: beats.openHere
                        blank: !(mediaPage.m.hasMedia || false)
                    }
                    // hairline on top of the artwork so it sits crisply on the dark island
                    Rectangle {
                        anchors.fill: parent
                        radius: 16
                        color: "transparent"
                        border.width: 1
                        border.color: "#1fffffff"
                    }

                    MouseArea {
                        id: artMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.dispatch("media:playPause")
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                // Top Source & Equalizer Pill Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    // (gives way first when the row is short: a long player name and "2 players"
                    // beside the lyrics timing; its text then ends in "…")
                    Rectangle {
                        id: srcPill
                        readonly property real naturalW: srcIcon.width + srcRow.spacing + srcText.implicitWidth + 16
                        implicitHeight: 22
                        implicitWidth: naturalW
                        Layout.fillWidth: true
                        Layout.minimumWidth: 64
                        Layout.maximumWidth: naturalW
                        radius: 11
                        color: srcMa.containsMouse ? "#28ffffff" : "#14ffffff"
                        border.width: 1
                        border.color: "#1effffff"
                        scale: srcMa.pressed ? 0.95 : 1.0

                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                        Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }

                        Row {
                            id: srcRow
                            anchors.centerIn: parent
                            spacing: 5

                            FluentIcon {
                                id: srcIcon
                                glyph: "music"
                                iconSize: 10
                                iconColor: mediaPage.songColor
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                id: srcText
                                width: Math.max(0, Math.min(implicitWidth, srcPill.width - 16 - srcIcon.width - srcRow.spacing))
                                elide: Text.ElideRight
                                text: {
                                    var src = mediaPage.m.sourceName || "Media"
                                    var cnt = mediaPage.m.sessionCount || 0
                                    return cnt > 1 ? (src + "  ·  " + cnt + " players") : src
                                }
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                color: Backend.theme.text2 || "#b5f5f5f7"
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        MouseArea {
                            id: srcMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: (mediaPage.m.sessionCount || 0) > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                if ((mediaPage.m.sessionCount || 0) > 1) {
                                    Backend.dispatch("media:nextSession")
                                }
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Timing nudge for this song's lyrics: − earlier, + later. A click moves a
                    // quarter second; held, it keeps going and speeds up to whole seconds (for a
                    // video whose intro is longer than the timed version's). Click the number to
                    // put it back. Only while timed lyrics are on screen.
                    Rectangle {
                        id: nudge
                        visible: mediaPage.showLyrics && (mediaPage.ly.state || "") === "synced"
                        implicitHeight: 22
                        implicitWidth: nudgeRow.implicitWidth + 6
                        radius: 11
                        color: "#14ffffff"
                        border.width: 1
                        border.color: "#1effffff"
                        readonly property real off: mediaPage.ly.songOffset || 0
                        Row {
                            id: nudgeRow
                            anchors.centerIn: parent
                            spacing: 1
                            NudgeKey { glyph: "minus"; dir: -1; anchors.verticalCenter: parent.verticalCenter }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 38
                                horizontalAlignment: Text.AlignHCenter
                                text: Math.abs(nudge.off) < 0.01 ? "0.00s"
                                    : ((nudge.off > 0 ? "+" : "\u2212") + Math.abs(nudge.off).toFixed(Math.abs(nudge.off) >= 10 ? 1 : 2) + "s")
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                font.features: { "tnum": 1 }
                                color: Math.abs(nudge.off) < 0.01 ? (Backend.theme.text3 || "#66f5f5f7") : mediaPage.artTint
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: Math.abs(nudge.off) >= 0.01
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: Backend.dispatch("lyrics:nudgeReset")
                                }
                            }
                            NudgeKey { glyph: "plus"; dir: 1; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }

                    // Lyrics on / off, everywhere (here it swaps the transport and volume for the words)
                    IconButton {
                        size: 22
                        iconSize: 12
                        glyph: "lyrics"
                        normalBg: mediaPage.showLyrics ? Qt.rgba(mediaPage.songColor.r, mediaPage.songColor.g, mediaPage.songColor.b, 0.28) : "#14ffffff"
                        hoverBg: mediaPage.showLyrics ? Qt.rgba(mediaPage.songColor.r, mediaPage.songColor.g, mediaPage.songColor.b, 0.4) : "#28ffffff"
                        iconColor: mediaPage.showLyrics ? (Backend.theme.text || "#f5f5f7") : (Backend.theme.text2 || "#99f5f5f7")
                        onClicked: Backend.dispatch("settings:set", { key: "Lyrics", value: !mediaPage.showLyrics })
                    }

                    EqualizerBars {
                        barCount: 5
                        barWidth: 3
                        maxBarHeight: 18
                        barColor: mediaPage.artTint
                        playing: mediaPage.m.playing || false
                        mode: mediaPage.m.waveformMode !== undefined ? mediaPage.m.waveformMode : 1
                    }
                }

                // a new song slides in the way you skipped; a long title glides to show its end
                TrackTitle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: implicitHeight
                    title: mediaPage.m.title || "Nothing playing"
                    artist: (mediaPage.m.artist || "").length > 0 ? mediaPage.m.artist : "Start playback in Spotify, browser, or any media app"
                    direction: mediaPage.songDir
                    live: beats.openHere
                    blank: !(mediaPage.m.hasMedia || false)
                    spacing: 4
                }
            }
        }

        // Beat 2: Seek Bar with Live Scrub Preview
        RowLayout {
            id: seekRow
            Layout.fillWidth: true
            spacing: 10
            readonly property bool known: mediaPage.m.timelineKnown || false
            readonly property bool counting: mediaPage.m.timelineEstimated || false
            opacity: (known || counting || (mediaPage.m.playing || false) ? 1.0 : 0.5) * beats.beat(1)
            transform: Translate { y: beats.lift(1) }

            Text {
                text: mediaPage.previewDragging
                    ? mediaPage.fmtSecs(mediaPage.previewFrac * (mediaPage.m.durationSecs || 0))
                    : (mediaPage.m.elapsedText || "--:--")
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                color: mediaPage.previewDragging ? (Backend.theme.text || "#f5f5f7") : (Backend.theme.text2 || "#99f5f5f7")
                Layout.preferredWidth: 40
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 18

                SliderBar {
                    id: seekSlider
                    anchors.fill: parent
                    visible: seekRow.known
                    enabled: (mediaPage.m.durationSecs || 0) > 0.5
                    from: 0.0
                    to: 1.0
                    value: mediaPage.previewDragging ? mediaPage.previewFrac : (mediaPage.m.progress || 0)
                    trackHeight: 5
                    hoverTrackHeight: 8
                    knobSize: 13
                    fillColor: mediaPage.artTint
                    onMoved: function(nv) {
                        mediaPage.previewDragging = true
                        mediaPage.previewFrac = nv
                    }
                    onCommitted: function(fv) {
                        mediaPage.previewDragging = false
                        Backend.dispatch("media:seek", fv)
                    }
                }

                // The time under the pointer, in a bubble over the bar (over the knob while
                // dragging), so you can see where a click would take the song before you make it.
                Rectangle {
                    id: seekTip
                    readonly property bool shown: seekRow.known && seekSlider.enabled
                        && (seekSlider.hovered || mediaPage.previewDragging)
                    readonly property real at: mediaPage.previewDragging ? seekSlider.knobCenter : seekSlider.pointerX
                    readonly property real frac: mediaPage.previewDragging ? mediaPage.previewFrac : seekSlider.pointerValue
                    z: 5
                    width: tipText.implicitWidth + 12
                    height: 18
                    radius: 9
                    // may reach over the times beside the bar, never past them
                    x: Math.max(-44, Math.min(parent.width + 44 - width, at - width / 2))
                    y: shown ? -20 : -15
                    opacity: shown ? 1 : 0
                    visible: opacity > 0.01
                    color: Backend.theme.surface || "#121218"
                    border.width: 1
                    border.color: "#2effffff"

                    Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.enter } }
                    Behavior on y { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }

                    Text {
                        id: tipText
                        anchors.centerIn: parent
                        text: mediaPage.fmtSecs(seekTip.frac * (mediaPage.m.durationSecs || 0))
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                        color: Backend.theme.text || "#f5f5f7"
                    }
                }

                // Length not reported (browsers often send no timeline until play / pause / seek):
                // a calm track with light sweeping through it while playing, instead of a dead bar.
                Rectangle {
                    id: unknownTrack
                    visible: !seekRow.known
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 5
                    radius: 2.5
                    color: Backend.theme.hover || "#222228"
                    clip: true
    
                    Rectangle {
                        id: sweep
                        width: Math.max(40, unknownTrack.width * 0.28)
                        height: parent.height
                        radius: parent.radius
                        property real t: 0
                        x: -width + t * (unknownTrack.width + width)
                        opacity: (mediaPage.m.playing || false) ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: Motion.slow } }
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 0.5; color: mediaPage.artTint }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                        NumberAnimation on t {
                            running: unknownTrack.visible && (mediaPage.m.playing || false) && beats.motionOn
                            loops: Animation.Infinite
                            from: 0
                            to: 1
                            duration: Motion.ms(2200)
                            easing.type: Motion.wave
                        }
                    }
                }
            }

            Text {
                text: mediaPage.previewDragging
                    ? ("-" + mediaPage.fmtSecs((1.0 - mediaPage.previewFrac) * (mediaPage.m.durationSecs || 0)))
                    : (mediaPage.m.remainText || "--:--")
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                color: Backend.theme.text2 || "#99f5f5f7"
                horizontalAlignment: Text.AlignRight
                Layout.preferredWidth: 42
            }
        }

        // Beats 3-4 share their space with the lyrics view (the Lyrics button swaps them)
        Item {
            id: lowerArea
            Layout.fillWidth: true
            Layout.fillHeight: true

        ColumnLayout {
            id: controlsBox
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 11
            opacity: 1.0 - mediaPage.lyricsT
            visible: opacity > 0.01
            transform: Translate { y: 10 * mediaPage.lyricsT }

        // Beat 3: Sculpted Glass Transport Bar
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            height: 44
            width: 196
            radius: 22
            color: "#10ffffff"
            border.width: 1
            border.color: "#1affffff"
            opacity: beats.beat(2)
            transform: Translate { y: beats.lift(2) }

            Row {
                anchors.centerIn: parent
                spacing: 14

                // the skip buttons kick their arrow the way they go
                IconButton {
                    id: prevBtn
                    size: 36
                    glyph: "prev"
                    iconSize: 15
                    normalBg: "transparent"
                    hoverBg: "#20ffffff"
                    iconColor: Backend.theme.text || "#f5f5f7"
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: {
                        mediaPage.skip(-1)
                        if (beats.animScale > 0.01) prevKick.restart()
                    }
                    SequentialAnimation {
                        id: prevKick
                        NumberAnimation { target: prevBtn; property: "glyphShift"; to: -5; duration: Motion.instant; easing.type: Motion.exit }
                        NumberAnimation { target: prevBtn; property: "glyphShift"; to: 0; duration: Motion.slow; easing.type: Motion.pop }
                    }
                }

                Rectangle {
                    width: 58
                    height: 36
                    radius: 18
                    readonly property bool playingNow: mediaPage.m.playing || false
                    onPlayingNowChanged: if (beats.animScale > 0.01) playPop.restart()
                    color: playMa.containsMouse ? "#ffffff" : "#ebffffff"
                    scale: playMa.pressed ? 0.91 : (playMa.containsMouse ? 1.04 : 1.0)
                    anchors.verticalCenter: parent.verticalCenter

                    Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }
                    Behavior on color { ColorAnimation { duration: Motion.fast } }

                    FluentIcon {
                        id: playIcon
                        anchors.centerIn: parent
                        glyph: (mediaPage.m.playing || false) ? "pause" : "play"
                        iconSize: 17
                        iconColor: "#0b0b0e"
                    }

                    SequentialAnimation {
                        id: playPop
                        NumberAnimation { target: playIcon; property: "scale"; to: 0.55; duration: Motion.instant; easing.type: Motion.exit }
                        NumberAnimation { target: playIcon; property: "scale"; to: 1.0; duration: Motion.slow; easing.type: Motion.pop }
                    }

                    MouseArea {
                        id: playMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.dispatch("media:playPause")
                    }
                }

                IconButton {
                    id: nextBtn
                    size: 36
                    glyph: "next"
                    iconSize: 15
                    normalBg: "transparent"
                    hoverBg: "#20ffffff"
                    iconColor: Backend.theme.text || "#f5f5f7"
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: {
                        mediaPage.skip(1)
                        if (beats.animScale > 0.01) nextKick.restart()
                    }
                    SequentialAnimation {
                        id: nextKick
                        NumberAnimation { target: nextBtn; property: "glyphShift"; to: 5; duration: Motion.instant; easing.type: Motion.exit }
                        NumberAnimation { target: nextBtn; property: "glyphShift"; to: 0; duration: Motion.slow; easing.type: Motion.pop }
                    }
                }
            }
        }

        // Beat 4: Volume (speaker toggles mute; wheel over the slider steps it)
        RowLayout {
            id: volRow
            Layout.fillWidth: true
            Layout.leftMargin: 34
            Layout.rightMargin: 34
            spacing: 9
            visible: mediaPage.m.volumeAvailable !== false
            opacity: beats.beat(3)
            transform: Translate { y: beats.lift(3) }

            readonly property bool muted: mediaPage.m.muted || false
            readonly property real level: mediaPage.m.volume !== undefined ? mediaPage.m.volume : 0.5
            property bool dragging: false
            property real dragLevel: 0
            readonly property real shown: dragging ? dragLevel : (muted ? 0 : level)

            IconButton {
                size: 22
                iconSize: 12
                glyph: volRow.muted || volRow.shown <= 0.001 ? "volume-x" : (volRow.shown < 0.34 ? "volume-1" : "volume-3")
                normalBg: "transparent"
                hoverBg: "#20ffffff"
                iconColor: volRow.muted ? (Backend.theme.red || "#ff453a") : (Backend.theme.text2 || "#99f5f5f7")
                onClicked: Backend.dispatch("media:toggleMute")
            }

            SliderBar {
                Layout.fillWidth: true
                Layout.preferredHeight: 16
                from: 0.0
                to: 1.0
                stepSize: 0.01
                value: volRow.shown
                trackHeight: 4
                hoverTrackHeight: 6
                knobSize: 11
                fillColor: volRow.muted ? (Backend.theme.text3 || "#66f5f5f7") : mediaPage.artTint
                onMoved: function(nv) {
                    volRow.dragging = true
                    volRow.dragLevel = nv
                    Backend.dispatch("media:setVolume", nv)
                }
                onCommitted: function(fv) {
                    volRow.dragging = false
                    Backend.dispatch("media:setVolume", fv)
                }
            }

            Text {
                text: Math.round(volRow.shown * 100)
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                color: Backend.theme.text3 || "#66f5f5f7"
                horizontalAlignment: Text.AlignRight
                Layout.preferredWidth: 22
            }
        }
        } // controlsBox

        // ---- Lyrics view ----------------------------------------------------------------------
        Item {
            id: lyricsBox
            anchors.fill: parent
            anchors.topMargin: -3
            // joins the page's entrance cascade in the transport's slot
            opacity: mediaPage.lyricsT * beats.beat(2)
            visible: opacity > 0.01
            transform: Translate { y: -10 * (1.0 - mediaPage.lyricsT) + beats.lift(2) }
            readonly property string lstate: mediaPage.ly.state || "disabled"
            readonly property bool synced: lstate === "synced" && mediaPage.lyLines.length > 0

            // Synced: the lines in a column that glides so the current one sits in the middle.
            // Lines fade with their distance from it (no hard edge where the view clips them).
            Flickable {
                id: lyFlick
                objectName: "lyricsView"
                anchors.fill: parent
                visible: lyricsBox.synced
                clip: true
                // Drag (or use the wheel, below) to read ahead or back. While you do, the view
                // stops following the song; a moment after you let go it glides back.
                interactive: true
                flickableDirection: Flickable.VerticalFlick
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: width
                contentHeight: lyCol.height

                property bool browsing: false
                function browse(dy) {
                    scrollAnim.stop()
                    browsing = true
                    contentY = Math.max(0, Math.min(Math.max(0, contentHeight - height), contentY + dy))
                    browseTimer.restart()
                }
                function follow() {
                    browsing = false
                    browseTimer.stop()
                    if (beats.motionOn && visible) {
                        scrollAnim.to = targetY
                        scrollAnim.restart()
                    } else {
                        contentY = targetY
                    }
                }
                onMovementStarted: {
                    scrollAnim.stop()
                    browsing = true
                    browseTimer.stop()
                }
                onMovementEnded: browseTimer.restart()
                Timer {
                    id: browseTimer
                    interval: 3500
                    onTriggered: if (!lyFlick.moving) lyFlick.follow()
                }

                // re-built per song (the slice only changes when the song or its lyrics do), and
                // only while the view is on screen: no lines are made for a view nobody opens
                Column {
                    id: lyCol
                    width: lyFlick.width
                    topPadding: lyFlick.height / 2
                    bottomPadding: lyFlick.height / 2
                    spacing: 5

                    Repeater {
                        id: lyRep
                        model: mediaPage.lyricsT > 0 ? mediaPage.lyLines.length : 0
                        delegate: Text {
                            id: lyLine
                            readonly property var line: mediaPage.lyLines[index] || ({})
                            readonly property int dist: Math.abs(index - Math.max(0, mediaPage.curLine))
                            readonly property bool current: index === mediaPage.curLine
                            // while following, lines 3+ away are hidden (and don't read contentY:
                            // only a handful re-evaluate per frame while the view glides); while
                            // browsing, every line can be read
                            readonly property bool hidden: dist >= 3 && !lyFlick.browsing
                            width: lyCol.width
                            text: (line.text || "").length > 0 ? line.text : "\u2022  \u2022  \u2022"
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            horizontalAlignment: Text.AlignHCenter
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            color: current ? (Backend.theme.text || "#f5f5f7")
                                : ((lineMa.containsMouse || lyFlick.browsing) ? (Backend.theme.text2 || "#b5f5f5f7") : (Backend.theme.text3 || "#66f5f5f7"))
                            // Room between the line's outer edge and the view's edge: a line has
                            // faded out by the time it would touch the edge, so nothing is ever
                            // cut off hard (while the view glides, or beside a two-line current one).
                            readonly property real edgeFade: {
                                if (hidden) return 0.0
                                var room = lyFlick.height / 2
                                    - Math.abs(y + height / 2 - lyFlick.contentY - lyFlick.height / 2)
                                    - height / 2
                                return Math.max(0.0, Math.min(1.0, (room + 3) / 10))
                            }
                            opacity: (current ? 1.0 : (lyFlick.browsing ? 0.9 : Math.max(0.0, 0.75 - 0.28 * dist))) * edgeFade
                            scale: current ? 1.0 : 0.86
                            transformOrigin: Item.Center
                            Behavior on scale {
                                enabled: beats.motionOn
                                NumberAnimation { duration: Motion.slow; easing.type: Motion.pop; easing.overshoot: 1.4 }
                            }
                            Behavior on opacity {
                                enabled: beats.motionOn && !lyFlick.browsing
                                NumberAnimation { duration: Motion.slow }
                            }
                            Behavior on color { ColorAnimation { duration: Motion.normal } }

                            // click a line to jump the song there (and follow it from there)
                            MouseArea {
                                id: lineMa
                                anchors.fill: parent
                                enabled: (mediaPage.m.timelineKnown || false) && (lyLine.line.text || "").length > 0
                                hoverEnabled: true
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    var d = mediaPage.m.durationSecs || 0
                                    if (d > 0.5) Backend.dispatch("media:seek", Math.max(0, Math.min(1, (lyLine.line.t || 0) / d)))
                                    lyFlick.follow()
                                }
                            }
                        }
                    }
                }

                // centre the current line (the first one until singing starts)
                function centreY() {
                    // read the column height so this re-runs once the lines are laid out
                    if (lyRep.count === 0 || lyCol.height <= 0) return 0
                    var it = lyRep.itemAt(Math.max(0, mediaPage.curLine))
                    if (!it) return 0
                    return Math.max(0, it.y + it.height / 2 - height / 2)
                }
                property real targetY: centreY()
                onTargetYChanged: {
                    if (browsing) return
                    if (beats.motionOn && visible && lyricsBox.opacity > 0.5) {
                        scrollAnim.to = targetY
                        scrollAnim.restart()
                    } else {
                        scrollAnim.stop()
                        contentY = targetY
                    }
                }
                onVisibleChanged: if (visible) { browsing = false; scrollAnim.stop(); contentY = targetY }
                NumberAnimation {
                    id: scrollAnim
                    target: lyFlick
                    property: "contentY"
                    duration: Motion.emphasis
                    easing.type: Motion.enter
                }
            }

            // The wheel reads through the words too. Shift + wheel (page flip) and sideways
            // swipes go on to the island; clicks and drags pass through this layer.
            Item {
                anchors.fill: lyFlick
                visible: lyFlick.visible
                z: 2
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    acceptedModifiers: Qt.NoModifier
                    onWheel: function(event) {
                        var dx = event.pixelDelta.x !== 0 ? event.pixelDelta.x : event.angleDelta.x
                        var dy = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y / 120 * 42
                        if (Math.abs(dx) > Math.abs(dy)) {
                            event.accepted = false
                            return
                        }
                        lyFlick.browse(-dy)
                        event.accepted = true
                    }
                }
            }

            // Timed lyrics, but the player hasn't said where the song is (Firefox can go a minute
            // or more without): say so, and how to get it, instead of sitting still at the top
            Rectangle {
                visible: lyricsBox.synced && (mediaPage.m.playing || false)
                    && !(mediaPage.m.timelineKnown || false) && !(mediaPage.m.timelineEstimated || false)
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 2
                height: 20
                radius: 10
                width: Math.min(parent.width, waitText.implicitWidth + 20)
                color: "#e6111114"
                border.width: 1
                border.color: "#22ffffff"
                Text {
                    id: waitText
                    anchors.centerIn: parent
                    text: "Waiting for the player's position · pause and play once to sync"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    color: Backend.theme.text2 || "#99f5f5f7"
                }
            }

            // Plain (unsynced) words: a block you scroll with the wheel
            Flickable {
                id: plainFlick
                anchors.fill: parent
                visible: lyricsBox.lstate === "plain"
                clip: true
                contentWidth: width
                contentHeight: plainText.height + 12
                boundsBehavior: Flickable.StopAtBounds
                Text {
                    id: plainText
                    width: plainFlick.width
                    text: mediaPage.ly.plain || ""
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                    lineHeight: 1.15
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 12
                    color: Backend.theme.text2 || "#b5f5f5f7"
                }
            }

            // Everything else: one calm line saying what's going on (and a way to turn it on)
            Column {
                anchors.centerIn: parent
                width: parent.width - 20
                spacing: 8
                visible: !lyricsBox.synced && lyricsBox.lstate !== "plain"

                FluentIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: lyricsBox.lstate !== "disabled"
                    glyph: lyricsBox.lstate === "instrumental" ? "music" : "lyrics"
                    iconSize: 16
                    iconColor: lyricsBox.lstate === "instrumental" ? mediaPage.songColor : (Backend.theme.text3 || "#66f5f5f7")
                }
                Text {
                    // narrower than the page so a two-line message splits evenly
                    width: Math.min(parent.width, 320)
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 12
                    color: Backend.theme.text2 || "#99f5f5f7"
                    text: {
                        switch (lyricsBox.lstate) {
                        case "disabled": return "Lyrics are off. Turning them on sends the song's title and artist to LRCLIB."
                        case "loading": return "Looking for the words on LRCLIB…"
                        case "instrumental": return "Instrumental"
                        case "none": return "No lyrics found for this song"
                        case "error": return "Couldn't load lyrics: " + (mediaPage.ly.error || "no connection") + ". Trying again soon."
                        case "synced": return "No lyrics found for this song"
                        default: return "Play something to see its lyrics"
                        }
                    }
                }
                PillButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: lyricsBox.lstate === "disabled"
                    pillHeight: 26
                    primary: true
                    glyph: "lyrics"
                    text: "Turn on lyrics"
                    onClicked: Backend.dispatch("settings:set", { key: "Lyrics", value: true })
                }
            }
        }
        } // lowerArea
    }
}
