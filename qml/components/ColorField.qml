import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A color: its swatch (a click offers a few), and its #hex to type.
//
//   value          "#rrggbb" / "#aarrggbb", or "" (none)
//   allowNone      "" may be picked (the extension picks its own)
//   picked(color)  another was picked or typed ("" for none)
RowLayout {
    id: field
    property string value: ""
    property bool allowNone: true
    signal picked(string color)
    spacing: 8

    // the theme's own colors first, then the rainbow
    readonly property var swatches: {
        var t = Backend.theme || ({})
        var out = []
        var add = function(c) { if (c && out.indexOf(String(c)) < 0) out.push(String(c)) }
        add(t.accent); add(t.red); add(t.orange); add(t.yellow); add(t.green)
        var r = t.rainbow || ["#ff5f6d", "#ffa74f", "#ffe066", "#7ae582", "#5ac8fa", "#a78bfa", "#f472b6"]
        for (var i = 0; i < r.length; ++i) add(r[i])
        add("#ffffff"); add("#8e8e93")
        return out.slice(0, 14)
    }
    function valid(c) { return /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(c) }

    Rectangle {
        id: swatch
        implicitWidth: 30
        implicitHeight: 30
        radius: 8
        color: field.value !== "" ? field.value : (Backend.theme.surface || "#0b0b0d")
        border.width: 1
        border.color: swatchMenu.opened ? (Backend.theme.accentEdge || "#730a84ff") : (Backend.theme.glassEdge || "#26ffffff")
        // none: a slash across
        Rectangle {
            visible: field.value === ""
            anchors.centerIn: parent
            width: parent.width * 0.9
            height: 1.5
            rotation: -45
            color: Backend.theme.text3 || "#66f5f5f7"
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: swatchMenu.opened ? swatchMenu.close() : swatchMenu.open()
        }

        Popup {
            id: swatchMenu
            y: swatch.height + 6
            x: Math.min(0, -(width - swatch.width))
            padding: 10
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
            background: Rectangle {
                radius: 12
                color: Backend.theme.raised || "#17171b"
                border.width: 1
                border.color: Backend.theme.glassEdge || Backend.theme.hairline || "#26ffffff"
            }
            enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.fast; easing.type: Motion.enter } }
            exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Motion.fast; easing.type: Motion.move } }
            contentItem: Grid {
                columns: 7
                spacing: 6
                Repeater {
                    model: field.swatches.length + (field.allowNone ? 1 : 0)
                    delegate: Rectangle {
                        id: sw
                        required property int index
                        readonly property bool none: index >= field.swatches.length
                        readonly property string c: none ? "" : field.swatches[index]
                        readonly property bool current: none ? field.value === "" : Qt.colorEqual(c, field.value || "transparent")
                        width: 22
                        height: 22
                        radius: 11
                        color: none ? (Backend.theme.surface || "#0b0b0d") : c
                        border.width: current ? 2 : 1
                        border.color: current ? (Backend.theme.text || "#f5f5f7") : (Backend.theme.hairline || "#20ffffff")
                        scale: swMouse.containsMouse ? 1.12 : 1
                        Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }
                        Rectangle {
                            visible: sw.none
                            anchors.centerIn: parent
                            width: parent.width * 0.8
                            height: 1.5
                            rotation: -45
                            color: Backend.theme.text3 || "#66f5f5f7"
                        }
                        MouseArea {
                            id: swMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                swatchMenu.close()
                                if (!sw.current) field.picked(sw.c)
                            }
                        }
                    }
                }
            }
        }
    }
    SettingInput {
        id: hexBox
        width: 96
        mono: true
        value: field.value
        placeholder: field.allowNone ? "none" : "#rrggbb"
        onCommitted: function(t) {
            var c = t.trim()
            if (c !== "" && c.charAt(0) !== "#") c = "#" + c
            if (c === "" ? field.allowNone : field.valid(c)) field.picked(c.toLowerCase())
            else hexBox.reset()
        }
    }
}
