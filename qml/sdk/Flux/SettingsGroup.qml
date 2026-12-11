import QtQuick
import "../../components"

// A card of settings with a title (and a line under it): what Settings itself uses.
//   SettingsGroup { title: "Game"; desc: "How it plays"; SettingField { key: "speed" } }
SettingCard {
    property string title: ""
    header: title.toUpperCase()
}
