import QtQuick

Rectangle {
    id: pill
    property string text: ""
    property string glyph: ""
    property bool primary: false
    property bool danger: false
    // A chosen option in a group (presets, filters): tinted, but quieter than `primary`
    // so it never competes with the actual call to action next to it.
    property bool selected: false
    // Working on it (an install, a sign-in): a turning arc in place of the glyph. Pair it with
    // `enabled: false` so it can't be pressed twice.
    property bool busy: false
    // Its width eases to fit a new label ("Install" → "Installing…") instead of jumping.
    property bool animateWidth: false
    property int pillHeight: 30
    property int fontSize: 12
    property int hPad: 14
    signal clicked()
    // what a screen reader calls it ("" = its text)
    property string accessibleName: ""
    Accessible.role: Accessible.Button
    Accessible.name: accessibleName.length > 0 ? accessibleName : (text.length > 0 ? text : glyph)
    Accessible.focusable: true
    Accessible.checkable: selected
    Accessible.checked: selected
    Accessible.onPressAction: if (pill.enabled) pill.clicked()

    readonly property bool hot: ma.containsMouse && enabled

    implicitWidth: row.implicitWidth + hPad * 2
    implicitHeight: pillHeight
    height: pillHeight
    radius: pillHeight * 0.5
    // a busy button stays bright: it's doing what was asked, not unavailable
    opacity: enabled || busy ? 1.0 : 0.42
    Behavior on implicitWidth {
        enabled: pill.animateWidth
        NumberAnimation { duration: Motion.normal; easing.type: Motion.enter }
    }
    // (while it eases wider, the new label is revealed rather than spilling past the ends)
    clip: animateWidth
    scale: ma.pressed && enabled ? 0.94 : (hot ? 1.02 : 1.0)

    color: {
        if (primary) return hot ? Qt.lighter(Backend.theme.accent || "#0a84ff", 1.1) : (Backend.theme.accent || "#0a84ff")
        if (danger) return hot ? (Backend.theme.red || "#ff453a") : (Backend.theme.redSoft || "#33ff453a")
        if (selected) return Backend.theme.accentSoft || "#300a84ff"
        return hot ? (Backend.theme.hover || "#222228") : (Backend.theme.raised || "#17171b")
    }
    border.width: primary ? 0 : 1
    border.color: {
        if (danger) return Backend.theme.redSoft || "#33ff453a"
        if (selected) return Backend.theme.accentEdge || "#660a84ff"
        return hot ? (Backend.theme.glassEdge || "#26ffffff") : (Backend.theme.hairline || "#18ffffff")
    }

    readonly property color fg: primary ? (Backend.theme.onAccent || "#ffffff")
        : danger ? (hot ? "#ffffff" : (Backend.theme.red || "#ff453a"))
        : (Backend.theme.text || "#f5f5f7")

    Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }
    Behavior on color { ColorAnimation { duration: Motion.fast } }
    Behavior on border.color { ColorAnimation { duration: Motion.fast } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        // busy: three quarters of a ring, turning
        Item {
            visible: pill.busy
            width: pill.fontSize + 1
            height: width
            anchors.verticalCenter: parent.verticalCenter
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.width: 2
                border.color: pill.fg
                opacity: 0.25
            }
            Item {
                id: spinArc
                anchors.fill: parent
                // the moving quarter: a corner of a rounded square, clipped to one side
                Item {
                    width: parent.width / 2
                    height: parent.height / 2
                    clip: true
                    Rectangle {
                        width: spinArc.width
                        height: spinArc.height
                        radius: width / 2
                        color: "transparent"
                        border.width: 2
                        border.color: pill.fg
                    }
                }
                RotationAnimator on rotation {
                    running: pill.busy && pill.visible && Motion.on
                    from: 0
                    to: 360
                    duration: Motion.ms(800, 500)
                    loops: Animation.Infinite
                }
            }
        }

        FluentIcon {
            visible: pill.glyph.length > 0 && !pill.busy
            glyph: pill.glyph
            iconSize: pill.fontSize
            iconColor: pill.selected && !pill.primary && !pill.danger ? (Backend.theme.accent || "#0a84ff") : pill.fg
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: pill.text
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: pill.fontSize
            font.weight: Font.DemiBold
            color: pill.fg
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: pill.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (pill.enabled) pill.clicked()
    }
}
