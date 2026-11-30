import QtQuick
import qs
import qs.components

// a stat card: label, Doto value + unit, a detail line, the last minute as dots. Clicking sorts the list by it
// (`active` = the list's sort, a small white dot by the label). hot = red, the one alert on the window
Rectangle {
    id: t

    property string label
    property string value
    property string unit
    property string sub
    property var values: []
    property bool active: false
    property bool hot: false
    property bool clickable: true
    signal clicked

    height: 180
    radius: Theme.corner(28)
    color: hov.hovered && clickable ? Theme.s2 : Theme.s1
    Behavior on color { ColorAnimation { duration: 160 } }

    Row {
        x: 24
        y: 20
        spacing: 10
        Lb { text: t.label; color: t.active ? Theme.fg : Theme.grey; px: 11 }
        Rectangle { visible: t.active; anchors.verticalCenter: parent.verticalCenter; width: 6; height: 6; radius: 3; color: Theme.fg }
    }
    Row {
        x: 24
        y: 44
        spacing: 8
        Num { text: t.value; font.pixelSize: 44; color: t.hot ? Theme.red : Theme.fg }
        Lb { anchors.bottom: parent.bottom; anchors.bottomMargin: 4; text: t.unit; px: 12 }
    }
    Lb { x: 24; y: 96; width: parent.width - 48; elide: Text.ElideRight; text: t.sub; px: 10 }
    Spark {
        x: 24
        anchors { bottom: parent.bottom; bottomMargin: 20 }
        width: parent.width - 48
        cols: 48
        rows: 5
        values: t.values
        lit: t.hot ? Theme.red : Theme.fg
    }

    HoverHandler { id: hov; cursorShape: t.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { enabled: t.clickable; onTapped: t.clicked() }
}
