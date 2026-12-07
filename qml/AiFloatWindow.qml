import QtQuick
import QtQuick.Window
import QtQuick.Effects
import "components"
import "pages"

// The AI chat popped out of the island: a frameless window that stays on top of everything. Drag
// it by its header, resize it from its edges; it remembers where it was. It runs the same AiPage as
// the island (same chat in the backend), and the island drops its AI page while this is open.
// "Back to island" docks the chat again and opens the island on it; × just puts it back.
//
// Edge tuck, as with the To-do window: dragged into a screen edge (pushed on past the point where it
// stops), or flung hard toward one, it tucks into a slim "AI chat" tab on that edge (EdgeTabWindow);
// a click or a pull on the tab brings it back. The trips between window and tab are drawn by
// CardMorphOverlay (`morph`), carrying a picture of the chat taken just before (see snapThen);
// without that surface (animations off, ...) things simply appear in place.
Window {
    id: aiWin
    property var island: null
    property var morph: null
    readonly property var s: Backend.settings || ({})
    readonly property bool motionOn: Motion.on

    property bool placed: false
    property bool closing: false
    // transparent room around the card for its shadow (the window is this much bigger than the card)
    readonly property int pad: 14
    readonly property int cardRadius: 18
    // the card's entrance / exit (0 = tucked up toward the island, 1 = in place)
    property real shownP: 0
    // hand-offs with the morph: the card shows (1) or is blank (0), at once
    property real cardOpacity: 1
    property bool revealPending: false
    property bool hidePending: false

    // ---- edge tuck state ----
    property bool tucked: false
    property int tuckEdge: 1
    // let go to tuck, the chat's picture being taken: the card holds still (and squeezed) meanwhile
    property bool tuckPending: false
    property bool holdHint: false
    // the picture the morph carries (an ItemGrabResult: its url is good while this holds it)
    property var snapResult: null
    // a reply came in while it was tucked: the tab shows a dot until it is opened again
    property bool unread: false
    readonly property int msgCount: (Backend.ai && Backend.ai.messages) ? Backend.ai.messages.length : 0
    property int seenCount: 0
    onMsgCountChanged: {
        if (tucked && msgCount > seenCount) unread = true
        seenCount = msgCount
    }

    // ---- drag state (the header drags the window; see dragStart/Move/End) ----
    property bool dragging: false
    property real pressGX: 0
    property real pressGY: 0
    property real pressWX: 0
    property real pressWY: 0
    property real lastT: 0
    property real lastX: 0
    property real lastY: 0
    property real velX: 0
    property real velY: 0
    // the outer screen edge the card is being pushed into (-1: none): letting go tucks it there
    property int armedEdge: -1
    property int hintSide: 1
    property real squeeze: (armedEdge >= 0 || holdHint) ? 0.97 : 1.0
    Behavior on squeeze { NumberAnimation { duration: Motion.ms(170); easing.type: Motion.enter } }
    property real hintShown: (armedEdge >= 0 || holdHint) ? 1.0 : 0.0
    Behavior on hintShown { NumberAnimation { duration: Motion.ms(170); easing.type: Motion.enter } }

    width: 400
    height: 560
    minimumWidth: 320 + pad * 2
    minimumHeight: 380 + pad * 2
    visible: false
    color: "transparent"
    objectName: "aiFloatWindow"
    title: "AI chat"
    // Tool: no taskbar button. StaysOnTop: floats over other apps.
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    // loaded by a Loader with no window of its own (see TodoFloatWindow)
    transientParent: null

    Component.onCompleted: {
        var w = s.AiFloatW > 0 ? s.AiFloatW : 400 + pad * 2
        var h = s.AiFloatH > 0 ? s.AiFloatH : 560 + pad * 2
        var px = s.AiFloatX !== undefined ? s.AiFloatX : -1
        var py = s.AiFloatY !== undefined ? s.AiFloatY : -1
        // The work area of the screen the island is on (the whole desktop's width would put it on
        // whichever monitor sits furthest right, half off its edge when that one is scaled)
        var ic = island ? island.bodyGlobalRect() : null
        var home = ic ? Backend.screenInfoAt(ic.x + ic.w * 0.5, ic.y + 4)
                      : Backend.screenInfoAt(Screen.virtualX + 10, Screen.virtualY + 10)
        // a saved spot still counts if its header lands on some screen's work area
        var savedOk = false
        if (px >= -10000 && py >= -10000 && !(px === -1 && py === -1)) {
            var at = Backend.screenInfoAt(px + 40, py + 12)
            savedOk = px + 40 >= at.ax && px + 40 <= at.ax + at.aw && py + 12 >= at.ay && py + 12 <= at.ay + at.ah
        }
        var area = savedOk ? Backend.screenInfoAt(px + 40, py + 12) : home
        w = Math.min(w, area.aw - 16)
        h = Math.min(h, area.ah - 16)
        if (!savedOk) {
            // first time, or the saved spot is gone (monitor unplugged / resolution change): beside
            // the island, near the top-right of its screen
            px = area.ax + area.aw - w - 24 + pad
            py = area.ay + 72 - pad
        }
        width = w
        height = h
        x = px
        y = py
        seenCount = msgCount

        if (s.AiTucked === true) {
            // it was tucked when the app last closed: come back as the tab
            restoreTab()
            placed = true
            return
        }

        visible = true
        placed = true
        if (motionOn) {
            enter.start()
        } else {
            shownP = 1
        }
        Qt.callLater(function() {
            aiWin.raise()
            aiWin.requestActivate()
        })
    }

    onVisibleChanged: {
        if (visible) {
            // registered as an aux window: the island's fullscreen / overlap check ignores it, and
            // the image picker opens over it
            Backend.registerAuxWindow("ai", aiWin)
        }
    }
    // closed or docked: its tab no longer takes room on an edge
    Component.onDestruction: if (morph) morph.dropTab("ai")

    // Popped out: drops down from above (where the island is) and settles; restored at startup: a
    // plain fade in place
    NumberAnimation {
        id: enter
        target: aiWin
        property: "shownP"
        from: 0
        to: 1
        duration: Motion.ms((Backend.windows && Backend.windows.aiFloatFromIsland) ? 520 : 300, 80)
        easing.type: Motion.settle
    }

    function closeWindow(dock) {
        if (closing || tucked || tuckPending) return
        closing = true
        if (geomSave.running) {
            geomSave.stop()
            saveGeom()
        }
        if (!motionOn) {
            Backend.dispatch("ai:float", { value: false, open: dock })
            return
        }
        leave.dock = dock
        leave.start()
    }

    SequentialAnimation {
        id: leave
        property bool dock: false
        NumberAnimation { target: aiWin; property: "shownP"; to: 0; duration: Motion.ms(220, 60); easing.type: Motion.exit }
        ScriptAction {
            script: {
                aiWin.visible = false
                if (aiWin.island && !leave.dock) aiWin.island.bumpIsland(0.6)
                Backend.dispatch("ai:float", { value: false, open: leave.dock })
            }
        }
    }

    // Asked for while popped out (hotkey, IPC, a Home tile): come forward with a small nudge, or out
    // of its tab if it is tucked away
    property real nudgeScale: 1
    SequentialAnimation {
        id: nudge
        NumberAnimation { target: aiWin; property: "nudgeScale"; to: 1.03; duration: Motion.ms(110); easing.type: Motion.enter }
        NumberAnimation { target: aiWin; property: "nudgeScale"; to: 1.0; duration: Motion.ms(300); easing.type: Motion.pop }
    }

    readonly property int ping: (Backend.windows && Backend.windows.aiFloatPing) || 0
    onPingChanged: {
        if (closing) return
        if (tucked) {
            untuck()
            return
        }
        if (cardOpacity < 0.99 || tuckPending) return
        aiWin.raise()
        aiWin.requestActivate()
        if (motionOn && !enter.running) nudge.restart()
    }

    // ---- hand-off with the morph surface -------------------------------------------------------
    // The morph's card sits exactly on ours: show ours, and once that frame is out, let it go.
    function reveal() {
        cardOpacity = 1
        revealPending = true
        revealFallback.restart()
    }

    // Hide only after a blank frame is out, so the next show can't flash the old card for a frame.
    function hideAfterBlank() {
        cardOpacity = 0
        hidePending = true
        hideFallback.restart()
    }

    onFrameSwapped: {
        // shown for the first time (it started tucked): sized now, so its picture can be taken
        if (grabWaitsForFrame && content.width >= 1 && content.height >= 1) grabNow()
        if (hidePending) {
            hidePending = false
            hideFallback.stop()
            visible = false
            holdHint = false
            return
        }
        if (!revealPending) return
        revealPending = false
        revealFallback.stop()
        if (morph) morph.release()
        cameOut()
    }

    Timer {
        id: revealFallback
        interval: 150
        onTriggered: {
            if (aiWin.revealPending) {
                aiWin.revealPending = false
                if (aiWin.morph) aiWin.morph.release()
                aiWin.cameOut()
            }
        }
    }
    Timer {
        id: hideFallback
        interval: 120
        onTriggered: {
            if (aiWin.hidePending) {
                aiWin.hidePending = false
                aiWin.visible = false
                aiWin.holdHint = false
            }
        }
    }

    // ---- dragging, edge push and fling -----------------------------------------------------------
    // The header drives the move itself (not the OS move loop) so it can stop at screen edges, see
    // the speed and notice the moment it is let go. It reads the real pointer position: mouse-event
    // coordinates are relative to this very window, which is moving. The card, not the window (it
    // has a shadow margin), is what stops at an edge.
    function cardRect() {
        return { x: x + pad, y: y + pad, w: width - pad * 2, h: height - pad * 2 }
    }

    function dragStart() {
        if (closing || tucked || tuckPending || cardOpacity < 0.99) return
        var c = Backend.cursorPos()
        pressGX = c.x
        pressGY = c.y
        pressWX = x
        pressWY = y
        lastT = Date.now()
        lastX = c.x
        lastY = c.y
        velX = 0
        velY = 0
        armedEdge = -1
        dragging = true
    }

    function dragMove() {
        if (!dragging) return
        var c = Backend.cursorPos()
        var now = Date.now()
        var dt = (now - lastT) / 1000
        if (dt > 0.002) {
            velX = 0.6 * ((c.x - lastX) / dt) + 0.4 * velX
            velY = 0.6 * ((c.y - lastY) / dt) + 0.4 * velY
            lastT = now
            lastX = c.x
            lastY = c.y
        }

        var nx = pressWX + (c.x - pressGX)
        var ny = pressWY + (c.y - pressGY)
        var cw = width - pad * 2
        var info = Backend.screenInfoAt(c.x, c.y)
        var left = info.ax
        var right = info.ax + info.aw
        var arm = -1
        // Outer edges stop the card ("mentok"); pushing on past that point arms the tuck. The push
        // needed is capped by how far the pointer can still travel before it meets the edge itself.
        // Edges with another monitor beyond them let the window cross as usual.
        if (info.leftOpen && nx + pad < left) {
            var gripL = pressGX - (pressWX + pad)
            if (left - (nx + pad) >= Math.max(6, Math.min(28, gripL - 4))) arm = 0
            nx = left - pad
        } else if (info.rightOpen && nx + pad + cw > right) {
            var gripR = pressWX + pad + cw - pressGX
            if (nx + pad + cw - right >= Math.max(6, Math.min(28, gripR - 4))) arm = 1
            nx = right - cw - pad
        }
        // keep the header on screen
        ny = Math.max(info.ay - pad, Math.min(info.ay + info.ah - 40 - pad, ny))
        x = Math.round(nx)
        y = Math.round(ny)
        if (arm >= 0) hintSide = arm
        armedEdge = arm
    }

    function dragEnd() {
        if (!dragging) return
        dragging = false
        var c = Backend.cursorPos()
        var hinted = armedEdge >= 0
        var edge = armedEdge
        // the speed it was let go at (zero if the pointer had come to rest first)
        var moving = (Date.now() - lastT) < 70
        var vx = moving ? velX : 0
        var vy = moving ? velY : 0
        var info = Backend.screenInfoAt(c.x, c.y)
        if (edge < 0) edge = flingEdge(vx, vy, c, info)
        // (tuckTo takes over the squeeze and the hint first, so they hold while the picture is taken)
        if (edge >= 0) tuckTo(edge, info, hinted ? 0 : vx, hinted)
        armedEdge = -1
        // (an ordinary move saves itself once it settles: onX/YChanged)
    }

    // Thrown fast, mostly sideways, after a real drag toward an outer edge it would reach soon
    function flingEdge(vx, vy, c, info) {
        var speed = Math.abs(vx)
        if (speed < 1300 || speed < Math.abs(vy) * 1.2) return -1
        var toward = vx > 0 ? 1 : 0
        var travelled = (c.x - pressGX) * (toward === 1 ? 1 : -1)
        if (travelled < 90) return -1
        if (toward === 1 && !info.rightOpen) return -1
        if (toward === 0 && !info.leftOpen) return -1
        var r = cardRect()
        var gap = toward === 1 ? info.ax + info.aw - (r.x + r.w) : r.x - info.ax
        return gap <= speed * 0.32 ? toward : -1
    }

    // The tab's spot on an edge: centred on `centerY`, inside the work area
    function tabRectOn(edge, info, centerY) {
        var fw = tab.faceW, fh = tab.faceH
        var ty = Math.max(info.ay + 8, Math.min(info.ay + info.ah - fh - 8, Math.round(centerY - fh * 0.5)))
        var tx = edge === 1 ? info.ax + info.aw - fw : info.ax
        // beside the other window's tab if that one is on this edge already
        if (morph) ty = Math.round(morph.clearOfTabs("ai", edge, tx, ty, fh, info))
        return { x: tx, y: ty, w: fw, h: fh }
    }

    // ---- the chat's picture for a trip ---------------------------------------------------------
    // The morph can't rebuild a whole thread in flight, so it carries a picture of the header and
    // thread (`content`, without the card's surface: the morph bends its own). The grab lands with
    // this window's next frame; `fallback` runs if it can't be taken or never comes back.
    property var grabGo: null
    property var grabFallback: null
    property bool grabWaitsForFrame: false
    function snapThen(go, fallback) {
        grabGo = go
        grabFallback = fallback
        grabWatch.restart()
        if (content.width < 1 || content.height < 1) {
            // A window that started tucked has never been shown: it gets its size with the first
            // frame it draws (see onFrameSwapped)
            grabWaitsForFrame = true
            return
        }
        grabNow()
    }
    function grabNow() {
        grabWaitsForFrame = false
        var ok = content.grabToImage(function(result) {
            if (!aiWin.grabGo) return     // the watchdog gave up on it
            var go = aiWin.grabGo
            aiWin.grabGo = null
            aiWin.grabFallback = null
            grabWatch.stop()
            aiWin.snapResult = result
            go()
        })
        if (!ok) grabFailed()
    }
    function grabFailed() {
        var f = grabFallback
        grabGo = null
        grabFallback = null
        grabWaitsForFrame = false
        grabWatch.stop()
        if (f) f()
    }
    Timer {
        id: grabWatch
        interval: 300
        onTriggered: aiWin.grabFailed()
    }
    // the picture is let go once its trip is over (it can be a few MB)
    Timer {
        id: snapDrop
        interval: 800
        onTriggered: {
            if (aiWin.morph && aiWin.morph.busy && aiWin.morph.kind === "ai") restart()
            else aiWin.snapResult = null
        }
    }

    // ---- tuck / untuck ---------------------------------------------------------------------------
    function tuckTo(edge, info, vx, hinted) {
        var r = cardRect()
        var tr = tabRectOn(edge, info, r.y + r.h * 0.5)
        // the card as it looks right now (squeezed toward its edge while the hint was showing)
        var sq = squeeze
        var cw = r.w * sq
        var ch = r.h * sq
        var from = { x: hintSide === 1 ? r.x + r.w - cw : r.x, y: r.y + (r.h - ch) * 0.5,
                     w: cw, h: ch, layoutW: r.w, layoutH: r.h }
        // a fling keeps its speed: start the flight already moving as fast as the hand let go
        var travel = Math.abs((tr.x + tr.w * 0.5) - (from.x + from.w * 0.5))
        var v0 = travel > 1 ? Math.min(16, Math.abs(vx) / travel) : 0

        tucked = true
        tuckEdge = edge
        holdHint = hinted
        tuckPending = true
        geomSave.stop()
        enter.stop()
        nudge.stop()
        shownP = 1
        nudgeScale = 1
        tab.place(edge, tr)
        if (morph) morph.noteTab("ai", tr, edge)
        Backend.dispatch("ai:tuck", { edge: edge, x: tr.x, y: tr.y })

        if (!motionOn || !morph || (morph.busy && !morph.arrived)) {
            tuckNow()
            return
        }
        snapThen(function() {
            if (!aiWin.tuckPending) return
            aiWin.tuckPending = false
            var ok = aiWin.morph.tuck(from, tr, edge, v0, 0, hinted,
                function() { aiWin.hideAfterBlank() },
                function() { tab.reveal(); snapDrop.restart() },
                { kind: "ai", snap: aiWin.snapResult ? aiWin.snapResult.url : "", radius: aiWin.cardRadius })
            if (!ok) aiWin.tuckNow()
        }, function() { aiWin.tuckNow() })
    }

    // no trip: the tab is simply there
    function tuckNow() {
        tuckPending = false
        holdHint = false
        cardOpacity = 0
        visible = false
        tab.showNow()
    }

    // Startup in the tucked state: the tab on its edge (re-snapped, in case the screens changed)
    function restoreTab() {
        var e = s.AiTuckEdge === 0 ? 0 : 1
        var tx = s.AiTuckX !== undefined ? s.AiTuckX : -1
        var ty = s.AiTuckY !== undefined ? s.AiTuckY : -1
        var known = !(tx === -1 && ty === -1)
        var r = cardRect()
        var info = known ? Backend.screenInfoAt(tx + tab.faceW * 0.5, ty + tab.faceH * 0.5)
                         : Backend.screenInfoAt(r.x + r.w * 0.5, r.y + r.h * 0.5)
        var tr = tabRectOn(e, info, known ? ty + tab.faceH * 0.5 : r.y + r.h * 0.5)
        tucked = true
        tuckEdge = e
        cardOpacity = 0
        shownP = 1
        tab.place(e, tr)
        if (morph) morph.noteTab("ai", tr, e)
        tab.showNow()
    }

    // Out of the tab: the chat slides back out beside the edge it was tucked into
    function untuck() {
        if (!tucked || closing || tuckPending) return
        if (morph && morph.busy && !morph.arrived) {
            tab.settle()
            return
        }
        var fr = tab.visualFaceRect()
        var info = Backend.screenInfoAt(fr.x + fr.w * 0.5, fr.y + fr.h * 0.5)
        var cw = width - pad * 2
        var ch = height - pad * 2
        var cx = tuckEdge === 1 ? info.ax + info.aw - cw - 16 : info.ax + 16
        var cy = Math.max(info.ay + 8, Math.min(info.ay + info.ah - ch - 8, Math.round(fr.y + fr.h * 0.5 - ch * 0.5)))
        placed = false
        if (morph) morph.dropTab("ai")
        x = cx - pad
        y = cy - pad
        placed = true
        tucked = false
        shownP = 1
        nudgeScale = 1
        cardOpacity = 0
        // blank, at the spot the card will land on; the chat's picture is taken there (it may have
        // moved on while it was tucked)
        visible = true
        Backend.dispatch("ai:untuck", {})
        saveGeom()

        var to = { x: cx, y: cy, w: cw, h: ch }
        if (!motionOn || !morph) {
            untuckNow()
            return
        }
        snapThen(function() {
            var ok = aiWin.morph.untuck(fr, to, aiWin.tuckEdge,
                function() { tab.hideAfterBlank() },
                function() { aiWin.reveal() },
                { kind: "ai", snap: aiWin.snapResult ? aiWin.snapResult.url : "", radius: aiWin.cardRadius,
                  unread: aiWin.unread })
            if (!ok) aiWin.untuckNow()
        }, function() { aiWin.untuckNow() })
    }

    function untuckNow() {
        tab.hideAfterBlank()
        cardOpacity = 1
        cameOut()
    }

    // Back out of the tab: it's there to be used, so the cursor goes to the box
    function cameOut() {
        unread = false
        snapDrop.restart()
        aiWin.raise()
        aiWin.requestActivate()
        chat.focusInput()
    }

    // ---- geometry persistence: saved once a move / resize settles ------------------------------
    onXChanged: if (placed && !closing && !tucked) geomSave.restart()
    onYChanged: if (placed && !closing && !tucked) geomSave.restart()
    onWidthChanged: if (placed && !closing && !tucked) geomSave.restart()
    onHeightChanged: if (placed && !closing && !tucked) geomSave.restart()

    function saveGeom() {
        Backend.dispatch("ai:floatGeom", { x: aiWin.x, y: aiWin.y, w: aiWin.width, h: aiWin.height })
    }

    Timer {
        id: geomSave
        interval: 350
        onTriggered: aiWin.saveGeom()
    }

    Shortcut {
        sequence: "Esc"
        enabled: chat.busy
        onActivated: Backend.dispatch("ai:cancel")
    }

    // ---- the card -------------------------------------------------------------------------------
    Item {
        id: card
        anchors.fill: parent
        anchors.margins: aiWin.pad
        opacity: Math.min(1, aiWin.shownP * 1.4) * aiWin.cardOpacity
        scale: (0.94 + 0.06 * aiWin.shownP) * aiWin.nudgeScale * aiWin.squeeze
        // squeezes toward the edge it is pressed against; drops in from the top otherwise
        transformOrigin: aiWin.squeeze < 0.999 ? (aiWin.hintSide === 0 ? Item.Left : Item.Right) : Item.Top
        transform: Translate { y: (1 - aiWin.shownP) * -22 }

        // lifts the card off whatever is under it (analytic: one quad, no blur pass)
        RectangularShadow {
            anchors.fill: parent
            anchors.topMargin: 6
            radius: aiWin.cardRadius
            blur: 26
            spread: -2
            color: "#8c000000"
        }

        // Same fill as the island body, so it reads as a piece of the island
        Rectangle {
            id: surface
            anchors.fill: parent
            radius: aiWin.cardRadius
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Backend.theme.fillStart || Backend.theme.island || "#08080a" }
                GradientStop { position: 1.0; color: Backend.theme.fillEnd || Backend.theme.island || "#08080a" }
            }

            // the hairline lies on the fill (a Rectangle's own border is cut out of its fill: see-
            // through, it showed the desktop behind the window)
            Rectangle {
                anchors.fill: parent
                radius: aiWin.cardRadius
                color: "transparent"
                border.width: 1
                border.color: dropZone.containsDrag ? (Backend.theme.accent || "#0a84ff") : (Backend.theme.hairline || "#22ffffff")
                Behavior on border.color { ColorAnimation { duration: Motion.fast } }
            }
        }

        // the island's glass sheen along the top, following the corners
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: aiWin.cardRadius - 1
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#10ffffff" }
                GradientStop { position: Math.min(1, 10 / Math.max(1, card.height)); color: "#00ffffff" }
            }
        }

        // "let go to tuck it here"
        TuckHint {
            anchors.fill: parent
            anchors.topMargin: aiWin.cardRadius
            anchors.bottomMargin: aiWin.cardRadius
            edge: aiWin.hintSide
            opacity: aiWin.hintShown
        }

        // Header and thread: the part that rides in the morph as a picture (see snapThen)
        Item {
            id: content
            anchors.fill: parent

            // Header: drag handle + title + dock + close
            Item {
                id: header
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 40
                z: 5

                MouseArea {
                    anchors.fill: parent
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: aiWin.dragStart()
                    onPositionChanged: if (pressed) aiWin.dragMove()
                    onReleased: aiWin.dragEnd()
                    onCanceled: aiWin.dragEnd()
                    onDoubleClicked: aiWin.closeWindow(true)
                }

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 18
                        radius: 9
                        color: (Backend.ai && Backend.ai.brandColor) || "#d97757"
                        Behavior on color { ColorAnimation { duration: Motion.slow } }
                        FluentIcon {
                            anchors.centerIn: parent
                            glyph: "ai"
                            iconSize: 10
                            iconColor: "#ffffff"
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "AI chat"
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Backend.theme.text || "#f5f5f7"
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    IconButton {
                        size: 26
                        iconSize: 12
                        glyph: "dock"
                        tooltipText: "Back to island"
                        tooltipAlign: 1
                        onClicked: aiWin.closeWindow(true)
                    }
                    IconButton {
                        size: 26
                        iconSize: 11
                        glyph: "close"
                        tooltipText: "Close"
                        tooltipAlign: 1
                        hoverBg: Backend.theme.redSoft || "#2eff453a"
                        hoverIconColor: Backend.theme.red || "#ff453a"
                        onClicked: aiWin.closeWindow(false)
                    }
                }
            }

            AiPage {
                id: chat
                floating: true
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: header.bottom
                anchors.bottom: parent.bottom
            }
        }

        // Images dropped anywhere on the window join the next message
        DropArea {
            id: dropZone
            anchors.fill: parent
            onEntered: function(drag) {
                if (drag.hasUrls) drag.accept(Qt.CopyAction)
            }
            onDropped: function(drop) {
                if (!drop.hasUrls) return
                var list = []
                for (var i = 0; i < drop.urls.length; ++i) list.push(drop.urls[i].toString())
                Backend.dispatch("ai:attachPaths", { paths: list })
                drop.accept(Qt.CopyAction)
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: 6
            radius: 14
            z: 10
            visible: opacity > 0.01
            opacity: dropZone.containsDrag ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            color: Backend.theme.accentSoft || "#330a84ff"
            border.width: 2
            border.color: Backend.theme.accent || "#0a84ff"
            Text {
                anchors.centerIn: parent
                text: "Drop images to attach"
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Backend.theme.text || "#f5f5f7"
            }
        }
    }

    // Resize from every edge but the top (that's the drag handle) and from the bottom corners
    component Grip: MouseArea {
        property int edges: 0
        hoverEnabled: true
        onPressed: aiWin.startSystemResize(edges)
    }
    Grip {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.topMargin: aiWin.pad + 40
        anchors.bottom: parent.bottom
        anchors.bottomMargin: aiWin.pad + 14
        width: aiWin.pad + 4
        edges: Qt.LeftEdge
        cursorShape: Qt.SizeHorCursor
    }
    Grip {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: aiWin.pad + 40
        anchors.bottom: parent.bottom
        anchors.bottomMargin: aiWin.pad + 14
        width: aiWin.pad + 4
        edges: Qt.RightEdge
        cursorShape: Qt.SizeHorCursor
    }
    Grip {
        anchors.left: parent.left
        anchors.leftMargin: aiWin.pad + 14
        anchors.right: parent.right
        anchors.rightMargin: aiWin.pad + 14
        anchors.bottom: parent.bottom
        height: aiWin.pad + 4
        edges: Qt.BottomEdge
        cursorShape: Qt.SizeVerCursor
    }
    Grip {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: aiWin.pad + 14
        height: aiWin.pad + 14
        edges: Qt.RightEdge | Qt.BottomEdge
        cursorShape: Qt.SizeFDiagCursor
    }
    Grip {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        width: aiWin.pad + 14
        height: aiWin.pad + 14
        edges: Qt.LeftEdge | Qt.BottomEdge
        cursorShape: Qt.SizeBDiagCursor
    }

    // The tucked state: a slim "AI chat" tab on the screen edge
    EdgeTabWindow {
        id: tab
        kind: "ai"
        unread: aiWin.unread
        morph: aiWin.morph
        onOpenRequested: aiWin.untuck()
        onSlid: function(faceX, faceY) {
            if (aiWin.morph) aiWin.morph.noteTab("ai", { x: faceX, y: faceY, w: tab.faceW, h: tab.faceH }, aiWin.tuckEdge)
            Backend.dispatch("ai:tuck", { edge: aiWin.tuckEdge, x: faceX, y: faceY })
        }
    }
}
