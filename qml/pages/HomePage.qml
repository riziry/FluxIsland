import QtQuick
import QtQuick.Layouts
import "../components"

Item {
    id: homePage
    readonly property var home: Backend.island.home || ({})
    readonly property var batt: Backend.island.battery || ({})
    readonly property var nowCard: home.nowCard || ({})
    readonly property var tiles: home.tiles || []
    // the island flies this into the closed pill's clock when it collapses from Home
    readonly property Item heroClock: heroClockText
    // the header, the Now card, then the shortcut tiles one by one
    CascadeBeats { id: beats; pageKey: "home"; count: 2 + Math.max(1, homePage.tiles.length); stagger: 40 }

    // The Now card's content changes (a song starts, a timer ends, an entry comes up): the new one
    // slides in from the right instead of replacing the old in place. A timer's title is its time
    // left ("12:34 left"): that is the same card ticking, not a new one (keyed by its title, the
    // card slid in again every second while a timer ran).
    readonly property string cardKey: (nowCard.kind || "") + "|" + (nowCard.kind === "timer" ? "" : (nowCard.title || ""))
    property real cardIn: 1
    // (not while the page itself is coming in: the card arrives with it)
    onCardKeyChanged: if (Motion.enabled("cascade") && homePage.visible && beats.beat(1) >= 1) cardSwap.restart()
    NumberAnimation { id: cardSwap; target: homePage; property: "cardIn"; from: 0; to: 1; duration: Motion.dur("cascade", 420); easing: Motion.curve("cascade", Easing.OutQuint) }
    // what the card is about, in its colour: the album's, the timer's, the accent
    readonly property color cardTint: nowCard.barColor || Backend.theme.accent || "#0a84ff"

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        anchors.topMargin: 14
        anchors.bottomMargin: 4
        spacing: 9

        // Beat 1: Studio Header (Greeting + Hero Clock + Live Status Pills)
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            opacity: beats.beat(0)
            transform: Translate { y: beats.lift(0) }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    id: greetLine
                    // The greeting and the date, in the longest form that fits beside the status
                    // stack: the full date, a short one, or the greeting alone (then "…"). A wide
                    // font (JetBrains Mono) with the weather beside it cut the full date mid-word.
                    readonly property string greet: homePage.home.greeting || "Good day"
                    readonly property string full: greet + "  ·  " + (homePage.home.date || "")
                    readonly property string brief: greet + "  ·  " + (homePage.home.dateShort || homePage.home.date || "")
                    TextMetrics { id: fullFit; font: greetLine.font; text: greetLine.full }
                    TextMetrics { id: briefFit; font: greetLine.font; text: greetLine.brief }
                    Layout.fillWidth: true
                    // asks for the full line whichever form shows, so the choice can't feed back
                    // into the room it gets
                    Layout.preferredWidth: Math.ceil(fullFit.advanceWidth)
                    elide: Text.ElideRight
                    text: fullFit.advanceWidth <= width + 0.5 ? full
                        : (briefFit.advanceWidth <= width + 0.5 ? brief : greet)
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: dateMa.containsMouse ? (Backend.theme.accent || "#0a84ff") : (Backend.theme.text2 || "#a0f5f5f7")
                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                    // the date opens the Calendar
                    MouseArea {
                        id: dateMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.dispatch("page:go", "calendar")
                    }
                }

                Row {
                    spacing: 6
                    RollingText {
                        id: heroClockText
                        text: homePage.home.clock || "12:00"
                        pixelSize: 38
                        weight: Font.Light
                        spacing: -0.8
                        color: Backend.theme.text || "#f5f5f7"
                    }
                    Text {
                        visible: (homePage.home.ampm || "").length > 0
                        text: homePage.home.ampm || ""
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Backend.theme.text3 || "#77f5f5f7"
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 8
                    }
                }
            }

            // A nested layout whose children can't stretch is capped at its preferred width,
            // so fillWidth on it alone doesn't push the status stack to the right edge.
            Item { Layout.fillWidth: true }

            // Right Status Stack (Caffeine / DND / Battery), the weather under it
            Column {
                Layout.alignment: Qt.AlignTop | Qt.AlignRight
                spacing: 4

            // Caffeine and Do Not Disturb grow in beside the battery (and shrink away, the battery
            // gliding over); each plays its little move as it arrives and when hovered, and a
            // click turns it off.
            Row {
                id: statusRow
                anchors.right: parent.right
                height: 22
                // nothing to show on a desktop with caffeine and DND off: no gap above the weather
                visible: cafChip.visible || dndChip.visible || !(homePage.batt.noBattery || false)

                StatusChip {
                    id: cafChip
                    anchors.verticalCenter: parent.verticalCenter
                    on: Backend.island.caffeine || false
                    accessibleName: "Caffeine is on: the PC stays awake"
                    tint: Backend.theme.orange || "#ff9f0a"
                    onClicked: Backend.dispatch("tray:caffeine", false)
                    onPlayed: if (Motion.enabled("effects")) steamPuff.restart()

                    FluentIcon {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: 1
                        glyph: "mug"
                        iconSize: 14
                        iconColor: cafChip.tint
                    }
                    // the steam rises out of the cup and settles
                    FluentIcon {
                        id: steam
                        property real rise: 1
                        property real sway: 0
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: 1
                        glyph: "steam"
                        iconSize: 14
                        strokeWeight: 1.7
                        iconColor: cafChip.tint
                        opacity: rise
                        transform: Translate { x: steam.sway * 0.8; y: (1 - steam.rise) * 3.5 }
                    }
                    ParallelAnimation {
                        id: steamPuff
                        NumberAnimation { target: steam; property: "rise"; from: 0; to: 1; duration: Motion.ms(700); easing.type: Motion.enter }
                        SequentialAnimation {
                            NumberAnimation { target: steam; property: "sway"; from: 0; to: 1; duration: Motion.ms(230); easing.type: Motion.wave }
                            NumberAnimation { target: steam; property: "sway"; to: -0.7; duration: Motion.ms(280); easing.type: Motion.wave }
                            NumberAnimation { target: steam; property: "sway"; to: 0; duration: Motion.ms(260); easing.type: Motion.wave }
                        }
                    }
                }

                StatusChip {
                    id: dndChip
                    anchors.verticalCenter: parent.verticalCenter
                    on: Backend.island.doNotDisturb || false
                    accessibleName: (Backend.island.dndFromWindows || false) ? "Do not disturb is on, from Windows" : "Do not disturb is on. Press to turn it off"
                    tint: "#a78bfa"
                    onClicked: Backend.dispatch("tray:dnd", false)
                    onPlayed: if (Motion.enabled("effects")) moonSwing.restart()

                    FluentIcon {
                        id: moon
                        anchors.centerIn: parent
                        glyph: "moon"
                        iconSize: 12
                        iconColor: "#c4b5fd"
                    }
                    // the moon rocks once, like it's settling in for the night
                    SequentialAnimation {
                        id: moonSwing
                        NumberAnimation { target: moon; property: "rotation"; to: -22; duration: Motion.ms(160); easing.type: Motion.enter }
                        NumberAnimation { target: moon; property: "rotation"; to: 12; duration: Motion.ms(230); easing.type: Motion.wave }
                        NumberAnimation { target: moon; property: "rotation"; to: -5; duration: Motion.ms(200); easing.type: Motion.wave }
                        NumberAnimation { target: moon; property: "rotation"; to: 0; duration: Motion.ms(220); easing.type: Motion.enter }
                    }
                }

                BatteryPill {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !(homePage.batt.noBattery || false)
                    percent: homePage.batt.percent !== undefined ? homePage.batt.percent : 100
                    charging: homePage.batt.charging || false
                }
            }

            // Weather (Settings → Pages & Home → Weather on Home): high / low, icon and temperature; the
            // conditions (and the chance of rain) under them. Hovered, the second line shows the
            // place and the "feels like".
            Item {
                id: weatherBox
                readonly property var w: homePage.home.weather || ({})
                readonly property string infoLine: (w.label || "")
                    + ((w.rain || "").length > 0 ? " · " + w.rain : "")
                readonly property string placeLine: (w.place || "") + " · feels " + (w.feels || "")
                visible: w.show || false
                anchors.right: parent.right
                // Always as wide as the wider of its two second lines (hovering swaps them), and
                // never wider than 180. A chip that resized under the pointer flickered between
                // the two at its edge, and one too wide pushed the header past the island's edge.
                implicitWidth: Math.min(180, Math.ceil(Math.max(wTop.implicitWidth,
                    infoMetrics.advanceWidth, placeMetrics.advanceWidth)))
                implicitHeight: wTop.implicitHeight + wLine.implicitHeight
                width: implicitWidth
                height: implicitHeight

                TextMetrics { id: infoMetrics; font: wLine.font; text: weatherBox.infoLine }
                TextMetrics { id: placeMetrics; font: wLine.font; text: weatherBox.placeLine }

                Row {
                    id: wTop
                    anchors.right: parent.right
                    spacing: 5
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: (weatherBox.w.hilo || "").length > 0
                        rightPadding: 2
                        text: weatherBox.w.hilo || ""
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        font.features: { "tnum": 1 }
                        color: Backend.theme.text3 || "#77f5f5f7"
                    }
                    FluentIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: weatherBox.w.icon || "cloud"
                        iconSize: 17
                        iconColor: (weatherBox.w.icon === "sun" || weatherBox.w.icon === "cloud-sun")
                            ? (Backend.theme.orange || "#ff9f0a")
                            : (Backend.theme.text2 || "#a0f5f5f7")
                    }
                    RollingText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: weatherBox.w.temp || ""
                        pixelSize: 20
                        weight: Font.Light
                        autoDirection: true
                        color: Backend.theme.text || "#f5f5f7"
                    }
                }

                Text {
                    id: wLine
                    anchors.right: parent.right
                    anchors.top: wTop.bottom
                    width: weatherBox.width
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                    text: wHover.hovered ? weatherBox.placeLine : weatherBox.infoLine
                    font.family: Backend.theme.fontFamily || "Segoe UI"
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    color: Backend.theme.text3 || "#77f5f5f7"
                }

                HoverHandler { id: wHover }
            }
            }
        }

        // Beat 2: Interactive Live Activity Bento Card (with Inline 1-Click Action!)
        Rectangle {
            id: nowBox
            Layout.fillWidth: true
            Layout.preferredHeight: 54
            radius: 16
            opacity: beats.beat(1)
            color: nowMa.containsMouse ? "#1affffff" : "#10ffffff"
            border.width: 1
            border.color: nowMa.containsMouse
                ? Qt.rgba(homePage.cardTint.r, homePage.cardTint.g, homePage.cardTint.b, 0.45)
                : "#16ffffff"
            clip: true
            // a wash of the card's colour from its left edge
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                opacity: nowMa.containsMouse ? 0.24 : 0.16
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: homePage.cardTint }
                    GradientStop { position: 0.55; color: "transparent" }
                }
            }
            scale: nowMa.pressed ? 0.985 : 1.0
            transform: Translate { y: beats.lift(1) }

            Behavior on color { ColorAnimation { duration: Motion.fast } }
            Behavior on border.color { ColorAnimation { duration: Motion.fast } }
            Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }

            MouseArea {
                id: nowMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Backend.dispatch("page:go", homePage.nowCard.page || "todo")
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 11
                z: 2
                opacity: 0.2 + 0.8 * homePage.cardIn
                transform: Translate { x: 14 * (1 - homePage.cardIn) }

                Rectangle {
                    width: 36
                    height: 36
                    radius: 11
                    clip: true
                    border.width: 1
                    border.color: "#1affffff"
                    // the card's colour, soft (a timer: orange while counting, green on a break)
                    color: Qt.rgba(homePage.cardTint.r, homePage.cardTint.g, homePage.cardTint.b, 0.2)
                    Behavior on color { ColorAnimation { duration: Motion.normal } }

                    RoundedImage {
                        anchors.fill: parent
                        radius: 11
                        source: homePage.nowCard.artUrl || ""
                        fillMode: Image.PreserveAspectCrop
                        visible: (homePage.nowCard.artUrl || "").length > 0
                        cache: false
                    }
                    // hairline on top of the artwork so it sits crisply on the dark island
                    Rectangle {
                        anchors.fill: parent
                        radius: 11
                        color: "transparent"
                        border.width: 1
                        border.color: "#1fffffff"
                    }

                    FluentIcon {
                        anchors.centerIn: parent
                        visible: (homePage.nowCard.artUrl || "").length === 0
                        glyph: homePage.nowCard.glyph || "check"
                        iconSize: 16
                        iconColor: homePage.cardTint
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: homePage.nowCard.title || ""
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Backend.theme.text || "#f5f5f7"
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        id: nowSub
                        text: homePage.nowCard.sub || ""
                        font.family: Backend.theme.fontFamily || "Segoe UI"
                        font.pixelSize: 11
                        color: Backend.theme.text2 || "#99f5f5f7"
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        // "Now playing" ↔ "Paused" (new words on the same card): they fade in
                        // rather than snapping over
                        onTextChanged: if (homePage.visible && beats.animScale > 0.01) subFade.restart()
                        NumberAnimation { id: subFade; target: nowSub; property: "opacity"; from: 0.15; to: 1; duration: Motion.normal; easing.type: Motion.enter }
                    }

                    Rectangle {
                        visible: homePage.nowCard.showProgress || false
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        height: 3
                        radius: 1.5
                        color: "#1affffff"

                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, homePage.nowCard.progress || 0))
                            height: parent.height
                            radius: parent.radius
                            color: homePage.nowCard.barColor || (Backend.theme.accent || "#0a84ff")
                            Behavior on width { NumberAnimation { duration: Motion.slow; easing.type: Motion.enter } }
                        }
                    }
                }

                // Inline Quick-Action Pill (Play/Pause Media or Pause/Resume Timer right from Home!)
                Rectangle {
                    readonly property bool hasQuick: (homePage.nowCard.quickAction || "").length > 0
                    implicitWidth: hasQuick ? 32 : 24
                    implicitHeight: hasQuick ? 32 : 24
                    radius: width * 0.5
                    color: hasQuick ? (quickMa.containsMouse ? "#30ffffff" : "#1cffffff") : "transparent"
                    border.width: hasQuick ? 1 : 0
                    border.color: "#22ffffff"
                    scale: quickMa.pressed ? 0.88 : 1.0

                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                    Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }

                    FluentIcon {
                        id: quickIcon
                        anchors.centerIn: parent
                        glyph: homePage.nowCard.quickGlyph || "chevron-right"
                        iconSize: parent.hasQuick ? 13 : 12
                        iconColor: parent.hasQuick
                            ? (Backend.theme.text || "#f5f5f7")
                            : (Backend.theme.text3 || "#77f5f5f7")
                        // play ↔ pause: the new glyph pops in, as on the Media page's button
                        onGlyphChanged: if (homePage.visible && beats.animScale > 0.01) quickPop.restart()
                        SequentialAnimation {
                            id: quickPop
                            NumberAnimation { target: quickIcon; property: "scale"; to: 0.55; duration: Motion.instant; easing.type: Motion.exit }
                            NumberAnimation { target: quickIcon; property: "scale"; to: 1.0; duration: Motion.slow; easing.type: Motion.pop }
                        }
                    }

                    MouseArea {
                        id: quickMa
                        anchors.fill: parent
                        enabled: parent.hasQuick
                        hoverEnabled: parent.hasQuick
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.dispatch(homePage.nowCard.quickAction)
                    }
                }
            }
        }

        // Beat 3: Bento Quick-Action Dock Tiles (1..5 squircle cards), each on its own beat
        RowLayout {
            Layout.fillWidth: true
            spacing: 7

            Repeater {
                // Count model + lookup by index so tiles survive the frequent island pushes (no hover flicker)
                model: homePage.tiles.length
                delegate: Rectangle {
                    id: tileRect
                    readonly property var tile: homePage.tiles[index] || ({})
                    Layout.fillWidth: true
                    Layout.preferredHeight: 58
                    radius: 15
                    opacity: beats.beat(2 + index)
                    scale: tileMa.pressed ? 0.93 : 1.0
                    property real hoverLift: (!tileMa.pressed && tileMa.containsMouse) ? -2.0 : 0.0
                    Behavior on hoverLift { NumberAnimation { duration: Motion.fast; easing.type: Motion.enter } }
                    transform: Translate { y: tileRect.hoverLift + beats.lift(2 + index) }
                    color: {
                        if (tileRect.tile.active) return Backend.theme.orangeSoft || "#34ff9f0a"
                        return tileMa.containsMouse ? "#1cffffff" : "#0effffff"
                    }
                    border.width: 1
                    border.color: {
                        if (tileRect.tile.active) return "#55ff9f0a"
                        return tileMa.containsMouse ? "#2cffffff" : "#15ffffff"
                    }

                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                    Behavior on border.color { ColorAnimation { duration: Motion.fast } }
                    Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }

                    Column {
                        anchors.centerIn: parent
                        spacing: 5

                        FluentIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            glyph: tileRect.tile.glyph || "search"
                            iconSize: 16
                            strokeWeight: 2.0
                            iconColor: tileRect.tile.active
                                ? (Backend.theme.orange || "#ff9f0a")
                                : (tileMa.containsMouse ? (Backend.theme.accent || "#0a84ff") : (Backend.theme.text || "#f5f5f7"))
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: tileRect.tile.label || ""
                            // a step smaller when a wide font doesn't fit the tile ("Wallpapers")
                            TextMetrics { id: tileFit; font.family: Backend.theme.fontFamily || "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold; text: tileRect.tile.label || "" }
                            readonly property real room: Math.max(20, tileRect.width - 10)
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: tileFit.advanceWidth > room ? Math.max(8, Math.floor(11 * room / tileFit.advanceWidth)) : 11
                            font.weight: Font.DemiBold
                            color: tileRect.tile.active
                                ? (Backend.theme.text || "#f5f5f7")
                                : (tileMa.containsMouse ? (Backend.theme.text || "#f5f5f7") : (Backend.theme.text2 || "#99f5f5f7"))
                        }
                    }

                    // Live Pill Badge
                    Rectangle {
                        visible: (tileRect.tile.badge || "").length > 0
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 5
                        anchors.topMargin: 5
                        height: 16
                        width: Math.max(16, badgeTxt.implicitWidth + 8)
                        radius: 8
                        color: {
                            if (tileRect.tile.badgeKind === "orange") return Backend.theme.orange || "#ff9f0a"
                            if (tileRect.tile.badgeKind === "green") return Backend.theme.green || "#30d158"
                            if (tileRect.tile.badgeKind === "red") return Backend.theme.red || "#ff453a"
                            return Backend.theme.accent || "#0a84ff"
                        }

                        Text {
                            id: badgeTxt
                            anchors.centerIn: parent
                            text: tileRect.tile.badge || ""
                            font.family: Backend.theme.fontFamily || "Segoe UI"
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            color: "#000000"
                        }
                    }

                    MouseArea {
                        id: tileMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.dispatch("home:tile", tileRect.tile.id)
                    }
                }
            }
        }
    }
}
