import QtQuick
import QtQuick.Layouts
import "../components"

// Settings → Size & position. `win` is the Settings window (its settings slice `s`, `setField`, …).
ColumnLayout {
    id: sizeSec
    required property var win
    readonly property string sectionKey: "size"
    readonly property var s: win.s
    readonly property int offX: s.OffsetX || 0
    readonly property int offY: s.OffsetY || 0
    // open, or matching a search (the Settings window's SectionSlot shows it by this)
    readonly property bool shown: win.showSec("size", "size scale bigger smaller width wide compact default large position offset left right move top down center centre screen monitor display second dual multiple")

    // The connected screens, left to right (Backend.screenList: key, name, number, w, h, primary, here)
    property var screens: Backend.screenList()
    Connections {
        target: Backend
        function onScreensChanged() { sizeSec.screens = Backend.screenList() }
        function onIslandScreenChanged() { sizeSec.screens = Backend.screenList() }
    }
    readonly property string monitor: s.IslandMonitor || "primary"
    readonly property var monitorChoices: {
        var out = [
            { value: "primary", label: "Main screen" },
            { value: "mouse", label: "Where the pointer is" },
            { value: "active", label: "Where you're working" }
        ]
        for (var i = 0; i < screens.length; ++i) {
            var sc = screens[i]
            out.push({ value: sc.key, label: sc.number + " · " + sc.name + (sc.primary ? " (main)" : "") })
        }
        return out
    }
    readonly property string hereName: (Backend.islandScreen || {}).name || ""
    visible: shown
    Layout.fillWidth: true
    spacing: 14

    SettingsHeader {
        title: "Size & position"
        subtitle: "How big the island is and where it sits. Move a slider and watch the island."
    }

    SettingCard {
        header: "SIZE"
        SettingRow {
            title: "Size"
            desc: ["Smaller and slimmer.", "The usual size.", "Bigger and taller."][s.Size !== undefined ? s.Size : 1] || ""
            SegmentedControl {
                model: ["Compact", "Default", "Large"]
                segWidth: 82
                currentIndex: s.Size !== undefined ? s.Size : 1
                onSelected: function(i) { win.setField("Size", i) }
            }
        }
        SettingRow {
            title: "Zoom"
            desc: "Makes everything on the island bigger or smaller, open or closed."
            valueText: Math.round((s.Scale || 1.0) * 100) + "%"
            SliderBar {
                width: 180; from: 0.6; to: 1.6; stepSize: 0.05
                value: s.Scale || 1.0
                onMoved: function(v) { win.setField("Scale", v) }
            }
        }
        SettingRow {
            title: "Width when open"
            desc: "How wide the pages are."
            valueText: (s.ExpandedWidth || 420) + " px"
            SliderBar {
                width: 180; from: 380; to: 560; stepSize: 10
                value: s.ExpandedWidth || 420
                onMoved: function(v) { win.setField("ExpandedWidth", Math.round(v)) }
            }
        }
    }

    SettingCard {
        header: "SCREEN"
        SettingRow {
            title: "Screen"
            desc: {
                var now = sizeSec.hereName.length > 0 ? " Now on " + sizeSec.hereName + "." : ""
                if (sizeSec.screens.length < 2)
                    return "Only one screen is connected." + now
                if (sizeSec.monitor === "primary")
                    return "The one Windows calls the main display." + now
                if (sizeSec.monitor === "mouse")
                    return "Moves to the screen the pointer is on, a moment after you go there. Never while it's open." + now
                if (sizeSec.monitor === "active")
                    return "Moves to the screen of the window you're working in. Never while it's open." + now
                return "Waits on the main screen while this one isn't connected, then goes back." + now
            }
            ChoiceMenu {
                menuWidth: 240
                model: sizeSec.monitorChoices
                currentValue: sizeSec.monitor
                onSelected: function(v) { win.setField("IslandMonitor", v) }
            }
        }
    }

    SettingCard {
        header: "POSITION"
        SettingRow {
            title: "Left / right"
            desc: "From the middle of the screen."
            valueText: offX === 0 ? "Middle" : (offX < 0 ? (-offX) + " px left" : offX + " px right")
            SliderBar {
                width: 180; from: -600; to: 600; stepSize: 2
                value: offX
                onMoved: function(v) { win.setField("OffsetX", Math.round(v)) }
            }
        }
        SettingRow {
            title: "From the top"
            desc: "Space between the island and the top of the screen."
            valueText: offY + " px"
            SliderBar {
                width: 180; from: 0; to: 80; stepSize: 1
                value: offY
                onMoved: function(v) { win.setField("OffsetY", Math.round(v)) }
            }
        }
        SettingRow {
            available: offX !== 0 || offY !== 0
            title: "Back to the middle"
            PillButton {
                glyph: "refresh"; text: "Reset position"
                onClicked: Backend.dispatch("settings:resetPos")
            }
        }
    }
}
