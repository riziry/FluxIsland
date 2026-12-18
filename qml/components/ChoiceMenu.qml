import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "a11y.js" as A11y

// A choice among many (or long) options: a button with the one picked, and a list under it.
//
//   model         the options: strings, or { value, label }
//   currentValue  the one picked (its value)
//   selected(v)   another was picked
Rectangle {
    id: menu
    property var model: []
    property string currentValue: ""
    property int menuWidth: 180
    signal selected(string value)

    // a screen reader reads it as a drop-down: its Settings row's title, the choice picked
    Accessible.role: Accessible.ComboBox
    Accessible.name: A11y.rowTitle(menu)
    Accessible.description: currentLabel
    Accessible.focusable: true
    Accessible.onPressAction: list.opened ? list.close() : list.open()

    function valueOf(m) { return typeof m === "string" ? m : (m.value || "") }
    function labelOf(m) { return typeof m === "string" ? m : (m.label || m.value || "") }
    readonly property string currentLabel: {
        for (var i = 0; i < model.length; ++i)
            if (valueOf(model[i]) === currentValue) return labelOf(model[i])
        return currentValue
    }

    width: menuWidth
    height: 32
    radius: 8
    color: pick.containsMouse || list.opened ? (Backend.theme.hover || "#222228") : (Backend.theme.surface || "#0b0b0d")
    border.width: 1
    border.color: list.opened ? (Backend.theme.accentEdge || "#730a84ff") : (Backend.theme.hairline || "#20ffffff")
    Behavior on color { ColorAnimation { duration: Motion.fast } }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 8
        spacing: 6
        Text {
            Layout.fillWidth: true
            text: menu.currentLabel
            elide: Text.ElideRight
            color: Backend.theme.text || "#f5f5f7"
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 12
        }
        FluentIcon {
            glyph: "chevron-down"
            iconSize: 10
            iconColor: Backend.theme.text2 || "#99f5f5f7"
            rotation: list.opened ? 180 : 0
            Behavior on rotation { NumberAnimation { duration: Motion.fast; easing.type: Motion.move } }
        }
    }
    MouseArea {
        id: pick
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: list.opened ? list.close() : list.open()
    }

    Popup {
        id: list
        y: menu.height + 4
        width: menu.width
        padding: 4
        height: Math.min(260, col.implicitHeight + 8)
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        background: Rectangle {
            radius: 10
            color: Backend.theme.raised || "#17171b"
            border.width: 1
            border.color: Backend.theme.glassEdge || Backend.theme.hairline || "#26ffffff"
        }
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.fast; easing.type: Motion.enter } }
        exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Motion.fast; easing.type: Motion.move } }
        contentItem: Flickable {
            clip: true
            contentHeight: col.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: col
                width: parent.width
                spacing: 1
                Repeater {
                    model: menu.model.length
                    delegate: Rectangle {
                        id: opt
                        required property int index
                        readonly property var m: menu.model[index]
                        readonly property bool current: menu.valueOf(m) === menu.currentValue
                        Accessible.role: Accessible.MenuItem
                        Accessible.name: menu.labelOf(m)
                        Accessible.checkable: true
                        Accessible.checked: current
                        Accessible.onPressAction: { var v = menu.valueOf(opt.m); list.close(); if (v !== menu.currentValue) menu.selected(v) }
                        width: col.width
                        height: 30
                        radius: 7
                        color: optMouse.containsMouse ? (Backend.theme.hover || "#222228")
                             : current ? (Backend.theme.accentSoft || "#300a84ff") : "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 6
                            Text {
                                Layout.fillWidth: true
                                text: menu.labelOf(opt.m)
                                elide: Text.ElideRight
                                color: Backend.theme.text || "#f5f5f7"
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: 12
                                font.weight: opt.current ? Font.DemiBold : Font.Normal
                            }
                            FluentIcon {
                                visible: opt.current
                                glyph: "check"
                                iconSize: 10
                                iconColor: Backend.theme.accent || "#0a84ff"
                            }
                        }
                        MouseArea {
                            id: optMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var v = menu.valueOf(opt.m)
                                list.close()
                                if (v !== menu.currentValue) menu.selected(v)
                            }
                        }
                    }
                }
            }
        }
    }
}
