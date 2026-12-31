import QtQuick
import qs
import qs.components
import qs.services
import qs.settings
import "../bento.js" as Bento

// local: HOME in the console (prefs/Console.qml): the bento on this screen, 3 × 3, edited with upstream's grid logic (bento.js):
// a widget keeps its cell, gaps stay. Drag — from the grid, the off-grid tray or a widget's key — and the others make room
// while it's held; dropped on the tray it's parked (still in the list, not on home), anywhere else it's removed. A click picks a
// tile, another — the next kind. In focus: ←→ pick, shift + arrows move, ↵ next kind, del remove, esc drops a drag.
// Each screen keeps its own set once it's edited (ctl.setWidgets)
Item {
    id: root

    required property var ctl
    property bool live: false
    readonly property var ids: ctl.list("widgets")
    readonly property var cells: ctl.cells
    readonly property var placed: cells.filter(c => c.fits)
    readonly property var off: cells.filter(c => !c.fits)
    readonly property var kinds: Object.keys(Theme.kinds)
    property string curId: ""
    readonly property var picked: cells.find(c => c.id === curId) ?? cells[0] ?? null
    readonly property string head: `desktop · bento 3 × 3 · ${ctl.mon}`
    Connections { target: root.ctl; function onMonChanged() { root.cancel(); root.curId = ""; } }
    onLiveChanged: if (!live) cancel()

    function round(id) { return ctl.rounds.includes(id); }
    function wide(span) { return span * 160 + (span - 1) * 14; }
    function tap(id) {
        grid.forceActiveFocus();
        if (curId === id) swap(id);
        else curId = id;
    }
    function swap(id) {
        const r = Bento.swapKind(ids, Theme.kinds, id, kinds);
        ctl.setWidgets(r.ids);
        curId = r.nextId;
    }
    function remove(id) {
        ctl.setWidgets(Bento.remove(ids, Theme.kinds, id).ids);
        curId = "";
    }
    function add(id) {
        ctl.setWidgets(Bento.add(ids, Theme.kinds, id).ids);
        curId = id;
    }

    // ---- a drag: nothing is written until the drop, the grid only shows where things would go ----
    property string dragId: ""
    property string from: "" // "grid" | "off" | "key"
    property string mode: "" // "place" | "off" | "remove" | "" — a drop does nothing
    property var plan: null  // what bento.js would do
    property point grab      // where the widget is held
    readonly property bool dragging: dragId !== ""
    readonly property bool warn: mode === "remove" || (plan?.displaced?.length ?? 0) > 0

    function lift(id, source, item, press) {
        const p = item.mapFromItem(null, press.x, press.y);
        grab = Qt.point(p.x / item.width * wide(Theme.kinds[id]), p.y / item.height * 160);
        grid.forceActiveFocus();
        curId = dragId = id;
        from = source;
    }
    function drag(scene) {
        if (!dragging) return;
        const p = mapFromItem(null, scene.x, scene.y), span = Theme.kinds[dragId];
        ghost.x = p.x - grab.x;
        ghost.y = p.y - grab.y;
        if (p.x > -30 && p.x < grid.width + 20 && p.y > -30 && p.y < grid.height + 30) {
            const row = Math.max(0, Math.min(2, Math.round(ghost.y / 174)));
            const col = Math.max(0, Math.min(3 - span, Math.round(ghost.x / 174)));
            if (mode === "place" && plan.row === row && plan.col === col) return;
            plan = Bento.place(ids, Theme.kinds, dragId, row, col);
            mode = "place";
        } else if (from === "grid") {
            const park = p.x > tray.x - 10 && p.x < tray.x + tray.width + 20 && p.y > tray.y - 20 && p.y < tray.y + tray.height + 30;
            if (mode === (park ? "off" : "remove")) return;
            mode = park ? "off" : "remove";
            plan = park ? Bento.moveToOff(ids, Theme.kinds, dragId) : Bento.remove(ids, Theme.kinds, dragId);
        } else {
            mode = "";
            plan = null;
        }
    }
    function cancel() {
        dragId = from = mode = "";
        plan = null;
    }
    function drop() {
        if (!dragging) return;
        const next = plan?.ids, gone = mode === "remove";
        cancel();
        if (gone) curId = "";
        if (next) ctl.setWidgets(next);
    }
    // the drop waits for the signal to end: a new list rebuilds the tiles, the dragged one too
    component Lift: DragHandler {
        id: lifter
        required property string wid
        required property string source
        target: null
        onActiveChanged: {
            if (active) root.lift(wid, source, lifter.parent, centroid.scenePressPosition);
            else Qt.callLater(root.drop);
        }
        onCentroidChanged: if (active) root.drag(centroid.scenePosition)
    }
    // a widget's name and size, in its tile
    component Names: Column {
        id: names
        property string wid
        property bool ink
        readonly property int span: Theme.kinds[wid] ?? 1
        readonly property bool mid: root.round(wid)
        x: mid ? (parent.width - width) / 2 : 18
        y: mid ? (parent.height - height) / 2 : parent.height - height - 18
        spacing: 6
        Lb { anchors.horizontalCenter: names.mid ? parent.horizontalCenter : undefined; text: names.wid; px: 11; color: names.ink ? Theme.ink : Theme.fg }
        Lb { anchors.horizontalCenter: names.mid ? parent.horizontalCenter : undefined; text: names.span === 1 ? "1 cell" : `${names.span} cells`; px: 10; color: names.ink ? Theme.ink : Theme.mute }
    }

    // ---- the grid ----
    Item {
        id: grid
        width: 508
        height: 508
        activeFocusOnTab: true
        Keys.onPressed: e => {
            const id = root.picked?.id ?? "", k = e.key;
            const dc = k === Qt.Key_Left ? -1 : k === Qt.Key_Right ? 1 : 0;
            const dr = k === Qt.Key_Up ? -1 : k === Qt.Key_Down ? 1 : 0;
            if (root.dragging) {
                if (k === Qt.Key_Escape) root.cancel();
            } else if ((dc || dr) && e.modifiers & Qt.ShiftModifier) {
                if (id) {
                    root.curId = id;
                    root.ctl.setWidgets(Bento.moveStep(root.ids, Theme.kinds, id, dr, dc).ids);
                }
            } else if (dc) {
                const n = root.cells.length;
                if (n) root.curId = root.cells[(root.cells.findIndex(c => c.id === id) + dc + n) % n].id;
            } else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) {
                if (id) root.swap(id);
                else root.add(root.kinds[0]);
            } else if (k === Qt.Key_Delete || k === Qt.Key_Backspace) {
                if (id) root.remove(id);
            } else return;
            e.accepted = true;
        }
        // an empty cell: four rows of unlit dots
        Repeater {
            model: 9
            Grid {
                required property int index
                x: index % 3 * 174
                y: Math.floor(index / 3) * 174
                columns: 4
                padding: 17
                spacing: 34
                Repeater {
                    model: 16
                    Rectangle { width: 6; height: 6; radius: Theme.soft(3); color: Theme.s3 }
                }
            }
        }
        // where the held one lands
        Rectangle {
            visible: root.mode === "place"
            z: 1
            x: (root.plan?.col ?? 0) * 174
            y: (root.plan?.row ?? 0) * 174
            width: root.wide(root.plan?.span ?? 1)
            height: 160
            radius: root.round(root.dragId) ? 80 : Theme.corner(28)
            color: Theme.fade(root.warn ? Theme.accent : Theme.fg, 0.08)
            border { width: 2; color: root.warn ? Theme.accent : Theme.fg }
        }
        Repeater {
            model: root.placed
            Rectangle {
                id: tile
                required property var modelData // { id, row, col, span, fits }
                readonly property string wid: modelData.id
                readonly property bool held: root.dragId === wid
                readonly property var slot: (held ? null : root.plan?.placed.find(c => c.id === wid)) ?? modelData // it makes room
                readonly property bool on: !root.dragging && root.picked?.id === wid
                readonly property bool hot: on && grid.activeFocus
                x: slot.col * 174
                y: slot.row * 174
                width: root.wide(modelData.span)
                height: 160
                radius: root.round(wid) ? 80 : Theme.corner(28)
                color: hot ? Theme.fg : Theme.s1
                border { width: on ? 2 : 1; color: on ? Theme.fg : Theme.s3 }
                opacity: held ? 0 : root.plan?.displaced?.includes(wid) ? 0.25 : 1
                Behavior on color { ColorAnimation { duration: Theme.t } }
                Behavior on x { enabled: Rules.moving && root.dragging; NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
                Behavior on y { enabled: Rules.moving && root.dragging; NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
                Names { wid: tile.wid; ink: tile.hot }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.tap(tile.wid) }
                Lift { wid: tile.wid; source: "grid" }
            }
        }
    }

    // ---- the numbers ----
    Column {
        x: root.ctl.narrow ? 548 : 580
        width: root.ctl.narrow ? 404 : 600
        Lb { text: "cells used"; px: 13 }
        Row {
            topPadding: 14
            spacing: 10
            D { id: usedN; text: (root.plan?.placed ?? root.placed).reduce((a, c) => a + c.span, 0); font.pixelSize: 140 }
            D { anchors.baseline: usedN.baseline; text: "/9"; font.pixelSize: 50; color: Theme.mute }
        }
        Lb { topPadding: 44; text: root.dragging ? "moving" : "selected"; px: 13 }
        D { topPadding: lead + 14; text: (root.dragId || root.picked?.id || "empty").toUpperCase(); font.pixelSize: 52 }
        Lb {
            topPadding: 12
            width: parent.width
            elide: Text.ElideRight
            px: 11
            color: root.dragging && root.warn ? Theme.accent : Theme.grey
            text: root.dragging ? ({ place: root.plan?.label || "stays here", off: "parks off the grid", remove: "drop to remove" })[root.mode] ?? "drag it onto the grid"
                : !root.picked ? "↵ adds one"
                : (root.picked.span === 1 ? "1 cell" : `${root.picked.span} cells`) + (root.picked.fits ? "" : " · off grid") + " · ↵ next kind · del remove"
        }
    }

    // ---- the off-grid tray: in the list, not on home. What doesn't fit lands here too ----
    Rectangle {
        id: tray
        readonly property bool over: root.mode === "off"
        // a cell in the tray; more of them get narrower
        readonly property real u: Math.min(56, (width - 32 - (root.off.length - 1) * 8) / Math.max(1, root.off.reduce((a, c) => a + c.span, 0)))
        x: root.ctl.narrow ? 548 : 580
        y: 396
        width: 404
        height: 112
        radius: Theme.soft(Theme.corner(8))
        color: over ? Theme.s2 : "transparent"
        border { width: over ? 1.5 : 1; color: over ? Theme.fg : root.from === "grid" ? Theme.mute : Theme.s2 }
        Behavior on color { ColorAnimation { duration: Theme.t } }
        Lb {
            x: 16
            y: 12
            width: parent.width - 32
            elide: Text.ElideRight
            px: 11
            color: Theme.mute
            text: !Theme.scr(root.ctl.mon, "home") ? "this screen has no home · display shows it"
                : root.off.length ? `off grid · ${root.off.length} · drag onto the grid` : "off grid · drop here to park"
        }
        Row {
            x: 16
            y: 42
            spacing: 8
            Repeater {
                model: root.off
                Rectangle {
                    id: mini
                    required property var modelData
                    readonly property string wid: modelData.id
                    readonly property bool on: !root.dragging && root.picked?.id === wid
                    readonly property bool hot: on && grid.activeFocus
                    width: modelData.span * tray.u
                    height: 56
                    radius: root.round(wid) ? width / 2 : Theme.corner(10)
                    color: hot ? Theme.fg : Theme.s1
                    border { width: on ? 1.5 : 1; color: on ? Theme.fg : Theme.s3 }
                    opacity: root.dragId === wid ? 0.25 : 1
                    Lb { anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 6); elide: Text.ElideRight; px: 9; font.letterSpacing: 0; text: mini.wid; color: mini.hot ? Theme.ink : Theme.fg }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { grid.forceActiveFocus(); root.curId = mini.wid; } }
                    Lift { wid: mini.wid; source: "off" }
                }
            }
        }
    }

    // ---- the keys ----
    Column {
        x: root.ctl.narrow ? 1000 : 1250
        spacing: 34
        Block {
            visible: root.ctl.multi
            title: "edit the bento on"
            note: "each screen keeps its own"
            Bank { minW: 84; opts: root.ctl.sorted; cur: root.ctl.sorted.indexOf(root.ctl.mon); onPicked: i => root.ctl.pickMon = root.ctl.sorted[i] }
        }
        Block {
            title: "widgets"
            note: "lamp on = on home or parked · drag an unlit one in"
            Flow {
                width: root.ctl.narrow ? 744 : 1106
                spacing: 12
                Repeater {
                    model: root.kinds
                    Key {
                        id: wkey
                        required property string modelData
                        minW: 162
                        text: modelData + (Theme.kinds[modelData] > 1 ? ` ·${Theme.kinds[modelData]}` : "")
                        on: root.ids.includes(modelData)
                        onHit: on ? root.remove(modelData) : root.add(modelData)
                        Lift { wid: wkey.modelData; source: "key"; enabled: !wkey.on }
                    }
                }
            }
        }
        // the cat's gif (services/Gifs), while the cat is selected. Click, or ←→ in focus
        Block {
            id: gifPick
            visible: root.picked?.id === "cat"
            title: "the cat's gif"
            note: `${Gifs.name(Gifs.cur)} · ${Gifs.sel + 1} of ${Gifs.list.length}`
            ListView {
                id: gifStrip
                width: 404
                height: 58
                orientation: ListView.Horizontal
                spacing: (width - 6 * 58) / 5 // six to a row
                clip: true
                snapMode: ListView.SnapToItem
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: false
                activeFocusOnTab: true
                model: Gifs.list
                currentIndex: Gifs.sel
                onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                Keys.onPressed: e => {
                    if (e.key === Qt.Key_Left) Gifs.step(-1);
                    else if (e.key === Qt.Key_Right) Gifs.step(1);
                    else return;
                    e.accepted = true;
                }
                delegate: Rectangle {
                    id: th
                    required property string modelData
                    required property int index
                    width: 58
                    height: 58
                    radius: Theme.soft(Theme.corner(8))
                    color: Theme.s1
                    border { width: index === Gifs.sel || gifStrip.activeFocus ? 1.5 : 1; color: index === Gifs.sel ? Theme.fg : Theme.s3 }
                    GifDots { anchors { fill: parent; margins: 6 } path: th.modelData; bg: th.color; playing: gifPick.visible && root.live }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            Gifs.pick(th.modelData);
                            gifStrip.forceActiveFocus();
                        }
                    }
                }
            }
        }
    }

    // the held widget, under the cursor
    Rectangle {
        id: ghost
        visible: root.dragging
        z: 10
        width: root.wide(Theme.kinds[root.dragId] ?? 1)
        height: 160
        radius: root.round(root.dragId) ? 80 : Theme.corner(28)
        color: Theme.s2
        border { width: 2; color: root.mode === "remove" ? Theme.accent : Theme.fg }
        opacity: root.mode === "remove" ? 0.6 : 0.94
        Names { wid: root.dragId }
    }
}
