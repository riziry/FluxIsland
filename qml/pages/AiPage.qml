import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import "../components"

// The AI chat. The same page runs on the island and in the floating window (`floating`), which
// is popped out from here and docks back from its own header.
Item {
    id: aiPage
    readonly property var a: Backend.ai || ({})
    readonly property var messages: a.messages || []
    readonly property var pendingImages: a.pendingImages || []
    readonly property bool busy: a.busy || false
    property string popupMode: "" // "" | "models" | "usage"
    // in the floating window (no Larger toggle, no pop-out, the window owns the keyboard)
    property bool floating: false
    // the chat currently lives in the floating window: only that copy of the page takes focus
    readonly property bool chatIsHere: floating === (Backend.settings.AiFloat === true)

    readonly property string fontFamily: Backend.theme.fontFamily || "Segoe UI"
    readonly property color accent: Backend.theme.accent || "#0a84ff"
    readonly property color brand: a.brandColor || "#d97757"
    readonly property bool hasDraft: chatInput.text.trim().length > 0 || pendingImages.length > 0

    CascadeBeats { id: beats; pageKey: "ai"; count: 3 }

    // Banners slide open instead of popping the thread down
    component Banner: Item {
        id: ban
        property bool shown: false
        property color tint: "#2eff9f0a"
        default property alias content: inner.data
        Layout.fillWidth: true
        implicitHeight: shown ? inner.implicitHeight : 0
        Behavior on implicitHeight { NumberAnimation { duration: Motion.normal; easing.type: Motion.enter } }
        visible: implicitHeight > 0.5
        clip: true
        opacity: shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.normal; easing.type: Motion.enter } }
        Rectangle {
            id: inner
            width: parent.width
            implicitHeight: childrenRect.height
            radius: 10
            color: ban.tint
        }
    }

    // set once the page is built: messages that arrive later come in with a small entrance
    property bool ready: false
    Component.onCompleted: {
        syncMessages()
        Qt.callLater(function() { aiPage.ready = true; aiPage.scrollToEnd(false) })
    }

    Connections {
        target: Backend
        function onFocusInputRequested(target) {
            if (target === "ai" && aiPage.chatIsHere) {
                chatInput.forceActiveFocus()
            }
        }
    }

    // ---- messages ------------------------------------------------------------------------------
    // One row per message, appended as the thread grows (a plain count model would rebuild every
    // bubble, and re-render its Markdown, each time a message is added). Rows read their message by
    // index; a new chat (fewer messages) starts the list over.
    ListModel { id: msgModel }
    function syncMessages() {
        var n = messages.length
        if (n < msgModel.count) msgModel.clear()
        while (msgModel.count < n) msgModel.append({ i: msgModel.count })
    }

    onMessagesChanged: {
        syncMessages()
        Qt.callLater(function() { aiPage.scrollToEnd(aiPage.visible && Motion.on) })
    }

    // Pinned to the newest message until the user scrolls up to read; while pinned, the thread
    // follows anything that grows it (a streamed chunk, Markdown settling its height, a resize).
    property bool stick: true
    property bool scrolling: false
    function scrollToEnd(animate) {
        stick = true
        var target = Math.max(0, msgScroll.contentHeight - msgScroll.height)
        if (animate && Math.abs(target - msgScroll.contentY) > 2) {
            scrollAnim.to = target
            scrollAnim.restart()
        } else {
            scrollAnim.stop()
            scrolling = true
            msgScroll.contentY = target
            scrolling = false
        }
    }

    // While a reply streams in and the user has scrolled up, the jump button shows a dot
    readonly property var streamBlocks: a.streamBlocks || []
    onStreamBlocksChanged: if (!stick && busy) jumpBtn.unread = true
    onBusyChanged: if (busy && stick) Qt.callLater(function() { aiPage.scrollToEnd(true) })

    NumberAnimation {
        id: scrollAnim
        target: msgScroll
        property: "contentY"
        duration: Motion.slow
        easing.type: Motion.settle
        // the thread may have grown while it glided: land on the real end
        onFinished: if (aiPage.stick) aiPage.scrollToEnd(false)
    }

    function send() {
        if (busy || !hasDraft) return
        var msg = chatInput.text
        chatInput.text = ""
        sendBtn.kick()
        Backend.dispatch("ai:send", msg)
    }

    // The last thing the user asked (↑ in an empty box brings it back to edit)
    function lastUserText() {
        for (var i = messages.length - 1; i >= 0; --i) {
            if ((messages[i] || {}).role === "user") return messages[i].content || ""
        }
        return ""
    }

    // the floating window, back out of its edge tab, puts the cursor in the box
    function focusInput() {
        if (chatIsHere) chatInput.forceActiveFocus()
    }

    function editText(t) {
        if (!floating) Backend.setKeyboardFocusAllowed(true, true)
        chatInput.text = t
        chatInput.forceActiveFocus()
        chatInput.cursorPosition = chatInput.text.length
    }

    function togglePopup(mode) {
        if (popupMode === mode) {
            popupMode = ""
            return
        }
        popupMode = mode
        if (mode === "models") Backend.dispatch("ai:fetchModels")
        if (mode === "usage") Backend.dispatch("ai:fetchUsage")
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: aiPage.floating ? 4 : 10
        anchors.bottomMargin: aiPage.floating ? 12 : 6
        spacing: 6

        // 1. Header (Provider pills + Model & Method chips + Action icons)
        ColumnLayout {
            id: header
            Layout.fillWidth: true
            spacing: 5
            // above the thread, so the buttons' tooltips are never drawn under it
            z: 3
            opacity: beats.beat(0)
            transform: Translate { y: beats.lift(0) }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                // Provider switcher: one highlight glides to the picked provider
                Rectangle {
                    id: provBox
                    implicitHeight: 28
                    implicitWidth: provRow.implicitWidth + 6
                    radius: 14
                    color: "#10ffffff"
                    property Item activeItem: null

                    Rectangle {
                        id: provThumb
                        visible: provBox.activeItem !== null
                        y: 2
                        height: 24
                        radius: 12
                        x: provBox.activeItem ? provRow.x + provBox.activeItem.x : 3
                        width: provBox.activeItem ? provBox.activeItem.width : 0
                        color: Backend.theme.hover || "#2c2c34"
                        Behavior on x { enabled: provThumb.width > 0; NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
                        Behavior on width { enabled: provThumb.width > 0; NumberAnimation { duration: Motion.normal; easing.type: Motion.enter } }
                    }

                    Row {
                        id: provRow
                        anchors.centerIn: parent
                        spacing: 2

                        Repeater {
                            model: [
                                { id: "claude", label: "Claude", dot: "#d97757" },
                                { id: "gemini", label: "Gemini", dot: "#7b9cff" },
                                { id: "gpt", label: "GPT", dot: "#10a37f" }
                            ]

                            delegate: Item {
                                id: provItem
                                readonly property bool active: (aiPage.a.provider || "claude") === modelData.id
                                height: 24
                                width: pRow.implicitWidth + 18
                                onActiveChanged: if (active) provBox.activeItem = provItem
                                Component.onCompleted: if (active) provBox.activeItem = provItem

                                Row {
                                    id: pRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Rectangle {
                                        width: 7
                                        height: 7
                                        radius: 3.5
                                        color: modelData.dot
                                        anchors.verticalCenter: parent.verticalCenter
                                        scale: provItem.active ? 1.0 : 0.75
                                        Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
                                    }

                                    Text {
                                        text: modelData.label
                                        font.family: aiPage.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: provItem.active || provMa.containsMouse ? (Backend.theme.text || "#f5f5f7") : (Backend.theme.text2 || "#99f5f5f7")
                                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    id: provMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        aiPage.popupMode = ""
                                        Backend.dispatch("ai:setProvider", modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                // Action Buttons
                IconButton {
                    size: 28
                    glyph: ""
                    iconSize: 12
                    tooltipText: "Sign in"
                    onClicked: Backend.dispatch("ai:signIn", aiPage.a.provider || "claude")
                }

                IconButton {
                    id: usageBtn
                    size: 28
                    glyph: ""
                    iconSize: 12
                    tooltipText: "Usage"
                    normalBg: aiPage.popupMode === "usage" ? (Backend.theme.hover || "#222228") : "transparent"
                    onClicked: aiPage.togglePopup("usage")
                }

                IconButton {
                    visible: !aiPage.floating
                    size: 28
                    glyph: (Backend.island.aiBig || false) ? "" : ""
                    iconSize: 12
                    tooltipText: (Backend.island.aiBig || false) ? "Smaller" : "Larger"
                    onClicked: Backend.dispatch("ai:toggleBig")
                }

                IconButton {
                    visible: !aiPage.floating
                    size: 28
                    glyph: "popout"
                    iconSize: 12
                    tooltipText: "Pop out"
                    tooltipAlign: 1
                    onClicked: {
                        aiPage.popupMode = ""
                        Backend.dispatch("ai:float", { value: true })
                    }
                }

                IconButton {
                    size: 28
                    glyph: ""
                    iconSize: 12
                    tooltipText: "New chat"
                    tooltipAlign: 1
                    enabled: aiPage.messages.length > 0 || aiPage.busy
                    onClicked: {
                        aiPage.popupMode = ""
                        Backend.dispatch("ai:newChat")
                    }
                }
            }

            // Model Selector Chip + Connection Method Chip
            Row {
                spacing: 6

                Rectangle {
                    id: modelChip
                    height: 24
                    width: mdlRow.implicitWidth + 18
                    radius: 12
                    color: (mChipMa.containsMouse || aiPage.popupMode === "models") ? (Backend.theme.hover || "#222228") : (Backend.theme.raised || "#17171b")
                    Behavior on color { ColorAnimation { duration: Motion.fast } }

                    Row {
                        id: mdlRow
                        anchors.centerIn: parent
                        spacing: 5

                        Text {
                            text: aiPage.a.modelLabel || "Default model"
                            font.family: aiPage.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Backend.theme.text2 || "#99f5f5f7"
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        FluentIcon {
                            glyph: ""
                            iconSize: 8
                            iconColor: Backend.theme.text3 || "#66f5f5f7"
                            anchors.verticalCenter: parent.verticalCenter
                            rotation: aiPage.popupMode === "models" ? 180 : 0
                            Behavior on rotation { NumberAnimation { duration: Motion.normal; easing.type: Motion.move } }
                        }
                    }

                    MouseArea {
                        id: mChipMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: aiPage.togglePopup("models")
                    }
                }

                Rectangle {
                    height: 24
                    width: methTxt.implicitWidth + 18
                    radius: 12
                    color: methMa.containsMouse ? (Backend.theme.hover || "#222228") : (Backend.theme.raised || "#17171b")
                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                    Behavior on width { NumberAnimation { duration: Motion.normal; easing.type: Motion.enter } }

                    Text {
                        id: methTxt
                        anchors.centerIn: parent
                        text: aiPage.a.methodChip || "Auto · Browser"
                        font.family: aiPage.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: Backend.theme.text2 || "#99f5f5f7"
                    }

                    MouseArea {
                        id: methMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.dispatch("ai:cycleMethod")
                    }
                }
            }
        }

        // High Usage Banner (`>= 80%`)
        Banner {
            shown: (aiPage.a.usage && aiPage.a.usage.highWarn) || false
            tint: Backend.theme.orangeSoft || "#2eff9f0a"
            Item {
                width: parent.width
                height: 26
                Text {
                    anchors.centerIn: parent
                    text: "Close to the rate limit · see Usage above"
                    font.family: aiPage.fontFamily
                    font.pixelSize: 11
                    color: Backend.theme.orange || "#ff9f0a"
                }
            }
        }

        // Error Banner (with a way to put it away)
        Banner {
            shown: (aiPage.a.error || "").length > 0
            tint: Backend.theme.redSoft || "#2eff453a"
            Item {
                width: parent.width
                height: errTxt.implicitHeight + 14
                Text {
                    id: errTxt
                    anchors.left: parent.left
                    anchors.right: errClose.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 10
                    anchors.rightMargin: 4
                    text: aiPage.a.error || ""
                    wrapMode: Text.WordWrap
                    font.family: aiPage.fontFamily
                    font.pixelSize: 12
                    color: Backend.theme.red || "#ff453a"
                }
                IconButton {
                    id: errClose
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    size: 22
                    iconSize: 9
                    glyph: "close"
                    iconColor: Backend.theme.red || "#ff453a"
                    onClicked: Backend.dispatch("ai:clearError")
                }
            }
        }

        // 2. Message Thread / Empty State
        Item {
            id: threadArea
            Layout.fillWidth: true
            Layout.fillHeight: true
            opacity: beats.beat(1)
            transform: Translate { y: beats.lift(1) }

            // Empty State
            Column {
                id: emptyState
                readonly property bool shown: aiPage.messages.length === 0 && !aiPage.busy
                anchors.centerIn: parent
                anchors.verticalCenterOffset: shown ? 0 : -10
                Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: Motion.slow; easing.type: Motion.enter } }
                spacing: 8
                visible: opacity > 0.01
                opacity: shown ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: emptyState.shown ? Motion.slow : Motion.fast; easing.type: Motion.enter } }
                width: parent.width - 16

                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 52
                    height: 52

                    // a soft halo of the provider's colour behind the mark
                    Rectangle {
                        anchors.centerIn: parent
                        width: 52
                        height: 52
                        radius: 26
                        color: aiPage.brand
                        opacity: 0.18
                        Behavior on color { ColorAnimation { duration: Motion.slow } }
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 40
                        height: 40
                        radius: 20
                        color: aiPage.brand
                        Behavior on color { ColorAnimation { duration: Motion.slow } }
                        scale: emptyState.shown ? 1 : 0.7
                        Behavior on scale { NumberAnimation { duration: Motion.slow; easing.type: Motion.pop } }

                        FluentIcon {
                            anchors.centerIn: parent
                            glyph: ""
                            iconSize: 18
                            iconColor: "#ffffff"
                        }
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: {
                        var nm = (aiPage.a.userName || "").trim()
                        var pv = aiPage.a.providerLabel || "Claude"
                        return (nm.length > 0 ? ("Hi " + nm + "! ") : "") + "Ask " + pv + " anything"
                    }
                    font.family: aiPage.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: Backend.theme.text || "#f5f5f7"
                }

                // (Row, not Flow: a Flow lays its lines out from the left, so it can't sit centred)
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    visible: !(aiPage.a.configured || false)

                    PillButton {
                        pillHeight: 28
                        glyph: ""
                        text: (aiPage.a.cliInstalled || false) ? "Sign in with browser" : "Install & sign in"
                        primary: true
                        onClicked: Backend.dispatch("ai:signIn", aiPage.a.provider || "claude")
                    }

                    PillButton {
                        pillHeight: 28
                        text: "Use an API key"
                        onClicked: Backend.dispatch("settings:open", "ai")
                    }
                }

                // Suggestion chips: two centred lines of two, each landing a beat after the last
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    visible: aiPage.a.configured || false

                    Repeater {
                        model: [
                            ["Summarize my clipboard", "Translate to English"],
                            ["Write a short email", "Explain like I'm 5"]
                        ]
                        delegate: Row {
                            id: chipLine
                            required property var modelData
                            required property int index
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 6
                            opacity: emptyState.shown ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Motion.slow; easing.type: Motion.enter } }
                            transform: Translate {
                                y: emptyState.shown ? 0 : 6 + chipLine.index * 4
                                Behavior on y { NumberAnimation { duration: Motion.slow + chipLine.index * Motion.fast * 0.5; easing.type: Motion.settle } }
                            }

                            Repeater {
                                model: chipLine.modelData
                                delegate: PillButton {
                                    required property string modelData
                                    pillHeight: 26
                                    fontSize: 11
                                    hPad: 11
                                    text: modelData
                                    onClicked: aiPage.editText(modelData + " ")
                                }
                            }
                        }
                    }
                }
            }

            Item {
                id: msgFadeMask
                anchors.fill: parent
                visible: false
                layer.enabled: true
                readonly property real edge: Math.min(0.45, 18 / Math.max(1, height))

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: msgScroll.atYBeginning ? "#ffffffff" : "#00ffffff" }
                        GradientStop { position: msgFadeMask.edge; color: "#ffffffff" }
                        GradientStop { position: 1.0 - msgFadeMask.edge; color: "#ffffffff" }
                        GradientStop { position: 1.0; color: msgScroll.atYEnd ? "#ffffffff" : "#00ffffff" }
                    }
                }
            }

            // Conversation Scroll Area
            Flickable {
                id: msgScroll
                anchors.fill: parent
                readonly property real distanceFromEnd: Math.max(0, contentHeight - height - contentY)
                // Soft fade where more conversation continues past the top / bottom edge
                layer.enabled: contentHeight > height + 1
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: msgFadeMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
                contentWidth: width
                contentHeight: msgCol.implicitHeight + 10
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                visible: opacity > 0.01
                opacity: (aiPage.messages.length > 0 || aiPage.busy) ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.normal; easing.type: Motion.enter } }
                onDistanceFromEndChanged: if (distanceFromEnd < 24) jumpBtn.unread = false
                // a scroll by the user decides whether the thread stays pinned to its end
                onContentYChanged: if (!aiPage.scrolling && !scrollAnim.running) aiPage.stick = distanceFromEnd < 24
                onContentHeightChanged: if (aiPage.stick && !scrollAnim.running) aiPage.scrollToEnd(false)
                onHeightChanged: if (aiPage.stick && !scrollAnim.running) aiPage.scrollToEnd(false)

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    width: 6
                    contentItem: Rectangle {
                        implicitWidth: 4
                        radius: 2
                        color: Backend.theme.text3 || "#66f5f5f7"
                        opacity: parent.active ? 0.6 : 0.0
                        Behavior on opacity { NumberAnimation { duration: Motion.normal } }
                    }
                }

                Column {
                    id: msgCol
                    width: msgScroll.width
                    spacing: 14

                    Repeater {
                        model: msgModel
                        delegate: Item {
                            id: msgItem
                            // Keep this message's data until it really changes: the AI state is pushed ~15x/s
                            // while a reply streams, and rebinding every past message would re-render all of
                            // their Markdown on each chunk (and make the thread jump).
                            readonly property var src: aiPage.messages[index] || ({})
                            property var msg: ({})
                            property string sig: ""
                            function sigOf(m) {
                                return [m.role || "", m.content || "", m.modelLabel || "",
                                        (m.images || []).length, (m.blocks || []).length].join("␟")
                            }
                            function adopt() {
                                var s = sigOf(src)
                                if (s !== sig) { sig = s; msg = src }
                            }
                            onSrcChanged: adopt()
                            width: msgCol.width
                            readonly property bool isUser: msgItem.msg.role === "user"
                            implicitHeight: isUser ? userCol.implicitHeight : asstCol.implicitHeight

                            // Entrance for a message sent while the page is up: a sent bubble rises out
                            // of the input bar and settles. A reply is already on screen as it streams,
                            // so it takes its place without a second entrance.
                            property real enterP: 1
                            Component.onCompleted: {
                                adopt()
                                if (aiPage.ready && isUser && Motion.on) {
                                    enterP = 0
                                    enterAnim.start()
                                }
                            }
                            NumberAnimation {
                                id: enterAnim
                                target: msgItem
                                property: "enterP"
                                to: 1
                                duration: Motion.ms(420)
                                easing.type: Motion.settle
                            }

                            // User Bubble (Right-aligned)
                            Column {
                                id: userCol
                                visible: isUser
                                anchors.right: parent.right
                                spacing: 5
                                opacity: Math.min(1, msgItem.enterP * 1.6)
                                transform: [
                                    Scale {
                                        origin.x: userCol.width
                                        origin.y: userCol.height
                                        xScale: 0.86 + 0.14 * msgItem.enterP
                                        yScale: 0.86 + 0.14 * msgItem.enterP
                                    },
                                    Translate { y: (1 - msgItem.enterP) * 22 }
                                ]

                                HoverHandler { id: userHover }

                                Flow {
                                    anchors.right: parent.right
                                    spacing: 4
                                    visible: (msgItem.msg.images || []).length > 0
                                    Repeater {
                                        model: msgItem.msg.images || []
                                        delegate: Rectangle {
                                            width: 84
                                            height: 84
                                            radius: 10
                                            color: Backend.theme.raised || "#17171b"
                                            RoundedImage {
                                                anchors.fill: parent
                                                radius: 10
                                                source: modelData
                                                fillMode: Image.PreserveAspectCrop
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    id: userBubble
                                    anchors.right: parent.right
                                    width: Math.min(msgCol.width - 44, userTxt.implicitWidth + 26)
                                    height: userTxt.implicitHeight + 16
                                    radius: 16
                                    bottomRightRadius: 6
                                    color: aiPage.accent

                                    Text {
                                        id: userTxt
                                        x: 13
                                        y: 8
                                        width: Math.min(msgCol.width - 70, implicitWidth)
                                        text: msgItem.msg.content || ""
                                        wrapMode: Text.WordWrap
                                        font.family: aiPage.fontFamily
                                        font.pixelSize: 13
                                        color: Backend.theme.onAccent || "#ffffff"
                                    }

                                    // Copy / Edit beside the bubble on hover (beside, not under, so the
                                    // thread never shifts)
                                    Row {
                                        anchors.right: parent.left
                                        anchors.rightMargin: 6
                                        anchors.bottom: parent.bottom
                                        spacing: 2
                                        opacity: (userHover.hovered && (msgItem.msg.content || "").length > 0) ? 1 : 0
                                        visible: opacity > 0.01
                                        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

                                        IconButton {
                                            size: 22
                                            iconSize: 10
                                            glyph: userCol.copied ? "check" : "copy"
                                            tooltipText: userCol.copied ? "Copied" : "Copy"
                                            tooltipAbove: true
                                            onClicked: {
                                                Backend.copyText(msgItem.msg.content || "")
                                                userCol.copied = true
                                                userCopiedTimer.restart()
                                            }
                                        }
                                        IconButton {
                                            size: 22
                                            iconSize: 10
                                            glyph: "edit"
                                            tooltipText: "Edit & resend"
                                            tooltipAbove: true
                                            enabled: !aiPage.busy
                                            onClicked: aiPage.editText(msgItem.msg.content || "")
                                        }
                                    }
                                }

                                property bool copied: false
                                Timer {
                                    id: userCopiedTimer
                                    interval: 1400
                                    onTriggered: userCol.copied = false
                                }
                            }

                            // Assistant Reply (Full-width Markdown)
                            Column {
                                id: asstCol
                                visible: !isUser
                                width: parent.width
                                spacing: 5
                                property bool copiedReply: false

                                HoverHandler { id: asstHover }

                                Timer {
                                    id: replyCopiedTimer
                                    interval: 1400
                                    onTriggered: asstCol.copiedReply = false
                                }

                                Item {
                                    width: parent.width
                                    height: 20

                                    Row {
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 6

                                        Rectangle {
                                            width: 16
                                            height: 16
                                            radius: 8
                                            color: msgItem.msg.brandColor || "#d97757"
                                            anchors.verticalCenter: parent.verticalCenter
                                            FluentIcon {
                                                anchors.centerIn: parent
                                                glyph: ""
                                                iconSize: 9
                                                iconColor: "#ffffff"
                                            }
                                        }

                                        Text {
                                            text: msgItem.msg.providerLabel || "Assistant"
                                            font.family: aiPage.fontFamily
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            color: Backend.theme.text2 || "#99f5f5f7"
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    // fades in on hover; the row keeps its height either way
                                    PillButton {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        opacity: (asstHover.hovered || asstCol.copiedReply) ? 1 : 0
                                        visible: opacity > 0.01
                                        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                                        pillHeight: 20
                                        fontSize: 10
                                        hPad: 9
                                        glyph: asstCol.copiedReply ? "check" : "copy"
                                        text: asstCol.copiedReply ? "Copied" : "Copy"
                                        onClicked: {
                                            Backend.copyText(msgItem.msg.content || "")
                                            asstCol.copiedReply = true
                                            replyCopiedTimer.restart()
                                        }
                                    }
                                }

                                MarkdownBlocks {
                                    width: parent.width
                                    blocks: msgItem.msg.blocks || []
                                }

                                Row {
                                    spacing: 4
                                    visible: (msgItem.msg.modelLabel || "").length > 0
                                    FluentIcon {
                                        glyph: ""
                                        iconSize: 10
                                        iconColor: Backend.theme.text3 || "#66f5f5f7"
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: msgItem.msg.modelLabel || ""
                                        font.family: aiPage.fontFamily
                                        font.pixelSize: 11
                                        color: Backend.theme.text3 || "#66f5f5f7"
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                            }
                        }
                    }

                    // Active Streaming / Thinking Bubble
                    Column {
                        id: liveCol
                        visible: aiPage.busy
                        width: msgCol.width
                        spacing: 6
                        // rises in a moment after the question lands
                        opacity: 0
                        onVisibleChanged: if (visible) liveIn.restart()
                        Component.onCompleted: if (visible) opacity = 1
                        transform: Translate { id: liveLift; y: 0 }
                        ParallelAnimation {
                            id: liveIn
                            NumberAnimation { target: liveCol; property: "opacity"; from: 0; to: 1; duration: Motion.slow; easing.type: Motion.enter }
                            NumberAnimation { target: liveLift; property: "y"; from: 8; to: 0; duration: Motion.slow; easing.type: Motion.settle }
                        }

                        Row {
                            id: thinkRow
                            readonly property bool thinking: aiPage.a.thinking || (aiPage.a.streamText || "").length === 0
                            spacing: 6
                            height: 20

                            // Brand mark breathes while the model works
                            Rectangle {
                                width: 16
                                height: 16
                                radius: 8
                                color: aiPage.brand
                                anchors.verticalCenter: parent.verticalCenter
                                SequentialAnimation on scale {
                                    running: aiPage.busy && aiPage.visible && thinkRow.thinking
                                    loops: Animation.Infinite
                                    NumberAnimation { from: 1.0; to: 0.78; duration: Motion.emphasis; easing.type: Motion.wave }
                                    NumberAnimation { from: 0.78; to: 1.0; duration: Motion.emphasis; easing.type: Motion.wave }
                                }
                                FluentIcon {
                                    anchors.centerIn: parent
                                    glyph: ""
                                    iconSize: 9
                                    iconColor: "#ffffff"
                                }
                            }

                            // "Claude is thinking": a light passes over the words while it waits
                            Item {
                                id: thinkLabel
                                anchors.verticalCenter: parent.verticalCenter
                                width: thinkTxt.implicitWidth
                                height: thinkTxt.implicitHeight
                                Text {
                                    id: thinkTxt
                                    text: thinkRow.thinking
                                        ? ((aiPage.a.providerLabel || "AI") + " is thinking")
                                        : ((aiPage.a.providerLabel || "AI") + " is writing")
                                    font.family: aiPage.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: Backend.theme.text2 || "#99f5f5f7"
                                }
                                Text {
                                    id: thinkGlint
                                    anchors.fill: thinkTxt
                                    text: thinkTxt.text
                                    font: thinkTxt.font
                                    color: Backend.theme.text || "#f5f5f7"
                                    visible: false
                                    layer.enabled: true
                                }
                                Rectangle {
                                    id: glintMask
                                    anchors.fill: thinkTxt
                                    visible: false
                                    layer.enabled: true
                                    property real p: 0
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: Math.max(0, glintMask.p - 0.25); color: "transparent" }
                                        GradientStop { position: Math.max(0, Math.min(1, glintMask.p)); color: "white" }
                                        GradientStop { position: Math.min(1, glintMask.p + 0.25); color: "transparent" }
                                    }
                                    NumberAnimation on p {
                                        running: aiPage.busy && aiPage.visible && thinkRow.thinking && Motion.on
                                        loops: Animation.Infinite
                                        from: -0.3
                                        to: 1.3
                                        duration: Motion.ms(1500)
                                        easing.type: Motion.wave
                                    }
                                }
                                MultiEffect {
                                    anchors.fill: thinkTxt
                                    source: thinkGlint
                                    visible: thinkRow.thinking && Motion.on
                                    maskEnabled: true
                                    maskSource: glintMask
                                    maskThresholdMin: 0.5
                                    maskSpreadAtMin: 1.0
                                }
                            }

                            // Three dots that ripple left to right
                            Row {
                                visible: thinkRow.thinking
                                spacing: 3
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.verticalCenterOffset: 2
                                Repeater {
                                    model: 3
                                    delegate: Rectangle {
                                        width: 4
                                        height: 4
                                        radius: 2
                                        color: Backend.theme.text2 || "#99f5f5f7"
                                        opacity: 0.25
                                        SequentialAnimation on opacity {
                                            running: aiPage.busy && aiPage.visible && thinkRow.thinking
                                            loops: Animation.Infinite
                                            PauseAnimation { duration: Motion.ms(index * 150) }
                                            NumberAnimation { from: 0.25; to: 1.0; duration: Motion.slow; easing.type: Motion.wave }
                                            NumberAnimation { from: 1.0; to: 0.25; duration: Motion.slow; easing.type: Motion.wave }
                                            PauseAnimation { duration: Motion.ms((2 - index) * 150 + 120) }
                                        }
                                    }
                                }
                            }
                        }

                        MarkdownBlocks {
                            visible: (aiPage.a.streamBlocks || []).length > 0
                            width: parent.width
                            blocks: aiPage.a.streamBlocks || []
                        }
                    }
                }
            }

            // Back to the newest message, when scrolled up (a dot when the reply moved on meanwhile)
            Rectangle {
                id: jumpBtn
                property bool unread: false
                readonly property bool shown: msgScroll.visible && msgScroll.distanceFromEnd > 120
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: shown ? 6 : -4
                Behavior on anchors.bottomMargin { NumberAnimation { duration: Motion.normal; easing.type: Motion.settle } }
                width: 30
                height: 30
                radius: 15
                z: 4
                color: jumpMa.containsMouse ? (Backend.theme.hover || "#2c2c34") : (Backend.theme.raised || "#17171b")
                border.width: 1
                border.color: Backend.theme.hairline || "#24ffffff"
                visible: opacity > 0.01
                opacity: shown ? 1 : 0
                scale: shown ? (jumpMa.pressed ? 0.9 : 1) : 0.7
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }

                FluentIcon {
                    anchors.centerIn: parent
                    glyph: "arrow-down"
                    iconSize: 12
                    iconColor: Backend.theme.text || "#f5f5f7"
                }
                Rectangle {
                    visible: jumpBtn.unread
                    width: 8
                    height: 8
                    radius: 4
                    anchors.right: parent.right
                    anchors.top: parent.top
                    color: aiPage.accent
                }
                MouseArea {
                    id: jumpMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        jumpBtn.unread = false
                        aiPage.scrollToEnd(Motion.on)
                    }
                }
            }
        }

        // 3. Input Bar & Image Attachments
        Rectangle {
            id: inputBar
            Layout.fillWidth: true
            implicitHeight: inputCol.implicitHeight + 10
            Behavior on implicitHeight { NumberAnimation { duration: Motion.fast; easing.type: Motion.enter } }
            opacity: beats.beat(2)
            transform: Translate { y: beats.lift(2) }
            radius: 20
            color: Backend.theme.raised || "#17171b"
            border.width: chatInput.activeFocus ? 1.2 : 1
            border.color: chatInput.activeFocus
                ? (Backend.theme.accentEdge || "#730a84ff")
                : (Backend.theme.hairline || "#18ffffff")
            Behavior on border.color { ColorAnimation { duration: Motion.normal } }

            ColumnLayout {
                id: inputCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 5
                spacing: 4

                // Pending Photo Attachments Strip
                Flow {
                    visible: aiPage.pendingImages.length > 0
                    Layout.fillWidth: true
                    Layout.leftMargin: 6
                    Layout.topMargin: 2
                    spacing: 6

                    Repeater {
                        model: aiPage.pendingImages
                        delegate: Item {
                            id: thumb
                            width: 48
                            height: 48
                            scale: 0.6
                            opacity: 0
                            Component.onCompleted: thumbIn.start()
                            ParallelAnimation {
                                id: thumbIn
                                NumberAnimation { target: thumb; property: "scale"; to: 1; duration: Motion.normal; easing.type: Motion.pop }
                                NumberAnimation { target: thumb; property: "opacity"; to: 1; duration: Motion.fast }
                            }
                            Rectangle {
                                anchors.fill: parent
                                radius: 8
                                color: Backend.theme.surface || "#0b0b0d"
                                RoundedImage {
                                    anchors.fill: parent
                                    radius: 8
                                    source: modelData.url || ""
                                    fillMode: Image.PreserveAspectCrop
                                }
                            }
                            IconButton {
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: -3
                                size: 18
                                glyph: ""
                                iconSize: 8
                                normalBg: Backend.theme.surface || "#0b0b0d"
                                hoverBg: Backend.theme.red || "#ff453a"
                                onClicked: Backend.dispatch("ai:removeImage", modelData.idx)
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    IconButton {
                        size: 30
                        glyph: ""
                        iconSize: 13
                        tooltipText: "Attach images"
                        tooltipAbove: true
                        tooltipAlign: -1
                        onClicked: Backend.dispatch("ai:pickImages")
                    }

                    // Grows with the text up to 88 px (more in the window), then scrolls
                    ScrollView {
                        id: chatInputScroll
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(chatInput.implicitHeight, aiPage.floating ? 140 : 88)
                        contentWidth: availableWidth
                        clip: true
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                        TextArea {
                            id: chatInput
                            padding: 4
                            wrapMode: TextEdit.Wrap
                            font.family: aiPage.fontFamily
                            font.pixelSize: 13
                            color: Backend.theme.text || "#f5f5f7"
                            selectionColor: aiPage.accent
                            placeholderText: aiPage.busy
                                ? "Esc to stop…"
                                : "Ask " + (aiPage.a.providerLabel || "anything") + "…"
                            placeholderTextColor: Backend.theme.text3 || "#66f5f5f7"
                            background: null
                            onPressed: if (!aiPage.floating) Backend.setKeyboardFocusAllowed(true, true)

                            Keys.onPressed: function(event) {
                                if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                                    event.accepted = true
                                    aiPage.send()
                                } else if (event.key === Qt.Key_Escape && aiPage.busy) {
                                    event.accepted = true
                                    Backend.dispatch("ai:cancel")
                                } else if (event.key === Qt.Key_Escape && aiPage.popupMode !== "") {
                                    event.accepted = true
                                    aiPage.popupMode = ""
                                } else if (event.key === Qt.Key_Up && chatInput.text.length === 0 && !aiPage.busy) {
                                    var last = aiPage.lastUserText()
                                    if (last.length > 0) {
                                        event.accepted = true
                                        aiPage.editText(last)
                                    }
                                }
                            }
                        }
                    }

                    // Send ⇄ Stop: the icons turn into each other; it lights up once there is
                    // something to send
                    Rectangle {
                        id: sendBtn
                        readonly property bool live: aiPage.busy || aiPage.hasDraft
                        implicitWidth: 30
                        implicitHeight: 30
                        radius: 15
                        color: live ? aiPage.accent : "transparent"
                        Behavior on color { ColorAnimation { duration: Motion.normal } }
                        scale: sendMa.pressed ? 0.86 : (sendMa.containsMouse && live ? 1.06 : 1)
                        Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }

                        // a quick lift of the arrow as a message leaves
                        property real fly: 0
                        function kick() { if (Motion.on) flyAnim.restart() }
                        SequentialAnimation {
                            id: flyAnim
                            NumberAnimation { target: sendBtn; property: "fly"; from: 0; to: 1; duration: Motion.ms(180); easing.type: Motion.exit }
                            PropertyAction { target: sendBtn; property: "fly"; value: -1 }
                            NumberAnimation { target: sendBtn; property: "fly"; to: 0; duration: Motion.ms(240); easing.type: Motion.settle }
                        }

                        FluentIcon {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: -sendBtn.fly * 14
                            anchors.horizontalCenterOffset: sendBtn.fly * 4
                            glyph: ""
                            iconSize: 12
                            iconColor: sendBtn.live ? (Backend.theme.onAccent || "#ffffff") : (Backend.theme.text3 || "#66f5f5f7")
                            opacity: aiPage.busy ? 0 : (1 - Math.abs(sendBtn.fly))
                            rotation: aiPage.busy ? 90 : 0
                            scale: aiPage.busy ? 0.4 : 1
                            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                            Behavior on rotation { NumberAnimation { duration: Motion.normal; easing.type: Motion.move } }
                            Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
                        }
                        FluentIcon {
                            anchors.centerIn: parent
                            glyph: ""
                            iconSize: 11
                            iconColor: Backend.theme.onAccent || "#ffffff"
                            opacity: aiPage.busy ? 1 : 0
                            rotation: aiPage.busy ? 0 : -90
                            scale: aiPage.busy ? 1 : 0.4
                            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                            Behavior on rotation { NumberAnimation { duration: Motion.normal; easing.type: Motion.move } }
                            Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Motion.pop } }
                        }

                        MouseArea {
                            id: sendMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: sendBtn.live ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                if (aiPage.busy) {
                                    Backend.dispatch("ai:cancel")
                                } else {
                                    aiPage.send()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Backdrop click to dismiss popups
    MouseArea {
        anchors.fill: parent
        visible: aiPage.popupMode !== ""
        z: 19
        onClicked: aiPage.popupMode = ""
    }

    // Floating Models / Usage card: drops open under the chip / button that asked for it, and
    // keeps showing what it had while it fades away
    Rectangle {
        id: popCard
        readonly property bool shown: aiPage.popupMode !== ""
        property string mode: "models"
        onShownChanged: if (shown) mode = aiPage.popupMode
        Connections {
            target: aiPage
            function onPopupModeChanged() { if (aiPage.popupMode !== "") popCard.mode = aiPage.popupMode }
        }
        readonly property bool rightSide: mode === "usage"
        readonly property point anchorPt: rightSide
            ? usageBtn.mapToItem(aiPage, usageBtn.width, usageBtn.height + 6)
            : modelChip.mapToItem(aiPage, 0, modelChip.height + 6)
        x: rightSide ? Math.max(8, anchorPt.x - width) : Math.max(8, anchorPt.x)
        y: anchorPt.y
        width: 256
        height: Math.min(aiPage.height - y - 10, 300, popCol.implicitHeight + 18)
        radius: 14
        color: Backend.theme.surface || "#0b0b0d"
        border.width: 1
        border.color: Backend.theme.hairline || "#24ffffff"
        z: 20
        clip: true
        visible: opacity > 0.01
        opacity: shown ? 1 : 0
        scale: shown ? 1 : 0.94
        transformOrigin: rightSide ? Item.TopRight : Item.TopLeft
        Behavior on opacity { NumberAnimation { duration: popCard.shown ? Motion.fast : Motion.instant } }
        Behavior on scale { NumberAnimation { duration: Motion.normal; easing.type: Motion.settle } }
        Behavior on height { enabled: popCard.shown; NumberAnimation { duration: Motion.normal; easing.type: Motion.enter } }

        Column {
            id: popCol
            width: parent.width - 16
            x: 8
            y: 9
            spacing: 4

            // Models
            Repeater {
                model: popCard.mode === "models" ? (aiPage.a.models || []) : []
                delegate: Rectangle {
                    width: popCol.width
                    height: 30
                    radius: 8
                    color: mdlItemMa.containsMouse ? (Backend.theme.hover || "#222228") : (modelData.selected ? "#0cffffff" : "transparent")
                    Behavior on color { ColorAnimation { duration: Motion.instant } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        Text {
                            text: modelData.label || ""
                            font.family: aiPage.fontFamily
                            font.pixelSize: 12
                            font.weight: modelData.selected ? Font.DemiBold : Font.Normal
                            color: Backend.theme.text || "#f5f5f7"
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                        FluentIcon {
                            visible: modelData.selected || false
                            glyph: ""
                            iconSize: 11
                            iconColor: aiPage.accent
                        }
                    }
                    MouseArea {
                        id: mdlItemMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Backend.dispatch("ai:setModel", modelData.id)
                            aiPage.popupMode = ""
                        }
                    }
                }
            }

            Rectangle {
                visible: popCard.mode === "models"
                width: popCol.width
                height: 28
                radius: 8
                color: Backend.theme.raised || "#17171b"

                TextInput {
                    id: customMdlInput
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: aiPage.fontFamily
                    font.pixelSize: 12
                    color: Backend.theme.text || "#f5f5f7"
                    clip: true
                    Text {
                        visible: customMdlInput.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Custom model id… (Enter)"
                        font: customMdlInput.font
                        color: Backend.theme.text3 || "#66f5f5f7"
                    }
                    onAccepted: {
                        Backend.dispatch("ai:setModel", text)
                        text = ""
                        aiPage.popupMode = ""
                    }
                }
            }

            // Usage
            Column {
                visible: popCard.mode === "usage"
                width: popCol.width
                spacing: 8

                Text {
                    text: (aiPage.a.providerLabel || "AI") + ((aiPage.a.usage && aiPage.a.usage.plan) ? (" · " + aiPage.a.usage.plan) : "")
                    font.family: aiPage.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Backend.theme.text || "#f5f5f7"
                }

                Repeater {
                    model: (aiPage.a.usage && aiPage.a.usage.windows) ? aiPage.a.usage.windows : []
                    delegate: Column {
                        width: popCol.width
                        spacing: 3

                        RowLayout {
                            width: parent.width
                            Text {
                                text: modelData.label || ""
                                font.family: aiPage.fontFamily
                                font.pixelSize: 11
                                color: Backend.theme.text || "#f5f5f7"
                                Layout.fillWidth: true
                            }
                            Text {
                                text: (modelData.percent || 0) + "%"
                                font.family: aiPage.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: modelData.warn ? (Backend.theme.orange || "#ff9f0a") : (Backend.theme.text2 || "#99f5f5f7")
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 5
                            radius: 2.5
                            color: Backend.theme.raised || "#17171b"
                            Rectangle {
                                id: usageFill
                                readonly property real goal: parent.width * Math.max(0, Math.min(1, (modelData.percent || 0) / 100.0))
                                // fills up from empty each time the card opens
                                width: popCard.shown ? goal : 0
                                Behavior on width { NumberAnimation { duration: Motion.slow; easing.type: Motion.settle } }
                                height: parent.height
                                radius: parent.radius
                                color: modelData.warn ? (Backend.theme.orange || "#ff9f0a") : aiPage.accent
                            }
                        }

                        Text {
                            visible: ((modelData.detail || "") + (modelData.resetText || "")).length > 0
                            text: (modelData.detail || "") + ((modelData.resetText || "").length > 0 ? (" · " + modelData.resetText) : "")
                            font.family: aiPage.fontFamily
                            font.pixelSize: 10
                            color: Backend.theme.text3 || "#66f5f5f7"
                        }
                    }
                }

                Text {
                    visible: (aiPage.a.usage && aiPage.a.usage.note || "").length > 0
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: (aiPage.a.usage && aiPage.a.usage.note) || ""
                    font.family: aiPage.fontFamily
                    font.pixelSize: 11
                    color: Backend.theme.text2 || "#99f5f5f7"
                }

                PillButton {
                    visible: (aiPage.a.usage && aiPage.a.usage.url || "").length > 0
                    pillHeight: 26
                    fontSize: 11
                    glyph: "globe"
                    text: "Open usage dashboard"
                    onClicked: {
                        Backend.dispatch("ai:openUrl", aiPage.a.usage.url)
                        aiPage.popupMode = ""
                    }
                }
            }
        }
    }
}
