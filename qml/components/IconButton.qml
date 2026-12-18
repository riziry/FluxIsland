import QtQuick
import "a11y.js" as A11y

Rectangle {
    id: btn
    // what a screen reader calls it ("" = its tooltip, else the Settings row it sits in, else its icon)
    property string accessibleName: ""
    Accessible.role: Accessible.Button
    Accessible.name: accessibleName.length > 0 ? accessibleName
        : (tooltipText.length > 0 ? tooltipText : (A11y.rowTitle(btn) || glyph))
    Accessible.focusable: true
    Accessible.onPressAction: if (btn.enabled) btn.clicked()
    property string glyph: ""
    property int iconSize: 13
    property int size: 28
    property real cornerRadius: size * 0.5
    property color normalBg: "transparent"
    property color hoverBg: Backend.theme.hover || "#222228"
    property color iconColor: Backend.theme.text2 || "#99f5f5f7"
    property color hoverIconColor: Backend.theme.text || "#f5f5f7"
    property string tooltipText: ""
    // moves the glyph sideways inside the button (a skip button kicks its arrow the way it goes)
    property real glyphShift: 0
    signal clicked()

    width: size
    height: size
    radius: cornerRadius
    color: ma.containsMouse && enabled ? hoverBg : normalBg
    opacity: enabled ? 1.0 : 0.35
    scale: ma.pressed && enabled ? 0.88 : (ma.containsMouse && enabled ? 1.04 : 1.0)

    Behavior on color { ColorAnimation { duration: Motion.fast } }
    Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }

    FluentIcon {
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: btn.glyphShift
        glyph: btn.glyph
        iconSize: btn.iconSize
        iconColor: ma.containsMouse && btn.enabled ? btn.hoverIconColor : btn.iconColor
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: btn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            tipDelay.stop()
            btn.tipShown = false
            if (btn.enabled) btn.clicked()
        }
        onContainsMouseChanged: {
            if (containsMouse && btn.tooltipText.length > 0) {
                tipDelay.restart()
            } else {
                tipDelay.stop()
                btn.tipShown = false
            }
        }
    }

    // `tooltipText`: a small label under the button after a short rest of the pointer (above it with
    // `tooltipAbove`), so an icon-only button can say what it does
    property bool tooltipAbove: false
    property int tooltipAlign: 0
    property bool tipShown: false
    Timer {
        id: tipDelay
        interval: 520
        onTriggered: btn.tipShown = ma.containsMouse
    }
    Rectangle {
        id: tip
        visible: opacity > 0.01
        opacity: btn.tipShown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.enter } }
        z: 100
        // -1: starts at the button's left edge, 1: ends at its right edge (near a container's side), 0: centred
        x: btn.tooltipAlign > 0 ? parent.width - width : (btn.tooltipAlign < 0 ? 0 : (parent.width - width) / 2)
        y: btn.tooltipAbove ? -height - 6 + (btn.tipShown ? 0 : 3) : parent.height + 6 - (btn.tipShown ? 0 : 3)
        Behavior on y { NumberAnimation { duration: Motion.normal; easing.type: Motion.enter } }
        // undo the button's own hover scale, so the label stays crisp
        scale: 1 / Math.max(0.01, btn.scale)
        width: tipTxt.implicitWidth + 16
        height: 22
        radius: 11
        color: Backend.theme.surface || "#0b0b0d"
        border.width: 1
        border.color: Backend.theme.hairline || "#24ffffff"
        Text {
            id: tipTxt
            anchors.centerIn: parent
            text: btn.tooltipText
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 11
            font.weight: Font.Medium
            color: Backend.theme.text || "#f5f5f7"
        }
    }
}
