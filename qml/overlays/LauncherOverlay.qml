import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"
import "../components/listsync.js" as ListSync

// The launcher (Alt+Space). Empty, it's a compact start: hints that teach what it understands, a row
// of the apps you use most (arrows + Enter), and "All apps" for the whole list. Typing, it's the
// results, grouped under headings (Rust: features/launcher.rs sorts and labels them), the matched
// letters lit, the selection gliding from row to row. Sizes here are the ones
// `Launcher::overlay_height` adds up: keep the two in step.
Item {
    id: launcherView
    readonly property var l: Backend.launcher || ({})
    readonly property var results: l.results || []
    readonly property var frequent: l.frequent || []
    readonly property var allApps: l.allApps || []
    readonly property int selectedIdx: l.selected || 0
    readonly property bool browseAll: l.browseAll || false
    readonly property bool hasQuery: searchBox.text.trim().length > 0

    // sizes (Launcher::overlay_height counts on them)
    readonly property int rowH: 46
    readonly property int calcRowH: 54
    readonly property int headingH: 24

    // Keep the field in step when the query is changed from outside (e.g. `--ipc launcher <text>`),
    // but never overwrite what the user is typing with an echo of an earlier keystroke.
    property string lastSentQuery: ""
    readonly property string backendQuery: l.query || ""
    onBackendQueryChanged: {
        if (backendQuery !== lastSentQuery && searchBox.text !== backendQuery) {
            lastSentQuery = backendQuery
            searchBox.text = backendQuery
        }
    }

    // keyed rows: a result that stays while you type stays put (and glides if it moves), new ones
    // come in, gone ones go out, instead of the whole list being rebuilt per keystroke
    ListModel { id: rows }
    onResultsChanged: ListSync.sync(rows, results, "key")

    Connections {
        target: Backend
        function onFocusInputRequested(target) {
            if (target === "launcher") {
                Backend.setKeyboardFocusAllowed(true, true)
                searchBox.forceActiveFocus()
            }
        }
    }

    // ---- entrance: the bar settles in, then what's under it ------------------------------------
    property real enterBar: 1
    property real enterBody: 1
    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: launcherView; property: "enterBar"; from: 0; to: 1; duration: Motion.dur("cascade", 320); easing: Motion.curve("cascade", Easing.OutQuint) }
        SequentialAnimation {
            PauseAnimation { duration: Motion.dur("cascade", 70) }
            NumberAnimation { target: launcherView; property: "enterBody"; from: 0; to: 1; duration: Motion.dur("cascade", 380); easing: Motion.curve("cascade", Easing.OutQuint) }
        }
    }

    function opened() {
        Backend.setKeyboardFocusAllowed(true, true)
        searchBox.text = Backend.launcher.query || ""
        searchBox.forceActiveFocus()
        if (Motion.enabled("cascade")) {
            enterBar = 0
            enterBody = 0
            enterAnim.restart()
        }
    }
    onVisibleChanged: if (visible) opened()
    // built by the first Alt+Space (it's built when first needed): already on screen
    Component.onCompleted: {
        ListSync.sync(rows, results, "key")
        if (visible) opened()
    }

    // The matched part of a title, lit in the accent ("note" in "Note**pad**"). Plain text for the
    // rest (escaped: a title may hold < or &).
    function lit(title, query) {
        var esc = function(s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
        var q = query.trim().replace(/^[\/?>:]\s*/, "")
        var at = q.length > 0 ? title.toLowerCase().indexOf(q.toLowerCase()) : -1
        if (at < 0)
            return esc(title)
        var accent = Backend.theme.accent || "#0a84ff"
        return esc(title.slice(0, at)) + "<font color=\"" + accent + "\">" + esc(title.slice(at, at + q.length))
            + "</font>" + esc(title.slice(at + q.length))
    }

    // A small key cap ("↵", "Esc", "/").
    component KeyCap: Rectangle {
        property string label: ""
        implicitWidth: Math.max(18, capText.implicitWidth + 10)
        implicitHeight: 18
        radius: 5
        color: "#14ffffff"
        border.width: 1
        border.color: "#22ffffff"
        Text {
            id: capText
            anchors.centerIn: parent
            text: parent.label
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 10
            font.weight: Font.DemiBold
            color: Backend.theme.text2 || "#aaf5f5f7"
        }
    }

    // An app tile (frequent apps, All apps).
    component AppTile: Rectangle {
        id: tile
        property var app: ({})
        property bool selected: false
        signal picked()
        signal hovered()
        width: 84
        height: 84
        radius: 14
        color: selected ? "#1affffff" : (tileMa.containsMouse ? "#12ffffff" : "transparent")
        border.width: selected ? 1 : 0
        border.color: Backend.theme.accentEdge || "#730a84ff"
        scale: tileMa.pressed ? 0.94 : 1.0
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }

        Column {
            anchors.centerIn: parent
            spacing: 6
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 34
                height: 34
                Image {
                    anchors.fill: parent
                    source: tile.app.iconUrl || ""
                    fillMode: Image.PreserveAspectFit
                    visible: (tile.app.iconUrl || "").length > 0
                }
                Rectangle {
                    anchors.fill: parent
                    visible: (tile.app.iconUrl || "").length === 0
                    radius: 10
                    color: "#12ffffff"
                    FluentIcon {
                        anchors.centerIn: parent
                        glyph: "app"
                        iconSize: 16
                        iconColor: Backend.theme.text2 || "#99f5f5f7"
                    }
                }
            }
            Text {
                width: 76
                horizontalAlignment: Text.AlignHCenter
                text: tile.app.name || ""
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 11
                font.weight: tile.selected ? Font.DemiBold : Font.Medium
                maximumLineCount: 2
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                color: Backend.theme.text || "#f5f5f7"
            }
        }
        MouseArea {
            id: tileMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: tile.hovered()
            onClicked: tile.picked()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 14
        anchors.bottomMargin: 10
        spacing: 10

        // ---- the search bar ----------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 46
            radius: 14
            color: Backend.theme.raised || "#17171b"
            border.width: 1
            border.color: searchBox.activeFocus
                ? (Backend.theme.accentEdge || "#730a84ff")
                : (Backend.theme.hairline || "#18ffffff")
            opacity: 0.3 + 0.7 * launcherView.enterBar
            transform: Translate { y: -6 * (1 - launcherView.enterBar) }
            Behavior on border.color { ColorAnimation { duration: Motion.fast } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 10
                spacing: 10

                FluentIcon {
                    glyph: "search"
                    iconSize: 16
                    iconColor: Backend.theme.accent || "#0a84ff"
                }

                TextInput {
                    id: searchBox
                    Layout.fillWidth: true
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 16
                    color: Backend.theme.text || "#f5f5f7"
                    selectionColor: Backend.theme.accent || "#0a84ff"
                    clip: true

                    Text {
                        visible: searchBox.text.length === 0
                        text: "Search apps, files and more"
                        width: searchBox.width
                        elide: Text.ElideRight
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 16
                        color: Backend.theme.text3 || "#66f5f5f7"
                    }

                    onTextChanged: {
                        if (text !== (Backend.launcher.query || "")) {
                            launcherView.lastSentQuery = text
                            Backend.dispatch("launcher:query", text)
                        }
                    }

                    Keys.onDownPressed: Backend.dispatch("launcher:moveSel", 1)
                    Keys.onUpPressed: Backend.dispatch("launcher:moveSel", -1)
                    Keys.onTabPressed: Backend.dispatch("launcher:moveSel", 1)
                    Keys.onBacktabPressed: Backend.dispatch("launcher:moveSel", -1)
                    // with nothing typed, left / right walk the frequent apps (the text cursor has
                    // nowhere to go anyway)
                    Keys.onLeftPressed: function(event) {
                        if (text.length === 0) Backend.dispatch("launcher:moveSel", -1)
                        else event.accepted = false
                    }
                    Keys.onRightPressed: function(event) {
                        if (text.length === 0) Backend.dispatch("launcher:moveSel", 1)
                        else event.accepted = false
                    }
                    Keys.onReturnPressed: Backend.dispatch("launcher:exec", launcherView.selectedIdx)
                    Keys.onEnterPressed: Backend.dispatch("launcher:exec", launcherView.selectedIdx)
                    Keys.onEscapePressed: {
                        if (searchBox.text.length > 0) {
                            searchBox.text = ""
                        } else if (launcherView.browseAll) {
                            Backend.dispatch("launcher:browseAll", false)
                        } else {
                            Backend.dispatch("island:collapse")
                        }
                    }
                }

                IconButton {
                    visible: searchBox.text.length > 0
                    size: 26
                    glyph: "close"
                    iconSize: 10
                    onClicked: {
                        searchBox.text = ""
                        searchBox.forceActiveFocus()
                    }
                }
            }
        }

        // ---- what's under it ---------------------------------------------------------------------
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            opacity: launcherView.enterBody
            transform: Translate { y: 8 * (1 - launcherView.enterBody) }

            // The compact start: hints, frequent apps, "All apps"
            Column {
                id: startCol
                anchors.left: parent.left
                anchors.right: parent.right
                visible: !launcherView.hasQuery && !launcherView.browseAll
                spacing: 0

                // hints: each puts what it stands for in the field. One line: in a wide font the
                // last ones that don't fit are left out (never spilled past the edge).
                Flow {
                    width: startCol.width
                    height: 28
                    clip: true
                    spacing: 6
                    Repeater {
                        model: [
                            { glyph: "folder", label: "Files", cap: "/", put: "/" },
                            { glyph: "globe", label: "Web", cap: "?", put: "?" },
                            { glyph: "terminal", label: "Run", cap: ">", put: ">" },
                            { glyph: "timer", label: "Timer", cap: "5m", put: "5 min" },
                            { glyph: "calendar", label: "Schedule", cap: "", put: "schedule " },
                            { glyph: "todo", label: "To-do", cap: "", put: "todo " }
                        ]
                        delegate: Rectangle {
                            height: 28
                            width: chipRow.implicitWidth + 16
                            radius: 14
                            color: chipMa.containsMouse ? "#1affffff" : "#0dffffff"
                            border.width: 1
                            border.color: chipMa.containsMouse ? "#2affffff" : "#14ffffff"
                            scale: chipMa.pressed ? 0.95 : 1.0
                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                            Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }
                            Row {
                                id: chipRow
                                anchors.centerIn: parent
                                spacing: 6
                                FluentIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    glyph: modelData.glyph
                                    iconSize: 12
                                    iconColor: chipMa.containsMouse ? (Backend.theme.accent || "#0a84ff") : (Backend.theme.text2 || "#aaf5f5f7")
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.label
                                    font.family: Backend.theme.fontFamily || "Segoe UI"
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    color: Backend.theme.text || "#f5f5f7"
                                }
                                KeyCap {
                                    visible: modelData.cap.length > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    label: modelData.cap
                                }
                            }
                            MouseArea {
                                id: chipMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    searchBox.text = modelData.put
                                    searchBox.cursorPosition = searchBox.text.length
                                    searchBox.forceActiveFocus()
                                }
                            }
                        }
                    }
                }

                Item { width: 1; height: 12 }

                // frequent apps (Launcher::overlay_height: heading 20 + tiles 84 + 10)
                Text {
                    visible: launcherView.frequent.length > 0
                    height: 20
                    text: "FREQUENTLY USED"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 0.6
                    color: Backend.theme.text3 || "#66f5f5f7"
                }
                Row {
                    visible: launcherView.frequent.length > 0
                    height: 84
                    spacing: 6
                    Repeater {
                        model: launcherView.frequent.length
                        delegate: AppTile {
                            app: launcherView.frequent[index] || ({})
                            selected: !launcherView.hasQuery && index === launcherView.selectedIdx
                            onHovered: Backend.dispatch("launcher:setSel", index)
                            onPicked: Backend.dispatch("launcher:exec", index)
                        }
                    }
                }
                Item { visible: launcherView.frequent.length > 0; width: 1; height: 10 }

                // "All apps" (26)
                Rectangle {
                    width: startCol.width
                    height: 26
                    radius: 8
                    color: allMa.containsMouse ? "#10ffffff" : "transparent"
                    Text {
                        x: 2
                        anchors.verticalCenter: parent.verticalCenter
                        text: "All apps · " + (launcherView.l.totalApps || 0)
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: allMa.containsMouse ? (Backend.theme.text || "#f5f5f7") : (Backend.theme.text2 || "#aaf5f5f7")
                    }
                    FluentIcon {
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: "chevron-right"
                        iconSize: 11
                        iconColor: Backend.theme.text2 || "#aaf5f5f7"
                    }
                    MouseArea {
                        id: allMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.dispatch("launcher:browseAll", true)
                    }
                }
            }

            // Every app
            Item {
                anchors.fill: parent
                visible: !launcherView.hasQuery && launcherView.browseAll

                Rectangle {
                    id: allHead
                    width: parent.width
                    height: 26
                    radius: 8
                    color: lessMa.containsMouse ? "#10ffffff" : "transparent"
                    FluentIcon {
                        x: 4
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: "chevron-left"
                        iconSize: 11
                        iconColor: Backend.theme.text2 || "#aaf5f5f7"
                    }
                    Text {
                        x: 22
                        anchors.verticalCenter: parent.verticalCenter
                        text: "All apps · " + (launcherView.l.totalApps || 0)
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: Backend.theme.text || "#f5f5f7"
                    }
                    MouseArea {
                        id: lessMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.dispatch("launcher:browseAll", false)
                    }
                }

                Flickable {
                    anchors.top: allHead.bottom
                    anchors.topMargin: 6
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    contentWidth: width
                    contentHeight: allFlow.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Flow {
                        id: allFlow
                        width: parent.width
                        spacing: 6
                        Repeater {
                            model: launcherView.allApps.length
                            delegate: AppTile {
                                app: launcherView.allApps[index] || ({})
                                onPicked: Backend.dispatch("launcher:openApp", app.path || "")
                            }
                        }
                    }
                }
            }

            // The results
            ListView {
                id: resList
                anchors.fill: parent
                visible: launcherView.hasQuery
                clip: true
                model: rows
                currentIndex: launcherView.selectedIdx
                highlightFollowsCurrentItem: false
                boundsBehavior: Flickable.StopAtBounds
                onCurrentIndexChanged: Qt.callLater(function() {
                    if (resList.currentIndex >= 0 && resList.currentIndex < resList.count)
                        resList.positionViewAtIndex(resList.currentIndex, ListView.Contain)
                })

                // the selection: glides to the row (not its heading) as the arrows or the pointer move
                highlight: Rectangle {
                    readonly property Item cur: resList.currentItem
                    x: 0
                    width: resList.width
                    y: cur ? cur.y + cur.rowTop : 0
                    height: cur ? cur.rowHeight : launcherView.rowH
                    radius: 12
                    color: "#18ffffff"
                    border.width: 1
                    border.color: "#22ffffff"
                    visible: resList.count > 0
                    Behavior on y { NumberAnimation { duration: Motion.fast; easing.type: Motion.settle } }
                    Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Motion.settle } }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: 18
                        radius: 1.5
                        color: Backend.theme.accent || "#0a84ff"
                    }
                }

                add: Transition {
                    ParallelAnimation {
                        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.normal; easing.type: Motion.enter }
                        NumberAnimation { property: "x"; from: 10; to: 0; duration: Motion.normal; easing.type: Motion.settle }
                    }
                }
                remove: Transition {
                    NumberAnimation { property: "opacity"; to: 0; duration: Motion.fast; easing.type: Motion.exit }
                }
                displaced: Transition {
                    NumberAnimation { properties: "y"; duration: Motion.normal; easing.type: Motion.settle }
                    NumberAnimation { properties: "opacity,x"; to: 1; duration: Motion.fast }
                }

                delegate: Item {
                    id: resRow
                    readonly property bool isSel: index === launcherView.selectedIdx
                    readonly property bool isCalc: model.kind === "calc"
                    readonly property bool hasHeading: model.heading || false
                    readonly property int rowTop: hasHeading ? launcherView.headingH : 0
                    readonly property int rowHeight: isCalc ? launcherView.calcRowH : launcherView.rowH
                    // a quick answer (a sum, a timer, a command, the schedule): its icon in the accent
                    readonly property bool quick: model.kind === "calc" || model.kind === "cmd"
                        || model.kind === "url" || model.kind === "action"
                    width: resList.width
                    height: rowTop + rowHeight

                    Text {
                        visible: resRow.hasHeading
                        x: 6
                        height: launcherView.headingH
                        verticalAlignment: Text.AlignVCenter
                        text: (model.section || "").toUpperCase()
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        font.letterSpacing: 0.6
                        color: Backend.theme.text3 || "#66f5f5f7"
                    }

                    RowLayout {
                        y: resRow.rowTop
                        width: parent.width
                        height: resRow.rowHeight
                        anchors.leftMargin: 0
                        spacing: 10

                        Item { Layout.preferredWidth: 2 }

                        // the icon: the app's / file's own, or its glyph on a plate
                        Item {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            Image {
                                anchors.fill: parent
                                anchors.margins: 1
                                source: model.iconUrl || ""
                                fillMode: Image.PreserveAspectFit
                                visible: (model.iconUrl || "").length > 0
                            }
                            Rectangle {
                                anchors.fill: parent
                                visible: (model.iconUrl || "").length === 0
                                radius: 9
                                color: resRow.quick ? (Backend.theme.accentSoft || "#2e0a84ff") : "#10ffffff"
                                FluentIcon {
                                    anchors.centerIn: parent
                                    glyph: model.glyph || "app"
                                    iconSize: 15
                                    iconColor: resRow.quick ? (Backend.theme.accent || "#0a84ff") : (Backend.theme.text2 || "#99f5f5f7")
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: launcherView.lit(model.title || "", searchBox.text)
                                textFormat: Text.StyledText
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: resRow.isCalc ? 17 : 13
                                font.weight: Font.DemiBold
                                color: Backend.theme.text || "#f5f5f7"
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: (model.sub || "").length > 0
                                text: model.sub || ""
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: 11
                                color: Backend.theme.text2 || "#99f5f5f7"
                                elide: Text.ElideRight
                            }
                        }

                        // what Enter does, on the selected row
                        Row {
                            Layout.rightMargin: 8
                            spacing: 6
                            opacity: resRow.isSel ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: model.actionLabel || "Open"
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: Backend.theme.text2 || "#aaf5f5f7"
                            }
                            KeyCap {
                                anchors.verticalCenter: parent.verticalCenter
                                label: "↵"
                            }
                        }
                    }

                    MouseArea {
                        y: resRow.rowTop
                        width: parent.width
                        height: resRow.rowHeight
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: Backend.dispatch("launcher:setSel", index)
                        onClicked: Backend.dispatch("launcher:exec", index)
                    }
                }
            }
        }

        // ---- key hints (8 above, 22 tall) --------------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 22
            spacing: 6
            opacity: 0.85 * launcherView.enterBody

            KeyCap { label: launcherView.hasQuery ? "↑↓" : "←→" }
            Text {
                text: "Select"
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 10
                color: Backend.theme.text3 || "#66f5f5f7"
            }
            Item { Layout.preferredWidth: 6 }
            KeyCap { label: "↵" }
            Text {
                text: "Open"
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 10
                color: Backend.theme.text3 || "#66f5f5f7"
            }
            Item { Layout.preferredWidth: 6 }
            KeyCap { label: "Esc" }
            Text {
                text: searchBox.text.length > 0 ? "Clear" : (launcherView.browseAll ? "Back" : "Close")
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 10
                color: Backend.theme.text3 || "#66f5f5f7"
            }
            Item { Layout.fillWidth: true }
            Text {
                text: launcherView.l.indexing ? "Indexing files…"
                    : (launcherView.hasQuery ? (launcherView.results.length + (launcherView.results.length === 1 ? " result" : " results")) : "")
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 10
                color: Backend.theme.text3 || "#66f5f5f7"
            }
        }
    }
}
