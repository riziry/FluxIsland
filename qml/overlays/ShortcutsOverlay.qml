import QtQuick
import "../components"

// Every shortcut on one page: ? or F1 in the open island, "Keyboard shortcuts" in the island's menu,
// a shortcut of its own (Settings → Shortcuts) or `--ipc shortcuts`. The global shortcuts as they're
// set now (the settings slice's hotkeyRows), then the keys and the mouse inside the island.
//
// Laid out with fixed column widths and anchors (not Layouts): a long line or a wide font shortens
// its words with "…" and never pushes the list past the island's edge.
Item {
    id: keysView
    readonly property var rows: Backend.settings.hotkeyRows || []
    // the global shortcuts that are set (one without keys has nothing to show)
    readonly property var setRows: {
        var out = []
        for (var i = 0; i < rows.length; ++i)
            if ((rows[i].combo || "").length > 0) out.push(rows[i])
        return out
    }
    readonly property var islandKeys: [
        { keys: "← →", what: "Change page" },
        { keys: "1 – 8", what: "Go to a page" },
        { keys: "Space", what: "Play / pause (or timer)" },
        { keys: "Esc", what: "Close the island" },
        { keys: "? · F1", what: "This list" }
    ]
    readonly property var mouseActions: [
        { keys: "Hover · Click", what: "Open the island" },
        { keys: "Scroll", what: "Volume (closed)" },
        { keys: "Middle-click", what: "Play / pause" },
        { keys: "Right-click", what: "The menu" },
        { keys: "Drop files", what: "Onto the Shelf" }
    ]
    readonly property string font: Backend.theme.fontFamily || "Segoe UI"

    // A row: what it does, then its keys as caps on the right ("Ctrl+Alt+I" → Ctrl · Alt · I)
    component KeyRow: Item {
        id: kr
        required property string keys
        required property string what
        width: parent ? parent.width : 200
        height: 20
        Accessible.role: Accessible.StaticText
        Accessible.name: kr.what + ": " + kr.keys
        Row {
            id: caps
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Repeater {
                model: kr.keys.indexOf("+") > 0 ? kr.keys.split("+") : [kr.keys]
                delegate: Rectangle {
                    required property string modelData
                    width: Math.max(20, capText.implicitWidth + 10)
                    height: 18
                    radius: 6
                    color: Backend.theme.raised || "#17171b"
                    border.width: 1
                    border.color: Backend.theme.hairline || "#20ffffff"
                    Text {
                        id: capText
                        anchors.centerIn: parent
                        text: modelData
                        font.family: keysView.font
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        color: Backend.theme.text || "#f5f5f7"
                    }
                }
            }
        }
        Text {
            anchors.left: parent.left
            anchors.right: caps.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: kr.what
            elide: Text.ElideRight
            font.family: keysView.font
            font.pixelSize: 12
            color: Backend.theme.text2 || "#99f5f5f7"
        }
    }

    component Heading: Text {
        width: parent ? parent.width : 200
        topPadding: 4
        elide: Text.ElideRight
        font.family: keysView.font
        font.pixelSize: 10
        font.weight: Font.Bold
        font.letterSpacing: 0.8
        color: Backend.theme.text3 || "#66f5f5f7"
    }

    // ---- header: the title, where to change them, Change and close
    Item {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 18
        anchors.rightMargin: 14
        anchors.topMargin: 14
        height: 38

        Row {
            id: headerButtons
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            PillButton {
                anchors.verticalCenter: parent.verticalCenter
                glyph: "keyboard"
                text: "Change"
                pillHeight: 28
                hPad: 11
                fontSize: 11
                onClicked: {
                    Backend.dispatch("island:escape")
                    Backend.dispatch("settings:open", "shortcuts")
                }
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                glyph: "close"
                size: 26
                iconSize: 10
                tooltipText: "Close (Esc)"
                onClicked: Backend.dispatch("island:escape")
            }
        }
        Column {
            anchors.left: parent.left
            anchors.right: headerButtons.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            Text {
                width: parent.width
                elide: Text.ElideRight
                text: "Keyboard shortcuts"
                font.family: keysView.font
                font.pixelSize: 15
                font.weight: Font.DemiBold
                color: Backend.theme.text || "#f5f5f7"
            }
            Text {
                width: parent.width
                elide: Text.ElideRight
                text: "Change them in Settings → Shortcuts, or the config file."
                font.family: keysView.font
                font.pixelSize: 11
                color: Backend.theme.text2 || "#99f5f5f7"
            }
        }
    }

    // ---- the two columns (scroll if a big font makes them taller than the island)
    Flickable {
        id: flick
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 10
        anchors.bottomMargin: 12
        clip: true
        contentWidth: width
        contentHeight: Math.max(leftCol.height, rightCol.height)
        boundsBehavior: Flickable.StopAtBounds

        readonly property real gap: 22
        // the island-wide shortcuts have the longer names: a little more room on the left
        readonly property real colW: Math.max(0, (width - gap) * 0.54)
        readonly property real colW2: Math.max(0, width - gap - colW)

        // anywhere
        Column {
            id: leftCol
            width: flick.colW
            spacing: 5
            Heading { text: "ANYWHERE" }
            Repeater {
                model: keysView.setRows.length
                delegate: KeyRow {
                    required property int index
                    keys: keysView.setRows[index].combo || ""
                    what: keysView.setRows[index].label || ""
                }
            }
            Text {
                visible: keysView.setRows.length === 0
                text: "None set."
                font.family: keysView.font
                font.pixelSize: 12
                color: Backend.theme.text3 || "#66f5f5f7"
            }
        }

        // in the island
        Column {
            id: rightCol
            x: flick.colW + flick.gap
            width: flick.colW2
            spacing: 5
            Heading { text: "IN THE OPEN ISLAND" }
            Repeater {
                model: keysView.islandKeys
                delegate: KeyRow {
                    required property var modelData
                    keys: modelData.keys
                    what: modelData.what
                }
            }
            Heading { text: "MOUSE" }
            Repeater {
                model: keysView.mouseActions
                delegate: KeyRow {
                    required property var modelData
                    keys: modelData.keys
                    what: modelData.what
                }
            }
            Heading { text: "GAMES" }
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                text: "Blocks: ← → ↑ ↓, Space, P.  Sudoku: 1–9, arrows, Backspace."
                font.family: keysView.font
                font.pixelSize: 11
                color: Backend.theme.text2 || "#99f5f5f7"
            }
        }
    }
}
