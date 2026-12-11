import QtQuick
import Flux

// Habits' own settings page (extension.json "prefs"): its declared settings laid out its own way
// (SettingField rows, made for it), and a History card of its own that counts what's kept and
// can forget it. docs/extensions/settings.md
SettingsPage {
    id: prefs
    readonly property var done: ext ? ext.store.get("done", ({})) : ({})
    readonly property int days: Object.keys(done).length
    readonly property int ticks: {
        var n = 0
        for (var k in done) n += (done[k] || []).length
        return n
    }
    property bool confirming: false

    SettingsGroup {
        title: "Habits"
        desc: "Each is a row on the page: tap it to tick today."
        SettingField { key: "habits" }
        SettingField { key: "goal" }
    }

    SettingsGroup {
        title: "Look"
        SettingField { key: "color" }
        SettingField { key: "week_start" }
        SettingField { key: "streaks" }
        SettingField { key: "streak_style"; level: 1 }
    }

    SettingsGroup {
        title: "History"
        SettingRow {
            title: prefs.ticks === 0 ? "Nothing ticked yet"
                 : prefs.ticks + (prefs.ticks === 1 ? " tick on " : " ticks on ") + prefs.days + (prefs.days === 1 ? " day" : " days")
            desc: "Kept for ten weeks, in the extension's own data."
            Button {
                text: "Start over"
                glyph: "trash"
                danger: true
                enabled: prefs.ticks > 0
                onClicked: prefs.confirming = true
            }
        }
        SettingRow {
            visible: prefs.confirming
            level: 1
            title: "Forget every tick?"
            desc: "Your habits stay; only what you ticked goes."
            Button {
                text: "Cancel"
                onClicked: prefs.confirming = false
            }
            Button {
                text: "Forget"
                danger: true
                onClicked: {
                    prefs.confirming = false
                    prefs.ext.store.remove("done")
                }
            }
        }
    }
}
