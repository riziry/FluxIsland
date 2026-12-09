import QtQuick
import QtQml
import "components/listsync.js" as ListSync

QtObject {
    id: appRoot

    property var islandWindow: IslandWindow {}

    // Carries the floating cards (To-do, AI chat) between the island, their windows and their edge
    // tabs (parked when idle)
    property var cardMorph: CardMorphOverlay {
        island: appRoot.islandWindow
    }

    // Built the first time Settings opens (across frames: the island keeps moving meanwhile), and
    // kept while you come and go, so opening it again is instant. Closed for two minutes, it's let
    // go: a window that exists keeps its own render thread and graphics device (~20 MB, ~20
    // threads). It builds only the section it opens on, so building it again is quick.
    property var settingsLoader: Loader {
        property bool wanted: false
        readonly property bool open: Backend.windows.settingsOpen || false
        onOpenChanged: {
            if (open) {
                wanted = true
                settingsRelease.stop()
            } else if (wanted) {
                settingsRelease.restart()
            }
        }
        active: open || wanted
        asynchronous: true
        source: "SettingsWindow.qml"
        // A search asked for (`--ipc settings-search`) while the window isn't built yet: the
        // window listens for it only once it exists, so it's kept here and handed over then.
        property string pendingSearch: ""
        onLoaded: {
            if (pendingSearch !== "") item.searchFor(pendingSearch)
            pendingSearch = ""
        }
    }
    property var settingsSearchWaiter: Connections {
        target: Backend
        function onSettingsSearchRequested(q) {
            if (appRoot.settingsLoader.status !== Loader.Ready) appRoot.settingsLoader.pendingSearch = q
        }
    }
    property var settingsRelease: Timer {
        interval: 120000
        onTriggered: if (!appRoot.settingsLoader.open) appRoot.settingsLoader.wanted = false
    }

    // The floating windows (To-do list, AI chat) exist only while they're out. Named by file, so
    // they aren't compiled at start; the island and the morph surface go in as they're created, so
    // each window has them from its first line of code.
    function floatWindow(loader, on, file) {
        if (on) {
            if (loader.status === Loader.Null)
                loader.setSource(file, { island: appRoot.islandWindow, morph: appRoot.cardMorph })
        } else {
            loader.source = ""
        }
    }
    property var todoFloatLoader: Loader {
        readonly property bool on: Backend.settings.TodoFloat || false
        onOnChanged: appRoot.floatWindow(this, on, "TodoFloatWindow.qml")
        Component.onCompleted: appRoot.floatWindow(this, on, "TodoFloatWindow.qml")
    }

    // The AI chat popped out into its own always-on-top window
    property var aiFloatLoader: Loader {
        readonly property bool on: Backend.settings.AiFloat || false
        onOnChanged: appRoot.floatWindow(this, on, "AiFloatWindow.qml")
        Component.onCompleted: appRoot.floatWindow(this, on, "AiFloatWindow.qml")
    }

    property var wizardLoader: Loader {
        active: (Backend.windows.wizardOpen || false)
        source: "WizardWindow.qml"
    }

    // Extensions' floating windows (docs/extensions/windows.md): one window each, made while it's open and
    // gone when it closes. Kept by the extension's id, so one opening or closing leaves the others be.
    property var extFloatRows: ListModel {}
    function syncExtFloats() {
        var open = ((Backend.extensions || ({})).floats || [])
            .filter(function(f) { return f.open })
            .map(function(f) { return { ext: f.id } })
        ListSync.sync(extFloatRows, open, "ext")
    }
    property var extFloatSync: Connections {
        target: Backend
        function onExtensionsChanged() { appRoot.syncExtFloats() }
    }
    // (named by file: not even compiled until an extension's window first opens)
    property var extFloats: Instantiator {
        model: appRoot.extFloatRows
        delegate: Loader {
            required property string ext
            Component.onCompleted: setSource("ExtFloatWindow.qml", { extKey: ext, island: appRoot.islandWindow })
        }
    }
    Component.onCompleted: syncExtFloats()
}
