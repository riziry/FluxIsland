import QtQuick

// The root of an extension's page in the open island. The island hands it `ext` (its API: see
// docs/extensions/api.md) and sizes it to the page's room (the manifest's `height`, the island's width).
// `ext.onScreen` is true while the page is the one being looked at: stop timers when it isn't.
Item {
    property var ext: null
}
