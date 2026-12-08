import QtQuick
import QtQuick.Layouts
import "../components"

// Settings → Mouse & touchpad. `win` is the Settings window (its settings slice `s`, `setField`, …).
// How the island moves is its own section: MotionSection.qml.
ColumnLayout {
    id: sec
    required property var win
    readonly property string sectionKey: "mouse"
    readonly property var s: win.s
    readonly property bool hoverOn: s.HoverExpand !== false
    // open, or matching a search (the Settings window's SectionSlot shows it by this)
    readonly property bool shown: win.showSec("mouse", "mouse pointer cursor hover point open delay wait pause hold scroll wheel volume touchpad trackpad swipe two finger reverse invert direction loop pages wrap")
    visible: shown
    Layout.fillWidth: true
    spacing: 14

    SettingsHeader {
        title: "Mouse & touchpad"
        subtitle: "How the island answers your pointer, the scroll wheel and touchpad swipes."
    }

    SettingCard {
        header: "POINTER"
        SettingRow {
            title: "Open by pointing at it"
            desc: hoverOn ? "Rest the pointer on the island to open it." : "Off: click the island to open it."
            ToggleSwitch {
                checked: hoverOn
                onToggled: function(v) { win.setField("HoverExpand", v) }
            }
        }
        SettingRow {
            level: 1
            available: hoverOn
            title: "Wait before opening"
            desc: "Shorter opens sooner; longer avoids opening by accident."
            valueText: (s.HoverDelay || 260) + " ms"
            SliderBar {
                width: 160; from: 80; to: 900; stepSize: 20
                value: s.HoverDelay || 260
                onMoved: function(v) { win.setField("HoverDelay", Math.round(v)) }
            }
        }
        SettingRow {
            title: "Hold notes while pointed at"
            desc: "A note on the island stays as long as the pointer is on it."
            ToggleSwitch {
                checked: s.PauseOnHover !== false
                onToggled: function(v) { win.setField("PauseOnHover", v) }
            }
        }
        SettingRow {
            title: "Scroll to change the volume"
            desc: "Scroll over the closed island to turn the sound up or down."
            ToggleSwitch {
                checked: s.ScrollVolume !== false
                onToggled: function(v) { win.setField("ScrollVolume", v) }
            }
        }
    }

    SettingCard {
        header: "TOUCHPAD & PAGES"
        SettingRow {
            title: "Reverse swipe"
            desc: "Flips which way a two-finger swipe turns the pages."
            ToggleSwitch {
                checked: s.InvertSwipe || false
                onToggled: function(v) { win.setField("InvertSwipe", v) }
            }
        }
        SettingRow {
            title: "Loop pages"
            desc: "After the last page comes the first one again."
            ToggleSwitch {
                checked: s.LoopPages !== false
                onToggled: function(v) { win.setField("LoopPages", v) }
            }
        }
    }

    // where the rest of what used to be here went
    SettingCard {
        SettingRow {
            title: "How the island moves"
            desc: "Speed, springiness, page transitions and each animation on its own are in Animation."
            PillButton {
                glyph: "motion"
                text: "Animation"
                onClicked: win.goSection("motion")
            }
        }
    }
}
