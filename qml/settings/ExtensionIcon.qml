import QtQuick
import "../components"

// An extension's picture in Settings → Extensions: its manifest's `icon` (an image in its folder,
// or a FluentIcon name) on a rounded tile, tinted with the accent while it's on.
Rectangle {
    id: tile
    property var e: ({})
    property int size: 38
    readonly property bool on: e.loaded === true
    readonly property string url: e.iconUrl || ""

    implicitWidth: size
    implicitHeight: size
    radius: Math.round(size * 0.3)
    color: on ? (Backend.theme.accentSoft || "#300a84ff") : (Backend.theme.hover || "#222228")
    Behavior on color { ColorAnimation { duration: Motion.fast } }

    FluentIcon {
        visible: tile.url === ""
        anchors.centerIn: parent
        glyph: tile.e.icon || "extension"
        iconSize: Math.round(tile.size * 0.42)
        iconColor: tile.on ? (Backend.theme.accent || "#0a84ff") : (Backend.theme.text2 || "#99f5f5f7")
        Behavior on iconColor { ColorAnimation { duration: Motion.fast } }
    }
    RoundedImage {
        visible: tile.url !== ""
        anchors.fill: parent
        anchors.margins: Math.round(tile.size * 0.12)
        radius: Math.round(tile.size * 0.2)
        source: tile.url
        sourceSize: Qt.size(tile.size * 2, tile.size * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
    }
}
