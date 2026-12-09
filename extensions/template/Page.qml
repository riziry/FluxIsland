import QtQuick
import QtQuick.Layouts
import Flux

// The page in the open island (extension.json → "page"). `ext` is this extension's API: its
// settings, what it keeps (ext.store), and what it can ask the island to do. Save this file and
// the island rebuilds the page (in a development folder; Settings → Extensions → Debug mode adds
// a reload button and pops up errors). Guide: docs/extensions/pages.md
ExtPage {
    id: page
    // kept between runs (ext.store); read with a fallback, write with set
    readonly property int visits: ext ? ext.store.get("visits", 0) : 0
    // the newest of the things written down in the window (Window.qml keeps them)
    readonly property var items: ext ? ext.store.get("items", []) : []

    // count a visit each time the page comes on screen (built while on screen: that's one too)
    Connections {
        target: page.ext
        function onOnScreenChanged() {
            if (page.ext.onScreen) page.ext.store.set("visits", page.visits + 1)
        }
    }
    Component.onCompleted: if (ext && ext.onScreen) ext.store.set("visits", visits + 1)

    // the parts arrive one after another as the page opens, like the island's own pages
    CascadeBeats { id: beats; pageKey: page.ext ? page.ext.id : ""; count: 2 }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        anchors.topMargin: 16
        anchors.bottomMargin: 10
        spacing: 10

        ColumnLayout {
            spacing: 2
            opacity: beats.beat(0)
            transform: Translate { y: beats.lift(0) }
            Text {
                // a setting (Settings → Extensions, or `plugin { my-extension { greeting = Hi } }`)
                text: (page.ext && page.ext.settings.greeting) || "Hello"
                font.family: Theme.font
                font.pixelSize: 24
                font.weight: Font.DemiBold
                color: Theme.text
            }
            Text {
                Layout.fillWidth: true
                text: (page.visits === 1 ? "Your first visit" : "Visit " + page.visits)
                    + (page.items.length ? " · noted: " + page.items[0] : " · nothing noted yet")
                elide: Text.ElideRight
                font.family: Theme.font
                font.pixelSize: 12
                color: Theme.text2
            }
        }

        Card {
            Layout.fillWidth: true
            Layout.preferredHeight: 60
            opacity: beats.beat(1)
            transform: Translate { y: beats.lift(1) }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: 8
                Icon {
                    glyph: "puzzle"
                    iconSize: 18
                    iconColor: Theme.accent
                }
                Item { Layout.fillWidth: true }
                // its floating window (extension.json → "float")
                Button {
                    text: "Window"
                    glyph: "popout"
                    onClicked: page.ext.openFloat()
                }
                // its game on the Games page (extension.json → "games")
                Button {
                    text: "Play"
                    glyph: "games"
                    primary: true
                    onClicked: page.ext.openGame("reflex")
                }
                // a line in its log (Settings → Extensions → its row → the arrow)
                IconButton {
                    size: 28
                    iconSize: 12
                    glyph: "info"
                    tooltipText: "Write to the log"
                    onClicked: page.ext.log("visits:", page.visits, "items:", page.items)
                }
            }
        }
    }
}
