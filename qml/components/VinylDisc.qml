import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

// A record seen from above: black vinyl with fine grooves, the song's artwork as its label, and
// the light on the grooves, which stays put while the record turns (the shine on a real record
// doesn't go round with it). `roll` turns it by hand (the Media page rolls it out of the sleeve);
// `spinning` keeps it turning, on the render thread (an animator: no work on the main thread per
// frame), and when it stops it coasts a little instead of halting dead.
Item {
    id: vd
    property string art: ""
    // the label's color when the song has no artwork
    property color tint: "#0a84ff"
    property real roll: 0
    property bool spinning: false
    // one turn: slower than a real 33⅓ (1.8 s), which looks hurried this small
    property int turnMs: 4000

    readonly property real r: width / 2
    readonly property real labelD: Math.round(width * 0.4)
    implicitWidth: 66
    implicitHeight: 66

    // its own shadow on the island
    RectangularShadow {
        anchors.fill: parent
        radius: vd.r
        blur: 7
        offset.y: 2
        color: "#a0000000"
    }

    Item {
        anchors.fill: parent
        rotation: vd.roll

        Item {
            id: spinner
            anchors.fill: parent

            Rectangle {
                anchors.fill: parent
                radius: vd.r
                color: "#111114"
            }
            // grooves: hairline rings, a brighter one where the music starts and one where it ends
            Repeater {
                model: 7
                Rectangle {
                    readonly property real f: index / 6
                    anchors.centerIn: parent
                    width: Math.round(vd.labelD + 6 + (vd.width - vd.labelD - 10) * f)
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: 1
                    border.color: index === 0 || index === 6 ? "#1cffffff" : (index % 2 ? "#0cffffff" : "#09000000")
                }
            }
            // the label
            Rectangle {
                anchors.centerIn: parent
                width: vd.labelD
                height: vd.labelD
                radius: vd.labelD / 2
                color: vd.tint
                visible: vd.art.length === 0
            }
            RoundedImage {
                anchors.centerIn: parent
                width: vd.labelD
                height: vd.labelD
                radius: vd.labelD / 2
                visible: vd.art.length > 0
                source: vd.art
                sourceSize: Qt.size(vd.labelD * 2, vd.labelD * 2)
                fillMode: Image.PreserveAspectCrop
                cache: false
            }
            // the dark ring where the label meets the vinyl (smooth, over the picture's own edge)
            Rectangle {
                anchors.centerIn: parent
                width: vd.labelD + 2
                height: vd.labelD + 2
                radius: width / 2
                color: "transparent"
                border.width: 2
                border.color: "#111114"
            }
            // the spindle hole
            Rectangle {
                anchors.centerIn: parent
                width: 4
                height: 4
                radius: 2
                color: "#111114"
                border.width: 1
                border.color: "#30ffffff"
            }
        }
    }

    // the light on the grooves: two soft bands across the record, still while it turns
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            fillRule: ShapePath.OddEvenFill
            fillGradient: ConicalGradient {
                centerX: vd.r
                centerY: vd.r
                angle: 40
                GradientStop { position: 0.00; color: "#00ffffff" }
                GradientStop { position: 0.07; color: "#1affffff" }
                GradientStop { position: 0.15; color: "#00ffffff" }
                GradientStop { position: 0.50; color: "#00ffffff" }
                GradientStop { position: 0.57; color: "#12ffffff" }
                GradientStop { position: 0.65; color: "#00ffffff" }
                GradientStop { position: 1.00; color: "#00ffffff" }
            }
            PathAngleArc { centerX: vd.r; centerY: vd.r; radiusX: vd.r - 1; radiusY: vd.r - 1; startAngle: 0; sweepAngle: 360 }
            PathAngleArc { centerX: vd.r; centerY: vd.r; radiusX: vd.labelD / 2 + 1; radiusY: vd.labelD / 2 + 1; startAngle: 0; sweepAngle: 360 }
        }
    }
    // the rim
    Rectangle {
        anchors.fill: parent
        radius: vd.r
        color: "transparent"
        border.width: 1
        border.color: "#24ffffff"
    }

    onSpinningChanged: {
        if (spinning) {
            coast.stop()
            spin.from = spinner.rotation % 360
            spin.to = spin.from + 360
            spin.restart()
        } else if (spin.running) {
            spin.stop()
            coast.from = spinner.rotation
            coast.to = spinner.rotation + 45
            coast.restart()
        }
    }
    Component.onCompleted: if (spinning) spinningChanged()
    RotationAnimator {
        id: spin
        target: spinner
        duration: vd.turnMs // motion: fixed (a record's speed, not an animation's length)
        loops: Animation.Infinite
    }
    RotationAnimator {
        id: coast
        target: spinner
        duration: Motion.slow
        easing.type: Motion.enter
    }
}
