import QtQuick
import QtQuick.Layouts
import Flux

// A git repository at a glance. The page itself only shows: its helper program (helper.js, in
// Node) runs git and publishes what it found as `ext.state`; "Refresh" asks it to look now
// (`ext.send`). The helper runs only while this page is on screen, and a minute after.
ExtPage {
    id: page
    readonly property var st: ext ? ext.state : ({})
    readonly property bool ok: st.ok === true

    CascadeBeats { id: beats; pageKey: page.ext ? page.ext.id : ""; count: 2 }

    component Count: Column {
        property int value: 0
        property string label: ""
        property color tint: Theme.text
        spacing: 1
        RollingText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: String(parent.value)
            pixelSize: 20
            color: parent.value > 0 ? parent.tint : Theme.text3
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: parent.label
            font.family: Theme.font
            font.pixelSize: 10
            color: Theme.text3
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        anchors.topMargin: 14
        anchors.bottomMargin: 8
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            opacity: beats.beat(0)
            transform: Translate { y: beats.lift(0) }
            Icon { glyph: "terminal"; iconSize: 16; iconColor: Theme.accent }
            // (long names end in "…": the row never grows past the page)
            Text {
                Layout.maximumWidth: 150
                text: page.ok ? page.st.name : "Repo watch"
                elide: Text.ElideRight
                font.family: Theme.font
                font.pixelSize: 17
                font.weight: Font.DemiBold
                color: Theme.text
            }
            Rectangle {
                visible: page.ok
                Layout.preferredWidth: Math.min(branchText.implicitWidth + 16, 170)
                implicitHeight: 22
                radius: 11
                color: Theme.accentSoft
                Text {
                    id: branchText
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - 16)
                    elide: Text.ElideRight
                    text: page.st.branch || ""
                    font.family: Theme.monoFont
                    font.pixelSize: 11
                    color: Theme.accent
                }
            }
            Item { Layout.fillWidth: true }
            IconButton {
                size: 28
                iconSize: 12
                glyph: "refresh"
                onClicked: page.ext.send("refresh")
            }
        }

        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            opacity: beats.beat(1)
            transform: Translate { y: beats.lift(1) }

            Text {
                anchors.fill: parent
                anchors.margins: 14
                visible: !page.ok
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: page.st.error || "Looking…"
                font.family: Theme.font
                font.pixelSize: 12
                color: Theme.text2
            }
            Row {
                anchors.centerIn: parent
                visible: page.ok
                spacing: 26
                Count { value: page.st.changed || 0; label: "changed"; tint: Theme.orange }
                Count { value: page.st.staged || 0; label: "staged"; tint: Theme.green }
                Count { value: page.st.untracked || 0; label: "new"; tint: Theme.text }
                Count { value: page.st.ahead || 0; label: "ahead"; tint: Theme.accent }
                Count { value: page.st.behind || 0; label: "behind"; tint: Theme.red }
            }
        }
    }
}
