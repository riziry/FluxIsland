import QtQuick
import QtQuick.Layouts
import "../components"

// Settings → Timer, To-do, Calendar & Shelf. `win` is the Settings window (its settings slice `s`, `setField`, …).
ColumnLayout {
    required property var win
    readonly property string sectionKey: "tools"
    readonly property var s: win.s
    readonly property bool moveMode: (s.ShelfDragMode || "copy") === "move"
    // open, or matching a search (the Settings window's SectionSlot shows it by this)
    readonly property bool shown: win.showSec("tools", "picture pictures image images screenshot timer presets minutes sound alarm ring focus pomodoro break long rounds next todo to-do list tasks due date calendar schedule agenda reminders remind ahead week monday sunday shelf files drag copy move keep clipboard history copied passwords")
    visible: shown
    Layout.fillWidth: true
    spacing: 14

    function mins(v) { return v + " min" }

    SettingsHeader {
        title: "Timer, To-do, Calendar & Shelf"
        subtitle: "The tools on the island's pages."
    }

    SettingCard {
        header: "TIMER"
        SettingRow {
            title: "Quick buttons"
            desc: "Minutes for the buttons on the Timer page, separated by commas (up to six)."
            SettingInput {
                width: 180
                value: s.TimerPresets || "1, 5, 10, 15, 25, 45"
                placeholder: "1, 5, 10, 25"
                onCommitted: function(t) { win.setField("TimerPresets", t) }
            }
        }
        SettingRow {
            title: "Ring when time's up"
            ToggleSwitch {
                checked: s.TimerSound !== false
                onToggled: function(v) { win.setField("TimerSound", v) }
            }
        }
    }

    SettingCard {
        header: "FOCUS SESSIONS"
        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            Layout.topMargin: 4
            wrapMode: Text.WordWrap
            text: "Focus on the Timer page: work and short breaks take turns, with a long break after the last round."
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 12
            color: Backend.theme.text2 || "#99f5f5f7"
        }
        SettingRow {
            title: "Focus"
            NumberStepper {
                value: s.FocusMins || 25
                from: 1; to: 180
                format: mins
                onChanged: function(v) { win.setField("FocusMins", v) }
            }
        }
        SettingRow {
            title: "Short break"
            NumberStepper {
                value: s.BreakMins || 5
                from: 1; to: 60
                format: mins
                onChanged: function(v) { win.setField("BreakMins", v) }
            }
        }
        SettingRow {
            title: "Long break"
            desc: (s.LongBreakMins !== undefined ? s.LongBreakMins : 15) === 0 ? "None: the session ends after the last round." : ""
            NumberStepper {
                value: s.LongBreakMins !== undefined ? s.LongBreakMins : 15
                from: 0; to: 90
                format: function(v) { return v === 0 ? "None" : v + " min" }
                onChanged: function(v) { win.setField("LongBreakMins", v) }
            }
        }
        SettingRow {
            title: "Rounds"
            NumberStepper {
                value: s.FocusRounds || 4
                from: 1; to: 12
                onChanged: function(v) { win.setField("FocusRounds", v) }
            }
        }
        SettingRow {
            title: "Go on by itself"
            desc: s.FocusAutoNext !== false ? "Each part starts right after the one before."
                : "After each part the timer waits, paused, until you resume it."
            ToggleSwitch {
                checked: s.FocusAutoNext !== false
                onToggled: function(v) { win.setField("FocusAutoNext", v) }
            }
        }
    }

    SettingCard {
        header: "TO-DO"
        SettingRow {
            title: "Keep up to"
            desc: "A full list takes no new ones until you clear some."
            valueText: (s.TodoMax || 20) + " to-dos"
            SliderBar {
                width: 160; from: 5; to: 50; stepSize: 1
                value: s.TodoMax || 20
                onMoved: function(v) { win.setField("TodoMax", Math.round(v)) }
            }
        }
        SettingRow {
            id: overdueRow
            readonly property int mode: s.TodoOverdue !== undefined ? s.TodoOverdue : 1
            title: "Overdue to-dos"
            desc: mode === 0 ? "A to-do past its date is only marked red on the list."
                : mode === 1 ? "A note on the island and in Notifications once a to-do runs past its date."
                : "A note once a to-do runs past its date, and again each morning until it's done."
            SegmentedControl {
                model: ["Off", "Once", "Daily"]
                segWidth: 56
                currentIndex: overdueRow.mode
                onSelected: function(i) { win.setField("TodoOverdue", i) }
            }
        }
    }

    SettingCard {
        header: "CALENDAR"
        SettingRow {
            title: "Reminders"
            desc: "A note on the island when something on the calendar, or a to-do with a date, comes up."
            ToggleSwitch {
                checked: s.CalReminders !== false
                onToggled: function(v) { win.setField("CalReminders", v) }
            }
        }
        SettingRow {
            level: 1
            available: s.CalReminders !== false
            title: "Remind me ahead"
            desc: "For entries with a time."
            NumberStepper {
                value: s.CalRemindBefore !== undefined ? s.CalRemindBefore : 10
                from: 0; to: 120; step: 5
                format: function(v) { return v === 0 ? "As it starts" : v + " min" }
                onChanged: function(v) { win.setField("CalRemindBefore", v) }
            }
        }
        SettingRow {
            level: 1
            available: s.CalReminders !== false
            title: "Whole-day reminders at"
            desc: "For entries and to-dos with a day but no time."
            NumberStepper {
                value: s.CalDayReminderHour !== undefined ? s.CalDayReminderHour : 9
                from: -1; to: 23; step: 1
                format: function(v) { return v < 0 ? "Never" : (v < 10 ? "0" : "") + v + ":00" }
                onChanged: function(v) { win.setField("CalDayReminderHour", v) }
            }
        }
        SettingRow {
            title: "Week starts on"
            SegmentedControl {
                model: ["Monday", "Sunday"]
                segWidth: 72
                currentIndex: s.CalWeekStart || 0
                onSelected: function(i) { win.setField("CalWeekStart", i) }
            }
        }
    }

    SettingCard {
        header: "SHELF"
        SettingRow {
            title: "Dragging a file out"
            desc: moveMode ? "Moves the file to where you drop it." : "Copies the file; the original stays where it was."
            SegmentedControl {
                model: ["Copy", "Move"]
                segWidth: 70
                currentIndex: moveMode ? 1 : 0
                onSelected: function(i) { win.setField("ShelfDragMode", i === 1 ? "move" : "copy") }
            }
        }
        SettingRow {
            title: "Keep it on the Shelf afterwards"
            desc: "Off: a file you drag out leaves the Shelf."
            ToggleSwitch {
                checked: s.ShelfKeepAfterDrag || false
                onToggled: function(v) { win.setField("ShelfKeepAfterDrag", v) }
            }
        }
        SettingRow {
            title: "Keep up to"
            valueText: (s.ShelfMax || 30) + " files"
            SliderBar {
                width: 160; from: 5; to: 60; stepSize: 1
                value: s.ShelfMax || 30
                onMoved: function(v) { win.setField("ShelfMax", Math.round(v)) }
            }
        }
        SettingRow {
            title: "Clipboard history"
            desc: "The Shelf's Clipboard tab remembers your last 40 copies, in memory only (never saved). Passwords stay hidden. Off forgets them."
            ToggleSwitch {
                checked: s.ClipHistory !== false
                onToggled: function(v) { win.setField("ClipHistory", v) }
            }
        }
        SettingRow {
            level: 1
            available: s.ClipHistory !== false
            title: "Pictures too"
            desc: "Copied pictures and screenshots, up to 12 of them. Click one to copy it again, drag it out as a .png. Never one an app marks private."
            ToggleSwitch {
                checked: s.ClipImages !== false
                onToggled: function(v) { win.setField("ClipImages", v) }
            }
        }
    }
}
