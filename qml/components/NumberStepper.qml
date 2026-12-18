import QtQuick
import "a11y.js" as A11y

// − value + for a whole number in a range. `changed(v)` fires with the new value; holding a button
// keeps stepping. `format(v)` turns the value into its label ("25 min").
Row {
    id: stepper
    property int value: 0
    property int from: 0
    property int to: 100
    property int step: 1
    property var format: function(v) { return String(v) }
    signal changed(int newValue)

    spacing: 2

    // a screen reader reads it as a number to step, named after the Settings row it sits in
    Accessible.role: Accessible.SpinBox
    Accessible.name: A11y.rowTitle(stepper)
    Accessible.description: stepper.format(stepper.value)
    Accessible.focusable: true
    Accessible.onIncreaseAction: stepper.bump(1)
    Accessible.onDecreaseAction: stepper.bump(-1)

    function bump(dir) {
        var nv = Math.max(from, Math.min(to, value + dir * step))
        if (nv !== value) stepper.changed(nv)
    }

    // the IconButtons draw (and hover); the MouseAreas over them click, and repeat while held
    IconButton {
        size: 26; glyph: "minus"; iconSize: 10
        accessibleName: "Less"
        enabled: stepper.value > stepper.from
        Timer {
            interval: 110; repeat: true
            running: minusHold.pressed && minusHold.held
            onTriggered: stepper.bump(-1)
        }
        MouseArea {
            id: minusHold
            property bool held: false
            anchors.fill: parent
            enabled: parent.enabled
            onPressAndHold: held = true
            onReleased: held = false
            onCanceled: held = false
            onClicked: stepper.bump(-1)
            cursorShape: Qt.PointingHandCursor
        }
    }

    Text {
        width: 62
        height: 26
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        text: stepper.format(stepper.value)
        font.family: Backend.theme.fontFamily || "Segoe UI"
        font.pixelSize: 12
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
        color: Backend.theme.text || "#f5f5f7"
    }

    IconButton {
        size: 26; glyph: "plus"; iconSize: 10
        accessibleName: "More"
        enabled: stepper.value < stepper.to
        Timer {
            interval: 110; repeat: true
            running: plusHold.pressed && plusHold.held
            onTriggered: stepper.bump(1)
        }
        MouseArea {
            id: plusHold
            property bool held: false
            anchors.fill: parent
            enabled: parent.enabled
            onPressAndHold: held = true
            onReleased: held = false
            onCanceled: held = false
            onClicked: stepper.bump(1)
            cursorShape: Qt.PointingHandCursor
        }
    }
}
