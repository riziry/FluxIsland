pragma Singleton
import QtQuick

// The island's colors and type, for extensions: the palette the island uses right now (it follows
// the theme, a wallpaper-seeded palette and the config file's `theme { … }`).
QtObject {
    readonly property var t: Backend.theme || ({})

    // words: main, secondary, faint
    readonly property color text: t.text || "#f5f5f7"
    readonly property color text2: t.text2 || "#a0f5f5f7"
    readonly property color text3: t.text3 || "#66f5f5f7"
    readonly property color accent: t.accent || "#0a84ff"
    readonly property color accentSoft: t.accentSoft || "#2e0a84ff"
    readonly property color onAccent: t.onAccent || "#ffffff"
    readonly property color red: t.red || "#ff453a"
    readonly property color redSoft: t.redSoft || "#2eff453a"
    readonly property color orange: t.orange || "#ff9f0a"
    readonly property color orangeSoft: t.orangeSoft || "#33ff9f0a"
    readonly property color green: t.green || "#30d158"
    readonly property color greenSoft: t.greenSoft || "#2e30d158"
    readonly property color yellow: t.yellow || "#ffd60a"
    // surfaces: a card on the island, a raised one, under the pointer, a hairline between things
    readonly property color surface: t.surface || "#121214"
    readonly property color raised: t.raised || "#17171b"
    readonly property color hover: t.hover || "#1fffffff"
    readonly property color hairline: t.hairline || "#18ffffff"

    readonly property string font: t.fontFamily || "Segoe UI"
    readonly property string monoFont: t.monoFontFamily || "Consolas"
}
