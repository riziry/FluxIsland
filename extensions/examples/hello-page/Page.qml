import QtQuick
import QtQuick.Layouts
import Flux

// A page in the open island. `ext` is this extension's API: its settings, what it keeps, and what
// it can ask the island to do (see docs/extensions/api.md). Edit this file and save: in a development
// folder (extensions:dev) the page is rebuilt as you save.
ExtPage {
    id: page
    readonly property int taps: ext ? ext.store.get("taps", 0) : 0
    readonly property color tint: {
        var c = ext ? ext.settings.accent : "accent"
        return c === "green" ? Theme.green : (c === "orange" ? Theme.orange : Theme.accent)
    }

    // the page's parts arrive one after another as it opens, like the island's own pages
    CascadeBeats { id: beats; pageKey: page.ext ? page.ext.id : ""; count: 2 }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        anchors.topMargin: 16
        anchors.bottomMargin: 8
        spacing: 10

        ColumnLayout {
            spacing: 2
            opacity: beats.beat(0)
            transform: Translate { y: beats.lift(0) }
            Text {
                text: (page.ext && page.ext.settings.greeting) || "Hello"
                font.family: Theme.font
                font.pixelSize: 24
                font.weight: Font.DemiBold
                color: Theme.text
            }
            Text {
                Layout.fillWidth: true
                text: "This page is an extension. Change its greeting in Settings → Extensions, or edit Page.qml."
                wrapMode: Text.WordWrap
                font.family: Theme.font
                font.pixelSize: 12
                color: Theme.text2
            }
        }

        Card {
            Layout.fillWidth: true
            Layout.preferredHeight: 64
            opacity: beats.beat(1)
            transform: Translate { y: beats.lift(1) }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 10
                spacing: 10
                Icon {
                    glyph: "sparkles"
                    iconSize: 18
                    iconColor: page.tint
                }
                RollingText {
                    Layout.fillWidth: true
                    text: page.taps === 1 ? "Tapped once" : "Tapped " + page.taps + " times"
                    pixelSize: 15
                    color: Theme.text
                }
                Button {
                    text: "Tap"
                    glyph: "plus"
                    primary: true
                    onClicked: page.ext.store.set("taps", page.taps + 1)
                }
                IconButton {
                    size: 28
                    glyph: "refresh"
                    iconSize: 12
                    onClicked: page.ext.store.remove("taps")
                }
            }
        }
    }
}
