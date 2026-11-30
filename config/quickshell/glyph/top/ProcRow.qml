import QtQuick
import Quickshell
import qs
import qs.components

// one line of the list: an app (group) or, indented under an open one, one of its processes. Picked = the white pill
// (as btop's selected row); numbers near zero fade to mute so the busy ones stand out
Item {
    id: r

    required property string kind   // "g" app, "m" process inside it
    required property int gid
    required property int pid
    required property string name
    required property string sub
    required property string cls
    required property real cpu
    required property real mem
    required property real gpu
    required property int n
    required property bool paused
    required property bool open

    property bool picked: false
    property bool showGpu: true
    signal pick
    signal toggle
    signal activate

    readonly property bool member: kind === "m"
    readonly property color ink: picked ? Theme.ink : Theme.fg
    readonly property color dim: picked ? Theme.ink : Theme.grey
    readonly property string iconSrc: cls ? Quickshell.iconPath(DesktopEntries.heuristicLookup(cls)?.icon ?? cls, true) : ""

    function mb(b) { return b <= 0 ? "—" : b < 1073741824 ? `${Math.round(b / 1048576)} M` : `${(b / 1073741824).toFixed(1)} G`; }

    height: member ? 40 : 56

    Rectangle {
        anchors.fill: parent
        radius: Theme.corner(height / 2)
        color: r.picked ? Theme.fg : hov.hovered ? Theme.s1 : "transparent"
    }

    // chevron: only an app with more than one process opens
    Icon {
        visible: !r.member && r.n > 1
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        text: r.open ? "\u{F0140}" : "\u{F0142}"
        color: r.dim
        font.pixelSize: 18
        TapHandler { onTapped: r.toggle() }
    }

    // an app with a window gets its icon, the rest a small dot
    Item {
        id: mark
        x: r.member ? 62 : 44
        width: r.member ? 16 : 28
        height: width
        anchors.verticalCenter: parent.verticalCenter
        Image {
            visible: !r.member && r.iconSrc !== ""
            anchors.fill: parent
            source: visible ? r.iconSrc : ""
            sourceSize: Qt.size(56, 56)
            smooth: true
            asynchronous: true
        }
        Rectangle {
            visible: r.member || r.iconSrc === ""
            anchors.centerIn: parent
            width: r.member ? 5 : 8
            height: width
            radius: width / 2
            color: r.paused ? (r.picked ? Theme.ink : Theme.mute) : r.picked ? Theme.ink : r.member ? Theme.s3 : Theme.grey
        }
    }

    Column {
        anchors { left: mark.right; leftMargin: 16; right: cols.left; rightMargin: 24; verticalCenter: parent.verticalCenter }
        spacing: 3
        Row {
            width: parent.width
            spacing: 10
            Text {
                id: nm
                width: Math.min(implicitWidth, parent.width - meta.width - (r.member ? 160 : 10))
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: r.name
                font { family: r.member ? Theme.mono : Theme.ui; pixelSize: r.member ? 13 : 16 }
                color: r.ink
            }
            Lb {
                id: meta
                anchors.baseline: nm.baseline
                text: [r.n > 1 && !r.member ? `${r.n}` : "", r.paused ? "paused" : ""].filter(s => s).join("  ·  ")
                color: r.dim
                px: 10
            }
            Text {
                visible: r.member
                anchors.baseline: nm.baseline
                width: Math.max(0, parent.width - nm.width - meta.width - 20)
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: r.sub
                font { family: Theme.mono; pixelSize: 11 }
                color: r.picked ? Theme.ink : Theme.mute
            }
        }
        Text {
            visible: !r.member && r.sub !== ""
            width: parent.width
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: r.sub
            font { family: Theme.mono; pixelSize: 11 }
            color: r.picked ? Theme.ink : Theme.mute
        }
    }

    // numbers, right-aligned to the column heads in Top.qml (widths there)
    Row {
        id: cols
        anchors { right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter }
        Num_ { w: 96; v: r.cpu < 0.05 ? "0" : r.cpu < 10 ? r.cpu.toFixed(1) : Math.round(r.cpu).toString(); live: r.cpu >= 0.05; suffix: "%" }
        Num_ { w: 112; v: r.mb(r.mem); live: r.mem >= 104857600 }
        Num_ { visible: r.showGpu; w: 112; v: r.mb(r.gpu); live: r.gpu > 0 }
        Num_ { w: 96; v: r.gid === -2 && !r.member ? "" : `${r.pid}`; live: false }
    }

    component Num_: Text {
        property real w
        property string v
        property bool live
        property string suffix: ""
        width: w
        horizontalAlignment: Text.AlignRight
        textFormat: Text.PlainText
        text: v === "—" || v === "" ? v : v + suffix
        font { family: Theme.mono; pixelSize: r.member ? 12 : 13 }
        color: r.picked ? Theme.ink : live ? Theme.fg : Theme.mute
    }

    HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: r.pick(); onDoubleTapped: r.activate() }
}
