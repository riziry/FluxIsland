import QtQuick
import QtQuick.Layouts

// All of an extension's settings (from its extension.json), a card per group: the page Settings
// builds for an extension without a settings page of its own. In an extension's own settings page
// (`prefs`): `SettingsForm {}` (import Flux) puts them all in, `SettingsForm { keys: ["speed"] }`
// only those. docs/extensions/settings.md
ColumnLayout {
    id: form
    // the extension (empty: the SettingsPage this is in)
    property string extId: ""
    // only these settings (empty: all of them)
    property var keys: []

    readonly property string theId: extId !== "" ? extId : hostId()
    function hostId() {
        for (var p = parent; p; p = p.parent)
            if (p.fluxExtId !== undefined && p.fluxExtId !== "") return p.fluxExtId
        return ""
    }
    readonly property var entry: {
        var l = (Backend.extensions || ({})).list || []
        for (var i = 0; i < l.length; ++i) if (l[i].id === theId) return l[i]
        return null
    }
    // [{ title, desc, rows }]: the settings before the first group title, then each group's
    readonly property var groups: {
        var rows = entry ? (entry.settings || []) : []
        var out = []
        var cur = { title: "", desc: "", rows: [] }
        for (var i = 0; i < rows.length; ++i) {
            var r = rows[i]
            if (r.kind === "group") {
                if (cur.rows.length) out.push(cur)
                cur = { title: r.label || "", desc: r.desc || "", rows: [] }
            } else if (!keys || keys.length === 0 || keys.indexOf(r.key) >= 0) {
                cur.rows.push(r)
            }
        }
        if (cur.rows.length) out.push(cur)
        return out
    }
    readonly property int count: {
        var n = 0
        for (var i = 0; i < groups.length; ++i) n += groups[i].rows.length
        return n
    }

    Layout.fillWidth: true
    spacing: 18

    Repeater {
        model: form.groups.length
        delegate: SettingCard {
            id: card
            required property int index
            readonly property var g: form.groups[index] || ({ title: "", desc: "", rows: [] })
            header: (g.title || "").toUpperCase()
            desc: g.desc || ""
            Repeater {
                model: card.g.rows.length
                delegate: ExtSettingField {
                    required property int index
                    extId: form.theId
                    key: (card.g.rows[index] || ({})).key || ""
                    row: card.g.rows[index] || null
                }
            }
        }
    }
}
