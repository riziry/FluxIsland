import QtQuick
import QtQuick.Layouts
import "../components"

// Settings → Animation. `win` is the Settings window (its settings slice `s`, `setField`, …).
// The preview at the top plays the island's moves with these settings as they change.
ColumnLayout {
    id: sec
    required property var win
    readonly property string sectionKey: "motion"
    readonly property var s: win.s
    readonly property int speed: s.AnimMode !== undefined ? s.AnimMode : 2
    readonly property bool animOn: speed !== 0
    // each animation moment as it plays now (src/motion.rs resolves the file's lines and parents)
    readonly property var moments: (Backend.theme.motion && Backend.theme.motion.moments) || ({})
    // open, or matching a search (the Settings window's SectionSlot shows it by this)
    readonly property bool shown: win.showSec("motion", "animation animations motion move moves moving speed fast slow off still reduce reduced calm comfort accessibility vestibular dizzy motion sickness windows effects screen monitor display springy spring bounce bouncy transition page slide fade stack zoom length duration config try sample preview replay moments what moves nudge bump blip blink notification note arrive ping flash tab fullscreen shine shake lift hover bubbles rolling digits cascade build confetti extras curve bezier hyprland pace song track artwork title media skip glow play pause")
    visible: shown

    // One animation moment's switch. Off keeps its pace, curve and style in the config file.
    component MomentRow: SettingRow {
        id: mr
        required property string moment
        property string descOn: ""
        property string descOff: ""
        readonly property bool isOn: (sec.moments[moment] || ({})).on !== false
        available: sec.animOn
        desc: isOn || descOff.length === 0 ? descOn : descOff
        ToggleSwitch {
            checked: mr.isOn
            onToggled: function(v) { Backend.dispatch("settings:setMoment", { name: mr.moment, on: v }) }
        }
    }
    Layout.fillWidth: true
    spacing: 14

    SettingsHeader {
        title: "Animation"
        subtitle: "How the island moves. The preview plays each change as you make it."
    }

    MotionPreview { win: sec.win }

    // what Windows says (its Animation effects switch) and what's toned down now
    readonly property var comfort: s.comfort || ({})
    SettingCard {
        header: "COMFORT"
        SettingRow {
            title: "Calm motion"
            desc: (s.CalmMotion || false)
                ? "On: nothing bounces, flashes or shakes, and pages fade instead of sliding."
                : "No bounces, flashes, shakes or slides. Things fade and glide instead."
            ToggleSwitch {
                checked: s.CalmMotion || false
                onToggled: function(v) { win.setField("CalmMotion", v) }
            }
        }
        SettingRow {
            title: "When Windows' animations are off"
            desc: {
                var off = sec.comfort.windowsAnimations === false
                var now = off ? "They're off in Windows now." : "They're on in Windows now."
                return "Windows Settings → Accessibility → Visual effects → Animation effects. " + now
            }
            SegmentedControl {
                model: ["Ignore", "Calm", "No animation"]
                segWidth: 92
                currentIndex: s.FollowWindowsMotion !== undefined ? s.FollowWindowsMotion : 1
                onSelected: function(i) { win.setField("FollowWindowsMotion", i) }
            }
        }
        SettingRow {
            visible: (sec.comfort.calm || sec.comfort.motionOff) && !(s.CalmMotion || false)
            title: sec.comfort.motionOff ? "No animation right now" : "Calm motion right now"
            desc: sec.comfort.saving
                ? "Saving power (Settings → Advanced → Saving power)."
                : "Because Windows' animations are off."
        }
    }

    SettingCard {
        header: "SPEED & FEEL"
        SettingRow {
            title: "Speed"
            desc: ["No animation: everything changes at once.", "Short, snappy animations.", "The usual pace.", "Longer, calmer animations.", "Your own pace, set below."][speed] || ""
            SegmentedControl {
                model: ["Off", "Fast", "Normal", "Slow", "Custom"]
                segWidth: 64
                currentIndex: speed
                onSelected: function(i) { win.setField("AnimMode", i) }
            }
        }
        SettingRow {
            level: 1
            visible: speed === 4
            title: "Custom pace"
            desc: "Below 1× is faster, above is slower."
            valueText: (s.AnimCustom || 1.0).toFixed(2) + "×"
            SliderBar {
                width: 160; from: 0.3; to: 2.0; stepSize: 0.05
                value: s.AnimCustom || 1.0
                onMoved: function(v) { win.setField("AnimCustom", v) }
            }
        }
        SettingRow {
            available: sec.animOn
            title: "Springy"
            desc: (s.Springy !== false)
                ? "A little bounce when the island changes shape and as things pop in."
                : "Off: the island eases into each shape without overshooting."
            ToggleSwitch {
                checked: s.Springy !== false
                onToggled: function(v) { win.setField("Springy", v) }
            }
        }
        SettingRow {
            available: sec.animOn
            title: "Page transition"
            desc: [
                "Pages glide in from the side you're going to.",
                "Pages cross-fade in place.",
                "The next page slides in over this one, which drifts back and dims.",
                "This page grows and fades away as the next one grows into place."
            ][s.PageTransition || 0] || ""
            SegmentedControl {
                model: ["Slide", "Fade", "Stack", "Zoom"]
                segWidth: 56
                currentIndex: s.PageTransition || 0
                onSelected: function(i) { win.setField("PageTransition", i) }
            }
        }
        SettingRow {
            title: "On the island itself"
            desc: "Shows a sample note on the real island."
            PillButton {
                glyph: "play"
                text: "Play a sample"
                onClicked: Backend.dispatch("settings:sampleEvent")
            }
        }
    }

    // Each moment on its own, like Hyprland's animations: the switches here, the pace, curve and
    // style of each in the config file's `animations` section.
    SettingCard {
        header: "WHEN A NOTE ARRIVES"
        MomentRow {
            moment: "bump"
            title: "Nudge the island"
            descOn: "The island bounces a little as a notification or event comes in."
            descOff: "Off: the island changes without a bounce."
        }
        MomentRow {
            moment: "notifications"
            title: "Slide the note in"
            descOn: "The note's icon and text glide into place."
            descOff: "Off: the note's content is simply there."
        }
        MomentRow {
            moment: "ping"
            title: "Stretch the tab over fullscreen apps"
            descOn: "Over a game or video, the tab stretches in the note's color."
            descOff: "Off: over a game or video, the tab only lights up in the note's color."
        }
    }

    SettingCard {
        header: "WHAT ELSE MOVES"
        MomentRow {
            moment: "shine"
            title: "Shine as it opens"
            descOn: "Light runs along the border when the island opens."
        }
        MomentRow {
            moment: "hover"
            title: "Lift under the pointer"
            descOn: "The closed island grows a little as you point at it and dips as you click."
        }
        MomentRow {
            moment: "bubbles"
            title: "Bubbles split off"
            descOn: "The clock and timer bubbles pull away from the pill like a drop of liquid. (To hide the bubbles themselves: Visibility & clock.)"
            descOff: "Off: the bubbles appear beside the pill at once. (To hide them: Visibility & clock.)"
        }
        MomentRow {
            moment: "screen"
            title: "Moving to another screen"
            descOn: "The island rises into the top edge and drops onto its new screen (Size & position → Screen)."
            descOff: "Off: it's simply there on the new screen."
        }
        MomentRow {
            moment: "text"
            title: "Rolling digits"
            descOn: "Clocks, timers and lyrics roll as they change."
        }
        MomentRow {
            moment: "track"
            title: "The song moves with the music"
            descOn: "On the Media page, the next song's artwork and title slide in the way you skipped, its color blends in, and a long title glides to show its end. On Home, the song's glow fades in as it plays and out as it pauses."
            descOff: "Off: the next song is simply there, a long title ends in …, and the glow on Home switches on and off with the music."
        }
        MomentRow {
            moment: "cascade"
            title: "Pages build up"
            descOn: "A page's parts come in one after another as it opens (here in Settings too)."
        }
        MomentRow {
            moment: "shake"
            title: "Shake when a timer ends"
            descOn: "The island shakes when a countdown runs out."
        }
        MomentRow {
            moment: "effects"
            title: "Little extras"
            descOn: "Confetti, the shine on the charging battery, the outline while you drag a file over."
        }
    }

    SettingCard {
        header: "FINE-TUNING"
        SettingRow {
            available: sec.animOn
            title: "Lengths"
            desc: "How long quick, ordinary, big and showpiece moves take: the animation section of the config file."
            PillButton {
                glyph: "file"
                text: "Edit…"
                onClicked: Backend.dispatch("settings:openConfig")
            }
        }
        SettingRow {
            available: sec.animOn
            title: "Pace, curves and more"
            desc: "Every moment can have its own pace, curve (your own Bézier too) and style, like Hyprland: the animations section of the config file. Reset puts every moment back as it came."
            RowLayout {
                spacing: 8
                PillButton {
                    glyph: "refresh"
                    text: "Reset"
                    onClicked: Backend.dispatch("settings:resetMoments")
                }
                PillButton {
                    glyph: "file"
                    text: "Edit…"
                    onClicked: Backend.dispatch("settings:openConfig")
                }
            }
        }
    }
}
