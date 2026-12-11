import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import "../components"

// One extension in Settings → Extensions → Installed: its picture, name and version, what it
// adds, a line about it; on the right a gear to its settings, its switch and an arrow. A click
// opens its page (ExtensionPage.qml). `host` is the section (open, turn, confirmId, confirm).
ColumnLayout {
    id: r
    property var host: null
    property var e: ({})
    Layout.fillWidth: true
    spacing: 0

    readonly property bool ok: e.ok === true
    readonly property var rows: e.settings || []
    readonly property int fields: rows.filter(function(x) { return x.kind !== "group" }).length
    readonly property bool hasSettings: ok && (fields > 0 || e.hasPrefs === true)

    // Settings' search reads these: its name, what it says, and its settings' names
    readonly property string title: e.name || e.id || ""
    readonly property string desc: [e.description || "", e.contributes || "", e.author || ""]
        .concat(rows.map(function(x) { return (x.label || "") + " " + (x.desc || "") })).join(" ")
    readonly property var host_: Window.window
    readonly property bool hit: {
        if (!host_ || host_.searching !== true) return false
        var q = (host_.searchQuery || "").trim().toLowerCase()
        var hay = (title + " " + desc).toLowerCase()
        var terms = q.split(" ")
        for (var i = 0; i < terms.length; ++i)
            if (terms[i].length >= 2 && hay.indexOf(terms[i]) >= 0) return true
        return false
    }

    // its errors so far (its log has them)
    property int errors: 0
    function refreshErrors() { errors = Backend.extLogErrors ? Backend.extLogErrors(e.id || "") : 0 }
    Component.onCompleted: refreshErrors()
    onEChanged: refreshErrors()
    Connections {
        target: Backend
        ignoreUnknownSignals: true
        function onExtLogChanged(id) { if (id === r.e.id) r.refreshErrors() }
    }

    readonly property string meta: {
        var parts = []
        if (e.author) parts.push("by " + e.author)
        if (e.source) parts.push("from " + e.source)
        var notes = e.notes || []
        if (notes.length) parts.push(notes.length === 1 ? "a mistake in the config file" : notes.length + " mistakes in the config file")
        return parts.join(" · ")
    }

    Rectangle {
        id: body
        Layout.fillWidth: true
        implicitHeight: Math.max(60, info.implicitHeight + 20)
        radius: 10
        color: r.hit ? (Backend.theme.accentSoft || "#300a84ff")
             : (ma.containsMouse ? (Backend.theme.hover || "#222228") : "transparent")
        Behavior on color { ColorAnimation { duration: Motion.fast } }

        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: r.host.open(r.e.id, r.hasSettings ? "settings" : "details")
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 8
            spacing: 12

            ExtensionIcon {
                e: r.e
                size: 38
            }

            ColumnLayout {
                id: info
                Layout.fillWidth: true
                spacing: 3
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    // (as wide as it needs, narrower with an … when the row is short of room)
                    Text {
                        Layout.fillWidth: true
                        Layout.maximumWidth: Math.ceil(implicitWidth) + 1
                        text: r.e.name || r.e.id || ""
                        elide: Text.ElideRight
                        color: Backend.theme.text || "#f5f5f7"
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                    Text {
                        id: ver
                        visible: (r.e.version || "") !== ""
                        text: r.e.version || ""
                        color: Backend.theme.text3 || "#66f5f5f7"
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 11
                    }
                    Item { Layout.fillWidth: true }
                }
                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: r.ok ? (r.e.description || r.e.contributes || "") : (r.e.problems || []).join(" · ")
                    color: r.ok ? (Backend.theme.text2 || "#99f5f5f7") : (Backend.theme.red || "#ff453a")
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                // what it adds, and who made it
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 6
                    ExtensionBadges {
                        visible: r.ok
                        e: r.e
                        // (a narrow window: their icons only)
                        compact: r.width < 520
                    }
                    Text {
                        Layout.fillWidth: true
                        text: r.meta
                        elide: Text.ElideRight
                        color: (r.e.notes || []).length ? (Backend.theme.orange || "#ff9f0a") : (Backend.theme.text3 || "#66f5f5f7")
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 11
                    }
                }
            }

            PillButton {
                visible: r.errors > 0
                danger: true
                pillHeight: 20
                fontSize: 10
                hPad: 8
                text: r.errors + (r.errors === 1 ? " error" : " errors")
                onClicked: r.host.open(r.e.id, "log")
            }
            PillButton {
                visible: (r.e.update || "") !== ""
                primary: true
                pillHeight: 20
                fontSize: 10
                hPad: 8
                glyph: "download"
                text: "Update"
                busy: r.host.installing
                onClicked: Backend.dispatch("extensions:update", r.e.id)
            }
            IconButton {
                visible: r.hasSettings
                size: 30
                iconSize: 13
                glyph: "settings"
                tooltipText: "Its settings"
                onClicked: r.host.open(r.e.id, "settings")
            }
            ToggleSwitch {
                enabled: r.ok
                opacity: enabled ? 1 : 0.4
                checked: r.e.loaded === true
                onToggled: function(v) { r.host.turn(r.e, v) }
            }
            FluentIcon {
                glyph: "chevron-right"
                iconSize: 10
                iconColor: Backend.theme.text3 || "#66f5f5f7"
            }
        }
    }

    // turning on one from GitHub for the first time: asked first
    SettingRow {
        visible: r.host !== null && r.host.confirmId === r.e.id
        level: 1
        title: "Turn on " + (r.e.name || r.e.id || "") + "?"
        desc: "It runs as part of the island and can do what the island can. Turn it on only if you trust " + (r.e.source || "where it came from") + "."
        descError: true
        Row {
            spacing: 6
            PillButton {
                text: "Cancel"
                onClicked: r.host.confirmId = ""
            }
            PillButton {
                text: "Turn on"
                primary: true
                onClicked: r.host.confirm(r.e.id)
            }
        }
    }
}
