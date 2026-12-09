import QtQuick
import QtQuick.Layouts
import Flux

// The extension's page: your last runs, and a way into the game. One extension can bring a page,
// a floating window, games and Home tiles; they all share its settings and what it keeps.
ExtPage {
    id: page
    readonly property var runs: ext ? ext.store.get("runs", []) : []

    CascadeBeats { id: beats; pageKey: page.ext ? page.ext.id : ""; count: 2 }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        anchors.topMargin: 16
        anchors.bottomMargin: 8
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            opacity: beats.beat(0)
            transform: Translate { y: beats.lift(0) }
            Icon { glyph: "games"; iconSize: 20; iconColor: "#9ece6a" }
            Text {
                Layout.fillWidth: true
                text: "Snake"
                font.family: Theme.font
                font.pixelSize: 20
                font.weight: Font.DemiBold
                color: Theme.text
            }
            Button {
                text: "Play"
                glyph: "play"
                primary: true
                onClicked: page.ext.openGame("classic")
            }
        }

        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            opacity: beats.beat(1)
            transform: Translate { y: beats.lift(1) }

            Text {
                anchors.centerIn: parent
                visible: page.runs.length === 0
                text: "No runs yet"
                font.family: Theme.font
                font.pixelSize: 13
                color: Theme.text3
            }
            Row {
                anchors.centerIn: parent
                spacing: 18
                visible: page.runs.length > 0
                Repeater {
                    model: page.runs.length
                    Column {
                        spacing: 2
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: page.runs[index]
                            font.family: Theme.font
                            font.pixelSize: index === 0 ? 26 : 18
                            font.weight: Font.DemiBold
                            color: index === 0 ? Theme.text : Theme.text2
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: index === 0 ? "last" : ""
                            font.family: Theme.font
                            font.pixelSize: 10
                            color: Theme.text3
                        }
                    }
                }
            }
        }
    }
}
