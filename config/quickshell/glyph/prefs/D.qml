import QtQuick
import qs
import qs.components

// local: the console's numbers and short words: Doto at 700 (the board's), square dots when it floats. At Num's 900 its dots fuse at these sizes
Num {
    font.weight: Font.Bold
    font.variableAxes: ({ "ROND": Theme.boxy ? 0 : 100, "wght": 700 })
}
