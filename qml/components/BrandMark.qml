import QtQuick

// The Flux Island mark, the same as in FluxIsland.ico (tools/make-icon.ps1), the README banner and
// the video (tools/media/stills.html, compose.html): a light screen, its top holding the island (a
// black pill) and the island's bubble. Set the height; it's square. `fill` colors the island and
// its bubble (the Settings logo's rainbow taps), `rim` is the screen's edge in px.
Item {
    id: mark
    property color fill: "#0b0b0d"
    property real rim: 1
    implicitHeight: 20
    implicitWidth: height
    width: height

    // the screen
    Rectangle {
        x: mark.height * 0.02
        y: x
        width: mark.height * 0.96
        height: width
        radius: mark.height * 0.225
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#ffffff" }
            GradientStop { position: 1.0; color: "#e4e4e9" }
        }
        border.width: mark.rim
        border.color: "#c9c9d1"
    }
    // the island, and its bubble to the right (the pair centred)
    Rectangle {
        id: island
        x: mark.height * 0.1645
        y: mark.height * 0.12
        width: mark.height * 0.5
        height: mark.height * 0.18
        radius: height / 2
        color: mark.fill
    }
    Rectangle {
        width: mark.height * 0.136
        height: width
        radius: width / 2
        x: island.x + island.width + mark.height * 0.035
        y: island.y + island.height / 2 - height / 2
        color: mark.fill
    }
}
