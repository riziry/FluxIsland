import QtQuick
import QtQuick.Layouts
import "../components"

// Settings → Extensions, laid out like GNOME's Extensions app: one switch for all of them, then
// three tabs. Installed: each extension a row (ExtensionRow.qml: its picture, what it adds, its
// switch, a gear to its settings). Get more: from GitHub, updates. Develop: a new one, the guide,
// reload on save, debug mode. A row opens that extension's own page (ExtensionPage.qml, by file):
// its settings (its own page, or one built from its extension.json), its details and its log.
// While Settings searches, the three tabs show one under the other. docs/extensions/ is the guide.
// One from GitHub is downloaded and read before it's installed: while it waits for your answer
// the section shows what it can do instead (ExtensionReview.qml, by file).
// `win` is the Settings window (its settings slice `s`, `setField`, …); the list itself is the
// Extensions slice.
ColumnLayout {
    id: sec
    required property var win
    readonly property string sectionKey: "extensions"
    readonly property var s: win.s
    readonly property var ext: Backend.extensions || ({})
    readonly property var list: ext.list || []
    readonly property bool shown: win.showSec("extensions", "extensions extension plugin plugins add-on addon mod mods custom page pages floating window game games tile tiles settings preferences prefs developer develop dev new starter folder reload trust review access permissions safe safety debug log logs errors guide sdk editor github install import local update")
    visible: shown
    Layout.fillWidth: true
    spacing: 14

    readonly property bool searching: win.searching === true
    readonly property bool extOn: s.ExtEnabled !== false
    readonly property bool githubOn: s.ExtGithub !== false

    // ---- which view: a tab of the list, or one extension's page ----
    property int tab: 0
    property string openId: ""
    property string openTab: "settings"
    readonly property var openEntry: {
        for (var i = 0; i < list.length; ++i) if (list[i].id === openId) return list[i]
        return null
    }
    // one from GitHub, downloaded and read, waiting for you to trust it or not
    readonly property var review: ext.review || null
    readonly property bool reviewing: extOn && !searching && review !== null && (review.id || "") !== ""
    readonly property bool paging: extOn && !searching && !reviewing && openEntry !== null
    // (the list and its tabs: neither an extension's page nor a review)
    readonly property bool listing: !paging && !reviewing
    onReviewingChanged: {
        if (!reviewing) return
        openId = ""
        win.startCascade()
        Qt.callLater(function() { sec.win.revealItem(sec) })
    }

    function open(id, tab) {
        openTab = tab || "settings"
        openId = id
        win.startCascade()
        Qt.callLater(function() { sec.win.revealItem(sec) })
    }
    // the back arrow, and Esc (the Settings window asks the open section first). On a review:
    // don't install it (an update: keep the copy you have)
    function goBack() {
        if (reviewing) {
            Backend.dispatch("extensions:discard")
            return true
        }
        if (!paging) return false
        openId = ""
        win.startCascade()
        return true
    }
    Connections {
        target: sec.win
        function onCurrentSectionChanged() {
            if (sec.win.currentSection === "extensions") return
            sec.openId = ""
            sec.confirmId = ""
        }
    }

    // Asked to show one (an error card's Log, an error's note, `ext.openSettings()`,
    // `--ipc ext log|settings`): once per ask (Rust forgets the ask when Settings closes, so a
    // section built later doesn't take it again)
    property int shownReq: -1
    readonly property var showReq: ext.show || ({})
    onShowReqChanged: takeShow()
    Component.onCompleted: takeShow()
    function takeShow() {
        if (!showReq.id || !(showReq.n > 0) || showReq.n === shownReq) return
        shownReq = showReq.n
        open(showReq.id, showReq.tab || "settings")
    }

    // Turning one on: from GitHub and never on before, it asks first (its row or page shows the
    // question)
    property string confirmId: ""
    function turn(e, on) {
        if (on && e.source && e.trusted === false) {
            confirmId = e.id
            return
        }
        confirmId = ""
        Backend.dispatch("extensions:load", { id: e.id, on: on })
    }
    function confirm(id) {
        confirmId = ""
        Backend.dispatch("extensions:load", { id: id, on: true })
    }

    readonly property var installed: list.filter(function(e) { return !e.dev })
    readonly property var developing: list.filter(function(e) { return e.dev === true })
    readonly property int onCount: list.filter(function(e) { return e.loaded === true }).length

    // an install from GitHub (or an import from a folder) on its way, and what the last one said
    readonly property var install: ext.install || ({})
    readonly property bool installing: install.busy === true
    // whose note it is: the GitHub row's, or the folder row's
    readonly property bool fromFolder: install.origin === "folder"
    readonly property string githubNote: fromFolder ? "" : (install.note || "")
    readonly property string folderNote: fromFolder ? (install.note || "") : ""
    property string target: ""
    // a new one's name and kind
    property string newId: ""
    property int newKind: 0
    readonly property var kinds: ["page", "float", "game", "helper", "template"]
    // the guide for writing one (docs/extensions/ in the repository)
    readonly property string guideUrl: "https://github.com/" + (s.repo || "riziry/FluxIsland") + "/blob/main/docs/extensions/README.md"

    SettingsHeader {
        visible: sec.listing
        title: "Extensions"
        subtitle: "Pages, floating windows, games and tiles made by you or others, each with its own settings."
    }

    // ---- the one switch (config `extensions { enabled, helpers }`) ----
    SettingCard {
        visible: sec.listing
        SettingRow {
            title: "Use extensions"
            desc: sec.extOn
                ? "They run as part of the island, like a plugin in Neovim or zsh: turn on only the ones you trust."
                : "Off: none is looked for, loaded or run. What they keep stays for when you turn this back on."
            ToggleSwitch {
                checked: sec.extOn
                onToggled: function(v) { sec.win.setField("ExtEnabled", v) }
            }
        }
        SettingRow {
            visible: sec.extOn
            level: 1
            title: "Helper programs"
            desc: "An extension's program in any language (Node, Python, an .exe) for what QML can't do. Off: none starts, and an extension that needs one may not work."
            ToggleSwitch {
                checked: sec.s.ExtHelpers !== false
                onToggled: function(v) { sec.win.setField("ExtHelpers", v) }
            }
        }
    }

    // ---- the tabs ----
    RowLayout {
        visible: sec.extOn && sec.listing && !sec.searching
        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 10
        SegmentedControl {
            model: ["Installed", "Get more", "Develop"]
            segWidth: 96
            currentIndex: sec.tab
            onSelected: function(i) {
                sec.tab = i
                sec.win.startCascade()
            }
        }
        Item { Layout.fillWidth: true }
        Text {
            visible: sec.tab === 0 && sec.list.length > 0
            text: sec.list.length + " installed · " + sec.onCount + " on"
            color: Backend.theme.text3 || "#66f5f5f7"
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 11
        }
        IconButton {
            visible: sec.tab === 0
            size: 28
            iconSize: 12
            glyph: "folder"
            tooltipText: "The extensions folder"
            onClicked: Backend.dispatch("extensions:openFolder", "")
        }
    }

    // ==== Installed ====
    ColumnLayout {
        visible: sec.extOn && sec.listing && (sec.searching || sec.tab === 0)
        Layout.fillWidth: true
        spacing: 14

        // none yet
        SettingCard {
            visible: sec.list.length === 0
            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: 14
                spacing: 8
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 52
                    implicitHeight: 52
                    radius: 16
                    color: Backend.theme.hover || "#222228"
                    FluentIcon {
                        anchors.centerIn: parent
                        glyph: "puzzle"
                        iconSize: 22
                        iconColor: Backend.theme.text2 || "#99f5f5f7"
                    }
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "No extensions yet"
                    color: Backend.theme.text || "#f5f5f7"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: "Get one from GitHub, import one from a folder, or make your own: the starter works as it is, and the guide walks you through changing it."
                    color: Backend.theme.text2 || "#99f5f5f7"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 4
                    spacing: 8
                    PillButton {
                        text: "Get one"
                        glyph: "download"
                        primary: true
                        onClicked: { sec.tab = 1; sec.win.startCascade() }
                    }
                    PillButton {
                        text: "Import one"
                        glyph: "folder"
                        enabled: !sec.installing
                        onClicked: Backend.dispatch("extensions:import", "")
                    }
                    PillButton {
                        text: "Make one"
                        glyph: "plus"
                        onClicked: { sec.tab = 2; sec.win.startCascade() }
                    }
                }
            }
        }

        SettingCard {
            visible: sec.installed.length > 0
            header: "INSTALLED"
            Repeater {
                model: sec.installed.length
                delegate: ExtensionRow {
                    required property int index
                    host: sec
                    e: sec.installed[index] || ({})
                }
            }
        }

        SettingCard {
            visible: sec.developing.length > 0
            header: "BEING WRITTEN"
            desc: "From your own folders (extensions:dev): each reloads as you save its files. Its page takes it off this list (your files stay)."
            Repeater {
                model: sec.developing.length
                delegate: ExtensionRow {
                    required property int index
                    host: sec
                    e: sec.developing[index] || ({})
                }
            }
        }
    }

    // ==== Get more ====
    ColumnLayout {
        visible: sec.extOn && sec.listing && (sec.searching || sec.tab === 1)
        Layout.fillWidth: true
        spacing: 14

        SettingCard {
            header: "FROM GITHUB"
            SettingRow {
                title: "Installs from GitHub"
                desc: "Getting extensions and their updates from GitHub. Off: nothing here asks GitHub."
                ToggleSwitch {
                    checked: sec.githubOn
                    onToggled: function(v) { sec.win.setField("ExtGithub", v) }
                }
            }
            SettingRow {
                available: sec.githubOn
                title: "Install one"
                desc: sec.githubNote !== ""
                    ? sec.githubNote
                    : "A repository (owner/repo), a branch of it (owner/repo@branch), or a folder in it (owner/repo/extensions/snake). It's downloaded and read first: you see what it can do, then decide."
                descError: sec.githubNote !== "" && sec.install.error === true
            }
            // (under its row: the box gets the card's width)
            RowLayout {
                enabled: sec.githubOn
                opacity: enabled ? 1 : 0.38
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 10
                Layout.bottomMargin: 6
                spacing: 8
                SettingInput {
                    Layout.fillWidth: true
                    value: sec.target
                    placeholder: "owner/repo"
                    mono: true
                    onCommitted: function(t) { sec.target = t.trim() }
                }
                PillButton {
                    text: sec.installing && !sec.fromFolder ? "Working…" : "Install…"
                    glyph: "download"
                    primary: true
                    busy: sec.installing && !sec.fromFolder
                    enabled: sec.target.length > 0 && !sec.installing && sec.githubOn
                    onClicked: Backend.dispatch("extensions:install", { target: sec.target })
                }
            }
            SettingRow {
                available: sec.githubOn
                title: "Updates"
                desc: "Asks GitHub whether the ones installed from it have newer versions. Each one with an update says so in its row. An update that can do more than the copy you have shows what's new, and asks."
                PillButton {
                    text: "Check now"
                    glyph: "refresh"
                    enabled: !sec.installing && sec.githubOn
                    onClicked: Backend.dispatch("extensions:checkUpdates")
                }
            }
        }
        SettingCard {
            header: "FROM A FOLDER"
            SettingRow {
                title: "Import one"
                desc: sec.folderNote !== ""
                    ? sec.folderNote
                    : "An extension's folder on your PC (the one with its extension.json, or a folder holding one), from a friend, a zip you unpacked, or one you wrote. It's copied and read first: you see what it can do, then decide. Importing the same folder again updates it."
                descError: sec.folderNote !== "" && sec.install.error === true
                PillButton {
                    text: sec.installing && sec.fromFolder ? "Working…" : "Import…"
                    glyph: "folder"
                    busy: sec.installing && sec.fromFolder
                    enabled: !sec.installing
                    onClicked: Backend.dispatch("extensions:import", "")
                }
            }
        }
        SettingCard {
            header: "BEFORE YOU INSTALL ONE"
            SettingRow {
                title: "Trust"
                desc: "An extension runs as part of the island and can do what it can: read your files, run programs. Before one goes in, Settings reads its files and shows what it can do (the internet, your files, programs it starts, Windows' settings…), with where each was seen. Install the ones you trust, from authors you trust."
            }
        }
    }

    // ==== Develop ====
    ColumnLayout {
        visible: sec.extOn && sec.listing && (sec.searching || sec.tab === 2)
        Layout.fillWidth: true
        spacing: 14

        SettingCard {
            header: "MAKE ONE"
            SettingRow {
                title: "New extension"
                desc: "A working starter you change as you like: a page, a floating window, a game, a helper program, or all of them (the template). Its folder opens, and the island reloads it each time you save a file in it."
            }
            // (under its row: its kind, then its name and make it)
            SegmentedControl {
                Layout.leftMargin: 12
                model: ["Page", "Window", "Game", "Helper", "All"]
                segWidth: 62
                currentIndex: sec.newKind
                onSelected: function(i) { sec.newKind = i }
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 10
                Layout.bottomMargin: 6
                spacing: 8
                SettingInput {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 120
                    value: sec.newId
                    placeholder: "its name: my-extension"
                    mono: true
                    onCommitted: function(t) { sec.newId = t.trim().toLowerCase() }
                }
                PillButton {
                    text: "Make it"
                    glyph: "plus"
                    primary: true
                    enabled: sec.newId.length > 0
                    onClicked: Backend.dispatch("extensions:new", { id: sec.newId, kind: sec.kinds[sec.newKind] })
                }
            }
            SettingRow {
                title: "The guide"
                desc: "How an extension is made: a tutorial, the manifest, its settings and settings page, the ext object and the Flux components, pages, windows, games, helper programs, debugging, publishing on GitHub."
                PillButton {
                    text: "Open"
                    glyph: "info"
                    onClicked: Backend.dispatch("settings:openUrl", sec.guideUrl)
                }
            }
            SettingRow {
                title: "Editor support"
                desc: "The Flux components as files, for your editor's QML language server (completion, go to definition). New extensions already point at them; FluxIsland.exe --ext sdk writes them anywhere."
                PillButton {
                    text: "Write them"
                    glyph: "download"
                    onClicked: Backend.dispatch("extensions:sdk")
                }
            }
            SettingRow {
                title: "Extensions folder"
                desc: (sec.ext.folder || "") + "\nAn extension is a folder with an extension.json. From a terminal: FluxIsland.exe --ext list"
                PillButton {
                    text: "Open"
                    glyph: "folder"
                    onClicked: Backend.dispatch("extensions:openFolder", "")
                }
            }
        }
        SettingCard {
            header: "WHILE YOU WRITE ONE"
            SettingRow {
                title: "Reload on save"
                desc: "An extension in a development folder reloads each time you save one of its files. Off: only its Reload button does."
                ToggleSwitch {
                    checked: sec.s.ExtWatch !== false
                    onToggled: function(v) { sec.win.setField("ExtWatch", v) }
                }
            }
            SettingRow {
                title: "Debug mode"
                desc: "An extension's errors also pop up on the island, its helper's messages go to its log, and its pages and windows get a reload button. Each extension's log is on its page (Log)."
                ToggleSwitch {
                    checked: sec.s.ExtDebug === true
                    onToggled: function(v) { sec.win.setField("ExtDebug", v) }
                }
            }
        }
    }

    // ==== one from GitHub, read, waiting for your answer ====
    Loader {
        id: reviewLd
        Layout.fillWidth: true
        active: sec.reviewing
        visible: active
        source: active ? "ExtensionReview.qml" : ""
        onLoaded: {
            item.host = sec
            item.r = Qt.binding(function() { return sec.review || ({}) })
        }
    }

    // ==== one extension's page ====
    Loader {
        id: pageLd
        Layout.fillWidth: true
        active: sec.paging
        visible: active
        source: active ? "ExtensionPage.qml" : ""
        onLoaded: {
            item.host = sec
            item.e = Qt.binding(function() { return sec.openEntry || ({}) })
            item.tab = Qt.binding(function() { return sec.openTab })
        }
        Connections {
            target: pageLd.item
            ignoreUnknownSignals: true
            function onTabPicked(t) { sec.openTab = t }
        }
    }
}
