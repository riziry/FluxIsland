import QtQuick
import QtQuick.Layouts

// One of an extension's settings (declared in its extension.json) as a row, with the control its
// kind takes: a switch, a stepper or a slider, segments or a menu, a text box, a color, a folder or
// a file, a list. A change goes to the island, the config file and the extension (`ext.settings`).
// Settings builds these for an extension's page; in its own settings page (manifest `prefs`):
// `SettingField { key: "speed" }` (import Flux), the extension found by itself.
// docs/extensions/settings.md
SettingRow {
    id: f
    property string key: ""
    // the extension (empty: the SettingsPage this is in)
    property string extId: ""
    // its row of the Extensions slice (found by itself when not given)
    property var row: null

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
    readonly property var rows: entry ? (entry.settings || []) : []
    readonly property var st: {
        if (row && row.key === key) return row
        for (var i = 0; i < rows.length; ++i) if (rows[i].key === key && rows[i].kind !== "group") return rows[i]
        return null
    }
    readonly property bool known: st !== null
    readonly property string kind: known ? st.kind : ""
    readonly property var value: known ? st.value : undefined

    // `show_if`: shown while another setting is (or isn't) a value
    readonly property bool ruleSaysShow: {
        var r = known ? st.showIf : null
        if (!r) return true
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i].key !== r.key) continue
            return (String(rows[i].value) === String(r.value)) === (r.equal !== false)
        }
        return true
    }
    visible: ruleSaysShow

    // a value as plain JS (a list from the island is Qt's own list type: .length and [i])
    function plainOf(v) {
        if (v === null || v === undefined || typeof v !== "object" || typeof v.length !== "number") return v
        var out = []
        for (var i = 0; i < v.length; ++i) out.push(v[i])
        return out
    }
    readonly property bool changed: known && JSON.stringify(plainOf(st.value)) !== JSON.stringify(plainOf(st["default"]))
    function put(v) { Backend.dispatch("extensions:setting", { id: theId, key: key, value: v }) }

    // a number as it's shown: its step's decimals, and its unit
    function shown(v) {
        if (typeof v !== "number") return ""
        var step = known && st.step ? st.step : (kind === "int" ? 1 : 0.01)
        var dec = 0
        var s = String(step)
        if (s.indexOf(".") >= 0) dec = Math.min(4, s.length - s.indexOf(".") - 1)
        var t = kind === "int" ? String(Math.round(v)) : v.toFixed(dec)
        var u = known ? (st.unit || "") : ""
        if (u === "") return t
        return t + (u === "%" || u.charAt(0) === "/" ? "" : " ") + u
    }

    title: known ? (st.label || key) : key
    desc: known ? (st.desc || "") : "extension.json has no setting called \"" + key + "\""
    descError: !known
    // a slider's value, beside it
    valueText: kind !== "" && (kind === "int" || kind === "number") && st.style === "slider" ? shown(slideValue) : ""

    // the slider's value while it's dragged (the setting changes when it's let go)
    property real slideValue: typeof value === "number" ? value : 0
    onValueChanged: if (typeof value === "number") slideValue = value

    // the control built for it (null: its kind has none)
    readonly property Item editor: ctl.item
    Loader {
        id: ctl
        sourceComponent: {
            switch (f.kind) {
            case "bool": return boolC
            case "int": return f.st.style === "slider" ? sliderC : stepperC
            case "number": return f.st.style === "slider" ? sliderC : numberC
            case "choice": return f.segmented ? segC : menuC
            case "text": return textC
            case "color": return colorC
            case "folder":
            case "file": return pathC
            case "list": return listC
            }
            return null
        }
    }
    // back to its default (its room kept, so the controls line up)
    IconButton {
        visible: f.known
        opacity: f.changed ? 1 : 0
        enabled: f.changed
        size: 26
        iconSize: 11
        glyph: "undo"
        tooltipText: "Back to its default"
        onClicked: f.put(f.plainOf(f.st["default"]))
    }

    // choice: segments for a few short ones (or `style: segments`), a menu otherwise
    readonly property var choices: known ? (st.choices || []) : []
    readonly property bool segmented: {
        if (!known) return false
        if (st.style === "segments") return true
        if (st.style === "menu") return false
        if (choices.length > 4) return false
        for (var i = 0; i < choices.length; ++i) if ((choices[i].label || "").length > 11) return false
        return true
    }

    Component {
        id: boolC
        ToggleSwitch {
            checked: f.value === true
            onToggled: function(v) { f.put(v) }
        }
    }
    Component {
        id: stepperC
        NumberStepper {
            value: typeof f.value === "number" ? f.value : 0
            from: f.st.min !== undefined && f.st.min !== null ? f.st.min : -1000000
            to: f.st.max !== undefined && f.st.max !== null ? f.st.max : 1000000
            step: f.st.step ? Math.max(1, Math.round(f.st.step)) : 1
            format: function(v) { return f.shown(v) }
            onChanged: function(v) { f.put(v) }
        }
    }
    Component {
        id: sliderC
        SliderBar {
            width: 170
            height: 22
            from: f.st.min
            to: f.st.max
            stepSize: f.st.step ? f.st.step : (f.kind === "int" ? 1 : 0)
            value: f.slideValue
            onMoved: function(v) { f.slideValue = f.kind === "int" ? Math.round(v) : v }
            onCommitted: function(v) { f.put(f.kind === "int" ? Math.round(v) : v) }
        }
    }
    Component {
        id: numberC
        SettingInput {
            id: numBox
            width: 96
            mono: true
            value: typeof f.value === "number" ? String(f.value) : ""
            placeholder: f.st.placeholder || ""
            onCommitted: function(t) {
                var n = parseFloat(t)
                if (isFinite(n)) f.put(n)
                else numBox.reset()
            }
        }
    }
    Component {
        id: segC
        SegmentedControl {
            model: f.choices.map(function(c) { return c.label })
            segWidth: {
                var w = 0
                for (var i = 0; i < f.choices.length; ++i) w = Math.max(w, (f.choices[i].label || "").length)
                return Math.max(56, Math.min(110, w * 7 + 22))
            }
            currentIndex: {
                for (var i = 0; i < f.choices.length; ++i) if (f.choices[i].value === f.value) return i
                return 0
            }
            onSelected: function(i) { f.put(f.choices[i].value) }
        }
    }
    Component {
        id: menuC
        ChoiceMenu {
            model: f.choices
            currentValue: typeof f.value === "string" ? f.value : ""
            onSelected: function(v) { f.put(v) }
        }
    }
    Component {
        id: textC
        SettingInput {
            value: typeof f.value === "string" ? f.value : ""
            placeholder: f.st.placeholder || ""
            onCommitted: function(t) { f.put(t) }
        }
    }
    Component {
        id: colorC
        ColorField {
            value: typeof f.value === "string" ? f.value : ""
            allowNone: (f.st["default"] || "") === ""
            onPicked: function(c) { f.put(c) }
        }
    }
    Component {
        id: pathC
        Row {
            spacing: 6
            SettingInput {
                width: 200
                mono: true
                value: typeof f.value === "string" ? f.value : ""
                placeholder: f.st.placeholder || (f.kind === "folder" ? "a folder" : "a file")
                onCommitted: function(t) { f.put(t.trim()) }
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                size: 30
                iconSize: 12
                glyph: f.kind === "folder" ? "folder" : "file"
                tooltipText: f.kind === "folder" ? "Pick a folder" : "Pick a file"
                onClicked: Backend.dispatch("extensions:pick", { id: f.theId, key: f.key })
            }
        }
    }
    Component {
        id: listC
        ListField {
            value: f.value
            placeholder: f.st.placeholder || "Add… (Enter)"
            onChanged: function(l) { f.put(l) }
        }
    }
}
