import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import "components"

Window {
    id: wizWin
    readonly property var s: Backend.settings || ({})
    readonly property var wState: Backend.windows || ({})
    readonly property int step: wState.wizardStep || 0
    readonly property bool installing: wState.installing || false
    readonly property string installError: wState.installError || ""
    readonly property bool runningInstalled: wState.runningInstalled || false

    // the six steps between the welcome (0) and the end (7)
    readonly property var stepNames: ["Welcome", "Install", "You", "Look", "Pages", "Notifications & AI", "Shortcuts", "All set"]

    property bool doInstall: !runningInstalled
    property bool desktopShortcut: wState.hasDesktopShortcut || false
    property bool startWithWindows: (wState.startup || false) || (wState.firstRun || false)

    width: Math.min(760, Screen.desktopAvailableWidth - 40)
    height: Math.min(560, Screen.desktopAvailableHeight - 40)
    x: Math.round((Screen.width - width) * 0.5)
    y: Math.round((Screen.height - height) * 0.5)
    visible: wState.wizardOpen || false
    color: "transparent"
    objectName: "wizardWindow"
    title: Backend.appName + " Setup"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Window
    // Loaded by a Loader with no window of its own: without this, Qt 6.7+ makes the Loader
    // the transient parent and defers showing this window forever.
    transientParent: null

    // ---- moving between steps ----------------------------------------------------------------
    // The step left behind slides out the way you're going and fades; the new one's blocks come in
    // from that side one after another (the cascade below). Back reverses the direction.
    property int prevStep: 0
    property int leaveStep: -1
    property real leaveT: 1
    property real enterT: 1
    property real stepDir: 1.0
    // the progress bar's fill, gliding between steps
    property real stepShown: step
    Behavior on stepShown { NumberAnimation { duration: Motion.slow; easing.type: Motion.settle } }

    onStepChanged: {
        stepDir = step >= prevStep ? 1.0 : -1.0
        leaveStep = prevStep
        prevStep = step
        leaveAnim.restart()
        enterAnim.restart()
        // the new step waits until the old one is mostly gone: two titles in one place, one fading
        // out and one in, read as a jumble
        startCascade(Motion.fast * 0.7)
        enteredStep()
    }

    NumberAnimation {
        id: leaveAnim
        target: wizWin
        property: "leaveT"
        from: 0
        to: 1
        duration: Motion.fast
        easing.type: Motion.exit
    }
    SequentialAnimation {
        id: enterAnim
        ScriptAction { script: wizWin.enterT = 0 }
        PauseAnimation { duration: Motion.ms(60) }
        NumberAnimation { target: wizWin; property: "enterT"; to: 1; duration: Motion.slow; easing.type: Motion.settle }
    }

    // ---- the cascade (as in Settings, see SettingCard): sideways, from the way you're going ----
    property real cascadeClock: 1e6
    readonly property real cascadeShiftX: 30 * stepDir
    readonly property real cascadePace: Motion.pace("cascade")
    property easingCurve cascadeEase: Motion.curve("cascade", Easing.OutQuint)

    function startCascade(delay) {
        cascadeAnim.stop()
        if (cascadePace <= 0.05 || !visible) {
            cascadeClock = 1e6
            return
        }
        var sc = Math.max(0.3, cascadePace)
        var wait = Math.round(delay || 0)
        cascadeAnim.from = -wait
        cascadeAnim.to = Math.round((420 + 55 * 6) * sc)
        cascadeAnim.duration = cascadeAnim.to + wait
        cascadeClock = -wait
        cascadeAnim.start()
    }

    function cascadeBeat(item, clock) {
        if (clock >= 1e5 || !item) return 1
        // only the step coming in cascades; the one leaving stays as it was
        for (var p = item.parent; p; p = p.parent) {
            if (p.isStepPage === true) {
                if (!p.current) return 1
                break
            }
        }
        var par = item.parent, ix = 0
        if (par) {
            for (var i = 0; i < par.children.length; ++i) {
                var c = par.children[i]
                if (c === item) break
                if (c.visible && c.height > 0) ix++
            }
        }
        var sc = Math.max(0.3, cascadePace)
        var t = (clock - Math.min(ix, 6) * 55 * sc) / (420 * sc)
        if (t <= 0) return 0
        if (t >= 1) return 1
        return cascadeEase.valueForProgress(t)
    }

    NumberAnimation {
        id: cascadeAnim
        target: wizWin
        property: "cascadeClock"
        easing.type: Easing.Linear
        onFinished: wizWin.cascadeClock = 1e6
    }

    // What a step does when it arrives.
    function enteredStep() {
        if (step === 0) heroAnim.restart()
        if (step === 2) Qt.callLater(function() { wizNameInput.forceActiveFocus() })
        else shell.forceActiveFocus()
        // the sign-in status, fresh
        if (step === 5) Backend.dispatch("ai:checkStatus")
        if (step === 7) doneAnim.restart()
    }

    onVisibleChanged: {
        if (visible) {
            Backend.registerAuxWindow("wizard", wizWin)
            doInstall = !runningInstalled
            desktopShortcut = wState.hasDesktopShortcut || false
            startWithWindows = (wState.startup || false) || (wState.firstRun || false)
            prevStep = step
            leaveStep = -1
            startCascade()
            enteredStep()
            wizWin.requestActivate()
        }
    }
    Component.onCompleted: {
        if (visible) {
            startCascade()
            enteredStep()
        }
    }

    function goNext() {
        if (installing) return
        if (step === 1) {
            Backend.dispatch("wizard:install", {
                doInstall: wizWin.doInstall,
                desktop: wizWin.desktopShortcut,
                startup: wizWin.startWithWindows
            })
            return
        }
        if (step >= 7) {
            Backend.dispatch("wizard:finish", true)
            return
        }
        Backend.dispatch("wizard:setStep", step + 1)
    }

    function goBack() {
        if (installing || step <= 0) return
        Backend.dispatch("wizard:setStep", step - 1)
    }

    // The greeting as the island will say it (the same rule as Home's: the time of day, or the
    // greeting typed in Settings, with {name} filled in).
    function greetingFor(name) {
        var custom = (s.GreetingText || "").trim()
        if (custom.length > 0) return custom.replace(/\{name\}/g, name)
        var h = new Date().getHours()
        var g = h < 5 ? "Good evening" : (h < 12 ? "Good morning" : (h < 18 ? "Good afternoon" : "Good evening"))
        return name.length > 0 ? g + ", " + name : g
    }

    // A step: the page that shows while it's the step, and slides away when it isn't.
    component StepPage: Item {
        id: sp
        required property int stepIx
        readonly property bool isStepPage: true
        readonly property bool current: wizWin.step === stepIx
        readonly property bool leaving: !current && wizWin.leaveStep === stepIx && wizWin.leaveT < 1
        anchors.fill: parent
        visible: current || leaving
        // the blocks of a step coming in cascade on their own; without the cascade the page fades in
        opacity: current ? (wizWin.cascadePace > 0.05 ? 1 : wizWin.enterT) : 1 - wizWin.leaveT
        transform: Translate {
            x: sp.current ? (wizWin.cascadePace > 0.05 ? 0 : (1 - wizWin.enterT) * 24 * wizWin.stepDir)
                          : -wizWin.leaveT * 36 * wizWin.stepDir
        }
    }

    // A step's title and the line under it: the first block of its cascade.
    component StepTitle: ColumnLayout {
        id: stt
        property string title: ""
        property string sub: ""
        readonly property real arrive: wizWin.cascadeBeat(stt, wizWin.cascadeClock)
        opacity: arrive
        transform: Translate { x: (1 - stt.arrive) * wizWin.cascadeShiftX }
        Layout.fillWidth: true
        spacing: 3
        Text {
            text: stt.title
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 24
            font.weight: Font.DemiBold
            color: Backend.theme.text || "#f5f5f7"
        }
        Text {
            visible: text.length > 0
            text: stt.sub
            font.family: Backend.theme.fontFamily || "Segoe UI"
            font.pixelSize: 13
            color: Backend.theme.text2 || "#99f5f5f7"
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }

    // Any other block of a step that should come in with the cascade.
    component Beat: QtObject {
        required property Item target
        readonly property real v: wizWin.cascadeBeat(target, wizWin.cascadeClock)
    }

    Rectangle {
        id: shell
        anchors.fill: parent
        radius: 16
        color: Backend.theme.surface || "#0e0e12"
        border.width: 1
        border.color: Backend.theme.hairline || "#22ffffff"
        clip: true
        focus: true

        // Esc goes back a step (on the first one it closes, as nothing is set up yet); Enter goes on.
        Keys.onEscapePressed: {
            if (wizWin.step > 0) wizWin.goBack()
            else if (!wizWin.installing) Backend.dispatch("wizard:finish", false)
        }
        Keys.onReturnPressed: wizWin.goNext()
        Keys.onEnterPressed: wizWin.goNext()

        // Top Drag Area
        MouseArea {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 58
            onPressed: Backend.startWindowDrag(wizWin)
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 32
            anchors.rightMargin: 28
            anchors.topMargin: 20
            anchors.bottomMargin: 24
            spacing: 18

            // ---- header: where you are, and how far ----
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                // one segment per step; the ones done are filled, the current one fills as you
                // arrive, and a click on one you've done takes you back to it
                Row {
                    spacing: 4
                    Repeater {
                        model: 6
                        delegate: Rectangle {
                            id: seg
                            readonly property int segStep: index + 1
                            readonly property bool canGo: segStep < wizWin.step && !wizWin.installing
                            width: 26
                            height: 4
                            radius: 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: Backend.theme.hairline || "#24ffffff"
                            Rectangle {
                                height: parent.height
                                radius: parent.radius
                                width: parent.width * Math.max(0, Math.min(1, wizWin.stepShown - index))
                                color: Backend.theme.accent || "#0a84ff"
                            }
                            scale: segMa.containsMouse && seg.canGo ? 1.15 : 1
                            Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }
                            MouseArea {
                                id: segMa
                                anchors.fill: parent
                                anchors.margins: -8
                                hoverEnabled: true
                                cursorShape: seg.canGo ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: if (seg.canGo) Backend.dispatch("wizard:setStep", seg.segStep)
                            }
                        }
                    }
                }

                Text {
                    text: (wizWin.step >= 1 && wizWin.step <= 6)
                        ? "Step " + wizWin.step + " of 6 · " + wizWin.stepNames[wizWin.step]
                        : wizWin.stepNames[wizWin.step] || ""
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Backend.theme.text3 || "#66f5f5f7"
                    Layout.fillWidth: true
                }

                IconButton {
                    size: 30
                    glyph: ""
                    iconSize: 10
                    enabled: !wizWin.installing
                    opacity: enabled ? 1 : 0.4
                    onClicked: Backend.dispatch("wizard:finish", false)
                }
            }

            // ---- the steps ----
            Item {
                id: stage
                Layout.fillWidth: true
                Layout.fillHeight: true

                // Step 0: Welcome
                StepPage {
                    stepIx: 0

                    Column {
                        id: welcomeCol
                        anchors.centerIn: parent
                        spacing: 16

                        // the island, growing from a small pill into "Now playing"
                        Item {
                            id: heroBox
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 220
                            height: 50
                            Beat { id: heroBeat; target: heroBox }
                            opacity: heroBeat.v

                            Rectangle {
                                id: heroPill
                                anchors.centerIn: parent
                                width: 96 + (204 - 96) * wizWin.heroT
                                height: 34 + 12 * wizWin.heroT
                                radius: height / 2
                                color: "#000000"
                                border.width: 1
                                border.color: Backend.theme.accentEdge || "#730a84ff"

                                // a slow breath while the welcome is on screen
                                SequentialAnimation on scale {
                                    running: wizWin.visible && wizWin.step === 0 && Motion.on && wizWin.heroT >= 1
                                    loops: Animation.Infinite
                                    NumberAnimation { from: 1.0; to: 1.035; duration: Motion.ms(1800); easing.type: Motion.wave }
                                    NumberAnimation { from: 1.035; to: 1.0; duration: Motion.ms(1800); easing.type: Motion.wave }
                                }

                                // small: the time, as the closed island shows it
                                Text {
                                    anchors.centerIn: parent
                                    opacity: Math.max(0, 1 - wizWin.heroT * 2.5)
                                    text: Qt.formatTime(new Date(), (wizWin.s.Clock24h !== false) ? "HH:mm" : "h:mm")
                                    font.family: Backend.theme.fontFamily || "Segoe UI"
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    color: "#f5f5f7"
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 14
                                    spacing: 10
                                    opacity: Math.max(0, (wizWin.heroT - 0.45) / 0.55)

                                    Rectangle {
                                        width: 28; height: 28; radius: 8
                                        color: Backend.theme.accent || "#0a84ff"
                                        FluentIcon {
                                            anchors.centerIn: parent
                                            glyph: "music"; iconSize: 13; iconColor: Backend.theme.onAccent || "#ffffff"
                                        }
                                    }

                                    Text {
                                        text: "Now playing"
                                        font.family: Backend.theme.fontFamily || "Segoe UI"
                                        font.pixelSize: 13; font.weight: Font.DemiBold
                                        color: "#f5f5f7"
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }

                                    EqualizerBars {
                                        barCount: 4; barWidth: 3; maxBarHeight: 16
                                        barColor: Backend.theme.accent || "#0a84ff"
                                        playing: wizWin.step === 0 && wizWin.visible; mode: 0
                                    }
                                }
                            }
                        }

                        Text {
                            id: welcomeTitle
                            anchors.horizontalCenter: parent.horizontalCenter
                            Beat { id: wtBeat; target: welcomeTitle }
                            opacity: wtBeat.v
                            transform: Translate { y: (1 - wtBeat.v) * 10 }
                            text: "Welcome to " + Backend.appName
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 28; font.weight: Font.DemiBold
                            color: Backend.theme.text || "#f5f5f7"
                        }

                        Text {
                            id: welcomeText
                            anchors.horizontalCenter: parent.horizontalCenter
                            Beat { id: wxBeat; target: welcomeText }
                            opacity: wxBeat.v
                            transform: Translate { y: (1 - wxBeat.v) * 10 }
                            width: 500
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: "A living notch at the top of your screen: music, timers, notifications, files, AI chat and more.\nLet's set it up. It takes about a minute."
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 14
                            lineHeight: 1.35
                            color: Backend.theme.text2 || "#99f5f5f7"
                        }

                        Text {
                            id: welcomeKeys
                            anchors.horizontalCenter: parent.horizontalCenter
                            Beat { id: wkBeat; target: welcomeKeys }
                            opacity: wkBeat.v * 0.9
                            text: "Press Enter to begin"
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 11
                            color: Backend.theme.text3 || "#66f5f5f7"
                        }
                    }
                }

                // Step 1: Install
                StepPage {
                    stepIx: 1

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 14

                        StepTitle {
                            title: wizWin.runningInstalled ? "Installed" : "Install on this PC"
                            sub: wizWin.runningInstalled
                                ? "This copy runs from your Programs folder. Choose how it starts."
                                : "Copies " + Backend.appName + " to your user Programs folder (no admin needed), with Start menu and Apps & features entries."
                        }

                        SettingCard {
                            SettingRow {
                                visible: !wizWin.runningInstalled
                                available: !wizWin.installing
                                title: "Install to user folder"
                                desc: wizWin.wState.installDir || "%LOCALAPPDATA%\\Programs\\FluxIsland"
                                ToggleSwitch {
                                    checked: wizWin.doInstall
                                    onToggled: function(v) { wizWin.doInstall = v }
                                }
                            }
                            SettingRow {
                                available: !wizWin.installing
                                title: "Start with Windows"
                                desc: "The island appears right after you sign in."
                                ToggleSwitch {
                                    checked: wizWin.startWithWindows
                                    onToggled: function(v) { wizWin.startWithWindows = v }
                                }
                            }
                            SettingRow {
                                available: !wizWin.installing && (wizWin.doInstall || wizWin.runningInstalled)
                                title: "Desktop shortcut"
                                ToggleSwitch {
                                    checked: wizWin.desktopShortcut
                                    onToggled: function(v) { wizWin.desktopShortcut = v }
                                }
                            }
                        }

                        // it didn't work: what went wrong, and what to do
                        Rectangle {
                            id: errBox
                            Layout.fillWidth: true
                            visible: wizWin.installError.length > 0 && !wizWin.installing
                            implicitHeight: errRow.implicitHeight + 22
                            radius: 12
                            color: Backend.theme.redSoft || "#33ff453a"
                            opacity: visible ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Motion.normal } }

                            RowLayout {
                                id: errRow
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 10
                                FluentIcon {
                                    glyph: "info"
                                    iconSize: 15
                                    iconColor: Backend.theme.red || "#ff453a"
                                    Layout.alignment: Qt.AlignTop
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        text: "It couldn't be installed"
                                        font.family: Backend.theme.fontFamily || "Segoe UI"
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        color: Backend.theme.text || "#f5f5f7"
                                    }
                                    Text {
                                        text: wizWin.installError + "\nTry again (close other copies of " + Backend.appName + " first), or turn off Install to keep using it from where it is."
                                        font.family: Backend.theme.fontFamily || "Segoe UI"
                                        font.pixelSize: 12
                                        color: Backend.theme.text2 || "#99f5f5f7"
                                        wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }
                    }
                }

                // Step 2: You
                StepPage {
                    stepIx: 2

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 14

                        StepTitle {
                            title: "What should we call you?"
                            sub: "Your name appears in the greeting, on Home and in the AI chat."
                        }

                        ColumnLayout {
                            id: nameBlock
                            Layout.fillWidth: true
                            spacing: 8
                            Beat { id: nbBeat; target: nameBlock }
                            opacity: nbBeat.v
                            transform: Translate { x: (1 - nbBeat.v) * wizWin.cascadeShiftX }

                            Rectangle {
                                Layout.fillWidth: true
                                height: 44
                                radius: 12
                                color: Backend.theme.raised || "#17171b"
                                // the edge lights up while you type
                                Rectangle {
                                    anchors.fill: parent
                                    radius: parent.radius
                                    color: "transparent"
                                    border.width: wizNameInput.activeFocus ? 1.5 : 1
                                    border.color: wizNameInput.activeFocus
                                        ? (Backend.theme.accent || "#0a84ff")
                                        : (Backend.theme.hairline || "#18ffffff")
                                    Behavior on border.color { ColorAnimation { duration: Motion.fast } }
                                }
                                TextInput {
                                    id: wizNameInput
                                    clip: true
                                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                                    verticalAlignment: TextInput.AlignVCenter
                                    font.family: Backend.theme.fontFamily || "Segoe UI"; font.pixelSize: 15
                                    color: Backend.theme.text || "#f5f5f7"
                                    selectionColor: Backend.theme.accent || "#0a84ff"
                                    // Seeded once, not bound: every keystroke saves the trimmed name, and a binding
                                    // would feed it straight back (a binding loop that also ate the space between
                                    // first and last name as you typed it).
                                    Component.onCompleted: text = wizWin.s.UserName || ""
                                    Text {
                                        visible: wizNameInput.text.length === 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Your name (optional)"
                                        font: wizNameInput.font; color: Backend.theme.text3 || "#66f5f5f7"
                                    }
                                    // (only a real change is saved: filling the box as the step opens isn't one)
                                    onTextChanged: if (text.trim() !== (wizWin.s.UserName || "")) Backend.dispatch("settings:set", { key: "UserName", value: text.trim() })
                                    onAccepted: wizWin.goNext()
                                }
                            }

                            // how the island will greet you, as you type
                            RowLayout {
                                Layout.leftMargin: 4
                                spacing: 8
                                opacity: (wizWin.s.Welcome !== false) ? 1 : 0.45
                                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                                Text {
                                    text: "The island says"
                                    font.family: Backend.theme.fontFamily || "Segoe UI"
                                    font.pixelSize: 12
                                    color: Backend.theme.text3 || "#66f5f5f7"
                                }
                                Rectangle {
                                    implicitWidth: greetText.implicitWidth + 24
                                    implicitHeight: 26
                                    radius: 13
                                    color: "#000000"
                                    border.width: 1
                                    border.color: Backend.theme.hairline || "#22ffffff"
                                    Behavior on implicitWidth { NumberAnimation { duration: Motion.fast; easing.type: Motion.enter } }
                                    clip: true
                                    Text {
                                        id: greetText
                                        anchors.centerIn: parent
                                        text: wizWin.greetingFor(wizNameInput.text.trim())
                                        font.family: Backend.theme.fontFamily || "Segoe UI"
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: "#f5f5f7"
                                    }
                                }
                            }
                        }

                        SettingCard {
                            SettingRow {
                                title: "Say hello on start"
                                desc: "A short greeting on the island when it starts."
                                ToggleSwitch {
                                    checked: wizWin.s.Welcome !== false
                                    onToggled: function(v) { Backend.dispatch("settings:set", { key: "Welcome", value: v }) }
                                }
                            }
                            SettingRow {
                                title: "See it on the island"
                                PillButton {
                                    glyph: "play"
                                    text: "Show greeting"
                                    onClicked: Backend.dispatch("settings:previewWelcome")
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }
                    }
                }

                // Step 3: Look
                StepPage {
                    stepIx: 3

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 14

                        StepTitle {
                            title: "Make it yours"
                            sub: "Everything changes live on the island at the top of your screen."
                        }

                        RowLayout {
                            id: styleRow
                            Layout.fillWidth: true
                            spacing: 12
                            Beat { id: srBeat; target: styleRow }
                            opacity: srBeat.v
                            transform: Translate { x: (1 - srBeat.v) * wizWin.cascadeShiftX }

                            Repeater {
                                model: [
                                    { id: 0, title: "Pill", sub: "Floats below the top edge" },
                                    { id: 1, title: "Notch", sub: "Hangs from the top edge" }
                                ]
                                delegate: Rectangle {
                                    id: styleCard
                                    readonly property bool chosen: (wizWin.s.Style || 0) === modelData.id
                                    Layout.fillWidth: true
                                    height: 116
                                    radius: 14
                                    color: Backend.theme.raised || "#17171b"
                                    scale: styleMa.pressed ? 0.98 : 1
                                    Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }

                                    // the top of a screen, with the island as it would sit there
                                    Rectangle {
                                        id: screenTop
                                        x: 12; y: 12
                                        width: parent.width - 24
                                        height: 54
                                        radius: 8
                                        clip: true
                                        gradient: Gradient {
                                            GradientStop { position: 0.0; color: Qt.darker(Backend.theme.raised || "#222228", 1.25) }
                                            GradientStop { position: 1.0; color: Backend.theme.surface || "#0b0b0d" }
                                        }
                                        IslandShape {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: modelData.id === 1 ? 0 : 9
                                            bodyW: 92
                                            bodyH: 24
                                            cornerR: 12
                                            earS: modelData.id === 1 ? 9 : 0
                                            attached: modelData.id === 1
                                            showFill: true
                                            showOutline: true
                                            Text {
                                                anchors.centerIn: parent
                                                anchors.verticalCenterOffset: modelData.id === 1 ? -1 : 0
                                                text: Qt.formatTime(new Date(), (wizWin.s.Clock24h !== false) ? "HH:mm" : "h:mm")
                                                font.family: Backend.theme.fontFamily || "Segoe UI"
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                                color: Backend.theme.text || "#f5f5f7"
                                            }
                                        }
                                    }

                                    Column {
                                        x: 16
                                        anchors.top: screenTop.bottom
                                        anchors.topMargin: 10
                                        spacing: 2
                                        Text {
                                            text: modelData.title
                                            font.family: Backend.theme.fontFamily || "Segoe UI"; font.pixelSize: 14; font.weight: Font.DemiBold
                                            color: Backend.theme.text || "#f5f5f7"
                                        }
                                        Text {
                                            text: modelData.sub
                                            font.family: Backend.theme.fontFamily || "Segoe UI"; font.pixelSize: 11
                                            color: Backend.theme.text2 || "#99f5f5f7"
                                        }
                                    }

                                    // the edge: accent when chosen (drawn over the fill)
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: parent.radius
                                        color: "transparent"
                                        border.width: styleCard.chosen ? 2 : 1
                                        border.color: styleCard.chosen ? (Backend.theme.accent || "#0a84ff")
                                            : (styleMa.containsMouse ? (Backend.theme.glassEdge || "#33ffffff") : (Backend.theme.hairline || "#18ffffff"))
                                        Behavior on border.color { ColorAnimation { duration: Motion.fast } }
                                    }

                                    // the tick on the chosen one
                                    Rectangle {
                                        anchors.right: parent.right; anchors.bottom: parent.bottom
                                        anchors.margins: 12
                                        width: 20; height: 20; radius: 10
                                        color: Backend.theme.accent || "#0a84ff"
                                        scale: styleCard.chosen ? 1 : 0
                                        opacity: styleCard.chosen ? 1 : 0
                                        Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
                                        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                                        FluentIcon {
                                            anchors.centerIn: parent
                                            glyph: "check"; iconSize: 11
                                            iconColor: Backend.theme.onAccent || "#ffffff"
                                        }
                                    }

                                    MouseArea {
                                        id: styleMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Backend.dispatch("settings:set", { key: "Style", value: modelData.id })
                                    }
                                }
                            }
                        }

                        SettingCard {
                            SettingRow {
                                id: themeRow
                                // every theme but Custom (that one is set up in Settings)
                                readonly property var choices: (Backend.theme.palettes || []).filter(function(p) { return p.key !== "custom" })
                                readonly property string current: wizWin.s.Palette || "oled"
                                title: "Theme"
                                desc: {
                                    var all = Backend.theme.palettes || []
                                    for (var i = 0; i < all.length; ++i)
                                        if (all[i].key === themeRow.current)
                                            return all[i].label + (all[i].key === "wallpaper" ? ": colors from your desktop picture" : "")
                                    return ""
                                }
                                Row {
                                    spacing: 5
                                    Repeater {
                                        model: themeRow.choices
                                        delegate: Rectangle {
                                            id: sw
                                            readonly property bool chosen: themeRow.current === modelData.key
                                            width: 28; height: 28; radius: 14
                                            color: modelData.surface || "#111"
                                            scale: chosen ? 1.12 : (swMa.containsMouse ? 1.08 : 1)
                                            Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 11; height: 11; radius: 5.5
                                                color: modelData.accent || "#0a84ff"
                                            }
                                            Rectangle {
                                                anchors.fill: parent
                                                anchors.margins: -3
                                                radius: width / 2
                                                color: "transparent"
                                                border.width: 2
                                                border.color: Backend.theme.accent || "#0a84ff"
                                                opacity: sw.chosen ? 1 : 0
                                                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                                            }
                                            Rectangle {
                                                anchors.fill: parent
                                                radius: width / 2
                                                color: "transparent"
                                                border.width: 1
                                                border.color: "#33ffffff"
                                            }
                                            MouseArea {
                                                id: swMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Backend.dispatch("settings:set", { key: "Palette", value: modelData.key })
                                            }
                                        }
                                    }
                                }
                            }
                            SettingRow {
                                title: "Typeface"
                                SegmentedControl {
                                    model: ["Inter", "Segoe UI", "JetBrains"]
                                    segWidth: 84
                                    currentIndex: (wizWin.s.Font === 0) ? 0 : ((wizWin.s.Font === 1) ? 1 : 2)
                                    onSelected: function(i) {
                                        Backend.dispatch("settings:set", { key: "Font", value: [0, 1, 3][i] })
                                    }
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }
                    }
                }

                // Step 4: Pages
                StepPage {
                    stepIx: 4

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 14

                        StepTitle {
                            title: "Pick your pages"
                            sub: "Turn off what you won't use. You can reorder them any time in Settings → Pages & Home."
                        }

                        GridLayout {
                            id: pageGrid
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 10
                            rowSpacing: 8
                            Beat { id: pgBeat; target: pageGrid }
                            opacity: pgBeat.v
                            transform: Translate { x: (1 - pgBeat.v) * wizWin.cascadeShiftX }

                            Repeater {
                                model: (wizWin.s.pageRows || []).filter(function(r) { return r.canHide })
                                delegate: Rectangle {
                                    id: pageTile
                                    readonly property bool on: modelData.visible !== false
                                    Layout.fillWidth: true; height: 48; radius: 12
                                    color: tileMa.containsMouse ? (Backend.theme.hover || "#222228") : (Backend.theme.raised || "#17171b")
                                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                                    border.width: 1; border.color: Backend.theme.hairline || "#18ffffff"

                                    // the whole tile switches it
                                    MouseArea {
                                        id: tileMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Backend.dispatch("settings:togglePageVis", modelData.key)
                                    }

                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 12; spacing: 10
                                        FluentIcon {
                                            glyph: modelData.glyph || ""; iconSize: 15
                                            iconColor: pageTile.on ? (Backend.theme.accent || "#0a84ff") : (Backend.theme.text3 || "#66f5f5f7")
                                        }
                                        Text {
                                            text: modelData.label || ""
                                            font.family: Backend.theme.fontFamily || "Segoe UI"; font.pixelSize: 13; font.weight: Font.Medium
                                            color: pageTile.on ? (Backend.theme.text || "#f5f5f7") : (Backend.theme.text2 || "#99f5f5f7")
                                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                                            Layout.fillWidth: true
                                        }
                                        ToggleSwitch {
                                            checked: pageTile.on
                                            onToggled: Backend.dispatch("settings:togglePageVis", modelData.key)
                                        }
                                    }
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }
                    }
                }

                // Step 5: Notifications & AI
                StepPage {
                    stepIx: 5

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 14

                        StepTitle {
                            title: "Notifications & AI"
                            sub: "Both are optional and can be changed later in Settings."
                        }

                        SettingCard {
                            SettingRow {
                                title: "Notifications from other apps"
                                desc: "Messages, mail and the like show on the island."
                                ToggleSwitch {
                                    checked: wizWin.s.EvApps !== false
                                    onToggled: function(v) { Backend.dispatch("settings:set", { key: "EvApps", value: v }) }
                                }
                            }
                            SettingRow {
                                title: "System events"
                                desc: "Volume, battery, charging, Bluetooth, Wi-Fi…"
                                ToggleSwitch {
                                    checked: (wizWin.s.EvVolume !== false) || (wizWin.s.EvCharging !== false)
                                    onToggled: function(v) { Backend.dispatch("settings:toggleSystemEventsMaster", v) }
                                }
                            }
                        }

                        SettingCard {
                            SettingRow {
                                id: aiRow
                                readonly property string provider: wizWin.s.AiProvider || "claude"
                                readonly property var ai: Backend.ai || ({})
                                readonly property var st: (ai.statuses || {})[provider] || null
                                title: "AI chat"
                                desc: {
                                    if (!aiRow.st) return "Sign in through the AI's own app in your browser, or skip for now."
                                    if (aiRow.st.signedIn) return "Signed in with the " + (aiRow.st.cliName || "its") + " app. You're ready to chat."
                                    if (aiRow.ai.statusChecking) return "Checking…"
                                    return aiRow.st.cli ? "Not signed in yet: Sign in opens your browser."
                                        : "Sign in installs the " + (aiRow.st.cliName || "AI's") + " app, then opens your browser."
                                }
                                SegmentedControl {
                                    model: ["Claude", "Gemini", "GPT"]
                                    segWidth: 74
                                    currentIndex: {
                                        var p = aiRow.provider
                                        return p === "gemini" ? 1 : (p === "gpt" ? 2 : 0)
                                    }
                                    onSelected: function(i) {
                                        Backend.dispatch("ai:setProvider", ["claude", "gemini", "gpt"][i])
                                    }
                                }
                                PillButton {
                                    glyph: (aiRow.st && aiRow.st.signedIn) ? "check" : ""
                                    text: (aiRow.st && aiRow.st.signedIn) ? "Signed in" : "Sign in"
                                    selected: !!(aiRow.st && aiRow.st.signedIn)
                                    onClicked: Backend.dispatch("ai:signIn", aiRow.provider)
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }
                    }
                }

                // Step 6: Shortcuts
                StepPage {
                    stepIx: 6

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 14

                        StepTitle {
                            title: "Good to know"
                            sub: "Your shortcuts and gestures. Change any of them in Settings → Shortcuts."
                        }

                        SettingCard {
                            Repeater {
                                // the keys as they're set now (a changed or removed one shows as it is)
                                model: {
                                    var want = ["toggle", "launcher", "ai", "todo", "settings"]
                                    var rows = wizWin.s.hotkeyRows || []
                                    var out = []
                                    for (var w = 0; w < want.length; ++w)
                                        for (var i = 0; i < rows.length; ++i)
                                            if (rows[i].id === want[w]) out.push({ d: rows[i].label, k: rows[i].combo || "" })
                                    out.push({ d: "Open a page · Right-click for the menu · Drop files onto the Shelf", k: "Hover+Click+Drop", words: true })
                                    return out
                                }
                                delegate: SettingRow {
                                    title: modelData.d
                                    Row {
                                        spacing: 4
                                        Text {
                                            visible: modelData.k.length === 0
                                            text: "Not set"
                                            font.family: Backend.theme.fontFamily || "Segoe UI"
                                            font.pixelSize: 12
                                            color: Backend.theme.text3 || "#66f5f5f7"
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        // each key on its own cap
                                        Repeater {
                                            model: modelData.k.length > 0 ? modelData.k.split("+") : []
                                            delegate: Rectangle {
                                                height: 24
                                                width: Math.max(24, capText.implicitWidth + 14)
                                                radius: 6
                                                color: Backend.theme.surface || "#0b0b0d"
                                                border.width: 1
                                                border.color: Backend.theme.hairline || "#20ffffff"
                                                // the cap's lower lip
                                                Rectangle {
                                                    anchors.left: parent.left; anchors.right: parent.right
                                                    anchors.bottom: parent.bottom
                                                    anchors.leftMargin: 1; anchors.rightMargin: 1; anchors.bottomMargin: 1
                                                    height: 2
                                                    radius: 1
                                                    color: "#14ffffff"
                                                }
                                                Text {
                                                    id: capText
                                                    anchors.centerIn: parent
                                                    anchors.verticalCenterOffset: -1
                                                    text: modelData
                                                    font.family: modelData.length > 1 && /^[A-Z][a-z]+$/.test(modelData) && !/^(Ctrl|Alt|Shift|Win|Space|Enter|Tab)$/.test(modelData)
                                                        ? (Backend.theme.fontFamily || "Segoe UI") : (Backend.theme.monoFontFamily || "Consolas")
                                                    font.pixelSize: 11
                                                    color: Backend.theme.accent || "#0a84ff"
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }
                    }
                }

                // Step 7: Done
                StepPage {
                    stepIx: 7

                    Column {
                        id: doneCol
                        anchors.centerIn: parent
                        spacing: 14

                        Item {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 86; height: 86

                            // a ring that pops out, then the tick
                            Rectangle {
                                anchors.centerIn: parent
                                width: 86; height: 86; radius: 43
                                color: Backend.theme.greenSoft || "#2e30d158"
                                scale: 0.55 + 0.45 * wizWin.doneRing
                                opacity: Math.min(1, wizWin.doneRing * 1.6)
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                width: 86; height: 86; radius: 43
                                color: "transparent"
                                border.width: 2
                                border.color: Backend.theme.green || "#30d158"
                                // a ripple going out once as the tick lands
                                scale: 1 + 0.35 * wizWin.doneRipple
                                opacity: wizWin.doneRipple > 0 && wizWin.doneRipple < 1 ? (1 - wizWin.doneRipple) * 0.7 : 0
                            }
                            FluentIcon {
                                anchors.centerIn: parent
                                glyph: ""; iconSize: 36
                                iconColor: Backend.theme.green || "#30d158"
                                scale: 0.3 + 0.7 * wizWin.doneTick
                                opacity: wizWin.doneTick
                            }
                        }

                        Text {
                            id: doneTitle
                            anchors.horizontalCenter: parent.horizontalCenter
                            Beat { id: dtBeat; target: doneTitle }
                            opacity: dtBeat.v
                            transform: Translate { y: (1 - dtBeat.v) * 10 }
                            text: {
                                var nm = (wizWin.s.UserName || "").trim()
                                return "You're all set" + (nm.length > 0 ? (", " + nm) : "") + "!"
                            }
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 28; font.weight: Font.DemiBold
                            color: Backend.theme.text || "#f5f5f7"
                        }

                        Text {
                            id: doneText
                            anchors.horizontalCenter: parent.horizontalCenter
                            Beat { id: dxBeat; target: doneText }
                            opacity: dxBeat.v
                            transform: Translate { y: (1 - dxBeat.v) * 10 }
                            horizontalAlignment: Text.AlignHCenter
                            text: "Finish opens " + Backend.appName + " at the top of your screen.\nSettings are a right-click away."
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 13
                            lineHeight: 1.3
                            color: Backend.theme.text2 || "#99f5f5f7"
                        }
                    }
                }
            }

            // ---- footer ----
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                PillButton {
                    visible: wizWin.step < 7
                    enabled: !wizWin.installing
                    pillHeight: 36
                    text: "Skip setup"
                    onClicked: Backend.dispatch("wizard:finish", false)
                }

                Item { Layout.fillWidth: true }

                PillButton {
                    visible: wizWin.step > 0
                    enabled: !wizWin.installing
                    pillHeight: 36
                    hPad: 22
                    text: "Back"
                    onClicked: wizWin.goBack()
                }

                PillButton {
                    id: nextBtn
                    pillHeight: 36
                    hPad: 26
                    primary: true
                    animateWidth: true
                    busy: wizWin.installing
                    enabled: !wizWin.installing
                    glyph: wizWin.step === 7 ? "check" : ""
                    text: {
                        if (wizWin.step === 0) return "Get started"
                        if (wizWin.step === 1) {
                            if (wizWin.installing) return wizWin.doInstall && !wizWin.runningInstalled ? "Installing…" : "Saving…"
                            if (wizWin.installError.length > 0) return "Try again"
                            if (wizWin.doInstall && !wizWin.runningInstalled) return "Install"
                        }
                        if (wizWin.step === 7) return "Finish"
                        return "Next"
                    }
                    onClicked: wizWin.goNext()
                }
            }
        }

        // a handful of confetti as the last step lands
        ConfettiOverlay {
            id: confetti
            anchors.fill: parent
            originX: width / 2
            originY: height * 0.36
            z: 20
        }
    }

    // ---- the welcome's island and the end's tick ----------------------------------------------
    property real heroT: 1
    SequentialAnimation {
        id: heroAnim
        ScriptAction { script: wizWin.heroT = Motion.on ? 0 : 1 }
        PauseAnimation { duration: Motion.ms(160) }
        NumberAnimation { target: wizWin; property: "heroT"; to: 1; duration: Motion.ms(620); easing.type: Motion.pop }
    }

    property real doneRing: 1
    property real doneTick: 1
    property real doneRipple: 1
    SequentialAnimation {
        id: doneAnim
        ScriptAction { script: { wizWin.doneRing = Motion.on ? 0 : 1; wizWin.doneTick = Motion.on ? 0 : 1; wizWin.doneRipple = 1 } }
        PauseAnimation { duration: Motion.ms(120) }
        NumberAnimation { target: wizWin; property: "doneRing"; to: 1; duration: Motion.ms(420); easing.type: Motion.pop }
        ParallelAnimation {
            NumberAnimation { target: wizWin; property: "doneTick"; to: 1; duration: Motion.ms(360); easing.type: Motion.pop }
            SequentialAnimation {
                ScriptAction { script: { wizWin.doneRipple = 0; confetti.burst() } }
                NumberAnimation { target: wizWin; property: "doneRipple"; to: 1; duration: Motion.ms(700); easing.type: Motion.enter }
            }
        }
    }
}
