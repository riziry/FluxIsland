import QtQuick
import QtQuick.Layouts
import "../../components"

// Games page → the game cards: the island's four, then the loaded extensions' games
// (docs/extensions/games.md). Up to four share the row; more scroll sideways (drag or wheel).
// `page` is the Games page: the games slice (`g`, `blocks`, …) and the shared effects.
Item {
    id: menu
    required property Item page
    anchors.fill: parent
    visible: page.activeGame === ""
    // The cards sit this far in from the row's top and bottom. With more than four the row clips
    // (it scrolls sideways), and a card rises a little under the pointer and as the page opens:
    // the room keeps its edges inside the clip.
    readonly property real padTop: 4
    readonly property real padBottom: 6

    readonly property var builtIn: [
        { id: "blocks", title: "Blocks", sub: "Stack & clear", glyph: "\uE74C", best: page.g.bestBlocks || "Play", col: "#7aa2f7" },
        { id: "sudoku", title: "Sudoku", sub: "9×9 logic", glyph: "\uE80A", best: page.g.bestSudoku || "Play", col: "#bb9af7" },
        { id: "mines", title: "Mines", sub: "16×9 sweep", glyph: "\uE7C1", best: page.g.bestMines || "Play", col: "#ff9e64" },
        { id: "merge", title: "Merge", sub: "2048 slide", glyph: "\uE8B1", best: page.g.bestMerge || "Play", col: "#9ece6a" }
    ]
    readonly property var cards: builtIn.concat(((Backend.extensions || ({})).games || []).map(function(x) {
        return { id: x.key, title: x.title, sub: x.sub || "", glyph: x.icon || "games",
                 best: x.best > 0 ? "Best " + x.best : "Play", col: x.color || "#7dcfff" }
    }))
    // up to four share the row; with more, a fifth peeks in from the edge (so it's plain there are more)
    readonly property real perRow: cards.length > 4 ? 4.35 : Math.max(1, cards.length)
    readonly property real gap: 8

    ListView {
        id: row
        anchors.fill: parent
        orientation: ListView.Horizontal
        spacing: menu.gap
        clip: menu.cards.length > 4
        interactive: menu.cards.length > 4
        boundsBehavior: Flickable.StopAtBounds
        // by count: a re-published slice updates the cards in place
        model: menu.cards.length
        WheelHandler {
            enabled: row.interactive
            onWheel: function(event) {
                var d = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x
                row.contentX = Math.max(0, Math.min(row.contentWidth - row.width, row.contentX - d * 0.6))
            }
        }

        // (the row sets its delegates' y: the card sits inside a slot as tall as the row)
        delegate: Item {
            id: slot
            readonly property var modelData: menu.cards[index] || menu.builtIn[0]
            width: (row.width - (Math.ceil(menu.perRow) - 1) * menu.gap) / menu.perRow
            height: row.height

            Rectangle {
                y: menu.padTop
                width: slot.width
                height: slot.height - menu.padTop - menu.padBottom
                radius: 16
                color: gCardMa.containsMouse ? "#1affffff" : "#0dffffff"
                border.width: 1
                border.color: gCardMa.containsMouse
                    ? Qt.rgba(Qt.color(modelData.col).r, Qt.color(modelData.col).g, Qt.color(modelData.col).b, 0.55)
                    : "#16ffffff"
                scale: gCardMa.pressed ? 0.95 : 1.0
                // (the cascade has a beat for the first four; the rest come in with the fourth)
                opacity: page.cascade.beat(1 + Math.min(index, 3))
                transform: [
                    Translate {
                        y: (!gCardMa.pressed && gCardMa.containsMouse) ? -2.5 : 0.0
                        Behavior on y { NumberAnimation { duration: Motion.ms(150); easing.type: Motion.enter } }
                    },
                    Translate { y: page.cascade.lift(1 + Math.min(index, 3)) * 1.4 }
                ]

                Behavior on color { ColorAnimation { duration: Motion.ms(140) } }
                Behavior on border.color { ColorAnimation { duration: Motion.ms(140) } }
                Behavior on scale { NumberAnimation { duration: Motion.ms(140); easing.type: Motion.pop } }

                Column {
                    anchors.centerIn: parent
                    spacing: 6

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 42
                        height: 42
                        radius: 12
                        color: Qt.rgba(Qt.color(modelData.col).r, Qt.color(modelData.col).g, Qt.color(modelData.col).b, gCardMa.containsMouse ? 0.30 : 0.20)
                        scale: gCardMa.containsMouse ? 1.1 : 1.0
                        rotation: gCardMa.containsMouse ? -6 : 0
                        Behavior on scale { enabled: page.cascade.animScale > 0.01; NumberAnimation { duration: Motion.ms(260); easing.type: Motion.pop } }
                        Behavior on rotation { enabled: page.cascade.animScale > 0.01; NumberAnimation { duration: Motion.ms(300); easing.type: Motion.pop } }
                        Behavior on color { ColorAnimation { duration: Motion.ms(160) } }

                        FluentIcon {
                            anchors.centerIn: parent
                            glyph: modelData.glyph
                            iconSize: 18
                            iconColor: modelData.col
                        }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData.title
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Backend.theme.text || "#f5f5f7"
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData.sub
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 10
                        color: Backend.theme.text3 || "#66f5f5f7"
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData.best
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        color: Backend.theme.accent || "#0a84ff"
                    }
                }

                MouseArea {
                    id: gCardMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Backend.setKeyboardFocusAllowed(true, true)
                        page.forceActiveFocus()
                        Backend.dispatch("game:action", { id: "open:" + modelData.id })
                    }
                }
            }
        }
    }
}
