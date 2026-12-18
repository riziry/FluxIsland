import QtQuick
import "a11y.js" as A11y

// A text box for Settings. `value` is the setting (shown while the box isn't being edited);
// `committed(text)` fires when the edit ends with a different text (Enter, Tab or clicking away).
//
//   password       hides what's typed (keys)
//   clearOnCommit  empties itself after a commit (keys: the saved one is never shown back)
Rectangle {
    id: box
    property string value: ""
    property string placeholder: ""
    property bool password: false
    property bool mono: false
    property bool clearOnCommit: false
    signal committed(string text)

    width: 220
    height: 32
    radius: 8
    color: Backend.theme.surface || "#0b0b0d"
    border.width: input.activeFocus ? 1.2 : 1
    border.color: input.activeFocus
        ? (Backend.theme.accentEdge || "#730a84ff")
        : (inputHover.containsMouse ? (Backend.theme.glassEdge || "#26ffffff") : (Backend.theme.hairline || "#20ffffff"))

    onValueChanged: if (!input.activeFocus) input.text = value
    // back to the setting's value (a commit that wasn't taken)
    function reset() { input.text = box.value }

    MouseArea {
        id: inputHover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.IBeamCursor
        onClicked: input.forceActiveFocus()
    }

    TextInput {
        id: input
        // a screen reader names the field after its placeholder or its Settings row
        Accessible.name: box.placeholder.length > 0 ? box.placeholder : A11y.rowTitle(box)
        Accessible.passwordEdit: box.password
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        echoMode: box.password ? TextInput.Password : TextInput.Normal
        font.family: box.mono ? (Backend.theme.monoFontFamily || "Consolas") : (Backend.theme.fontFamily || "Segoe UI")
        font.pixelSize: 12
        color: Backend.theme.text || "#f5f5f7"
        selectionColor: Backend.theme.accent || "#0a84ff"
        selectByMouse: true

        Component.onCompleted: text = box.value
        onEditingFinished: {
            if (box.clearOnCommit) {
                if (text.trim().length > 0) box.committed(text)
                text = ""
            } else if (text !== box.value) {
                box.committed(text)
            }
        }

        Text {
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            visible: input.text.length === 0
            text: box.placeholder
            font: input.font
            color: Backend.theme.text3 || "#66f5f5f7"
            elide: Text.ElideRight
        }
    }
}
