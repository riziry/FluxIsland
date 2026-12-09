import QtQuick
import QtQuick.Layouts
import "../components"

// Settings → Extensions: what's installed or being written, each turned on or off, its own
// settings, its details and log (ExtensionDetails.qml), getting one from GitHub, a new one from a
// starter, and debug mode. docs/extensions/ is the guide. `win` is the Settings
// window (its settings slice `s`, `setField`, …); the list itself is the Extensions slice.
ColumnLayout {
    id: sec
    required property var win
    readonly property string sectionKey: "extensions"
    readonly property var s: win.s
    readonly property var ext: Backend.extensions || ({})
    readonly property var list: ext.list || []
    readonly property bool shown: win.showSec("extensions", "extensions extension plugin plugins add-on addon mod mods custom page pages floating window game games tile tiles developer develop dev new starter folder reload trust debug log logs errors guide sdk editor")
    visible: shown
    Layout.fillWidth: true
    spacing: 14

    // an install from GitHub on its way, and what the last one said
    readonly property var install: ext.install || ({})
    readonly property bool installing: install.busy === true
    property string target: ""

    // a new one's name and kind
    property string newId: ""
    property int newKind: 0
    // the last "show its log" ask taken (Backend.extensions.show.n; Rust forgets the ask when
    // Settings closes, so a section built later doesn't take it again)
    property int shownReq: -1
    readonly property var kinds: ["page", "float", "game", "helper"]

    SettingsHeader {
        title: "Extensions"
        subtitle: "Pages, floating windows and games made by you or others. They run as part of the island, like a plugin in Neovim or zsh: turn on only the ones you trust."
    }

    // the guide for writing one (docs/extensions/ in the repository)
    readonly property string guideUrl: "https://github.com/" + (s.repo || "riziry/FluxIsland") + "/blob/main/docs/extensions/README.md"

    // the switches (config `extensions { enabled, helpers, github, watch, debug }`)
    readonly property bool enabled: sec.s.ExtEnabled !== false
    SettingCard {
        header: "SWITCHES"
        SettingRow {
            title: "Extensions"
            desc: sec.enabled
                ? "Pages, windows, games and tiles made by you or others. Off: none is looked for or runs, and what they keep stays for when they're back."
                : "Off: no extension is looked for, loaded or run. What they keep stays for when you turn this back on."
            ToggleSwitch {
                checked: sec.enabled
                onToggled: function(v) { sec.win.setField("ExtEnabled", v) }
            }
        }
        SettingRow {
            visible: sec.enabled
            level: 1
            title: "Helper programs"
            desc: "An extension's program in any language (Node, Python, an .exe) for what QML can't do. Off: none starts, and an extension that needs one may not work."
            ToggleSwitch {
                checked: sec.s.ExtHelpers !== false
                onToggled: function(v) { sec.win.setField("ExtHelpers", v) }
            }
        }
        SettingRow {
            visible: sec.enabled
            level: 1
            title: "Installs from GitHub"
            desc: "Getting extensions and their updates from GitHub. Off: nothing here asks GitHub."
            ToggleSwitch {
                checked: sec.s.ExtGithub !== false
                onToggled: function(v) { sec.win.setField("ExtGithub", v) }
            }
        }
        SettingRow {
            visible: sec.enabled
            level: 1
            title: "Reload on save"
            desc: "An extension you're writing (in a development folder) reloads each time you save one of its files. Off: only its reload button does."
            ToggleSwitch {
                checked: sec.s.ExtWatch !== false
                onToggled: function(v) { sec.win.setField("ExtWatch", v) }
            }
        }
        SettingRow {
            visible: sec.enabled
            level: 1
            title: "Debug mode"
            desc: "While you write one: an extension's errors also pop up on the island, its helper's messages go to its log, and its pages and windows get a reload button. Each extension's log is under its row (the arrow)."
            ToggleSwitch {
                checked: sec.s.ExtDebug === true
                onToggled: function(v) { sec.win.setField("ExtDebug", v) }
            }
        }
    }

    SettingCard {
        visible: sec.enabled
        header: "YOUR EXTENSIONS"
        SettingRow {
            visible: sec.list.length === 0
            title: "No extensions yet"
            desc: "Get one from GitHub below, or make your own: the starter works as it is, and the guide walks you through changing it. An extension is a folder with an extension.json in the extensions folder."
            PillButton {
                text: "Guide"
                glyph: "info"
                onClicked: Backend.dispatch("settings:openUrl", sec.guideUrl)
            }
            PillButton {
                text: "Open folder"
                glyph: "folder"
                onClicked: Backend.dispatch("extensions:openFolder", "")
            }
        }
        Repeater {
            model: sec.list.length
            delegate: ColumnLayout {
                id: block
                required property int index
                readonly property var e: sec.list[index] || ({})
                // asking first: turning on one from GitHub for the first time, or removing one
                property bool confirming: false
                property bool removing: false
                // its details (ExtensionDetails.qml) are open
                property bool expanded: false
                // its errors so far (its log has them)
                property int errors: 0
                function refreshErrors() { errors = Backend.extLogErrors ? Backend.extLogErrors(e.id || "") : 0 }
                Component.onCompleted: { refreshErrors(); takeShow() }
                onEChanged: refreshErrors()
                // asked to show its log (the error card's Log, an error's toast, `--ipc ext log`):
                // opened and scrolled into view, once per ask
                readonly property var showReq: sec.ext.show || ({})
                onShowReqChanged: takeShow()
                function takeShow() {
                    if (showReq.id !== e.id || !(showReq.n > 0) || showReq.n === sec.shownReq) return
                    sec.shownReq = showReq.n
                    expanded = true
                    revealSoon.restart()
                }
                // (once the details are laid out)
                Timer {
                    id: revealSoon
                    interval: 150
                    onTriggered: sec.win.revealItem(block)
                }
                Connections {
                    target: Backend
                    ignoreUnknownSignals: true
                    function onExtLogChanged(id) { if (id === block.e.id) block.refreshErrors() }
                }
                Layout.fillWidth: true
                spacing: 0

                SettingRow {
                    title: (block.e.name || block.e.id || "") + (block.e.version ? "  " + block.e.version : "")
                    descError: !block.e.ok
                    desc: {
                        if (!block.e.ok) return (block.e.problems || []).join(" · ")
                        var parts = []
                        if (block.e.description) parts.push(block.e.description)
                        var by = [block.e.contributes, block.e.author ? "by " + block.e.author : ""].filter(function(x) { return x }).join(" · ")
                        if (by) parts.push(by)
                        if (block.e.source) parts.push("From " + block.e.source)
                        if (block.e.dev) parts.push("Being written: it reloads as you save its files.")
                        var notes = block.e.notes || []
                        if (notes.length) parts.push(notes.join(" · "))
                        return parts.join("\n")
                    }
                    Row {
                        spacing: 6
                        PillButton {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: (block.e.update || "") !== ""
                            pillHeight: 26
                            fontSize: 11
                            hPad: 10
                            glyph: "download"
                            text: "Update to " + (block.e.update || "")
                            busy: sec.installing
                            onClicked: Backend.dispatch("extensions:update", block.e.id)
                        }
                        // errors so far: opens its details, where its log is
                        PillButton {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: block.errors > 0
                            danger: true
                            pillHeight: 24
                            fontSize: 11
                            hPad: 9
                            text: block.errors + (block.errors === 1 ? " error" : " errors")
                            onClicked: block.expanded = true
                        }
                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: block.e.loaded === true && (Backend.extensions || ({})).debug === true
                            size: 28
                            iconSize: 12
                            glyph: "refresh"
                            tooltipText: "Reload"
                            onClicked: Backend.dispatch("extensions:reload", block.e.id)
                        }
                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            size: 28
                            iconSize: 12
                            glyph: block.expanded ? "chevron-up" : "chevron-down"
                            tooltipText: block.expanded ? "Less" : "Details and log"
                            onClicked: block.expanded = !block.expanded
                        }
                        ToggleSwitch {
                            anchors.verticalCenter: parent.verticalCenter
                            enabled: block.e.ok === true
                            opacity: enabled ? 1 : 0.4
                            checked: block.e.loaded === true
                            onToggled: function(v) {
                                // from GitHub, never on before: ask first
                                if (v && block.e.source && block.e.trusted === false) {
                                    block.confirming = true
                                    block.removing = false
                                    return
                                }
                                Backend.dispatch("extensions:load", { id: block.e.id, on: v })
                            }
                        }
                    }
                }

                // turning on one from GitHub for the first time
                SettingRow {
                    visible: block.confirming
                    level: 1
                    title: "Turn on " + (block.e.name || block.e.id || "") + "?"
                    desc: "It runs as part of the island and can do what the island can. Turn it on only if you trust " + (block.e.source || "where it came from") + "."
                    descError: true
                    Row {
                        spacing: 6
                        PillButton {
                            text: "Cancel"
                            onClicked: block.confirming = false
                        }
                        PillButton {
                            text: "Turn on"
                            primary: true
                            onClicked: {
                                block.confirming = false
                                Backend.dispatch("extensions:load", { id: block.e.id, on: true })
                            }
                        }
                    }
                }
                // removing it
                SettingRow {
                    visible: block.removing
                    level: 1
                    title: "Remove " + (block.e.name || block.e.id || "") + "?"
                    desc: "Its folder goes. What it kept between runs stays, for if it comes back."
                    Row {
                        spacing: 6
                        PillButton {
                            text: "Cancel"
                            onClicked: block.removing = false
                        }
                        PillButton {
                            text: "Remove"
                            danger: true
                            glyph: "trash"
                            onClicked: {
                                block.removing = false
                                Backend.dispatch("extensions:remove", block.e.id)
                            }
                        }
                    }
                }

                // its details and its log (by file: built when opened)
                Loader {
                    id: details
                    Layout.fillWidth: true
                    Layout.leftMargin: 34
                    Layout.rightMargin: 10
                    Layout.bottomMargin: active ? 8 : 0
                    active: block.expanded
                    visible: active
                    source: active ? "ExtensionDetails.qml" : ""
                    onLoaded: item.e = Qt.binding(function() { return block.e })
                    Connections {
                        target: details.item
                        ignoreUnknownSignals: true
                        function onRemoveAsked() { block.removing = true; block.confirming = false }
                    }
                }

                // its own settings (plugin { <id> { key = value } } in the config file)
                Repeater {
                    model: block.e.loaded ? (block.e.settings || []).length : 0
                    delegate: SettingRow {
                        id: srow
                        required property int index
                        readonly property var st: (block.e.settings || [])[index] || ({})
                        function put(v) { Backend.dispatch("ext:" + block.e.id + ":setting", { key: srow.st.key, value: v }) }
                        level: 1
                        title: st.label || st.key || ""
                        desc: st.desc || ""
                        Item {
                            // (by their widths: a switch has no implicit width)
                            implicitWidth: Math.max(toggle.visible ? toggle.width : 0, stepper.visible ? stepper.width : 0,
                                                    seg.visible ? seg.width : 0, input.visible ? input.width : 0)
                            implicitHeight: 32
                            ToggleSwitch {
                                id: toggle
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                visible: srow.st.kind === "bool"
                                checked: srow.st.value === true
                                onToggled: function(v) { srow.put(v) }
                            }
                            NumberStepper {
                                id: stepper
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                visible: srow.st.kind === "int" || srow.st.kind === "number"
                                value: typeof srow.st.value === "number" ? srow.st.value : 0
                                from: srow.st.min !== undefined && srow.st.min !== null ? srow.st.min : -1000000
                                to: srow.st.max !== undefined && srow.st.max !== null ? srow.st.max : 1000000
                                step: srow.st.step ? Math.max(1, Math.round(srow.st.step)) : 1
                                onChanged: function(v) { srow.put(v) }
                            }
                            SegmentedControl {
                                id: seg
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                visible: srow.st.kind === "choice"
                                model: (srow.st.choices || []).map(function(c) { return c.charAt(0).toUpperCase() + c.slice(1) })
                                segWidth: 64
                                currentIndex: Math.max(0, (srow.st.choices || []).indexOf(srow.st.value))
                                onSelected: function(i) { srow.put((srow.st.choices || [])[i]) }
                            }
                            SettingInput {
                                id: input
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                visible: srow.st.kind === "text"
                                value: typeof srow.st.value === "string" ? srow.st.value : ""
                                onCommitted: function(t) { srow.put(t) }
                            }
                        }
                    }
                }
            }
        }
    }

    SettingCard {
        visible: sec.enabled
        header: "GET ONE"
        SettingRow {
            title: "From GitHub"
            desc: sec.s.ExtGithub === false
                ? "Installs from GitHub are off (Switches, above)."
                : (sec.install.note || "") !== ""
                ? sec.install.note
                : "A repository (owner/repo), a branch of it (owner/repo@branch), or a folder in it (owner/repo/extensions/snake). It's checked, and installed turned off."
            descError: sec.install.error === true
            // (side by side: a row doesn't grow for a stacked control)
            RowLayout {
                spacing: 8
                SettingInput {
                    width: 190
                    value: sec.target
                    placeholder: "owner/repo"
                    mono: true
                    onCommitted: function(t) { sec.target = t.trim() }
                }
                PillButton {
                    text: sec.installing ? "Working…" : "Install"
                    glyph: "download"
                    primary: true
                    busy: sec.installing
                    enabled: sec.target.length > 0 && !sec.installing && sec.s.ExtGithub !== false
                    onClicked: Backend.dispatch("extensions:install", { target: sec.target })
                }
            }
        }
        SettingRow {
            title: "Updates"
            desc: "Asks GitHub whether the ones installed from it have newer versions."
            PillButton {
                text: "Check now"
                glyph: "refresh"
                enabled: !sec.installing && sec.s.ExtGithub !== false
                onClicked: Backend.dispatch("extensions:checkUpdates")
            }
        }
    }

    SettingCard {
        visible: sec.enabled
        header: "MAKE ONE"
        SettingRow {
            title: "New extension"
            desc: "A working starter you change as you like: a page, a floating window, or a game. Its folder opens, and the island reloads it each time you save a file in it."
            ColumnLayout {
                spacing: 8
                SettingInput {
                    Layout.alignment: Qt.AlignRight
                    width: 210
                    value: sec.newId
                    placeholder: "its name: my-extension"
                    mono: true
                    onCommitted: function(t) { sec.newId = t.trim().toLowerCase() }
                }
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    spacing: 8
                    SegmentedControl {
                        model: ["Page", "Window", "Game", "Helper"]
                        segWidth: 58
                        currentIndex: sec.newKind
                        onSelected: function(i) { sec.newKind = i }
                    }
                    PillButton {
                        text: "Make it"
                        glyph: "plus"
                        primary: true
                        enabled: sec.newId.length > 0
                        onClicked: Backend.dispatch("extensions:new", { id: sec.newId, kind: sec.kinds[sec.newKind] })
                    }
                }
            }
        }
        SettingRow {
            title: "The guide"
            desc: "How an extension is made: a tutorial, the manifest, the ext object and the Flux components, pages, windows, games, helper programs, debugging, publishing on GitHub."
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
}
