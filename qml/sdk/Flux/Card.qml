import QtQuick

// A panel the way the island's own cards look: a faint fill and a hairline, rounded. Put your
// items inside.
Rectangle {
    id: card
    property bool hovered: false
    radius: 14
    color: hovered ? "#14ffffff" : "#0bffffff"
    Behavior on color { ColorAnimation { duration: Motion.fast } }
    // (a ring of its own: a border cut out of a see-through fill would show what's behind it)
    Rectangle {
        anchors.fill: parent
        radius: card.radius
        color: "transparent"
        border.width: 1
        border.color: "#16ffffff"
        z: -1
    }
}
