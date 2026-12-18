import QtQuick

// A status mark beside the battery on Home (caffeine, Do Not Disturb): a small tinted circle that
// grows in from nothing as the state turns on and shrinks away as it turns off. Its width (with
// the gap after it) goes with it, so what's beside it glides over instead of jumping. `played`
// asks the icon inside for its little move: once as the chip arrives, and when it's hovered.
// Clicking it turns the state off (`clicked`). The icon goes inside: `StatusChip { FluentIcon {…} }`.
Item {
    id: chip
    property bool on: false
    property color tint: "#ff9f0a"
    property real size: 20
    // the room after it, part of its width so it grows and shrinks too
    property real gap: 6
    default property alias content: face.data
    signal played()
    // what a screen reader calls it (the chip is an icon only)
    property string accessibleName: ""
    Accessible.role: Accessible.Button
    Accessible.name: accessibleName
    Accessible.ignored: !on
    Accessible.onPressAction: chip.clicked()
    signal clicked()

    // 0 → 1 as it comes in
    property real t: on ? 1 : 0
    Behavior on t {
        NumberAnimation { duration: Motion.normal; easing.type: chip.on ? Motion.enter : Motion.exit }
    }
    width: (size + gap) * t
    height: size
    visible: t > 0.005

    Item {
        id: face
        width: chip.size
        height: chip.size
        // shrinks into its own middle
        x: (chip.width - chip.gap * chip.t - chip.size) / 2
        opacity: chip.t
        scale: chip.on ? (press.pressed ? 0.88 : 1) : 0.4
        Behavior on scale {
            NumberAnimation { duration: Motion.slow; easing.type: chip.on ? Motion.pop : Motion.exit }
        }

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Qt.rgba(chip.tint.r, chip.tint.g, chip.tint.b, hover.hovered ? 0.28 : 0.17)
            Behavior on color { ColorAnimation { duration: Motion.fast } }
        }
        // (a ring of its own over the fill: a border cut out of the fill would show through)
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(chip.tint.r, chip.tint.g, chip.tint.b, 0.34)
        }
    }

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
        onHoveredChanged: if (hovered && chip.on) chip.played()
    }
    TapHandler {
        id: press
        onTapped: if (chip.on) chip.clicked()
    }

    onOnChanged: if (on) arrived.restart(); else arrived.stop()
    // the icon's move once the chip is mostly in
    Timer {
        id: arrived
        interval: Motion.normal * 0.6
        onTriggered: chip.played()
    }
}
