import QtQuick
import QtQuick.Layouts
import "../components"

// The notification center: app notifications (and calendar reminders) the island kept, newest
// first. Click one to bring its app to the front; × removes it. Whatever was on screen for a moment
// counts as read (the dock's dot and Home's count go). Rust: features/notif_center.rs.
Item {
    id: notifPage
    readonly property var nc: Backend.notifications || ({})
    readonly property var items: nc.items || []
    CascadeBeats { id: beats; pageKey: "notifications"; count: 2 }

    // read once it has been seen (not the instant the carousel passes over it)
    readonly property bool onScreen: (Backend.island.expanded || false)
        && (Backend.island.currentPage === "notifications") && ((Backend.island.overlay || "") === "")
    onOnScreenChanged: if (onScreen) seenTimer.restart(); else seenTimer.stop()
    Timer {
        id: seenTimer
        interval: 1500
        onTriggered: if (notifPage.onScreen && (notifPage.nc.unread || 0) > 0) Backend.dispatch("notif:seen")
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
            Text {
                Layout.fillWidth: true
                text: (notifPage.nc.unread || 0) > 0 ? (notifPage.nc.unread + " new") : ""
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: Backend.theme.accent || "#0a84ff"
            }
            PillButton {
                visible: notifPage.items.length > 0
                pillHeight: 22
                fontSize: 10
                hPad: 9
                glyph: "trash"
                text: "Clear all"
                onClicked: Backend.dispatch("notif:clear")
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            opacity: beats.beat(1)
            transform: Translate { y: beats.lift(1) }

            Column {
                visible: notifPage.items.length === 0
                anchors.centerIn: parent
                spacing: 8
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 42
                    height: 42
                    radius: 21
                    color: "#10ffffff"
                    border.width: 1
                    border.color: "#18ffffff"
                    FluentIcon {
                        anchors.centerIn: parent
                        glyph: "bell"
                        iconSize: 18
                        iconColor: Backend.theme.text2 || "#aaf5f5f7"
                    }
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
                model: notifPage.items.length
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: row
                    readonly property var n: notifPage.items[index] || ({})
                    readonly property bool reminder: n.kind === "reminder"
                    width: list.width
                    height: (n.body || "").length > 0 ? 54 : 42
                    radius: 12
                    color: rowHover.hovered ? "#16ffffff" : (n.read ? "#08ffffff" : "#0fffffff")
                    border.width: 1
                    border.color: rowHover.hovered ? "#24ffffff" : "#0effffff"
                    Behavior on color { ColorAnimation { duration: Motion.fast } }

                    HoverHandler { id: rowHover }
                    MouseArea {
                        id: rowMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.dispatch("notif:open", row.n.id)
                    }

                    // unread
                    Rectangle {
                        visible: !(row.n.read || false)
                        x: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: 5
                        height: 5
                        radius: 2.5
                        color: Backend.theme.accent || "#0a84ff"
                    }

                    Rectangle {
                        id: iconBox
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 30
                        height: 30
                        radius: 9
                        color: row.reminder ? (Backend.theme.accentSoft || "#2e0a84ff") : (Backend.theme.raised || "#17171b")
                        border.width: 1
                        border.color: "#16ffffff"
                        RoundedImage {
                            anchors.fill: parent
                            radius: 9
                            source: row.n.iconUrl || ""
                            fillMode: Image.PreserveAspectCrop
                            visible: (row.n.iconUrl || "").length > 0
                        }
                        FluentIcon {
                            anchors.centerIn: parent
                            visible: (row.n.iconUrl || "").length === 0
                            glyph: row.reminder ? "calendar" : "bell"
                            iconSize: 14
                            iconColor: row.reminder ? (Backend.theme.accent || "#0a84ff") : (Backend.theme.text2 || "#99f5f5f7")
                        }
                    }

                    Column {
                        anchors.left: iconBox.right
                        anchors.leftMargin: 10
                        anchors.right: closeBtn.left
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        Text {
                            width: parent.width
                            text: (row.n.app || "") + "  ·  " + (row.n.age || "")
                            elide: Text.ElideRight
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: Backend.theme.text3 || "#77f5f5f7"
                        }
                        Text {
                            width: parent.width
                            text: row.n.title || ""
                            elide: Text.ElideRight
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 12
                            font.weight: row.n.read ? Font.Medium : Font.DemiBold
                            color: Backend.theme.text || "#f5f5f7"
                        }
                        Text {
                            visible: (row.n.body || "").length > 0
                            width: parent.width
                            text: row.n.body || ""
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 11
                            color: Backend.theme.text2 || "#aaf5f5f7"
                        }
                    }

                    IconButton {
                        id: closeBtn
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        opacity: rowHover.hovered ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                        size: 24
                        glyph: "close"
                        iconSize: 9
                        onClicked: Backend.dispatch("notif:dismiss", row.n.id)
                    }
                }
            }
        }
    }
}
