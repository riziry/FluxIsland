import QtQuick
import QtQuick.Layouts
import "../components"

// Settings → About. `win` is the Settings window (its settings slice `s`, `setField`, …).
ColumnLayout {
    id: aboutSec
    required property var win
    readonly property string sectionKey: "about"
    readonly property var s: win.s
    readonly property var upd: win.upd
    readonly property bool hasRepo: (s.repo || "").length > 0
    // this version's notes from the changelog (the windows slice has them while Settings is open)
    readonly property var notes: (Backend.windows || {}).whatsNew || null
    readonly property var noteBlocks: notes ? (notes.blocks || []) : []
    property bool notesOpen: false
    // the first few blocks until "Show all"
    readonly property int notesPeek: 6
    // open, or matching a search (the Settings window's SectionSlot shows it by this)
    readonly property bool shown: win.showSec("about", "about version update updates new release github source issue bug report what's new whats new changelog changes")
    visible: shown
    Layout.fillWidth: true
    spacing: 14

    SettingsHeader {
        title: "About"
        subtitle: Backend.appName + " for Windows, version " + (s.version || "") + "."
    }

    SettingCard {
        header: "UPDATES"
        SettingRow {
            title: "Version " + (s.version || "")
            desc: {
                var st = upd.state || "idle"
                if (st === "checking") return "Looking for a newer version…"
                if (st === "upToDate") return "You have the latest version."
                if (st === "available") return "Version " + (upd.latestVersion || "") + " is out."
                if (st === "downloading") return "Downloading… " + (upd.progress || 0) + "%"
                if (st === "installing") return "Installing; the island will restart…"
                if (st === "error") return upd.error || "Couldn't check for updates."
                if (!hasRepo) return "This build has no update source, so it never looks for updates."
                return "Updates come from GitHub."
            }
            descError: (upd.state || "") === "error"

            PillButton {
                visible: (upd.state || "idle") === "available" && (upd.hasAsset || false)
                primary: true
                glyph: "download"
                text: "Update to " + (upd.latestVersion || "")
                onClicked: Backend.dispatch("updater:install")
            }
            PillButton {
                visible: hasRepo && ["idle", "upToDate", "error"].indexOf(upd.state || "idle") >= 0
                glyph: "refresh"
                text: (upd.state === "upToDate") ? "Check again" : "Check now"
                onClicked: Backend.dispatch("updater:check")
            }
        }
        SettingRow {
            visible: hasRepo
            title: "Look for updates at start"
            ToggleSwitch {
                checked: s.AutoCheckUpdates !== false
                onToggled: function(v) { win.setField("AutoCheckUpdates", v) }
            }
        }
        SettingRow {
            title: "Tell me what's new after an update"
            desc: "A note on the island that opens the list below."
            ToggleSwitch {
                checked: s.WhatsNew !== false
                onToggled: function(v) { win.setField("WhatsNew", v) }
            }
        }
    }

    SettingCard {
        visible: aboutSec.noteBlocks.length > 0
        header: "WHAT'S NEW IN " + ((aboutSec.notes && aboutSec.notes.version) || s.version || "")

        Item {
            Layout.fillWidth: true
            implicitHeight: notesCol.implicitHeight + 24
            ColumnLayout {
                id: notesCol
                x: 14
                y: 12
                width: parent.width - 28
                spacing: 10
                Text {
                    visible: !!(aboutSec.notes && aboutSec.notes.date)
                    text: "Released " + ((aboutSec.notes && aboutSec.notes.date) || "")
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 11
                    color: Backend.theme.text3 || "#66f5f5f7"
                }
                MarkdownBlocks {
                    Layout.fillWidth: true
                    width: notesCol.width
                    linkAction: "settings:openUrl"
                    blocks: aboutSec.notesOpen ? aboutSec.noteBlocks : aboutSec.noteBlocks.slice(0, aboutSec.notesPeek)
                }
                RowLayout {
                    spacing: 8
                    PillButton {
                        visible: aboutSec.noteBlocks.length > aboutSec.notesPeek
                        glyph: aboutSec.notesOpen ? "chevron-up" : "chevron-down"
                        text: aboutSec.notesOpen ? "Show less" : "Show all"
                        onClicked: aboutSec.notesOpen = !aboutSec.notesOpen
                    }
                    PillButton {
                        visible: hasRepo
                        glyph: "globe"
                        text: "Every version"
                        onClicked: Backend.dispatch("settings:openUrl", "https://github.com/" + s.repo + "/blob/main/CHANGELOG.md")
                    }
                }
            }
        }
    }

    SettingCard {
        visible: hasRepo
        header: "LINKS"
        SettingRow {
            title: "Source code"
            desc: "github.com/" + (s.repo || "")
            PillButton {
                glyph: "globe"
                text: "Open"
                onClicked: Backend.dispatch("settings:openUrl", "https://github.com/" + s.repo)
            }
        }
        SettingRow {
            title: "Report a problem"
            desc: "Tell what happened; error.log in the data folder (Advanced) helps."
            PillButton {
                glyph: "globe"
                text: "Open issues"
                onClicked: Backend.dispatch("settings:openUrl", "https://github.com/" + s.repo + "/issues")
            }
        }
    }
}
