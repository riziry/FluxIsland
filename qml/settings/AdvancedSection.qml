import QtQuick
import QtQuick.Layouts
import "../components"

// Settings → Advanced. `win` is the Settings window (its settings slice `s`, `setField`, …).
ColumnLayout {
    id: adv
    required property var win
    readonly property string sectionKey: "advanced"
    readonly property var s: win.s
    readonly property var problems: s.configProblems || []
    // open, or matching a search (the Settings window's SectionSlot shows it by this)
    readonly property bool shown: win.showSec("advanced", "advanced power saving saver battery energy laptop eco renderer gpu compatible software black box restart config file conf fluxisland.conf hyprland edit text data folder appdata setup wizard services audio media brightness bluetooth status performance startup start time fast slow memory ram lazy load preload pages ready page loading release build visit near ahead keep let go")
    visible: shown
    readonly property var perf: s.perf || ({})
    Layout.fillWidth: true
    spacing: 14

    SettingsHeader {
        title: "Advanced"
        subtitle: "Drawing, the config file, your data, and starting over."
    }

    // what Windows says (energy saver, the charger) and what's toned down now
    readonly property var comfort: s.comfort || ({})
    readonly property int saver: s.PowerSaver !== undefined ? s.PowerSaver : 1
    SettingCard {
        header: "SAVING POWER"
        SettingRow {
            title: "Save power"
            desc: {
                var now = adv.comfort.saving
                    ? "Saving now (" + (adv.comfort.savingWhy || "") + ")."
                    : (adv.saver === 0 ? "" : "Not saving right now.")
                return ["Never: the island always looks its best.",
                        "While Windows' energy saver is on. ",
                        "On battery, or while energy saver is on. ",
                        "Always. "][adv.saver] + now
            }
            ChoiceMenu {
                menuWidth: 210
                model: [
                    { value: "0", label: "Never" },
                    { value: "1", label: "With energy saver" },
                    { value: "2", label: "On battery" },
                    { value: "3", label: "Always" }
                ]
                currentValue: String(adv.saver)
                onSelected: function(v) { win.setField("PowerSaver", parseInt(v)) }
            }
        }
        SettingRow {
            level: 1
            available: adv.saver !== 0
            title: "Pause the sound bars"
            desc: "And the audio capture behind them, the island's biggest cost while music plays."
            ToggleSwitch {
                checked: s.SaverBars !== false
                onToggled: function(v) { win.setField("SaverBars", v) }
            }
        }
        SettingRow {
            level: 1
            available: adv.saver !== 0
            title: "Turn off the effects"
            desc: "The blurred artwork, the glow in the album's colors and the turning record."
            ToggleSwitch {
                checked: s.SaverEffects !== false
                onToggled: function(v) { win.setField("SaverEffects", v) }
            }
        }
        SettingRow {
            level: 1
            available: adv.saver !== 0
            title: "Calm the motion"
            desc: "No bounces, flashes or shakes (Settings → Animation → Calm motion)."
            ToggleSwitch {
                checked: s.SaverMotion !== false
                onToggled: function(v) { win.setField("SaverMotion", v) }
            }
        }
    }

    SettingCard {
        header: "PERFORMANCE"
        SettingRow {
            title: "Get pages ready ahead"
            desc: s.PagePreload !== false
                ? "The island starts with Home only and gets the other pages ready in the background a few seconds later, so each opens at once. A page is built only when you first open it, so the ones you never open take no memory."
                : "Off: each page is also read in the first time you open it, a short wait the first time after an update."
            ToggleSwitch {
                checked: s.PagePreload !== false
                onToggled: function(v) { win.setField("PagePreload", v) }
            }
        }
        SettingRow {
            title: "This start"
            desc: (perf.startupMs !== undefined && perf.startupMs >= 0
                    ? "On screen " + (perf.startupMs / 1000).toFixed(2) + " s after it started"
                    : "Still starting")
                + (perf.memoryMb ? " · " + perf.memoryMb + " MB of memory in use" : "")
        }
    }

    // Each page's loading, the island's own and the extensions' (config `pages:build`, `release`,
    // `precompile`; docs/extensions/performance.md). Only what differs from a page's own default
    // is written.
    readonly property var releaseSteps: [0, 30, 60, 120, 300, 600, 1800]
    function releaseIndex(secs) {
        var best = 0
        for (var i = 1; i < releaseSteps.length; ++i)
            if (Math.abs(releaseSteps[i] - secs) < Math.abs(releaseSteps[best] - secs)) best = i
        return best
    }
    function timeText(secs) {
        if (secs <= 0) return "Keep"
        return secs >= 60 && secs % 60 === 0 ? (secs / 60) + " min" : secs + " s"
    }
    function loadText(l) {
        var b = l.build === "start" ? "Ahead" : l.build === "visit" ? "On visit" : "Near"
        var parts = [b, l.release > 0 ? "let go " + timeText(l.release) + " after" : "kept"]
        if (l.preload === false) parts.push("not compiled ahead")
        if (l.async === false) parts.push("built in one go")
        return parts.join(" · ")
    }
    readonly property var buildModes: ["start", "near", "visit"]
    SettingCard {
        header: "PAGE LOADING"
        SettingRow {
            title: "How each page loads"
            desc: "When it's built: Ahead (as the island starts, always ready), Near (when the island is on it or next to it: the usual), or On visit (only when you go to it). And how long it's kept after you leave it: kept, or let go after a while to free its memory (it's built again next time). In the config file: pages:build, pages:release, pages:precompile."
        }
        Repeater {
            model: (s.pageRows || []).length
            delegate: SettingRow {
                id: lrow
                required property int index
                readonly property var row: (s.pageRows || [])[index] || ({})
                readonly property var ld: row.load || ({})
                readonly property var def: row.loadDefault || ({})
                readonly property bool home: row.key === "home"
                readonly property bool changed: ld.build !== def.build || ld.release !== def.release || ld.preload !== def.preload
                function put(f) { Backend.dispatch("settings:pageLoad", Object.assign({ key: lrow.row.key }, f)) }
                level: 1
                title: (row.label || row.key || "") + (row.extension ? "  · extension" : "")
                desc: home ? "Always ready: the island opens on it"
                    : adv.loadText(ld) + (changed ? "   (its default: " + adv.loadText(def) + ")" : "")
                SegmentedControl {
                    visible: !lrow.home
                    anchors.verticalCenter: parent.verticalCenter
                    model: ["Ahead", "Near", "Visit"]
                    segWidth: 54
                    currentIndex: Math.max(0, adv.buildModes.indexOf(lrow.ld.build || "near"))
                    onSelected: function(i) { lrow.put({ build: adv.buildModes[i] }) }
                }
                NumberStepper {
                    visible: !lrow.home
                    anchors.verticalCenter: parent.verticalCenter
                    from: 0
                    to: adv.releaseSteps.length - 1
                    value: adv.releaseIndex(lrow.ld.release || 0)
                    format: function(v) { return adv.timeText(adv.releaseSteps[v] || 0) }
                    onChanged: function(v) { lrow.put({ release: adv.releaseSteps[v] }) }
                }
                // (its room kept in every row, so the controls line up)
                IconButton {
                    visible: !lrow.home
                    opacity: lrow.changed ? 1 : 0
                    enabled: lrow.changed
                    anchors.verticalCenter: parent.verticalCenter
                    size: 26
                    iconSize: 11
                    glyph: "undo"
                    tooltipText: "Back to its default"
                    onClicked: lrow.put({ reset: true })
                }
            }
        }
    }

    SettingCard {
        header: "DRAWING"
        SettingRow {
            title: "Renderer"
            desc: [
                "Smoothest: draws with your graphics card.",
                "For PCs where the island shows as a black box. Uses more CPU."
            ][s.Renderer || 0] + " Takes effect after a restart."
            SegmentedControl {
                model: ["GPU", "Compatible"]
                segWidth: 92
                currentIndex: s.Renderer || 0
                onSelected: function(i) { win.setField("Renderer", i) }
            }
        }
        SettingRow {
            level: 1
            title: "Restart the island"
            PillButton {
                glyph: "refresh"
                text: "Restart now"
                onClicked: Backend.dispatch("settings:restart")
            }
        }
    }

    SettingCard {
        header: "CONFIG FILE"
        SettingRow {
            title: "fluxisland.conf"
            desc: problems.length > 0
                ? "Skipped " + problems[0] + (problems.length > 1 ? " (and " + (problems.length - 1) + " more, see error.log)." : ".")
                : "Every setting as plain text, like Hyprland's config. Edit and save: the island picks it up right away, and changes made here are written into it."
            descError: problems.length > 0
            PillButton {
                glyph: "file"
                text: "Edit"
                onClicked: Backend.dispatch("settings:openConfig")
            }
        }
    }

    SettingCard {
        header: "YOUR DATA"
        SettingRow {
            title: "Data folder"
            desc: "Settings, to-dos, the AI chat and error.log."
            PillButton {
                glyph: "folder"
                text: "Open"
                onClicked: Backend.dispatch("settings:openDataDir")
            }
        }
        SettingRow {
            title: "Setup"
            desc: "Go through the first-start steps again."
            PillButton {
                text: "Run setup"
                onClicked: Backend.dispatch("wizard:open", 0)
            }
        }
    }

    SettingCard {
        header: "WHAT THE ISLAND CAN REACH"
        Flow {
            Layout.fillWidth: true
            Layout.margins: 10
            spacing: 6
            Repeater {
                model: [
                    { label: "Sound", on: s.audioAvailable },
                    { label: "Media players", on: s.mediaAvailable },
                    { label: "Brightness", on: s.brightnessAvailable },
                    { label: "Bluetooth", on: s.btAvailable }
                ]
                delegate: Rectangle {
                    height: 28
                    width: chipRow.implicitWidth + 22
                    radius: 14
                    color: modelData.on ? (Backend.theme.greenSoft || "#2630d158") : (Backend.theme.raised || "#17171b")
                    border.width: 1
                    border.color: Backend.theme.hairline || "#20ffffff"
                    Row {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: 7
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7; height: 7; radius: 3.5
                            color: modelData.on ? (Backend.theme.green || "#30d158") : (Backend.theme.text3 || "#66f5f5f7")
                        }
                        Text {
                            text: modelData.label + (modelData.on ? "" : ": not found")
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Backend.theme.text || "#f5f5f7"
                        }
                    }
                }
            }
        }
    }
}
