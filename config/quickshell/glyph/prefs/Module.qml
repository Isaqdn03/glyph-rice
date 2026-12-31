import QtQuick
import qs
import qs.components
import qs.settings

// local: one module on the console wall (prefs/Console.qml): a hairline frame with corner brackets, `a1 · name` in
// Space Mono, one status dot (unlit; the accent, breathing, only on the selected one) and a body — a tiny instrument and
// the section's live numbers. Hover lifts the outline a step, a click opens it. The selection's outline is the console's
// own: one frame that travels the wall
Item {
    id: root

    property string tag   // where it sits on the wall, a1…e3
    property string name
    property string extra // after the name, mute: "· hyprland"
    property bool on      // selected
    property bool floats  // over the desktop: solid, and it answers the pointer
    property bool awake   // … once the pointer has moved, not one resting there as it opened
    default property alias body: body.data
    signal opened
    readonly property bool hot: hov.hovered
    property real tex: 1 // device px to one of ours, for the lifted card's layer
    // how far it's off its place, and its lean (degrees) away from the pointer: the console's frame takes the same
    readonly property alias up: card.up
    readonly property alias leanX: card.leanX
    readonly property alias leanY: card.leanY

    width: 458
    height: 267

    // floating, a hovered one lifts off its place, where an outline stays
    Rectangle {
        anchors.fill: parent
        visible: card.up > 0.01
        opacity: card.up
        color: "transparent"
        border { width: 1; color: Theme.mute }
    }
    Item {
        id: card
        width: parent.width
        height: parent.height
        property real up: root.floats && root.awake && root.hot ? 1 : 0
        Behavior on up { enabled: Rules.moving; NumberAnimation { duration: 160; easing.type: Easing.OutBack; easing.overshoot: 2 } }
        // where on it the pointer last was, -1…1. The lean is that times the lift, so a module that's down is flat whatever happens
        // on the way out: with a target of its own it stayed leaning after a quick pass
        property real aimX: 0
        property real aimY: 0
        Behavior on aimX { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on aimY { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        readonly property real held: Rules.moving ? Math.max(0, up) : 0
        readonly property real leanX: -7 * aimY * held
        readonly property real leanY: 7 * aimX * held
        // drawn straight, then leaned as a picture: no stairs on its lines
        layer.enabled: up > 0.01
        layer.smooth: true
        layer.textureSize: Qt.size(width * root.tex, height * root.tex)
        scale: 1 + 0.025 * up
        transform: [
            Rotation { origin { x: card.width / 2; y: card.height / 2 } axis { x: 1; y: 0; z: 0 } angle: card.leanX },
            Rotation { origin { x: card.width / 2; y: card.height / 2 } axis { x: 0; y: 1; z: 0 } angle: card.leanY },
            Translate { x: -7 * card.up; y: -9 * card.up }
        ]

        Rectangle {
            anchors.fill: parent
            color: root.floats ? Theme.s1 : "transparent"
            border { width: 1; color: root.hot ? Theme.mute : Theme.s2 }
            Behavior on border.color { ColorAnimation { duration: Theme.t } }
        }
        Brackets { anchors.fill: parent; color: root.floats ? Theme.fg : Theme.grey; reach: root.floats && root.awake && root.hot; near: hov.point.position }

        Row {
            x: 20
            y: 16
            spacing: 14
            visible: !root.floats
            Lb { text: root.tag; px: 13; color: Theme.mute }
            Lb { text: root.name; px: 13; color: Theme.fg }
            Lb { visible: !!root.extra; text: root.extra; px: 13; color: Theme.mute }
        }
        // floating: the name in dots, lit in the accent when it's the one; where it sits, on the right
        D {
            visible: root.floats
            x: 20
            y: 18
            text: root.name.toUpperCase()
            font.pixelSize: 30
            color: root.on ? Theme.accent : Theme.fg
            Behavior on color { ColorAnimation { duration: 160 } }
        }
        Lb {
            visible: root.floats
            anchors { right: parent.right; rightMargin: 20 }
            y: 20
            px: 11
            text: (root.extra ? root.extra.replace(/^· /, "") + "  " : "") + root.tag
            color: Theme.mute
        }
        Rectangle {
            id: led
            visible: !root.floats
            anchors { right: parent.right; rightMargin: 20 }
            y: 22
            width: 8
            height: 8
            radius: 4
            color: root.on ? Theme.accent : Theme.s3
            SequentialAnimation on opacity {
                running: root.on && root.visible
                loops: Animation.Infinite
                onRunningChanged: if (!running) led.opacity = 1
                NumberAnimation { to: 0.3; duration: 1200; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 1200; easing.type: Easing.InOutSine }
            }
        }

        Item {
            id: body
            x: 20
            y: 58
            width: parent.width - 40
            height: parent.height - 76
        }
    }

    HoverHandler {
        id: hov
        cursorShape: Qt.PointingHandCursor
        onPointChanged: {
            if (!hovered) return;
            card.aimX = Math.max(-1, Math.min(1, point.position.x / root.width * 2 - 1));
            card.aimY = Math.max(-1, Math.min(1, point.position.y / root.height * 2 - 1));
        }
    }
    TapHandler { onTapped: root.opened() }
}
