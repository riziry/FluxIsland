import QtQuick
import QtQuick.Layouts
import QtQuick.Window

// The title of a Settings section and one line saying what's in it. It leads the section's
// cascade (see SettingCard).
ColumnLayout {
    id: head
    property string title: ""
    property string subtitle: ""
    Layout.fillWidth: true
    Layout.bottomMargin: 2
    spacing: 4

    readonly property var host: Window.window
    readonly property real arrive: host && host.cascadeBeat !== undefined
        ? host.cascadeBeat(head, host.cascadeClock) : 1
    opacity: arrive
    readonly property bool sideways: host !== null && host !== undefined && host.cascadeShiftX !== undefined
    transform: Translate {
        x: head.sideways ? (1 - head.arrive) * head.host.cascadeShiftX : 0
        y: head.sideways ? 0 : (1 - head.arrive) * 10
    }

    Text {
        text: head.title
        font.family: Backend.theme.fontFamily || "Segoe UI"
        font.pixelSize: 22
        font.weight: Font.DemiBold
        color: Backend.theme.text || "#f5f5f7"
    }
    Text {
        visible: text.length > 0
        text: head.subtitle
        font.family: Backend.theme.fontFamily || "Segoe UI"
        font.pixelSize: 12
        color: Backend.theme.text2 || "#99f5f5f7"
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }
}
