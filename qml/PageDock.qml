import QtQuick
import "components"

Item {
    id: dock
    height: 40
    property var pages: Backend.island.pages || []
    property string currentPage: Backend.island.currentPage || "home"
    property real carouselPos: 0
    property string hoveredLabel: ""
    property real hoveredCenterX: 0
    readonly property bool motionOn: Motion.scale > 0.01

    readonly property int activeIndex: {
        var list = pages
        for (var i = 0; i < list.length; ++i) {
            if (list[i].key === currentPage) return i
        }
        return 0
    }

    // ---- its width: never past the island ----
    // The track is at most this wide. With more pages than fit (extensions add theirs), the closed
    // tabs first draw closer (30 → 24 px each); past that the row scrolls inside the track, the
    // page you're on kept in view and the ends fading where there's more.
    readonly property real maxTrack: Math.max(120, width - 24)
    readonly property real cellGap: 2
    readonly property real fullCell: 30
    readonly property real minCell: 24
    TextMetrics {
        id: activeMetrics
        font.family: Backend.theme.fontFamily || "Segoe UI"
        font.pixelSize: 11
        font.weight: Font.DemiBold
        text: (dock.pages[dock.activeIndex] || ({})).label || ""
    }
    readonly property real activeCell: 27 + Math.ceil(activeMetrics.advanceWidth) + 9
    // (for the QML smoke test: the track, the scrolling row, a tab)
    readonly property Item trackItem: track
    readonly property Item viewItem: rowView
    function cellAt(i) { return pagesRepeater.itemAt(i) }
    readonly property real cellW: {
        var n = pages.length
        if (n <= 1) return fullCell
        var room = (maxTrack - 8 - activeCell - (n - 1) * cellGap) / (n - 1)
        return Math.max(minCell, Math.min(fullCell, Math.floor(room)))
    }

    WheelHandler {
        property double lastWheelMs: 0
        onWheel: function(event) {
            var nowMs = Date.now()
            if (nowMs - lastWheelMs < 85) {
                event.accepted = true
                return
            }
            lastWheelMs = nowMs
            var dir = event.angleDelta.y > 0 ? -1 : 1
            Backend.dispatch("page:step", { value: dir, swipe: false })
            event.accepted = true
        }
    }

    // Floating Tooltip Pill Above Hovered Inactive Tab
    Rectangle {
        id: tipBubble
        readonly property bool shown: dock.hoveredLabel.length > 0
        visible: opacity > 0.01
        opacity: shown ? 1.0 : 0.0
        x: Math.max(10, Math.min(dock.width - width - 10, dock.hoveredCenterX - width * 0.5))
        y: shown ? -23 : -18
        width: tipTxt.implicitWidth + 18
        height: 22
        radius: 11
        color: Backend.theme.surface || "#121218"
        border.width: 1
        border.color: "#28ffffff"
        z: 20

        Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.enter } }
        Behavior on y { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
        Behavior on x { NumberAnimation { duration: Motion.fast; easing.type: Motion.settle } }

        Text {
            id: tipTxt
            anchors.centerIn: parent
            text: dock.hoveredLabel
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: Backend.theme.text || "#f5f5f7"
        }
    }

    // Centered Studio Glass Navigation Bar (`[ Icons + Sliding Active Pill ]`)
    Row {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -2
        spacing: 6

        // Main Segmented Glass Dock Track
        Rectangle {
            id: track
            height: 30
            width: Math.min(dock.maxTrack, itemsRow.implicitWidth + 8)
            radius: 15
            color: "#10ffffff"
            border.width: 1
            border.color: "#18ffffff"
            anchors.verticalCenter: parent.verticalCenter

            // no width animation of its own: the tab cells already animate, and a second animation chasing
            // them made the track lag its contents.

            // Liquid-Glass Sliding Active Pill Indicator
            //
            // Its two ends travel on their own from where they are drawn to the active tab's ends,
            // each on one animation per page change: the front end leads and the back end follows, so
            // the pill stretches as it goes and draws together as it lands. The goal is read live, so
            // the pill lands on the tab even while that tab is still widening for its label.
            // (It used to have Behaviors on x/width bound to the tab's geometry: the tab widens every
            // frame, each change restarted the Behavior from zero, and the pill stood still until the
            // tab was done, then set off late, so a long label like "Notifications" sat outside it.)
            // the tabs (and the pill under the one you're on): scrolled sideways inside the track when
            // there are more than fit (see maxTrack)
            Flickable {
                id: rowView
                anchors.fill: parent
                anchors.leftMargin: 4
                anchors.rightMargin: 4
                clip: overflow
                contentWidth: itemsRow.implicitWidth
                contentHeight: height
                readonly property bool overflow: itemsRow.implicitWidth > width + 0.5
                interactive: overflow
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds

            Rectangle {
                id: slidingPill
                readonly property Item activeItem: (dock.activeIndex >= 0 && dock.activeIndex < pagesRepeater.count)
                    ? pagesRepeater.itemAt(dock.activeIndex)
                    : null
                // the tab it is heading for (set in retarget(), after the ends' start is read)
                property Item goal: null
                // where each end set off from (track coordinates) and how far along it is (0 → 1, eased)
                property real fromL: 0
                property real fromR: 0
                property real pL: 1
                property real pR: 1
                readonly property real goalL: goal ? itemsRow.x + goal.x : fromL
                readonly property real goalR: goal ? itemsRow.x + goal.x + goal.width : fromR
                readonly property real edgeL: fromL + (goalL - fromL) * pL
                readonly property real edgeR: fromR + (goalR - fromR) * pR

                visible: goal !== null
                x: edgeL
                width: Math.max(height, edgeR - edgeL)
                height: 24
                anchors.verticalCenter: parent.verticalCenter
                radius: 12
                color: Backend.theme.accentSoft || "#300a84ff"
                border.width: 1
                border.color: Backend.theme.accentEdge || "#660a84ff"

                onActiveItemChanged: retarget()
                Component.onCompleted: retarget()

                function retarget() {
                    var to = activeItem
                    // where its ends are drawn right now (still measured to the old goal)
                    var l = edgeL, r = edgeR
                    ends.stop()
                    // snaps while the dock is hidden (opening the island never shows it sailing over),
                    // on the first tab, and with page motion off
                    var animate = to !== null && goal !== null && dock.visible && Motion.enabled("pages")
                    goal = to
                    if (!animate) {
                        pL = 1
                        pR = 1
                        return
                    }
                    fromL = l
                    fromR = r
                    pL = 0
                    pR = 0
                    var right = itemsRow.x + to.x > l
                    lead.property = right ? "pR" : "pL"
                    trail.property = right ? "pL" : "pR"
                    // a page's own curve (config `animations { pages = …, <curve> }`) replaces the
                    // overshoot; the back end lands a beat later either way
                    var own = Motion.curveSet("pages")
                    lead.easing = own ? Motion.curve("pages") : { type: Motion.pop, overshoot: 1.1 }
                    trail.easing = own ? Motion.curve("pages") : { type: Motion.pop, overshoot: 0.6 }
                    lead.duration = Motion.dur("pages", 300, 120)
                    trail.duration = Motion.dur("pages", 440, 160)
                    ends.start()
                }

                ParallelAnimation {
                    id: ends
                    NumberAnimation { id: lead; target: slidingPill; from: 0; to: 1 }
                    NumberAnimation { id: trail; target: slidingPill; from: 0; to: 1 }
                }
            }

            Row {
                id: itemsRow
                x: 0
                anchors.verticalCenter: parent.verticalCenter
                spacing: dock.cellGap

                Repeater {
                    id: pagesRepeater
                    // Count model + lookup by index: the island state is pushed many times a second
                    // (e.g. 20 Hz while music plays on Home), and an array model would rebuild every tab
                    // on each push, resetting hover states and killing animations.
                    model: dock.pages.length
                    delegate: Item {
                        id: cell
                        readonly property var pg: dock.pages[index] || ({})
                        readonly property bool isActive: cell.pg.key === dock.currentPage
                        readonly property bool isHovered: cellMa.containsMouse
                        // a screen reader reads the dock as the island's page tabs
                        Accessible.role: Accessible.PageTab
                        Accessible.name: cell.pg.label || cell.pg.key || ""
                        Accessible.checkable: true
                        Accessible.checked: cell.isActive
                        Accessible.focusable: true
                        Accessible.onPressAction: Backend.dispatch("page:go", cell.pg.key)

                        // the icon of the page we just landed on gives a small pop
                        onIsActiveChanged: if (isActive && dock.motionOn) iconPop.restart()

                        height: 24
                        // the icon keeps its place (where it sits in a closed tab) and the label
                        // follows it, so a tab opens from its icon outwards
                        width: isActive ? (27 + Math.ceil(tabLabel.implicitWidth) + 9) : dock.cellW
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on width { enabled: dock.visible; NumberAnimation { duration: Motion.slow; easing.type: Motion.settle } }

                        // Subtle hover highlight on inactive tabs
                        Rectangle {
                            anchors.fill: parent
                            radius: 12
                            opacity: !cell.isActive && cell.isHovered ? 1 : 0
                            color: "#16ffffff"
                            Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.enter } }
                        }

                        // clipped: a label is revealed as its tab widens (and hidden as it closes),
                        // never drawn over the tabs beside it
                        Item {
                            anchors.fill: parent
                            clip: true

                            Item {
                                id: tabRow
                                anchors.fill: parent
                                scale: cellMa.pressed ? 0.88 : (!cell.isActive && cell.isHovered ? 1.08 : 1.0)

                                Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }

                                FluentIcon {
                                    id: tabIcon
                                    // (centred in a closed tab that drew closer; where the label starts from in an open one)
                                    x: cell.isActive ? 9 : Math.min(9, Math.round((dock.cellW - 13) / 2))
                                    Behavior on x { enabled: dock.visible; NumberAnimation { duration: Motion.slow; easing.type: Motion.settle } }
                                    // unread (the notification center): a dot on the icon
                                    Rectangle {
                                        visible: (cell.pg.badge || 0) > 0
                                        x: parent.width - 3
                                        y: -2
                                        width: 6
                                        height: 6
                                        radius: 3
                                        color: Backend.theme.red || "#ff453a"
                                        border.width: 1
                                        border.color: Backend.theme.island || "#000000"
                                    }
                                    glyph: cell.pg.glyph || "home"
                                    iconSize: 13
                                    strokeWeight: cell.isActive ? 2.2 : 1.9
                                    iconColor: cell.isActive
                                        ? (Backend.theme.accent || "#0a84ff")
                                        : (cell.isHovered ? (Backend.theme.text || "#f5f5f7") : (Backend.theme.text2 || "#99f5f5f7"))
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                // kept (not hidden) when the tab closes: it fades as the tab narrows
                                // over it, and a tab opening fades it in as it slides out of the icon
                                Text {
                                    id: tabLabel
                                    x: cell.isActive ? 27 : 21
                                    opacity: cell.isActive ? 1 : 0
                                    text: cell.pg.label || ""
                                    font.family: Backend.theme.fontFamily || "Segoe UI"
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: Backend.theme.text || "#f5f5f7"
                                    anchors.verticalCenter: parent.verticalCenter

                                    Behavior on x { enabled: dock.visible; NumberAnimation { duration: Motion.slow; easing.type: Motion.settle } }
                                    // keyed on where it's going, not on isActive (binding order)
                                    Behavior on opacity {
                                        id: labelFade
                                        enabled: dock.visible
                                        NumberAnimation {
                                            duration: labelFade.targetValue > 0.5 ? Motion.normal : Motion.fast
                                            easing.type: labelFade.targetValue > 0.5 ? Motion.enter : Motion.exit
                                        }
                                    }
                                }
                            }
                        }

                        SequentialAnimation {
                            id: iconPop
                            NumberAnimation { target: tabIcon; property: "scale"; to: 1.3; duration: Motion.fast; easing.type: Motion.enter }
                            NumberAnimation { target: tabIcon; property: "scale"; to: 1.0; duration: Motion.slow; easing.type: Motion.pop }
                        }

                        MouseArea {
                            id: cellMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: {
                                if (!cell.isActive) {
                                    dock.hoveredLabel = cell.pg.label || ""
                                    var pt = cell.mapToItem(dock, cell.width * 0.5, 0)
                                    dock.hoveredCenterX = pt.x
                                } else {
                                    dock.hoveredLabel = ""
                                }
                            }
                            onPositionChanged: {
                                if (!cell.isActive) {
                                    var pt = cell.mapToItem(dock, cell.width * 0.5, 0)
                                    dock.hoveredCenterX = pt.x
                                }
                            }
                            onExited: {
                                if (dock.hoveredLabel === (cell.pg.label || "")) {
                                    dock.hoveredLabel = ""
                                }
                            }
                            onClicked: {
                                dock.hoveredLabel = ""
                                Backend.dispatch("page:go", cell.pg.key)
                            }
                        }
                    }
                }
            }

                // Keeps the page you're on in view: where its tab will be once it has opened (the
                // tabs before it closed), centred when it can be. Snaps while the dock is hidden;
                // waits while you drag the row yourself.
                function follow() {
                    if (!overflow) { followAnim.stop(); contentX = 0; return }
                    if (dragging || flicking) return
                    var n = dock.pages.length
                    var full = dock.activeCell + (n - 1) * (dock.cellW + dock.cellGap)
                    var at = dock.activeIndex * (dock.cellW + dock.cellGap)
                    var want = Math.max(0, Math.min(full - width, at + dock.activeCell / 2 - width / 2))
                    followAnim.stop()
                    if (!dock.visible || !Motion.enabled("pages")) { contentX = want; return }
                    followAnim.to = want
                    followAnim.duration = Motion.dur("pages", 300, 120)
                    followAnim.start()
                }
                NumberAnimation { id: followAnim; target: rowView; property: "contentX"; easing.type: Motion.settle }
                onOverflowChanged: follow()
                onWidthChanged: follow()
                Component.onCompleted: follow()
                Connections {
                    target: dock
                    function onActiveIndexChanged() { rowView.follow() }
                    function onCellWChanged() { rowView.follow() }
                    function onVisibleChanged() { rowView.follow() }
                }
            }

            // more tabs that way: the row fades into the track's ends
            Repeater {
                model: 2
                Rectangle {
                    id: fade
                    required property int index
                    readonly property bool atRight: index === 1
                    readonly property color base: Backend.theme.island || "#000000"
                    visible: rowView.overflow
                    x: atRight ? parent.width - width - 1 : 1
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: parent.height - 2
                    radius: height / 2
                    opacity: atRight ? (rowView.contentX < rowView.contentWidth - rowView.width - 1 ? 1 : 0)
                                   : (rowView.contentX > 1 ? 1 : 0)
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: fade.atRight ? Qt.rgba(fade.base.r, fade.base.g, fade.base.b, 0) : fade.base }
                        GradientStop { position: 1.0; color: fade.atRight ? fade.base : Qt.rgba(fade.base.r, fade.base.g, fade.base.b, 0) }
                    }
                }
            }
        }
    }
}
