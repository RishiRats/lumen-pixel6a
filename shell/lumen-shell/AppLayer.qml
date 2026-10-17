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
                                   && !apps.get(current).hidden

    // Clients are told sizes in *their* logical units, which are not ours.
    // The shell's QML runs at QT_SCALE_FACTOR (2.7 here) while the output
    // advertises an integer scale of 2 to clients, and a client's buffer
    // pixels land 1:1 on the panel. So a client needs width*2.7/2 of its own
    // units to cover the screen: ask for our 400 and Firefox fills 800px of
    // 1080 (it clamps to its own 450 minimum and draws 900), leaving the
    // wallpaper showing down the side.
    // Clients are configured in the shell's own logical units. Sizing them in
    // *their* units (width * devicePixelRatio / outputScale) makes Firefox fill
    // the screen, but it breaks input everywhere else: the client lays out in
    // 540 units while this item stays 400, and Qt delivers touches in item
    // coordinates, so taps land in the wrong place and keys never activate
    // (measured: GNOME Calculator took no digits at all). Correct input beats a
    // full-bleed Firefox until the item can carry the surface's size and be
    // scaled into our layout. See DECISIONS 038.
    readonly property real clientScale: 1
    readonly property size clientSize: Qt.size(Math.round(width * clientScale),
                                               Math.round(height * clientScale))

    signal closed()

    Repeater {
        model: root.apps
        delegate: ShellSurfaceItem {
            id: surfaceItem
            shellSurface: model.surf
            anchors.fill: parent
            visible: index === root.current && !model.hidden

            inputEventsEnabled: true
            touchEventsEnabled: !pointerQuirk
            focusOnClick: true
            autoCreatePopupItems: true
            focus: index === root.current

            // Clients that receive touch and ignore it are driven with pointer
            // events instead (DECISIONS 035).
            readonly property string appId: (model.surf && model.surf.toplevel)
                                            ? model.surf.toplevel.appId : ""
            // Firefox is driven with pointer events because it ignores
            // wl_touch (DECISIONS 035). GTK apps keep touch, and that is a
            // trade, not a preference: driving them with the pointer does
            // clear the blue "droplets" (GTK's touch text handles, which pile
            // up at the caret and never clear -- measured), but GTK then stops
            // asking for an input method at all, so the keyboard never comes
            // up by itself. A keyboard that appears beats a caret that looks
            // tidy. See docs/debug-log.md.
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
                        target.sendMaximized(root.clientSize)
                }
            }
            Component.onCompleted: {
                if (model.surf && model.surf.toplevel)
                    model.surf.toplevel.sendMaximized(root.clientSize)
                const wl = model.surf ? model.surf.surface : null
                if (wl && wl.childAdded)
                    wl.childAdded.connect(function (child) {
                        console.warn("lumen: subsurface added to", surfaceItem.appId,
                                     "size", child.destinationSize
                                             ? (child.destinationSize.width + "x"
                                                + child.destinationSize.height) : "?")
                    })
            }

            // One configure at map time is not enough for everything: Firefox
            // is still starting then and keeps its own remembered window size,
            // which left it 900px wide on a 1080px screen with the wallpaper
            // showing around it. Keep asking until the surface is our size.
            Timer {
                running: true
                interval: 700
                repeat: true
                property int tries: 0
                onTriggered: {
                    const tl = (model.surf && model.surf.toplevel) ? model.surf.toplevel : null
                    if (!tl || root.width <= 0) { running = false; return }
                    const want = root.clientSize
                    // model.surf is the xdg surface; the wl_surface under it
                    // is what carries the committed size.
                    const wl = model.surf.surface
                    const have = wl ? wl.destinationSize : null
                    if (have && Math.abs(have.width - want.width) < 2
                             && Math.abs(have.height - want.height) < 2) {
                        running = false
                        return
                    }
                    tl.sendMaximized(want)
                    if (++tries >= 10) {
                        running = false
                        console.warn("lumen: app kept its own size:", surfaceItem.appId,
                                     "wanted", want.width + "x" + want.height,
                                     "has", have ? (have.width + "x" + have.height) : "?")
                    }
                }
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
