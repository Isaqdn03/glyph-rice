import QtQuick
import qs
import qs.settings

// local: what a floating console (prefs → LOOK → prefs) hangs in: the pointer's pull (dx, dy: up to 18 px the other way, on a loose
// spring) and small crosses on a 96 px grid that light up near the pointer. moved: the pointer has really moved since it opened.
// After NoesiphOS's panel (github.com/noesiph/noesiphos, MIT, Copyright (c) 2026 noesiph)
Item {
    id: root

    property bool live: false
    property bool hovered: false
    property point at // the pointer, in this item
    property bool moved: false
    property point from
    property bool armed: false
    onLiveChanged: { moved = false; armed = false; }
    onAtChanged: {
        if (!live || !hovered || moved) return;
        if (!armed) { from = at; armed = true; }
        else if (Math.abs(at.x - from.x) + Math.abs(at.y - from.y) > 6) moved = true;
    }

    readonly property bool led: live && hovered && moved && Rules.moving
    readonly property real nx: led ? Math.max(-1, Math.min(1, at.x / (width / 2) - 1)) : 0
    readonly property real ny: led ? Math.max(-1, Math.min(1, at.y / (height / 2) - 1)) : 0
    property real px: 0
    property real py: 0
    property real vx: 0
    property real vy: 0
    readonly property real dx: -px * 18
    readonly property real dy: -py * 18
    FrameAnimation {
        running: root.visible && Math.abs(root.nx - root.px) + Math.abs(root.ny - root.py) + Math.abs(root.vx) + Math.abs(root.vy) > 0.002
        onTriggered: {
            const dt = Math.min(frameTime, 0.05);
            root.vx += (55 * (root.nx - root.px) - 7 * root.vx) * dt;
            root.vy += (55 * (root.ny - root.py) - 7 * root.vy) * dt;
            root.px += root.vx * dt;
            root.py += root.vy * dt;
        }
    }

    Item {
        anchors { fill: parent; margins: -48 }
        transform: Translate { x: Math.round(root.px * 9); y: Math.round(root.py * 9) }
        Canvas {
            anchors.fill: parent
            readonly property color ink: Theme.fade(Theme.fg, 0.15)
            onInkChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const c = getContext("2d");
                c.reset();
                c.fillStyle = ink;
                for (let x = 48; x < width; x += 96) for (let y = 48; y < height; y += 96) { c.fillRect(x - 3, y, 7, 1); c.fillRect(x, y - 3, 1, 7); }
            }
        }
        Item {
            id: glow
            visible: root.led
            readonly property real gx: root.at.x + 48 - Math.round(root.px * 9)
            readonly property real gy: root.at.y + 48 - Math.round(root.py * 9)
            Repeater {
                model: 25
                Item {
                    required property int index
                    x: (Math.round((glow.gx - 48) / 96) + index % 5 - 2) * 96 + 48
                    y: (Math.round((glow.gy - 48) / 96) + Math.floor(index / 5) - 2) * 96 + 48
                    opacity: Math.max(0, 1 - Math.hypot(x - glow.gx, y - glow.gy) / 200) * 0.85
                    Rectangle { x: -3; width: 7; height: 1; color: Theme.fg }
                    Rectangle { y: -3; width: 1; height: 7; color: Theme.fg }
                }
            }
        }
    }
}
