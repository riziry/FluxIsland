import QtQuick
import "../components"

// What an extension adds, as small chips: Page, Window, Game(s), Tile(s), Helper.
Row {
    id: badges
    property var e: ({})
    // icons only (a narrow row)
    property bool compact: false
    spacing: 4

    readonly property var items: {
        var a = e.adds || ({})
        var out = []
        if (a.page) out.push(["layers", "Page"])
        if (a.float) out.push(["popout", "Window"])
        if (a.games > 0) out.push(["games", a.games > 1 ? a.games + " games" : "Game"])
        if (a.tiles > 0) out.push(["home", a.tiles > 1 ? a.tiles + " tiles" : "Tile"])
        if (a.helper) out.push(["terminal", "Helper"])
        return out
    }

    Repeater {
        model: badges.items.length
        delegate: Rectangle {
            id: chip
            required property int index
            readonly property var it: badges.items[index] || ["", ""]
            height: 18
            width: badges.compact ? 18 : chipRow.implicitWidth + 12
            radius: 9
            color: Backend.theme.hover || "#222228"
            Row {
                id: chipRow
                anchors.centerIn: parent
                spacing: 4
                FluentIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: chip.it[0]
                    iconSize: 9
                    iconColor: Backend.theme.text2 || "#99f5f5f7"
                }
                Text {
                    visible: !badges.compact
                    anchors.verticalCenter: parent.verticalCenter
                    text: chip.it[1]
                    color: Backend.theme.text2 || "#99f5f5f7"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 10
                    font.weight: Font.Medium
                }
            }
        }
    }
}
