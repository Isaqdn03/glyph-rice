import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.settings

// local: two corner brackets on the active window, top right and bottom left, that glide to the next one (prefs → WINDOWS → brackets).
// Where the window is comes from hypr (hyprland/focus.lua). After NoesiphOS's FocusCorners.qml (github.com/noesiph/noesiphos,
// MIT, Copyright (c) 2026 noesiph)
Scope {
    id: root

    property var at: null // { mon, x, y, w, h }, global
    Connections {
        target: Hyprland
        enabled: Rules.store.brackets
        function onRawEvent(e) {
            if (e.name !== "custom" || !e.data.startsWith("glyph-focus ")) return;
            const p = e.data.split(" ");
            root.at = p.length === 6 ? { mon: p[1], x: +p[2], y: +p[3], w: +p[4], h: +p[5] } : null;
        }
    }

    // hypr's answer to the first call can come before this listens: ask once more
    Timer { running: Rules.store.brackets || Rules.store.guides; interval: 800; onTriggered: Rules.hypr(Rules.focusLua()) }

    Variants {
        model: Rules.store.brackets ? Quickshell.screens : []
        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            // gone over a fullscreen window: an overlay there blocks direct scanout
            visible: !(Hyprland.monitorFor(modelData)?.activeWorkspace?.hasFullscreen ?? false)
            anchors { left: true; right: true; top: true; bottom: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "glyph-focus"

            readonly property var box: root.at?.mon === modelData.name ? root.at : null
            readonly property int off: Rules.store.border + 2 // clear of hypr's border
            readonly property int arm: 48
            property bool glide: false
            property real rx: 0
            property real ry: 0
            property real lx: 0
            property real ly: 0
            // the far corner trails, so the pair stretches on the way
            component Lead: NumberAnimation { duration: 190; easing.type: Easing.OutBack; easing.overshoot: 0.7 }
            component Trail: NumberAnimation { duration: 235; easing.type: Easing.OutBack; easing.overshoot: 0.7 }
            Behavior on rx { enabled: win.glide; Lead {} }
            Behavior on ry { enabled: win.glide; Lead {} }
            Behavior on lx { enabled: win.glide; Trail {} }
            Behavior on ly { enabled: win.glide; Trail {} }
            onBoxChanged: {
                if (!box) return;
                glide = Rules.moving && art.opacity > 0.3;
                const x = box.x - modelData.x, y = box.y - modelData.y;
                rx = Math.min(modelData.width, x + box.w + off);
                ry = Math.max(0, y - off);
                lx = Math.max(0, x - off);
                ly = Math.min(modelData.height, y + box.h + off);
            }

            Item {
                id: art
                anchors.fill: parent
                opacity: win.box ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: win.box ? 140 : 90; easing.type: Easing.OutCubic } }
                Bar { x: Math.round(win.rx) - width; y: Math.round(win.ry); width: win.arm; height: 2 }
                Bar { x: Math.round(win.rx) - width; y: Math.round(win.ry); width: 2; height: win.arm }
                Bar { x: Math.round(win.lx); y: Math.round(win.ly) - height; width: win.arm; height: 2 }
                Bar { x: Math.round(win.lx); y: Math.round(win.ly) - height; width: 2; height: win.arm }
            }
            component Bar: Rectangle { color: Theme.fg; antialiasing: false }
        }
    }
}
