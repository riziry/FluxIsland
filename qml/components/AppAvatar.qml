import QtQuick

// An app's picture beside one of its notifications: its icon when Windows gave one, else its
// initial on a soft colour of its own (the same app always gets the same colour, so a list is easy
// to scan). `glyph` shows a symbol instead (a calendar reminder: "calendar", in the accent; an
// overdue to-do: "todo", in red via `glyphColor` / `glyphFill`).
Item {
    id: av
    property string app: ""
    property string iconUrl: ""
    property string glyph: ""
    property color glyphColor: Backend.theme.accent || "#0a84ff"
    property color glyphFill: Backend.theme.accentSoft || "#2e0a84ff"
    property real radius: Math.round(width * 0.3)
    implicitWidth: 32
    implicitHeight: 32

    readonly property bool hasIcon: iconUrl.length > 0
    readonly property bool hasGlyph: glyph.length > 0
    // calm, mid-light tones that all read on the island's dark surface
    readonly property var tones: ["#6b7ce6", "#46a596", "#c98048", "#a868bd", "#5596d4", "#c06a7b", "#79a350", "#a08a5c"]
    readonly property color tone: {
        var h = 7
        for (var i = 0; i < app.length; ++i)
            h = (h * 31 + app.charCodeAt(i)) >>> 0
        return tones[h % tones.length]
    }
    readonly property string initial: {
        var m = app.match(/[A-Za-z0-9À-￿]/)
        return m ? m[0].toUpperCase() : "?"
    }

    Rectangle {
        anchors.fill: parent
        radius: av.radius
        color: av.hasIcon ? (Backend.theme.raised || "#17171b")
            : av.hasGlyph ? av.glyphFill
            : Qt.rgba(av.tone.r, av.tone.g, av.tone.b, 0.2)
        border.width: 1
        border.color: av.hasIcon || av.hasGlyph ? "#18ffffff" : Qt.rgba(av.tone.r, av.tone.g, av.tone.b, 0.38)

        Text {
            anchors.centerIn: parent
            visible: !av.hasIcon && !av.hasGlyph
            text: av.initial
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: Math.round(av.height * 0.44)
            font.weight: Font.DemiBold
            color: Qt.lighter(av.tone, 1.45)
        }
        FluentIcon {
            anchors.centerIn: parent
            visible: av.hasGlyph && !av.hasIcon
            glyph: av.glyph
            iconSize: Math.round(av.height * 0.44)
            iconColor: av.glyphColor
        }
    }
    RoundedImage {
        anchors.fill: parent
        visible: av.hasIcon
        radius: av.radius
        source: av.iconUrl
        fillMode: Image.PreserveAspectCrop
        cache: false
    }
}
