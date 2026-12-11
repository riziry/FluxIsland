import QtQuick
import QtQuick.Layouts

// A list of words: each a chip (× takes it out), and a box to add one (Enter).
//
//   value        the list (strings)
//   placeholder  what the box says
//   changed(l)   the new list
ColumnLayout {
    id: field
    property var value: []
    property string placeholder: "Add…"
    property int fieldWidth: 240
    signal changed(var list)
    spacing: 6

    // (a list from the island is Qt's own list type: .length and [i], not a JS array)
    readonly property var items: {
        var v = value
        if (v === undefined || v === null || typeof v !== "object" || typeof v.length !== "number") return []
        var out = []
        for (var i = 0; i < v.length; ++i) out.push(String(v[i]))
        return out
    }
    function without(i) { var l = items.slice(); l.splice(i, 1); return l }

    // (in the order they're kept, lined up with the box under them)
    Flow {
        visible: field.items.length > 0
        Layout.preferredWidth: field.fieldWidth
        Layout.alignment: Qt.AlignRight
        spacing: 4
        Repeater {
            model: field.items.length
            delegate: Rectangle {
                id: chip
                required property int index
                height: 24
                width: chipRow.implicitWidth + 14
                radius: 12
                color: Backend.theme.hover || "#222228"
                border.width: 1
                border.color: Backend.theme.hairline || "#20ffffff"
                Row {
                    id: chipRow
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: field.items[chip.index]
                        color: Backend.theme.text || "#f5f5f7"
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 11
                    }
                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        size: 16
                        iconSize: 7
                        glyph: "close"
                        tooltipText: "Remove"
                        onClicked: field.changed(field.without(chip.index))
                    }
                }
            }
        }
    }
    SettingInput {
        Layout.alignment: Qt.AlignRight
        width: field.fieldWidth
        clearOnCommit: true
        placeholder: field.placeholder
        onCommitted: function(t) {
            // (a comma would split it in the config file: several at once)
            var add = t.split(",").map(function(x) { return x.trim() }).filter(function(x) { return x.length > 0 })
            if (add.length) field.changed(field.items.concat(add))
        }
    }
}
