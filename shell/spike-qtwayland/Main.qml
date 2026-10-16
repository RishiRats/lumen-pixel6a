import QtQuick
import QtQuick.Window
import QtWayland.Compositor
import QtWayland.Compositor.XdgShell
import QtQml.Models
import QtCore

WaylandCompositor {
    id: comp
    socketName: socketOverride || "lumen-0"

    ListModel { id: apps }              // one entry per open app window: { surf }
    ListModel { id: popups }            // menus, GTK's touch text handles: { surf, px, py }
    property string view: "start"      // "start" | "app" | "recents"
    property int current: -1           // index into apps of the app on screen
    property real pull: 0              // 0..1, how far the bottom gesture has dragged
    property bool tilesOut: false
    property color accent: "#0050ef"   // WP "cobalt"
    property int editIndex: -1
    property real launchedAt: 0        // set while a launch is pending; also for timing
    property string pendingApp: ""     // app we launched that has not drawn yet
    property bool splashVisible: false // WP-style splash while an app starts
    property string splashIcon: ""
    property bool skipTurn: false      // app replaces the splash without a second turnstile         // tile in edit mode (long-pressed), or -1

    // ---- status bar / notifications ---------------------------------------
    // The 6a's front camera is a hole punch in the middle of the top edge, so
    // the top `topInset` of the screen is the status bar's and nothing -- ours
    // or an app's -- is laid out under the camera.
    property int topInset: 28
    property int punchWidth: 64
    property bool panelOpen: false
    // Clients that receive touch and do nothing with it; driven with pointer
    // events instead (DECISIONS 035).
    readonly property var pointerOnlyApps: ["firefox", "Navigator", "org.mozilla.firefox"]
    property bool panelDragging: false
    property real panelDragY: 0
    // the notification currently shown as a banner, 0 for none
    property int toastId: 0
    property string toastSummary: ""
    property string toastBody: ""

    ListModel { id: notifModel }   // newest first; fed by the shell's own server

    // ---- lock screen / power key ------------------------------------------
    property bool locked: false

    property bool powerMenuOpen: false

    function powerAction(action) {
        powerMenuOpen = false
        if (action === "lock") {
            comp.locked = authenticator.available
            powerManager.setScreenOn(false)
        } else if (action === "reboot") {
            launcher.launch(["systemctl", "reboot"])
        } else if (action === "poweroff") {
            launcher.launch(["systemctl", "poweroff"])
        }
    }

    Connections {
        target: powerManager
        function onIdleTimeout() {
            // Blank and lock rather than just dimming: nothing else on the
            // image ever turns the panel off, and a lit screen flattened a
            // full battery overnight.
            comp.panelOpen = false
            comp.locked = authenticator.available
            powerManager.setScreenOn(false)
        }
        function onPowerKeyHeld() {
            if (powerManager.screenOn && !comp.locked)
                comp.powerMenuOpen = true
        }
        function onPowerKeyPressed() {
            if (comp.powerMenuOpen) { comp.powerMenuOpen = false; return }
            if (powerManager.screenOn) {
                // Lock only if we can actually check a password; see
                // Authenticator in shellservices.h.
                comp.locked = authenticator.available
                comp.panelOpen = false
                comp.toastId = 0
                powerManager.setScreenOn(false)
            } else {
                powerManager.setScreenOn(true)
            }
        }
    }

    Connections {
        target: notifier
        // NB: "transient" is a reserved word in QML's parser, hence isTransient.
        function onReceived(id, appName, icon, summary, body, urgency, isTransient, expireTimeout) {
            if (!isTransient) {
                for (var i = 0; i < notifModel.count; ++i) {   // Notify() can replace
                    if (notifModel.get(i).nid === id) { notifModel.remove(i); break }
                }
                notifModel.insert(0, { nid: id, appName: appName, icon: icon || "",
                                       summary: summary, body: body, urgency: urgency })
            }
            if (!comp.panelOpen) {
                comp.toastId = id
                comp.toastSummary = summary || appName
                comp.toastBody = body
                toastTimer.restart()
            }
        }
        function onClosed(id, reason) {
            for (var i = 0; i < notifModel.count; ++i)
                if (notifModel.get(i).nid === id) { notifModel.remove(i); break }
            if (comp.toastId === id) comp.toastId = 0
        }
    }
    Timer { id: toastTimer; interval: 5000; onTriggered: comp.toastId = 0 }

    function dismissNotification(id) { notifier.close(id, 2) }   // 2 = dismissed by the user
    function clearNotifications() {
        while (notifModel.count > 0)
            notifier.close(notifModel.get(0).nid, 2)
    }

    // ---- pinned tiles (persisted) -----------------------------------------

    readonly property var defaultPins: [
        { id: "org.gnome.clocks", size: "wide" },
        { id: "org.gnome.Calculator", size: "medium" },
        { id: "org.gnome.Weather", size: "medium" },
        { id: "org.gnome.TextEditor", size: "small" },
        { id: "org.gnome.Nautilus", size: "small" },
        { id: "org.gnome.Ptyxis", size: "small" },
        { id: "org.gnome.Settings", size: "small" },
        { id: "org.gnome.Software", size: "wide" },
    ]
    Settings { id: prefs; category: "start"; property string pinned: "" }
    // pins whose app is no longer installed are dropped
    property var pins: (prefs.pinned ? JSON.parse(prefs.pinned) : defaultPins)
                       .filter(p => appModel.get(p.id).appId !== undefined)

    function savePins(p) { prefs.pinned = JSON.stringify(p) }
    function pin(appId) {
        if (pins.some(p => p.id === appId)) return
        savePins(pins.concat([{ id: appId, size: "medium" }]))
    }
    function unpin(i) { editIndex = -1; savePins(pins.filter((_, j) => j !== i)) }
    function cycleSize(i) {
        const next = { medium: "small", small: "wide", wide: "medium" }
        savePins(pins.map((p, j) => j === i ? { id: p.id, size: next[p.size] } : p))
    }

    // WP-style packing on a 4-column grid: each tile takes the first free
    // spot (row-major) that fits it. Returns cells in tile units.
    function packTiles(list) {
        const used = []
        const free = (r, c) => !(used[r] && used[r][c])
        const out = []
        let rows = 0
        for (const p of list) {
            const w = p.size === "small" ? 1 : p.size === "medium" ? 2 : 4
            const h = p.size === "small" ? 1 : 2
            let placed = false
            for (let r = 0; !placed; ++r)
                for (let c = 0; c + w <= 4 && !placed; ++c) {
                    let ok = true
                    for (let dr = 0; dr < h && ok; ++dr)
                        for (let dc = 0; dc < w && ok; ++dc) ok = free(r + dr, c + dc)
                    if (!ok) continue
                    for (let dr = 0; dr < h; ++dr) {
                        used[r + dr] = used[r + dr] || []
                        for (let dc = 0; dc < w; ++dc) used[r + dr][c + dc] = true
                    }
                    out.push({ r: r, c: c, w: w, h: h })
                    rows = Math.max(rows, r + h)
                    placed = true
                }
        }
        return { list: out, rows: rows }
    }

    // ---- navigation -------------------------------------------------------

    function swingTiles(out) {
        if (tilesOut === out) return
        tilesOut = out
        for (let i = 0; i < tiles.children.length; ++i) {
            const t = tiles.children[i]
            if (t.swingOut) out ? t.swingOut() : t.swingIn()
        }
    }

    // window app_id → desktop id (they usually match; StartupWMClass covers the rest)
    //
    // Defensive on purpose: a row whose window is already gone used to throw
    // "Cannot read property 'toplevel' of null" here, and because launch()
    // calls this first, the exception aborted the launch before the splash --
    // tapping a tile did nothing at all, with no clue on screen.
    function indexOfApp(appId) {
        for (let i = apps.count - 1; i >= 0; --i) {
            const surf = apps.get(i).surf
            const toplevel = surf ? surf.toplevel : null
            if (!toplevel) {
                appClosed(i)   // stale row: the client went away without a signal
                continue
            }
            const winId = toplevel.appId
            const entry = winId ? appModel.get(winId) : null
            if (winId === appId || (entry && entry.appId === appId))
                return i
        }
        return -1
    }

    function launch(appId, exec) {
        editIndex = -1
        const running = indexOfApp(appId)   // one window per app, like Android
        if (running >= 0) { openApp(running); return }
        swingTiles(true)              // animate while the app starts, not before
        splashIcon = appModel.get(appId).icon ?? ""
        splashVisible = true          // instant feedback; GTK apps take ~0.5 s to draw
        launchedAt = Date.now()
        pendingApp = appId
        launcher.launch(exec)
        launchTimeout.restart()
    }

    function openApp(i) {
        launchTimeout.stop()
        pendingApp = ""
        current = i
        swingTiles(true)
        if (splashVisible) {          // app appears under the splash, which fades out
            skipTurn = true
            splashVisible = false
            Qt.callLater(() => comp.skipTurn = false)
        }
        view = "app"
        Qt.callLater(() => appRepeater.itemAt(comp.current)?.takeFocus())
    }

    function goHome() {
        splashVisible = false
        launchedAt = 0                // a pending app won't jump in front later
        view = "start"
        editIndex = -1
        pager.currentIndex = 0
        swingTiles(false)
    }

    function showRecents() {
        if (apps.count === 0) return
        view = "recents"
        cards.positionViewAtIndex(Math.max(current, 0), ListView.Center)
    }

    // Android "back". Linux apps have no back API, so send Alt+Left: GTK/libadwaita
    // navigation views, Kirigami page stacks and browsers all treat it as back.
    function back() {
        if (view === "recents") { current >= 0 ? openApp(current) : goHome(); return }
        if (view === "start") {
            if (editIndex >= 0) editIndex = -1
            else pager.currentIndex = 0
            return
        }
        const seat = comp.defaultSeat
        seat.sendKeyEvent(Qt.Key_Alt, true)
        seat.sendKeyEvent(Qt.Key_Left, true)
        seat.sendKeyEvent(Qt.Key_Left, false)
        seat.sendKeyEvent(Qt.Key_Alt, false)
    }

    function appClosed(i) {
        apps.remove(i)
        if (i === current) {
            current = -1
            if (view === "app") goHome()
        } else if (i < current) {
            current--
        }
        if (apps.count === 0 && view === "recents") goHome()
    }

    Timer {   // app never showed a window: don't leave the user on a black screen
        id: launchTimeout
        interval: 40000   // llvmpipe + the cairo renderer: a cold GTK app on
                          // the phone needs far longer than the laptop's 0.5 s
        onTriggered: if (comp.splashVisible) comp.goHome()
    }
    Timer {   // dev aid, see LUMEN_SPIKE_LAUNCH in main.cpp
        id: autoTimer
        property int next: 0
        interval: 2500; repeat: true
        onTriggered: {
            if (next >= autoLaunch.length) { stop(); return }
            const a = appModel.get(autoLaunch[next++])
            comp.goHome()
            if (a.appId) comp.launch(a.appId, a.exec)
        }
    }
    Timer {
        id: shotTimer
        interval: 3000
        onTriggered: win.contentItem.grabToImage(r => r.saveToFile(shotPath))
    }

    // ---- screen -----------------------------------------------------------

    WaylandOutput {
        // Advertise a scaled output. At scale 1 the panel is a 1080-wide
        // logical display, which libadwaita reads as a tablet and lays out
        // every app in its desktop form -- that is why Settings looked like
        // the desktop version while Phosh (which advertises scale 2) got the
        // mobile one. 1080/2 = 540 dp, under libadwaita's 600 dp breakpoint.
        // GTK only honours integer buffer scales, so this stays an integer and
        // clients still render at native resolution.
        scaleFactor: outputScale
        sizeFollowsWindow: true
        // Reserve the status bar properly: Qt answers a client's own
        // set_maximized with availableGeometry / scaleFactor, so without this
        // a client that asks to be maximized (Firefox does, at startup) is
        // told it has the whole output and its bottom 28 dp fall off the
        // screen. availableGeometry is in device pixels, hence outputScale.
        availableGeometry: Qt.rect(0, comp.topInset * outputScale,
                                   win.width * outputScale,
                                   (win.height - comp.topInset) * outputScale)
        window: Window {
            id: win
            width: 432; height: 960     // ~Pixel 6a aspect (1080x2400 / 2.5)
            visible: true
            title: "Lumen shell spike"
            color: "black"

            Rectangle { anchors.fill: parent; color: "black" }   // so screenshots aren't transparent

            ListView {   // start ⇄ app list, side by side like WP
                id: pager
                anchors.fill: parent
                anchors.topMargin: comp.topInset
                orientation: ListView.Horizontal
                snapMode: ListView.SnapOneItem
                highlightRangeMode: ListView.StrictlyEnforceRange
                boundsBehavior: Flickable.StopAtBounds
                highlightMoveDuration: 250
                interactive: comp.editIndex < 0
                model: ObjectModel {
                    Flickable {   // start screen
                        id: start
                        width: pager.width; height: pager.height
                        contentHeight: tiles.y + tiles.height + 120
                        boundsBehavior: Flickable.StopAtBounds

                        MouseArea { width: start.width; height: start.contentHeight; onClicked: comp.editIndex = -1 }

                        Text {
                            id: header
                            text: "start"
                            color: "white"
                            font { pixelSize: 44; weight: Font.Light }
                            x: 12; y: 16
                            opacity: comp.tilesOut ? 0 : 1
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }

                        Item {
                            id: tiles
                            x: 12; y: header.y + header.height + 16
                            width: start.width - 24
                            readonly property real gap: 8
                            readonly property real unit: (width - 3 * gap) / 4
                            readonly property var cells: comp.packTiles(comp.pins)
                            height: cells.rows * (unit + gap)

                            Repeater {
                                model: comp.pins
                                Tile {
                                    required property var modelData
                                    required property int index
                                    // The layout is recomputed when a tile is
                                    // added, removed or resized, and for one
                                    // pass the delegate's index can be past the
                                    // end of the new list: `cell` is undefined
                                    // and every binding below throws. That is
                                    // what filled the log with
                                    // "Value is undefined and could not be
                                    // converted to an object" and what made
                                    // unpinning a tile look like a crash.
                                    readonly property var cell: tiles.cells.list[index]
                                                                || { r: 0, c: 0, w: 1, h: 1 }
                                    readonly property bool placed: tiles.cells.list[index] !== undefined
                                    visible: placed
                                    appId: modelData.id
                                    size: modelData.size
                                    order: cell.r
                                    editing: comp.editIndex === index
                                    x: cell.c * (tiles.unit + tiles.gap)
                                    y: cell.r * (tiles.unit + tiles.gap)
                                    width: cell.w * tiles.unit + (cell.w - 1) * tiles.gap
                                    height: cell.h * tiles.unit + (cell.h - 1) * tiles.gap
                                    onActivated: comp.launch(info.appId, info.exec)
                                    onEditRequested: comp.editIndex = comp.editIndex === index ? -1 : index
                                    onUnpinRequested: comp.unpin(index)
                                    onResizeRequested: comp.cycleSize(index)
                                }
                            }
                        }

                        Rectangle {   // → app list
                            anchors { right: parent.right; rightMargin: 16 }
                            y: tiles.y + tiles.height + 24
                            width: 44; height: 44; radius: 22
                            color: "transparent"; border { color: "white"; width: 2 }
                            opacity: comp.tilesOut ? 0 : 1
                            Text { anchors.centerIn: parent; text: "→"; color: "white"; font.pixelSize: 22 }
                            MouseArea { anchors.fill: parent; onClicked: pager.currentIndex = 1 }
                        }
                    }

                    AppList {
                        id: appList
                        width: pager.width; height: pager.height
                        // turnstile the list out on launch, like the tiles
                        property real turn: comp.tilesOut ? 1 : 0
                        Behavior on turn { NumberAnimation { duration: 250; easing.type: Easing.InQuad } }
                        opacity: 1 - turn * 0.8
                        transform: Rotation {
                            origin.x: 0; origin.y: appList.height / 2
                            axis { x: 0; y: 1; z: 0 }
                            angle: appList.turn * -90
                        }
                        accent: comp.accent
                        onLaunchRequested: (appId, exec) => comp.launch(appId, exec)
                        onPinRequested: (appId) => { comp.pin(appId); pager.currentIndex = 0 }
                    }
                }
            }

            Item {   // app layer: the current app, below the status bar
                id: appView
                anchors.fill: parent
                anchors.topMargin: comp.topInset
                property real turn: comp.view === "app" ? 0 : 1
                Behavior on turn {
                    enabled: !comp.skipTurn
                    NumberAnimation { duration: 300; easing.type: Easing.OutQuad }
                }
                visible: turn < 1
                opacity: 1 - turn * 0.6
                // follow the finger during the bottom swipe
                scale: 1 - comp.pull * 0.5
                transform: Rotation {
                    origin.x: 0; origin.y: appView.height / 2
                    axis { x: 0; y: 1; z: 0 }
                    angle: appView.turn * 90
                }

                Repeater {
                    id: appRepeater
                    model: apps
                    ShellSurfaceItem {
                        id: appItem
                        shellSurface: model.surf
                        anchors.fill: parent
                        visible: index === comp.current

                        // Apps that ignore wl_touch (see PointerFromTouch in
                        // shellservices.h) are driven with pointer events
                        // instead: tap = click, drag = scroll wheel.
                        readonly property string appId: (model.surf && model.surf.toplevel)
                                                        ? model.surf.toplevel.appId : ""
                        readonly property bool pointerQuirk: comp.pointerOnlyApps.indexOf(appId) >= 0
                        // Be explicit: the app gets pointer, touch and keyboard.
                        inputEventsEnabled: true
                        touchEventsEnabled: !pointerQuirk
                        focusOnClick: true
                        autoCreatePopupItems: true
                        focus: index === comp.current
                        onSurfaceDestroyed: comp.appClosed(index)
                        // Apps that keep running in the background (GNOME Software,
                        // Weather...) only hide their window on close: the window role
                        // goes away but the surface lives on. Treat that as closed too.
                        onShellSurfaceChanged: if (!shellSurface) comp.appClosed(index)

                        // Don't show an app until it draws full screen. GTK's first
                        // frame is often its saved desktop size (it unmaximizes on
                        // startup), which flashed as a small window in the corner.
                        property bool revealed: false
                        readonly property bool fullSize: surface !== null && surface.hasContent
                            && surface.destinationSize.width >= win.width
                            && surface.destinationSize.height >= win.height - comp.topInset
                        onFullSizeChanged: {
                            console.warn("lumen: fullSize=" + fullSize
                                + " hasContent=" + (surface !== null && surface.hasContent)
                                + " size=" + (surface ? surface.destinationSize.width + "x"
                                                      + surface.destinationSize.height : "none"))
                            if (fullSize) reveal()
                        }
                        function reveal() {
                            if (revealed) return
                            revealed = true
                            revealFallback.stop()
                            if (comp.launchedAt) {
                                console.warn("lumen: " + (model.surf && model.surf.toplevel
                                                          ? model.surf.toplevel.appId : "?") + " visible "
                                            + (Date.now() - comp.launchedAt) + " ms after tap"
                                            + (fullSize ? "" : " (not full size)"))
                                comp.launchedAt = 0
                                comp.openApp(index)
                            } else if (comp.view === "app") {
                                comp.openApp(index)   // e.g. the app opened a second window
                            } else if (comp.view === "start" && comp.pendingApp !== "") {
                                // It drew after the splash timed out. The user is
                                // sitting on the start screen waiting for it, so
                                // show it instead of parking it in recents.
                                comp.pendingApp = ""
                                comp.openApp(index)
                            }   // else: user moved on; it waits in recents
                        }
                        MouseArea {   // the translation layer for quirked apps
                            anchors.fill: parent
                            enabled: appItem.pointerQuirk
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
                                    pointerFromTouch.scroll(appItem, Qt.point(m.x, m.y), m.y - lastY)
                                    lastY = m.y
                                }
                            }
                            onReleased: (m) => {
                                if (!scrolling)
                                    pointerFromTouch.tap(appItem, Qt.point(m.x, m.y))
                            }
                        }

                        Timer {   // for apps that can't fill the screen (fixed size)
                            id: revealFallback
                            interval: 700
                        }
                        Connections {
                            target: surface
                            function onHasContentChanged() { if (surface.hasContent) revealFallback.start() }
                        }
                        Component.onCompleted: revealFallback.triggered.connect(reveal)
                        // Phone rule: apps are always maximized. GTK sends
                        // unset_maximized on startup, which would undo ours.
                        Connections {
                            target: model.surf.toplevel
                            function onMaximizedChanged() {
                                if (!target.maximized)
                                    target.sendMaximized(Qt.size(win.width,
                                                                  win.height - comp.topInset))
                            }
                        }
                    }
                }
            }

            Rectangle {   // splash: app icon on the accent colour until the app draws
                id: splashView
                anchors.fill: parent
                color: comp.accent
                opacity: comp.splashVisible ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
                transform: Rotation {
                    id: splashTurn
                    origin.x: 0; origin.y: splashView.height / 2
                    axis { x: 0; y: 1; z: 0 }
                }
                SequentialAnimation {
                    id: splashIn
                    PropertyAction { target: splashTurn; property: "angle"; value: 80 }
                    PauseAnimation { duration: 120 }   // let the tiles start swinging away
                    NumberAnimation { target: splashTurn; property: "angle"; to: 0; duration: 260; easing.type: Easing.OutQuad }
                }
                Connections {
                    target: comp
                    function onSplashVisibleChanged() { if (comp.splashVisible) splashIn.restart() }
                }
                Image {
                    anchors.centerIn: parent
                    width: 96; height: 96
                    sourceSize: Qt.size(96, 96)
                    source: comp.splashIcon ? "image://icon/" + comp.splashIcon + "/white" : ""
                }
            }

            Item {   // recents: horizontal cards of open apps
                id: recents
                anchors.fill: parent
                opacity: comp.view === "recents" ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 180 } }

                Rectangle { anchors.fill: parent; color: "#111" }
                MouseArea { anchors.fill: parent; onClicked: comp.goHome() }   // tap empty space

                Text {
                    text: "recent"
                    color: "white"
                    font { pixelSize: 44; weight: Font.Light }
                    x: 12; y: 16
                }

                ListView {
                    id: cards
                    readonly property real cardScale: 0.62
                    readonly property real cardW: win.width * cardScale
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: win.height * cardScale + 40
                    orientation: ListView.Horizontal
                    spacing: 20
                    leftMargin: (width - cardW) / 2
                    rightMargin: leftMargin
                    snapMode: ListView.SnapToItem
                    model: apps

                    delegate: Item {
                        id: card
                        width: cards.cardW
                        height: cards.height

                        Text {
                            text: (model.surf && model.surf.toplevel) ? model.surf.toplevel.title : ""
                            color: "white"
                            font.pixelSize: 16
                            elide: Text.ElideRight
                            width: parent.width
                        }

                        Item {   // live, input-less second view of the app's surface
                            id: frame
                            y: 32
                            width: parent.width
                            height: win.height * cards.cardScale
                            clip: true
                            opacity: 1 - Math.min(1, Math.max(0, (32 - y) / 400))
                            Behavior on y { enabled: !closeDrag.drag.active; NumberAnimation { duration: 150 } }

                            WaylandQuickItem {
                                surface: model.surf ? model.surf.surface : null
                                inputEventsEnabled: false
                                transform: Scale { xScale: cards.cardScale; yScale: cards.cardScale }
                            }

                            MouseArea {   // tap = switch to it, flick up = close it
                                id: closeDrag
                                anchors.fill: parent
                                drag { target: frame; axis: Drag.YAxis; minimumY: -win.height; maximumY: 32 }
                                onClicked: comp.openApp(index)
                                onReleased: {
                                    if (frame.y < -120 && model.surf && model.surf.toplevel)
                                        model.surf.toplevel.sendClose()
                                    frame.y = 32
                                }
                            }
                        }
                    }
                }
            }

            // ---- gestures (on top of everything, like Android's gesture nav) ----

            Rectangle {   // gesture handle
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 6 }
                width: 110; height: 4; radius: 2
                color: "white"; opacity: 0.6
                visible: comp.view !== "recents"
            }

            // ---- status bar, notification banner, notification panel ----

            StatusBar {
                id: statusBar
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: comp.topInset
                z: 50
                punchWidth: comp.punchWidth
                accent: comp.accent
                battery: sysStatus.battery
                charging: sysStatus.charging
                wifi: sysStatus.wifi
                wifiSignal: sysStatus.wifiSignal
                bluetooth: sysStatus.bluetooth
                showHint: topEdge.pressed
                visible: notifPanel.y + notifPanel.height < 2
            }

            Rectangle {   // banner for a notification that just arrived
                id: toast
                anchors { left: parent.left; right: parent.right }
                height: comp.topInset + 46
                y: comp.toastId > 0 && !comp.panelOpen ? 0 : -height
                color: comp.accent
                z: 60
                Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutQuad } }

                Column {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                              leftMargin: 14; rightMargin: 14; bottomMargin: 8 }
                    spacing: 1
                    Text {
                        width: parent.width
                        color: "white"; elide: Text.ElideRight
                        font { pixelSize: 14; weight: Font.DemiBold }
                        text: comp.toastSummary
                    }
                    Text {
                        width: parent.width
                        color: "white"; opacity: 0.85; elide: Text.ElideRight
                        font.pixelSize: 12
                        text: comp.toastBody.replace(/<[^>]*>/g, "")
                        visible: text !== ""
                    }
                }
                MouseArea {   // tap the banner to see the whole list
                    anchors.fill: parent
                    onClicked: { comp.toastId = 0; comp.panelOpen = true }
                }
            }

            NotificationPanel {
                id: notifPanel
                anchors { left: parent.left; right: parent.right }
                height: parent.height
                z: 70
                accent: comp.accent
                topInset: comp.topInset
                punchWidth: comp.punchWidth
                battery: sysStatus.battery
                charging: sysStatus.charging
                brightness: powerManager.brightness
                onBrightnessRequested: (value) => powerManager.setBrightness(value)
                model: notifModel
                y: comp.panelDragging ? comp.panelDragY : (comp.panelOpen ? 0 : -height)
                Behavior on y {
                    enabled: !comp.panelDragging
                    NumberAnimation { duration: 260; easing.type: Easing.OutQuad }
                }
                onDismiss: (id) => comp.dismissNotification(id)
                onClearAll: comp.clearNotifications()
                onCloseRequested: comp.panelOpen = false
                radiosUp: sysStatus.radios
                onStartRadios: {
                    comp.panelOpen = false
                    notifier.post("Lumen", "Starting the radios",
                                  "Wi-Fi, Bluetooth and the camera HALs need the Android container.")
                    // Hand it to systemd rather than running it as a child of
                    // the compositor: the container then has its own cgroup and
                    // survives a shell restart, and its output goes to the
                    // journal instead of nowhere. The unit stays disabled at
                    // boot on purpose (DECISIONS 025).
                    launcher.launch(["systemctl", "start", "--no-block",
                                     "lumen-android.service"])
                }
                onOpenSettings: {
                    comp.panelOpen = false
                    comp.launch("org.gnome.Settings", appModel.get("org.gnome.Settings").exec)
                }
            }

            MouseArea {   // top edge: drag down for the notification panel
                id: topEdge
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: comp.topInset
                z: 75
                enabled: !comp.panelOpen
                preventStealing: true
                property real startY: 0
                onPressed: (m) => {
                    startY = m.y
                    comp.panelDragY = -notifPanel.height
                    comp.panelDragging = true
                    comp.toastId = 0
                }
                onPositionChanged: (m) => {
                    comp.panelDragY = Math.min(0, -notifPanel.height + Math.max(0, m.y - startY))
                }
                onReleased: (m) => {
                    comp.panelDragging = false
                    comp.panelOpen = (m.y - startY) > 10
                }
            }

            Keyboard {   // our own OSK; rises when a client focuses a text field
                id: keyboard
                anchors { left: parent.left; right: parent.right }
                height: implicitHeight
                y: active ? parent.height - height : parent.height
                z: 80
                seat: comp.defaultSeat
                accent: comp.accent
                // only over a running app: a dead client cannot send disable
                property bool active: imBridge.wantsInput && !comp.locked
                                      && comp.view === "app" && apps.count > 0
                Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }
                onActiveChanged: console.warn("lumen: keyboard " + (active ? "up" : "down"))
                onDismissRequested: imBridge.dismiss()
            }

            Item {   // power menu, on a long press of the power key
                id: powerMenu
                anchors.fill: parent
                z: 85
                visible: opacity > 0
                opacity: comp.powerMenuOpen ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150 } }

                Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.85 }
                MouseArea { anchors.fill: parent; onClicked: comp.powerMenuOpen = false }

                Column {
                    anchors.centerIn: parent
                    spacing: 10
                    Repeater {
                        model: [
                            { label: "Lock",      action: "lock" },
                            { label: "Restart",   action: "reboot" },
                            { label: "Power off", action: "poweroff" },
                            { label: "Cancel",    action: "cancel" }
                        ]
                        Rectangle {
                            width: 200; height: 54
                            color: tap.pressed ? comp.accent : "#161616"
                            border { color: "#2a2a2a"; width: 1 }
                            Text {
                                anchors.centerIn: parent
                                color: "white"
                                font { pixelSize: 17; weight: Font.Light }
                                text: modelData.label
                            }
                            MouseArea {
                                id: tap
                                anchors.fill: parent
                                onClicked: comp.powerAction(modelData.action)
                            }
                        }
                    }
                }
            }

            LockScreen {
                id: lockScreen
                anchors.fill: parent
                z: 90
                visible: comp.locked
                accent: comp.accent
                topInset: comp.topInset
                battery: sysStatus.battery
                charging: sysStatus.charging
                onUnlocked: { comp.locked = false; reset() }
                onVisibleChanged: if (visible) reset()
            }

            MouseArea {   // bottom edge: swipe up = home, swipe up and hold = recents
                id: bottomEdge
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 24
                // also live while the panel is open: it covers this strip, so
                // this is the gesture the user reaches for to put it away
                enabled: comp.view !== "recents" || comp.panelOpen
                preventStealing: true
                property real startY: 0
                property bool held: false

                onPressed: (m) => { startY = m.y; held = false }
                onPositionChanged: (m) => {
                    if (comp.panelOpen)
                        return
                    const dy = Math.max(0, startY - m.y)
                    comp.pull = Math.min(1, dy / win.height)
                    if (dy > 100 && !held) holdTimer.restart()   // fires once the finger rests
                }
                onReleased: {
                    holdTimer.stop()
                    if (comp.panelOpen) {   // put the notification panel away
                        comp.panelOpen = false
                        comp.pull = 0
                        return
                    }
                    const swiped = comp.pull > 0.08
                    comp.pull = 0
                    if (held) return                                // already in recents
                    if (!swiped) return
                    if (comp.view === "app") comp.goHome()
                    else comp.showRecents()                         // from start: open recents
                }
                Timer {
                    id: holdTimer
                    interval: 250
                    onTriggered: { bottomEdge.held = true; comp.pull = 0; comp.showRecents() }
                }
            }

            component BackEdge: MouseArea {
                id: edge
                property real startX: 0
                property real dist: 0
                width: 16
                preventStealing: true
                onPressed: (m) => { startX = m.x; dist = 0 }
                onPositionChanged: (m) => dist = Math.abs(m.x - startX)
                onReleased: { if (dist > 60) comp.back(); dist = 0 }

                Rectangle {   // back arrow bubble that follows the finger
                    width: 36; height: 36; radius: 18
                    color: "white"
                    opacity: Math.min(1, edge.dist / 60) * 0.9
                    visible: edge.pressed && edge.dist > 4
                    y: edge.mouseY - height / 2
                    x: edge.x < win.width / 2 ? Math.min(edge.dist, 60) - 20
                                              : edge.width - Math.min(edge.dist, 60) - 16
                    Text { anchors.centerIn: parent; text: "‹"; font.pixelSize: 28; color: "black" }
                }
            }
            BackEdge { anchors { left: parent.left; top: parent.top; bottom: bottomEdge.top } }
            BackEdge { anchors { right: parent.right; top: parent.top; bottom: bottomEdge.top } }
        }
    }

    Component.onCompleted: {
        // Qt keeps a client's text-input state but never asks for a keyboard,
        // so the bridge watches the focused surface and drives the input panel.
        imBridge.attach(comp)
        grabber.attach(win)   // dev aid: LUMEN_SPIKE_SHOT_WATCH, see shellservices.h
        launcher.startSession(comp.socketName)
        if (autoLaunch.length) autoTimer.start()
        pager.currentIndex = startPage
        if (shotPath) shotTimer.restart()   // start-screen shot
    }

    XdgShell {
        // A popup with no item is never configured, and the client is killed
        // with "Error 71 (Protocol error)" as soon as it commits -- which is
        // what happened on every tap in a text field, because GTK's touch text
        // handle (the blue droplet) is a popup. Menus died the same way.
        onPopupCreated: (popup, xdgSurface) => {
            // Qt never clears the wl_surface's role, so GTK's next popover on
            // the same surface would be refused and the client killed.
            roleFix.watch(xdgSurface)
        }

        onToplevelCreated: (toplevel, xdgSurface) => {
            roleFix.watch(xdgSurface)
            toplevel.sendMaximized(Qt.size(win.width, win.height - comp.topInset))
            apps.append({ surf: xdgSurface })   // shown once its delegate says it's ready
            if (shotPath) shotTimer.restart()
        }
    }
    XdgDecorationManagerV1 { preferredMode: XdgToplevel.ServerSideDecoration }

    // Without these the compositor only offers Qt's own private text-input
    // protocol, so a GTK client sees no zwp_text_input_manager_v3, never asks
    // for an input panel, and tapping a text field does nothing. v2 as well,
    // for clients that have not moved to v3.
    TextInputManagerV3 {}
    TextInputManager {}
}
