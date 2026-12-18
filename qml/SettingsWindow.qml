import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import "components"
import "settings"

Window {
    id: settingsWin
    readonly property var s: Backend.settings || ({})
    readonly property var winState: Backend.windows || ({})
    readonly property var upd: winState.updater || ({})

    // Starts at the section Settings was opened at; after that it is local (sidebar clicks) unless
    // the backend asks for a different section (see onWindowsChanged).
    property string currentSection: "general"
    // the section the backend asked for last
    property string requestedSection: ""
    property string searchQuery: ""
    readonly property bool searching: searchQuery.trim().length > 0
    property string recordingHotkeyId: ""
    property int logoTaps: 0

    // The sidebar, top to bottom (a group name starts a group).
    readonly property var navModel: [
        { group: "", key: "general", title: "General", glyph: "user" },
        { group: "ISLAND", key: "look", title: "Appearance", glyph: "palette" },
        { group: "", key: "size", title: "Size & position", glyph: "maximize" },
        { group: "", key: "visibility", title: "Visibility & clock", glyph: "eye" },
        { group: "", key: "mouse", title: "Mouse & touchpad", glyph: "target" },
        { group: "", key: "motion", title: "Animation", glyph: "motion" },
        { group: "", key: "events", title: "Notifications", glyph: "bell" },
        { group: "PAGES", key: "pages", title: "Pages & Home", glyph: "layers" },
        { group: "", key: "media", title: "Media", glyph: "music" },
        { group: "", key: "tools", title: "Timer, To-do & Calendar", glyph: "timer" },
        { group: "", key: "ai", title: "AI chat", glyph: "ai" },
        { group: "", key: "launcher", title: "Launcher & wallpapers", glyph: "search" },
        { group: "", key: "extensions", title: "Extensions", glyph: "extension" },
        { group: "SYSTEM", key: "shortcuts", title: "Shortcuts", glyph: "keyboard" },
        { group: "", key: "advanced", title: "Advanced", glyph: "settings" },
        { group: "", key: "about", title: "About", glyph: "info" }
    ]
    readonly property int activeIx: {
        for (var i = 0; i < navModel.length; ++i)
            if (navModel[i].key === currentSection) return i
        return -1
    }

    onCurrentSectionChanged: {
        pageScroll.contentY = 0
        startCascade()
    }
    // Scrolls so `item` (in the open section) is in view, its top a little below the window's.
    function revealItem(item) {
        if (!item) return
        var p = item.mapToItem(pageScroll.contentItem, 0, 0)
        var maxY = Math.max(0, pageScroll.contentHeight - pageScroll.height)
        pageScroll.contentY = Math.max(0, Math.min(maxY, p.y - 16))
    }
    onActiveIxChanged: placeHighlight(visible)

    // ---- the cascade -------------------------------------------------------------------------
    // When a section opens, its blocks (the title, each card) arrive one after another, `stagger`
    // ms apart: SettingCard and SettingsHeader ask cascadeBeat() how far along they are. It
    // follows the `cascade` moment ("Pages build up") and the speed setting; off, they're simply there.
    property real cascadeClock: 1e6
    readonly property int cascadeStagger: 42
    readonly property int cascadeDur: 380
    readonly property real cascadePace: Motion.pace("cascade")
    property easingCurve cascadeEase: Motion.curve("cascade", Easing.OutQuint)

    function startCascade() {
        cascadeAnim.stop()
        if (cascadePace <= 0.05 || !visible) {
            cascadeClock = 1e6
            return
        }
        var sc = Math.max(0.3, cascadePace)
        cascadeAnim.duration = Math.round((cascadeDur + cascadeStagger * 8) * sc)
        cascadeAnim.to = cascadeAnim.duration
        cascadeClock = 0
        cascadeAnim.start()
    }

    // 0 → 1 for `item`, by its place among the blocks shown beside it
    function cascadeBeat(item, clock) {
        if (clock >= 1e5 || !item) return 1
        var p = item.parent, ix = 0
        if (p) {
            for (var i = 0; i < p.children.length; ++i) {
                var c = p.children[i]
                if (c === item) break
                if (c.visible && c.height > 0) ix++
            }
        }
        var sc = Math.max(0.3, cascadePace)
        var t = (clock - Math.min(ix, 8) * cascadeStagger * sc) / (cascadeDur * sc)
        if (t <= 0) return 0
        if (t >= 1) return 1
        return cascadeEase.valueForProgress(t)
    }

    NumberAnimation {
        id: cascadeAnim
        target: settingsWin
        property: "cascadeClock"
        from: 0
        easing.type: Easing.Linear
        // settled: every beat is exactly 1 and stops being worked out
        onFinished: settingsWin.cascadeClock = 1e6
    }

    // The sidebar's items slide in, top to bottom, as the window opens.
    property real navClock: 1e6
    function navBeat(i, clock) {
        if (clock >= 1e5) return 1
        var t = (clock - i * 16) / 300
        if (t <= 0) return 0
        if (t >= 1) return 1
        return 1 - Math.pow(1 - t, 4)
    }
    NumberAnimation {
        id: navAnim
        target: settingsWin
        property: "navClock"
        from: 0
        to: 300 + 16 * 15
        duration: Motion.ms(300 + 16 * 15)
        onFinished: settingsWin.navClock = 1e6
    }

    width: Math.min(900, Screen.desktopAvailableWidth - 40)
    height: Math.min(720, Screen.desktopAvailableHeight - 40)
    visible: winState.settingsOpen || false
    // Opens in the middle of the island's screen (island:monitor). Placed once per opening, not
    // bound: the island following the pointer to another screen mustn't drag Settings along.
    function placeOnIslandScreen() {
        var s = Backend.islandScreen || ({})
        var ok = s.w !== undefined && s.w > 0
        var sx = ok ? s.x : 0, sy = ok ? s.y : 0
        var sw = ok ? s.w : Screen.width, sh = ok ? s.h : Screen.height
        x = Math.round(sx + (sw - width) * 0.5)
        y = Math.round(sy + Math.max(0, (sh - height) * 0.5))
    }
    color: "transparent"
    objectName: "settingsWindow"
    title: Backend.appName + " Settings"
    flags: Qt.FramelessWindowHint | Qt.Window
    // Loaded by a Loader with no window of its own: without this, Qt 6.7+ makes the Loader
    // the transient parent and defers showing this window forever.
    transientParent: null

    // One section's place on the page. A section is built the first time it's opened, or when a
    // search needs its words, not with the window: the window used to build all 15 (~3,700 items,
    // ~330 ms before its first frame) to show one. Then it stays. Shown by the section's own
    // `shown` (win.showSec with its keywords), not `item.visible`, which reads false while this is
    // hidden. (Inline components can't see this file's ids: the window comes in as `win`.)
    component SectionSlot: Loader {
        required property string sectionKey
        required property var win
        property bool wanted: false
        readonly property bool needed: win.currentSection === sectionKey || win.searching
        onNeededChanged: if (needed) wanted = true
        Component.onCompleted: if (needed) wanted = true
        active: wanted
        // the section being opened: at once; the others a search wants: across frames
        asynchronous: win.currentSection !== sectionKey
        visible: item !== null && item.shown === true
        Layout.fillWidth: true
        onLoaded: if (win.searching) win.indexSoon()
    }

    function openAtRequestedSection() {
        requestedSection = winState.settingsSection || "general"
        currentSection = requestedSection
    }

    Component.onCompleted: {
        placeOnIslandScreen()
        openAtRequestedSection()
        if (visible) arrive()
    }

    // The window just showed: its contents come in (the frame itself is there at once: Windows
    // draws its border around the whole window, so shrinking or fading the frame would leave
    // that outline standing on its own).
    function arrive() {
        Qt.callLater(function() { settingsWin.placeHighlight(false) })
        if (Motion.on) {
            navClock = 0
            navAnim.restart()
        }
        startCascade()
    }

    onVisibleChanged: {
        if (visible) {
            placeOnIslandScreen()
            Backend.registerAuxWindow("settings", settingsWin)
            openAtRequestedSection()
            arrive()
            settingsWin.requestActivate()
        } else {
            recordingHotkeyId = ""
            // kept alive between opens: a fresh search box each time
            settingsSearchInput.text = ""
        }
    }

    Connections {
        target: Backend
        // Follow the backend only when it asks for a *different* section than last time (a hotkey,
        // IPC, "open Settings at…"). The windows data is re-sent for unrelated reasons too (the
        // updater reports its progress while About checks for updates), and following every re-send
        // threw people out of the section they had just clicked.
        function onWindowsChanged() {
            var sec = Backend.windows.settingsSection || ""
            if (!sec || sec === settingsWin.requestedSection) return
            settingsWin.requestedSection = sec
            if (sec !== settingsWin.currentSection && !settingsWin.searching) {
                settingsWin.currentSection = sec
            }
        }
        function onSettingsSearchRequested(q) { settingsWin.searchFor(q) }
    }

    // Searches for `q`, the cursor in the search box (also for a search asked for before this
    // window was built: Main.qml keeps it until then).
    function searchFor(q) {
        settingsSearchInput.text = q
        settingsSearchInput.forceActiveFocus()
    }

    function setField(key, val) {
        Backend.dispatch("settings:set", { key: key, value: val })
    }

    // Opens a section the way a sidebar click does.
    function goSection(key) {
        settingsSearchInput.text = ""
        currentSection = key
        // keep the backend's idea of the open section in step
        Backend.dispatch("settings:section", key)
        if (key === "about") Backend.dispatch("updater:check")
    }

    // The next / previous section (Ctrl+Tab, Ctrl+↓ …), wrapping around.
    function stepSection(d) {
        var n = navModel.length
        var i = activeIx < 0 ? 0 : (activeIx + d + n) % n
        goSection(navModel[i].key)
    }

    // Takes keyboard focus off text fields (a section starting to record a hotkey calls this).
    function focusShell() { shell.forceActiveFocus() }

    // Esc: the open section goes back a step if it has one to go back from (its `goBack()` says
    // whether it did).
    function sectionGoBack() {
        for (var i = 0; i < contentCol.children.length; ++i) {
            var c = contentCol.children[i]
            if (c.sectionKey !== currentSection || !c.item) continue
            return typeof c.item.goBack === "function" && c.item.goBack() === true
        }
        return false
    }

    // While searching: does the section with this key show (it matches)? Used by the sidebar.
    function sectionShown(key) {
        for (var i = 0; i < contentCol.children.length; ++i) {
            var c = contentCol.children[i]
            if (c.sectionKey === key) return c.visible
        }
        return false
    }

    // Each section's own words: every row's title and description and every card's header, read
    // from the sections themselves when a search starts, so a search finds a setting by what it
    // says and not only by the keywords its section lists. sectionKey → lowercase text.
    // A search builds the sections not built yet (across frames): each is read as it arrives.
    property var sectionText: ({})
    onSearchingChanged: if (searching) indexSoon()
    function indexSoon() { Qt.callLater(indexSections) }

    function indexSections() {
        var map = {}
        var collect = function(item, out) {
            if (typeof item.title === "string") out.push(item.title)
            if (typeof item.desc === "string") out.push(item.desc)
            if (typeof item.header === "string") out.push(item.header)
            for (var i = 0; i < item.children.length; ++i) collect(item.children[i], out)
        }
        for (var i = 0; i < contentCol.children.length; ++i) {
            var sec = contentCol.children[i]
            if (sec.sectionKey === undefined) continue
            var words = []
            collect(sec, words)
            map[sec.sectionKey] = words.join(" ").toLowerCase()
        }
        sectionText = map
    }

    function showSec(secKey, keywords) {
        var q = searchQuery.trim().toLowerCase()
        if (q.length === 0) return currentSection === secKey
        var terms = q.split(/\s+/)
        var hay = (secKey + " " + keywords + " " + (sectionText[secKey] || "")).toLowerCase()
        for (var i = 0; i < terms.length; ++i) {
            if (hay.indexOf(terms[i]) < 0) return false
        }
        return true
    }

    function formatQtHotkey(event) {
        var mods = []
        if (event.modifiers & Qt.ControlModifier) mods.push("Ctrl")
        if (event.modifiers & Qt.AltModifier) mods.push("Alt")
        if (event.modifiers & Qt.ShiftModifier) mods.push("Shift")
        if (event.modifiers & Qt.MetaModifier) mods.push("Win")
        if (mods.length === 0) return ""

        var k = event.key
        if (k === Qt.Key_Control || k === Qt.Key_Alt || k === Qt.Key_Shift || k === Qt.Key_Meta) return ""
        var keyName = ""
        if (k >= Qt.Key_A && k <= Qt.Key_Z) keyName = String.fromCharCode(k)
        else if (k >= Qt.Key_0 && k <= Qt.Key_9) keyName = String.fromCharCode(k)
        else if (k >= Qt.Key_F1 && k <= Qt.Key_F12) keyName = "F" + (k - Qt.Key_F1 + 1)
        else if (k === Qt.Key_Space) keyName = "Space"
        else if (k === Qt.Key_Tab) keyName = "Tab"
        else if (k === Qt.Key_Return || k === Qt.Key_Enter) keyName = "Enter"
        else if (k === Qt.Key_Up) keyName = "Up"
        else if (k === Qt.Key_Down) keyName = "Down"
        else if (k === Qt.Key_Left) keyName = "Left"
        else if (k === Qt.Key_Right) keyName = "Right"
        else if (k === Qt.Key_Slash) keyName = "/"
        else if (k === Qt.Key_Minus) keyName = "-"
        else if (k === Qt.Key_Equal) keyName = "="
        if (keyName === "") return ""
        mods.push(keyName)
        return mods.join("+")
    }

    Timer {
        id: logoCoolTimer
        interval: 1500
        onTriggered: settingsWin.logoTaps = 0
    }

    // ---- the sidebar's highlight --------------------------------------------------------------
    // One highlight that travels to the section picked. Its two ends move separately: the end
    // heading the way it goes arrives first and the other follows, so it stretches a little on the
    // way and settles back to the item's size.
    property real hiTop: 0
    property real hiBot: 0
    NumberAnimation { id: hiTopAnim; target: settingsWin; property: "hiTop"; easing.type: Motion.settle }
    NumberAnimation { id: hiBotAnim; target: settingsWin; property: "hiBot"; easing.type: Motion.settle }

    function placeHighlight(animate) {
        var d = navRep.itemAt(activeIx)
        if (!d || !d.pill) return
        var top = d.y + d.pill.y
        var bot = top + d.pill.height
        hiTopAnim.stop()
        hiBotAnim.stop()
        if (!animate || !Motion.on || hiBot <= hiTop) {
            hiTop = top
            hiBot = bot
            return
        }
        var down = top > hiTop
        var lead = Motion.ms(300), trail = Motion.ms(460)
        hiTopAnim.to = top
        hiTopAnim.duration = down ? trail : lead
        hiBotAnim.to = bot
        hiBotAnim.duration = down ? lead : trail
        hiTopAnim.start()
        hiBotAnim.start()
    }

    // Outer Rounded Window Frame
    Rectangle {
        id: shell
        anchors.fill: parent
        radius: 16
        color: Backend.theme.surface || "#0e0e12"
        border.width: 1
        border.color: Backend.theme.hairline || "#22ffffff"
        clip: true
        focus: true

        Keys.onPressed: function(event) {
            if (settingsWin.recordingHotkeyId !== "") {
                event.accepted = true
                if (event.key === Qt.Key_Escape) {
                    settingsWin.recordingHotkeyId = ""
                    return
                }
                if (event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete) {
                    Backend.dispatch("settings:setHotkey", { id: settingsWin.recordingHotkeyId, combo: "" })
                    settingsWin.recordingHotkeyId = ""
                    return
                }
                var combo = settingsWin.formatQtHotkey(event)
                if (combo.length > 0) {
                    Backend.dispatch("settings:setHotkey", { id: settingsWin.recordingHotkeyId, combo: combo })
                    settingsWin.recordingHotkeyId = ""
                }
                return
            }

            var ctrl = (event.modifiers & Qt.ControlModifier) !== 0
            if (ctrl && event.key === Qt.Key_F) {
                settingsSearchInput.forceActiveFocus()
                settingsSearchInput.selectAll()
                event.accepted = true
                return
            }
            // the next / previous section
            if ((ctrl && (event.key === Qt.Key_Tab || event.key === Qt.Key_Down || event.key === Qt.Key_PageDown))
                    || (ctrl && event.key === Qt.Key_Backtab)) {
                settingsWin.stepSection(event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier) ? -1 : 1)
                event.accepted = true
                return
            }
            if (ctrl && (event.key === Qt.Key_Up || event.key === Qt.Key_PageUp)) {
                settingsWin.stepSection(-1)
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Escape) {
                if (settingsSearchInput.text.length > 0) {
                    settingsSearchInput.text = ""
                } else if (settingsWin.sectionGoBack()) {
                    // (the open section went back a step: Extensions from an extension's page)
                } else {
                    Backend.dispatch("settings:close")
                }
                event.accepted = true
            }
        }

        // Top Window Drag Region
        MouseArea {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 54
            onPressed: Backend.startWindowDrag(settingsWin)
        }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ================================================================
            // Left Navigation Sidebar (`236 px`)
            // ================================================================
            Rectangle {
                Layout.preferredWidth: 236
                Layout.fillHeight: true
                color: Backend.theme.island || "#08080a"

                Rectangle {
                    anchors.right: parent.right
                    width: 1
                    height: parent.height
                    color: Backend.theme.hairline || "#18ffffff"
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    anchors.topMargin: 18
                    anchors.bottomMargin: 14
                    spacing: 12

                    // Brand Row + 7-Tap Easter Egg Pill
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        // the app's mark (as in the icon); taps tint it through the rainbow
                        BrandMark {
                            id: brandPill
                            height: 22
                            fill: {
                                if (settingsWin.logoTaps > 0) {
                                    var rcols = Backend.theme.rainbow || ["#ff5f6d", "#ffa74f", "#ffe066", "#7ae582", "#5ac8fa", "#a78bfa", "#f472b6"]
                                    return rcols[Math.min(settingsWin.logoTaps - 1, rcols.length - 1)]
                                }
                                return "#0b0b0d"
                            }
                            rim: (settingsWin.s.EasterEgg || false) ? 1.5 : 1

                            Behavior on fill { ColorAnimation { duration: Motion.normal } }

                            SequentialAnimation {
                                id: squishAnim
                                NumberAnimation { target: brandPill; property: "scale"; from: 1.0; to: 1.3; duration: Motion.fast; easing.type: Motion.enter }
                                NumberAnimation { target: brandPill; property: "scale"; to: 0.92; duration: Motion.fast; easing.type: Motion.move }
                                NumberAnimation { target: brandPill; property: "scale"; to: 1.0; duration: Motion.fast; easing.type: Motion.pop }
                            }

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    settingsWin.logoTaps += 1
                                    logoCoolTimer.restart()
                                    squishAnim.restart()
                                    if (settingsWin.logoTaps >= 7) {
                                        settingsWin.logoTaps = 0
                                        Backend.dispatch("settings:party")
                                    }
                                }
                            }
                        }

                        Text {
                            text: Backend.appName
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            color: Backend.theme.text || "#f5f5f7"
                        }
                    }

                    // Search Box (`Ctrl+F`)
                    Rectangle {
                        Layout.fillWidth: true
                        height: 34
                        radius: 10
                        color: Backend.theme.raised || "#17171b"
                        border.width: settingsSearchInput.activeFocus ? 1.2 : 1
                        border.color: settingsSearchInput.activeFocus
                            ? (Backend.theme.accentEdge || "#730a84ff")
                            : (Backend.theme.hairline || "#18ffffff")
                        Behavior on border.color { ColorAnimation { duration: Motion.fast } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 6

                            TextInput {
                                id: settingsSearchInput
                                Layout.fillWidth: true
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: 12
                                color: Backend.theme.text || "#f5f5f7"
                                selectionColor: Backend.theme.accent || "#0a84ff"
                                clip: true
                                onTextChanged: settingsWin.searchQuery = text
                                // Enter opens the first section that matches
                                onAccepted: {
                                    if (!settingsWin.searching) return
                                    for (var i = 0; i < settingsWin.navModel.length; ++i) {
                                        var k = settingsWin.navModel[i].key
                                        if (settingsWin.sectionShown(k)) { settingsWin.goSection(k); settingsWin.focusShell(); return }
                                    }
                                }

                                Text {
                                    visible: settingsSearchInput.text.length === 0
                                    text: "Search  (Ctrl+F)"
                                    font: settingsSearchInput.font
                                    color: Backend.theme.text3 || "#66f5f5f7"
                                }
                            }

                            FluentIcon {
                                visible: settingsSearchInput.text.length === 0
                                glyph: ""
                                iconSize: 12
                                iconColor: Backend.theme.text3 || "#66f5f5f7"
                            }

                            IconButton {
                                visible: settingsSearchInput.text.length > 0
                                size: 20
                                glyph: ""
                                iconSize: 8
                                onClicked: settingsSearchInput.text = ""
                            }
                        }
                    }

                    // Grouped Navigation Items
                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: width
                        contentHeight: navCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        // the section that's open (see placeHighlight)
                        Rectangle {
                            id: navHi
                            x: 0
                            y: settingsWin.hiTop
                            width: navCol.width
                            height: Math.max(0, settingsWin.hiBot - settingsWin.hiTop)
                            radius: 10
                            color: "#1affffff"
                            opacity: settingsWin.searching || settingsWin.activeIx < 0 ? 0 : settingsWin.navBeat(settingsWin.activeIx, settingsWin.navClock)
                            // (eased for the search only: while the sidebar slides in, the value
                            // moves every frame, and an easing chasing it would stall behind it)
                            Behavior on opacity {
                                enabled: settingsWin.navClock >= 1e5
                                NumberAnimation { duration: Motion.fast }
                            }

                            // its edge, drawn over the fill (a border would be cut out of it)
                            Rectangle {
                                anchors.fill: parent
                                radius: parent.radius
                                color: "transparent"
                                border.width: 1
                                border.color: "#22ffffff"
                            }
                            // the accent mark; it stretches with the highlight on the way
                            Rectangle {
                                x: 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: 3
                                height: Math.max(10, Math.min(parent.height - 16, 16 + (parent.height - 32) * 0.8))
                                radius: 1.5
                                color: Backend.theme.accent || "#0a84ff"
                            }
                        }

                        Column {
                            id: navCol
                            width: parent.width
                            spacing: 2
                            // a different font or size moves the items: the highlight follows at once
                            onHeightChanged: settingsWin.placeHighlight(false)

                            Repeater {
                                id: navRep
                                model: settingsWin.navModel

                                delegate: Column {
                                    id: navDel
                                    width: navCol.width
                                    spacing: 2
                                    readonly property Item pill: navItem
                                    readonly property real beat: settingsWin.navBeat(index, settingsWin.navClock)
                                    opacity: beat
                                    transform: Translate { x: (1 - navDel.beat) * -12 }

                                    Text {
                                        visible: modelData.group.length > 0
                                        text: modelData.group
                                        font.family: Backend.theme.fontFamily || "Segoe UI"
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        color: Backend.theme.text3 || "#66f5f5f7"
                                        topPadding: 8
                                        bottomPadding: 2
                                        leftPadding: 8
                                    }

                                    Rectangle {
                                        id: navItem
                                        width: navCol.width
                                        height: 32
                                        radius: 10
                                        readonly property bool active: !settingsWin.searching && settingsWin.currentSection === modelData.key
                                        // while searching, the sections that match stay bright and the rest fade
                                        readonly property bool matched: settingsWin.searching && settingsWin.sectionShown(modelData.key)
                                        opacity: settingsWin.searching && !matched ? 0.38 : 1.0
                                        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                                        // the highlight above marks the open one; this only answers the pointer
                                        color: (navMa.containsMouse && !active) ? "#0dffffff"
                                            : (matched ? "#0fffffff" : "transparent")
                                        Behavior on color { ColorAnimation { duration: Motion.fast } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 10

                                            FluentIcon {
                                                glyph: modelData.glyph
                                                iconSize: 13
                                                iconColor: navItem.active
                                                    ? (Backend.theme.accent || "#0a84ff")
                                                    : (Backend.theme.text2 || "#99f5f5f7")
                                                // a small nudge as it's picked
                                                scale: navItem.active ? 1.0 : 0.92
                                                Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
                                            }

                                            Text {
                                                text: modelData.title
                                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                                font.pixelSize: 13
                                                font.weight: navItem.active ? Font.DemiBold : Font.Normal
                                                color: navItem.active
                                                    ? (Backend.theme.text || "#f5f5f7")
                                                    : (Backend.theme.text2 || "#b3f5f5f7")
                                                Behavior on color { ColorAnimation { duration: Motion.fast } }
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                            }
                                        }

                                        MouseArea {
                                            id: navMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: settingsWin.goSection(modelData.key)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ================================================================
            // Right Content Scroll Area
            // ================================================================
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                IconButton {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    size: 32
                    glyph: ""
                    iconSize: 11
                    z: 10
                    onClicked: Backend.dispatch("settings:close")
                }

                Flickable {
                    id: pageScroll
                    anchors.fill: parent
                    anchors.topMargin: 12
                    anchors.bottomMargin: 12
                    contentWidth: width
                    contentHeight: contentCol.implicitHeight + 36
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    // thin, and only while there is more to see
                    ScrollBar.vertical: ScrollBar {
                        policy: pageScroll.contentHeight > pageScroll.height + 1 ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                        width: 10
                        contentItem: Rectangle {
                            implicitWidth: 4
                            radius: 2
                            color: Backend.theme.text3 || "#66f5f5f7"
                            opacity: parent.active ? 0.9 : 0.45
                            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                        }
                    }

                    ColumnLayout {
                        id: contentCol
                        width: pageScroll.width - 68
                        x: 32
                        y: 10
                        spacing: 18

                        // sections that match the search (or the open one)
                        readonly property int shownCount: {
                            var n = 0
                            for (var i = 0; i < children.length; ++i)
                                if (children[i] !== noMatch && children[i].visible) n++
                            return n
                        }
                        // every section a search asked for is built (until then "nothing matches"
                        // could only mean "not read yet")
                        readonly property bool allBuilt: {
                            for (var i = 0; i < children.length; ++i) {
                                var c = children[i]
                                if (c.sectionKey !== undefined && c.status !== Loader.Ready) return false
                            }
                            return true
                        }

                        // One file per section, in qml/settings/, each in a SectionSlot (built when
                        // first needed). It shows while it's the open section (or matches the
                        // search) through win.showSec().
                        SectionSlot { sectionKey: "general"; win: settingsWin; sourceComponent: Component { GeneralSection { win: settingsWin } } }
                        SectionSlot { sectionKey: "look"; win: settingsWin; sourceComponent: Component { AppearanceSection { win: settingsWin } } }
                        SectionSlot { sectionKey: "size"; win: settingsWin; sourceComponent: Component { SizeSection { win: settingsWin } } }
                        SectionSlot { sectionKey: "visibility"; win: settingsWin; sourceComponent: Component { VisibilitySection { win: settingsWin } } }
                        SectionSlot { sectionKey: "mouse"; win: settingsWin; sourceComponent: Component { MouseSection { win: settingsWin } } }
                        SectionSlot { sectionKey: "motion"; win: settingsWin; sourceComponent: Component { MotionSection { win: settingsWin } } }
                        SectionSlot { sectionKey: "events"; win: settingsWin; sourceComponent: Component { NotificationsSection { win: settingsWin } } }
                        SectionSlot { sectionKey: "pages"; win: settingsWin; sourceComponent: Component { PagesSection { win: settingsWin } } }
                        SectionSlot { sectionKey: "media"; win: settingsWin; sourceComponent: Component { MediaSection { win: settingsWin } } }
                        SectionSlot { sectionKey: "tools"; win: settingsWin; sourceComponent: Component { ToolsSection { win: settingsWin } } }
                        SectionSlot { sectionKey: "ai"; win: settingsWin; sourceComponent: Component { AiSection { win: settingsWin } } }
                        SectionSlot { sectionKey: "launcher"; win: settingsWin; sourceComponent: Component { LauncherSection { win: settingsWin } } }
                        SectionSlot { sectionKey: "extensions"; win: settingsWin; sourceComponent: Component { ExtensionsSection { win: settingsWin } } }
                        SectionSlot { sectionKey: "shortcuts"; win: settingsWin; sourceComponent: Component { ShortcutsSection { win: settingsWin } } }
                        SectionSlot { sectionKey: "advanced"; win: settingsWin; sourceComponent: Component { AdvancedSection { win: settingsWin } } }
                        SectionSlot { sectionKey: "about"; win: settingsWin; sourceComponent: Component { AboutSection { win: settingsWin } } }

                        // a search that finds nothing says so, instead of an empty page
                        ColumnLayout {
                            id: noMatch
                            visible: settingsWin.searching && contentCol.allBuilt && contentCol.shownCount === 0
                            Layout.preferredWidth: contentCol.width
                            Layout.topMargin: 60
                            spacing: 8
                            FluentIcon {
                                Layout.alignment: Qt.AlignHCenter
                                glyph: "search"
                                iconSize: 28
                                iconColor: Backend.theme.text3 || "#66f5f5f7"
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "Nothing matches “" + settingsWin.searchQuery.trim() + "”"
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                color: Backend.theme.text || "#f5f5f7"
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "Try another word, like clock, volume, theme or lyrics."
                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                font.pixelSize: 12
                                color: Backend.theme.text2 || "#99f5f5f7"
                            }
                        }
                    }
                }

                // Scrolled down, the page's top edge fades into the window instead of being cut.
                Rectangle {
                    id: topFade
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.top: pageScroll.top
                    height: 22
                    opacity: Math.min(1, pageScroll.contentY / 24)
                    readonly property color surf: Backend.theme.surface || "#0e0e12"
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: topFade.surf }
                        // the same color, see-through (plain "transparent" is black and greys the fade)
                        GradientStop { position: 1.0; color: Qt.rgba(topFade.surf.r, topFade.surf.g, topFade.surf.b, 0) }
                    }
                }
            }
        }
    }
}
