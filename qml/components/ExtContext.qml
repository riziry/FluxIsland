import QtQuick

// The `ext` object an extension's QML gets (its API, see docs/extensions/api.md): who it is, its folder,
// its settings, what it keeps, and what it can ask the island to do. Each host (the extension's
// page slot, its floating window, the Games page for its games) makes one; they all read the same
// state from Rust (the Extensions slice), so they agree. Everything it asks for is an
// `ext:<id>:<verb>` action.
QtObject {
    id: ctx
    property string extId: ""
    // its page / window / game is the one being looked at
    property bool onScreen: false

    readonly property var info: ((Backend.extensions || ({})).ext || ({}))[extId] || ({})
    readonly property string id: extId
    readonly property string name: info.name || extId
    readonly property string version: info.version || ""
    // its folder, as a URL (`ext.url("logo.png")` for a file in it)
    readonly property string dir: info.dir || ""
    // Plain JavaScript values: what comes from the island arrives as Qt's own list and map types
    // (a list there has .length and [i], but Array.isArray says no); an extension gets real arrays
    // and objects.
    function plain(v) {
        if (v === undefined || v === null) return v
        try { return JSON.parse(JSON.stringify(v)) } catch (e) { return v }
    }
    // its settings (Settings → Extensions, or `plugin { <id> { key = value } }`), each as its type
    readonly property var settings: plain(info.settings) || ({})
    // changes one of them (declared in its extension.json), as its row in Settings would
    function setSetting(key, value) {
        Backend.dispatch("ext:" + extId + ":setting", { key: key, value: value === undefined ? null : value })
    }
    // its page in Settings → Extensions, on its settings (a gear button on its page, say)
    function openSettings() { Backend.dispatch("ext:" + extId + ":openSettings") }
    // what it keeps between runs, as a plain object (read it; change it with `store.set`)
    readonly property var data: info.store || ({})

    // Its helper program (docs/extensions/helpers.md): the state it publishes, the
    // messages it sends (`onMessage: function(name, data) {…}` on `ext` via Connections), and
    // `send(name, data)` to it. They come by a channel of their own, not the Extensions slice: one
    // helper's updates wake only its own extension's QML.
    property var state: ({})
    signal message(string name, var data)
    function send(name, data) {
        Backend.dispatch("ext:" + extId + ":send", { name: name || "", data: data === undefined ? null : data })
    }
    onExtIdChanged: state = extId !== "" && Backend.extState ? Backend.extState(extId) : ({})
    Component.onCompleted: state = extId !== "" && Backend.extState ? Backend.extState(extId) : ({})
    readonly property var helperLink: Connections {
        target: Backend
        ignoreUnknownSignals: true
        function onExtStateChanged(id) { if (id === ctx.extId) ctx.state = Backend.extState(id) }
        function onExtMessage(id, name, data) { if (id === ctx.extId) ctx.message(name, data) }
    }

    readonly property QtObject store: QtObject {
        function get(key, fallback) {
            var d = ctx.info.store || ({})
            return d[key] !== undefined ? ctx.plain(d[key]) : fallback
        }
        // (null removes it)
        function set(key, value) { Backend.dispatch("ext:" + ctx.extId + ":store", { key: key, value: value }) }
        function remove(key) { set(key, null) }
    }

    function url(rel) { return dir + "/" + rel }
    function openPage() { Backend.dispatch("ext:" + extId + ":openPage") }
    function openFloat() { Backend.dispatch("ext:" + extId + ":float", true) }
    function closeFloat() { Backend.dispatch("ext:" + extId + ":float", false) }
    // one of its games (by the id its manifest gives it), on the Games page
    function openGame(game) { Backend.dispatch("ext:" + extId + ":game", game || "") }
    // a note on the island: { title, subtitle, glyph }
    function toast(t) { Backend.dispatch("ext:" + extId + ":toast", t || ({})) }
    // kept on the Notifications page (and shown on the island like an app's)
    function notify(title, body) { Backend.dispatch("ext:" + extId + ":notify", { title: title || "", body: body || "" }) }
    // one of your commands (the config file's `commands`)
    function run(command) { Backend.dispatch("ext:" + extId + ":run", command || "") }

    // Debugging (docs/extensions/debugging.md). Debug mode is on (`extensions:debug`): show extra
    // things while you write it, if you like.
    readonly property bool debug: (Backend.extensions || ({})).debug === true
    // A line in its log (Settings → Extensions → its row → Log), like console.log: any number of
    // values, objects as JSON. console.log lands there too, with the file and line.
    function log() { ctx.addLog("log", arguments) }
    function warn() { ctx.addLog("warning", arguments) }
    function error() { ctx.addLog("error", arguments) }
    function addLog(level, args) {
        var parts = []
        for (var i = 0; i < args.length; ++i) {
            var v = args[i]
            if (v !== null && typeof v === "object") {
                try { v = JSON.stringify(v) } catch (e) { v = String(v) }
            }
            parts.push(String(v))
        }
        if (Backend.extLogAdd) Backend.extLogAdd(extId, level, parts.join(" "))
    }
}
