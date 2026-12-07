import QtQuick
import QtQuick.Effects

// One line of text that doesn't always fit. At rest it is elided like any other line; glide()
// moves it once to show its end, holds there a moment to be read and glides back, its ends
// fading while it moves (a layer only then: a line at rest costs nothing). Nothing loops.
//     GlideText { width: 200; text: song.title; font.pixelSize: 17 }   …   title.glide()
Item {
    id: gt
    property alias text: label.text
    property alias font: label.font
    property alias color: label.color
    // the moment whose pace it follows (and whose switch turns gliding off)
    property string moment: "text"

    // the line's full width, and how much of it doesn't fit
    readonly property real natural: Math.ceil(tm.advanceWidth)
    readonly property real overflow: Math.max(0, natural - width)
    readonly property bool gliding: glideAnim.running
    property real offset: 0

    implicitWidth: natural
    implicitHeight: label.implicitHeight
    clip: true

    TextMetrics { id: tm; font: label.font; text: label.text }

    function glide() {
        if (gliding || overflow < 2 || !Motion.enabled(moment))
            return
        glideAnim.start()
    }
    function stop() {
        glideAnim.stop()
        offset = 0
    }
    // new words: back to the start
    onTextChanged: stop()

    Item {
        id: lane
        anchors.fill: parent
        layer.enabled: gt.gliding
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: edgeMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
        Text {
            id: label
            // full length while it moves, elided at rest
            width: gt.gliding ? gt.natural : gt.width
            elide: gt.gliding ? Text.ElideNone : Text.ElideRight
            x: gt.offset
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    // the fades: the left one grows as the start moves away, the right one goes as the end arrives
    Item {
        id: edgeMask
        anchors.fill: parent
        visible: false
        layer.enabled: gt.gliding
        readonly property real fadeL: Math.min(14, -gt.offset)
        readonly property real fadeR: Math.min(16, gt.overflow + gt.offset)
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: edgeMask.fadeL > 0.5 ? "transparent" : "white" }
                GradientStop { position: Math.min(0.45, edgeMask.fadeL / Math.max(1, gt.width)); color: "white" }
                GradientStop { position: Math.max(0.55, 1 - edgeMask.fadeR / Math.max(1, gt.width)); color: "white" }
                GradientStop { position: 1.0; color: edgeMask.fadeR > 0.5 ? "transparent" : "white" }
            }
        }
    }

    // out at a reading pace (~36 px/s), a hold at the end, back a little quicker
    SequentialAnimation {
        id: glideAnim
        NumberAnimation {
            target: gt; property: "offset"; from: 0; to: -gt.overflow
            duration: Motion.dur(gt.moment, Math.max(1100, gt.overflow * 28)); easing.type: Motion.wave
        }
        PauseAnimation { duration: Motion.dur(gt.moment, 1500) }
        NumberAnimation {
            target: gt; property: "offset"; to: 0
            duration: Motion.dur(gt.moment, Math.max(650, gt.overflow * 12)); easing.type: Motion.wave
        }
    }
}
