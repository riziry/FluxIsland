import QtQuick
import QtQuick.Shapes

// The island's silhouette: a floating pill / rounded box, or a notch hanging from the screen's top
// edge with concave "ears" (shoulders). `att` blends the two (0 floating … 1 notch) so switching
// style morphs instead of jumping: over the first half the top corners square off as the island
// rises to the edge, over the second half the shoulders grow out of those square corners. At any
// moment only one of the two top radii is non-zero, so one path describes every step.
Item {
    id: root
    property real bodyW: 128
    property real bodyH: 34
    property real cornerR: 17
    property real earS: 0
    property bool attached: false
    property real att: attached ? 1.0 : 0.0
    property bool showFill: true
    property bool showOutline: true

    property color fillStart: Backend.theme.fillStart || "#000000"
    property color fillEnd: Backend.theme.fillEnd || "#000000"
    property color outlineStart: Backend.theme.outlineStart || "#22ffffff"
    property color outlineEnd: Backend.theme.outlineEnd || "#22ffffff"
    property real outlineWidth: Backend.theme.outlineWidth !== undefined ? Backend.theme.outlineWidth : 1.0
    property int outlineMode: Backend.theme.outlineMode !== undefined ? Backend.theme.outlineMode : 1

    Behavior on fillStart { ColorAnimation { duration: Motion.ms(420); easing.type: Motion.move } }
    Behavior on fillEnd { ColorAnimation { duration: Motion.ms(500); easing.type: Motion.move } }
    Behavior on outlineStart { ColorAnimation { duration: Motion.ms(420); easing.type: Motion.move } }
    Behavior on outlineEnd { ColorAnimation { duration: Motion.ms(500); easing.type: Motion.move } }

    width: bodyW + earS * 2
    height: bodyH

    // ---- blended geometry ----------------------------------------------------------------------
    readonly property real attC: Math.max(0, Math.min(1, att))
    // the shoulders, grown in over the second half
    readonly property real ear: earS * Math.max(0, Math.min(1, attC * 2 - 1))
    // bottom corners: a pill's are at most half the height; a notch's may reach up to the shoulders
    readonly property real safeR: Math.max(0, Math.min(cornerR, bodyW * 0.5,
        (1 - attC) * bodyH * 0.5 + attC * Math.max(0, bodyH - ear)))
    // top corners: round on a pill, squared off over the first half
    readonly property real topR: safeR * Math.max(0, Math.min(1, 1 - attC * 2))
    // body edges (the ears live outside them)
    readonly property real bl: earS
    readonly property real br: width - earS

    readonly property real pad: Math.max(0.5, outlineWidth * 0.5)
    readonly property real sIn: Math.max(0, safeR - pad)
    readonly property real tIn: Math.max(0, topR - pad)
    // the outline's top sits on the screen edge once attached
    readonly property real y0: pad * (1 - attC)
    readonly property real earX: ear > 0.05 ? ear + pad : 0
    readonly property bool strokeOn: showOutline && outlineMode !== 0
    // A floating island's outline is one closed loop, top edge included. Drawn as two strokes (the
    // sides, plus the top edge on its own), the see-through ends overlapped where they met and showed
    // as bright knots at both ends of the top edge, so the top looked like an extra line laid on the
    // island. The top edge only gets a stroke of its own while the island attaches, so it can fade.
    readonly property bool loopClosed: attC <= 0.0005

    function rr(v) { return Math.max(0.01, v) }   // PathArc dislikes a zero radius

    // The silhouette edge to edge (no inset): the fill and the top sheen share it.
    component BodyPath: ShapePath {
        strokeWidth: -1
        strokeColor: "transparent"
        startX: root.bl - root.ear + root.topR
        startY: 0
        PathLine { x: root.br + root.ear - root.topR; y: 0 }
        // right shoulder (concave), then right top corner (convex): one of them is zero-sized
        PathArc {
            x: root.br - root.topR; y: root.ear
            radiusX: root.rr(root.ear); radiusY: root.rr(root.ear)
            direction: PathArc.Counterclockwise
        }
        PathArc {
            x: root.br; y: root.ear + root.topR
            radiusX: root.rr(root.topR); radiusY: root.rr(root.topR)
            direction: PathArc.Clockwise
        }
        PathLine { x: root.br; y: root.height - root.safeR }
        PathArc {
            x: root.br - root.safeR; y: root.height
            radiusX: root.rr(root.safeR); radiusY: root.rr(root.safeR)
            direction: PathArc.Clockwise
        }
        PathLine { x: root.bl + root.safeR; y: root.height }
        PathArc {
            x: root.bl; y: root.height - root.safeR
            radiusX: root.rr(root.safeR); radiusY: root.rr(root.safeR)
            direction: PathArc.Clockwise
        }
        PathLine { x: root.bl; y: root.ear + root.topR }
        PathArc {
            x: root.bl + root.topR; y: root.ear
            radiusX: root.rr(root.topR); radiusY: root.rr(root.topR)
            direction: PathArc.Clockwise
        }
        PathArc {
            x: root.bl - root.ear + root.topR; y: 0
            radiusX: root.rr(root.ear); radiusY: root.rr(root.ear)
            direction: PathArc.Counterclockwise
        }
    }

    // the top sheen (fill layer only): strength 0..1 from the window, depth in px
    property real sheen: 1.0
    readonly property real sheenDepth: Math.max(3, Math.min(8, bodyH * 0.16))
    readonly property real sheenAlpha: showFill ? 0.075 * Math.max(0, Math.min(1, sheen)) * Math.max(0, 1 - attC * 2) : 0

    property real shineProgress: 0
    property bool shineActive: false
    // the band: its half-width, where its middle is (it starts and ends fully off the shape) and how
    // bright it is there
    readonly property real shineHalf: Math.max(46, width * 0.17)
    readonly property real shineX: -shineHalf + shineProgress * (width + shineHalf * 2)
    readonly property real shinePeak: 0.85 * (0.35 + 0.65 * Math.sin(Math.PI * Math.max(0, Math.min(1, shineProgress))))

    // The secret's light show (island/LightShow.qml through IslandWindow): the rim lit in the rig's
    // color, with a brighter spot running round it. `rim` is how lit it is (0 = not drawn at all),
    // `rimAngle` is where the spot is.
    property real rim: 0
    property color rimColor: "white"
    property real rimAngle: 0
    function rimStop(k) {
        return Qt.rgba(rimColor.r, rimColor.g, rimColor.b, Math.max(0, Math.min(1, rim * k)))
    }

    // the light running along the border as the island opens (the `shine` moment)
    function triggerShine() {
        if (!Motion.enabled("shine")) return
        shineAnim.restart()
    }

    SequentialAnimation {
        id: shineAnim
        ScriptAction { script: { root.shineProgress = 0; root.shineActive = true } }
        NumberAnimation {
            target: root
            property: "shineProgress"
            from: 0
            to: 1
            duration: Motion.dur("shine", 760, 240)
            easing: Motion.curve("shine", Easing.InOutSine)
        }
        ScriptAction { script: root.shineActive = false }
    }

    // Sides, shoulders and bottom, inset by half the stroke. Floating, it runs on along the top edge
    // back to where it started (see `loopClosed`); while the island attaches it is open along the top,
    // and the top edge has its own stroke below, which fades out. Flat ends: round ones would overlap
    // that stroke and draw twice. The shine sweep follows this path too, so it crosses the top.
    component OutlinePath: ShapePath {
        fillColor: "transparent"
        capStyle: ShapePath.FlatCap
        joinStyle: ShapePath.RoundJoin
        startX: root.br - root.pad + root.earX - root.tIn
        startY: root.y0
        PathArc {
            x: root.br - root.pad - root.tIn; y: root.y0 + root.ear
            radiusX: root.rr(root.earX); radiusY: root.rr(root.ear)
            direction: PathArc.Counterclockwise
        }
        PathArc {
            x: root.br - root.pad; y: root.y0 + root.ear + root.tIn
            radiusX: root.rr(root.tIn); radiusY: root.rr(root.tIn)
            direction: PathArc.Clockwise
        }
        PathLine { x: root.br - root.pad; y: root.height - root.pad - root.sIn }
        PathArc {
            x: root.br - root.pad - root.sIn; y: root.height - root.pad
            radiusX: root.rr(root.sIn); radiusY: root.rr(root.sIn)
            direction: PathArc.Clockwise
        }
        PathLine { x: root.bl + root.pad + root.sIn; y: root.height - root.pad }
        PathArc {
            x: root.bl + root.pad; y: root.height - root.pad - root.sIn
            radiusX: root.rr(root.sIn); radiusY: root.rr(root.sIn)
            direction: PathArc.Clockwise
        }
        PathLine { x: root.bl + root.pad; y: root.y0 + root.ear + root.tIn }
        PathArc {
            x: root.bl + root.pad + root.tIn; y: root.y0 + root.ear
            radiusX: root.rr(root.tIn); radiusY: root.rr(root.tIn)
            direction: PathArc.Clockwise
        }
        PathArc {
            x: root.bl + root.pad - root.earX + root.tIn; y: root.y0
            radiusX: root.rr(root.earX); radiusY: root.rr(root.ear)
            direction: PathArc.Counterclockwise
        }
        // the top edge, closing the loop (zero length, so nothing, while the island attaches)
        PathLine {
            x: root.loopClosed ? root.br - root.pad + root.earX - root.tIn : root.bl + root.pad - root.earX + root.tIn
            y: root.y0
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        visible: root.showFill

        // 1. Fill: pill, rounded box or notch, and every step between
        BodyPath {
            fillGradient: LinearGradient {
                x1: 0
                y1: root.height * 0.25
                x2: root.width
                y2: root.height * 0.75
                GradientStop { position: 0.0; color: root.showFill ? root.fillStart : "transparent" }
                GradientStop { position: 1.0; color: root.showFill ? root.fillEnd : "transparent" }
            }
        }

        // 1b. Glass sheen: light caught by the top of the body, fading down over a few px. It is the
        // silhouette's own shape, so it follows the round corners and every morph; the old 1 px rim
        // (a straight strip in IslandWindow) stopped short of the corners and read as an extra line
        // laid on top. A notch has none: its top is the screen edge.
        BodyPath {
            fillGradient: LinearGradient {
                x1: 0; y1: 0
                x2: 0; y2: root.sheenDepth
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, root.sheenAlpha) }
                GradientStop { position: 0.4; color: Qt.rgba(1, 1, 1, root.sheenAlpha * 0.4) }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0) }
            }
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        visible: root.showOutline

        // 2. Crisp inside outline
        OutlinePath {
            strokeWidth: root.strokeOn ? root.outlineWidth : -1
            strokeGradient: LinearGradient {
                x1: 0
                y1: root.height * 0.2
                x2: root.width
                y2: root.height * 0.8
                GradientStop { position: 0.0; color: root.strokeOn ? root.outlineStart : "transparent" }
                GradientStop { position: 1.0; color: root.strokeOn ? root.outlineEnd : "transparent" }
            }
        }

        // 3. Specular shine sweep along the outline: a band of light crossing left to right. The band
        // moves (its gradient's ends travel with it) instead of its stops being squeezed against the
        // shape's edges: clamped stops had piled up on the right side, which flared and then snapped
        // off, and the old diagonal gradient left the light hanging in the bottom-right corner. It is
        // dimmer at both ends of its run, so the sides glint instead of flashing.
        OutlinePath {
            strokeWidth: (root.showOutline && root.shineActive) ? 1.6 : -1
            strokeGradient: LinearGradient {
                x1: root.shineX - root.shineHalf
                y1: 0
                x2: root.shineX + root.shineHalf
                y2: 0
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, root.shinePeak) }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }

        // 4. The light show's rim: lit all round, brightest where the running spot is (no stroke at
        // all outside a show)
        OutlinePath {
            strokeWidth: (root.showOutline && root.rim > 0.01) ? 2.0 : -1
            strokeGradient: ConicalGradient {
                centerX: root.width * 0.5
                centerY: root.height * 0.5
                angle: root.rimAngle
                GradientStop { position: 0.0; color: root.rimStop(1.0) }
                GradientStop { position: 0.12; color: root.rimStop(0.45) }
                GradientStop { position: 0.5; color: root.rimStop(0.32) }
                GradientStop { position: 0.88; color: root.rimStop(0.45) }
                GradientStop { position: 1.0; color: root.rimStop(1.0) }
            }
        }
    }

    // The outline's top edge while the island attaches, fading out as it rises (a notch has none: the
    // screen edge is its top). At rest, a floating island's top edge is part of the loop above.
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        opacity: Math.max(0, Math.min(1, 1 - root.attC * 2))
        visible: root.strokeOn && !root.loopClosed && opacity > 0.01
        ShapePath {
            strokeWidth: root.outlineWidth
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap
            strokeGradient: LinearGradient {
                x1: 0
                y1: root.height * 0.2
                x2: root.width
                y2: root.height * 0.8
                GradientStop { position: 0.0; color: root.outlineStart }
                GradientStop { position: 1.0; color: root.outlineEnd }
            }
            startX: root.bl + root.pad + root.tIn
            startY: root.y0
            PathLine { x: root.br - root.pad - root.tIn; y: root.y0 }
        }
    }
}
