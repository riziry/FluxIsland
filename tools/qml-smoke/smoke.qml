import QtQuick
import "mock"
import "qml"

// Drives the whole UI through its states against the stand-in Backend (see run.mjs): the island
// closed, open on every page, each overlay; the floating To-do and AI windows; every Settings
// section and a search; every setup step. QML errors land on stderr, where run.mjs looks for them.
Item {
    id: root
    property var app: null
    property var steps: []
    property int at: 0
    // a step that returns false waits for something (a window built across frames) and runs again
    property int tries: 0

    Component { id: mainC; Main {} }

    function say(s) { console.log("SMOKE " + s) }
    function patch(name, fields) {
        var o = Object.assign({}, Backend[name])
        for (var k in fields) o[k] = fields[k]
        Backend[name] = o
    }

    Timer {
        interval: 220
        repeat: true
        running: true
        onTriggered: {
            if (root.at >= root.steps.length) {
                stop()
                root.say("done")
                Qt.callLater(Qt.quit)
                return
            }
            if (root.steps[root.at]() === false && ++root.tries < 40)
                return
            if (root.tries >= 40) console.error("SMOKE FAIL: step " + root.at + " kept waiting")
            root.tries = 0
            root.at++
        }
    }

    Component.onCompleted: {
        app = mainC.createObject(root)
        var st = []
        var add = function(f) { st.push(f) }

        // the island: closed, then open on each page, then the overlays
        // (the morph surface for floating cards isn't a window on screen until one could need it)
        add(function() {
            if (app.cardMorph.visible) console.error("SMOKE FAIL: the morph surface is shown at start")
        })
        var pages = (Backend.islandOpen.pages || []).map(function(p) { return p.key })
        pages.forEach(function(key) {
            add(function() { say("page " + key); Backend.island = Object.assign({}, Backend.islandOpen, { currentPage: key }) })
            if (key === "todo") add(function() {
                if (!app.cardMorph.visible) console.error("SMOKE FAIL: the morph surface isn't shown on the To-do page")
            })
        })
        // the example extensions (run.mjs turns them on): their pages were visited above; built
        // with their `ext`, through `import Flux`?
        var find = function(it, test) {
            if (test(it)) return it
            var kids = it.children || []
            for (var i = 0; i < kids.length; ++i) { var r = find(kids[i], test); if (r) return r }
            return null
        }
        add(function() {
            say("extension page")
            Backend.island = Object.assign({}, Backend.islandOpen, { currentPage: "hello-page" })
        })
        add(function() {
            var p = find(app.islandWindow.contentItem, function(it) { return it.taps !== undefined && it.ext !== undefined })
            if (!p) return false
            if (!p.ext || p.ext.id !== "hello-page") console.error("SMOKE FAIL: the extension's page has no `ext` (" + p.ext + ")")
        })
        // its game on the Games page, a key in, a round over
        add(function() {
            say("extension game")
            Backend.island = Object.assign({}, Backend.islandOpen, { currentPage: "games" })
            patch("games", { activeGame: "ext:snake/classic" })
        })
        add(function() {
            var gp = find(app.islandWindow.contentItem, function(it) { return it.extGame !== undefined && it.extItem !== undefined })
            if (!gp || !gp.extItem) return false
            var g = gp.extItem
            if (!g.key({ key: Qt.Key_Right })) console.error("SMOKE FAIL: the extension game didn't take an arrow key")
            if (g.status !== "Score 0") console.error("SMOKE FAIL: the extension game's status is \"" + g.status + "\"")
            g.die()
        })
        add(function() { patch("games", { activeGame: "" }); Backend.island = Backend.islandClosed })
        // its floating window: made while it's open, gone when it closes
        add(function() {
            say("extension window")
            var x = Object.assign({}, Backend.extensions)
            x.floats = (x.floats || []).map(function(f) { return Object.assign({}, f, { open: true }) })
            Backend.extensions = x
        })
        add(function() {
            if (app.extFloats.count < 1 || !app.extFloats.objectAt(0).item) return false
        })
        add(function() {
            var x = Object.assign({}, Backend.extensions)
            x.floats = (x.floats || []).map(function(f) { return Object.assign({}, f, { open: false }) })
            Backend.extensions = x
        })
        add(function() {
            if (app.extFloats.count !== 0) console.error("SMOKE FAIL: the closed extension window is still there")
        })

        ;["launcher", "wallpapers"].forEach(function(ov) {
            add(function() { say("overlay " + ov); Backend.island = Object.assign({}, Backend.islandOpen, { overlay: ov }) })
        })
        add(function() { say("closed"); Backend.island = Backend.islandClosed })

        // the floating windows
        add(function() { say("floating To-do and AI"); patch("settings", { TodoFloat: true, AiFloat: true }) })
        add(function() { patch("settings", { TodoFloat: false, AiFloat: false }) })

        // Settings: a search first (it has to build the sections nobody opened yet), then every
        // section
        add(function() { say("settings"); patch("windows", { settingsOpen: true, settingsSection: "general" }) })
        add(function() { return app.settingsLoader.item !== null }) // (it's built across frames)
        add(function() {
            var w = app.settingsLoader.item
            var built = 0
            var walk = function(it) { if (it.sectionKey !== undefined && it.status === Loader.Ready) built++; for (var i = 0; i < it.children.length; ++i) walk(it.children[i]) }
            walk(w.contentItem)
            if (built !== 1) console.error("SMOKE FAIL: Settings opened with " + built + " sections built, not 1 (they're built when needed)")
        })
        add(function() { say("search"); app.settingsLoader.item.searchQuery = "anim" })
        // a word only a row's description has: the section shows, and the row is marked
        add(function() { app.settingsLoader.item.searchQuery = "accident" })
        add(function() {
            var w = app.settingsLoader.item
            // (the sections a search needs are built across frames)
            if (!w.sectionShown("mouse")) return false
            var marked = 0
            var walk = function(it) { if (it.hit === true && it.visible) marked++; for (var i = 0; i < it.children.length; ++i) walk(it.children[i]) }
            walk(w.contentItem)
            if (marked !== 1) console.error("SMOKE FAIL: searching \"accident\" marks " + marked + " rows, not 1")
        })
        add(function() { app.settingsLoader.item.searchQuery = "zzzz-nothing" })
        add(function() {
            var w = app.settingsLoader.item
            var nothing = false
            var walk = function(it) { if (it.visible && typeof it.text === "string" && it.text.indexOf("Nothing matches") === 0) nothing = true; for (var i = 0; i < it.children.length; ++i) walk(it.children[i]) }
            walk(w.contentItem)
            if (!nothing) console.error("SMOKE FAIL: a search that finds nothing doesn't say so")
        })
        add(function() { app.settingsLoader.item.searchQuery = "" })
        var secs = ["general", "look", "size", "visibility", "mouse", "motion", "events", "pages", "media",
                    "tools", "ai", "launcher", "extensions", "shortcuts", "advanced", "about"]
        secs.forEach(function(key) {
            add(function() {
                var w = app.settingsLoader.item
                if (!w) { console.error("SMOKE FAIL: the Settings window wasn't built"); return }
                say("section " + key)
                w.currentSection = key
            })
        })
        add(function() { patch("windows", { settingsOpen: false }) })
        // let go (as two minutes after closing does); then a search asked for while there's no
        // window (`--ipc settings-search`) must survive until it's built
        add(function() { say("settings let go"); app.settingsLoader.wanted = false })
        add(function() {
            if (app.settingsLoader.item !== null) console.error("SMOKE FAIL: the closed Settings window wasn't let go")
            patch("windows", { settingsOpen: true, settingsSection: "general" })
            Backend.settingsSearchRequested("lyrics")
        })
        add(function() { return app.settingsLoader.item !== null })
        add(function() {
            var q = app.settingsLoader.item.searchQuery
            if (q !== "lyrics") console.error("SMOKE FAIL: a search asked for before Settings was built was lost (\"" + q + "\")")
        })
        add(function() { app.settingsLoader.item.searchQuery = ""; patch("windows", { settingsOpen: false }) })

        // the setup wizard: every step
        add(function() { say("wizard"); patch("windows", { wizardOpen: true, wizardStep: 0 }) })
        for (var i = 1; i <= 7; ++i) {
            (function(i) { add(function() { say("step " + i); patch("windows", { wizardStep: i }) }) })(i)
        }
        add(function() { patch("windows", { installing: true, wizardStep: 1 }) })
        add(function() { patch("windows", { installing: false, installError: "Access is denied. (os error 5)" }) })
        add(function() { patch("windows", { wizardOpen: false }) })
        steps = st
    }
}
