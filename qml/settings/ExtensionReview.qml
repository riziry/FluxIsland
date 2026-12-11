import QtQuick
import QtQuick.Layouts
import "../components"

// Before an extension from GitHub is installed, or an update that can do more than the copy you
// have: who made it and where it comes from, what a read of its files found it can do
// (ExtensionAccess.qml), its files to read yourself, then Don't install / Trust and install.
// Nothing is in the extensions folder until you answer (src/extensions/install.rs). Built by file
// from ExtensionsSection.qml while the Extensions slice has a `review`; `host` is the section,
// `r` the review.
ColumnLayout {
    id: rv
    property var host: null
    property var r: ({})

    readonly property bool update: r.update === true
    readonly property string level: r.level || "low"
    readonly property var items: r.items || []
    readonly property int newCount: items.filter(function(f) { return f.new === true }).length
    readonly property string oldVersion: r.oldVersion || ""
    // turn it on once it's in (a new one)
    property bool turnOn: true

    Layout.fillWidth: true
    spacing: 14

    function tint(level) {
        if (level === "high") return Backend.theme.red || "#ff453a"
        if (level === "medium") return Backend.theme.orange || "#ff9f0a"
        return Backend.theme.green || "#30d158"
    }
    function soft(level) {
        if (level === "high") return Backend.theme.redSoft || "#33ff453a"
        if (level === "medium") return Backend.theme.orangeSoft || "#33ff9f0a"
        return Backend.theme.greenSoft || "#3330d158"
    }

    // ---- back (= don't install) ----
    RowLayout {
        spacing: 2
        IconButton {
            size: 28
            iconSize: 11
            glyph: "chevron-left"
            tooltipText: rv.update ? "Keep the copy you have (Esc)" : "Don't install it (Esc)"
            onClicked: rv.host.goBack()
        }
        Text {
            text: "Extensions"
            color: Backend.theme.text2 || "#99f5f5f7"
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 12
        }
        Text {
            text: "  /  " + (rv.update ? "Before you update" : "Before you install")
            color: Backend.theme.text3 || "#66f5f5f7"
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 12
        }
    }

    // ---- who it is, from where ----
    SettingCard {
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 6
            Layout.topMargin: 6
            Layout.bottomMargin: 6
            spacing: 14
            ExtensionIcon {
                Layout.alignment: Qt.AlignTop
                e: rv.r
                size: 56
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    // (as wide as they need, cut with an … when the card is short of room)
                    Text {
                        Layout.fillWidth: true
                        Layout.maximumWidth: Math.ceil(implicitWidth) + 1
                        text: rv.r.name || rv.r.id || ""
                        elide: Text.ElideRight
                        color: Backend.theme.text || "#f5f5f7"
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 19
                        font.weight: Font.DemiBold
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.maximumWidth: Math.ceil(implicitWidth) + 1
                        elide: Text.ElideRight
                        visible: text !== ""
                        text: rv.update && rv.oldVersion !== ""
                            ? rv.oldVersion + "  →  " + (rv.r.version || "")
                            : (rv.r.version || "")
                        color: Backend.theme.text3 || "#66f5f5f7"
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 12
                    }
                    Item { Layout.fillWidth: true }
                }
                Text {
                    Layout.fillWidth: true
                    text: {
                        var parts = []
                        if (rv.r.author) parts.push("by " + rv.r.author)
                        var from = "from " + (rv.r.source || "GitHub")
                        if (rv.r.from === "branch" && rv.r.commit) from += " at " + rv.r.commit
                        else if (rv.r.from === "release") from += ", its latest release"
                        parts.push(from)
                        return parts.join(" · ")
                    }
                    color: Backend.theme.text2 || "#99f5f5f7"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }
                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    visible: (rv.r.description || "") !== ""
                    text: rv.r.description || ""
                    color: Backend.theme.text || "#f5f5f7"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 12
                    lineHeight: 1.12
                    wrapMode: Text.WordWrap
                }
                ExtensionBadges {
                    Layout.topMargin: 4
                    e: rv.r
                }
            }
        }
    }

    // ---- what it comes to ----
    SettingCard {
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            Layout.topMargin: 8
            Layout.bottomMargin: 8
            spacing: 12
            Rectangle {
                Layout.alignment: Qt.AlignTop
                implicitWidth: 36
                implicitHeight: 36
                radius: 11
                color: rv.soft(rv.level)
                FluentIcon {
                    anchors.centerIn: parent
                    glyph: rv.level === "low" ? "check" : "shield"
                    iconSize: 16
                    iconColor: rv.tint(rv.level)
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Text {
                    id: verdict
                    Layout.fillWidth: true
                    text: rv.update && rv.newCount > 0
                        ? "This version can do more than yours"
                        : rv.level === "high" ? "It can reach well beyond the island"
                        : rv.level === "medium" ? "It reaches outside the island"
                        : "Nothing beyond the island found"
                    color: Backend.theme.text || "#f5f5f7"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    wrapMode: Text.WordWrap
                }
                Text {
                    Layout.fillWidth: true
                    text: rv.update && rv.newCount > 0
                        ? "Marked New below: what the " + (rv.oldVersion || "copy") + " you have couldn't do. Your copy stays as it is unless you update."
                        : rv.level === "high"
                        ? "Install it only if you trust who made it. Not sure? Read its files first, or ask its author why it needs this."
                        : rv.level === "medium"
                        ? "It uses what's listed below beyond the island's own things. If that fits what it says it does, install it."
                        : "From what its files show, it stays inside the island: it adds what's below and keeps its own data."
                    color: Backend.theme.text2 || "#99f5f5f7"
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 12
                    lineHeight: 1.12
                    wrapMode: Text.WordWrap
                }
            }
        }
    }

    // ---- what it can do ----
    SettingCard {
        header: "WHAT IT CAN DO"
        desc: "Read from its extension.json and its " + (rv.r.read || 0) + " code file" + (rv.r.read === 1 ? "" : "s")
            + " (" + (rv.r.lines || 0) + " lines). The most serious first."
        ExtensionAccess {
            Layout.fillWidth: true
            items: rv.items
            markNew: rv.update
        }
    }

    // ---- read it yourself ----
    SettingCard {
        header: "READ IT YOURSELF"
        SettingRow {
            title: "A quick read, not a sandbox"
            desc: "An extension runs as part of the island and can do what the island can, and code can hide what it does. "
                + (rv.r.from === "folder"
                   ? "It's copied but not installed: open the copy to read it (that copy is what goes in, whatever happens to the folder later)."
                   : "It's downloaded but not installed: open its files to read them, or see them on GitHub.")
        }
        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Layout.bottomMargin: 4
            spacing: 6
            PillButton {
                text: "Open its files"
                glyph: "folder"
                pillHeight: 28
                fontSize: 11
                hPad: 11
                onClicked: Backend.dispatch("extensions:reviewFolder")
            }
            PillButton {
                visible: (rv.r.web || "") !== ""
                text: "On GitHub"
                glyph: "globe"
                pillHeight: 28
                fontSize: 11
                hPad: 11
                onClicked: Backend.dispatch("settings:openUrl", rv.r.web)
            }
        }
    }

    // ---- the answer ----
    SettingCard {
        SettingRow {
            visible: !rv.update
            title: "Turn it on once it's installed"
            desc: "Off: it waits in the list until you turn it on."
            ToggleSwitch {
                checked: rv.turnOn
                onToggled: function(v) { rv.turnOn = v }
            }
        }
        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            Layout.topMargin: 4
            text: rv.update ? "Trusting it updates it in place: what it keeps and its settings stay."
                            : "Trusting it puts it in your extensions folder. You can remove it any time."
            color: Backend.theme.text3 || "#66f5f5f7"
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 11
            wrapMode: Text.WordWrap
        }
        // (right-aligned, and wrapping to a second line in a narrow window)
        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            Layout.bottomMargin: 8
            layoutDirection: Qt.RightToLeft
            spacing: 8
            PillButton {
                text: rv.update ? "Trust and update" : "Trust and install"
                glyph: "check"
                primary: true
                busy: rv.host !== null && rv.host.installing
                enabled: !(rv.host !== null && rv.host.installing)
                onClicked: Backend.dispatch("extensions:trust", { on: rv.turnOn })
            }
            PillButton {
                text: rv.update ? "Keep " + (rv.oldVersion || "mine") : "Don't install"
                onClicked: Backend.dispatch("extensions:discard")
            }
        }
    }
}
