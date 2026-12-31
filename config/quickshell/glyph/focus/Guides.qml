import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.components
import qs.settings

// local: while a window is dragged or resized with the mouse: lines from its edges across the screen, where they are, the corner being
// pulled, and its size in the middle (prefs → WINDOWS → guides). hyprland/focus.lua says when and where.
// After NoesiphOS's CursorRing.qml (github.com/noesiph/noesiphos, MIT, Copyright (c) 2026 noesiph)
Scope {
    id: root

    property bool on: false
    property var g: ({ mode: "", x: 0, y: 0, w: 0, h: 0, cx: 0, cy: 0 }) // global; kept while it fades
    Connections {
        target: Hyprland
        enabled: Rules.store.guides
        function onRawEvent(e) {
            if (e.name !== "custom" || !e.data.startsWith("glyph-grab ")) return;
            const p = e.data.split(" ");
            if (p.length === 8) root.g = { mode: p[1], x: +p[2], y: +p[3], w: +p[4], h: +p[5], cx: +p[6], cy: +p[7] };
            root.on = p.length === 8;
        }
    }

    Variants {
        model: Rules.store.guides ? Quickshell.screens : []
        PanelWindow {
            id: win
            required property var modelData
            readonly property bool here: root.g.cx >= modelData.x && root.g.cx < modelData.x + modelData.width
                && root.g.cy >= modelData.y && root.g.cy < modelData.y + modelData.height
            readonly property bool up: root.on && here
            property real t: up ? 1 : 0
            Behavior on t { enabled: Rules.moving; NumberAnimation { duration: win.up ? 180 : 120; easing.type: Easing.OutCubic } }

            screen: modelData
            visible: up || t > 0
            anchors { left: true; right: true; top: true; bottom: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "glyph-guides"

            readonly property real x0: root.g.x - modelData.x
            readonly property real y0: root.g.y - modelData.y
            readonly property real x1: x0 + root.g.w
            readonly property real y1: y0 + root.g.h
            function keep(v, size, room) { return Math.round(Math.max(6, Math.min(room - size - 6, v))); }

            Item {
                anchors.fill: parent
                opacity: win.t

                Guide { y: win.y0; width: parent.width; height: 1 }
                Guide { y: win.y1 - 1; width: parent.width; height: 1; wait: 30 }
                Guide { x: win.x0; width: 1; height: parent.height; wait: 60 }
                Guide { x: win.x1 - 1; width: 1; height: parent.height; wait: 90 }
                Guide { y: Math.round((win.y0 + win.y1) / 2); width: parent.width; height: 1; wait: 120; opacity: 0.5 }
                Guide { x: Math.round((win.x0 + win.x1) / 2); width: 1; height: parent.height; wait: 150; opacity: 0.5 }

                Rectangle {
                    x: win.x0
                    y: win.y0
                    width: root.g.w
                    height: root.g.h
                    color: "transparent"
                    border { width: 1; color: Theme.fade(Theme.fg, 0.4) }
                }
                // the corners; the pulled one is the nearest to the pointer
                Repeater {
                    model: 4
                    Rectangle {
                        required property int index
                        readonly property bool r: index % 2 === 1
                        readonly property bool b: index > 1
                        readonly property bool pulled: root.g.mode === "resize"
                            && r === root.g.cx > root.g.x + root.g.w / 2 && b === root.g.cy > root.g.y + root.g.h / 2
                        width: pulled ? 12 : 6
                        height: width
                        Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        x: Math.round((r ? win.x1 : win.x0) - width / 2)
                        y: Math.round((b ? win.y1 : win.y0) - height / 2)
                        color: pulled ? Theme.accent : Theme.fg
                    }
                }

                // where the edges are, along the screen's top and left
                Tag { text: Math.round(win.x0); x: win.keep(win.x0 - width / 2, width, win.width); y: 6 }
                Tag { text: Math.round(win.x1); x: win.keep(win.x1 - width / 2, width, win.width); y: 6 }
                Tag { text: Math.round(win.y0); x: 6; y: win.keep(win.y0 - height / 2, height, win.height) }
                Tag { text: Math.round(win.y1); x: 6; y: win.keep(win.y1 - height / 2, height, win.height) }

                Rectangle {
                    id: size
                    readonly property bool roomy: root.g.w > width + 60 && root.g.h > height + 60
                    width: words.width + 36
                    height: words.height + 26
                    x: win.keep((win.x0 + win.x1 - width) / 2, width, win.width)
                    y: roomy ? Math.round((win.y0 + win.y1 - height) / 2) : win.keep(win.y1 + 12, height, win.height)
                    color: Theme.s1
                    border { width: 1; color: Theme.fade(Theme.fg, 0.3) }
                    Column {
                        id: words
                        anchors.centerIn: parent
                        spacing: 8
                        Lb { anchors.horizontalCenter: parent.horizontalCenter; px: 11; text: root.g.mode }
                        Num { anchors.horizontalCenter: parent.horizontalCenter; font.pixelSize: 34; text: `${Math.round(root.g.w)}×${Math.round(root.g.h)}` }
                    }
                }
            }

            // draws itself along its length
            component Guide: Rectangle {
                id: line
                property int wait: 0
                property real p: win.up ? 1 : 0
                color: Theme.fade(Theme.fg, 0.35)
                transform: Scale { xScale: line.width > line.height ? line.p : 1; yScale: line.width > line.height ? 1 : line.p }
                Behavior on p {
                    enabled: Rules.moving && win.up
                    SequentialAnimation {
                        PauseAnimation { duration: line.wait }
                        NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
                    }
                }
            }
            component Tag: Rectangle {
                property alias text: lab.text
                width: lab.width + 16
                height: 22
                color: Theme.s1
                border { width: 1; color: Theme.fade(Theme.fg, 0.3) }
                Lb { id: lab; anchors.centerIn: parent; px: 11; color: Theme.fg }
            }
        }
    }
}
