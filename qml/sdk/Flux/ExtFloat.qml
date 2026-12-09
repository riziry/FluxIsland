import QtQuick

// What goes inside an extension's floating window. The island draws the window around it (the
// card, the strip you drag it by, close and tuck) and hands it `ext`. `title` is shown on that
// strip. `ext.onScreen` is false while it's tucked into its edge tab.
Item {
    property var ext: null
    property string title: ""
}
