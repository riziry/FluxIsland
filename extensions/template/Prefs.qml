import QtQuick
import Flux

// Your extension's settings page (extension.json "prefs"): Settings → Extensions → your extension
// → Settings. Without this file Settings builds the page from extension.json's "settings" by
// itself; with it, the page is yours.
//   SettingField { key: "…" }   a setting from extension.json, its row made for you (kept in the
//                               config file, and in ext.settings)
//   SettingRow { … }            a row of your own: anything goes on its right
//   ext.setSetting(key, value)  changes a setting from your own controls
// docs/extensions/settings.md
SettingsPage {
    id: prefs

    SettingsGroup {
        title: "Page"
        SettingField { key: "greeting" }
    }

    SettingsGroup {
        title: "Reflex"
        desc: "The game on the Games page."
        SettingField { key: "seconds" }
    }

    SettingsGroup {
        title: "Try it"
        SettingRow {
            title: "Its page, window and game"
            desc: "A row of this page's own, with buttons."
            Button {
                text: "Page"
                glyph: "layers"
                onClicked: prefs.ext.openPage()
            }
            Button {
                text: "Window"
                glyph: "popout"
                onClicked: prefs.ext.openFloat()
            }
            Button {
                text: "Game"
                glyph: "target"
                onClicked: prefs.ext.openGame("reflex")
            }
        }
    }
}
