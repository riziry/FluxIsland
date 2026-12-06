import QtQuick
import QtQuick.Layouts
import "../components"

// The Calendar page: the month on the left (a dot under days with something on them), the picked
// day's agenda on the right (the schedule's own entries and to-dos with that due date), and a line
// to add to it in plain words ("lunch 12:30", "gym every monday 7am", "dentist tomorrow 3pm").
// Rust (features/calendar.rs) builds every cell and row; this file only lays them out.
Item {
    id: calPage
    readonly property var cal: Backend.calendar || ({})
    readonly property var cells: cal.cells || []
    readonly property var agenda: cal.agenda || []
    property string editingKey: ""
    CascadeBeats { id: beats; pageKey: "calendar"; count: 2 }

    // the island doesn't take the keyboard until asked (it never steals focus on its own)
    function grabKeyboard() {
        Backend.setKeyboardFocusAllowed(true, true)
    }

    function addFromInput() {
        if (addInput.text.trim().length > 0) {
            Backend.dispatch("cal:add", addInput.text)
            addInput.text = ""
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 10
        anchors.bottomMargin: 4
        spacing: 16

        // ---- the month ---------------------------------------------------------------------------
        ColumnLayout {
            id: monthCol
            // (a layout inside a layout fills by default: it would take half the agenda's room)
            Layout.fillWidth: false
            Layout.preferredWidth: 7 * 27
            Layout.fillHeight: true
            spacing: 4
            opacity: beats.beat(0)
            transform: Translate { y: beats.lift(0) }

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 24
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: calPage.cal.monthLabel || ""
                    elide: Text.ElideRight
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Backend.theme.text || "#f5f5f7"
                }
                IconButton {
                    size: 22
                    glyph: "chevron-left"
                    iconSize: 10
                    onClicked: Backend.dispatch("cal:month", -1)
                }
                IconButton {
                    size: 22
                    glyph: "chevron-right"
                    iconSize: 10
                    onClicked: Backend.dispatch("cal:month", 1)
                }
            }

            // weekday initials
            Row {
                Layout.preferredHeight: 14
                Repeater {
                    model: (calPage.cal.weekdays || []).length
                    delegate: Text {
                        width: 27
                        horizontalAlignment: Text.AlignHCenter
                        text: (calPage.cal.weekdays || [])[index] || ""
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                        color: Backend.theme.text3 || "#66f5f5f7"
                    }
                }
            }

            Grid {
                id: grid
                columns: 7
                Layout.preferredHeight: 6 * 26

                WheelHandler {
                    property double lastMs: 0
                    onWheel: function(event) {
                        var t = Date.now()
                        if (t - lastMs > 120) {
                            lastMs = t
                            Backend.dispatch("cal:month", event.angleDelta.y > 0 ? -1 : 1)
                        }
                        event.accepted = true
                    }
                }

                Repeater {
                    model: calPage.cells.length
                    delegate: Item {
                        id: cellItem
                        readonly property var c: calPage.cells[index] || ({})
                        width: 27
                        height: 26

                        Rectangle {
                            anchors.centerIn: parent
                            width: 23
                            height: 23
                            radius: 11.5
                            color: cellItem.c.today ? (Backend.theme.accent || "#0a84ff")
                                : (cellItem.c.selected ? (Backend.theme.accentSoft || "#2e0a84ff")
                                : (cellMa.containsMouse ? "#14ffffff" : "transparent"))
                            border.width: cellItem.c.selected && !cellItem.c.today ? 1 : 0
                            border.color: Backend.theme.accent || "#0a84ff"
                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                        }
                        Text {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: (cellItem.c.count || 0) > 0 ? -2 : 0
                            text: cellItem.c.day || ""
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 11
                            font.weight: cellItem.c.today || cellItem.c.selected ? Font.Bold : Font.Medium
                            font.features: { "tnum": 1 }
                            color: cellItem.c.today ? (Backend.theme.onAccent || "#ffffff")
                                : !cellItem.c.inMonth ? (Backend.theme.text3 || "#55f5f5f7")
                                : (Backend.theme.text || "#f5f5f7")
                            opacity: cellItem.c.inMonth ? (cellItem.c.weekend && !cellItem.c.today ? 0.75 : 1.0) : 0.6
                        }
                        // something on this day
                        Rectangle {
                            visible: (cellItem.c.count || 0) > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: parent.height - 7
                            width: (cellItem.c.count || 0) > 1 ? 8 : 4
                            height: 3
                            radius: 1.5
                            color: cellItem.c.today ? (Backend.theme.onAccent || "#ffffff") : (Backend.theme.accent || "#0a84ff")
                        }
                        MouseArea {
                            id: cellMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                calPage.editingKey = ""
                                Backend.dispatch("cal:select", cellItem.c.date || "")
                            }
                        }
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }

        // ---- the day -----------------------------------------------------------------------------
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6
            opacity: beats.beat(1)
            transform: Translate { y: beats.lift(1) }

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 24
                spacing: 6
                Text {
                    Layout.fillWidth: true
                    text: calPage.cal.selectedLabel || ""
                    elide: Text.ElideRight
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: calPage.cal.isToday ? (Backend.theme.accent || "#0a84ff") : (Backend.theme.text || "#f5f5f7")
                }
                PillButton {
                    visible: !(calPage.cal.isToday || false) || !(calPage.cal.showingThisMonth !== false)
                    pillHeight: 22
                    fontSize: 10
                    hPad: 9
                    text: "Today"
                    onClicked: Backend.dispatch("cal:today")
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // nothing on this day
                Column {
                    visible: calPage.agenda.length === 0
                    anchors.centerIn: parent
                    width: parent.width
                    spacing: 5
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: "Nothing planned"
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Backend.theme.text2 || "#aaf5f5f7"
                    }
                    Text {
                        readonly property var next: calPage.cal.next
                        visible: next !== null && next !== undefined
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: next ? "Next: " + next.title + " · " + next.when : ""
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 10
                        color: nextMa.containsMouse ? (Backend.theme.accent || "#0a84ff") : (Backend.theme.text3 || "#66f5f5f7")
                        MouseArea {
                            id: nextMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (parent.next) Backend.dispatch("cal:select", parent.next.date)
                        }
                    }
                }

                ListView {
                    id: agendaList
                    anchors.fill: parent
                    clip: true
                    spacing: 3
                    model: calPage.agenda.length
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        id: row
                        readonly property var e: calPage.agenda[index] || ({})
                        readonly property bool isTodo: e.kind === "todo"
                        readonly property bool editing: calPage.editingKey === (e.key || "") && !isTodo
                        // the time (or "All day") and what else there is to say, under the title
                        readonly property string line: e.overdue ? (e.sub || "")
                            : ((e.allDay ? "All day" : (e.time || "")) + ((e.sub || "").length > 0 ? "  ·  " + e.sub : ""))
                        width: agendaList.width
                        height: 38
                        radius: 9
                        color: rowHover.hovered ? "#14ffffff" : "#08ffffff"
                        border.width: 1
                        border.color: e.overdue ? "#55ff453a" : "#0effffff"
                        opacity: (e.done || e.past) ? 0.55 : 1.0
                        HoverHandler { id: rowHover }

                        // an entry's colour bar, or a to-do's check circle
                        Rectangle {
                            visible: !row.isTodo
                            x: 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: 3
                            height: parent.height - 12
                            radius: 1.5
                            color: Backend.theme.accent || "#0a84ff"
                        }
                        Rectangle {
                            visible: row.isTodo
                            x: 5
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14
                            height: 14
                            radius: 7
                            color: row.e.done ? (Backend.theme.green || "#30d158") : "transparent"
                            border.width: row.e.done ? 0 : 1.4
                            border.color: row.e.overdue ? (Backend.theme.red || "#ff453a") : (Backend.theme.text3 || "#66f5f5f7")
                            FluentIcon {
                                anchors.centerIn: parent
                                visible: row.e.done || false
                                glyph: "check"
                                iconSize: 9
                                strokeWeight: 2.5
                                iconColor: "#000000"
                            }
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Backend.dispatch("todo:toggle", row.e.idx)
                            }
                        }

                        Column {
                            visible: !row.editing
                            anchors.left: parent.left
                            anchors.leftMargin: 25
                            anchors.right: rowActions.left
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1
                            Text {
                                width: parent.width
                                text: row.e.title || ""
                                elide: Text.ElideRight
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                font.strikeout: row.e.done || false
                                color: Backend.theme.text || "#f5f5f7"
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: !row.isTodo
                                    cursorShape: row.isTodo ? Qt.ArrowCursor : Qt.IBeamCursor
                                    onClicked: {
                                        calPage.grabKeyboard()
                                        calPage.editingKey = row.e.key
                                        editBox.text = row.e.editText || row.e.title || ""
                                        editBox.forceActiveFocus()
                                        editBox.selectAll()
                                    }
                                }
                            }
                            Text {
                                width: parent.width
                                text: row.line
                                elide: Text.ElideRight
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                font.features: { "tnum": 1 }
                                color: row.e.overdue ? (Backend.theme.red || "#ff453a") : (Backend.theme.text2 || "#aaf5f5f7")
                            }
                        }

                        // in place: the entry in words ("gym 18:00 weekly"); Enter saves, empty removes
                        TextInput {
                            id: editBox
                            visible: row.editing
                            anchors.left: parent.left
                            anchors.leftMargin: 25
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            clip: true
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 12
                            color: Backend.theme.text || "#f5f5f7"
                            selectionColor: Backend.theme.accent || "#0a84ff"
                            onAccepted: {
                                calPage.editingKey = ""
                                Backend.dispatch("cal:edit", { id: row.e.id, text: text })
                            }
                            Keys.onEscapePressed: calPage.editingKey = ""
                            onActiveFocusChanged: if (!activeFocus && row.editing) calPage.editingKey = ""
                        }

                        // delete an entry (a to-do stays on the To-do page)
                        IconButton {
                            id: rowActions
                            visible: !row.isTodo && !row.editing
                            anchors.right: parent.right
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            opacity: rowHover.hovered ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                            size: 22
                            glyph: "trash"
                            iconSize: 11
                            hoverBg: Backend.theme.redSoft || "#2eff453a"
                            hoverIconColor: Backend.theme.red || "#ff453a"
                            onClicked: Backend.dispatch("cal:delete", row.e.id)
                        }
                    }
                }
            }

            // add to the picked day, in words
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: 10
                color: addInput.activeFocus ? "#14ffffff" : "#0affffff"
                border.width: 1
                border.color: addInput.activeFocus ? (Backend.theme.accent || "#0a84ff") : "#14ffffff"
                Behavior on border.color { ColorAnimation { duration: Motion.fast } }

                FluentIcon {
                    id: addIcon
                    x: 9
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "plus"
                    iconSize: 11
                    iconColor: Backend.theme.text3 || "#66f5f5f7"
                }
                TextInput {
                    id: addInput
                    anchors.left: addIcon.right
                    anchors.leftMargin: 7
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    clip: true
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 12
                    color: Backend.theme.text || "#f5f5f7"
                    selectionColor: Backend.theme.accent || "#0a84ff"
                    onAccepted: calPage.addFromInput()
                    Keys.onEscapePressed: { text = ""; focus = false }

                    Text {
                        visible: addInput.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        elide: Text.ElideRight
                        text: "Add: lunch 12:30, gym every monday 7am"
                        font: addInput.font
                        color: Backend.theme.text3 || "#66f5f5f7"
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    visible: !addInput.activeFocus
                    cursorShape: Qt.IBeamCursor
                    onClicked: {
                        calPage.grabKeyboard()
                        addInput.forceActiveFocus()
                    }
                }
            }
        }
    }
}
