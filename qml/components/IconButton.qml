import QtQuick

Rectangle {
    id: btn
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
        onClicked: if (btn.enabled) btn.clicked()
    }
}
