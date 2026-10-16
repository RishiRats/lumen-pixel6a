import QtQuick
import QtWayland.Compositor

// Apps are ordinary fullscreen toplevels above home, below the status bar.
// One app at a time, as the brand book says.
// NB: the root id is NOT "layer". Every Item has a built-in `layer` grouped
// property, so inside a delegate `root.current` silently resolves to that and
// comes back undefined -- which left every app invisible while the client was
// happily rendering (hasContent=true, size 482x738).
Item {
    id: root

    property ListModel apps
    property int current: -1

    readonly property bool hasApp: current >= 0 && current < apps.count

    signal closed()

    Repeater {
        model: root.apps
        delegate: ShellSurfaceItem {
            id: surfaceItem
            shellSurface: model.surf
            anchors.fill: parent
            visible: index === root.current

            inputEventsEnabled: true
            touchEventsEnabled: !pointerQuirk
            focusOnClick: true
            autoCreatePopupItems: true
            focus: index === root.current

            // Clients that receive touch and ignore it are driven with pointer
            // events instead (DECISIONS 035).
            readonly property string appId: (model.surf && model.surf.toplevel)
                                            ? model.surf.toplevel.appId : ""
            readonly property bool pointerQuirk:
                ["firefox", "Navigator", "org.mozilla.firefox"].indexOf(appId) >= 0

            onSurfaceDestroyed: root.apps.remove(index)

            // A phone shows one app, full screen. GTK sends unset_maximized at
            // startup and would otherwise keep its own window size, leaving the
            // wallpaper showing around the app.
            Connections {
                target: (model.surf && model.surf.toplevel) ? model.surf.toplevel : null
                function onMaximizedChanged() {
                    if (!target.maximized)
                        target.sendMaximized(Qt.size(root.width, root.height))
                }
            }
            Component.onCompleted: {
                if (model.surf && model.surf.toplevel)
                    model.surf.toplevel.sendMaximized(Qt.size(root.width, root.height))
            }



            MouseArea {
                anchors.fill: parent
                enabled: surfaceItem.pointerQuirk
                visible: enabled
                preventStealing: true
                property real startY: 0
                property real lastY: 0
                property bool scrolling: false
                onPressed: (m) => { startY = m.y; lastY = m.y; scrolling = false }
                onPositionChanged: (m) => {
                    if (!scrolling && Math.abs(m.y - startY) > 10)
                        scrolling = true
                    if (scrolling) {
                        pointerFromTouch.scroll(surfaceItem, Qt.point(m.x, m.y), m.y - lastY)
                        lastY = m.y
                    }
                }
                onReleased: (m) => {
                    if (!scrolling)
                        pointerFromTouch.tap(surfaceItem, Qt.point(m.x, m.y))
                }
            }
        }
    }
}
