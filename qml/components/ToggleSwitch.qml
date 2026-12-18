import QtQuick
import "a11y.js" as A11y

Rectangle {
    id: tog
    property bool checked: false
    // what a screen reader calls it ("" = the title of the Settings row it sits in)
    property string accessibleName: ""
    signal toggled(bool value)

    Accessible.role: Accessible.CheckBox
    Accessible.name: accessibleName.length > 0 ? accessibleName : A11y.rowTitle(tog)
    Accessible.description: A11y.rowDesc(tog)
    Accessible.checkable: true
    Accessible.checked: checked
    Accessible.focusable: true
    Accessible.onToggleAction: tog.toggled(!tog.checked)
    Accessible.onPressAction: tog.toggled(!tog.checked)

    width: 42
    height: 24
    radius: 12
    color: checked ? (Backend.theme.accent || "#0a84ff") : (ma.containsMouse ? (Backend.theme.hover || "#2c2c34") : (Backend.theme.raised || "#17171b"))
    border.width: checked ? 0 : 1
    border.color: Backend.theme.hairline || "#18ffffff"

    Behavior on color { ColorAnimation { duration: Motion.fast } }

    Rectangle {
        width: ma.pressed ? 21 : 18
        height: 18
        radius: 9
        y: 3
        x: tog.checked ? (tog.width - width - 3) : 3
        color: tog.checked ? (Backend.theme.onAccent || "#ffffff") : (Backend.theme.text || "#f5f5f7")

        Behavior on x { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
        Behavior on width { NumberAnimation { duration: Motion.fast } }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tog.toggled(!tog.checked)
    }
}
