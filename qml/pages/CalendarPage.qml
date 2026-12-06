import QtQuick
import QtQuick.Layouts
import "../components"

// The Calendar page. Two views (Settings remembers which; the config file's calendar:view):
//   week   a strip of the week and the picked day's list at full width, with a "now" line
//   month  the month as a grid; picking a day shows it in the week view
// and in both, a line to add to the picked day in plain words ("lunch 12:30", "gym every monday
// 7am") that reads back what it understood as you type. Rust (features/calendar.rs) builds every
// cell and row; this file lays them out and animates the changes: the week / month slides the way
// it moved, the selection glides, a day's list rises in.
Item {
    id: calPage
    readonly property var cal: Backend.calendar || ({})
    readonly property bool monthView: cal.view === "month"
    readonly property var cells: cal.cells || []
    readonly property var week: cal.week || []
    readonly property var agenda: cal.agenda || []
    readonly property int nowAt: cal.nowAt !== undefined ? cal.nowAt : -1
    property string editingKey: ""
    CascadeBeats { id: beats; pageKey: "calendar"; count: 3 }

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

    // ---- motion: which way things moved --------------------------------------------------------
    // a month / week change slides the new one in from the side it came from
    property int lastMonthSeq: cal.monthSeq || 0
    property int lastWeekSeq: cal.weekSeq || 0
    property real gridShift: 0
    property real stripShift: 0
    readonly property int monthSeq: cal.monthSeq || 0
    readonly property int weekSeq: cal.weekSeq || 0
    onMonthSeqChanged: {
        if (Motion.enabled("cascade") && monthSeq !== lastMonthSeq) {
            gridSlide.from = monthSeq > lastMonthSeq ? 1 : -1
            gridSlide.restart()
        }
        lastMonthSeq = monthSeq
    }
    onWeekSeqChanged: {
        if (Motion.enabled("cascade") && weekSeq !== lastWeekSeq) {
            stripSlide.from = weekSeq > lastWeekSeq ? 1 : -1
            stripSlide.restart()
        }
        lastWeekSeq = weekSeq
    }
    NumberAnimation { id: gridSlide; target: calPage; property: "gridShift"; to: 0; duration: Motion.dur("cascade", 380); easing: Motion.curve("cascade", Easing.OutQuint) }
    NumberAnimation { id: stripSlide; target: calPage; property: "stripShift"; to: 0; duration: Motion.dur("cascade", 380); easing: Motion.curve("cascade", Easing.OutQuint) }

    // a new day's list rises in
    property real listIn: 1
    readonly property string selectedDay: cal.selected || ""
    onSelectedDayChanged: {
        editingKey = ""
        if (Motion.enabled("cascade")) listRise.restart()
    }
    NumberAnimation { id: listRise; target: calPage; property: "listIn"; from: 0; to: 1; duration: Motion.dur("cascade", 340); easing: Motion.curve("cascade", Easing.OutQuint) }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 10
        anchors.bottomMargin: 4
        spacing: 8

        // ---- header: the month, Today, Week | Month, ‹ › ------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 26
            spacing: 6
            opacity: beats.beat(0)
            transform: Translate { y: beats.lift(0) }

            RollingText {
                Layout.alignment: Qt.AlignVCenter
                text: calPage.cal.monthLabel || ""
                pixelSize: 14
                weight: Font.DemiBold
                // later months roll up, earlier ones down
                autoDirection: false
                direction: calPage.gridShift >= 0 ? 1 : -1
                color: Backend.theme.text || "#f5f5f7"
            }
            Item { Layout.fillWidth: true }
            PillButton {
                visible: !(calPage.cal.isToday || false) || (calPage.monthView && !(calPage.cal.showingThisMonth !== false))
                pillHeight: 22
                fontSize: 10
                hPad: 9
                text: "Today"
                onClicked: Backend.dispatch("cal:today")
            }
            SegmentedControl {
                model: ["Week", "Month"]
                segWidth: 50
                segHeight: 24
                currentIndex: calPage.monthView ? 1 : 0
                onSelected: function(i) { Backend.dispatch("cal:view", i === 1 ? "month" : "week") }
            }
            IconButton {
                size: 24
                glyph: "chevron-left"
                iconSize: 10
                onClicked: Backend.dispatch("cal:step", -1)
            }
            IconButton {
                size: 24
                glyph: "chevron-right"
                iconSize: 10
                onClicked: Backend.dispatch("cal:step", 1)
            }
        }

        // ---- the views ---------------------------------------------------------------------------
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            opacity: beats.beat(1)
            transform: Translate { y: beats.lift(1) }

            // ======== week: the strip, then the day ========
            Item {
                id: weekView
                anchors.fill: parent
                visible: opacity > 0.01
                opacity: calPage.monthView ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Motion.normal; easing.type: Motion.enter } }

                // the strip (50)
                Item {
                    id: strip
                    width: parent.width
                    height: 50
                    clip: true
                    readonly property real cellW: width / 7

                    WheelHandler {
                        property double lastMs: 0
                        onWheel: function(event) {
                            var t = Date.now()
                            if (t - lastMs > 140) {
                                lastMs = t
                                Backend.dispatch("cal:step", event.angleDelta.y > 0 ? -1 : 1)
                            }
                            event.accepted = true
                        }
                    }

                    Item {
                        width: parent.width
                        height: parent.height
                        x: calPage.stripShift * 36
                        opacity: 1 - Math.abs(calPage.stripShift) * 0.8

                        // the picked day: one pill that glides from day to day
                        Rectangle {
                            id: weekSel
                            readonly property int at: {
                                for (var i = 0; i < calPage.week.length; ++i) if (calPage.week[i].selected) return i
                                return -1
                            }
                            visible: at >= 0
                            x: Math.max(0, at) * strip.cellW + 3
                            width: strip.cellW - 6
                            height: strip.height
                            radius: 14
                            color: Backend.theme.accentSoft || "#2e0a84ff"
                            border.width: 1
                            border.color: Backend.theme.accentEdge || "#730a84ff"
                            Behavior on x { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
                        }

                        Repeater {
                            model: calPage.week.length
                            delegate: Item {
                                id: dayCell
                                readonly property var c: calPage.week[index] || ({})
                                x: index * strip.cellW
                                width: strip.cellW
                                height: strip.height

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 3
                                    radius: 14
                                    color: "#10ffffff"
                                    visible: dayMa.containsMouse && !(dayCell.c.selected || false)
                                }
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 1
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: dayCell.c.weekday || ""
                                        font.family: Backend.theme.fontFamily || "Segoe UI"
                                        font.pixelSize: 9
                                        font.weight: Font.DemiBold
                                        color: dayCell.c.today ? (Backend.theme.accent || "#0a84ff") : (Backend.theme.text3 || "#66f5f5f7")
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: dayCell.c.day || ""
                                        font.family: Backend.theme.fontFamily || "Segoe UI"
                                        font.pixelSize: 15
                                        font.weight: dayCell.c.selected || dayCell.c.today ? Font.Bold : Font.Medium
                                        font.features: { "tnum": 1 }
                                        color: dayCell.c.today ? (Backend.theme.accent || "#0a84ff")
                                            : (dayCell.c.weekend && !dayCell.c.selected ? (Backend.theme.text2 || "#aaf5f5f7") : (Backend.theme.text || "#f5f5f7"))
                                    }
                                    // what's on it: a dot per entry (three at most)
                                    Row {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        height: 5
                                        spacing: 2
                                        Repeater {
                                            model: Math.min(3, dayCell.c.count || 0)
                                            delegate: Rectangle {
                                                width: 4
                                                height: 4
                                                radius: 2
                                                color: Backend.theme.accent || "#0a84ff"
                                                opacity: 0.9
                                            }
                                        }
                                    }
                                }
                                MouseArea {
                                    id: dayMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Backend.dispatch("cal:select", dayCell.c.date || "")
                                }
                            }
                        }
                    }
                }

                // the day's list (under the strip, over the add field)
                Item {
                    id: dayList
                    anchors.top: strip.bottom
                    anchors.topMargin: 6
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    opacity: calPage.listIn
                    transform: Translate { y: 6 * (1 - calPage.listIn) }

                    // nothing on this day
                    Column {
                        visible: calPage.agenda.length === 0
                        anchors.centerIn: parent
                        width: parent.width
                        spacing: 4
                        FluentIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            glyph: "calendar"
                            iconSize: 18
                            iconColor: Backend.theme.text3 || "#66f5f5f7"
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: calPage.cal.isToday ? "Nothing else today" : "Nothing planned"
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
                            font.underline: nextMa.containsMouse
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
                        spacing: 2
                        model: calPage.agenda.length
                        boundsBehavior: Flickable.StopAtBounds
                        // after everything today: the line under the last one
                        footer: Item {
                            width: agendaList.width
                            height: calPage.nowAt >= 0 && calPage.nowAt >= calPage.agenda.length ? 16 : 0
                            NowLine { anchors.fill: parent; visible: parent.height > 0; label: calPage.cal.nowLabel || "" }
                        }

                        delegate: Item {
                            id: row
                            readonly property var e: calPage.agenda[index] || ({})
                            readonly property bool isTodo: e.kind === "todo"
                            readonly property bool editing: calPage.editingKey === (e.key || "") && !isTodo
                            readonly property bool nowHere: calPage.nowAt === index
                            width: agendaList.width
                            height: (nowHere ? 16 : 0) + 40

                            NowLine {
                                label: calPage.cal.nowLabel || ""
                                visible: row.nowHere
                                width: parent.width
                                height: 16
                            }

                            Rectangle {
                                id: rowBox
                                y: row.nowHere ? 16 : 0
                                width: parent.width
                                height: 40
                                radius: 10
                                color: rowHover.hovered ? "#14ffffff" : "#08ffffff"
                                border.width: 1
                                border.color: row.e.overdue ? "#55ff453a" : "#0effffff"
                                opacity: (row.e.done || row.e.past) ? 0.5 : 1.0
                                Behavior on color { ColorAnimation { duration: Motion.fast } }
                                HoverHandler { id: rowHover }

                                // the time: hour and minute over AM / PM, or "All day"
                                Column {
                                    id: timeCol
                                    x: 8
                                    width: 50
                                    anchors.verticalCenter: parent.verticalCenter
                                    readonly property var parts: (row.e.time || "").split(" ")
                                    Text {
                                        width: parent.width
                                        text: row.e.allDay ? (row.e.overdue ? "Late" : "All day") : (timeCol.parts[0] || "")
                                        font.family: Backend.theme.fontFamily || "Segoe UI"
                                        font.pixelSize: row.e.allDay ? 10 : 12
                                        font.weight: Font.DemiBold
                                        font.features: { "tnum": 1 }
                                        color: row.e.overdue ? (Backend.theme.red || "#ff453a") : (Backend.theme.text || "#f5f5f7")
                                    }
                                    Text {
                                        visible: !row.e.allDay && timeCol.parts.length > 1
                                        text: timeCol.parts[1] || ""
                                        font.family: Backend.theme.fontFamily || "Segoe UI"
                                        font.pixelSize: 9
                                        font.weight: Font.Medium
                                        color: Backend.theme.text3 || "#66f5f5f7"
                                    }
                                }

                                // an entry's bar, or a to-do's check circle
                                Rectangle {
                                    visible: !row.isTodo
                                    x: 60
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 3
                                    height: parent.height - 14
                                    radius: 1.5
                                    color: row.e.overdue ? (Backend.theme.red || "#ff453a") : (Backend.theme.accent || "#0a84ff")
                                }
                                Rectangle {
                                    visible: row.isTodo
                                    x: 55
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
                                        anchors.margins: -5
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Backend.dispatch("todo:toggle", row.e.idx)
                                    }
                                }

                                Column {
                                    visible: !row.editing
                                    anchors.left: parent.left
                                    anchors.leftMargin: 76
                                    anchors.right: delBtn.left
                                    anchors.rightMargin: 4
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 1
                                    Text {
                                        width: parent.width
                                        text: row.e.title || ""
                                        elide: Text.ElideRight
                                        font.family: Backend.theme.fontFamily || "Segoe UI"
                                        font.pixelSize: 13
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
                                        visible: (row.e.sub || "").length > 0
                                        width: parent.width
                                        text: row.e.sub || ""
                                        elide: Text.ElideRight
                                        font.family: Backend.theme.fontFamily || "Segoe UI"
                                        font.pixelSize: 10
                                        color: row.e.overdue ? (Backend.theme.red || "#ff453a") : (Backend.theme.text2 || "#aaf5f5f7")
                                    }
                                }

                                // in place: the entry in words ("gym 18:00 weekly"); Enter saves, empty removes
                                TextInput {
                                    id: editBox
                                    visible: row.editing
                                    anchors.left: parent.left
                                    anchors.leftMargin: 76
                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    clip: true
                                    font.family: Backend.theme.fontFamily || "Segoe UI"
                                    font.pixelSize: 13
                                    color: Backend.theme.text || "#f5f5f7"
                                    selectionColor: Backend.theme.accent || "#0a84ff"
                                    onAccepted: {
                                        calPage.editingKey = ""
                                        Backend.dispatch("cal:edit", { id: row.e.id, text: text })
                                    }
                                    Keys.onEscapePressed: calPage.editingKey = ""
                                    onActiveFocusChanged: if (!activeFocus && row.editing) calPage.editingKey = ""
                                }

                                IconButton {
                                    id: delBtn
                                    visible: !row.isTodo && !row.editing
                                    anchors.right: parent.right
                                    anchors.rightMargin: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    opacity: rowHover.hovered ? 1.0 : 0.0
                                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                                    size: 24
                                    glyph: "trash"
                                    iconSize: 11
                                    hoverBg: Backend.theme.redSoft || "#2eff453a"
                                    hoverIconColor: Backend.theme.red || "#ff453a"
                                    onClicked: Backend.dispatch("cal:delete", row.e.id)
                                }
                            }
                        }
                    }
                }
            }

            // ======== month: the grid; a day picked opens it in the week view ========
            Item {
                id: monthView
                anchors.fill: parent
                visible: opacity > 0.01
                opacity: calPage.monthView ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.normal; easing.type: Motion.enter } }
                readonly property real cellW: width / 7
                readonly property real cellH: 30

                Row {
                    id: wdRow
                    height: 16
                    Repeater {
                        model: (calPage.cal.weekdays || []).length
                        delegate: Text {
                            width: monthView.cellW
                            horizontalAlignment: Text.AlignHCenter
                            text: (calPage.cal.weekdays || [])[index] || ""
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                            color: Backend.theme.text3 || "#66f5f5f7"
                        }
                    }
                }

                Item {
                    id: gridBox
                    anchors.top: wdRow.bottom
                    anchors.topMargin: 2
                    width: parent.width
                    height: 6 * monthView.cellH
                    clip: true

                    WheelHandler {
                        property double lastMs: 0
                        onWheel: function(event) {
                            var t = Date.now()
                            if (t - lastMs > 140) {
                                lastMs = t
                                Backend.dispatch("cal:step", event.angleDelta.y > 0 ? -1 : 1)
                            }
                            event.accepted = true
                        }
                    }

                    Item {
                        width: parent.width
                        height: parent.height
                        x: calPage.gridShift * 40
                        opacity: 1 - Math.abs(calPage.gridShift) * 0.8

                        // the picked day: a ring that glides from cell to cell
                        Rectangle {
                            readonly property int at: {
                                for (var i = 0; i < calPage.cells.length; ++i) if (calPage.cells[i].selected) return i
                                return -1
                            }
                            visible: at >= 0
                            x: (at % 7) * monthView.cellW + (monthView.cellW - width) / 2
                            y: Math.floor(at / 7) * monthView.cellH + 1
                            width: 40
                            height: monthView.cellH - 2
                            radius: height / 2
                            color: "transparent"
                            border.width: 1.2
                            border.color: Backend.theme.accent || "#0a84ff"
                            Behavior on x { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
                            Behavior on y { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
                        }

                        Repeater {
                            model: calPage.cells.length
                            delegate: Item {
                                id: cellItem
                                readonly property var c: calPage.cells[index] || ({})
                                x: (index % 7) * monthView.cellW
                                y: Math.floor(index / 7) * monthView.cellH
                                width: monthView.cellW
                                height: monthView.cellH

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 40
                                    height: monthView.cellH - 2
                                    radius: height / 2
                                    color: cellItem.c.today ? (Backend.theme.accent || "#0a84ff") : (cellMa.containsMouse ? "#14ffffff" : "transparent")
                                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: (cellItem.c.count || 0) > 0 ? -3 : 0
                                    text: cellItem.c.day || ""
                                    font.family: Backend.theme.fontFamily || "Segoe UI"
                                    font.pixelSize: 12
                                    font.weight: cellItem.c.today || cellItem.c.selected ? Font.Bold : Font.Medium
                                    font.features: { "tnum": 1 }
                                    color: cellItem.c.today ? (Backend.theme.onAccent || "#ffffff")
                                        : !cellItem.c.inMonth ? (Backend.theme.text3 || "#55f5f5f7")
                                        : (Backend.theme.text || "#f5f5f7")
                                    opacity: cellItem.c.inMonth ? (cellItem.c.weekend && !cellItem.c.today ? 0.75 : 1.0) : 0.5
                                }
                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: parent.height - 9
                                    spacing: 2
                                    Repeater {
                                        model: Math.min(3, cellItem.c.count || 0)
                                        delegate: Rectangle {
                                            width: 4
                                            height: 4
                                            radius: 2
                                            color: cellItem.c.today ? (Backend.theme.onAccent || "#ffffff") : (Backend.theme.accent || "#0a84ff")
                                        }
                                    }
                                }
                                MouseArea {
                                    id: cellMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Backend.dispatch("cal:pick", cellItem.c.date || "")
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- add to the picked day, in words; what it understood shows on the right --------------
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            radius: 10
            color: addInput.activeFocus ? "#14ffffff" : "#0affffff"
            border.width: 1
            border.color: addInput.activeFocus ? (Backend.theme.accent || "#0a84ff") : "#14ffffff"
            opacity: beats.beat(2)
            transform: Translate { y: beats.lift(2) }
            Behavior on border.color { ColorAnimation { duration: Motion.fast } }

            readonly property var preview: calPage.cal.preview || null

            FluentIcon {
                id: addIcon
                x: 9
                anchors.verticalCenter: parent.verticalCenter
                glyph: "plus"
                iconSize: 11
                iconColor: addInput.activeFocus ? (Backend.theme.accent || "#0a84ff") : (Backend.theme.text3 || "#66f5f5f7")
            }
            TextInput {
                id: addInput
                anchors.left: addIcon.right
                anchors.leftMargin: 7
                anchors.right: previewText.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                clip: true
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 12
                color: Backend.theme.text || "#f5f5f7"
                selectionColor: Backend.theme.accent || "#0a84ff"
                onAccepted: calPage.addFromInput()
                onTextChanged: Backend.dispatch("cal:preview", text)
                Keys.onEscapePressed: { text = ""; focus = false }

                Text {
                    visible: addInput.text.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    elide: Text.ElideRight
                    text: "Add to " + (calPage.cal.isToday ? "today" : "this day") + ": lunch 12:30, gym every monday 7am"
                    font: addInput.font
                    color: Backend.theme.text3 || "#66f5f5f7"
                }
            }
            // "→ Tomorrow 3:00 PM": where it will land
            Text {
                id: previewText
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width * 0.5)
                elide: Text.ElideLeft
                visible: parent.preview !== null && addInput.text.length > 0
                opacity: visible ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                text: parent.preview ? "→ " + parent.preview.when : ""
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: parent.preview && (parent.preview.title || "").length > 0
                    ? (Backend.theme.accent || "#0a84ff") : (Backend.theme.text3 || "#66f5f5f7")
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

    // The "now" line on today's list: a dot and a rule in the accent, with the time.
    component NowLine: Item {
        // the time it is (inline components can't see this file's ids: it comes in)
        property string label: ""
        Rectangle {
            id: nowDot
            x: 2
            anchors.verticalCenter: parent.verticalCenter
            width: 7
            height: 7
            radius: 3.5
            color: Backend.theme.accent || "#0a84ff"
        }
        Text {
            id: nowTxt
            anchors.left: nowDot.right
            anchors.leftMargin: 5
            anchors.verticalCenter: parent.verticalCenter
            text: "Now · " + label
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 9
            font.weight: Font.Bold
            color: Backend.theme.accent || "#0a84ff"
        }
        Rectangle {
            anchors.left: nowTxt.right
            anchors.leftMargin: 6
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 1
            color: Backend.theme.accent || "#0a84ff"
            opacity: 0.5
        }
    }
}
