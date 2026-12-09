import QtQuick
import Flux

// What goes inside the floating window. The island draws the window around it (drag it by the strip
// at its top, close it, push it to the screen's edge to tuck it away) and remembers where it was.
ExtFloat {
    id: note
    title: "Note"

    readonly property color paper: {
        var p = ext ? ext.settings.paper : "yellow"
        return p === "pink" ? "#ff9ec7" : p === "blue" ? "#9ecbff" : p === "green" ? "#a8e6a1" : "#ffe58a"
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: 10
        color: Qt.rgba(note.paper.r, note.paper.g, note.paper.b, 0.16)

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: 12
            contentHeight: edit.paintedHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            TextEdit {
                id: edit
                width: flick.width
                wrapMode: TextEdit.Wrap
                font.family: Theme.font
                font.pixelSize: 14
                color: Theme.text
                selectionColor: Theme.accentSoft
                selectByMouse: true
                // what was written last time
                Component.onCompleted: text = note.ext ? note.ext.store.get("text", "") : ""
                // kept a moment after you stop typing (not on every key)
                onTextChanged: saveLater.restart()
                onCursorRectangleChanged: {
                    if (cursorRectangle.y < flick.contentY) flick.contentY = cursorRectangle.y
                    else if (cursorRectangle.y + cursorRectangle.height > flick.contentY + flick.height)
                        flick.contentY = cursorRectangle.y + cursorRectangle.height - flick.height
                }
            }
        }
        Text {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.margins: 12
            visible: edit.text.length === 0
            text: "Write something…"
            font.family: Theme.font
            font.pixelSize: 14
            color: Theme.text3
        }
    }

    Timer {
        id: saveLater
        interval: 600
        onTriggered: if (note.ext) note.ext.store.set("text", edit.text)
    }
    // closed while a save was still waiting: keep it now
    Component.onDestruction: if (saveLater.running && note.ext) note.ext.store.set("text", edit.text)
}
