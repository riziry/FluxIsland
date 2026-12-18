import QtQuick
import QtQuick.Shapes
import "../components"

// The secret's light show (the `lightshow` moment; 7 taps on the logo in Settings, or
// `--ipc party`), run like a real rig: seven beams on dimmers hang from under the island, in one
// or two stage colors at a time, and the show goes through cues:
//
//   0.0 s  warm-up   the lamps strike up one after another, stuttering before they settle
//   0.9 s  sweep     warm white: a fan, then a wave, the dimmers chasing across the rig
//   3.5 s  storm     a dark blue wash, lights stuttering in the wind, lightning out of the island
//   6.1 s  drop      cool white and the theme's accent, strobe hits on the beat
//   8.0 s  finale    the beams meet on one spot: one big flash, the confetti cannon
//   8.8 s  blackout  down, one last stutter, out
//
// The beat is the song's own while one plays (its kick, from the visualizer, which Rust keeps
// listening during a show), else a beat of its own. The island's rim (a light running round it)
// and its halo follow the rig: IslandWindow binds `rim`, `rimColor`, `rimAngle`, `glow`, `glowColor`.
//
// Flashes are kept safe for people sensitive to them: a flash of the whole rig (a strobe hit, a
// lightning stroke, the finale) happens at most three times in any second (`canFlash`). Only a
// single beam's dimmer flickers faster, and only part of the way.
//
// Built only for a show (IslandWindow's Loader names this file) and let go when it's over. One
// animation (`clock`) drives it; everything else is worked out from the time. Its length as
// designed (10 s) is Rust's LIGHT_SHOW_MS: keep them in step.
Item {
    id: show

    // where the beams hang from: the middle of the island's bottom edge, and how wide it is
    property real originX: width * 0.5
    property real originY: 40
    property real islandW: 200

    // ---- for the island ----
    readonly property bool whiteOut: strikeK > 0.3 || finaleK > 0.3 || hitK > 0.6
    readonly property real rim: Math.min(1, fade * (0.25 + 0.75 * master) + 0.9 * strikeK + finaleK)
    readonly property color rimColor: whiteOut ? "#ffffff" : sceneColor
    readonly property real rimAngle: d * 0.3
    readonly property real glow: Math.min(1, fade * (0.2 + 0.8 * master) + strikeK + finaleK)
    readonly property color glowColor: whiteOut ? "#e8eeff" : sceneColor
    // the confetti cannon's colors: white, warm, gold, silver and the accent
    readonly property var confettiColors: ["#ffffff", "#ffe0b0", "#ffd27a", "#cfd8e6", accent]

    signal beat(int n)
    signal strike()
    // the beams have met: the host fires the confetti
    signal finale()
    signal finished()

    // ---- time ----
    // `t` is real time (ms) into the show; the cues are written in `d`, the time as designed (the
    // speed setting and the moment's pace stretch the show, not the song's beat or the flashes)
    readonly property real pace: Math.max(0.05, Motion.pace("lightshow"))
    readonly property int showMs: Math.max(1, Motion.dur("lightshow", 10000))
    property real t: 0
    readonly property real d: t / pace
    // 0 warm-up · 1 sweep · 2 storm · 3 drop · 4 finale · 5 blackout
    readonly property int cue: d < 900 ? 0 : d < 3500 ? 1 : d < 6100 ? 2 : d < 8000 ? 3 : d < 8800 ? 4 : 5

    function start() {
        beatN = 0
        strikeN = 0
        lastBeatT = -100000
        hitT = -100000
        strikeT = -100000
        flashes = []
        prevE = 0
        avgE = 0
        nextStrike = 0
        finaleDone = false
        finaleT = -100000
        clock.restart()
    }

    NumberAnimation {
        id: clock
        target: show
        property: "t"
        from: 0
        to: show.showMs
        duration: show.showMs
        easing.type: Easing.Linear
        onFinished: show.finished()
    }

    // ---- flashes: at most three of the whole rig in any second ----
    property var flashes: []
    function canFlash(n) {
        var now = t
        var kept = flashes.filter(function(f) { return f > now - 1000 })
        flashes = kept
        return kept.length + n <= 3
    }
    function noteFlash(at) {
        var f = flashes.slice()
        f.push(at)
        flashes = f
    }

    // ---- the beat ----
    property int beatN: 0
    property real lastBeatT: -100000
    // the lift a beat gives the sweep, fading over about a fifth of a second
    readonly property real env: Math.exp(-Math.max(0, t - lastBeatT) / 190)
    readonly property bool music: (Backend.media.playing || false) && (Backend.vizLive || false)
    readonly property var levels: Backend.vizLevels || []
    property real prevE: 0
    property real avgE: 0
    // closest two beats may be (real ms)
    readonly property real minGap: 340

    function hit() {
        lastBeatT = t
        beatN += 1
        // the drop: a strobe hit on the beat (not on top of the last lightning's strokes)
        if (cue === 3 && t - strikeT > 400 && canFlash(1)) {
            hitT = t
            noteFlash(t)
        }
        beat(beatN)
    }

    // the strobe: full for 45 ms, then down fast
    property real hitT: -100000
    readonly property real hitK: {
        var s = t - hitT
        return s < 0 ? 0 : (s < 45 ? 1 : Math.exp(-(s - 45) / 80))
    }

    // ---- the storm ----
    // lightning as designed (ms), each a stroke, a dip and a second, weaker stroke. 1.15 s apart, so
    // each fits the flash limit at the usual speed; at a quicker one a strike waits its turn, and
    // one that can't fit before the storm ends is left out.
    readonly property var strikeAt: [3650, 4800, 5950]
    property int nextStrike: 0
    property int strikeN: 0
    property real strikeT: -100000
    readonly property real strikeK: {
        var s = t - strikeT
        if (s < 0) return 0
        if (s < 55) return 1
        if (s < 130) return 0.18
        if (s < 185) return 0.75
        return 0.75 * Math.exp(-(s - 185) / 170)
    }
    property var boltPaths: []
    // A strike now, if this second has room for its two strokes (false: not yet).
    function lightning() {
        if (!canFlash(2))
            return false
        noteFlash(t)
        noteFlash(t + 130)
        makeBolt()
        strikeT = t
        strikeN += 1
        strike()
        return true
    }
    // a jagged bolt from under the island down to the "ground", with a branch or two
    function makeBolt() {
        var paths = []
        var x = (Math.random() - 0.5) * islandW * 0.5
        var endY = reach * (0.7 + Math.random() * 0.25)
        var drift = (Math.random() - 0.5) * 300
        var steps = 13
        var main = []
        for (var k = 0; k <= steps; ++k) {
            var f = k / steps
            var jx = (k > 0 && k < steps) ? (Math.random() - 0.5) * 40 : 0
            main.push(Qt.point(x + drift * f + jx, -4 + (endY + 4) * f + (k > 0 ? (Math.random() - 0.5) * 10 : 0)))
        }
        paths.push(main)
        var branches = 1 + Math.floor(Math.random() * 2)
        for (var b = 0; b < branches; ++b) {
            var p = main[2 + Math.floor(Math.random() * 6)]
            var dir = Math.random() < 0.5 ? -1 : 1
            var br = [p]
            var bx = p.x
            var by = p.y
            var n = 3 + Math.floor(Math.random() * 3)
            for (var j = 0; j < n; ++j) {
                bx += dir * (12 + Math.random() * 20)
                by += 14 + Math.random() * 22
                br.push(Qt.point(bx, by))
            }
            paths.push(br)
        }
        boltPaths = paths
    }

    // ---- the finale ----
    property bool finaleDone: false
    property real finaleT: -100000
    // its one flash: up in 60 ms, then gone
    readonly property real finaleK: {
        var s = t - finaleT
        return s < 0 ? 0 : (s < 60 ? s / 60 : Math.exp(-(s - 60) / 240))
    }

    onTChanged: {
        if (!clock.running)
            return
        // no song (or a quiet bit of one, or the storm, which keeps its own time): a beat of its own,
        // quicker in the drop
        if (cue !== 2 && d < 8000) {
            var every = music ? 900 * pace : (cue === 3 ? Math.max(minGap + 10, 360 * pace) : Math.max(minGap + 10, 500 * pace))
            if (t - lastBeatT >= every)
                hit()
        }
        if (nextStrike < strikeAt.length && d >= strikeAt[nextStrike]) {
            if (d >= 6000)
                nextStrike = strikeAt.length   // the storm is over
            else if (lightning())
                nextStrike += 1
        }
        // (a moment later if the strobe has just used up this second's flashes)
        if (!finaleDone && d >= 8500 && canFlash(1)) {
            finaleDone = true
            finaleT = t
            noteFlash(t)
            finale()
        }
    }
    // the visualizer's bars: [presence, bass, kick, low mids, air] (src/services/visualizer.rs BAR_ORDER)
    onLevelsChanged: {
        if (!music || !clock.running || levels.length < 3 || cue === 2 || d >= 8000)
            return
        var e = 0.65 * (levels[2] || 0) + 0.35 * (levels[1] || 0)
        var rise = e - prevE
        prevE = e
        avgE += (e - avgE) * 0.12
        // a kick: up on the last frame and above the song's usual level
        if (e > 0.3 && rise > 0.07 && e > avgE * 1.2 && t - lastBeatT >= minGap)
            hit()
    }

    // ---- the rig ----
    // the style's strength: brighter or dimmer
    readonly property real strength: Math.max(0.2, Math.min(3, Motion.strength("lightshow")))
    readonly property int beams: 7
    readonly property real spacing: Math.min(30, Math.max(8, islandW * 0.72 / (beams - 1)))
    // how far down they reach (they fade out before the window's edge), and where they meet
    readonly property real reach: Math.max(120, Math.min(470, height - originY - 24))
    readonly property real focusY: reach * 0.6

    // stage colors: warm white, cool white, the storm's blue, the theme's accent
    readonly property color warm: "#ffdcaa"
    readonly property color cool: "#dde8ff"
    readonly property color stormBlue: "#4f7dff"
    readonly property color accent: Backend.theme.accent || "#5a8cff"
    readonly property color sceneColor: cue === 2 ? stormBlue : (cue === 3 ? cool : (cue === 4 ? "#ffffff" : warm))
    function beamColor(i) {
        if (cue === 3)
            return i % 2 ? accent : cool
        return sceneColor
    }

    // the whole show lights up and goes out
    readonly property real fade: smooth(d / 250) * (1 - smooth((d - 9600) / 400))
    // how lit the rig is overall (the middle beam's dimmer): the rim and the halo follow it
    readonly property real master: level(3, 0)

    function smooth(x) {
        x = Math.max(0, Math.min(1, x))
        return x * x * (3 - 2 * x)
    }
    function mix(a, b, k) {
        return a + (b - a) * k
    }
    // a value that wanders 0..1, a new one every unit of `x`, different for each beam
    function noise(i, x) {
        var n = Math.floor(x)
        var h = function(v) { var s = Math.sin(v * 12.9898 + i * 78.233) * 43758.5453; return s - Math.floor(s) }
        return mix(h(n), h(n + 1), smooth(x - n))
    }

    // the order the lamps strike up in: from the middle out
    readonly property var strikeOrder: [6, 4, 2, 0, 1, 3, 5]
    // Beam i's dimmer (0..1).
    function level(i, u) {
        var lv
        if (d < 900) {
            // a lamp striking up: a stutter, then on
            var s = d - (60 + strikeOrder[i] * 95)
            if (s < 0)
                return 0
            var steps = [0.85, 0.25, 0.65, 0.3, 0.95]
            var k = Math.floor(s / 45)
            lv = 0.8 * (k < steps.length ? steps[k] : 1.0)
        } else if (d < 3500) {
            // a soft chase across the rig, a lift on each beat, the dimmers' own flicker
            lv = 0.5 + 0.22 * (0.5 + 0.5 * Math.sin(2 * Math.PI * d / 1000 - u * 2.4)) + 0.28 * env - 0.1 * noise(i, d / 85)
        } else if (d < 6100) {
            // the storm: dim and blue, stuttering in the wind, lit up by the lightning
            var n = noise(i, d / 110)
            lv = 0.22 + 0.12 * n - (n < 0.2 ? 0.14 : 0) + 0.8 * strikeK
        } else if (d < 8000) {
            // the drop: low between the strobe hits
            lv = 0.2 + 0.8 * hitK - 0.06 * noise(i, d / 70)
        } else if (d < 8800) {
            lv = 0.6 + 0.4 * smooth((d - 8000) / 500) + finaleK
        } else {
            // blackout: down, one last stutter, out
            var o = d - 8800
            lv = o < 500 ? 0.85 - 0.3 * smooth(o / 500)
                : (o < 560 ? 0.12 : (o < 640 ? 0.5 : 0.5 * (1 - smooth((o - 640) / 260))))
        }
        return Math.max(0, Math.min(1, lv))
    }

    // Where each beam points: cue by cue, each move blending into the next. Degrees, clockwise, so
    // a positive angle points the beam to the left; `u` is -1 for the leftmost beam … 1 the rightmost.
    readonly property var moves: [
        { from: 0, move: "down" }, { from: 900, move: "fan" }, { from: 2200, move: "wave" },
        { from: 3500, move: "sway" }, { from: 6100, move: "scissors" }, { from: 7050, move: "sweep" },
        { from: 8000, move: "meet" }
    ]
    function move(name, i, u, d, ox) {
        var w = 2 * Math.PI
        switch (name) {
        case "down": return -u * 8
        case "fan": return -u * (8 + 30 * (0.5 - 0.5 * Math.cos(w * (d - 900) / 1300)))
        case "wave": return 26 * Math.sin(w * (d - 2200) / 1300 - u * 1.6)
        case "sway": return 12 * Math.sin(w * (d - 3500) / 1700) - u * 16 + 6 * (noise(i, d / 240) - 0.5)
        case "scissors": return (i % 2 ? -1 : 1) * 32 * Math.sin(w * (d - 6100) / 950) - u * 6
        case "sweep": return 36 * Math.sin(w * (d - 7050) / 950) - u * 12
        default: return Math.atan2(ox, focusY) * 180 / Math.PI
        }
    }
    function angleAt(i, d, ox) {
        var u = beams > 1 ? i / (beams - 1) * 2 - 1 : 0
        var k = moves.length - 1
        while (k > 0 && d < moves[k].from)
            k--
        var a = move(moves[k].move, i, u, d, ox)
        var into = d - moves[k].from
        if (k > 0 && into < 350)
            a = mix(move(moves[k - 1].move, i, u, d, ox), a, smooth(into / 350))
        return a
    }

    // One cone of a beam: narrow at the island, wide and gone at the far end. A beam is three of
    // them, wide and faint to narrow and bright, for a soft edge without a blur.
    component Cone: ShapePath {
        id: cone
        property real w: 100
        property real top: 6
        property real a: 0.2
        property real len: 400
        property real mid: 90
        property color c: "white"
        readonly property real a1: Math.max(0, Math.min(1, a))
        strokeWidth: -1
        strokeColor: "transparent"
        fillGradient: LinearGradient {
            x1: 0; y1: 0
            x2: 0; y2: cone.len
            GradientStop { position: 0.0; color: Qt.rgba(cone.c.r, cone.c.g, cone.c.b, cone.a1) }
            GradientStop { position: 0.35; color: Qt.rgba(cone.c.r, cone.c.g, cone.c.b, cone.a1 * 0.5) }
            GradientStop { position: 0.75; color: Qt.rgba(cone.c.r, cone.c.g, cone.c.b, cone.a1 * 0.12) }
            GradientStop { position: 1.0; color: Qt.rgba(cone.c.r, cone.c.g, cone.c.b, 0) }
        }
        startX: cone.mid - cone.top / 2
        startY: 0
        PathLine { x: cone.mid + cone.top / 2; y: 0 }
        PathLine { x: cone.mid + cone.w / 2; y: cone.len }
        PathLine { x: cone.mid - cone.w / 2; y: cone.len }
        PathLine { x: cone.mid - cone.top / 2; y: 0 }
    }

    // the storm's wash: the sky over the desktop goes dark blue
    Rectangle {
        anchors.fill: parent
        readonly property real k: show.smooth((show.d - 3500) / 300) * (1 - show.smooth((show.d - 5900) / 300))
        visible: opacity > 0.01
        opacity: k * show.fade * Math.min(1, show.strength)
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0.12, 0.2, 0.55, 0.28) }
            GradientStop { position: 0.35; color: Qt.rgba(0.08, 0.14, 0.4, 0.12) }
            GradientStop { position: 0.7; color: Qt.rgba(0.05, 0.08, 0.25, 0) }
        }
    }

    // the cloud lit from inside by the lightning
    Shape {
        id: sky
        readonly property real r: 380
        x: show.originX - r
        y: show.originY - 10 - r
        width: r * 2
        height: r * 2
        visible: opacity > 0.01
        opacity: show.strikeK * Math.min(1, 0.8 * show.strength)
        preferredRendererType: Shape.CurveRenderer
        transform: Scale { origin.x: sky.r; origin.y: sky.r; yScale: 0.7 }
        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: sky.r; centerY: sky.r; centerRadius: sky.r
                focalX: sky.r; focalY: sky.r
                GradientStop { position: 0.0; color: Qt.rgba(0.85, 0.9, 1, 0.42) }
                GradientStop { position: 0.15; color: Qt.rgba(0.8, 0.86, 1, 0.3) }
                GradientStop { position: 0.35; color: Qt.rgba(0.7, 0.78, 1, 0.13) }
                GradientStop { position: 0.6; color: Qt.rgba(0.6, 0.7, 1, 0.04) }
                GradientStop { position: 1.0; color: Qt.rgba(0.6, 0.7, 1, 0) }
            }
            PathAngleArc {
                centerX: sky.r; centerY: sky.r
                radiusX: sky.r; radiusY: sky.r
                startAngle: 0; sweepAngle: 360
            }
        }
    }

    // the beams
    Repeater {
        model: show.beams
        delegate: Item {
            id: beam
            required property int index
            readonly property real u: show.beams > 1 ? index / (show.beams - 1) * 2 - 1 : 0
            readonly property real ox: u * show.spacing * (show.beams - 1) * 0.5
            readonly property color col: show.beamColor(index)
            x: show.originX + ox
            // the foot tucked under the island's edge
            y: show.originY - 8
            width: 0
            height: 0
            transformOrigin: Item.TopLeft
            rotation: show.angleAt(index, show.d, ox)
            opacity: show.fade * show.level(index, u)
            visible: opacity > 0.01

            Shape {
                x: -90
                width: 180
                height: show.reach
                preferredRendererType: Shape.CurveRenderer

                Cone { w: 180; top: 12; a: 0.13 * show.strength; len: show.reach; c: beam.col }
                Cone { w: 96; top: 7; a: 0.22 * show.strength; len: show.reach; c: beam.col }
                Cone { w: 30; top: 3; a: 0.5 * show.strength; len: show.reach; c: Qt.lighter(beam.col, 1.15) }
            }
        }
    }

    // the lightning bolt: a wide blue glow, a pale stroke, a white core
    Shape {
        x: show.originX
        y: show.originY
        visible: opacity > 0.01 && show.boltPaths.length > 0
        opacity: Math.min(1, show.strikeK * 1.15)
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 9
            strokeColor: Qt.rgba(0.45, 0.6, 1, 0.22)
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathMultiline { paths: show.boltPaths }
        }
        ShapePath {
            strokeWidth: 3.5
            strokeColor: Qt.rgba(0.78, 0.86, 1, 0.6)
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathMultiline { paths: show.boltPaths }
        }
        ShapePath {
            strokeWidth: 1.5
            strokeColor: "white"
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathMultiline { paths: show.boltPaths }
        }
    }

    // the finale's flash where the beams meet
    Shape {
        id: flash
        readonly property real r: 170
        x: show.originX - r
        y: show.originY + show.focusY - r
        width: r * 2
        height: r * 2
        visible: opacity > 0.01
        opacity: show.finaleK * Math.min(1, 0.7 * show.strength)
        preferredRendererType: Shape.CurveRenderer
        transform: Scale { origin.x: flash.r; origin.y: flash.r; yScale: 0.55 }
        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: flash.r; centerY: flash.r; centerRadius: flash.r
                focalX: flash.r; focalY: flash.r
                // a bell-shaped falloff (a few stops, or the rings between them show)
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.7) }
                GradientStop { position: 0.12; color: Qt.rgba(1, 1, 1, 0.56) }
                GradientStop { position: 0.28; color: Qt.rgba(1, 1, 1, 0.3) }
                GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.11) }
                GradientStop { position: 0.75; color: Qt.rgba(1, 1, 1, 0.03) }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0) }
            }
            PathAngleArc {
                centerX: flash.r; centerY: flash.r
                radiusX: flash.r; radiusY: flash.r
                startAngle: 0; sweepAngle: 360
            }
        }
    }

    // a mirror ball's glints in the drop: white, a few on each beat
    Repeater {
        model: 14
        delegate: Item {
            id: glint
            required property int index
            property real px: 0
            property real py: 0
            property real lastT: -100000
            readonly property real tw: Math.exp(-Math.max(0, show.t - lastT) / 260)
            Component.onCompleted: {
                // a place of its own, beside and below the island, never on it
                var side = index % 2 ? 1 : -1
                px = side * (40 + Math.random() * 290)
                py = 18 + Math.random() * 250
            }
            Connections {
                target: show
                function onBeat(n) {
                    if (show.cue >= 3 && Math.random() < 0.35)
                        glint.lastT = show.t
                }
            }
            x: show.originX + px
            y: show.originY + py
            opacity: show.fade * tw
            visible: opacity > 0.02
            scale: 0.5 + 0.6 * tw
            rotation: 45 * (1 - tw)

            Rectangle { x: -0.7; y: -6; width: 1.4; height: 12; radius: 0.7; color: "#f4f7ff" }
            Rectangle { x: -6; y: -0.7; width: 12; height: 1.4; radius: 0.7; color: "#f4f7ff" }
            Rectangle { x: -1.5; y: -1.5; width: 3; height: 3; radius: 1.5; color: "white" }
        }
    }
}
