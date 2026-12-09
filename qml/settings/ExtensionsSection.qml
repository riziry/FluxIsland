import QtQuick
import QtQuick.Layouts
import "../components"

// Settings → Extensions: what's installed or being written, each turned on or off, its own
// settings, and a new one from a starter. docs/extensions.md is the guide. `win` is the Settings
// window (its settings slice `s`, `setField`, …); the list itself is the Extensions slice.
ColumnLayout {
    id: sec
    required property var win
    readonly property string sectionKey: "extensions"
    readonly property var s: win.s
    readonly property var ext: Backend.extensions || ({})
    readonly property var list: ext.list || []
    readonly property bool shown: win.showSec("extensions", "extensions extension plugin plugins add-on addon mod mods custom page pages floating window game games tile tiles developer develop dev new starter folder reload trust")
    visible: shown
    Layout.fillWidth: true
    spacing: 14

    // a new one's name and kind
    property string newId: ""
    property int newKind: 0
    readonly property var kinds: ["page", "float", "game"]

    SettingsHeader {
        title: "Extensions"
        subtitle: "Pages, floating windows and games made by you or others. They run as part of the island, like a plugin in Neovim or zsh: turn on only the ones you trust."
    }

    SettingCard {
        header: "YOUR EXTENSIONS"
        SettingRow {
            visible: sec.list.length === 0
            title: "None yet"
            desc: "Put an extension's folder in the extensions folder, or make one below."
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
                        if (block.e.dev) parts.push("Being written: it reloads as you save its files.")
                        var notes = block.e.notes || []
                        if (notes.length) parts.push(notes.join(" · "))
                        return parts.join("\n")
                    }
                    Row {
                        spacing: 6
                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            size: 28
                            iconSize: 12
                            glyph: "folder"
                            onClicked: Backend.dispatch("extensions:openFolder", block.e.id)
                        }
                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: block.e.loaded === true
                            size: 28
                            iconSize: 12
                            glyph: "refresh"
                            onClicked: Backend.dispatch("extensions:reload", block.e.id)
                        }
                        ToggleSwitch {
                            anchors.verticalCenter: parent.verticalCenter
                            enabled: block.e.ok === true
                            opacity: enabled ? 1 : 0.4
                            checked: block.e.loaded === true
                            onToggled: function(v) { Backend.dispatch("extensions:load", { id: block.e.id, on: v }) }
                        }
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
                            implicitWidth: Math.max(toggle.visible ? toggle.implicitWidth : 0, stepper.visible ? stepper.implicitWidth : 0,
                                                    seg.visible ? seg.implicitWidth : 0, input.visible ? input.width : 0)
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
                        model: ["Page", "Window", "Game"]
                        segWidth: 62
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
