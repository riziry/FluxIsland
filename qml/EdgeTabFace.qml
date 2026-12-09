import QtQuick
import "components"

// A floating window tucked into a screen edge: a slim tab that keeps saying what it is. To-do shows
// its icon, a vertical "To-do" label and the number of open tasks; the AI chat its brand mark, an
// "AI chat" label, and a dot for a reply that came in while it was tucked (dots while it writes).
// Shared by the tab window and the morph that carries a card into / out of it, so the hand-off is
// pixel-identical.
Item {
    id: face
    // "todo" | "ai" | an extension's window ("ext:<id>": `label` and `glyph` say what it is)
    property string kind: "todo"
    property string label: ""
    property string glyph: ""
    readonly property bool isExt: kind.indexOf("ext:") === 0
    // which screen edge it sits on: 0 left, 1 right (rounded on the inside, square on the edge)
    property int edge: 1
    property bool showSurface: true
    property real faceOpacity: 1.0
    property bool hot: false
    // AI: a reply arrived while it was tucked away
    property bool unread: false

    readonly property bool isAi: kind === "ai"
    readonly property var td: Backend.todos || ({})
    readonly property int openCount: Math.max(0, (td.total || 0) - (td.done || 0))
    readonly property var ai: Backend.ai || ({})
    readonly property bool aiBusy: isAi && (ai.busy || false)
    readonly property color brand: ai.brandColor || "#d97757"
    readonly property real innerR: 14

    implicitWidth: 34
    implicitHeight: 116

    Rectangle {
        id: surface
        anchors.fill: parent
        visible: face.showSurface
        topLeftRadius: face.edge === 1 ? face.innerR : 0
        bottomLeftRadius: face.edge === 1 ? face.innerR : 0
        topRightRadius: face.edge === 0 ? face.innerR : 0
        bottomRightRadius: face.edge === 0 ? face.innerR : 0
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Backend.theme.fillStart || Backend.theme.island || "#08080a" }
            GradientStop { position: 1.0; color: Backend.theme.fillEnd || Backend.theme.island || "#08080a" }
        }

        // The hairline lies on the fill. (A Rectangle's own border is cut out of its fill: a
        // see-through hairline showed whatever was behind the window, e.g. a bright icon at a corner.)
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            topLeftRadius: surface.topLeftRadius
            bottomLeftRadius: surface.bottomLeftRadius
            topRightRadius: surface.topRightRadius
            bottomRightRadius: surface.bottomRightRadius
            border.width: 1
            border.color: face.hot ? (Backend.theme.accentEdge || "#730a84ff") : (Backend.theme.hairline || "#22ffffff")
            Behavior on border.color { ColorAnimation { duration: Motion.fast } }
        }
    }

    Column {
        // nudged a hair away from the screen edge, toward the side people look from
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: face.edge === 1 ? -0.5 : 0.5
        spacing: 8
        opacity: face.faceOpacity
        visible: opacity > 0.003

        FluentIcon {
            visible: !face.isAi
            anchors.horizontalCenter: parent.horizontalCenter
            glyph: face.isExt ? (face.glyph || "extension") : "todo"
            iconSize: 13
            iconColor: Backend.theme.accent || "#0a84ff"
        }

        // the AI chat's mark, as on its window's header
        Rectangle {
            visible: face.isAi
            anchors.horizontalCenter: parent.horizontalCenter
            width: 18
            height: 18
            radius: 9
            color: face.brand
            Behavior on color { ColorAnimation { duration: Motion.slow } }
            FluentIcon {
                anchors.centerIn: parent
                glyph: "ai"
                iconSize: 10
                iconColor: "#ffffff"
            }
        }

        // the label reads along the edge, like a book spine
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: label.implicitHeight
            height: label.implicitWidth

            Text {
                id: label
                anchors.centerIn: parent
                rotation: face.edge === 1 ? 90 : -90
                text: face.isAi ? "AI chat" : (face.isExt ? face.label : "To-do")
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.letterSpacing: 0.3
                color: Backend.theme.text || "#f5f5f7"
            }
        }

        // To-do: how many are still open
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: face.kind === "todo" && face.openCount > 0
            width: Math.max(18, countText.implicitWidth + 8)
            height: 18
            radius: 9
            color: Backend.theme.accentSoft || "#2e0a84ff"

            Text {
                id: countText
                anchors.centerIn: parent
                text: face.openCount > 99 ? "99+" : face.openCount.toString()
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 10
                font.weight: Font.Bold
                font.features: { "tnum": 1 }
                color: Backend.theme.accent || "#0a84ff"
            }
        }

        // AI: writing a reply (three still dots), or a reply waiting to be read (one accent dot)
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: face.aiBusy || (face.isAi && face.unread)
            width: 18
            height: 18

            Rectangle {
                anchors.fill: parent
                radius: 9
                visible: face.aiBusy
                color: Qt.rgba(face.brand.r, face.brand.g, face.brand.b, 0.2)
                Row {
                    anchors.centerIn: parent
                    spacing: 2
                    Repeater {
                        model: 3
                        Rectangle {
                            width: 3
                            height: 3
                            radius: 1.5
                            color: face.brand
                            opacity: 0.55 + index * 0.2
                        }
                    }
                }
            }
            Rectangle {
                anchors.centerIn: parent
                visible: !face.aiBusy
                width: 8
                height: 8
                radius: 4
                color: Backend.theme.accent || "#0a84ff"
            }
        }
    }
}
