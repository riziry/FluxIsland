import QtQuick
import "components"
import QtQuick.Window

// An extension's floating window (its manifest's `float`): the island's card around the extension's
// own QML. Drag it by its header; push it past a screen's outer edge (or fling it there) and it
// tucks into a slim tab on that edge, which a click or a pull brings back. It remembers where it
// was and whether it was tucked. Made by Main.qml only while it's open: a window costs its own
// render thread and graphics memory.
//
// The moves are the floating To-do window's (TodoFloatWindow.qml), without its hand-off morph: an
// extension's window fades in and out where it is.
Window {
    id: win
    // whose window it is (the extension's id), and the slice's entry for it
    property string extKey: ""
    readonly property var info: {
        var fs = (Backend.extensions || ({})).floats || []
        for (var i = 0; i < fs.length; ++i)
            if (fs[i].id === extKey) return fs[i]
        return ({})
    }
    property var island: null
    readonly property string extId: info.id || ""
    readonly property string kind: "ext:" + extId

    readonly property bool motionOn: Motion.scale > 0.01
    property bool placed: false
    property bool closing: false
    property real cardOpacity: 1.0
    property real cardScale: 1.0
    property bool tucked: false
    property int tuckEdge: 1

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
    property int armedEdge: -1
    property int hintSide: 1
    property real squeeze: armedEdge >= 0 ? 0.97 : 1.0
    Behavior on squeeze { NumberAnimation { duration: Motion.ms(170); easing.type: Motion.enter } }
    property real hintShown: armedEdge >= 0 ? 1.0 : 0.0
    Behavior on hintShown { NumberAnimation { duration: Motion.ms(170); easing.type: Motion.enter } }

    width: 320
    height: 380
    minimumWidth: 200
    minimumHeight: 160
    visible: false
    color: "transparent"
    objectName: "extFloatWindow"
    title: content.item && content.item.title ? content.item.title : (info.title || "")
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    transientParent: null

    function dur(ms) { return Motion.ms(ms, 60) }

    // its API, as the extension's page gets it; "on screen" while it's out (not tucked)
    ExtContext {
        id: ctx
        extId: win.extId
        onScreen: win.visible && !win.tucked
    }

    Component.onCompleted: {
        var w = info.w || 320
        var h = info.h || 380
        var px = info.x !== undefined ? info.x : -1
        var py = info.y !== undefined ? info.y : -1
        var ic = island ? island.bodyGlobalRect() : null
        var home = ic ? Backend.screenInfoAt(ic.x + ic.w * 0.5, ic.y + 4)
                      : Backend.screenInfoAt(Screen.virtualX + 10, Screen.virtualY + 10)
        var savedOk = false
        if (!(px === -1 && py === -1)) {
            var at = Backend.screenInfoAt(px + 40, py + 12)
            savedOk = px + 40 >= at.ax && px + 40 <= at.ax + at.aw && py + 12 >= at.ay && py + 12 <= at.ay + at.ah
        }
        var area = savedOk ? Backend.screenInfoAt(px + 40, py + 12) : home
        w = Math.min(w, area.aw - 16)
        h = Math.min(h, area.ah - 16)
        if (!savedOk) {
            // first time: near the top-right of the island's screen
            px = area.ax + area.aw - w - 24
            py = area.ay + 96
        }
        width = w
        height = h
        x = px
        y = py
        buildContent()
        if (info.tucked === true) {
            restoreTab()
            placed = true
            return
        }
        if (motionOn) {
            cardOpacity = 0
            cardScale = 0.96
            fadeIn.start()
        }
        visible = true
        placed = true
    }
    onVisibleChanged: if (visible) Backend.registerAuxWindow(win.kind, win)

    // the extension's QML, with its `ext`; built again from disk when its files change
    function buildContent() {
        if ((info.url || "") !== "") content.setSource(rev > 0 ? info.url + "?rev=" + rev : info.url, { ext: ctx })
    }
    readonly property int rev: info.rev || 0
    onRevChanged: {
        if (!placed) return
        content.source = ""
        rebuildSoon.restart()
    }
    // (the old content is let go a moment later: only then can its compiled files be forgotten)
    Timer {
        id: rebuildSoon
        interval: 80
        onTriggered: {
            Backend.reloadQml()
            win.buildContent()
        }
    }

    function close() {
        if (closing) return
        closing = true
        if (geomSave.running) {
            geomSave.stop()
            saveGeom()
        }
        if (motionOn && !tucked) {
            fadeOut.start()
        } else {
            Backend.dispatch("ext:" + extId + ":float", false)
        }
    }

    // ---- dragging, edge push and fling (as the floating To-do) --------------------------------------
    function dragStart() {
        if (closing || tucked || cardOpacity < 0.99) return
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
        var info = Backend.screenInfoAt(c.x, c.y)
        var left = info.ax
        var right = info.ax + info.aw
        var arm = -1
        var canTuck = win.info.tuck !== false
        if (info.leftOpen && nx < left) {
            if (canTuck && left - nx >= Math.max(6, Math.min(28, pressGX - pressWX - 4))) arm = 0
            nx = left
        } else if (info.rightOpen && nx + width > right) {
            if (canTuck && nx + width - right >= Math.max(6, Math.min(28, pressWX + width - pressGX - 4))) arm = 1
            nx = right - width
        }
        ny = Math.max(info.ay, Math.min(info.ay + info.ah - 38, ny))
        x = Math.round(nx)
        y = Math.round(ny)
        if (arm >= 0) hintSide = arm
        armedEdge = arm
    }
    function dragEnd() {
        if (!dragging) return
        dragging = false
        var c = Backend.cursorPos()
        var edge = armedEdge
        armedEdge = -1
        var moving = (Date.now() - lastT) < 70
        var vx = moving ? velX : 0
        var vy = moving ? velY : 0
        var info = Backend.screenInfoAt(c.x, c.y)
        if (edge < 0 && win.info.tuck !== false) edge = flingEdge(vx, vy, c, info)
        if (edge >= 0) tuckTo(edge, info)
    }
    function flingEdge(vx, vy, c, info) {
        var speed = Math.abs(vx)
        if (speed < 1300 || speed < Math.abs(vy) * 1.2) return -1
        var toward = vx > 0 ? 1 : 0
        var travelled = (c.x - pressGX) * (toward === 1 ? 1 : -1)
        if (travelled < 90) return -1
        if (toward === 1 && !info.rightOpen) return -1
        if (toward === 0 && !info.leftOpen) return -1
        var gap = toward === 1 ? info.ax + info.aw - (x + width) : x - info.ax
        return gap <= speed * 0.32 ? toward : -1
    }
    function tabRectOn(edge, info, centerY) {
        var fw = tab.faceW, fh = tab.faceH
        var ty = Math.max(info.ay + 8, Math.min(info.ay + info.ah - fh - 8, Math.round(centerY - fh * 0.5)))
        var tx = edge === 1 ? info.ax + info.aw - fw : info.ax
        return { x: tx, y: ty, w: fw, h: fh }
    }
    function tuckTo(edge, info) {
        var tr = tabRectOn(edge, info, y + height * 0.5)
        tucked = true
        tuckEdge = edge
        geomSave.stop()
        tab.place(edge, tr)
        cardOpacity = 0
        visible = false
        tab.showNow()
        Backend.dispatch("ext:" + extId + ":tuck", { edge: edge, x: tr.x, y: tr.y })
    }
    function restoreTab() {
        var e = info.edge === 0 ? 0 : 1
        var tx = info.tabX !== undefined ? info.tabX : -1
        var ty = info.tabY !== undefined ? info.tabY : -1
        var known = !(tx === -1 && ty === -1)
        var si = known ? Backend.screenInfoAt(tx + tab.faceW * 0.5, ty + tab.faceH * 0.5)
                       : Backend.screenInfoAt(x + width * 0.5, y + height * 0.5)
        var r = tabRectOn(e, si, known ? ty + tab.faceH * 0.5 : y + height * 0.5)
        tucked = true
        tuckEdge = e
        cardOpacity = 0
        tab.place(e, r)
        tab.showNow()
    }
    function untuck() {
        if (!tucked || closing) return
        var fr = tab.visualFaceRect()
        var si = Backend.screenInfoAt(fr.x + fr.w * 0.5, fr.y + fr.h * 0.5)
        var nx = tuckEdge === 1 ? si.ax + si.aw - width - 16 : si.ax + 16
        var ny = Math.max(si.ay + 8, Math.min(si.ay + si.ah - height - 8, Math.round(fr.y + fr.h * 0.5 - height * 0.5)))
        placed = false
        x = nx
        y = ny
        placed = true
        tucked = false
        tab.hideAfterBlank()
        cardScale = 0.96
        cardOpacity = 0
        visible = true
        if (motionOn) fadeIn.restart()
        else cardOpacity = 1
        Backend.dispatch("ext:" + extId + ":untuck", {})
        saveGeom()
    }

    ParallelAnimation {
        id: fadeIn
        NumberAnimation { target: win; property: "cardScale"; from: 0.96; to: 1.0; duration: win.dur(260); easing.type: Motion.enter }
        NumberAnimation { target: win; property: "cardOpacity"; from: 0.0; to: 1.0; duration: win.dur(200); easing.type: Motion.enter }
    }
    SequentialAnimation {
        id: fadeOut
        ParallelAnimation {
            NumberAnimation { target: win; property: "cardScale"; to: 0.94; duration: win.dur(170); easing.type: Motion.exit }
            NumberAnimation { target: win; property: "cardOpacity"; to: 0.0; duration: win.dur(170); easing.type: Motion.exit }
        }
        ScriptAction { script: Backend.dispatch("ext:" + win.extId + ":float", false) }
    }

    onXChanged: if (placed && !tucked) geomSave.restart()
    onYChanged: if (placed && !tucked) geomSave.restart()
    onWidthChanged: if (placed && !tucked) geomSave.restart()
    onHeightChanged: if (placed && !tucked) geomSave.restart()
    function saveGeom() {
        Backend.dispatch("ext:" + extId + ":floatGeom", { x: win.x, y: win.y, w: win.width, h: win.height })
    }
    Timer {
        id: geomSave
        interval: 350
        onTriggered: win.saveGeom()
    }

    // ---- the card ------------------------------------------------------------------------------
    Item {
        id: card
        anchors.fill: parent
        opacity: win.cardOpacity
        scale: win.cardScale * win.squeeze
        transformOrigin: win.squeeze < 0.999 ? (win.hintSide === 0 ? Item.Left : Item.Right) : Item.Center

        Rectangle {
            id: surface
            anchors.fill: parent
            radius: 16
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Backend.theme.fillStart || Backend.theme.island || "#08080a" }
                GradientStop { position: 1.0; color: Backend.theme.fillEnd || Backend.theme.island || "#08080a" }
            }
            // (the hairline on the fill: a Rectangle's own border is cut out of its fill)
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: "transparent"
                border.width: 1
                border.color: Backend.theme.hairline || "#22ffffff"
            }
        }
        TuckHint {
            anchors.fill: parent
            anchors.topMargin: 16
            anchors.bottomMargin: 16
            edge: win.hintSide
            opacity: win.hintShown
        }

        Item {
            id: header
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 38
            MouseArea {
                anchors.fill: parent
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                onPressed: win.dragStart()
                onPositionChanged: if (pressed) win.dragMove()
                onReleased: win.dragEnd()
                onCanceled: win.dragEnd()
            }
            Row {
                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.right: reloadBtn.visible ? reloadBtn.left : closeBtn.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                FluentIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "extension"
                    iconSize: 13
                    iconColor: Backend.theme.accent || "#0a84ff"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.title
                    elide: Text.ElideRight
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Backend.theme.text || "#f5f5f7"
                }
            }
            // debug mode (`extensions:debug`): build it again from disk
            IconButton {
                id: reloadBtn
                visible: (Backend.extensions || ({})).debug === true
                anchors.right: closeBtn.left
                anchors.rightMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                size: 24
                iconSize: 11
                glyph: "refresh"
                tooltipText: "Reload"
                onClicked: Backend.dispatch("extensions:reload", win.extId)
            }
            IconButton {
                id: closeBtn
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                size: 24
                iconSize: 11
                glyph: "close"
                hoverBg: Backend.theme.redSoft || "#2eff453a"
                hoverIconColor: Backend.theme.red || "#ff453a"
                onClicked: win.close()
            }
        }

        Loader {
            id: content
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: header.bottom
            anchors.bottom: parent.bottom
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            anchors.bottomMargin: 8
        }
        // its file didn't build: why (components/ExtOverlay.qml, by file: only when it's needed)
        Loader {
            anchors.fill: content
            active: content.status === Loader.Error
            source: active ? "components/ExtOverlay.qml" : ""
            onLoaded: {
                item.what = "window"
                item.chipShown = false
                item.extId = Qt.binding(function() { return win.extId })
                item.source = Qt.binding(function() { return content.source.toString() })
                item.failed = Qt.binding(function() { return content.status === Loader.Error })
            }
        }
    }

    // resize from the right edge, the bottom edge and the corner (unless its manifest says
    // `"resizable": false`)
    readonly property bool resizable: info.resizable !== false
    MouseArea {
        visible: win.resizable
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 38
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 14
        width: 5
        cursorShape: Qt.SizeHorCursor
        onPressed: win.startSystemResize(Qt.RightEdge)
    }
    MouseArea {
        visible: win.resizable
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.bottom: parent.bottom
        height: 5
        cursorShape: Qt.SizeVerCursor
        onPressed: win.startSystemResize(Qt.BottomEdge)
    }
    MouseArea {
        visible: win.resizable
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 14
        height: 14
        cursorShape: Qt.SizeFDiagCursor
        onPressed: win.startSystemResize(Qt.RightEdge | Qt.BottomEdge)
    }

    EdgeTabWindow {
        id: tab
        kind: win.kind
        label: win.title
        glyph: "extension"
        onOpenRequested: win.untuck()
        onSlid: function(faceX, faceY) {
            Backend.dispatch("ext:" + win.extId + ":tuck", { edge: win.tuckEdge, x: faceX, y: faceY })
        }
    }
}
