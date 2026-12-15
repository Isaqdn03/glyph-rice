pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import qs

// cava в фоне, пока кто-то смотрит (active): 8 полос моно 0…1, от баса к верхам (число — в cava.conf)
Singleton {
    id: root

    property bool active: false
    property var bars: [0, 0, 0, 0, 0, 0, 0, 0]
    property string _last: ""

    // local: the wallpaper's beat — how far the bass jumps above its last ~second, fast rise, slow fall: rests near 0,
    // kicks reach .5–.9. Cava runs for it whenever music plays (Theme.state.wallPulse) or the wallpaper picker is open —
    // its autosens needs ~2 s to stop clipping, so it isn't started only when a wallpaper shows; home/Back gates the shader
    readonly property bool beatOn: Media.playing && (Sys.wallOpen || Theme.state.wallPulse && Theme.state.wall !== "" && !Game.on)
    property real bass: 0
    property real slow: 0.5
    onBarsChanged: pulse()
    function pulse() {
        const b = Math.min(1, ((bars[0] ?? 0) + (bars[1] ?? 0)) / 2);
        // a cava that can't open its input (pipewire not up yet at login) prints only "\e]0;cava\a": NaN bars would
        // stick in slow for good, and a NaN beat paints the wallpaper black
        if (!isFinite(b)) return;
        slow = slow * 0.95 + b * 0.05;
        const t = Math.max(0, Math.min(1, (b - slow) * 5));
        bass = t > bass ? t : bass * 0.8 + t * 0.2;
    }

    Process {
        running: root.active || root.beatOn // local: beatOn
        command: ["cava", "-p", Quickshell.shellPath("services/cava.conf")]
        stdout: SplitParser {
            onRead: line => {
                if (line === root._last) { if (root.beatOn) root.pulse(); return; } // local: pulse — a held level still has to fall
                root._last = line;
                const parts = line.split(";");
                const out = [];
                for (let i = 0; i < parts.length; i++) {
                    if (parts[i] !== "") out.push(+parts[i] * 0.01);
                }
                if (out.length) root.bars = out;
            }
        }
        onRunningChanged: if (!running) { root._last = ""; root.bars = [0, 0, 0, 0, 0, 0, 0, 0]; root.bass = 0; } // local: bass
    }
}
