import QtQuick
import qs

// history as a dot matrix, newest on the right: per column the top dot lit, the ones under it grey, unlit s2 (the deck's
// core grid). values 0…1, oldest first; no reading yet = the column stays unlit
Grid {
    id: g

    property var values: []
    property int cols: 40
    property int rows: 6
    property color lit: Theme.fg
    readonly property real pitch: width / cols
    readonly property real d: pitch * 0.62

    columns: cols
    spacing: pitch - d
    height: rows * pitch - spacing

    Repeater {
        model: g.cols * g.rows

        Rectangle {
            required property int index
            readonly property int up: g.rows - Math.floor(index / g.cols) // rows at the top … 1 at the bottom
            readonly property var v: g.values[g.values.length - g.cols + index % g.cols]
            readonly property int lvl: v === undefined ? 0 : Math.max(1, Math.round(Math.min(1, v) * g.rows))
            width: g.d
            height: g.d
            radius: g.d / 2
            color: up === lvl ? g.lit : up < lvl ? Theme.grey : Theme.s2
        }
    }
}
