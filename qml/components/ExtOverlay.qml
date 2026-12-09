import QtQuick
import QtQuick.Layouts

// Over an extension's page, floating window or game: a card that says why its file couldn't be
// built (always), and in debug mode (`extensions:debug`) a small reload button with its error
// count. The hosts load this file by name, only for an extension's piece, so it costs the
// island's own pages nothing. docs/extensions/debugging.md
Item {
    id: ov
    property string extId: ""
    // the address its host's Loader was given, and whether building it failed
    property string source: ""
    property bool failed: false
    // what failed, in words: "page", "window", "game"
    property string what: "page"
    // debug mode's reload button (a host with its own, like a window's header, turns it off)
    property bool chipShown: true

    readonly property var info: ((Backend.extensions || ({})).ext || ({}))[extId] || ({})
    readonly property string extName: info.name || extId
    readonly property bool debug: (Backend.extensions || ({})).debug === true

    // its errors so far (its log in Settings has them all)
    property int errors: 0
    function refresh() { errors = Backend.extLogErrors ? Backend.extLogErrors(extId) : 0 }
    Component.onCompleted: refresh()
    onExtIdChanged: refresh()
    Connections {
        target: Backend
        ignoreUnknownSignals: true
        function onExtLogChanged(id) { if (id === ov.extId) ov.refresh() }
    }

    // Qt's own words for what's wrong, with the extension's folder left out of the file names
    readonly property string why: failed ? describe(source) : ""
    function describe(src) {
        if (src === "") return ""
        var c = Qt.createComponent(src)
        var s = c && c.status === Component.Error ? c.errorString() : ""
        var dir = info.dir || ""
        if (dir !== "") s = s.split(dir + "/").join("")
        return s.replace(/\?rev=\d+/g, "").trim()
    }

    function reload() { Backend.dispatch("extensions:reload", extId) }
    // Settings → Extensions with its details and log open
    function showLog() { Backend.dispatch("extensions:showLog", extId) }

    // ---- the error card ----
    Rectangle {
        visible: ov.failed
        anchors.fill: parent
        anchors.margins: 8
        radius: 16
        color: Backend.theme.raised || "#17171b"
        border.width: 1
        border.color: Backend.theme.redSoft || "#2eff453a"

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 8

            RowLayout {
                spacing: 8
                Layout.fillWidth: true
                Rectangle {
                    implicitWidth: 26
                    implicitHeight: 26
                    radius: 13
                    color: Backend.theme.redSoft || "#2eff453a"
                    FluentIcon {
                        anchors.centerIn: parent
                        glyph: "info"
                        iconSize: 13
                        iconColor: Backend.theme.red || "#ff453a"
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: ov.extName + "'s " + ov.what + " didn't load"
                    color: Backend.theme.text || "#f5f5f7"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
            }

            // the error itself, as Qt says it (file:line: what)
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 24
                radius: 10
                color: Backend.theme.surface || "#121214"
                clip: true
                Flickable {
                    id: whyFlick
                    anchors.fill: parent
                    anchors.margins: 8
                    contentHeight: whyText.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    TextEdit {
                        id: whyText
                        width: whyFlick.width
                        text: ov.why !== "" ? ov.why : "Its file couldn't be read or built. Its log in Settings → Extensions says why."
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        color: Backend.theme.text2 || "#a0f5f5f7"
                        selectionColor: Backend.theme.accentSoft || "#2e0a84ff"
                        font.family: Backend.theme.monoFontFamily || "Consolas"
                        font.pixelSize: 11
                    }
                }
            }

            RowLayout {
                spacing: 6
                Layout.fillWidth: true
                PillButton {
                    text: "Reload"
                    glyph: "refresh"
                    primary: true
                    pillHeight: 26
                    fontSize: 11
                    hPad: 11
                    onClicked: ov.reload()
                }
                PillButton {
                    text: "Copy"
                    glyph: "copy"
                    pillHeight: 26
                    fontSize: 11
                    hPad: 11
                    onClicked: Backend.copyText(ov.extName + " (" + ov.extId + "): " + whyText.text)
                }
                PillButton {
                    text: "Log"
                    pillHeight: 26
                    fontSize: 11
                    hPad: 11
                    onClicked: ov.showLog()
                }
                Item { Layout.fillWidth: true }
            }
        }
    }

    // ---- debug mode: reload, and how many errors so far ----
    Rectangle {
        id: chip
        visible: ov.chipShown && ov.debug && !ov.failed
        anchors.top: parent.top
        anchors.right: parent.right
        // (clear of the island's rounded corner)
        anchors.topMargin: 8
        anchors.rightMargin: 14
        z: 2
        height: 22
        width: chipRow.implicitWidth + 12
        radius: 11
        color: chipMouse.containsMouse ? (Backend.theme.hover || "#222228") : (Backend.theme.raised || "#17171b")
        border.width: 1
        border.color: ov.errors > 0 ? (Backend.theme.redSoft || "#2eff453a") : (Backend.theme.hairline || "#18ffffff")
        opacity: chipMouse.containsMouse ? 1.0 : 0.72
        Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.move } }

        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 4
            FluentIcon {
                anchors.verticalCenter: parent.verticalCenter
                glyph: "refresh"
                iconSize: 11
                iconColor: Backend.theme.text2 || "#a0f5f5f7"
            }
            Text {
                visible: ov.errors > 0
                anchors.verticalCenter: parent.verticalCenter
                text: ov.errors > 99 ? "99+" : String(ov.errors)
                color: Backend.theme.red || "#ff453a"
                font.family: Backend.theme.fontFamily || "Segoe UI"
                font.pixelSize: 10
                font.weight: Font.DemiBold
            }
        }
        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            // left: reload it · right: its log
            onClicked: function(mouse) {
                if (mouse.button === Qt.RightButton) ov.showLog()
                else ov.reload()
            }
        }
    }
}
