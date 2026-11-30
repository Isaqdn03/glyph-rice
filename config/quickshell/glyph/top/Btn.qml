import QtQuick
import qs
import qs.components

// a pill button: s2 at rest, the white pill when primary, red only while armed (the next click ends something)
Rectangle {
    id: b

    property string text
    property string icon
    property bool primary: false
    property bool armed: false
    property bool usable: true
    signal clicked

    readonly property color ink: armed ? Theme.on(Theme.red) : primary ? Theme.ink : usable ? Theme.fg : Theme.mute

    implicitWidth: row.width + 36
    height: 44
    radius: Theme.corner(22)
    color: armed ? Theme.red : primary ? Theme.fg : hov.hovered && usable ? Theme.s3 : Theme.s2
    Behavior on color { ColorAnimation { duration: 160 } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8
        Icon { visible: b.icon !== ""; anchors.verticalCenter: parent.verticalCenter; text: b.icon; color: b.ink; font.pixelSize: 15 }
        Lb { anchors.verticalCenter: parent.verticalCenter; text: b.text; color: b.ink; px: 10 }
    }

    HoverHandler { id: hov; cursorShape: b.usable ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { enabled: b.usable; onTapped: b.clicked() }
}
