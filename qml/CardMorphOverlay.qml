import QtQuick
import QtQuick.Window
import QtQuick.Effects
import "components"

// Carries a floating card between the island, its window and its edge tab ("container transform"):
// the To-do list (all four trips) and the AI chat (tuck / untuck).
//
// Moving a native window frame by frame judders (the compositor moves the window and Qt redraws its
// content out of step), so the card never travels as a window. It travels inside this see-through,
// click-through surface instead, spring-driven like the island itself, and hands over to the real
// window / tab / island at identical pixels.
//
// The surface stays parked as an invisible 1×1 window between hand-offs. For a hand-off it is
// resized to just the area the card crosses; it is never "shown" fresh, which could flash a frame.
//
//   out:    island body ──► floating window   (title, then the list, fade in on the way)
//   in:     floating window ──► island pill    (content fades first; the island gulps it)
//   tuck:   floating window ──► edge tab       (may carry the speed of a fling)
//   untuck: edge tab ──► floating window
//
// The To-do card is rebuilt live in flight (it is light). The AI chat is not (a whole thread of
// Markdown): it rides as a picture of its window's content, taken just before the trip (`snap`).
Window {
    id: morph
    property var island: null

    readonly property real animScale: Motion.scale
    readonly property bool springy: Motion.springy
    readonly property bool busy: mode !== ""

    // whose card is in flight: "todo" | "ai"
    property string kind: "todo"

    // Where each window's edge tab sits ({kind: {x, y, w, h, edge}}, global logical px), so a tab
    // tucked onto an edge that already has the other one sets down beside it, not on top of it
    property var tabSpots: ({})
    function noteTab(k, r, edge) {
        var m = tabSpots
        m[k] = { x: r.x, y: r.y, w: r.w, h: r.h, edge: edge }
        tabSpots = m
    }
    function dropTab(k) {
        var m = tabSpots
        delete m[k]
        tabSpots = m
    }
    // `y` for a tab of height `h` at `x` on `edge`, moved clear of the other tabs there (below one
    // when there is room, else above it), inside the work area `info`
    function clearOfTabs(k, edge, x, y, h, info) {
        var gap = 8
        var lo = info.ay + 8, hi = info.ay + info.ah - h - 8
        for (var other in tabSpots) {
            if (other === k) continue
            var o = tabSpots[other]
            if (!o || o.edge !== edge || Math.abs(o.x - x) > 4) continue
            if (y < o.y + o.h + gap && y + h + gap > o.y) {
                var below = o.y + o.h + gap
                var above = o.y - h - gap
                var preferBelow = y + h * 0.5 >= o.y + o.h * 0.5
                if ((preferBelow && below <= hi) || above < lo) y = Math.min(below, hi)
                else y = Math.max(above, lo)
            }
        }
        return y
    }
    // AI: the picture of the chat (an ItemGrabResult's url), and the tab's reply dot
    property url snap: ""
    property bool tabUnread: false

    property string mode: ""
    property bool armed: false
    // landed on a window that is now showing its own copy: waiting for release()
    property bool arrived: false
    property int framesSeen: 0
    property bool contacted: false
    property bool bumpOnContact: false

    // p: travel (position) · q: shape (size + corners). Separate springs so the card takes its new
    // shape a beat before / after it arrives, instead of a rigid box sliding across.
    property real p: 0
    property real pv: 0
    property real q: 0
    property real qv: 0

    // start / end rects (this surface's coordinates) with their four corner radii
    property real sx: 0
    property real sy: 0
    property real sw: 1
    property real sh: 1
    property real sTL: 0
    property real sTR: 0
    property real sBL: 0
    property real sBR: 0
    property real ex: 0
    property real ey: 0
    property real ew: 1
    property real eh: 1
    property real eTL: 0
    property real eTR: 0
    property real eBL: 0
    property real eBR: 0
    property real frameX: 0
    property real frameY: 0

    // the list inside is laid out at the floating window's size (and scaled with the card)
    property real layoutW: 320
    property real layoutH: 400
    property real startListY: 0
    // the edge tab's face (tuck / untuck)
    property int tabEdge: 1
    property real tabW: 34
    property real tabH: 116
    // the card was showing "let go to tuck" when it was released
    property bool tuckHint: false

    property var onCovered: null
    property var onArrive: null
    property var onDone: null

    // The surface is shown (parked) only once a card might ride it: a floating window is out, or the
    // island is on the To-do page (its pop-out button). Until then it isn't a window on screen at
    // all: a shown window, even a parked 1×1 one, has its own render thread and graphics device
    // (~15 MB and ~15 threads, for a trip most people never take). Once shown, it stays.
    readonly property bool needed: (Backend.settings.TodoFloat || false) || (Backend.settings.AiFloat || false)
        || (island !== null && island.isExpanded && island.currentPage === "todo")
    property bool wanted: false
    onNeededChanged: if (needed) wanted = true
    // A surface just shown may not have drawn yet, and a trip must never start on a window that
    // hasn't (it could flash a frame): until its first frame is out, hand-offs say no and the
    // windows use their own fallback (a quick settle in place).
    property bool ready: false
    onWantedChanged: if (wanted) readyNet.start()
    Timer { id: readyNet; interval: 600; onTriggered: morph.ready = true }

    width: 1
    height: 1
    visible: wanted
    color: "transparent"
    objectName: "motionOverlay"
    title: Backend.appName + " Motion"
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
        | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
    // Owned by a QtObject, not a window: keep Qt 6.7+ from inventing a transient parent.
    transientParent: null

    property bool prepared: false
    onVisibleChanged: {
        if (visible && !prepared) {
            prepared = true
            Backend.prepareOverlayWindow(morph)
        }
    }
    Component.onCompleted: {
        park()
        if (needed) wanted = true
    }

    // ---- helpers ------------------------------------------------------------------------------
    function lerp(a, b, t) { return a + (b - a) * t }
    function ss(e0, e1, x) {
        var t = Math.max(0, Math.min(1, (x - e0) / (e1 - e0)))
        return t * t * (3 - 2 * t)
    }
    function call(fn) {
        if (typeof fn === "function") {
            try { fn() } catch (e) { console.warn("card morph:", e) }
        }
    }
    function islandScreen() {
        return island ? island.screenRect() : { x: 0, y: 0, w: Screen.width, h: Screen.height }
    }
    function screenOf(r) {
        var i = Backend.screenInfoAt(r.x + r.w * 0.5, r.y + r.h * 0.5)
        return (i && i.w) ? { x: i.x, y: i.y, w: i.w, h: i.h } : islandScreen()
    }
    function inside(s, r) {
        var cx = r.x + r.w * 0.5, cy = r.y + r.h * 0.5
        return cx >= s.x && cx <= s.x + s.w && cy >= s.y && cy <= s.y + s.h
    }
    // invisible 1×1 in the island screen's corner (same screen: no DPI hop when it is used)
    function park() {
        var s = islandScreen()
        morph.setGeometry(s.x, s.y, 1, 1)
    }
    function fallbackPill() {
        var s = islandScreen()
        return { x: s.x + s.w * 0.5 - 64, y: s.y + 6, w: 128, h: 34, r: 17, attached: false, ok: false }
    }
    // rect + corners: all the same, the island's body (square top when it hangs off the edge),
    // or an edge tab (round on the inside, square against the screen edge)
    function roundRect(r, rad) {
        return { x: r.x, y: r.y, w: r.w, h: r.h, tl: rad, tr: rad, bl: rad, br: rad }
    }
    function islandShape(b) {
        var top = b.attached ? 0 : b.r
        return { x: b.x, y: b.y, w: b.w, h: b.h, tl: top, tr: top, bl: b.r, br: b.r }
    }
    function tabShape(r, edge) {
        var R = 14
        return { x: r.x, y: r.y, w: r.w, h: r.h,
                 tl: edge === 1 ? R : 0, bl: edge === 1 ? R : 0,
                 tr: edge === 0 ? R : 0, br: edge === 0 ? R : 0 }
    }

    // ---- the card's live shape (surface coordinates) -------------------------------------------
    readonly property real curW: Math.max(8, lerp(sw, ew, q))
    readonly property real curH: Math.max(8, lerp(sh, eh, q))
    // travels by its top-centre: grows down out of the island, and is drawn up back into it
    readonly property real curX: lerp(sx + sw * 0.5, ex + ew * 0.5, p) - curW * 0.5
    readonly property real curY: lerp(sy, ey, p)
    function corner(a, b) { return Math.max(0, Math.min(lerp(a, b, q), curW * 0.5, curH * 0.5)) }
    readonly property real curTL: corner(sTL, eTL)
    readonly property real curTR: corner(sTR, eTR)
    readonly property real curBL: corner(sBL, eBL)
    readonly property real curBR: corner(sBR, eBR)

    readonly property real meet: Math.min(p, q)
    readonly property real surfaceA: mode === "out" ? ss(0.0, 0.16, p)
        : mode === "in" ? 1.0 - ss(0.84, 0.995, meet) : 1.0
    readonly property real headerA: mode === "out" ? ss(0.22, 0.58, p)
        : mode === "in" ? 1.0 - ss(0.08, 0.4, p)
        : mode === "tuck" ? 1.0 - ss(0.0, 0.28, p)
        : mode === "untuck" ? ss(0.3, 0.62, p) : 0.0
    readonly property real bodyA: mode === "out" ? ss(0.45, 0.92, p)
        : mode === "in" ? 1.0 - ss(0.0, 0.26, p)
        : mode === "tuck" ? 1.0 - ss(0.0, 0.22, p)
        : mode === "untuck" ? ss(0.45, 0.92, p) : 0.0
    readonly property real tabA: mode === "tuck" ? ss(0.55, 0.95, meet)
        : mode === "untuck" ? 1.0 - ss(0.0, 0.25, p) : 0.0
    readonly property real hintA: (mode === "tuck" && tuckHint) ? 1.0 - ss(0.0, 0.3, p) : 0.0
    // lifted while in flight, set down flat at both ends (neither the window, the tab nor the pill has it)
    readonly property real liftA: (mode === "out" || mode === "untuck")
        ? ss(0.05, 0.3, p) * (1.0 - ss(0.72, 0.98, p))
        : mode === "in" ? ss(0.0, 0.18, p) * (1.0 - ss(0.5, 0.85, p))
        : mode === "tuck" ? ss(0.0, 0.2, p) * (1.0 - ss(0.6, 0.95, p)) * 0.8
        : 0.0
    // The AI window's card always casts a shadow: it is carried off with the card and set down
    // with it (the tab has none)
    readonly property real restA: kind !== "ai" ? 0.0
        : mode === "tuck" ? 1.0 - ss(0.15, 0.8, meet)
        : mode === "untuck" ? ss(0.4, 0.95, meet) : 0.0

    function currentShape() {
        return { x: frameX + curX, y: frameY + curY, w: curW, h: curH,
                 tl: curTL, tr: curTR, bl: curBL, br: curBR }
    }

    // ---- hand-offs ------------------------------------------------------------------------------
    // a, b: shapes in global logical px. v0: initial travel speed (progress / s), e.g. a fling.
    // opts: {kind, snap, unread} for a card other than the To-do list.
    function begin(m, a, b, lw, lh, listY, v0, opts) {
        var M = 56
        var s = screenOf(b)
        var l = Math.max(s.x, Math.floor(Math.min(a.x, b.x) - M))
        var t = Math.max(s.y, Math.floor(Math.min(a.y, b.y) - M))
        var r = Math.min(s.x + s.w, Math.ceil(Math.max(a.x + a.w, b.x + b.w) + M))
        var btm = Math.min(s.y + s.h, Math.ceil(Math.max(a.y + a.h, b.y + b.h) + M))
        frameX = l
        frameY = t
        sx = a.x - l; sy = a.y - t; sw = a.w; sh = a.h
        sTL = a.tl; sTR = a.tr; sBL = a.bl; sBR = a.br
        ex = b.x - l; ey = b.y - t; ew = b.w; eh = b.h
        eTL = b.tl; eTR = b.tr; eBL = b.bl; eBR = b.br
        layoutW = lw
        layoutH = lh
        startListY = listY || 0
        p = 0; pv = v0 || 0; q = 0; qv = 0
        contacted = false
        armed = false
        arrived = false
        framesSeen = 0
        // a hand-off may start while the previous one is still letting go
        releaseTimer.stop()
        releaseWatchdog.stop()
        coverTimer.stop()
        // before `mode`: that starts the carried card, which is built for its kind
        kind = (opts && opts.kind) || "todo"
        snap = (opts && opts.snap) || ""
        tabUnread = (opts && opts.unread) || false
        mode = m
        morph.setGeometry(l, t, Math.max(1, r - l), Math.max(1, btm - t))
        Backend.raiseOverlayWindow(morph)
        morph.update()
        armWatchdog.restart()
    }

    // Island → floating window. `arrive` runs when the card sits exactly on the window: the window
    // then shows its own card and calls release().
    function popOut(from, to, arrive) {
        if (!ready || busy || !island || !from || !from.ok) return false
        if (!inside(islandScreen(), to)) return false
        tuckHint = false
        begin("out", islandShape(from), roundRect(to, 16), to.w, to.h, 0, 0)
        onArrive = arrive
        return true
    }

    // Floating window → island. `covered` runs once this surface shows the card (the window can
    // hide), `done` once the island has swallowed it.
    function absorb(from, listY, covered, done) {
        if (!ready || !island) return false
        var pill = island.bodyGlobalRect()
        var into = islandShape(pill.ok ? pill : fallbackPill())
        tuckHint = false
        if (mode === "out" && !arrived) {
            // closed while still flying out: turn around from wherever it is right now
            var lw = layoutW, lh = layoutH
            onArrive = null
            begin("in", currentShape(), into, lw, lh, 0, 0)
            bumpOnContact = pill.ok
            onDone = done
            call(covered)
            return true
        }
        if (busy && !arrived) return false
        if (!inside(islandScreen(), from)) return false
        begin("in", roundRect(from, 16), into, from.w, from.h, listY, 0)
        bumpOnContact = pill.ok
        onCovered = covered
        onDone = done
        return true
    }

    // Floating window → edge tab. `from` is the card as it looks (it may be squeezed by the tuck
    // hint); v0 carries a fling's speed into the flight. opts (AI chat): {kind, snap, radius}.
    function tuck(from, tab, edge, v0, listY, hinted, covered, arrive, opts) {
        if (!ready || (busy && !arrived)) return false
        tabEdge = edge
        tabW = tab.w
        tabH = tab.h
        tuckHint = hinted
        begin("tuck", roundRect(from, (opts && opts.radius) || 16), tabShape(tab, edge),
              from.layoutW, from.layoutH, listY, v0, opts)
        onCovered = covered
        onArrive = arrive
        return true
    }

    // Edge tab → floating window. opts (AI chat): {kind, snap, radius, unread}.
    function untuck(tab, to, edge, covered, arrive, opts) {
        if (!ready || (busy && !arrived)) return false
        tabEdge = edge
        tabW = 34
        tabH = 116
        tuckHint = false
        begin("untuck", tabShape(tab, edge), roundRect(to, (opts && opts.radius) || 16), to.w, to.h, 0, 0, opts)
        onCovered = covered
        onArrive = arrive
        return true
    }

    // The target window has drawn its own copy on top of ours: give it a beat on screen, then park.
    function release() {
        if (busy && arrived) releaseTimer.restart()
    }

    function finish() {
        mode = ""
        armed = false
        arrived = false
        onCovered = null
        onArrive = null
        onDone = null
        armWatchdog.stop()
        releaseTimer.stop()
        releaseWatchdog.stop()
        coverTimer.stop()
        park()
    }

    // Arm once a frame at the new size is really on screen. A window being replaced is hidden only
    // after that, so there is never a frame with neither copy showing.
    onFrameSwapped: {
        ready = true
        if (!busy || armed || arrived) return
        framesSeen += 1
        if (framesSeen === 1) {
            morph.update()
            return
        }
        if (mode === "out") {
            arm()
        } else {
            coverTimer.restart()
        }
    }

    function arm() {
        if (!busy || armed || arrived) return
        armWatchdog.stop()
        var c = onCovered
        onCovered = null
        call(c)
        armed = true
    }

    Timer { id: coverTimer; interval: 16; onTriggered: morph.arm() }
    // never hang if a frame signal goes missing
    Timer { id: armWatchdog; interval: 220; onTriggered: morph.arm() }
    Timer { id: releaseTimer; interval: 32; onTriggered: morph.finish() }
    Timer { id: releaseWatchdog; interval: 300; onTriggered: if (morph.busy && morph.arrived) morph.finish() }

    FrameAnimation {
        running: morph.busy && morph.armed
        onTriggered: morph.step(Math.min(0.05, Math.max(0.001, frameTime)))
    }

    function step(dt) {
        var sc = Math.max(0.3, animScale)
        // out / untuck: a lively spring that lands with a hint of overshoot (like the island opening)
        // in: critically damped, so it never overshoots into / past the pill it lands on
        // tuck: snaps against the edge with a small bounce; its shape never overshoots
        var kP, zP, kQ, zQ
        if (mode === "out" || mode === "untuck") {
            kP = 205.0; zP = springy ? 0.78 : 1.0; kQ = 300.0; zQ = springy ? 0.9 : 1.0
        } else if (mode === "tuck") {
            kP = 250.0; zP = springy ? 0.84 : 1.0; kQ = 290.0; zQ = 1.0
        } else {
            kP = 250.0; zP = 1.0; kQ = 215.0; zQ = 1.0
        }
        kP = kP / (sc * sc)
        kQ = kQ / (sc * sc)
        var cP = 2.0 * zP * Math.sqrt(kP)
        var cQ = 2.0 * zQ * Math.sqrt(kQ)

        var steps = Math.max(1, Math.ceil(dt / 0.004))
        var h = dt / steps
        var P = p, PV = pv, Q = q, QV = qv
        for (var i = 0; i < steps; ++i) {
            PV += (-kP * (P - 1.0) - cP * PV) * h
            P += PV * h
            QV += (-kQ * (Q - 1.0) - cQ * QV) * h
            Q += QV * h
        }
        p = P; pv = PV; q = Q; qv = QV

        if (mode === "in") {
            if (!contacted && Math.min(p, q) > 0.86) {
                contacted = true
                // the island gulps the card down
                if (bumpOnContact && island) island.bumpIsland(0.75)
            }
            if (Math.min(p, q) > 0.996) {
                var d = onDone
                finish()
                call(d)
            }
        } else if (Math.abs(1.0 - p) < 0.0015 && Math.abs(pv) < 0.02
                   && Math.abs(1.0 - q) < 0.0015 && Math.abs(qv) < 0.02) {
            p = 1; q = 1; pv = 0; qv = 0
            armed = false
            arrived = true
            var a = onArrive
            onArrive = null
            releaseWatchdog.restart()
            call(a)
        }
    }

    // ---- the card in flight -----------------------------------------------------------------------
    RectangularShadow {
        visible: morph.busy && opacity > 0.01
        x: morph.curX
        y: morph.curY
        width: morph.curW
        height: morph.curH
        topLeftRadius: morph.curTL
        topRightRadius: morph.curTR
        bottomLeftRadius: morph.curBL
        bottomRightRadius: morph.curBR
        blur: 30
        offset: Qt.vector2d(0, 12)
        color: "#8c000000"
        // (the AI card's own shadow stands in for most of it)
        opacity: morph.liftA * (1.0 - morph.restA)
    }

    // the AI window's resting shadow, as its card casts it (see AiFloatWindow)
    RectangularShadow {
        visible: morph.busy && morph.restA > 0.01
        x: morph.curX
        y: morph.curY + 6
        width: morph.curW
        height: Math.max(1, morph.curH - 6)
        topLeftRadius: morph.curTL
        topRightRadius: morph.curTR
        bottomLeftRadius: morph.curBL
        bottomRightRadius: morph.curBR
        blur: 26
        spread: -2
        color: "#8c000000"
        opacity: morph.restA
    }

    Loader {
        id: carried
        active: morph.busy
        x: morph.curX
        y: morph.curY
        width: morph.curW
        height: morph.curH
        sourceComponent: morph.kind === "ai" ? aiCarried : todoCarried
    }

    // the tab's face, laid out at the tab's size and scaled into the shape
    component CarriedFace: EdgeTabFace {
        width: morph.tabW
        height: morph.tabH
        anchors.centerIn: parent
        scale: Math.min(parent.width / Math.max(1, width), parent.height / Math.max(1, height))
        edge: morph.tabEdge
        showSurface: false
        faceOpacity: morph.tabA
        visible: morph.tabA > 0.003
    }

    Component {
        id: todoCarried
        Item {
            TodoCard {
                anchors.fill: parent
                layoutWidth: morph.layoutW
                layoutHeight: morph.layoutH
                radiusTL: morph.curTL
                radiusTR: morph.curTR
                radiusBL: morph.curBL
                radiusBR: morph.curBR
                surfaceOpacity: morph.surfaceA
                headerOpacity: morph.headerA
                bodyOpacity: morph.bodyA
                hintEdge: morph.tabEdge
                hintOpacity: morph.hintA
                animateList: false
                initialListY: morph.startListY
            }
            CarriedFace { kind: "todo" }
        }
    }

    // The AI chat: its window's card (fill, hairline, glass sheen) bent into the current shape, with
    // the picture of its header and thread laid out at the window's size and scaled with the card
    Component {
        id: aiCarried
        Item {
            id: aiCard
            readonly property real headerH: 40

            Rectangle {
                anchors.fill: parent
                opacity: morph.surfaceA
                visible: opacity > 0.003
                topLeftRadius: morph.curTL
                topRightRadius: morph.curTR
                bottomLeftRadius: morph.curBL
                bottomRightRadius: morph.curBR
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Backend.theme.fillStart || Backend.theme.island || "#08080a" }
                    GradientStop { position: 1.0; color: Backend.theme.fillEnd || Backend.theme.island || "#08080a" }
                }
                // the hairline lies on the fill, as on the window's card
                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    topLeftRadius: morph.curTL
                    topRightRadius: morph.curTR
                    bottomLeftRadius: morph.curBL
                    bottomRightRadius: morph.curBR
                    border.width: 1
                    border.color: Backend.theme.hairline || "#22ffffff"
                }
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                opacity: morph.surfaceA
                visible: opacity > 0.003
                topLeftRadius: Math.max(0, morph.curTL - 1)
                topRightRadius: Math.max(0, morph.curTR - 1)
                bottomLeftRadius: Math.max(0, morph.curBL - 1)
                bottomRightRadius: Math.max(0, morph.curBR - 1)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#10ffffff" }
                    GradientStop { position: Math.min(1, 10 / Math.max(1, aiCard.height)); color: "#00ffffff" }
                }
            }
            TuckHint {
                anchors.fill: parent
                anchors.topMargin: 18
                anchors.bottomMargin: 18
                edge: morph.tabEdge
                opacity: morph.hintA * morph.surfaceA
            }

            Item {
                anchors.fill: parent
                clip: true

                Item {
                    width: morph.layoutW
                    height: morph.layoutH
                    transformOrigin: Item.TopLeft
                    scale: morph.layoutW > 0 ? aiCard.width / morph.layoutW : 1.0

                    // header and thread fade on their own beats, like the To-do card's
                    Item {
                        width: parent.width
                        height: aiCard.headerH
                        clip: true
                        opacity: morph.headerA
                        visible: opacity > 0.003
                        Image {
                            width: morph.layoutW
                            height: morph.layoutH
                            source: morph.snap
                            smooth: true
                        }
                    }
                    Item {
                        y: aiCard.headerH
                        width: parent.width
                        height: Math.max(0, parent.height - aiCard.headerH)
                        clip: true
                        opacity: morph.bodyA
                        visible: opacity > 0.003
                        Image {
                            y: -aiCard.headerH
                            width: morph.layoutW
                            height: morph.layoutH
                            source: morph.snap
                            smooth: true
                        }
                    }
                }
            }
            CarriedFace { kind: "ai"; unread: morph.tabUnread }
        }
    }
}
