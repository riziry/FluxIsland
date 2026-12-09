import QtQuick

// The `ext` object an extension's QML gets (its API, see docs/extensions.md): who it is, its folder,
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
    // its settings (Settings → Extensions, or `plugin { <id> { key = value } }`), each as its type
    readonly property var settings: info.settings || ({})
    // what it keeps between runs, as a plain object (read it; change it with `store.set`)
    readonly property var data: info.store || ({})

    readonly property QtObject store: QtObject {
        function get(key, fallback) {
            var d = ctx.info.store || ({})
            return d[key] !== undefined ? d[key] : fallback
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
}
