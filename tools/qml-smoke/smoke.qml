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
        // one whose page can't be built (run.mjs makes it): a card says why, the folder left out
        add(function() {
            say("extension error card")
            Backend.island = Object.assign({}, Backend.islandOpen, { currentPage: "broken-page" })
        })
        add(function() {
            var card = find(app.islandWindow.contentItem, function(it) { return it.failed === true && it.why !== undefined && it.extId === "broken-page" })
            if (!card) return false
            if (card.why.indexOf("colour") < 0) console.error("SMOKE FAIL: the error card doesn't say what's wrong (\"" + card.why + "\")")
            if (card.why.indexOf("file:") >= 0) console.error("SMOKE FAIL: the error card shows the folder (\"" + card.why + "\")")
        })
        // debug mode: a reload button on an extension's page (none without it)
        add(function() {
            say("extension debug mode")
            Backend.island = Object.assign({}, Backend.islandOpen, { currentPage: "my-extension" })
            patch("extensions", { debug: true })
        })
        add(function() {
            var ov = find(app.islandWindow.contentItem, function(it) { return it.chipShown !== undefined && it.extId === "my-extension" })
            if (!ov) return false
            if (!ov.debug || ov.failed) console.error("SMOKE FAIL: debug mode's reload button isn't on the template's page")
            patch("extensions", { debug: false })
        })
        // the template's game
        add(function() {
            say("template game")
            Backend.island = Object.assign({}, Backend.islandOpen, { currentPage: "games" })
            patch("games", { activeGame: "ext:my-extension/reflex" })
        })
        add(function() {
            var gp = find(app.islandWindow.contentItem, function(it) { return it.extGame !== undefined && it.extItem !== undefined })
            if (!gp || !gp.extItem || gp.extItem.restart === undefined || gp.extItem.dotX === undefined) return false
            var g = gp.extItem
            if (g.status.indexOf("Click") !== 0) console.error("SMOKE FAIL: the template game's status is \"" + g.status + "\"")
            g.hit()
            if (g.score !== 1) console.error("SMOKE FAIL: the template game didn't count a catch")
        })
        add(function() { patch("games", { activeGame: "" }) })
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

        // a page's loading: one set to `release: 1` is let go a second after the island leaves it
        var withRelease = function(base) {
            var pages = (base.pages || []).map(function(p) {
                return p.key === "timer" ? Object.assign({}, p, { load: { build: "near", release: 1, preload: true, async: true } }) : p
            })
            return Object.assign({}, base, { pages: pages })
        }
        var timerSlot = function() {
            return find(app.islandWindow.contentItem, function(it) { return it.key === "timer" && it.load !== undefined && it.wanted !== undefined })
        }
        add(function() {
            say("page release")
            Backend.island = Object.assign(withRelease(Backend.islandOpen), { currentPage: "timer" })
        })
        add(function() {
            var sl = timerSlot()
            if (!sl || !sl.wanted) return false
            if (sl.load.release !== 1) console.error("SMOKE FAIL: the page's slot didn't take its `release` (" + JSON.stringify(sl.load) + ")")
            Backend.island = withRelease(Backend.islandClosed)
        })
        add(function() {
            var sl = timerSlot()
            if (sl && sl.wanted) return false
        })
        add(function() { Backend.island = Backend.islandClosed })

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
        // an extension's details and log (built when its row is opened)
        add(function() {
            say("extension details")
            var w = app.settingsLoader.item
            w.currentSection = "extensions"
            var row = find(w.contentItem, function(it) { return it.expanded !== undefined && it.refreshErrors !== undefined && it.e && it.e.id === "hello-page" })
            if (!row) return false
            if (row.errors !== 1) console.error("SMOKE FAIL: the extension's row counts " + row.errors + " errors, not 1")
            row.expanded = true
        })
        add(function() {
            var det = find(app.settingsLoader.item.contentItem, function(it) { return it.helperState !== undefined && it.extId === "hello-page" })
            if (!det) return false
            if (det.log.length !== 3) console.error("SMOKE FAIL: the extension's log shows " + det.log.length + " lines, not 3")
            Backend.extLogAdd("hello-page", "log", "one more")
        })
        add(function() {
            var det = find(app.settingsLoader.item.contentItem, function(it) { return it.helperState !== undefined && it.extId === "hello-page" })
            if (!det || det.log.length !== 4) console.error("SMOKE FAIL: a new line didn't reach the open log")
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
