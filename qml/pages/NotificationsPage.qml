import QtQuick
import QtQuick.Layouts
import "../components"
import "../components/listsync.js" as ListSync

// The notification center: app notifications (and calendar reminders, overdue to-dos) the island
// kept, newest first, under the day they came in. Click one to bring its app to the front (a
// reminder opens the Calendar, a to-do the list); × removes it and
// Clear all removes them all (they leave one after another). A message too long for its line
// opens with the chevron, which also offers to clear everything from that app. Whatever was on
// screen for a moment counts as read (the dock's dot and Home's count go).
// Rust: features/notif_center.rs.
Item {
    id: notifPage
    readonly property var nc: Backend.notifications || ({})
    readonly property var items: nc.items || []
    CascadeBeats { id: beats; pageKey: "notifications"; count: 2 }
    readonly property bool motionOn: beats.animScale > 0.01

    // Rows keyed by the note's id: one coming in or going out animates, and the rest make room,
    // instead of the whole list being rebuilt on every push.
    ListModel { id: rows }
    // (rows filled when the page is built come in with the page's cascade, not one by one)
    property bool listReady: false
    onItemsChanged: {
        // (while Clear all is on, the rows going now are already out of sight: no second
        // animation, and `clearing` ends only once they're gone)
        ListSync.sync(rows, items, "id")
        if (items.length === 0 && clearing)
            clearEnd.restart()
    }
    Component.onCompleted: {
        ListSync.sync(rows, items, "id")
        Qt.callLater(function() { notifPage.listReady = true })
    }

    // more than one day in the list: the day headings show (a single day needs none)
    readonly property bool manyDays: items.length > 1 && items[items.length - 1].day !== items[0].day
    // how many notes each app has (a row offers "Clear all from …" when its app has more)
    readonly property var perApp: {
        var m = {}
        for (var i = 0; i < items.length; ++i)
            m[items[i].app] = (m[items[i].app] || 0) + 1
        return m
    }

    // read once it has been seen (not the instant the carousel passes over it)
    readonly property bool onScreen: (Backend.island.expanded || false)
        && (Backend.island.currentPage === "notifications") && ((Backend.island.overlay || "") === "")
    onOnScreenChanged: if (onScreen) seenTimer.restart(); else seenTimer.stop()
    Timer {
        id: seenTimer
        interval: 1500
        onTriggered: if (notifPage.onScreen && (notifPage.nc.unread || 0) > 0) Backend.dispatch("notif:seen")
    }

    // Clear all: the rows leave one after another, then the list empties
    property bool clearing: false
    function clearAll() {
        if (!motionOn || rows.count === 0) {
            Backend.dispatch("notif:clear")
            return
        }
        clearing = true
        clearTimer.interval = Math.min(rows.count, 7) * 35 + Motion.normal + 30
        clearTimer.restart()
    }
    Timer {
        id: clearTimer
        onTriggered: {
            Backend.dispatch("notif:clear")
            clearFallback.restart()
        }
    }
    Timer {
        id: clearEnd
        interval: 60
        onTriggered: {
            clearFallback.stop()
            notifPage.clearing = false
        }
    }
    // (the list normally empties first; this only puts the rows back if it didn't)
    Timer {
        id: clearFallback
        interval: 1200
        onTriggered: notifPage.clearing = false
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 12
        anchors.bottomMargin: 4
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 22
            spacing: 8
            opacity: beats.beat(0)
            transform: Translate { y: beats.lift(0) }

            Text {
                text: "NOTIFICATIONS"
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 10
                font.weight: Font.Bold
                font.letterSpacing: 0.8
                color: Backend.theme.text3 || "#77f5f5f7"
            }
            // "2 new": fades once they've been seen
            Text {
                id: newCount
                Layout.fillWidth: true
                readonly property int unread: notifPage.nc.unread || 0
                property int shownCount: 0
                onUnreadChanged: if (unread > 0) shownCount = unread
                Component.onCompleted: shownCount = unread
                text: shownCount + " new"
                opacity: unread > 0 && !notifPage.clearing ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.normal; easing.type: Motion.enter } }
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: Backend.theme.accent || "#0a84ff"
            }
            PillButton {
                opacity: notifPage.items.length > 0 && !notifPage.clearing ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                pillHeight: 22
                fontSize: 10
                hPad: 9
                glyph: "trash"
                text: "Clear all"
                onClicked: notifPage.clearAll()
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            opacity: beats.beat(1)
            transform: Translate { y: beats.lift(1) }

            // nothing here: a bell that gives a little swing as the list empties
            Column {
                id: emptyState
                anchors.centerIn: parent
                spacing: 8
                readonly property bool shown: notifPage.items.length === 0
                opacity: shown ? 1 : 0
                scale: shown ? 1 : 0.94
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: Motion.normal; easing.type: Motion.enter } }
                Behavior on scale { NumberAnimation { duration: Motion.slow; easing.type: Motion.pop } }
                onShownChanged: if (shown && notifPage.motionOn && notifPage.listReady) bellSwing.restart()

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 42
                    height: 42
                    radius: 21
                    color: "#10ffffff"
                    border.width: 1
                    border.color: "#18ffffff"
                    FluentIcon {
                        id: bellIcon
                        anchors.centerIn: parent
                        transformOrigin: Item.Top
                        glyph: "bell"
                        iconSize: 18
                        iconColor: Backend.theme.text2 || "#aaf5f5f7"
                    }
                }
                SequentialAnimation {
                    id: bellSwing
                    PauseAnimation { duration: Motion.fast }
                    NumberAnimation { target: bellIcon; property: "rotation"; to: -16; duration: Motion.ms(110); easing.type: Motion.enter }
                    NumberAnimation { target: bellIcon; property: "rotation"; to: 12; duration: Motion.ms(170); easing.type: Motion.wave }
                    NumberAnimation { target: bellIcon; property: "rotation"; to: -7; duration: Motion.ms(160); easing.type: Motion.wave }
                    NumberAnimation { target: bellIcon; property: "rotation"; to: 3; duration: Motion.ms(140); easing.type: Motion.wave }
                    NumberAnimation { target: bellIcon; property: "rotation"; to: 0; duration: Motion.ms(170); easing.type: Motion.enter }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No notifications"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Backend.theme.text || "#f5f5f7"
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: notifPage.nc.history === false
                        ? "Keeping them is off: Settings → Notifications"
                        : "Notifications from your apps show up here"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 11
                    color: Backend.theme.text3 || "#66f5f5f7"
                }
            }

            ListView {
                id: list
                anchors.fill: parent
                clip: true
                spacing: 4
                model: rows
                boundsBehavior: Flickable.StopAtBounds

                // the day it came in, above the first note of each day
                section.property: "day"
                section.criteria: ViewSection.FullString
                section.delegate: Item {
                    required property string section
                    width: list.width
                    height: notifPage.manyDays ? 24 : 0
                    visible: notifPage.manyDays
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 4
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 6
                        text: parent.section.toUpperCase()
                        opacity: notifPage.clearing ? 0 : 1
                        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        font.letterSpacing: 0.8
                        color: Backend.theme.text3 || "#77f5f5f7"
                    }
                }

                // a new note drops in at the top and the others make room; one dismissed slides
                // off to the right and the gap closes
                add: Transition {
                    enabled: notifPage.motionOn && notifPage.listReady
                    ParallelAnimation {
                        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.normal; easing.type: Motion.enter }
                        NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: Motion.slow; easing.type: Motion.pop }
                    }
                }
                remove: Transition {
                    enabled: notifPage.motionOn && !notifPage.clearing
                    ParallelAnimation {
                        NumberAnimation { property: "opacity"; to: 0; duration: Motion.normal; easing.type: Motion.exit }
                        NumberAnimation { property: "x"; to: 64; duration: Motion.normal; easing.type: Motion.exit }
                    }
                }
                displaced: Transition {
                    enabled: notifPage.motionOn
                    NumberAnimation { properties: "x,y"; duration: Motion.slow; easing.type: Motion.settle }
                    NumberAnimation { property: "opacity"; to: 1; duration: Motion.fast }
                    NumberAnimation { property: "scale"; to: 1; duration: Motion.fast }
                }

                delegate: Item {
                    id: row
                    readonly property bool reminder: model.kind === "reminder"
                    readonly property bool todo: model.kind === "todo"
                    readonly property bool unread: !(model.read || false)
                    readonly property bool hovered: rowHover.hovered
                    property bool expanded: false
                    // 0 → 1 as Clear all sends it away (after the ones above it)
                    property real leave: 0

                    width: list.width
                    height: card.height

                    Connections {
                        target: notifPage
                        function onClearingChanged() {
                            if (notifPage.clearing) {
                                leaveAnim.restart()
                            } else if (index >= 0) {
                                // still on the list (the clear didn't happen): back in view
                                leaveAnim.stop()
                                row.leave = 0
                            }
                        }
                    }
                    SequentialAnimation {
                        id: leaveAnim
                        PauseAnimation { duration: Math.max(0, Math.min(index, 7)) * 35 }
                        NumberAnimation { target: row; property: "leave"; to: 1; duration: Motion.normal; easing.type: Motion.exit }
                    }

                    Rectangle {
                        id: card
                        width: parent.width
                        height: Math.max(44, textCol.implicitHeight + 20)
                        clip: true
                        radius: 12
                        opacity: 1 - row.leave
                        transform: Translate { x: row.leave * row.width * 0.35 }
                        color: row.hovered || row.expanded ? "#16ffffff" : (row.unread ? "#0fffffff" : "#08ffffff")
                        border.width: 1
                        border.color: row.hovered ? "#24ffffff" : "#0effffff"
                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                        Behavior on border.color { ColorAnimation { duration: Motion.fast } }
                        Behavior on height {
                            enabled: notifPage.motionOn
                            NumberAnimation { duration: Motion.normal; easing.type: Motion.settle }
                        }

                        HoverHandler { id: rowHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Backend.dispatch("notif:open", model.id)
                        }

                        // unread: a dot that fades once the page has been seen
                        Rectangle {
                            x: 4
                            y: 25
                            width: 5
                            height: 5
                            radius: 2.5
                            color: Backend.theme.accent || "#0a84ff"
                            opacity: row.unread ? 1 : 0
                            scale: row.unread ? 1 : 0.4
                            Behavior on opacity { NumberAnimation { duration: Motion.slow; easing.type: Motion.exit } }
                            Behavior on scale { NumberAnimation { duration: Motion.slow; easing.type: Motion.exit } }
                        }

                        AppAvatar {
                            id: avatar
                            x: 12
                            y: 11
                            width: 32
                            height: 32
                            radius: 9
                            app: model.app || ""
                            iconUrl: model.iconUrl || ""
                            glyph: row.reminder ? "calendar" : (row.todo ? "todo" : (model.kind === "ext" ? "extension" : ""))
                            // overdue: red, like the to-do itself on the To-do page
                            glyphColor: row.todo ? (Backend.theme.red || "#ff453a") : (Backend.theme.accent || "#0a84ff")
                            glyphFill: row.todo ? (Backend.theme.redSoft || "#2eff453a") : (Backend.theme.accentSoft || "#2e0a84ff")
                        }

                        ColumnLayout {
                            id: textCol
                            anchors.left: avatar.right
                            anchors.leftMargin: 10
                            anchors.right: parent.right
                            anchors.rightMargin: 62
                            y: 10
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: (model.app || "") + "  ·  " + (model.age || "")
                                elide: Text.ElideRight
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                color: Backend.theme.text3 || "#77f5f5f7"
                            }
                            Text {
                                Layout.fillWidth: true
                                text: model.title || ""
                                elide: Text.ElideRight
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: 12
                                font.weight: row.unread ? Font.DemiBold : Font.Medium
                                color: Backend.theme.text || "#f5f5f7"
                            }
                            // one line; the chevron opens the whole message
                            Text {
                                id: bodyText
                                Layout.fillWidth: true
                                visible: (model.body || "").length > 0
                                text: model.body || ""
                                wrapMode: Text.Wrap
                                maximumLineCount: row.expanded ? 6 : 1
                                elide: Text.ElideRight
                                lineHeight: 1.1
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: 11
                                color: Backend.theme.text2 || "#aaf5f5f7"
                            }
                            // opened: open the app, or clear everything it sent
                            Row {
                                visible: row.expanded
                                Layout.topMargin: 6
                                Layout.bottomMargin: 2
                                spacing: 6
                                PillButton {
                                    pillHeight: 24
                                    fontSize: 10
                                    hPad: 9
                                    primary: true
                                    text: "Open " + (model.app || "")
                                    onClicked: Backend.dispatch("notif:open", model.id)
                                }
                                PillButton {
                                    visible: (notifPage.perApp[model.app] || 0) > 1
                                    pillHeight: 24
                                    fontSize: 10
                                    hPad: 9
                                    glyph: "trash"
                                    text: "Clear all from " + (model.app || "")
                                    onClicked: Backend.dispatch("notif:dismissApp", model.app || "")
                                }
                            }
                        }

                        // on hover: open the message (when it doesn't fit) and remove it
                        Row {
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            y: 10
                            spacing: 2
                            opacity: row.hovered || row.expanded ? 1 : 0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: Motion.fast } }

                            IconButton {
                                visible: bodyText.truncated || row.expanded
                                size: 24
                                glyph: "chevron-down"
                                iconSize: 10
                                rotation: row.expanded ? 180 : 0
                                Behavior on rotation { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
                                onClicked: row.expanded = !row.expanded
                            }
                            IconButton {
                                size: 24
                                glyph: "close"
                                iconSize: 9
                                hoverBg: Backend.theme.redSoft || "#2eff453a"
                                hoverIconColor: Backend.theme.red || "#ff453a"
                                onClicked: Backend.dispatch("notif:dismiss", model.id)
                            }
                        }
                    }
                }
            }
        }
    }
}
