import QtQuick
import QtQuick.Layouts
import Flux

// Habits: a row per habit (its settings), tap one to tick today. Beside it this week's days, how
// many of the weekly goal it met, and its streak. What was ticked is kept in `ext.store` ("done":
// a day "yyyy-mm-dd" → the habits ticked that day), ten weeks of it.
ExtPage {
    id: page

    // its settings, with the manifest's defaults should one be missing
    readonly property var habits: ext && Array.isArray(ext.settings.habits) ? ext.settings.habits : ["Water", "Walk", "Read"]
    readonly property int goal: ext && ext.settings.goal !== undefined ? ext.settings.goal : 5
    readonly property color tint: ext && ext.settings.color ? ext.settings.color : Theme.accent
    readonly property bool mondayFirst: !ext || ext.settings.week_start !== "sunday"
    readonly property bool showStreaks: !ext || ext.settings.streaks !== false
    readonly property bool starStyle: !!ext && ext.settings.streak_style === "stars"
    // what it keeps
    readonly property var done: ext ? ext.store.get("done", ({})) : ({})

    // today (looked at again each minute while the page is on screen, and when it comes back)
    property date now: new Date()
    readonly property bool looking: ext ? ext.onScreen : false
    onLookingChanged: if (looking) now = new Date()
    Timer {
        interval: 60000
        repeat: true
        running: page.looking
        onTriggered: page.now = new Date()
    }

    function pad(n) { return n < 10 ? "0" + n : String(n) }
    function dayKey(d) { return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate()) }
    readonly property string today: dayKey(now)

    function isDone(h, day) {
        var l = done[day]
        return !!l && l.indexOf(h) >= 0
    }
    // ticks or unticks `h` for today, and lets go of what's older than ten weeks
    function toggle(h) {
        if (!ext) return
        var d = {}
        for (var k in done) d[k] = done[k]
        var l = (d[today] || []).slice()
        var i = l.indexOf(h)
        if (i >= 0) l.splice(i, 1)
        else l.push(h)
        if (l.length) d[today] = l
        else delete d[today]
        var cut = dayKey(new Date(now.getTime() - 70 * 86400000))
        for (var day in d) if (day < cut) delete d[day]
        ext.store.set("done", d)
    }
    // this week's days, from its first one
    readonly property var week: {
        var d = new Date(now.getFullYear(), now.getMonth(), now.getDate())
        var back = mondayFirst ? (d.getDay() + 6) % 7 : d.getDay()
        d.setDate(d.getDate() - back)
        var out = []
        for (var i = 0; i < 7; ++i) {
            out.push(dayKey(d))
            d.setDate(d.getDate() + 1)
        }
        return out
    }
    readonly property var letters: mondayFirst ? ["M", "T", "W", "T", "F", "S", "S"] : ["S", "M", "T", "W", "T", "F", "S"]
    function weekCount(h) {
        var n = 0
        for (var i = 0; i < 7; ++i) if (isDone(h, week[i])) n++
        return n
    }
    // days in a row up to today (or up to yesterday, while today isn't ticked yet)
    function streak(h) {
        var d = new Date(now.getFullYear(), now.getMonth(), now.getDate())
        if (!isDone(h, dayKey(d))) d.setDate(d.getDate() - 1)
        var n = 0
        while (n < 400 && isDone(h, dayKey(d))) {
            n++
            d.setDate(d.getDate() - 1)
        }
        return n
    }
    readonly property int doneToday: habits.filter(function(h) { return page.isDone(h, page.today) }).length

    CascadeBeats { id: beats; pageKey: page.ext ? page.ext.id : ""; count: 2 }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 20
        anchors.rightMargin: 16
        anchors.topMargin: 14
        anchors.bottomMargin: 8
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            opacity: beats.beat(0)
            transform: Translate { y: beats.lift(0) }
            Icon { glyph: "checkbox-checked"; iconSize: 18; iconColor: page.tint }
            Text {
                text: "Habits"
                font.family: Theme.font
                font.pixelSize: 18
                font.weight: Font.DemiBold
                color: Theme.text
            }
            Text {
                Layout.fillWidth: true
                text: page.now.toLocaleDateString(Qt.locale(), "ddd d MMM")
                font.family: Theme.font
                font.pixelSize: 12
                color: Theme.text3
                elide: Text.ElideRight
            }
            RollingText {
                visible: page.habits.length > 0
                text: page.doneToday + " / " + page.habits.length + " today"
                pixelSize: 12
                color: page.doneToday === page.habits.length && page.habits.length > 0 ? page.tint : Theme.text2
            }
            IconButton {
                size: 26
                iconSize: 12
                glyph: "settings"
                tooltipText: "Its settings"
                onClicked: page.ext.openSettings()
            }
        }

        // none yet
        Card {
            visible: page.habits.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            Column {
                anchors.centerIn: parent
                spacing: 8
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No habits yet"
                    font.family: Theme.font
                    font.pixelSize: 13
                    color: Theme.text2
                }
                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Add some"
                    glyph: "plus"
                    primary: true
                    onClicked: page.ext.openSettings()
                }
            }
        }

        // this week's day letters, over the dots
        RowLayout {
            visible: page.habits.length > 0
            Layout.fillWidth: true
            opacity: beats.beat(1)
            spacing: 0
            Item { Layout.fillWidth: true }
            Row {
                spacing: 4
                Repeater {
                    model: 7
                    Text {
                        required property int index
                        width: 12
                        horizontalAlignment: Text.AlignHCenter
                        text: page.letters[index]
                        font.family: Theme.font
                        font.pixelSize: 9
                        font.weight: page.week[index] === page.today ? Font.Bold : Font.Normal
                        color: page.week[index] === page.today ? Theme.text : Theme.text3
                    }
                }
            }
            // (the room right of the dots in a row: its goal, its streak, its margin)
            Item { implicitWidth: page.showStreaks ? 100 : 50 }
        }

        Flickable {
            visible: page.habits.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: list.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            opacity: beats.beat(1)
            transform: Translate { y: beats.lift(1) }

            Column {
                id: list
                width: parent.width
                spacing: 4
                Repeater {
                    model: page.habits.length
                    delegate: Card {
                        id: row
                        required property int index
                        readonly property string habit: page.habits[index] || ""
                        readonly property bool ticked: page.isDone(habit, page.today)
                        readonly property int thisWeek: page.weekCount(habit)
                        readonly property int days: page.showStreaks ? page.streak(habit) : 0
                        width: list.width
                        height: 34
                        radius: 10
                        hovered: rowMouse.containsMouse

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.toggle(row.habit)
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 10
                            spacing: 10
                            // today's tick
                            Rectangle {
                                implicitWidth: 20
                                implicitHeight: 20
                                radius: 10
                                color: row.ticked ? page.tint : "transparent"
                                border.width: row.ticked ? 0 : 1.5
                                border.color: Theme.text3
                                scale: rowMouse.pressed ? 0.88 : 1
                                Behavior on color { ColorAnimation { duration: Motion.fast } }
                                Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.pop } }
                                Icon {
                                    anchors.centerIn: parent
                                    visible: row.ticked
                                    glyph: "check"
                                    iconSize: 10
                                    iconColor: Theme.onAccent
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: row.habit
                                elide: Text.ElideRight
                                font.family: Theme.font
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: row.ticked ? Theme.text : Theme.text2
                            }
                            // this week, a dot a day
                            Row {
                                spacing: 4
                                Repeater {
                                    model: 7
                                    Rectangle {
                                        required property int index
                                        readonly property string day: page.week[index] || ""
                                        readonly property bool on: page.isDone(row.habit, day)
                                        width: 12
                                        height: 12
                                        radius: 6
                                        color: on ? page.tint : "#14ffffff"
                                        opacity: day > page.today ? 0.4 : 1
                                        border.width: day === page.today ? 1.5 : 0
                                        border.color: Theme.text2
                                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                                    }
                                }
                            }
                            // the weekly goal
                            Text {
                                Layout.preferredWidth: 30
                                horizontalAlignment: Text.AlignRight
                                text: row.thisWeek + "/" + page.goal
                                font.family: Theme.font
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: row.thisWeek >= page.goal ? Theme.green : Theme.text3
                            }
                            // the streak
                            Row {
                                Layout.preferredWidth: 40
                                layoutDirection: Qt.RightToLeft
                                spacing: 3
                                visible: page.showStreaks
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: row.days > 0 ? (page.starStyle ? String(row.days) : row.days + "d") : "–"
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                    color: row.days > 0 ? Theme.text : Theme.text3
                                }
                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: page.starStyle && row.days > 0
                                    glyph: "star"
                                    iconSize: 10
                                    iconColor: Theme.yellow
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
