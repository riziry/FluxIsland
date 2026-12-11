import QtQuick
import QtQuick.Layouts

// The root of an extension's own settings page (its manifest's `prefs`), shown in Settings →
// Extensions → it, on its Settings tab. The island hands it `ext` (docs/extensions/api.md) and
// its width; it grows as tall as its contents. Put `SettingsGroup`s in it, with `SettingField`s
// (a declared setting's row, made for you), `SettingRow`s with any control, or anything else.
// docs/extensions/settings.md
ColumnLayout {
    property var ext: null
    // (how a SettingField or SettingsForm inside knows whose settings it shows)
    readonly property string fluxExtId: ext ? ext.id : ""
    spacing: 18
}
