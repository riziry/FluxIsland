pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Flux

// What goes inside the floating window (extension.json → "float"). The island draws the window
// around it: the strip you drag it by, close, and the tuck into the screen's edge. It remembers
// where the window was. Guide: docs/extensions/windows.md
ExtFloat {
    id: win
    title: "Notes"

    // a list kept between runs: newest first, at most 20
    readonly property var items: ext ? ext.store.get("items", []) : []
    function add(text) {
        var t = text.trim()
        if (t === "") return
        ext.store.set("items", [t].concat(items).slice(0, 20))
    }
    function remove(i) {
        var copy = items.slice()
        copy.splice(i, 1)
        ext.store.set("items", copy)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 6
        spacing: 8

        // where you write one
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            radius: 10
            color: Theme.raised
            TextInput {
                id: input
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                font.family: Theme.font
                font.pixelSize: 13
                color: Theme.text
                selectionColor: Theme.accentSoft
                selectByMouse: true
                clip: true
                onAccepted: { win.add(text); text = "" }
            }
            Text {
                anchors.fill: input
                verticalAlignment: Text.AlignVCenter
                visible: input.text.length === 0
                text: "Note something, then Enter"
                font: input.font
                color: Theme.text3
            }
        }

        // what's noted (a list re-published as it changes: by count, each row reads its item)
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: win.items.length
            boundsBehavior: Flickable.StopAtBounds
            delegate: Card {
                id: row
                required property int index
                width: ListView.view.width
                height: 34
                hovered: rowMouse.containsMouse
                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                }
                Text {
                    anchors.left: parent.left
                    anchors.right: del.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.items[row.index] || ""
                    elide: Text.ElideRight
                    font.family: Theme.font
                    font.pixelSize: 13
                    color: Theme.text
                }
                IconButton {
                    id: del
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    size: 26
                    iconSize: 11
                    glyph: "close"
                    onClicked: win.remove(row.index)
                }
            }
        }
    }
}
