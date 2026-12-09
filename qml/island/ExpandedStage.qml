import QtQuick
import QtQuick.Effects
import "../components"
import "../pages"
import ".." // PageDock

// Stage C of the island: the open island's pages carousel, with drag-to-slide, the edge
// hover zones and the PageDock. A fixed `expStageW x expStageH` anchored at top-center, so
// layouts never squash or reflow while the island morphs open / closed.
// `win` is the island window (its springs, metrics and page state).
Item {
    required property var win
    // Home, for the clock that flies into the closed pill (built at start: never lazy)
    readonly property Item homePage: homeSlot.item
    id: expandedStage
    // One page's place in the carousel. `rel` is how far it is from the page on screen (0 = on
    // screen, ±1 = a whole page away), driven by the carousel's spring. Settings → Mouse &
    // animation picks the look (the `pages` moment's style):
    //   slide  pages glide sideways, shrinking and fading a little
    //   fade   they stay in place and cross-fade
    //   stack  the next page slides in over this one, which drifts back a little and dims
    //   zoom   this one grows and fades through as the next one grows into place
    // (Inline components can't see this file's ids: the island comes in as `win`.)
    //
    // Built when first needed, not at start (only Home is): a page is built as soon as the open
    // island is on it or next to it (on it: at once; next to it: across frames). Then it stays.
    // Building every page at start made the island's first frame ~350 ms later.
    // A page other than Home is named by its file (`url`), not written inline, so it isn't even
    // compiled until then (or until the background preload compiles it, below): inline, every
    // page was compiled at start, ~100 ms on the first start after an update (an empty cache).
    component PageSlot: Item {
        id: slot
        required property string key
        required property var win
        // Home: written inline (built at start anyway)
        property Component page
        // the others: their file, relative to this one
        property url url
        // Home: built at start, at once
        property bool eager: false
        readonly property Item item: ld.item
        readonly property real rel: win.pageRelativeOffset(key)
        readonly property real dist: Math.min(1.0, Math.abs(rel))
        readonly property string look: Motion.pageTransition
        visible: Math.abs(rel) < 0.999
        width: parent ? parent.width : 0
        height: parent ? parent.height : 0
        x: {
            if (look === "fade" || look === "zoom") return 0
            if (look === "stack" && rel < 0) return Math.round(rel * width * 0.3)
            return Math.round(rel * width)
        }
        scale: {
            if (look === "zoom") return rel < 0 ? 1.0 + 0.08 * dist : 1.0 - 0.1 * dist
            if (look === "stack") return rel < 0 ? 1.0 - 0.05 * dist : 1.0
            return 1.0 - (look === "fade" ? 0.035 : 0.055) * dist
        }
        // Pages have no background of their own (the island draws it), so a page passing over or
        // through another would show both: the one underneath / leaving fades out early (gone by
        // about two thirds of the way) instead.
        opacity: {
            if (look === "stack") return rel < 0 ? Math.max(0.0, 1.0 - 1.5 * dist) : 1.0
            // zoom fades through: the old page is gone before half-way, the new one comes in after
            if (look === "zoom") return Math.max(0.0, 1.0 - (rel < 0 ? 2.2 : 1.4) * dist)
            if (look === "slide") return Math.max(0.0, 1.0 - 0.58 * dist)
            return Math.max(0.0, 1.0 - 1.25 * dist)
        }
        // the page arriving is drawn over the one leaving (stack: the one on the right, always)
        z: look === "stack" ? (rel >= 0 ? 2.0 - dist : 1.0 - dist) : 1.0 - dist

        // Wanted from the moment the open island is on it (at once: a hotkey may focus its input
        // right after) or beside it (checked again a moment later: while one island update is applied,
        // `isExpanded` can flip before `currentPage` does, and the old page's neighbours would be
        // built for nothing). Never let go.
        property bool wanted: eager
        readonly property bool onIt: win.isExpanded && win.currentPage === key
        readonly property bool beside: win.isExpanded && Math.abs(rel) < 1.5
        // How it's built and kept (IslandWindow.pageLoad: its default, the user's `pages:build`,
        // `release`, `precompile` over it; docs/extensions/performance.md):
        //   build   "near": when the island is on it or next to it · "visit": only when on it ·
        //           "start": as the island starts
        //   release let go that many seconds after it was last on screen (0: kept)
        readonly property var load: win.pageLoad(key)
        function besideStill() { if (beside && load.build !== "visit") wanted = true }
        onOnItChanged: {
            if (onIt) {
                wanted = true
                letGo.stop()
            } else if (wanted) {
                holdThenLetGo()
            }
        }
        onBesideChanged: if (beside && load.build !== "visit") Qt.callLater(besideStill)
        onLoadChanged: if (load.build === "start") wanted = true
        Component.onCompleted: if (onIt || load.build === "start") wanted = true
        function holdThenLetGo() {
            if (!eager && load.release > 0 && load.build !== "start") letGo.restart()
        }
        Timer {
            id: letGo
            interval: Math.max(1, slot.load.release) * 1000
            onTriggered: {
                // still looked at, or right beside the page that is: later
                if (slot.onIt || slot.beside) { restart(); return }
                if (slot.eager || slot.load.release <= 0 || slot.load.build === "start") return
                slot.wanted = false
                if (slot.extId !== "") ld.source = ""
            }
        }

        // An extension's page (`extId`): built with its `ext` object (its API), and built again
        // from disk when its files change (`rev` goes up: a development folder was saved into).
        property string extId: ""
        property int rev: 0
        // from a development folder: never compiled ahead (a kept copy would stop its reloads)
        property bool dev: false
        // its files are about to be read again (the stage forgets its compiled copy)
        signal reloading()
        ExtContext {
            id: extCtx
            extId: slot.extId
            onScreen: slot.onIt
        }
        function buildExt() {
            // (after a reload the file's address says which one, so Qt reads it afresh)
            if (slot.extId !== "" && slot.wanted && slot.url.toString() !== "")
                ld.setSource(slot.rev > 0 ? slot.url + "?rev=" + slot.rev : slot.url, { ext: extCtx })
        }
        onWantedChanged: {
            if (wanted && extId !== "") Qt.callLater(buildExt)
            // built ahead (beside it, at start) but not looked at: its `release` counts from now
            if (wanted && !onIt) holdThenLetGo()
        }
        onRevChanged: {
            if (extId === "") return
            slot.reloading()
            if (ld.source.toString() === "") return
            ld.source = ""
            rebuildSoon.restart()
        }
        // the old page is let go a moment after it's taken down: only then can its compiled files
        // be forgotten (the extension's other files with it), and the page built from disk again
        Timer {
            id: rebuildSoon
            interval: 80
            onTriggered: {
                Backend.reloadQml()
                slot.buildExt()
            }
        }

        Loader {
            id: ld
            anchors.fill: parent
            active: slot.wanted
            // the page being opened: now (a hotkey may focus its input right after); others: across
            // frames, compiled off this thread, without a hitch
            asynchronous: !slot.eager && slot.win.currentPage !== slot.key && slot.load.async !== false
            sourceComponent: slot.page
            // (an extension's page is set by buildExt, with its `ext`)
            source: slot.extId === "" ? slot.url : ""
            // built while on screen: eases in rather than popping
            property real appear: 1
            opacity: appear
            NumberAnimation { id: appearAnim; target: ld; property: "appear"; from: 0; to: 1; duration: Motion.fast; easing.type: Motion.enter }
            onLoaded: if (slot.visible && asynchronous && Motion.on) appearAnim.restart()
        }
        // An extension's page: why it didn't build, and debug mode's reload button
        // (components/ExtOverlay.qml, by file: the island's own pages never compile it)
        Loader {
            anchors.fill: parent
            z: 5
            active: slot.extId !== "" && slot.wanted
                && (ld.status === Loader.Error || (Backend.extensions || ({})).debug === true)
            source: active ? "../components/ExtOverlay.qml" : ""
            onLoaded: {
                item.extId = Qt.binding(function() { return slot.extId })
                item.source = Qt.binding(function() { return ld.source.toString() })
                item.failed = Qt.binding(function() { return ld.status === Loader.Error })
            }
        }
    }

    // The background preload: a few seconds after start, the pages not compiled yet are compiled
    // one at a time, off this thread (in dock order), so a first visit only builds the page:
    // ~2–14 ms, about a frame. They're compiled, not built: building them ahead held ~20 MB (compiled, ~8 MB) for pages
    // you might never open, to save that frame. Off (Settings → Advanced, `pages:preload`): a page is
    // compiled the first time you go to it.
    readonly property var slots: [homeSlot, mediaSlot, calendarSlot, notificationsSlot, aiSlot, timerSlot, todoSlot, shelfSlot, systemSlot, gamesSlot]
    // the compiled pages, kept so Qt keeps them (a Loader given the same file then reuses them)
    property var compiled: ({})
    // the island's pages and the extensions' (those being written aren't compiled ahead)
    function allSlots() {
        var out = slots.slice()
        for (var i = 0; i < extSlots.count; ++i) {
            var s = extSlots.itemAt(i)
            if (s && !s.dev) out.push(s)
        }
        return out
    }
    // an extension's files are read again: its compiled copy goes, so the reload isn't held back
    function forgetCompiled(key) {
        if (compiled[key]) {
            compiled[key].destroy()
            delete compiled[key]
        }
    }
    function preloadNext() {
        var order = win.pagesList
        var all = allSlots()
        for (var i = 0; i < order.length; ++i) {
            var k = order[i].key
            for (var j = 0; j < all.length; ++j) {
                var sl = all[j]
                // (`precompile: off` pages are compiled when first visited)
                if (sl.key !== k || sl.wanted || sl.url.toString() === "" || compiled[k] || sl.load.preload === false) continue
                compiled[k] = Qt.createComponent(sl.url, Component.Asynchronous)
                preloadTimer.interval = 300
                preloadTimer.restart()
                return
            }
        }
    }
    Timer {
        id: preloadTimer
        interval: 3000
        running: Backend.settings.PagePreload !== false
        onTriggered: expandedStage.preloadNext()
    }

    readonly property bool active: win.isExpanded && win.overlayMode === ""
    width: win.expStageW
    height: win.expStageH
    anchors.top: parent.top
    anchors.horizontalCenter: parent.horizontalCenter
    visible: opacity > 0.01
    opacity: active ? 1.0 : 0.0
    // follows the body spring both ways (a hard snap to 0.95 on close made the page jump)
    scale: Math.max(0.9, Math.min(1.0, win.bodyW / Math.max(1.0, width)))

    Behavior on opacity {
        NumberAnimation {
            duration: expandedStage.active ? Motion.ms(220) : Motion.ms(115)
            easing.type: Motion.enter
        }
    }

    // Interactive Horizontal Drag-to-Slide Across Pages
    DragHandler {
        id: carouselDrag
        enabled: expandedStage.active
            && win.pagesList.length > 1
            && !(win.currentPage === "games" && (Backend.games.activeGame || "") !== "")
        xAxis.enabled: true
        yAxis.enabled: false
        dragThreshold: 12
        grabPermissions: PointerHandler.TakeOverForbidden
        target: null

        property real prevX: 0
        property double prevMs: 0
        property real dragVelPx: 0

        onActiveChanged: {
            if (active) {
                win.pageDragging = true
                win.jumpFromKey = ""
                win.jumpToKey = ""
                win.dragStartPg = win.pgVal
                prevX = centroid.position.x
                prevMs = Date.now()
                dragVelPx = 0
                Backend.dispatch("island:pin")
            } else if (win.pageDragging) {
                win.pageDragging = false
                var w = Math.max(180, expandedStage.width)
                var projected = win.pgVal - (dragVelPx / w) * 0.16
                var targetIdx = Math.round(projected)
                if (Math.abs(targetIdx - Math.round(win.dragStartPg)) > 1) {
                    targetIdx = Math.round(win.dragStartPg) + (targetIdx > win.dragStartPg ? 1 : -1)
                }
                var n = win.pagesList.length
                var stepDelta = targetIdx - Math.round(win.dragStartPg)
                if (stepDelta !== 0 && n > 1) {
                    Backend.dispatch("page:step", { value: stepDelta > 0 ? 1 : -1, swipe: false })
                }
                win.kickSprings()
            }
        }

        onCentroidChanged: {
            if (!active) return
            var nowMs = Date.now()
            var dt = Math.max(0.004, (nowMs - prevMs) * 0.001)
            var curX = centroid.position.x
            dragVelPx = 0.65 * ((curX - prevX) / dt) + 0.35 * dragVelPx
            prevX = curX
            prevMs = nowMs

            var dx = centroid.position.x - centroid.pressPosition.x
            var rawPg = win.dragStartPg - dx / Math.max(180, expandedStage.width)
            var n = win.pagesList.length
            if (Backend.settings.LoopPages === false && n > 0) {
                if (rawPg < 0) rawPg = rawPg * 0.28
                if (rawPg > n - 1) rawPg = (n - 1) + (rawPg - (n - 1)) * 0.28
            }
            win.pgVal = rawPg
            win.pgVel = 0
        }
    }

    // Sliding Pages Viewport
    Item {
        id: pageStage
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: pageDock.top
        clip: true

        // Each page in its slot (PageSlot, above): it glides or cross-fades as the carousel moves
        PageSlot { id: homeSlot; key: "home"; win: expandedStage.win; eager: true; page: Component { HomePage {} } }
        PageSlot { id: mediaSlot; key: "media"; win: expandedStage.win; url: "../pages/MediaPage.qml" }
        PageSlot { id: calendarSlot; key: "calendar"; win: expandedStage.win; url: "../pages/CalendarPage.qml" }
        PageSlot { id: notificationsSlot; key: "notifications"; win: expandedStage.win; url: "../pages/NotificationsPage.qml" }
        PageSlot { id: aiSlot; key: "ai"; win: expandedStage.win; url: "../pages/AiPage.qml" }
        PageSlot { id: timerSlot; key: "timer"; win: expandedStage.win; url: "../pages/TimerPage.qml" }
        PageSlot { id: todoSlot; key: "todo"; win: expandedStage.win; url: "../pages/TodoPage.qml" }
        PageSlot { id: shelfSlot; key: "shelf"; win: expandedStage.win; url: "../pages/ShelfPage.qml" }
        PageSlot { id: systemSlot; key: "system"; win: expandedStage.win; url: "../pages/SystemPage.qml" }
        PageSlot { id: gamesSlot; key: "games"; win: expandedStage.win; url: "../pages/GamesPage.qml" }
        // the loaded extensions' pages (docs/extensions/pages.md), after the island's own. By count, not by
        // the slice's array: a re-published slice (an extension keeping something) rebuilds nothing.
        Repeater {
            id: extSlots
            model: ((Backend.extensions || ({})).pages || []).length
            PageSlot {
                required property int index
                readonly property var info: ((Backend.extensions || ({})).pages || [])[index] || ({})
                key: info.key || ""
                win: expandedStage.win
                url: info.url || ""
                extId: info.key || ""
                rev: info.rev || 0
                dev: info.dev === true
                onReloading: expandedStage.forgetCompiled(key)
            }
        }

        // Subtle Left / Right Hover Edge Chevrons for 1-Click Mouse Page Navigation
        Item {
            id: leftEdgeZone
            visible: win.pagesList.length > 1
                && !(win.currentPage === "games" && (Backend.games.activeGame || "") !== "")
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 24
            height: 64
            z: 10

            HoverHandler { id: leftEdgeHover }

            Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: 3
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                height: 36
                radius: 9
                opacity: leftEdgeHover.hovered ? 0.95 : 0.0
                scale: leftEdgeMa.pressed ? 0.90 : (leftEdgeHover.hovered ? 1.0 : 0.85)
                // bare chevron: the rectangle only keeps the hit area, no button chrome
                color: "transparent"

                Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.enter } }
                Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }

                FluentIcon {
                    anchors.centerIn: parent
                    glyph: "\uE76B"
                    iconSize: 13
                    iconColor: Backend.theme.text || "#f5f5f7"
                }

                MouseArea {
                    id: leftEdgeMa
                    anchors.fill: parent
                    enabled: leftEdgeHover.hovered
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Backend.dispatch("page:step", { value: -1, swipe: false })
                }
            }
        }

        Item {
            id: rightEdgeZone
            visible: win.pagesList.length > 1
                && !(win.currentPage === "games" && (Backend.games.activeGame || "") !== "")
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 24
            height: 64
            z: 10

            HoverHandler { id: rightEdgeHover }

            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: 3
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                height: 36
                radius: 9
                opacity: rightEdgeHover.hovered ? 0.95 : 0.0
                scale: rightEdgeMa.pressed ? 0.90 : (rightEdgeHover.hovered ? 1.0 : 0.85)
                // bare chevron: the rectangle only keeps the hit area, no button chrome
                color: "transparent"

                Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.enter } }
                Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }

                FluentIcon {
                    anchors.centerIn: parent
                    glyph: "\uE76C"
                    iconSize: 13
                    iconColor: Backend.theme.text || "#f5f5f7"
                }

                MouseArea {
                    id: rightEdgeMa
                    anchors.fill: parent
                    enabled: rightEdgeHover.hovered
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Backend.dispatch("page:step", { value: 1, swipe: false })
                }
            }
        }
    }

    PageDock {
        id: pageDock
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        carouselPos: win.pgVal
    }
}

