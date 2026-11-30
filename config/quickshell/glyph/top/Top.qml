import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs
import qs.components

// local: top, a process manager in the shell's look (Super+B → shell:top). A real window, so it can stay open on a
// workspace. procs.py reads /proc only while it's shown and hands over apps: processes grouped by executable, with their
// window, GPU memory and members. Click a row to pick it, the chevron (or →) opens an app's processes, a tile or column
// head sorts. Picked: focus its window, pause, end (TERM to the app's main process), kill (KILL to every process).
// End and kill ask twice: the button turns red, the second press within 3 s does it
FloatingWindow {
    id: root

    // open → focused: close (Hyprland's close, onClosed hides it); open elsewhere: focus it. Hyprland decides which: Quickshell's
    // toplevel list went stale once the window came back at a reused address (activated stayed false)
    function toggle() {
        if (!visible) { visible = true; return; }
        Hyprland.dispatch(`(function() local w = hl.get_active_window(); if w and w.title == "${title}" then return hl.dsp.window.close() end; return hl.dsp.focus({ window = "title:^${title}$" }) end)()`);
    }

    title: "Glyph Top"
    visible: false
    implicitWidth: Math.round(1440 * Theme.s)
    implicitHeight: Math.round(940 * Theme.s)
    minimumSize: Qt.size(Math.round(1240 * Theme.s), Math.round(760 * Theme.s)) // below this the card and the columns overlap
    color: Theme.bg

    // ---- data ----
    property var snap: null
    readonly property var empty: ({ cpu: [], mem: [], gpu: [], heat: [] })
    property var hist: empty
    property var ghist: ({})      // app id → its CPU (% of the machine), last 60 readings
    property string sortKey: "cpu"
    property bool desc: true
    property int filter: 0
    readonly property var filters: ["mine", "windows", "all"]
    property int sel: 0           // picked app's id (the kernel row is -2), 0 = none
    property int selPid: 0        // a process inside it, 0 = the whole app
    property var expanded: ({})
    property string armed: ""     // "end" | "kill": the next press does it
    property string note: ""
    property bool lost: false     // procs.py ended while the window is up: the numbers are frozen, say so

    onClosed: visible = false // closed from Hyprland (Super+W): the next toggle opens it again
    onVisibleChanged: {
        if (visible) { input.forceActiveFocus(); return; }
        snap = null; hist = empty; ghist = {}; armed = ""; note = ""; sel = 0; selPid = 0; input.text = ""; lost = false;
    }

    Process {
        running: root.visible
        command: ["/usr/bin/python3", "-I", "-B", Qt.resolvedUrl("procs.py").toString().replace("file://", "")]
        stdout: SplitParser { onRead: l => root.take(l) }
        stderr: SplitParser { onRead: l => console.warn("top: " + l) }
        onExited: if (root.visible) root.lost = true // no respawn: reopening starts it again
    }
    IpcHandler { target: "top"; function toggle(): void { root.toggle(); } } // qs ipc -p ~/.config/quickshell/glyph call top toggle
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }
    Timer { id: unnote; interval: 3000; onTriggered: root.note = "" }

    readonly property var limits: ({ cpu: 90, gpu: 85 }) // °C, red from here
    function hottest(s) {
        const t = (s?.temps ?? []).filter(x => root.limits[x[0]]);
        return t.length ? t.reduce((a, b) => b[1] / root.limits[b[0]] > a[1] / root.limits[a[0]] ? b : a) : null;
    }
    readonly property var heat: hottest(snap)
    readonly property bool hot: heat !== null && heat[1] >= limits[heat[0]]

    function take(l) {
        let s;
        try { s = JSON.parse(l); } catch (e) { return; }
        lost = false;
        const push = (a, v) => a.concat([v]).slice(-60), h = hottest(s);
        hist = { cpu: push(hist.cpu, s.cpu), mem: push(hist.mem, s.mem / s.memTotal), gpu: push(hist.gpu, s.gpu?.load ?? 0),
                 heat: push(hist.heat, h ? h[1] / 100 : 0) };
        const gh = {};
        for (const g of s.groups) gh[g.id] = (ghist[g.id] ?? []).concat([g.cpu]).slice(-60);
        ghist = gh;
        snap = s;
        // the picked app or process is gone: let go of it, its pid may come back as something else
        if (sel && !cur) { sel = 0; selPid = 0; armed = ""; }
        else if (selPid && !curM) { selPid = 0; armed = ""; }
    }

    function label(g) { return g.win ? DesktopEntries.heuristicLookup(g.win.cls)?.name ?? g.name : g.name; }
    readonly property var groups: {
        if (!snap) return [];
        const q = input.text.trim().toLowerCase(), key = sortKey, dir = desc ? -1 : 1;
        const has = g => `${root.label(g)} ${g.comm} ${g.cmd} ${g.pid} ${g.win?.title ?? ""} ${g.win?.cls ?? ""}`.toLowerCase().includes(q)
            || g.members.some(m => `${m.comm} ${m.cmd} ${m.pid}`.toLowerCase().includes(q));
        const val = g => key === "name" ? root.label(g).toLowerCase() : g[key];
        return snap.groups.filter(g => (filter === 2 || g.mine && !g.kernel) && (filter !== 1 || g.win) && (!q || has(g)))
            .sort((a, b) => { const x = val(a), y = val(b); return x < y ? -dir : x > y ? dir : a.pid - b.pid; });
    }
    onGroupsChanged: sync()
    onExpandedChanged: sync()

    // the list model is updated in place: delegates stay and the list keeps its scroll
    ListModel { id: rows }
    function sync() {
        const out = [], key = sortKey, dir = desc ? -1 : 1;
        for (const g of groups) {
            out.push({ kind: "g", gid: g.id, pid: g.pid, name: label(g), sub: g.win ? g.win.title : g.kernel ? "threads of the kernel" : g.cmd,
                       cls: g.win?.cls ?? "", cpu: g.cpu, mem: g.mem, gpu: g.gpu, n: g.n, paused: g.paused, open: !!expanded[g.id] });
            if (!expanded[g.id]) continue;
            const ms = g.members.slice().sort((a, b) => key === "name" ? a.comm.localeCompare(b.comm) * -dir : ((a[key] ?? 0) - (b[key] ?? 0)) * dir || a.pid - b.pid);
            for (const m of ms)
                out.push({ kind: "m", gid: g.id, pid: m.pid, name: m.comm, sub: m.cmd, cls: "", cpu: m.cpu, mem: m.mem, gpu: m.gpu,
                           n: 1, paused: "Tt".includes(m.state), open: false });
        }
        for (let i = 0; i < out.length; i++) i < rows.count ? rows.set(i, out[i]) : rows.append(out[i]);
        if (rows.count > out.length) rows.remove(out.length, rows.count - out.length);
    }

    readonly property var cur: snap && sel ? snap.groups.find(g => g.id === sel) ?? null : null
    readonly property var curM: cur && selPid ? cur.members.find(m => m.pid === selPid) ?? null : null
    readonly property var curHist: cur ? ghist[cur.id] ?? [] : []

    function pickRow(i) {
        if (i < 0 || i >= rows.count) return;
        const r = rows.get(i);
        sel = r.gid;
        selPid = r.kind === "m" ? r.pid : 0;
        armed = "";
        list.positionViewAtIndex(i, ListView.Contain);
    }
    function rowOf() {
        for (let i = 0; i < rows.count; i++) {
            const r = rows.get(i);
            if (r.gid === sel && (selPid ? r.kind === "m" && r.pid === selPid : r.kind === "g")) return i;
        }
        return -1;
    }
    function move(d) { const i = rowOf(); pickRow(i < 0 ? 0 : Math.max(0, Math.min(rows.count - 1, i + d))); }
    function setOpen(id, o) {
        const e = Object.assign({}, expanded);
        if (o) e[id] = true; else delete e[id];
        expanded = e;
        if (!o && sel === id) selPid = 0;
    }
    function sortBy(k) {
        if (sortKey === k) desc = !desc;
        else { sortKey = k; desc = k !== "name"; }
    }

    // ---- actions ----
    function pids(all) {
        if (curM) return [curM.pid];
        if (!cur) return [];
        return all && cur.members.length ? cur.members.map(m => m.pid) : [cur.pid];
    }
    function say(s) { note = s; unnote.restart(); }
    function send(sig, all) {
        const p = pids(all);
        if (!p.length) return;
        Quickshell.execDetached(["kill", "-s", sig].concat(p.map(String)));
        say(`${sig.toLowerCase()} → ${p.length > 1 ? p.length + " processes" : "pid " + p[0]}`);
    }
    function act(what) {
        if (!cur || what !== "focus" && !mineCur) return;
        if (what === "focus") { if (cur?.win) Hyprland.dispatch(`hl.dsp.focus({ window = "address:${cur.win.address}" })`); return; }
        if (what === "pause" && paused) { send("CONT", true); return; }
        if (what === "pause" && frozen(curM ?? cur)) { say(frozen(curM ?? cur)); return; }
        // pause goes at once, unless stopping it takes more with it: then it asks twice like end and kill
        if (what === "pause" && !warn) { send("STOP", true); return; }
        if (armed !== what) { armed = what; disarm.restart(); return; }
        armed = "";
        send(what === "kill" ? "KILL" : what === "pause" ? "STOP" : "TERM", what !== "end");
    }
    // ending these takes more with it: say so on the armed press
    function vital(g) {
        if (!g) return "";
        const c = g.comm ?? "";
        if (c === "Hyprland" || c === "systemd" || c.startsWith("dbus")) return "it ends your session";
        if (c === "qs" && (g.cmd ?? "").includes("/glyph")) return "it's the shell, this window goes too";
        if (c === "Xwayland") return "every X app closes with it";
        if (["pipewire", "wireplumber", "pipewire-pulse"].includes(c)) return "sound stops until it restarts";
        return "";
    }
    // paused, these freeze the screen or this window, and nothing here could resume them
    function frozen(g) {
        const c = g?.comm ?? "";
        if (c === "Hyprland") return "can't pause it: the screen would freeze";
        if (c === "qs" && (g.cmd ?? "").includes("/glyph")) return "can't pause it: it's the shell, this window would freeze";
        return "";
    }
    readonly property string warn: vital(curM ?? cur)
    readonly property bool paused: curM ? "Tt".includes(curM.state) : cur?.paused ?? false
    readonly property bool mineCur: curM ? curM.uid === snap?.uid : cur?.mine ?? false

    // ---- formatting ----
    function gib(b) { return (b / 1073741824).toFixed(1); }
    function mb(b) { return b < 1073741824 ? `${Math.round(b / 1048576)} M` : `${(b / 1073741824).toFixed(1)} G`; }
    function span(s) {
        s = Math.max(0, Math.round(s));
        return s < 60 ? `${s} s` : s < 3600 ? `${Math.floor(s / 60)} m` : s < 86400 ? `${Math.floor(s / 3600)} h ${Math.floor(s % 3600 / 60)} m`
            : `${Math.floor(s / 86400)} d ${Math.floor(s % 86400 / 3600)} h`;
    }
    readonly property var states: ({ R: "running", S: "sleeping", D: "waiting on disk", Z: "zombie", T: "paused", t: "traced", I: "idle" })

    // ---- view ----
    Stage {
        id: stage

        Item {
            id: page
            anchors { fill: parent; margins: 28 }
            focus: true

            // head: name and counts, filter pills, search
            Item {
                id: head
                width: parent.width
                height: 48

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 14
                    Lb { anchors.verticalCenter: parent.verticalCenter; text: "top"; color: Theme.fg; px: 12 }
                    Lb {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.lost ? "stopped reading · close and open again · qs log has why"
                            : root.snap ? `${root.snap.procs} processes  ·  ${root.snap.threads} threads  ·  up ${root.span(root.snap.uptime)}  ·  load ${root.snap.load.join(" ")}` : "reading"
                        color: root.lost ? Theme.fg : Theme.grey
                        px: 10
                    }
                }

                Row {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 12

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: seg.width + 8
                        height: 44
                        radius: Theme.corner(22)
                        color: Theme.s1
                        Row {
                            id: seg
                            anchors.centerIn: parent
                            Repeater {
                                model: root.filters
                                Rectangle {
                                    required property string modelData
                                    required property int index
                                    readonly property bool on: root.filter === index
                                    width: fl.width + 36
                                    height: 36
                                    radius: Theme.corner(18)
                                    color: on ? Theme.fg : fh.hovered ? Theme.s2 : "transparent"
                                    Lb { id: fl; anchors.centerIn: parent; text: modelData; color: parent.on ? Theme.ink : Theme.grey; px: 10 }
                                    HoverHandler { id: fh; cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: root.filter = index }
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: 380
                        height: 44
                        radius: Theme.corner(22)
                        color: Theme.s1
                        Icon { id: lens; x: 18; anchors.verticalCenter: parent.verticalCenter; text: "\u{F0349}"; color: Theme.grey; font.pixelSize: 18 }
                        TextInput {
                            id: input
                            anchors { left: lens.right; leftMargin: 12; right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                            font { family: Theme.ui; pixelSize: 15 }
                            color: Theme.fg
                            selectionColor: Theme.s3
                            clip: true
                            focus: true
                            cursorDelegate: Rectangle {
                                width: 2
                                color: Theme.accent
                                Timer { running: input.activeFocus; interval: 500; repeat: true; onTriggered: parent.opacity = 1 - parent.opacity }
                            }
                            Text {
                                visible: !input.text
                                text: "Name, command or pid"
                                font: input.font
                                color: Theme.mute
                            }
                            Keys.onPressed: e => {
                                const shift = e.modifiers & Qt.ShiftModifier;
                                if (e.key === Qt.Key_Escape) {
                                    if (root.armed) root.armed = "";
                                    else if (input.text) input.text = "";
                                    else if (root.sel) { root.sel = 0; root.selPid = 0; }
                                    else root.visible = false;
                                } else if (e.key === Qt.Key_Down) root.move(1);
                                else if (e.key === Qt.Key_Up) root.move(-1);
                                else if (e.key === Qt.Key_PageDown) root.move(10);
                                else if (e.key === Qt.Key_PageUp) root.move(-10);
                                else if (e.key === Qt.Key_Right && !input.text && root.cur?.members.length) root.setOpen(root.sel, true);
                                else if (e.key === Qt.Key_Left && !input.text && root.sel) root.setOpen(root.sel, false);
                                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                                    if (root.cur?.win) root.act("focus");
                                    else if (root.cur?.members.length) root.setOpen(root.sel, !root.expanded[root.sel]);
                                } else if (e.key === Qt.Key_Delete && (shift || input.cursorPosition === input.text.length)) root.act(shift ? "kill" : "end"); // at the end Delete has nothing to delete
                                else if (e.key === Qt.Key_P && e.modifiers & Qt.ControlModifier) root.act("pause");
                                else if (e.key === Qt.Key_Tab) root.filter = (root.filter + 1) % 3;
                                else if (e.key === Qt.Key_Backtab) root.filter = (root.filter + 2) % 3;
                                else return;
                                e.accepted = true;
                            }
                        }
                    }
                }
            }

            // tiles: cpu, memory, gpu (with a card), heat
            Row {
                id: tiles
                y: head.height + 20
                width: parent.width
                spacing: 16
                readonly property int n: root.snap?.gpu ? 4 : 3
                readonly property real w: (width - (n - 1) * spacing) / n

                Tile {
                    width: tiles.w
                    label: "cpu"
                    value: root.snap ? Math.round(root.snap.cpu * 100) : "--"
                    unit: "%"
                    sub: root.snap ? `${root.snap.ghz.toFixed(1)} ghz  ·  ${root.snap.ncpu} threads` : ""
                    values: root.hist.cpu
                    active: root.sortKey === "cpu"
                    onClicked: root.sortBy("cpu")
                }
                Tile {
                    width: tiles.w
                    label: "memory"
                    value: root.snap ? Math.round(root.snap.mem / root.snap.memTotal * 100) : "--"
                    unit: "%"
                    sub: root.snap ? `${root.gib(root.snap.mem)} / ${Math.round(root.snap.memTotal / 1073741824)} gb` + (root.snap.swap > 134217728 ? `  ·  swap ${root.gib(root.snap.swap)}` : "") : ""
                    values: root.hist.mem
                    active: root.sortKey === "mem"
                    onClicked: root.sortBy("mem")
                }
                Tile {
                    visible: !!root.snap?.gpu
                    width: tiles.w
                    label: "gpu"
                    value: root.snap?.gpu ? Math.round(root.snap.gpu.load * 100) : "--"
                    unit: "%"
                    sub: root.snap?.gpu ? `${Math.round(root.snap.gpu.w)} w  ·  ${root.gib(root.snap.gpu.used)} / ${Math.round(root.snap.gpu.total / 1073741824)} gb` : ""
                    values: root.hist.gpu
                    active: root.sortKey === "gpu"
                    onClicked: root.sortBy("gpu")
                }
                Tile {
                    width: tiles.w
                    label: root.heat ? `heat · ${root.heat[0]}` : "heat"
                    value: root.heat ? root.heat[1] : "--"
                    unit: "°c"
                    sub: (root.snap?.temps ?? []).map(t => `${t[0]} ${t[1]}°`).join("  ·  ")
                    values: root.hist.heat
                    hot: root.hot
                    clickable: false
                }
            }

            // list on the left, the picked app on the right
            Item {
                id: body
                y: tiles.y + 180 + 24
                width: parent.width
                height: parent.height - y

                Item {
                    id: left
                    width: root.cur ? parent.width - side.width - 16 : parent.width
                    height: parent.height

                    // column heads, same widths as ProcRow's numbers
                    Item {
                        id: heads
                        width: parent.width
                        height: 30
                        readonly property var cols: [["name", "name", 0], ["cpu", "cpu", 96], ["mem", "memory", 112], ["gpu", "gpu", 112], ["pid", "pid", 96]]
                            .filter(c => c[0] !== "gpu" || root.snap?.gpu)

                        Head { x: 88; k: "name"; t: "name" }
                        Row {
                            anchors { right: parent.right; rightMargin: 24 }
                            Repeater {
                                model: heads.cols.slice(1)
                                Head {
                                    required property var modelData
                                    k: modelData[0]
                                    t: modelData[1]
                                    width: modelData[2]
                                    horizontalAlignment: Text.AlignRight
                                }
                            }
                        }
                    }

                    ListView {
                        id: list
                        y: heads.height + 6
                        width: parent.width
                        height: parent.height - y
                        clip: true
                        model: rows
                        boundsBehavior: Flickable.StopAtBounds
                        delegate: ProcRow {
                            width: list.width
                            showGpu: !!root.snap?.gpu
                            picked: kind === "g" ? gid === root.sel && root.selPid === 0 : pid === root.selPid && gid === root.sel
                            onPick: { root.sel = gid; root.selPid = kind === "m" ? pid : 0; root.armed = ""; input.forceActiveFocus(); }
                            onToggle: root.setOpen(gid, !open)
                            onActivate: {
                                root.sel = gid;
                                if (root.cur?.win) root.act("focus");
                                else if (n > 1) root.setOpen(gid, !open);
                            }
                        }
                    }

                    Lb {
                        anchors.centerIn: list
                        visible: rows.count === 0
                        text: root.snap ? "nothing matches" : "reading processes"
                        px: 11
                    }
                }

                // the picked app
                Rectangle {
                    id: side
                    visible: root.cur !== null
                    anchors.right: parent.right
                    width: 430
                    height: parent.height
                    radius: Theme.corner(28)
                    color: Theme.s1

                    readonly property var g: root.cur
                    readonly property var m: root.curM
                    readonly property string icon: g?.win ? Quickshell.iconPath(DesktopEntries.heuristicLookup(g.win.cls)?.icon ?? g.win.cls, true) : ""
                    readonly property var peak: Math.max(100 / (root.snap?.ncpu ?? 1), ...root.curHist)

                    Flickable {
                        anchors { fill: parent; margins: 28; bottomMargin: 28 + acts.height + 20 }
                        contentHeight: info.height
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        Column {
                            id: info
                            width: parent.width
                            spacing: 18

                            Row {
                                spacing: 16
                                width: parent.width
                                Image {
                                    visible: side.icon !== ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 44
                                    height: 44
                                    source: side.icon
                                    sourceSize: Qt.size(88, 88)
                                }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - (side.icon ? 60 : 0)
                                    spacing: 4
                                    Text {
                                        width: parent.width
                                        elide: Text.ElideRight
                                        textFormat: Text.PlainText
                                        text: side.m ? side.m.comm : side.g ? root.label(side.g) : ""
                                        font { family: Theme.ui; pixelSize: 26 }
                                        color: Theme.fg
                                    }
                                    Text {
                                        width: parent.width
                                        wrapMode: Text.WrapAnywhere
                                        maximumLineCount: 2
                                        elide: Text.ElideRight
                                        textFormat: Text.PlainText
                                        text: (side.m ? side.m.cmd : side.g?.cmd) || side.g?.comm || ""
                                        font { family: Theme.mono; pixelSize: 11 }
                                        color: copyHov.hovered ? Theme.fg : Theme.grey
                                        lineHeight: 1.2
                                        HoverHandler { id: copyHov; cursorShape: Qt.PointingHandCursor }
                                        TapHandler {
                                            onTapped: {
                                                Quickshell.execDetached(["wl-copy", "--", parent.text]);
                                                root.say("command copied");
                                            }
                                        }
                                    }
                                }
                            }

                            Row {
                                spacing: 36
                                Column {
                                    spacing: 8
                                    Lb { text: "cpu"; px: 10 }
                                    Row {
                                        spacing: 6
                                        readonly property real v: side.m?.cpu ?? side.g?.cpu ?? 0
                                        Num { text: parent.v < 0.05 ? "0" : parent.v < 10 ? parent.v.toFixed(1) : Math.round(parent.v); font.pixelSize: 36 }
                                        Lb { anchors.bottom: parent.bottom; anchors.bottomMargin: 3; text: "%"; px: 11 }
                                    }
                                }
                                Column {
                                    spacing: 8
                                    Lb { text: "memory"; px: 10 }
                                    Row {
                                        spacing: 6
                                        readonly property real b: side.m ? side.m.mem : side.g?.mem ?? 0
                                        Num { text: parent.b < 1073741824 ? Math.round(parent.b / 1048576) : (parent.b / 1073741824).toFixed(1); font.pixelSize: 36 }
                                        Lb { anchors.bottom: parent.bottom; anchors.bottomMargin: 3; text: parent.b < 1073741824 ? "mb" : "gb"; px: 11 }
                                    }
                                }
                                Column {
                                    visible: !!root.snap?.gpu && !side.m
                                    spacing: 8
                                    Lb { text: "gpu"; px: 10 }
                                    Row {
                                        spacing: 6
                                        readonly property real b: side.g?.gpu ?? 0
                                        Num { text: parent.b <= 0 ? "0" : parent.b < 1073741824 ? Math.round(parent.b / 1048576) : (parent.b / 1073741824).toFixed(1); font.pixelSize: 36 }
                                        Lb { anchors.bottom: parent.bottom; anchors.bottomMargin: 3; text: parent.b < 1073741824 ? "mb" : "gb"; px: 11 }
                                    }
                                }
                            }

                            Column {
                                visible: !side.m
                                width: parent.width
                                spacing: 10
                                Lb { text: `cpu · last ${Math.round(root.curHist.length * 1.5)} s`; px: 10 }
                                Spark { width: parent.width; cols: 48; rows: 5; values: root.curHist.map(v => v / side.peak) }
                            }

                            Column {
                                width: parent.width
                                spacing: 5
                                Repeater {
                                    model: {
                                        const g = side.g, m = side.m, s = root.snap;
                                        if (!g || !s) return [];
                                        const rows = m ? [["state", root.states[m.state] ?? m.state], ["threads", m.threads],
                                                          ["gpu memory", m.gpu > 0 ? root.mb(m.gpu) : ""], ["user", m.uid !== s.uid ? "not yours" : ""]]
                                            : [["started", `${root.span(s.at - g.start)} ago`], ["state", g.paused ? "paused" : root.states[g.state] ?? g.state],
                                               ["processes", g.n > 1 ? g.n : ""], ["threads", g.threads], ["gpu use", g.gpuUse > 0 ? `${g.gpuUse}%` : ""],
                                               ["workspace", g.win ? g.win.ws : ""], ["user", g.mine ? "" : g.user]];
                                        return rows.filter(r => r[1] !== "" && r[1] !== undefined);
                                    }
                                    Item {
                                        required property var modelData
                                        width: info.width
                                        height: 18
                                        Lb { anchors.verticalCenter: parent.verticalCenter; text: modelData[0]; px: 10 }
                                        Text {
                                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                            width: Math.min(implicitWidth, parent.width - 120)
                                            horizontalAlignment: Text.AlignRight
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                            text: `${modelData[1]}`
                                            font { family: Theme.mono; pixelSize: 12 }
                                            color: Theme.fg
                                        }
                                    }
                                }
                            }

                        }
                    }

                    // actions, pinned to the bottom of the card
                    Column {
                        id: acts
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 28 }
                        spacing: 14
                        Lb {
                            width: parent.width
                            elide: Text.ElideRight
                            text: copyHov.hovered && !root.note ? "click the command to copy it"
                                : root.note || (!root.mineCur ? `owned by ${side.g?.user ?? "someone else"} · read only`
                                : root.armed ? `press again to ${root.armed}` + (root.armed === "pause" ? " · other things wait on it" : root.warn ? ` · ${root.warn}` : "")
                                : "del end · shift del kill · ctrl p pause")
                            color: root.armed ? Theme.fg : root.note ? Theme.grey : Theme.mute
                            px: 10
                        }
                        Row {
                            id: btns
                            readonly property bool win: !!side.g?.win && !side.m
                            readonly property real w: (parent.width - (win ? 3 : 2) * spacing) / (win ? 4 : 3)
                            width: parent.width
                            spacing: 8
                            Btn { visible: btns.win; width: btns.w; text: "focus"; icon: "\u{F03CC}"; primary: true; onClicked: root.act("focus") }
                            Btn { width: btns.w; text: root.armed === "pause" ? "sure?" : root.paused ? "resume" : "pause"; icon: root.paused ? "\u{F040A}" : "\u{F03E4}"; usable: root.mineCur; armed: root.armed === "pause"; onClicked: root.act("pause") }
                            Btn { width: btns.w; text: root.armed === "end" ? "sure?" : "end"; icon: "\u{F0156}"; usable: root.mineCur; armed: root.armed === "end"; onClicked: root.act("end") }
                            Btn { width: btns.w; text: root.armed === "kill" ? "sure?" : "kill"; icon: "\u{F015C}"; usable: root.mineCur; armed: root.armed === "kill"; onClicked: root.act("kill") }
                        }
                    }
                }
            }
        }
    }

    component Head: Lb {
        property string k
        property string t
        readonly property bool on: root.sortKey === k
        text: t + (on ? (root.desc ? "  ↓" : "  ↑") : "")
        px: 10
        color: on || hh.hovered ? Theme.fg : Theme.grey
        HoverHandler { id: hh; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: root.sortBy(parent.k) }
    }
}
