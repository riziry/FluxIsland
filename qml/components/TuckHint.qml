import QtQuick

// "Let go to tuck it here": a soft accent wash and bar along the side of a floating card that is
// pressed against a screen edge. Lay it over the card, clear of its rounded corners.
Item {
    id: hint
    // the side it glows on: 0 left, 1 right
    property int edge: 1
    visible: opacity > 0.003

    Rectangle {
        width: 22
        height: parent.height
        x: hint.edge === 1 ? parent.width - width : 0
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: hint.edge === 1 ? "transparent" : (Backend.theme.accentSoft || "#2e0a84ff") }
            GradientStop { position: 1.0; color: hint.edge === 1 ? (Backend.theme.accentSoft || "#2e0a84ff") : "transparent" }
        }
    }
    Rectangle {
        width: 3
        height: Math.max(0, parent.height - 32)
        radius: 1.5
        anchors.verticalCenter: parent.verticalCenter
        x: hint.edge === 1 ? parent.width - width - 5 : 5
        color: Backend.theme.accent || "#0a84ff"
    }
}
