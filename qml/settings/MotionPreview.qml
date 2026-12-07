import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import "../components"

// Settings → Animation: the island's moves played on a small stage with the settings as they are
// (a note arriving, the island opening, the next page, closing), so a choice shows right where
// it's made. It plays when the section opens, a moment after any animation setting changes, and
// on Replay; it never loops, and nothing runs once it has settled.
//
// The springs are the island's own (IslandWindow.qml's springDriver: the same stiffness and
// damping, at the speed setting and each moment's pace), and the page change uses the page
// transition's own geometry (island/ExpandedStage.qml), so what plays here is what the island does.
Rectangle {
    id: mp
    required property var win
    readonly property var s: win.s
    readonly property bool notch: (s.Style || 0) === 1
    readonly property int shapeIx: s.Shape || 0
    readonly property bool clock24: s.Clock24h !== false

    Layout.fillWidth: true
    implicitHeight: 226
    radius: 14
    clip: true
    color: Backend.theme.glassCard || Backend.theme.raised || "#17171b"
    border.width: 1
    border.color: Backend.theme.glassEdge || Backend.theme.hairline || "#18ffffff"

    // arrives with its section's cards (see SettingCard)
    readonly property var host: Window.window
    readonly property real arrive: host && host.cascadeBeat !== undefined
        ? host.cascadeBeat(mp, host.cascadeClock) : 1
    opacity: arrive
    readonly property bool sideways: host !== null && host !== undefined && host.cascadeShiftX !== undefined
    transform: Translate {
        x: mp.sideways ? (1 - mp.arrive) * mp.host.cascadeShiftX : 0
        y: mp.sideways ? 0 : (1 - mp.arrive) * 14
    }

    // ---- the island on the stage: closed, with a note, open ----------------------------------
    readonly property real closedW: 92
    readonly property real closedH: 28
    readonly property real noteW: 172
    readonly property real openW: 252
    readonly property real openH: 128
    function cornerFor(h, open) {
        if (open) return shapeIx === 1 ? 22 : (shapeIx === 2 ? 12 : 30)
        return shapeIx === 1 ? Math.min(h * 0.5, 12) : (shapeIx === 2 ? Math.min(h * 0.5, 8) : h * 0.5)
    }

    // ---- how it moves, read live (a change shows on the next play) ----------------------------
    readonly property bool islandOn: Motion.enabled("island")
    readonly property bool springy: islandOn && Motion.style("island") !== "smooth"
    readonly property bool islandGlide: islandOn && Motion.curveSet("island")
    readonly property bool pagesOn: Motion.enabled("pages")
    readonly property bool pageGlide: pagesOn && Motion.curveSet("pages")
    property easingCurve islandEase: Motion.curve("island", Easing.OutCubic)
    property easingCurve pageEase: Motion.curve("pages", Easing.OutCubic)
    property easingCurve cascadeEase: Motion.curve("cascade", Easing.OutQuint)
    readonly property string look: Motion.pageTransition

    // Anything that changes how it moves plays it again (after a moment, so dragging the custom
    // pace slider doesn't restart it on every step).
    readonly property string signature: [Motion.scale, Motion.springy, look,
        JSON.stringify(Motion.moments), notch, shapeIx].join("|")
    onSignatureChanged: if (visible) replayTimer.restart()
    onVisibleChanged: {
        if (visible) replayTimer.restart()
        else stop()
    }
    Connections {
        target: mp.win
        function onVisibleChanged() {
            if (mp.win.visible && mp.visible) replayTimer.restart()
            else mp.stop()
        }
    }
    Timer {
        id: replayTimer
        // long enough for the section's cascade to bring the stage in first
        interval: 380
        onTriggered: mp.replay()
    }

    // ---- state -------------------------------------------------------------------------------
    property bool playing: false
    property real t: 0                 // ms into the play, on the timeline below
    property int nextCue: 0
    property string phase: "rest"      // rest | note | open | page | close | done
    // the body (spring or glide toward the targets)
    property real tw: closedW
    property real th: closedH
    property real tr: closedH / 2
    property real bw: closedW
    property real bh: closedH
    property real br: closedH / 2
    property real vw: 0
    property real vh: 0
    property real vr: 0
    property var glideFrom: []
    property real glideT: 1
    // the nudge (a spring of its own, like the island's)
    property real bump: 0
    property real bumpV: 0
    // the page: 0 Home … 1 Media
    property real pg: 0
    property real pgV: 0
    property real pgT: 0
    property real pgFrom: 0
    property real pgGlideT: 1
    // the note's content (0 → 1 as it slides in) and the open page's cascade clock
    property bool noteShown: false
    property real noteT: 0
    property real cascadeClock: 1e6

    // The timeline, in ms at normal speed (the speed setting stretches it; with animations off it
    // still steps through every state, just without the moves between them).
    readonly property var cues: [
        { at: 350, phase: "note" },
        { at: 1500, phase: "unnote" },
        { at: 2050, phase: "open" },
        { at: 3250, phase: "page" },
        { at: 4600, phase: "close" },
        { at: 5300, phase: "done" }
    ]
    readonly property real timeScale: Motion.on ? Math.max(0.5, Motion.scale) : 1.0
    readonly property real endT: cues[cues.length - 1].at * timeScale

    function setTargets(w, h, r) {
        tw = w; th = h; tr = r
        glideFrom = [bw, bh, br]
        glideT = 0
    }

    function stop() {
        playing = false
        replayTimer.stop()
        noteAnim.stop()
        noteOut.stop()
    }

    function replay() {
        if (!visible) return
        noteAnim.stop()
        noteOut.stop()
        t = 0
        nextCue = 0
        phase = "rest"
        tw = closedW; th = closedH; tr = cornerFor(closedH, false)
        bw = tw; bh = th; br = tr
        vw = 0; vh = 0; vr = 0
        glideT = 1
        bump = 0; bumpV = 0
        pg = 0; pgV = 0; pgT = 0; pgGlideT = 1
        noteShown = false
        noteT = 0
        cascadeClock = 1e6
        playing = true
    }

    function cue(name) {
        if (name === "note") {
            phase = "note"
            setTargets(noteW, closedH, cornerFor(closedH, false))
            noteShown = true
            noteT = 0
            if (Motion.enabled("notifications")) noteAnim.restart()
            else noteT = 1
            // the nudge as it lands
            if (Motion.enabled("bump")) bumpV += 0.55 * Motion.strength("bump")
        } else if (name === "unnote") {
            noteShown = false
            noteAnim.stop()
            if (Motion.enabled("notifications")) noteOut.restart()
            else noteT = 0
            setTargets(closedW, closedH, cornerFor(closedH, false))
        } else if (name === "open") {
            phase = "open"
            setTargets(openW, openH, cornerFor(openH, true))
            shape.triggerShine()
            cascadeClock = Motion.enabled("cascade") ? 0 : 1e6
        } else if (name === "page") {
            phase = "page"
            pgFrom = pg
            pgT = 1
            pgGlideT = 0
        } else if (name === "close") {
            phase = "close"
            setTargets(closedW, closedH, cornerFor(closedH, false))
        } else if (name === "done") {
            phase = "done"
        }
    }

    NumberAnimation {
        id: noteAnim
        target: mp
        property: "noteT"
        from: 0
        to: 1
        duration: Motion.dur("notifications", 360)
        easing: Motion.curve("notifications", Easing.OutCubic)
    }

    NumberAnimation {
        id: noteOut
        target: mp
        property: "noteT"
        to: 0
        duration: Motion.dur("notifications", 200)
        easing.type: Easing.InCubic
    }

    FrameAnimation {
        running: mp.playing
        onTriggered: {
            var dt = Math.min(0.05, Math.max(0.001, frameTime))
            mp.t += dt * 1000
            while (mp.nextCue < mp.cues.length && mp.t >= mp.cues[mp.nextCue].at * mp.timeScale) {
                mp.cue(mp.cues[mp.nextCue].phase)
                mp.nextCue++
            }
            // the page's parts arrive one after another once it's open
            if (mp.cascadeClock < 1e5) mp.cascadeClock += dt * 1000

            var steps = Math.max(1, Math.ceil(dt / 0.004))
            var h = dt / steps
            var sc = Math.max(0.3, Motion.pace("island"))
            var kW = 255.0 / (sc * sc)
            var zW = mp.springy ? 0.75 : 1.0
            var kH = kW * 1.18, zH = Math.min(1.0, zW + 0.06)
            var kR = kW * 1.22, zR = Math.min(1.0, zW + 0.14)
            var cW = 2 * zW * Math.sqrt(kW), cH = 2 * zH * Math.sqrt(kH), cR = 2 * zR * Math.sqrt(kR)
            var sB = Math.max(0.3, Motion.pace("bump"))
            var kB = 430.0 / (sB * sB), cB = 2 * (mp.springy ? 0.82 : 1.0) * Math.sqrt(kB)
            var sP = Math.max(0.3, Motion.pace("pages"))
            var kP = 295.0 / (sP * sP), cP = 2 * (mp.springy ? 0.86 : 0.96) * Math.sqrt(kP)

            var bw = mp.bw, bh = mp.bh, br = mp.br, vw = mp.vw, vh = mp.vh, vr = mp.vr
            var bb = mp.bump, bv = mp.bumpV, pg = mp.pg, pv = mp.pgV
            var islandSpring = mp.islandOn && !mp.islandGlide
            var pageSpring = mp.pagesOn && !mp.pageGlide
            for (var i = 0; i < steps; ++i) {
                if (islandSpring) {
                    vw += (-kW * (bw - mp.tw) - cW * vw) * h; bw += vw * h
                    vh += (-kH * (bh - mp.th) - cH * vh) * h; bh += vh * h
                    vr += (-kR * (br - mp.tr) - cR * vr) * h; br += vr * h
                }
                bv += (-kB * bb - cB * bv) * h; bb += bv * h
                if (pageSpring) {
                    pv += (-kP * (pg - mp.pgT) - cP * pv) * h; pg += pv * h
                }
            }
            if (mp.islandGlide && mp.glideFrom.length === 3) {
                var gMs = Math.max(1, Motion.dur("island", Motion.tokens.emphasisMs || 520))
                mp.glideT = Math.min(1, mp.glideT + dt * 1000 / gMs)
                var ge = mp.islandEase.valueForProgress(mp.glideT)
                bw = mp.glideFrom[0] + (mp.tw - mp.glideFrom[0]) * ge
                bh = mp.glideFrom[1] + (mp.th - mp.glideFrom[1]) * ge
                br = mp.glideFrom[2] + (mp.tr - mp.glideFrom[2]) * ge
                vw = 0; vh = 0; vr = 0
            } else if (!mp.islandOn) {
                bw = mp.tw; bh = mp.th; br = mp.tr
                vw = 0; vh = 0; vr = 0
            }
            if (mp.pageGlide) {
                var pMs = Math.max(1, Motion.dur("pages", Motion.tokens.slowMs || 340))
                mp.pgGlideT = Math.min(1, mp.pgGlideT + dt * 1000 / pMs)
                pg = mp.pgFrom + (mp.pgT - mp.pgFrom) * mp.pageEase.valueForProgress(mp.pgGlideT)
                pv = 0
            } else if (!mp.pagesOn) {
                pg = mp.pgT
                pv = 0
            }
            mp.bw = bw; mp.bh = bh; mp.br = br; mp.vw = vw; mp.vh = vh; mp.vr = vr
            mp.bump = bb; mp.bumpV = bv; mp.pg = pg; mp.pgV = pv

            // closed again: the next opening starts on Home
            if (mp.phase === "close" && mp.openness < 0.02) {
                mp.pg = 0; mp.pgT = 0; mp.pgV = 0
            }
            var settled = Math.abs(bw - mp.tw) < 0.3 && Math.abs(vw) < 2 && Math.abs(bh - mp.th) < 0.3
                && Math.abs(vh) < 2 && Math.abs(bb) < 0.002 && Math.abs(bv) < 0.02
            if (mp.phase === "done" && settled) {
                mp.bw = mp.tw; mp.bh = mp.th; mp.br = mp.tr; mp.bump = 0
                mp.cascadeClock = 1e6
                mp.playing = false
            }
        }
    }

    // how far open (0 closed … 1 open), from the body's height
    readonly property real openness: Math.max(0, Math.min(1, (bh - closedH - 12) / (openH - closedH - 12)))
    readonly property real closedness: Math.max(0, Math.min(1, 1 - (bh - closedH) / 22))

    function beat(i) {
        if (cascadeClock >= 1e5) return 1
        var sc = Math.max(0.3, Motion.pace("cascade"))
        var tt = (cascadeClock - i * 45 * sc) / (400 * sc)
        if (tt <= 0) return 0
        if (tt >= 1) return 1
        return cascadeEase.valueForProgress(tt)
    }

    // the page transition's geometry, as the island's carousel does it (rel < 0: the page leaving)
    function pageX(rel, w) {
        if (look === "fade" || look === "zoom") return 0
        if (look === "stack" && rel < 0) return Math.round(rel * w * 0.3)
        return Math.round(rel * w)
    }
    function pageScale(rel) {
        var d = Math.min(1, Math.abs(rel))
        if (look === "zoom") return rel < 0 ? 1.0 + 0.08 * d : 1.0 - 0.1 * d
        if (look === "stack") return rel < 0 ? 1.0 - 0.05 * d : 1.0
        return 1.0 - (look === "fade" ? 0.035 : 0.055) * d
    }
    function pageOpacity(rel) {
        var d = Math.min(1, Math.abs(rel))
        if (look === "stack") return rel < 0 ? Math.max(0, 1 - 1.5 * d) : 1
        if (look === "zoom") return Math.max(0, 1 - (rel < 0 ? 2.2 : 1.4) * d)
        if (look === "slide") return Math.max(0, 1 - 0.58 * d)
        return Math.max(0, 1 - 1.25 * d)
    }

    // ---- the stage ---------------------------------------------------------------------------
    Item {
        id: stage
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: footer.top
        anchors.margins: 1
        clip: true

        // the screen: a soft wallpaper-ish gradient in the theme's colors
        Rectangle {
            anchors.fill: parent
            radius: mp.radius - 1
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.darker(Backend.theme.raised || "#222228", 1.15) }
                GradientStop { position: 1.0; color: Backend.theme.surface || "#0b0b0d" }
            }
        }

        IslandShape {
            id: shape
            x: Math.round((stage.width - width) / 2)
            y: mp.notch ? 0 : 12
            bodyW: mp.bw
            bodyH: mp.bh
            cornerR: mp.br
            earS: mp.notch ? Math.min(10, mp.bh * 0.45) : 0
            attached: mp.notch
            showFill: true
            showOutline: true
            transformOrigin: Item.Top
            scale: 1 + mp.bump

            // closed: the time
            Text {
                anchors.centerIn: parent
                // hands over to the note rather than crossing it (two lines in one place read as a jumble)
                opacity: mp.closedness * Math.max(0, 1 - mp.noteT * 2.5)
                visible: opacity > 0.01
                text: mp.clock24 ? "16:30" : "4:30 PM"
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                color: Backend.theme.text || "#f5f5f7"
            }

            // a note: an app's mark and its first words, sliding in
            Row {
                x: shape.earS + 8 + (1 - mp.noteT) * 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 7
                opacity: mp.closedness * Math.max(0, (mp.noteT - 0.4) / 0.6)
                visible: opacity > 0.01
                Rectangle {
                    width: 16; height: 16; radius: 8
                    anchors.verticalCenter: parent.verticalCenter
                    color: Backend.theme.accent || "#0a84ff"
                    FluentIcon {
                        anchors.centerIn: parent
                        glyph: "bell"
                        iconSize: 9
                        iconColor: Backend.theme.onAccent || "#ffffff"
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Lunch at one?"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    color: Backend.theme.text || "#f5f5f7"
                }
            }

            // open: two pages, and the dots saying which
            Item {
                id: pages
                x: shape.earS + 16
                y: 12
                width: Math.max(0, mp.bw - 32)
                height: Math.max(0, mp.bh - 30)
                clip: true
                opacity: mp.openness
                visible: opacity > 0.01

                // Home
                Item {
                    readonly property real rel: 0 - mp.pg
                    width: mp.openW - 32
                    height: parent.height
                    x: mp.pageX(rel, width)
                    scale: mp.pageScale(rel)
                    opacity: mp.pageOpacity(rel)
                    z: 1 - Math.min(1, Math.abs(rel))
                    Column {
                        spacing: 5
                        Text {
                            opacity: mp.beat(0); transform: Translate { y: (1 - mp.beat(0)) * 8 }
                            text: "Good afternoon" + ((mp.s.UserName || "").length > 0 ? ", " + mp.s.UserName : "")
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                            color: Backend.theme.text2 || "#99f5f5f7"
                        }
                        Text {
                            opacity: mp.beat(1); transform: Translate { y: (1 - mp.beat(1)) * 8 }
                            text: mp.clock24 ? "16:30" : "4:30"
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 26
                            font.weight: Font.Light
                            font.features: { "tnum": 1 }
                            color: Backend.theme.text || "#f5f5f7"
                        }
                        Rectangle {
                            opacity: mp.beat(2); transform: Translate { y: (1 - mp.beat(2)) * 8 }
                            width: mp.openW - 32
                            height: 24
                            radius: 8
                            color: "#12ffffff"
                            Rectangle {
                                x: 8; anchors.verticalCenter: parent.verticalCenter
                                width: 8; height: 8; radius: 4
                                color: Backend.theme.accent || "#0a84ff"
                            }
                            Rectangle {
                                x: 24; anchors.verticalCenter: parent.verticalCenter
                                width: parent.width * 0.5; height: 4; radius: 2
                                color: "#26ffffff"
                            }
                        }
                    }
                }

                // Media
                Item {
                    readonly property real rel: 1 - mp.pg
                    width: mp.openW - 32
                    height: parent.height
                    x: mp.pageX(rel, width)
                    scale: mp.pageScale(rel)
                    opacity: mp.pageOpacity(rel)
                    visible: Math.abs(rel) < 0.999
                    z: mp.look === "stack" ? 2 - Math.min(1, Math.abs(rel)) : 1 - Math.min(1, Math.abs(rel))
                    Row {
                        y: 4
                        spacing: 10
                        Rectangle {
                            width: 50; height: 50; radius: 10
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: Backend.theme.accent || "#0a84ff" }
                                GradientStop { position: 1.0; color: Backend.theme.accent2 || Qt.darker(Backend.theme.accent || "#0a84ff", 1.8) }
                            }
                            FluentIcon {
                                anchors.centerIn: parent
                                glyph: "music"
                                iconSize: 18
                                iconColor: "#ccffffff"
                            }
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3
                            Text {
                                text: "Night Drive"
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: Backend.theme.text || "#f5f5f7"
                            }
                            Text {
                                text: "Paper Lanterns"
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: 10
                                color: Backend.theme.text2 || "#99f5f5f7"
                            }
                        }
                    }
                    Rectangle {
                        y: 64
                        width: parent.width
                        height: 4
                        radius: 2
                        color: "#26ffffff"
                        Rectangle {
                            width: parent.width * 0.38
                            height: parent.height
                            radius: 2
                            color: Backend.theme.accent || "#0a84ff"
                        }
                    }
                }
            }

            // page dots
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: mp.bh - 12
                spacing: 4
                opacity: mp.openness
                visible: opacity > 0.01
                Repeater {
                    model: 2
                    Rectangle {
                        // the dot of the page on screen grows as the page arrives
                        readonly property real lit: 1 - Math.min(1, Math.abs(index - mp.pg))
                        width: 4 + 10 * lit
                        height: 4
                        radius: 2
                        color: lit > 0.5 ? (Backend.theme.accent || "#0a84ff") : "#40ffffff"
                    }
                }
            }
        }

        // how far along the play is
        Rectangle {
            anchors.bottom: parent.bottom
            height: 2
            width: parent.width * Math.min(1, mp.t / Math.max(1, mp.endT))
            color: Backend.theme.accent || "#0a84ff"
            opacity: mp.playing ? 0.55 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.normal } }
        }
    }

    // ---- what's playing, and Replay -----------------------------------------------------------
    Rectangle {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 1
        height: 42
        color: "transparent"

        Rectangle {
            anchors.top: parent.top
            width: parent.width
            height: 1
            color: Backend.theme.hairline || "#18ffffff"
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 8
            spacing: 10

            Rectangle {
                width: 6; height: 6; radius: 3
                color: mp.playing ? (Backend.theme.accent || "#0a84ff") : (Backend.theme.text3 || "#66f5f5f7")
                Behavior on color { ColorAnimation { duration: Motion.fast } }
            }

            Text {
                id: phaseText
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: {
                    if (!Motion.on) return "Animations are off: each step just appears."
                    switch (mp.phase) {
                    case "note": return "A note arrives"
                    case "open": return "The island opens"
                    case "page": return "The next page · " + ({ "slide": "Slide", "fade": "Fade", "stack": "Stack", "zoom": "Zoom" })[mp.look]
                    case "close": return "The island closes"
                    case "done": return "That's how it moves now"
                    }
                    return "Watch the island"
                }
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Backend.theme.text2 || "#99f5f5f7"
            }

            PillButton {
                glyph: "refresh"
                text: "Replay"
                pillHeight: 28
                onClicked: mp.replay()
            }
        }
    }
}
