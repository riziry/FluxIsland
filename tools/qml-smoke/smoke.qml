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
        add(function() { patch("games", { activeGame: "" }) })
        // Comet (a game with no page): a key starts it and moves the ship, rocks come, a hit on the
        // last life ends the round, restart starts over
        // the page dock with every page (the island's and the extensions'): never wider than the
        // island; the page you're on in view, at the far end and back at the start
        var dockOf = function() { return find(app.islandWindow.contentItem, function(it) { return it.maxTrack !== undefined && it.cellAt !== undefined }) }
        var dockCheck = function(where) {
            var d = dockOf()
            if (!d) return false
            if (d.trackItem.width > d.width - 20) console.error("SMOKE FAIL: the page dock is " + d.trackItem.width + " wide in a " + d.width + " island (" + d.pages.length + " pages)")
            if (d.cellW < d.minCell || d.cellW > d.fullCell) console.error("SMOKE FAIL: the dock's tabs are " + d.cellW + " wide")
            var c = d.cellAt(d.activeIndex)
            var p = c.mapToItem(d.viewItem, 0, 0)
            if (p.x < -1 || p.x + d.activeCell > d.viewItem.width + 1)
                console.error("SMOKE FAIL: the page you're on (" + where + ") is out of the dock's view (x " + p.x + " of " + d.viewItem.width + ")")
        }
        add(function() {
            say("page dock")
            var pages = Backend.islandOpen.pages || []
            if (pages.length <= 12) console.error("SMOKE FAIL: only " + pages.length + " pages: the dock's cap isn't tested")
            Backend.island = Object.assign({}, Backend.islandOpen, { currentPage: pages[pages.length - 1].key })
        })
        add(function() {})
        add(function() {})
        add(function() { return dockCheck("the last page") })
        add(function() { Backend.island = Object.assign({}, Backend.islandOpen, { currentPage: "home" }) })
        add(function() {})
        add(function() {})
        add(function() {
            if (dockCheck("home") === false) return false
            var d = dockOf()
            if (d.viewItem.contentX > 1) console.error("SMOKE FAIL: back on Home the dock stays scrolled (" + d.viewItem.contentX + ")")
        })
        // the game cards: more than four scroll sideways in a clipped row; a card under the
        // pointer (raised 2.5 px) and its border stay inside it
        add(function() {
            say("game cards")
            Backend.island = Object.assign({}, Backend.islandOpen, { currentPage: "games" })
            patch("games", { activeGame: "" })
        })
        add(function() {
            var row = find(app.islandWindow.contentItem, function(it) { return it.orientation === ListView.Horizontal && it.count >= 5 && it.contentX !== undefined })
            if (!row) return false
            if (!row.clip) console.error("SMOKE FAIL: " + row.count + " game cards, but their row doesn't clip")
            var slot = row.itemAtIndex(0)
            if (!slot) return false
            var card = slot.children[0]
            if (card.y - 2.5 - 1 < 0 || card.y + card.height + 1 > row.height)
                console.error("SMOKE FAIL: a raised game card leaves its row (y " + card.y + ", height " + card.height + " of " + row.height + ")")
        })
        add(function() {
            say("comet")
            Backend.island = Object.assign({}, Backend.islandOpen, { currentPage: "games" })
            patch("games", { activeGame: "ext:comet/comet" })
        })
        var comet = function() {
            var gp = find(app.islandWindow.contentItem, function(it) { return it.extGame !== undefined && it.extItem !== undefined && it.extItem.things !== undefined })
            return gp ? gp.extItem : null
        }
        add(function() {
            var g = comet()
            if (!g) return false
            if (g.status.indexOf("←") !== 0) console.error("SMOKE FAIL: comet's status is \"" + g.status + "\"")
            var from = g.lane
            if (!g.key({ key: Qt.Key_Right })) console.error("SMOKE FAIL: comet didn't take an arrow key")
            if (!g.started || g.lane !== from + 1) console.error("SMOKE FAIL: comet didn't start and move (lane " + g.lane + ")")
            if (g.key({ key: Qt.Key_Q })) console.error("SMOKE FAIL: comet took a key it doesn't use")
        })
        // (its loop runs: a rock arrives within a second)
        add(function() { var g = comet(); if (g.things.length === 0) return false })
        add(function() {
            var g = comet()
            g.lives = 1
            g.safeUntil = 0
            g.things = [{ lane: g.lane, y: 0.8, size: 30, star: false }]
        })
        add(function() { if (comet().alive) return false })
        add(function() {
            var g = comet()
            if (g.status !== "Hit!") console.error("SMOKE FAIL: comet's round didn't end on a hit (\"" + g.status + "\")")
            g.restart()
            if (g.started || !g.alive || g.lives !== g.startLives || g.things.length !== 0) console.error("SMOKE FAIL: comet's restart didn't start over")
        })
        add(function() { patch("games", { activeGame: "" }) })
        // Habits: what it keeps becomes ticks, streaks and this week
        add(function() {
            say("habits")
            Backend.island = Object.assign({}, Backend.islandOpen, { currentPage: "habits" })
        })
        var habits = function() { return find(app.islandWindow.contentItem, function(it) { return it.toggle !== undefined && it.habits !== undefined && it.streak !== undefined }) }
        add(function() {
            var p = habits()
            if (!p) return false
            var day = function(back) { var d = new Date(); d.setDate(d.getDate() - back); return p.dayKey(d) }
            var done = {}
            done[day(0)] = ["Water"]
            done[day(1)] = ["Water", "Walk"]
            done[day(2)] = ["Water"]
            var x = Object.assign({}, Backend.extensions)
            x.ext = Object.assign({}, x.ext)
            x.ext.habits = Object.assign({}, x.ext.habits, { store: { done: done } })
            Backend.extensions = x
        })
        add(function() {
            var p = habits()
            if (p.habits.length !== 3) console.error("SMOKE FAIL: habits has " + p.habits.length + " habits, not its 3 defaults")
            if (p.doneToday !== 1) console.error("SMOKE FAIL: habits counts " + p.doneToday + " ticked today, not 1")
            if (p.streak("Water") !== 3 || p.streak("Walk") !== 1 || p.streak("Read") !== 0)
                console.error("SMOKE FAIL: habits' streaks are " + [p.streak("Water"), p.streak("Walk"), p.streak("Read")] + ", not 3,1,0")
            if (p.week.length !== 7 || p.week.indexOf(p.today) < 0) console.error("SMOKE FAIL: habits' week doesn't hold today")
        })
        add(function() { Backend.island = Backend.islandClosed })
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

        ;["launcher", "wallpaper", "shortcuts"].forEach(function(ov) {
            add(function() { say("overlay " + ov); Backend.island = Object.assign({}, Backend.islandOpen, { overlay: ov }) })
        })
        add(function() { say("closed"); Backend.island = Backend.islandClosed })

        // the secret's light show: built for a party, keeping a beat, its rim on the island, the
        // storm's lightning, and let go once it's over
        var showOf = function() { return find(app.islandWindow.contentItem, function(it) { return it.beams !== undefined && it.focusY !== undefined }) }
        add(function() { say("light show"); Backend.partyTriggered(2) })
        add(function() {
            var s = showOf()
            if (!s || s.d < 3000) return false
            if (s.beatN < 4) console.error("SMOKE FAIL: the light show has had " + s.beatN + " beats in " + Math.round(s.d) + " ms")
            var rim = find(app.islandWindow.contentItem, function(it) { return it.rimAngle !== undefined && it.rimStop !== undefined && it.rim > 0.05 })
            if (!rim) console.error("SMOKE FAIL: the island's rim isn't lit during the light show")
        })
        add(function() {
            var s = showOf()
            if (!s || s.d < 6200) return false
            if (s.strikeN < 2 || s.boltPaths.length < 2) console.error("SMOKE FAIL: the storm had " + s.strikeN + " strikes, a bolt of " + s.boltPaths.length + " lines")
        })
        add(function() { if (showOf()) return false })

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
        // About's "What's new" card: built from the notes the windows slice brings
        add(function() { Backend.windows = Object.assign({}, Backend.windows, { whatsNew: Backend.whatsNewSample }) })
        secs.forEach(function(key) {
            add(function() {
                var w = app.settingsLoader.item
                if (!w) { console.error("SMOKE FAIL: the Settings window wasn't built"); return }
                say("section " + key)
                w.currentSection = key
            })
        })
        // (About was the last section: its "What's new" card shows this version's notes)
        add(function() {
            var notes = find(app.settingsLoader.item.contentItem, function(it) { return it.linkAction === "settings:openUrl" && it.blocks !== undefined && it.blocks.length > 0 })
            if (!notes) console.error("SMOKE FAIL: Settings → About shows no What's new")
        })
        // Settings → Extensions: the list's other tabs, then an extension's page (built when its
        // row is opened) on each tab, its settings built from its extension.json, and the
        // template's own settings page (`prefs`)
        var extSec = function() { return find(app.settingsLoader.item.contentItem, function(it) { return it.openId !== undefined && it.goBack !== undefined }) }
        var extPage = function(id) { return find(app.settingsLoader.item.contentItem, function(it) { return it.tabPicked !== undefined && it.extId === id }) }
        add(function() {
            say("extensions: tabs")
            app.settingsLoader.item.currentSection = "extensions"
            var sec = extSec()
            if (!sec) return false
            sec.tab = 1
        })
        add(function() {
            // Get more: from GitHub, and from a folder (its own row, its own note)
            var imp = find(extSec(), function(it) { return it.text === "Import…" && it.glyph === "folder" })
            if (!imp || !imp.visible) console.error("SMOKE FAIL: Get more has no Import button")
            patch("extensions", { install: { busy: false, note: "there's no extension.json in it", error: true, origin: "folder" } })
        })
        add(function() {
            var sec = extSec()
            if (sec.folderNote === "" || sec.githubNote !== "") console.error("SMOKE FAIL: an import's note isn't on the folder's row only")
            patch("extensions", { install: { busy: false, note: "", error: false, origin: "github" } })
            sec.tab = 2
        })
        add(function() {
            say("extension page")
            var sec = extSec()
            sec.tab = 0
            var row = find(app.settingsLoader.item.contentItem, function(it) { return it.hasSettings !== undefined && it.e && it.e.id === "hello-page" })
            if (!row) return false
            if (row.errors !== 1) console.error("SMOKE FAIL: the extension's row counts " + row.errors + " errors, not 1")
            if (!row.hasSettings) console.error("SMOKE FAIL: hello-page's row has no way to its settings")
            sec.open("hello-page", "settings")
        })
        add(function() {
            var pg = extPage("hello-page")
            if (!pg) return false
            var form = find(pg, function(it) { return it.groups !== undefined && it.theId === "hello-page" })
            if (!form || form.count !== 2) console.error("SMOKE FAIL: hello-page's settings page has " + (form ? form.count : "no") + " settings, not 2")
            extSec().openTab = "log"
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
            extSec().openTab = "details"
        })
        // groups, a slider and a color, built from snake's extension.json
        add(function() { say("extension settings built"); extSec().open("snake", "settings") })
        add(function() {
            var pg = extPage("snake")
            if (!pg) return false
            var form = find(pg, function(it) { return it.groups !== undefined && it.theId === "snake" })
            if (!form || form.groups.length !== 2 || form.count !== 3) console.error("SMOKE FAIL: snake's settings aren't 3 in 2 groups")
            var color = find(pg, function(it) { return it.key === "color" && it.known === true })
            if (!color) console.error("SMOKE FAIL: snake's color setting has no row")
        })
        // a setting of every kind and style: each row finds its setting and builds its control;
        // `show_if` shows one choice and hides the other
        add(function() { extSec().open("all-settings", "settings") })
        add(function() {
            var pg = extPage("all-settings")
            if (!pg) return false
            var keys = ["count", "level", "ratio", "gain", "on", "few", "many", "forced", "name", "tint", "maybe", "where", "sound", "tags"]
            keys.forEach(function(k) {
                var f = find(pg, function(it) { return it.key === k && it.known !== undefined })
                if (!f || !f.known) console.error("SMOKE FAIL: all-settings has no row for " + k)
                else if (!f.editor) console.error("SMOKE FAIL: " + k + "'s row has no control")
            })
            var few = find(pg, function(it) { return it.key === "few" && it.known !== undefined })
            var many = find(pg, function(it) { return it.key === "many" && it.known !== undefined })
            if (!few || !few.visible || !many || many.visible) console.error("SMOKE FAIL: show_if didn't show `few` and hide `many`")
            var menus = 0
            var walk = function(it) { if (it.currentValue !== undefined && it.menuWidth !== undefined) menus++; var k = it.children || []; for (var i = 0; i < k.length; ++i) walk(k[i]) }
            walk(pg)
            if (menus !== 2) console.error("SMOKE FAIL: " + menus + " menus for the choices, not 2 (`many`, `forced`)")
        })
        // the template's own settings page, with its `ext`, and its SettingFields finding their settings
        add(function() { say("extension settings page"); extSec().open("my-extension", "settings") })
        add(function() {
            var pg = extPage("my-extension")
            if (!pg) return false
            var own = find(pg, function(it) { return it.fluxExtId === "my-extension" })
            if (!own) return false
            if (!own.ext || own.ext.id !== "my-extension") console.error("SMOKE FAIL: the settings page has no `ext`")
            var f = find(own, function(it) { return it.key === "seconds" && it.known !== undefined })
            if (!f || !f.known) console.error("SMOKE FAIL: the settings page's SettingField didn't find its setting")
        })
        // Habits' own settings page: its fields, and its History row from what it keeps; Comet's
        // built from its manifest
        add(function() { extSec().open("habits", "settings") })
        add(function() {
            var pg = extPage("habits")
            if (!pg) return false
            var own = find(pg, function(it) { return it.fluxExtId === "habits" })
            if (!own) return false
            ;["habits", "goal", "color", "week_start", "streaks", "streak_style"].forEach(function(k) {
                var f = find(own, function(it) { return it.key === k && it.known !== undefined })
                if (!f || !f.known || !f.editor) console.error("SMOKE FAIL: Habits' settings page has no working row for " + k)
            })
            if (own.ticks === undefined) console.error("SMOKE FAIL: Habits' settings page has no History")
            extSec().open("comet", "settings")
        })
        add(function() {
            var pg = extPage("comet")
            if (!pg) return false
            var form = find(pg, function(it) { return it.groups !== undefined && it.theId === "comet" })
            if (!form || form.count !== 6 || form.groups.length !== 2) console.error("SMOKE FAIL: Comet's settings aren't 6 in 2 groups")
        })
        // Esc goes back to the list; a search finds an extension by one of its settings
        add(function() {
            if (!app.settingsLoader.item.sectionGoBack()) console.error("SMOKE FAIL: Esc didn't go back from an extension's page")
            if (extSec().openId !== "") console.error("SMOKE FAIL: still on an extension's page")
            app.settingsLoader.item.searchQuery = "round length"
        })
        add(function() {
            var w = app.settingsLoader.item
            if (!w.sectionShown("extensions")) return false
            var row = find(w.contentItem, function(it) { return it.hasSettings !== undefined && it.e && it.e.id === "my-extension" })
            if (!row || !row.hit) console.error("SMOKE FAIL: searching a setting's name doesn't mark its extension")
            w.searchQuery = ""
        })
        // one from GitHub, downloaded and read, waiting for an answer: the section shows what it
        // can do instead of the list; an update marks what's new; Esc is "don't install"; an
        // installed one's details show what its read found
        var review = {
            id: "cups", name: "Cups", version: "1.2.0", author: "someone", description: "Counts your cups of tea.",
            source: "github.com/someone/flux-cups", from: "branch", commit: "abc1234",
            web: "https://github.com/someone/flux-cups/tree/abc1234", update: false, oldVersion: "", level: "high",
            files: 5, read: 3, lines: 210, adds: { page: true, float: false, games: 0, tiles: 1, helper: true },
            icon: "extension", iconUrl: "", folder: "C:/tmp/cups",
            items: [
                { key: "helper", level: "high", title: "Runs a program on your PC", detail: "`node helper.js`", at: ["extension.json"], "new": true },
                { key: "network", level: "medium", title: "Uses the internet", detail: "Addresses in its code: api.example.com.", at: ["helper.js:12"], "new": false },
                { key: "adds", level: "low", title: "Adds to the island", detail: "A page and a Home tile.", at: [], "new": false }
            ]
        }
        var reviewPage = function() { return find(app.settingsLoader.item.contentItem, function(it) { return it.turnOn !== undefined && it.newCount !== undefined }) }
        add(function() { say("extension review"); patch("extensions", { review: review }) })
        add(function() {
            var rv = reviewPage()
            if (!rv) return false
            var acc = find(rv, function(it) { return it.markNew !== undefined && it.glyphs !== undefined })
            if (!acc || acc.items.length !== 3) console.error("SMOKE FAIL: the review lists " + (acc ? acc.items.length : "no") + " findings, not 3")
            if (!extSec().reviewing || extSec().listing) console.error("SMOKE FAIL: the list still shows beside the review")
            patch("extensions", { review: Object.assign({}, review, { update: true, oldVersion: "1.1.0" }) })
        })
        add(function() {
            var rv = reviewPage()
            if (!rv || !rv.update || rv.newCount !== 1) console.error("SMOKE FAIL: the update's review doesn't mark what's new")
            // one imported from a folder: no GitHub to show
            patch("extensions", { review: Object.assign({}, review, { from: "folder", source: "the folder C:/Users/me/cups", commit: "", web: "" }) })
        })
        add(function() {
            var rv = reviewPage()
            var gh = rv ? find(rv, function(it) { return it.text === "On GitHub" }) : null
            if (!rv || !gh || gh.visible) console.error("SMOKE FAIL: a folder's review offers GitHub")
            if (!app.settingsLoader.item.sectionGoBack()) console.error("SMOKE FAIL: Esc didn't answer the review")
            patch("extensions", { review: null })
        })
        add(function() {
            if (extSec().reviewing || !extSec().listing) console.error("SMOKE FAIL: the list didn't come back after the review")
            var x = Object.assign({}, Backend.extensions)
            x.list = x.list.map(function(e) {
                return e.id !== "hello-page" ? e : Object.assign({}, e, { access: [
                    { key: "network", level: "medium", title: "Uses the internet", detail: "Addresses in its code: api.example.com.", at: ["Page.qml:3"], "new": false }
                ] })
            })
            Backend.extensions = x
            extSec().open("hello-page", "details")
        })
        add(function() {
            var pg = extPage("hello-page")
            if (!pg) return false
            var acc = find(pg, function(it) { return it.markNew !== undefined && it.glyphs !== undefined })
            if (!acc) return false
            if (acc.items.length !== 1 || !acc.visible) console.error("SMOKE FAIL: an installed one's details don't show what its read found")
            extSec().goBack()
            // one being written: its page takes it off the list (asked first), its folder kept
            var x = Object.assign({}, Backend.extensions)
            x.list = x.list.map(function(e) { return e.id !== "comet" ? e : Object.assign({}, e, { dev: true, source: "", inInstalled: false }) })
            Backend.extensions = x
            extSec().open("comet", "details")
        })
        add(function() {
            var pg = extPage("comet")
            if (!pg) return false
            var off = find(pg, function(it) { return it.text === "Remove from the list" })
            if (!off || !off.visible) { console.error("SMOKE FAIL: a page of one being written can't take it off the list"); return }
            off.clicked()
        })
        add(function() {
            var pg = extPage("comet")
            var ask = pg ? find(pg, function(it) { return it.title !== undefined && it.title === "Take Comet off the list?" }) : null
            if (!ask || !ask.visible || ask.desc.indexOf("Nothing in that folder is touched") < 0) console.error("SMOKE FAIL: taking one being written off the list doesn't ask, or doesn't say its folder stays")
            pg.removing = false
            extSec().goBack()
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
