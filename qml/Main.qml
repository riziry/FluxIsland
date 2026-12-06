import QtQuick

QtObject {
    id: appRoot

    property var islandWindow: IslandWindow {}

    // Carries the floating To-do card between the island and its window (parked when idle)
    property var todoMorph: TodoMorphOverlay {
        island: appRoot.islandWindow
    }

    // Built the first time Settings opens (across frames: the island keeps moving meanwhile), then
    // kept and only hidden, so opening it again is instant. It used to be built from scratch, about
    // 0.4 s, every time.
    property var settingsLoader: Loader {
        property bool wanted: false
        readonly property bool open: Backend.windows.settingsOpen || false
        onOpenChanged: if (open) wanted = true
        active: open || wanted
        asynchronous: true
        source: "SettingsWindow.qml"
    }

    property var todoFloatLoader: Loader {
        active: (Backend.settings.TodoFloat || false)
        // inline, so the window has the island and the morph surface from its first line of code
        sourceComponent: Component {
            TodoFloatWindow {
                island: appRoot.islandWindow
                morph: appRoot.todoMorph
            }
        }
    }

    property var wizardLoader: Loader {
        active: (Backend.windows.wizardOpen || false)
        source: "WizardWindow.qml"
    }
}
