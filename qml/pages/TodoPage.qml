import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import "../components"
import "../components/listsync.js" as ListSync

Item {
    id: todoPage
    readonly property var td: Backend.todos || ({})
    readonly property var items: td.items || []
    property string editingKey: ""
    // the row whose due date is being picked (it opens a line of choices under it)
    property string schedulingKey: ""
    // true inside the popped-out TodoFloatWindow: the island's focus plumbing doesn't apply there
    property bool floating: false
    // false for the copy the hand-off morph carries: it must match the real list from its first
    // frame, not fade its rows in
    property bool animateList: true
    // lets the morph copy open scrolled exactly like the window it replaces (applied right after
    // the rows are first filled in, so there is something to scroll)
    property alias listContentY: listView.contentY
    property real initialListY: 0

    CascadeBeats { id: beats; pageKey: "todo"; count: 3 }

    // The island is a no-activate window, so typing needs it to take focus first. The floating
    // window is an ordinary window and focuses itself; calling this there would pull focus back
    // onto the island.
    function grabKeyboard() {
        if (!floating) {
            Backend.setKeyboardFocusAllowed(true, true)
        }
    }

    readonly property bool motionOn: beats.animScale > 0.01 && animateList

    // Rows live in a keyed ListModel so a checked / edited / added / removed task animates
    // in place instead of the whole list being rebuilt on every backend update. While a row is
    // being dragged to a new place the list is the user's: updates wait until it's dropped.
    ListModel { id: rows }
    property bool reordering: false
    property bool syncWaiting: false
    function syncRows() {
        if (reordering) {
            syncWaiting = true
            return
        }
        syncWaiting = false
        ListSync.sync(rows, items, "key")
    }
    onItemsChanged: syncRows()
    onReorderingChanged: if (!reordering && syncWaiting) syncRows()
    Component.onCompleted: {
        ListSync.sync(rows, items, "key")
        if (initialListY > 0) {
            listView.forceLayout()
            listView.contentY = initialListY
        }
    }

    // A delete or "clear done" can be taken back for a few seconds (the bar at the bottom).
    function offerUndo(label) {
        if (!animateList)
            return
        undoBar.label = label
        undoBar.shown = true
        undoHide.restart()
        undoCountdown.restart()
    }
    Timer {
        id: undoHide
        interval: 5000
        onTriggered: undoBar.shown = false
    }

    // Everything ticked: the bar fills, then a light runs along it and the count gives a little pop.
    readonly property bool allDone: (td.total || 0) > 0 && (td.done || 0) === (td.total || 0)
    onAllDoneChanged: if (allDone && motionOn && visible) celebrate.restart()

    function focusInput() {
        newInput.forceActiveFocus()
    }

    function addFromInput() {
        if (newInput.text.trim().length > 0) {
            Backend.dispatch("todo:add", newInput.text)
            newInput.text = ""
        }
    }

    Connections {
        target: Backend
        function onFocusInputRequested(target) {
            if (target === "todo" && !todoPage.floating) {
                newInput.forceActiveFocus()
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 12
        anchors.bottomMargin: 4
        spacing: 8

        // Header + Progress + Clear Done
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            opacity: beats.beat(0)
            transform: Translate { y: beats.lift(0) }

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                spacing: 8

                Text {
                    text: "TASKS"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 0.8
                    color: Backend.theme.text3 || "#77f5f5f7"
                    Layout.fillWidth: true
                }

                Text {
                    id: countText
                    text: todoPage.td.countLabel || ""
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                    color: todoPage.allDone
                        ? (Backend.theme.green || "#30d158")
                        : (Backend.theme.text2 || "#aaf5f5f7")
                    Behavior on color { ColorAnimation { duration: Motion.normal } }
                }

                PillButton {
                    visible: (todoPage.td.done || 0) > 0
                    pillHeight: 22
                    fontSize: 10
                    hPad: 9
                    glyph: "trash"
                    text: "Clear done"
                    onClicked: {
                        var n = todoPage.td.done || 0
                        Backend.dispatch("todo:clearDone")
                        todoPage.offerUndo(n === 1 ? "Cleared 1 done task" : "Cleared " + n + " done tasks")
                    }
                }

                // Pop the list out into its own always-on-top window
                IconButton {
                    visible: !todoPage.floating
                    size: 22
                    iconSize: 11
                    glyph: "maximize"
                    onClicked: Backend.dispatch("todo:float", true)
                }
            }

            // Completion bar (only meaningful once there is something to complete)
            Rectangle {
                id: progressTrack
                visible: todoPage.items.length > 0
                Layout.fillWidth: true
                height: 3
                radius: 1.5
                color: Backend.theme.hairline || "#16ffffff"

                Rectangle {
                    id: progressFill
                    width: parent.width * Math.max(0, Math.min(1, todoPage.td.progress || 0))
                    height: parent.height
                    radius: parent.radius
                    color: Backend.theme.green || "#30d158"
                    clip: true
                    Behavior on width { NumberAnimation { duration: Motion.slow; easing.type: Motion.enter } }

                    // the light that runs along a full bar
                    Rectangle {
                        id: sheen
                        property real t: -1
                        visible: t >= 0
                        width: 46
                        height: parent.height
                        x: -width + t * (progressTrack.width + width)
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "#00ffffff" }
                            GradientStop { position: 0.5; color: "#e6ffffff" }
                            GradientStop { position: 1.0; color: "#00ffffff" }
                        }
                    }
                }
            }
            SequentialAnimation {
                id: celebrate
                // the bar fills first
                PauseAnimation { duration: Motion.slow }
                ParallelAnimation {
                    NumberAnimation { target: sheen; property: "t"; from: 0; to: 1; duration: Motion.ms(620); easing.type: Motion.move }
                    SequentialAnimation {
                        NumberAnimation { target: countText; property: "scale"; to: 1.18; duration: Motion.fast; easing.type: Motion.enter }
                        NumberAnimation { target: countText; property: "scale"; to: 1.0; duration: Motion.slow; easing.type: Motion.pop }
                    }
                }
                PropertyAction { target: sheen; property: "t"; value: -1 }
            }
        }

        // Command-Style Input Bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            radius: 13
            color: newInput.activeFocus ? "#16ffffff" : "#0effffff"
            border.width: 1
            border.color: newInput.activeFocus
                ? (Backend.theme.accentEdge || "#730a84ff")
                : "#1affffff"
            opacity: beats.beat(1)
            transform: Translate { y: beats.lift(1) }

            Behavior on color { ColorAnimation { duration: Motion.fast } }
            Behavior on border.color { ColorAnimation { duration: Motion.fast } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 6
                spacing: 8

                FluentIcon {
                    glyph: "plus"
                    iconSize: 13
                    iconColor: newInput.activeFocus ? (Backend.theme.accent || "#0a84ff") : (Backend.theme.text3 || "#66f5f5f7")
                    rotation: newInput.activeFocus ? 90 : 0
                    Behavior on rotation { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
                }

                TextInput {
                    id: newInput
                    Layout.fillWidth: true
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 13
                    color: Backend.theme.text || "#f5f5f7"
                    selectionColor: Backend.theme.accent || "#0a84ff"
                    clip: true

                    Text {
                        visible: newInput.text.length === 0
                        text: (todoPage.td.total || 0) >= (todoPage.td.max || 1e9)
                            ? "List is full · clear done tasks to add more"
                            : "Add a task: pay rent friday, water plants every monday…"
                        width: parent.width
                        elide: Text.ElideRight
                        font: newInput.font
                        color: Backend.theme.text3 || "#66f5f5f7"
                    }

                    Accessible.name: "Add a task"
                    onAccepted: todoPage.addFromInput()
                    // how it will be read, shown beside it: "→ Fri 12 Dec · pay rent"
                    onTextChanged: Backend.dispatch("todo:typed", text)

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.IBeamCursor
                        onPressed: function(mouse) {
                            todoPage.grabKeyboard()
                            mouse.accepted = false
                        }
                    }
                }

                // when it's due (and how often), as the field reads it
                Text {
                    visible: newInput.text.trim().length > 0 && (todoPage.td.typed || "").length > 0
                    Layout.maximumWidth: 170
                    text: "→ " + (todoPage.td.typed || "")
                    elide: Text.ElideRight
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: Backend.theme.accent || "#0a84ff"
                }

                PillButton {
                    visible: newInput.text.trim().length > 0
                    pillHeight: 26
                    hPad: 11
                    fontSize: 11
                    text: "Add"
                    primary: true
                    onClicked: todoPage.addFromInput()
                }
            }
        }

        // Task List / Empty State
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            opacity: beats.beat(2)
            transform: Translate { y: beats.lift(2) }

            Column {
                anchors.centerIn: parent
                spacing: 6
                visible: opacity > 0.01
                opacity: todoPage.items.length === 0 ? 1.0 : 0.0
                scale: todoPage.items.length === 0 ? 1.0 : 0.94
                Behavior on opacity { NumberAnimation { duration: Motion.normal; easing.type: Motion.enter } }
                Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 40
                    height: 40
                    radius: 20
                    color: Backend.theme.greenSoft || "#2e30d158"
                    border.width: 1
                    border.color: "#4030d158"
                    FluentIcon {
                        anchors.centerIn: parent
                        glyph: "check"
                        iconSize: 18
                        iconColor: Backend.theme.green || "#30d158"
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "All caught up"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Backend.theme.text || "#f5f5f7"
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Type above and press Enter to add a task"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 11
                    color: Backend.theme.text3 || "#66f5f5f7"
                }
            }

            ListView {
                id: listView
                anchors.fill: parent
                clip: true
                spacing: 4
                model: rows
                boundsBehavior: Flickable.StopAtBounds
                // the undo bar may sit over the last row for a few seconds: room to scroll it clear
                footer: Item { width: 1; height: undoBar.shown ? 40 : 0 }

                add: Transition {
                    enabled: todoPage.motionOn
                    ParallelAnimation {
                        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.normal; easing.type: Motion.enter }
                        NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: Motion.slow; easing.type: Motion.pop }
                    }
                }
                remove: Transition {
                    enabled: todoPage.motionOn
                    ParallelAnimation {
                        NumberAnimation { property: "opacity"; to: 0; duration: Motion.normal; easing.type: Motion.exit }
                        NumberAnimation { property: "x"; to: 28; duration: Motion.normal; easing.type: Motion.exit }
                    }
                }
                // a row changing place (a ticked task going below the open ones, one dragged)
                // glides there
                move: Transition {
                    enabled: todoPage.motionOn
                    NumberAnimation { properties: "x,y"; duration: Motion.slow; easing.type: Motion.move }
                }
                displaced: Transition {
                    enabled: todoPage.motionOn
                    NumberAnimation { properties: "x,y"; duration: Motion.normal; easing.type: Motion.settle }
                    NumberAnimation { property: "opacity"; to: 1; duration: Motion.fast }
                    NumberAnimation { property: "scale"; to: 1; duration: Motion.fast }
                }

                // One task. Press and hold it (the text too) and it lifts: a live copy of it
                // follows the pointer (dragLayer, below) while its own place stays open as a gap
                // that moves through the list as it passes the other rows. Let go and the copy
                // settles into the gap.
                delegate: Item {
                    id: slot
                    readonly property int modelIndex: index
                    readonly property bool held: dragArea.held || textArea.held
                    width: listView.width
                    height: rowRect.height

                    Rectangle {
                        id: rowRect
                        readonly property bool isDone: model.done || false
                        // ticked here and waiting a beat before it moves down (so the tick is seen)
                        property bool pendingDone: false
                        readonly property bool shownDone: isDone || pendingDone
                        readonly property bool editing: todoPage.editingKey === model.key
                        readonly property bool scheduling: todoPage.schedulingKey === model.key
                        // (inside the choices' Repeater, `model` is the Repeater's own)
                        readonly property int todoIdx: model.idx
                        // where it was on the backend's list when the drag began
                        property int dragFrom: -1

                        width: slot.width
                        height: scheduling ? 72 : 38
                        clip: true
                        Behavior on height { NumberAnimation { duration: Motion.normal; easing.type: Motion.settle } }
                        // opened on the last rows: scrolled so the choices under it show (once it has grown)
                        onSchedulingChanged: if (scheduling) revealTimer.restart()
                        Timer {
                            id: revealTimer
                            interval: Motion.normal + 30
                            onTriggered: listView.positionViewAtIndex(index, ListView.Contain)
                        }
                        radius: 11
                        color: slot.held ? "#24ffffff" : (rowHover.hovered ? "#16ffffff" : "#08ffffff")
                        border.width: 1
                        border.color: slot.held ? (Backend.theme.accentEdge || "#730a84ff") : (rowHover.hovered ? "#22ffffff" : "#0effffff")
                        // (lifted, it's drawn by the copy in dragLayer, which does the lifting)

                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                        Behavior on border.color { ColorAnimation { duration: Motion.fast } }

                        // `grabY`: where in the row the pointer took it
                        function beginDrag(grabY) {
                            dragFrom = todoIdx
                            todoPage.reordering = true
                            todoPage.editingKey = ""
                            todoPage.schedulingKey = ""
                            dragLayer.lift(rowRect, grabY)
                        }
                        // the pointer at `y` (in dragLayer): the copy follows, and the gap moves
                        // to the row it's over (open tasks stay above done ones)
                        function dragTo(y) {
                            var cy = dragLayer.follow(y)
                            var over = listView.indexAt(20, cy + listView.contentY)
                            var here = slot.modelIndex
                            if (over >= 0 && over !== here && rows.get(over).done === rows.get(here).done)
                                rows.move(here, over, 1)
                        }
                        function endDrag() {
                            todoPage.reordering = false
                            dragLayer.drop(rowRect)
                            if (dragFrom >= 0 && slot.modelIndex !== dragFrom)
                                Backend.dispatch("todo:move", { from: dragFrom, to: slot.modelIndex })
                            dragFrom = -1
                        }
                        // gone mid-drag (the list rebuilt, the page closed): the list is free again
                        Component.onDestruction: {
                            if (dragFrom >= 0) {
                                todoPage.reordering = false
                                if (dragLayer.source === rowRect)
                                    dragLayer.source = null
                            }
                        }

                        HoverHandler { id: rowHover }

                        // Press and hold anywhere on the row (the text too) to pick it up
                        MouseArea {
                            id: dragArea
                            property bool held: false
                            anchors.fill: parent
                            pressAndHoldInterval: 380
                            preventStealing: held
                            onPressAndHold: function(mouse) { held = true; rowRect.beginDrag(mouse.y) }
                            onPositionChanged: function(mouse) { if (held) rowRect.dragTo(mapToItem(dragLayer, mouse.x, mouse.y).y) }
                            onReleased: if (held) { held = false; rowRect.endDrag() }
                            onCanceled: if (held) { held = false; rowRect.endDrag() }
                        }

                        onIsDoneChanged: {
                            pendingDone = false
                            if (isDone && todoPage.motionOn && !checkPop.running) checkPop.restart()
                        }
                        Timer {
                            id: settleTimer
                            interval: 520
                            onTriggered: Backend.dispatch("todo:toggle", rowRect.todoIdx)
                        }
                        function tick() {
                            if (isDone) {
                                Backend.dispatch("todo:toggle", todoIdx)       // back on the list at once
                            } else if (pendingDone) {
                                pendingDone = false                            // changed their mind
                                settleTimer.stop()
                            } else if (todoPage.motionOn) {
                                pendingDone = true                             // tick, then settle below
                                checkPop.restart()
                                settleTimer.restart()
                            } else {
                                Backend.dispatch("todo:toggle", todoIdx)
                            }
                        }

                        RowLayout {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: 38
                            anchors.leftMargin: 10
                            anchors.rightMargin: 6
                            spacing: 10

                            // Check circle: fills and pops when a task is completed
                            Rectangle {
                                id: checkCircle
                                width: 20
                                height: 20
                                radius: 10
                                scale: chkMa.pressed ? 0.85 : 1.0
                                color: rowRect.shownDone ? (Backend.theme.green || "#30d158") : (chkMa.containsMouse ? "#18ffffff" : "transparent")
                                border.width: rowRect.shownDone ? 0 : 1.6
                                border.color: chkMa.containsMouse ? (Backend.theme.green || "#30d158") : (Backend.theme.text3 || "#66f5f5f7")

                                Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }
                                Behavior on color { ColorAnimation { duration: Motion.fast } }

                                SequentialAnimation {
                                    id: checkPop
                                    NumberAnimation { target: checkCircle; property: "scale"; to: 1.28; duration: Motion.fast; easing.type: Motion.enter }
                                    NumberAnimation { target: checkCircle; property: "scale"; to: 1.0; duration: Motion.slow; easing.type: Motion.pop }
                                }

                                FluentIcon {
                                    anchors.centerIn: parent
                                    glyph: "check"
                                    iconSize: 12
                                    strokeWeight: 2.5
                                    iconColor: "#000000"
                                    opacity: rowRect.shownDone ? 1.0 : 0.0
                                    scale: rowRect.shownDone ? 1.0 : 0.4
                                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                                    Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
                                }

                                MouseArea {
                                    id: chkMa
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: rowRect.tick()
                                }
                            }

                            // Task Text (with a drawn strike-through) or Inline Edit
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                Text {
                                    id: taskTxt
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    visible: !rowRect.editing
                                    text: model.text || ""
                                    font.family: Backend.theme.fontFamily || "Segoe UI"
                                    font.pixelSize: 13
                                    font.weight: rowRect.shownDone ? Font.Normal : Font.Medium
                                    color: rowRect.shownDone
                                        ? (Backend.theme.text3 || "#66f5f5f7")
                                        : (Backend.theme.text || "#f5f5f7")
                                    elide: Text.ElideRight
                                    Behavior on color { ColorAnimation { duration: Motion.normal } }

                                    // click to edit; press and hold to pick the row up
                                    MouseArea {
                                        id: textArea
                                        property bool held: false
                                        anchors.fill: parent
                                        cursorShape: held ? Qt.ClosedHandCursor : Qt.IBeamCursor
                                        pressAndHoldInterval: 380
                                        preventStealing: held
                                        onPressAndHold: function(mouse) { held = true; rowRect.beginDrag(mapToItem(rowRect, mouse.x, mouse.y).y) }
                                        onPositionChanged: function(mouse) { if (held) rowRect.dragTo(mapToItem(dragLayer, mouse.x, mouse.y).y) }
                                        onReleased: if (held) { held = false; rowRect.endDrag() }
                                        onCanceled: if (held) { held = false; rowRect.endDrag() }
                                        onClicked: {
                                            todoPage.grabKeyboard()
                                            todoPage.editingKey = model.key
                                            editBox.text = model.text || ""
                                            editBox.forceActiveFocus()
                                            editBox.selectAll()
                                        }
                                    }
                                }

                                Rectangle {
                                    visible: !rowRect.editing
                                    anchors.verticalCenter: taskTxt.verticalCenter
                                    anchors.verticalCenterOffset: 1
                                    height: 1.5
                                    radius: 0.75
                                    width: rowRect.shownDone ? Math.min(taskTxt.paintedWidth, taskTxt.width) : 0
                                    color: Backend.theme.text3 || "#66f5f5f7"
                                    Behavior on width { NumberAnimation { duration: Motion.slow; easing.type: Motion.enter } }
                                }

                                TextInput {
                                    id: editBox
                                    clip: true
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    visible: rowRect.editing
                                    font.family: Backend.theme.fontFamily || "Segoe UI"
                                    font.pixelSize: 13
                                    color: Backend.theme.text || "#f5f5f7"
                                    selectionColor: Backend.theme.accent || "#0a84ff"
                                    function commit() {
                                        todoPage.editingKey = ""
                                        if (text.trim().length === 0)
                                            todoPage.offerUndo("Deleted “" + (model.text || "") + "”")
                                        Backend.dispatch("todo:edit", { idx: model.idx, text: text })
                                    }
                                    onAccepted: commit()
                                    onActiveFocusChanged: {
                                        if (!activeFocus && rowRect.editing)
                                            commit()
                                    }
                                    Keys.onEscapePressed: {
                                        todoPage.editingKey = ""
                                    }
                                }
                            }

                            // When it's due: red once it's past, the accent today; a click picks another day
                            Rectangle {
                                id: dueChip
                                visible: (model.due || "").length > 0 && !rowRect.editing
                                Layout.preferredHeight: 20
                                Layout.preferredWidth: dueRow.implicitWidth + 12
                                Layout.maximumWidth: 120
                                radius: 10
                                clip: true
                                readonly property color tint: model.dueState === "overdue" ? (Backend.theme.red || "#ff453a")
                                    : model.dueState === "today" ? (Backend.theme.accent || "#0a84ff")
                                    : (Backend.theme.text2 || "#aaf5f5f7")
                                color: Qt.rgba(tint.r, tint.g, tint.b, dueMa.containsMouse ? 0.22 : 0.13)
                                Row {
                                    id: dueRow
                                    anchors.centerIn: parent
                                    spacing: 4
                                    FluentIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        glyph: "calendar"
                                        iconSize: 10
                                        iconColor: dueChip.tint
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: model.due || ""
                                        font.family: Backend.theme.fontFamily || "Segoe UI"
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                        color: dueChip.tint
                                    }
                                }
                                MouseArea {
                                    id: dueMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: todoPage.schedulingKey = rowRect.scheduling ? "" : model.key
                                }
                            }

                            // Age, or (on hover) a due date and delete
                            Item {
                                Layout.preferredWidth: rowHover.hovered && !slot.held ? 56 : 32
                                Layout.preferredHeight: 28

                                Text {
                                    anchors.centerIn: parent
                                    opacity: rowHover.hovered && !slot.held ? 0.0 : 1.0
                                    text: model.age || ""
                                    font.family: Backend.theme.fontFamily || "Segoe UI"
                                    font.pixelSize: 10
                                    color: Backend.theme.text3 || "#66f5f5f7"
                                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                                }

                                IconButton {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 28
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: opacity > 0.01
                                    opacity: rowHover.hovered && !slot.held ? 1.0 : 0.0
                                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                                    size: 26
                                    glyph: "calendar"
                                    iconSize: 12
                                    onClicked: {
                                        todoPage.grabKeyboard()
                                        todoPage.schedulingKey = rowRect.scheduling ? "" : model.key
                                    }
                                }

                                IconButton {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: opacity > 0.01
                                    opacity: rowHover.hovered && !slot.held ? 1.0 : 0.0
                                    scale: rowHover.hovered ? 1.0 : 0.7
                                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                                    Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
                                    size: 26
                                    glyph: "trash"
                                    iconSize: 12
                                    hoverBg: Backend.theme.redSoft || "#2eff453a"
                                    hoverIconColor: Backend.theme.red || "#ff453a"
                                    onClicked: {
                                        todoPage.offerUndo("Deleted “" + (model.text || "") + "”")
                                        Backend.dispatch("todo:delete", model.idx)
                                    }
                                }
                            }
                        }

                        // picking a due date: a few choices, or a day / time in words ("fri 3pm")
                        Row {
                            visible: rowRect.scheduling
                            x: 40
                            y: 40
                            spacing: 5
                            Repeater {
                                model: [["Today", "today"], ["Tomorrow", "tomorrow"], ["Next week", "nextweek"]]
                                delegate: PillButton {
                                    pillHeight: 24
                                    fontSize: 10
                                    hPad: 8
                                    text: modelData[0]
                                    onClicked: {
                                        Backend.dispatch("todo:schedule", { idx: rowRect.todoIdx, when: modelData[1] })
                                        todoPage.schedulingKey = ""
                                    }
                                }
                            }
                            Rectangle {
                                width: 92
                                height: 24
                                radius: 12
                                color: whenBox.activeFocus ? "#16ffffff" : "#0cffffff"
                                border.width: 1
                                border.color: whenBox.activeFocus ? (Backend.theme.accent || "#0a84ff") : "#16ffffff"
                                TextInput {
                                    id: whenBox
                                    anchors.fill: parent
                                    anchors.leftMargin: 9
                                    anchors.rightMargin: 6
                                    verticalAlignment: TextInput.AlignVCenter
                                    clip: true
                                    font.family: Backend.theme.fontFamily || "Segoe UI"
                                    font.pixelSize: 10
                                    color: Backend.theme.text || "#f5f5f7"
                                    selectionColor: Backend.theme.accent || "#0a84ff"
                                    onAccepted: {
                                        Backend.dispatch("todo:schedule", { idx: rowRect.todoIdx, when: text })
                                        text = ""
                                        todoPage.schedulingKey = ""
                                    }
                                    Keys.onEscapePressed: todoPage.schedulingKey = ""
                                    Text {
                                        visible: whenBox.text.length === 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "fri 3pm…"
                                        font: whenBox.font
                                        color: Backend.theme.text3 || "#66f5f5f7"
                                    }
                                }
                            }
                            PillButton {
                                visible: (model.due || "").length > 0
                                pillHeight: 24
                                fontSize: 10
                                hPad: 8
                                glyph: "close"
                                text: "Clear"
                                onClicked: {
                                    Backend.dispatch("todo:schedule", { idx: rowRect.todoIdx, when: "" })
                                    todoPage.schedulingKey = ""
                                }
                            }
                        }
                    }
                }
            }

            // Where a picked-up row travels: a live copy of it (its own place in the list shows as
            // a gap meanwhile), lifted a little with a shadow, following the pointer up and down.
            Item {
                id: dragLayer
                anchors.fill: listView
                z: 4
                property Item source: null
                property real grabDy: 0

                function lift(row, grabY) {
                    dropAnim.stop()
                    grabDy = grabY
                    copy.y = row.mapToItem(dragLayer, 0, 0).y
                    source = row
                }
                // keeps the copy under the pointer, inside the list; returns its middle
                function follow(y) {
                    copy.y = Math.max(-6, Math.min(height - copy.height + 6, y - grabDy))
                    return copy.y + copy.height / 2
                }
                // glides into the row's place (where the gap is now), then the row shows again
                function drop(row) {
                    if (!todoPage.motionOn) {
                        source = null
                        return
                    }
                    dropTo.to = row.mapToItem(dragLayer, 0, 0).y
                    dropAnim.restart()
                }

                RectangularShadow {
                    anchors.fill: copy
                    visible: copy.visible
                    radius: 11
                    blur: 16
                    offset: Qt.vector2d(0, 5)
                    color: "#90000000"
                    scale: copy.scale
                }
                ShaderEffectSource {
                    id: copy
                    visible: dragLayer.source !== null
                    sourceItem: dragLayer.source
                    hideSource: true
                    live: true
                    width: dragLayer.width
                    height: sourceItem ? sourceItem.height : 38
                    scale: dragLayer.source !== null && !dropAnim.running ? 1.025 : 1.0
                    Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
                }
                SequentialAnimation {
                    id: dropAnim
                    NumberAnimation { id: dropTo; target: copy; property: "y"; duration: Motion.normal; easing.type: Motion.settle }
                    PropertyAction { target: dragLayer; property: "source"; value: null }
                }
            }

            // "Deleted …  Undo": slides up for a few seconds after a delete or a clear
            Rectangle {
                id: undoBar
                property string label: ""
                property bool shown: false
                property real remaining: 1
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                width: Math.min(parent.width, undoRow.implicitWidth + 22)
                height: 34
                radius: 17
                z: 5
                color: Backend.theme.surface || "#1c1c21"
                border.width: 1
                border.color: "#2affffff"
                opacity: shown ? 1 : 0
                visible: opacity > 0.01
                transform: Translate { y: undoBar.shown ? 0 : 14 }
                Behavior on opacity { NumberAnimation { duration: Motion.normal; easing.type: Motion.enter } }

                RowLayout {
                    id: undoRow
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.right: parent.right
                    anchors.rightMargin: 5
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Text {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 260
                        text: undoBar.label
                        elide: Text.ElideMiddle
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 11
                        color: Backend.theme.text || "#f5f5f7"
                    }
                    PillButton {
                        pillHeight: 24
                        fontSize: 10
                        hPad: 10
                        glyph: "undo"
                        text: "Undo"
                        primary: true
                        onClicked: {
                            Backend.dispatch("todo:undo")
                            undoBar.shown = false
                            undoHide.stop()
                        }
                    }
                }
                // the time left to take it back
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 3
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: (parent.width - 30) * undoBar.remaining
                    height: 2
                    radius: 1
                    color: "#3df5f5f7"
                }
                NumberAnimation {
                    id: undoCountdown
                    target: undoBar
                    property: "remaining"
                    from: 1
                    to: 0
                    duration: undoHide.interval
                }
            }
        }
    }
}
