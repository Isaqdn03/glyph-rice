import QtQuick
import qs

// local: four corner brackets over a frame (the console's modules and its open frame). Sits on the outline: -w/2 out
Item {
    id: root

    property real size: 18
    property real w: 2
    property color color: Theme.grey
    property bool reach: false // the corners near the pointer grow towards it
    property point near
    Behavior on color { ColorAnimation { duration: Theme.t } }

    Repeater {
        model: 4
        Item {
            required property int index
            readonly property bool r: index % 2 === 1
            readonly property bool b: index > 1
            readonly property real far: Math.hypot((r ? root.width : 0) - root.near.x, (b ? root.height : 0) - root.near.y)
            readonly property real len: root.size + ext
            property real ext: root.reach ? Math.max(0, 1 - far / (Math.hypot(root.width, root.height) * 0.6)) * 26 : 0
            Behavior on ext { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            x: r ? root.width - len + root.w / 2 : -root.w / 2
            y: b ? root.height - len + root.w / 2 : -root.w / 2
            width: len
            height: len
            Rectangle { x: parent.r ? parent.width - root.w : 0; width: root.w; height: parent.height; color: root.color }
            Rectangle { y: parent.b ? parent.height - root.w : 0; width: parent.width; height: root.w; color: root.color }
        }
    }
}
