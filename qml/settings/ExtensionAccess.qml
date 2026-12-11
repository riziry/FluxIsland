import QtQuick
import QtQuick.Layouts
import "../components"

// What a read of an extension found (src/extensions/review.rs), a row each, the most serious
// first: an icon tinted by how far it reaches (red: your PC itself; orange: outside the island;
// grey: inside the island), what it is, a line about it, and where in its files it was seen.
// Shown before an install (ExtensionReview.qml) and in an installed one's details. `items` is the
// slice's list of findings.
ColumnLayout {
    id: acc
    property var items: []
    // (an update) mark what the copy you have couldn't do
    property bool markNew: false
    spacing: 0

    function tint(level) {
        if (level === "high") return Backend.theme.red || "#ff453a"
        if (level === "medium") return Backend.theme.orange || "#ff9f0a"
        return Backend.theme.text2 || "#99f5f5f7"
    }
    function soft(level) {
        if (level === "high") return Backend.theme.redSoft || "#33ff453a"
        if (level === "medium") return Backend.theme.orangeSoft || "#33ff9f0a"
        return Backend.theme.hover || "#222228"
    }
    readonly property var glyphs: ({
        helper: "terminal", programs: "blocks", processes: "app", system: "shield", watch: "eye",
        control: "keyboard", "files-write": "edit", hidden: "eye-off", island: "puzzle", network: "globe",
        files: "folder", clipboard: "copy", open: "popout", bundled: "database", links: "globe",
        commands: "bolt", notes: "bell", data: "database", paths: "folder", adds: "extension"
    })

    Repeater {
        model: acc.items.length
        delegate: RowLayout {
            id: row
            required property int index
            readonly property var f: acc.items[index] || ({})
            readonly property var at: f.at || []
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            Layout.topMargin: 6
            Layout.bottomMargin: 6
            spacing: 12

            Rectangle {
                Layout.alignment: Qt.AlignTop
                implicitWidth: 30
                implicitHeight: 30
                radius: 9
                color: acc.soft(row.f.level)
                FluentIcon {
                    anchors.centerIn: parent
                    glyph: acc.glyphs[row.f.key] || "info"
                    iconSize: 14
                    iconColor: acc.tint(row.f.level)
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        Layout.fillWidth: true
                        text: row.f.title || ""
                        color: Backend.theme.text || "#f5f5f7"
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        wrapMode: Text.WordWrap
                    }
                    Rectangle {
                        visible: acc.markNew && row.f.new === true
                        Layout.alignment: Qt.AlignTop
                        implicitWidth: newText.implicitWidth + 12
                        implicitHeight: 18
                        radius: 9
                        color: Backend.theme.accentSoft || "#300a84ff"
                        Text {
                            id: newText
                            anchors.centerIn: parent
                            text: "New"
                            color: Backend.theme.accent || "#0a84ff"
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: row.f.detail || ""
                    color: Backend.theme.text2 || "#99f5f5f7"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 12
                    lineHeight: 1.12
                    wrapMode: Text.WordWrap
                }
                // where in its files (to go and read it)
                Text {
                    Layout.fillWidth: true
                    visible: row.at.length > 0
                    text: "Seen in " + row.at.join("  ·  ")
                    color: Backend.theme.text3 || "#66f5f5f7"
                    font.family: Backend.theme.monoFontFamily || "Consolas"
                    font.pixelSize: 11
                    wrapMode: Text.WrapAnywhere
                }
            }
        }
    }
}
