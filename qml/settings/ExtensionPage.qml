import QtQuick
import QtQuick.Layouts
import "../components"

// One extension's page in Settings → Extensions (opened from its row, built by file when it
// opens): who made it and what it adds, its switch and what to do with it, then three tabs.
// Settings: its own settings page (manifest `prefs`, a `SettingsPage` built with its `ext`, while
// it's on), or else the one built from its extension.json's `settings`. Details and Log:
// ExtensionDetails.qml. `host` is the section (goBack, turn, confirmId, confirm, installing).
ColumnLayout {
    id: pg
    property var host: null
    property var e: ({})
    property string tab: "settings"
    signal tabPicked(string tab)

    readonly property string extId: e.id || ""
    readonly property bool ok: e.ok === true
    readonly property bool loaded: e.loaded === true
    readonly property var adds: e.adds || ({})
    readonly property int fieldCount: (e.settings || []).filter(function(x) { return x.kind !== "group" }).length
    property bool removing: false

    // its errors so far (the Log tab's count)
    property int errors: 0
    function refreshErrors() { errors = Backend.extLogErrors ? Backend.extLogErrors(extId) : 0 }
    Component.onCompleted: { refreshErrors(); buildPrefs() }
    onExtIdChanged: { removing = false; refreshErrors() }
    Connections {
        target: Backend
        ignoreUnknownSignals: true
        function onExtLogChanged(id) { if (id === pg.extId) pg.refreshErrors() }
    }

    Layout.fillWidth: true
    spacing: 14

    // ---- back to the list ----
    RowLayout {
        spacing: 2
        IconButton {
            size: 28
            iconSize: 11
            glyph: "chevron-left"
            tooltipText: "All extensions (Esc)"
            onClicked: pg.host.goBack()
        }
        Text {
            text: "Extensions"
            color: backMouse.containsMouse ? (Backend.theme.text || "#f5f5f7") : (Backend.theme.text2 || "#99f5f5f7")
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 12
            MouseArea {
                id: backMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: pg.host.goBack()
            }
        }
        Text {
            text: "  /  " + (pg.e.name || pg.extId)
            color: Backend.theme.text3 || "#66f5f5f7"
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 12
        }
    }

    // ---- who it is, its switch, what to do with it ----
    SettingCard {
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 6
            Layout.topMargin: 6
            spacing: 14
            ExtensionIcon {
                Layout.alignment: Qt.AlignTop
                e: pg.e
                size: 56
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                RowLayout {
                    spacing: 8
                    Text {
                        text: pg.e.name || pg.extId
                        color: Backend.theme.text || "#f5f5f7"
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 19
                        font.weight: Font.DemiBold
                    }
                    Text {
                        visible: (pg.e.version || "") !== ""
                        text: pg.e.version || ""
                        color: Backend.theme.text3 || "#66f5f5f7"
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 12
                    }
                    // (lets the column take the room: its switch stays at the right edge even
                    // when nothing in it wraps)
                    Item { Layout.fillWidth: true }
                }
                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: {
                        var parts = []
                        if (pg.e.author) parts.push("by " + pg.e.author)
                        if (pg.e.source) parts.push("from " + pg.e.source)
                        else if (pg.e.dev) parts.push("being written in a folder of yours: it reloads as you save")
                        return parts.join(" · ")
                    }
                    color: Backend.theme.text2 || "#99f5f5f7"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }
                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    visible: (pg.e.description || "") !== ""
                    text: pg.e.description || ""
                    color: Backend.theme.text || "#f5f5f7"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 12
                    lineHeight: 1.12
                    wrapMode: Text.WordWrap
                }
                ExtensionBadges {
                    Layout.topMargin: 4
                    visible: pg.ok
                    e: pg.e
                }
            }
            ToggleSwitch {
                Layout.alignment: Qt.AlignTop
                enabled: pg.ok
                opacity: enabled ? 1 : 0.4
                checked: pg.loaded
                onToggled: function(v) { pg.host.turn(pg.e, v) }
            }
        }

        // turning on one from GitHub for the first time: asked first
        SettingRow {
            visible: pg.host !== null && pg.host.confirmId === pg.extId
            title: "Turn on " + (pg.e.name || pg.extId) + "?"
            desc: "It runs as part of the island and can do what the island can. Turn it on only if you trust " + (pg.e.source || "where it came from") + "."
            descError: true
            Row {
                spacing: 6
                PillButton {
                    text: "Cancel"
                    onClicked: pg.host.confirmId = ""
                }
                PillButton {
                    text: "Turn on"
                    primary: true
                    onClicked: pg.host.confirm(pg.extId)
                }
            }
        }
        // why it can't be loaded
        SettingRow {
            visible: !pg.ok
            title: "It can't be loaded"
            desc: (pg.e.problems || []).join("\n")
            descError: true
        }
        // what the config file got wrong about its settings
        SettingRow {
            visible: (pg.e.notes || []).length > 0
            title: "The config file has a mistake"
            desc: (pg.e.notes || []).join("\n") + "\nIts default is used instead."
            descError: true
        }

        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            spacing: 6
            PillButton {
                visible: pg.adds.page === true && pg.loaded
                text: "Open its page"
                glyph: "layers"
                pillHeight: 28
                fontSize: 11
                hPad: 11
                onClicked: Backend.dispatch("ext:" + pg.extId + ":openPage")
            }
            PillButton {
                visible: pg.adds.float === true && pg.loaded
                text: "Open its window"
                glyph: "popout"
                pillHeight: 28
                fontSize: 11
                hPad: 11
                onClicked: Backend.dispatch("ext:" + pg.extId + ":float", true)
            }
            PillButton {
                visible: (pg.e.update || "") !== ""
                text: "Update to " + (pg.e.update || "")
                glyph: "download"
                primary: true
                busy: pg.host !== null && pg.host.installing
                pillHeight: 28
                fontSize: 11
                hPad: 11
                onClicked: Backend.dispatch("extensions:update", pg.extId)
            }
            PillButton {
                visible: pg.loaded
                text: "Reload"
                glyph: "refresh"
                pillHeight: 28
                fontSize: 11
                hPad: 11
                onClicked: Backend.dispatch("extensions:reload", pg.extId)
            }
            PillButton {
                text: "Open folder"
                glyph: "folder"
                pillHeight: 28
                fontSize: 11
                hPad: 11
                onClicked: Backend.dispatch("extensions:openFolder", pg.extId)
            }
            PillButton {
                visible: (pg.e.repo || "") !== ""
                text: "On GitHub"
                glyph: "globe"
                pillHeight: 28
                fontSize: 11
                hPad: 11
                onClicked: Backend.dispatch("settings:openUrl", "https://github.com/" + pg.e.repo)
            }
            PillButton {
                visible: pg.e.removable === true
                text: pg.e.dev ? "Remove from the list" : "Remove"
                glyph: pg.e.dev ? "close" : "trash"
                danger: true
                pillHeight: 28
                fontSize: 11
                hPad: 11
                onClicked: pg.removing = true
            }
        }
        SettingRow {
            visible: pg.removing
            title: pg.e.dev ? "Take " + (pg.e.name || pg.extId) + " off the list?"
                            : "Remove " + (pg.e.name || pg.extId) + "?"
            desc: !pg.e.dev ? "Its folder goes. What it kept between runs stays, for if it comes back."
                : pg.e.inInstalled === true
                ? "The island stops treating it as one being written. Its folder is in your extensions folder, so it then shows under Installed (where Remove deletes it)."
                : "The island stops loading it from its folder (Details says where). Nothing in that folder is touched, and its settings and data stay, for if you add it again."
            Row {
                spacing: 6
                PillButton {
                    text: "Cancel"
                    onClicked: pg.removing = false
                }
                PillButton {
                    text: pg.e.dev ? "Take it off" : "Remove"
                    danger: true
                    glyph: pg.e.dev ? "close" : "trash"
                    onClicked: {
                        pg.removing = false
                        Backend.dispatch("extensions:remove", pg.extId)
                        pg.host.goBack()
                    }
                }
            }
        }
    }

    // ---- the tabs ----
    SegmentedControl {
        model: ["Settings", "Details", pg.errors > 0 ? "Log · " + (pg.errors > 99 ? "99+" : pg.errors) : "Log"]
        segWidth: 100
        currentIndex: pg.tab === "details" ? 1 : (pg.tab === "log" ? 2 : 0)
        onSelected: function(i) { pg.tabPicked(["settings", "details", "log"][i]) }
    }

    // ---- Settings: its own page (`prefs`, while it's on) ----
    ExtContext {
        id: ctx
        extId: pg.extId
        onScreen: pg.visible && pg.tab === "settings"
    }
    readonly property string prefsUrl: e.prefs || ""
    readonly property int rev: e.rev || 0
    // what it was built from (its address, with the reload count after a reload)
    property string builtFrom: ""
    onPrefsUrlChanged: buildPrefs()
    onRevChanged: buildPrefs()
    function buildPrefs() {
        var want = prefsUrl === "" ? "" : (rev > 0 ? prefsUrl + "?rev=" + rev : prefsUrl)
        if (want === builtFrom) return
        // its files changed: the old one goes first, then its compiled copy is forgotten
        var again = builtFrom !== "" && want !== "" && builtFrom.split("?")[0] === prefsUrl
        builtFrom = want
        if (want === "") { prefsLd.source = ""; return }
        if (again) {
            prefsLd.source = ""
            rebuildSoon.restart()
            return
        }
        prefsLd.setSource(want, { ext: ctx })
    }
    Timer {
        id: rebuildSoon
        interval: 80
        onTriggered: {
            Backend.reloadQml()
            if (pg.builtFrom !== "") prefsLd.setSource(pg.builtFrom, { ext: ctx })
        }
    }
    Item {
        visible: pg.tab === "settings" && pg.prefsUrl !== ""
        Layout.fillWidth: true
        implicitHeight: prefsLd.status === Loader.Error ? 240 : (prefsLd.item ? prefsLd.item.implicitHeight : 40)
        Loader {
            id: prefsLd
            width: parent.width
        }
        // why it didn't build (components/ExtOverlay.qml)
        Loader {
            anchors.fill: parent
            active: prefsLd.status === Loader.Error
            source: active ? "../components/ExtOverlay.qml" : ""
            onLoaded: {
                item.extId = Qt.binding(function() { return pg.extId })
                item.source = Qt.binding(function() { return prefsLd.source.toString() })
                item.failed = true
                item.what = "settings page"
                item.chipShown = false
            }
        }
    }

    // ---- Settings: the page built from its extension.json ----
    ExtSettingsForm {
        id: autoForm
        visible: pg.tab === "settings" && pg.prefsUrl === "" && count > 0
        extId: pg.extId
    }
    // its own settings page shows only while it's on
    SettingCard {
        visible: pg.tab === "settings" && pg.e.hasPrefs === true && !pg.loaded
        SettingRow {
            title: pg.fieldCount > 0 ? "More while it's on" : "Its settings show while it's on"
            desc: "It has a settings page of its own, built while it's turned on."
        }
    }
    // nothing to set
    SettingCard {
        visible: pg.tab === "settings" && pg.ok && pg.e.hasPrefs !== true && pg.fieldCount === 0
        SettingRow {
            title: "Nothing to set"
            desc: pg.e.dev
                ? "It has no settings yet. Declare some in its extension.json (\"settings\"), and Settings builds this page for you; or make one of your own (\"prefs\")."
                : "It has no settings of its own."
            PillButton {
                visible: pg.e.dev === true
                text: "How"
                glyph: "info"
                onClicked: Backend.dispatch("settings:openUrl", "https://github.com/" + (pg.host && pg.host.s.repo ? pg.host.s.repo : "riziry/FluxIsland") + "/blob/main/docs/extensions/settings.md")
            }
        }
    }

    // ---- Details and Log (ExtensionDetails.qml, by file) ----
    Loader {
        id: details
        Layout.fillWidth: true
        Layout.topMargin: 2
        active: pg.tab !== "settings"
        visible: active
        source: active ? "ExtensionDetails.qml" : ""
        onLoaded: {
            item.e = Qt.binding(function() { return pg.e })
            item.part = Qt.binding(function() { return pg.tab })
        }
    }
}
