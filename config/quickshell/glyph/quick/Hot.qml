import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs

// горячий край: курсор задержался у правого края — быстрые настройки выезжают (Quick.peek).
// LazyLoader: когда quickHover выключен, окно Quick уже открыто или на экране полноэкранное приложение — PanelWindow и его QSGRenderThread не создаются
Scope {
    id: root

    required property var screen
    signal triggered(var targetScreen)
    readonly property bool hovered: strip.item?.hot ?? false // local: Quick stays open while the cursor is on the strip, so it isn't suppressed then

    readonly property bool fullscreen: Hyprland.monitorFor(screen)?.activeWorkspace?.hasFullscreen ?? false
    readonly property bool want: Theme.state.quickHover && !fullscreen

    LazyLoader {
        id: strip
        active: root.want
        component: PanelWindow {
            readonly property bool hot: hov.hovered // local:
            screen: root.screen
            anchors { right: true; bottom: true }
            implicitWidth: 2
            implicitHeight: Math.round((root.screen?.height ?? 1080) * 0.8)
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay // local: above Quick's dim, which is on Top
            WlrLayershell.namespace: "glyph-hot"

            HoverHandler { id: hov; onHoveredChanged: hovered ? dwell.restart() : dwell.stop() }
            Timer { id: dwell; interval: 100; onTriggered: if (hov.hovered) root.triggered(root.screen) } // local: was 150
        }
    }
}
