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
    default property alias body: body.data
    signal opened
    readonly property bool hot: hov.hovered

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
        property real up: root.floats && root.hot ? 1 : 0
        Behavior on up { enabled: Rules.moving; NumberAnimation { duration: 160; easing.type: Easing.OutBack; easing.overshoot: 2 } }
        scale: 1 + 0.025 * up
        transform: Translate { x: -7 * card.up; y: -9 * card.up }

        Rectangle {
            anchors.fill: parent
            color: root.floats ? Theme.s1 : "transparent"
            border { width: 1; color: root.hot ? Theme.mute : Theme.s2 }
            Behavior on border.color { ColorAnimation { duration: Theme.t } }
        }
        Brackets { anchors.fill: parent; color: root.floats && root.hot ? Theme.fg : Theme.grey; reach: root.floats && root.hot; near: hov.point.position }

        Row {
            x: 20
            y: 16
            spacing: 14
            Lb { text: root.tag; px: 13; color: Theme.mute }
            Lb { text: root.name; px: 13; color: Theme.fg }
            Lb { visible: !!root.extra; text: root.extra; px: 13; color: Theme.mute }
        }
        Rectangle {
            id: led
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

    HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: root.opened() }
}
