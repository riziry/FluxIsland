import QtQuick
import QtQuick.Layouts
import QtQuick.Window

ColumnLayout {
    id: cardWrap
    property string header: ""
    // a line under the header, about the settings in it
    property string desc: ""
    default property alias content: innerCol.data
    Layout.fillWidth: true
    spacing: 6

    // Arrives with the rest of its section (or setup step) when that opens: the window it's in
    // keeps the clock (SettingsWindow / WizardWindow `cascadeBeat`); anywhere else it's simply there.
    readonly property var host: Window.window
    readonly property real arrive: host && host.cascadeBeat !== undefined
        ? host.cascadeBeat(cardWrap, host.cascadeClock) : 1
    opacity: arrive
    readonly property bool sideways: host !== null && host !== undefined && host.cascadeShiftX !== undefined
    transform: Translate {
        x: cardWrap.sideways ? (1 - cardWrap.arrive) * cardWrap.host.cascadeShiftX : 0
        y: cardWrap.sideways ? 0 : (1 - cardWrap.arrive) * 14
    }

    Text {
        visible: cardWrap.header.length > 0
        text: cardWrap.header
        font.family: Backend.theme.fontFamily || "Segoe UI"
        font.pixelSize: 11
        font.weight: Font.Bold
        color: Backend.theme.text3 || "#66f5f5f7"
        leftPadding: 4
    }
    Text {
        visible: cardWrap.desc.length > 0
        Layout.fillWidth: true
        Layout.topMargin: -2
        text: cardWrap.desc
        font.family: Backend.theme.fontFamily || "Segoe UI"
        font.pixelSize: 12
        color: Backend.theme.text2 || "#99f5f5f7"
        wrapMode: Text.WordWrap
        leftPadding: 4
        rightPadding: 4
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: innerCol.implicitHeight + 16
        radius: 14
        color: Backend.theme.glassCard || Backend.theme.raised || "#17171b"
        border.width: 1
        border.color: Backend.theme.glassEdge || Backend.theme.hairline || "#18ffffff"

        ColumnLayout {
            id: innerCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            spacing: 4
        }
    }
}
