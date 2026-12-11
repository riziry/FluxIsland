import QtQuick
import QtQuick.Layouts
import "../components"

// One extension's Details or Log tab on its page in Settings → Extensions (ExtensionPage.qml,
// built when the tab is opened). Details (`part: "details"`): where it is and where it came from,
// its helper, its loading, what it can do (one from GitHub: what a read of it found when it was
// installed, ExtensionAccess.qml), what it keeps, its helper's state. Log (`part: "log"`): its QML's
// errors and console.log, ext.log, its helper's output (docs/extensions/debugging.md). `e` is
// its row of the Extensions slice's `list`.
ColumnLayout {
    id: det
    property var e: ({})
    property string part: "details"
    readonly property bool details: part === "details"

    readonly property string extId: e.id || ""
    readonly property var info: ((Backend.extensions || ({})).ext || ({}))[extId] || ({})
    readonly property bool loaded: e.loaded === true
    readonly property var helper: e.helper || null

    property var log: []
    property var helperState: ({})
    function refreshLog() { log = Backend.extLog ? Backend.extLog(extId) : [] }
    function refreshState() { helperState = Backend.extState ? Backend.extState(extId) : ({}) }
    Component.onCompleted: { refreshLog(); refreshState() }
    onExtIdChanged: { refreshLog(); refreshState() }
    Connections {
        target: Backend
        ignoreUnknownSignals: true
        function onExtLogChanged(id) { if (id === det.extId) det.refreshLog() }
        function onExtStateChanged(id) { if (id === det.extId) det.refreshState() }
    }

    // its loading, data and helper timings in words (docs/extensions/performance.md)
    function secs(s) {
        if (s >= 60 && s % 60 === 0) return (s / 60) + " min"
        return (Math.round(s * 10) / 10) + " s"
    }
    function loadText(l) {
        var b = l.build === "start" ? "built as the island starts"
              : l.build === "visit" ? "built when you go to it" : "built when the island is next to it"
        var k = l.release > 0 ? "let go " + secs(l.release) + " after you leave it" : "kept"
        var parts = [b, k]
        if (l.preload === false) parts.push("not compiled ahead")
        if (l.async === false) parts.push("built in one go")
        return parts.join(" · ") + "  (pages:build / release / precompile, or Settings → Advanced)"
    }
    function helperText(h) {
        var start = h.start === "always" ? "runs while it's on" : "runs while it's on screen, and " + secs(h.stopAfter !== undefined ? h.stopAfter : 60) + " after"
        return start + " · given up on after " + (h.restarts || 3) + " stops a minute"
    }

    function json(v) {
        try { return JSON.stringify(v, null, 2) } catch (err) { return String(v) }
    }
    function levelColor(level) {
        if (level === "error") return Backend.theme.red || "#ff453a"
        if (level === "warning") return Backend.theme.orange || "#ff9f0a"
        return Backend.theme.text2 || "#a0f5f5f7"
    }

    spacing: 10

    // ---- facts ----
    GridLayout {
        visible: det.details
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 14
        rowSpacing: 4
        Repeater {
            model: {
                var rows = [["Id", det.extId], ["Version", det.e.version || "-"], ["API", String(det.e.api || 1)]]
                if (det.e.author) rows.push(["Author", det.e.author])
                rows.push(["Folder", det.e.folder || ""])
                if (det.e.source) rows.push(["From", det.e.source])
                else if (det.e.dev) rows.push(["From", "a folder you're writing it in (extensions:dev): it reloads as you save"])
                if (det.helper) rows.push(["Helper", det.helper.run + "  ·  " + det.helperText(det.helper) + "  ·  " + (det.helper.status || "not running")])
                if (det.e.pageLoad) rows.push(["Its page", det.loadText(det.e.pageLoad)])
                var d = det.e.data || ({})
                rows.push(["Data", "keeps up to " + (d.maxKb || 256) + " KB, written " + det.secs((d.saveMs || 400) / 1000) + " after a change"])
                if (det.e.repo) rows.push(["Repository", det.e.repo])
                return rows
            }
            delegate: Item {
                required property var modelData
                required property int index
                Layout.columnSpan: 2
                Layout.fillWidth: true
                implicitHeight: Math.max(k.implicitHeight, v.implicitHeight)
                Text {
                    id: k
                    width: 74
                    text: modelData[0]
                    color: Backend.theme.text3 || "#66f5f5f7"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 11
                }
                TextEdit {
                    id: v
                    anchors.left: k.right
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    text: modelData[1]
                    readOnly: true
                    selectByMouse: true
                    // (a path has no spaces to break at)
                    wrapMode: modelData[0] === "Folder" ? TextEdit.WrapAnywhere : TextEdit.Wrap
                    color: Backend.theme.text || "#f5f5f7"
                    selectionColor: Backend.theme.accentSoft || "#2e0a84ff"
                    font.family: modelData[0] === "Folder" || modelData[0] === "Id"
                        ? (Backend.theme.monoFontFamily || "Consolas") : (Backend.theme.fontFamily || "Segoe UI")
                    font.pixelSize: 11
                }
            }
        }
    }

    // ---- what a read of it found when it was installed (one from GitHub) ----
    readonly property var access: e.access || []
    Text {
        visible: det.details && det.access.length > 0
        Layout.topMargin: 6
        text: "WHAT IT CAN DO  (read when it was installed)"
        color: Backend.theme.text3 || "#66f5f5f7"
        font.family: Backend.theme.fontFamily || "Segoe UI"
        font.pixelSize: 10
        font.weight: Font.Bold
    }
    Rectangle {
        visible: det.details && det.access.length > 0
        Layout.fillWidth: true
        implicitHeight: accessList.implicitHeight + 8
        radius: 10
        color: Backend.theme.surface || "#121214"
        ExtensionAccess {
            id: accessList
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 4
            items: det.access
        }
    }

    // ---- its log ----
    RowLayout {
        visible: !det.details
        Layout.fillWidth: true
        spacing: 6
        Text {
            Layout.fillWidth: true
            text: det.log.length === 0 ? "" : det.log.length + (det.log.length === 1 ? " line" : " lines") + ", newest at the bottom"
            color: Backend.theme.text3 || "#66f5f5f7"
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 11
        }
        PillButton {
            text: "Copy"
            glyph: "copy"
            pillHeight: 26
            fontSize: 11
            hPad: 10
            enabled: det.log.length > 0
            onClicked: Backend.copyText(Backend.extLogText(det.extId))
        }
        PillButton {
            text: "Clear"
            pillHeight: 26
            fontSize: 11
            hPad: 10
            enabled: det.log.length > 0
            onClicked: Backend.extLogClear(det.extId)
        }
    }
    Rectangle {
        visible: !det.details
        Layout.fillWidth: true
        implicitHeight: det.log.length === 0 ? 48 : Math.min(360, logView.contentHeight + 16)
        radius: 10
        color: Backend.theme.surface || "#121214"
        clip: true
        Text {
            visible: det.log.length === 0
            anchors.fill: parent
            anchors.margins: 10
            verticalAlignment: Text.AlignVCenter
            text: det.loaded
                ? "Nothing yet. Its errors, console.log, ext.log and its helper's output land here."
                : "It's off. Turn it on, and its errors and messages land here."
            color: Backend.theme.text3 || "#66f5f5f7"
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 11
            wrapMode: Text.WordWrap
        }
        ListView {
            id: logView
            anchors.fill: parent
            anchors.margins: 8
            visible: det.log.length > 0
            model: det.log.length
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds
            // newest at the bottom, in view
            onCountChanged: Qt.callLater(positionViewAtEnd)
            Connections {
                target: det
                function onLogChanged() { Qt.callLater(logView.positionViewAtEnd) }
            }
            delegate: Text {
                required property int index
                readonly property var row: det.log[index] || ({})
                width: logView.width
                text: (row.t || "") + "  " + (row.text || "")
                color: det.levelColor(row.level)
                font.family: Backend.theme.monoFontFamily || "Consolas"
                font.pixelSize: 11
                wrapMode: Text.WrapAnywhere
            }
        }
    }

    // ---- what it keeps, and its helper's state ----
    Text {
        visible: det.details && det.loaded
        text: "WHAT IT KEEPS  (ext.store)"
        color: Backend.theme.text3 || "#66f5f5f7"
        font.family: Backend.theme.fontFamily || "Segoe UI"
        font.pixelSize: 10
        font.weight: Font.Bold
    }
    Rectangle {
        visible: det.details && det.loaded
        Layout.fillWidth: true
        implicitHeight: Math.min(160, storeText.implicitHeight + 16)
        radius: 10
        color: Backend.theme.surface || "#121214"
        clip: true
        Flickable {
            anchors.fill: parent
            anchors.margins: 8
            contentHeight: storeText.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            TextEdit {
                id: storeText
                width: parent.width
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.WrapAnywhere
                text: Object.keys(det.info.store || ({})).length === 0 ? "Nothing kept yet" : det.json(det.info.store)
                color: Backend.theme.text2 || "#a0f5f5f7"
                selectionColor: Backend.theme.accentSoft || "#2e0a84ff"
                font.family: Backend.theme.monoFontFamily || "Consolas"
                font.pixelSize: 11
            }
        }
    }
    Text {
        visible: det.details && det.loaded && det.helper !== null
        text: "ITS HELPER'S STATE  (ext.state)"
        color: Backend.theme.text3 || "#66f5f5f7"
        font.family: Backend.theme.fontFamily || "Segoe UI"
        font.pixelSize: 10
        font.weight: Font.Bold
    }
    Rectangle {
        visible: det.details && det.loaded && det.helper !== null
        Layout.fillWidth: true
        implicitHeight: Math.min(160, stateText.implicitHeight + 16)
        radius: 10
        color: Backend.theme.surface || "#121214"
        clip: true
        Flickable {
            anchors.fill: parent
            anchors.margins: 8
            contentHeight: stateText.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            TextEdit {
                id: stateText
                width: parent.width
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.WrapAnywhere
                text: Object.keys(det.helperState || ({})).length === 0
                    ? "Empty (its helper sends {\"type\":\"state\",…} to fill it)" : det.json(det.helperState)
                color: Backend.theme.text2 || "#a0f5f5f7"
                selectionColor: Backend.theme.accentSoft || "#2e0a84ff"
                font.family: Backend.theme.monoFontFamily || "Consolas"
                font.pixelSize: 11
            }
        }
    }
}
