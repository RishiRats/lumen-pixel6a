import QtQuick
import QtQuick.Window
import QtWayland.Compositor
import QtWayland.Compositor.XdgShell

// Lumen Shell. The shell *is* the compositor: the status bar, the gesture
// strip and (later) every panel are items here, not layer-shell clients, and
// the lock screen is drawn by the compositor itself rather than by a client
// through ext-session-lock-v1.
WaylandCompositor {
    id: comp
    socketName: "lumen-0"

    // ---- theme ------------------------------------------------------------
    // Night / Rose / Day all come from the same tokens. A GSettings key
    // (org.lumenos.shell theme) replaces this in the settings milestone; for
    // now the environment picks it, and writing /tmp/lumen-theme switches it
    // live so all three can be checked against the handoff's screenshots.
    Component.onCompleted: {
        if (startTheme && Tokens.themeIds.indexOf(startTheme) >= 0)
            Tokens.theme = startTheme
        grabber.attach(win)
        imBridge.attach(comp)
        launcher.startSession(comp.socketName)
        powerManager.setScreenOn(true)   // never start on a dark panel
    }

    Timer {
        interval: 700; running: true; repeat: true
        onTriggered: {
            const wanted = themeWatch.read()
            if (wanted !== "" && wanted !== Tokens.theme
                && Tokens.themeIds.indexOf(wanted) >= 0)
                Tokens.theme = wanted
        }
    }

    WaylandOutput {
        sizeFollowsWindow: true
        scaleFactor: outputScale
        availableGeometry: Qt.rect(0, Tokens.statusbarH * outputScale,
                                   win.width * outputScale,
                                   (win.height - Tokens.statusbarH) * outputScale)

        window: Window {
            id: win
            width: 400; height: 889      // the handoff's frame; the device is 1080x2400 at scale 2.7
            visible: true
            title: "Lumen Shell"
            color: Tokens.c.base

            Wallpaper {
                anchors.fill: parent
                // A picture chosen in Settings replaces the dusk landscape;
                // GSettings wiring lands with the settings milestone.
                source: ""
            }

            Home {
                id: home
                anchors.fill: parent
                visible: !appLayer.hasApp
                clock: comp.clockText
                date: comp.dateText
                favorites: comp.favoriteApps
                letters: appModel.letters()
                onOpen: (appId) => comp.launch(appId)
            }

            AppLayer {
                id: appLayer
                // Between the status bar and the gesture strip: the strip is
                // how you leave the app, so it never sits on top of one.
                anchors { left: parent.left; right: parent.right
                          top: parent.top; bottom: parent.bottom
                          topMargin: Tokens.statusbarH
                          bottomMargin: Tokens.gestureH }
                apps: comp.openApps
                current: comp.currentApp
            }

            // ---- launcher ------------------------------------------------
            Item {
                id: launcherLayer
                anchors.fill: parent
                visible: comp.launcherProgress > 0.001

                Rectangle {   // home dims behind an open panel
                    anchors.fill: parent
                    color: Tokens.c.scrim
                    opacity: comp.launcherProgress
                    // Leave the gesture strip uncovered: it is how panels are
                    // swiped away and how recents is reached.
                    MouseArea {
                        anchors { left: parent.left; right: parent.right; top: parent.top
                                  bottom: parent.bottom; bottomMargin: Tokens.gestureH }
                        onClicked: comp.setLauncher(false)
                    }
                }

                Launcher {
                    id: launcherPanel
                    anchors.fill: parent
                    layer.enabled: comp.launcherProgress > 0 && comp.launcherProgress < 1
                    apps: comp.allApps
                    files: comp.recentFiles
                    transform: Translate {
                        // Follows the finger up from the bottom, then settles.
                        y: (1 - comp.launcherProgress) * launcherLayer.height * 0.9
                    }
                    onPick: (id) => { comp.setLauncher(false); comp.launch(id) }
                    onCloseRequested: comp.setLauncher(false)
                }
            }

            // ---- recents -------------------------------------------------
            Item {
                id: recentsLayer
                anchors.fill: parent
                visible: comp.recentsProgress > 0.001

                Rectangle {
                    anchors.fill: parent
                    color: Tokens.c.scrim
                    opacity: comp.recentsProgress
                    MouseArea {
                        anchors { left: parent.left; right: parent.right; top: parent.top
                                  bottom: parent.bottom; bottomMargin: Tokens.gestureH }
                        onClicked: comp.setRecents(false)
                    }
                }

                Recents {
                    anchors.fill: parent
                    layer.enabled: comp.recentsProgress > 0 && comp.recentsProgress < 1
                    apps: comp.openApps
                    current: comp.currentApp
                    transform: Translate {
                        y: (1 - comp.recentsProgress) * recentsLayer.height * 0.9
                    }
                    onActivate: (index) => { comp.currentApp = index; comp.setRecents(false) }
                    onCloseApp: (index) => comp.closeApp(index)
                    onHome: { comp.currentApp = -1; comp.setRecents(false) }
                }
            }

            // ---- control panel -------------------------------------------
            Item {
                id: controlsLayer
                anchors.fill: parent
                visible: comp.controlsProgress > 0.001

                Rectangle {
                    anchors.fill: parent
                    color: Tokens.c.scrim
                    opacity: comp.controlsProgress
                    MouseArea {
                        anchors { left: parent.left; right: parent.right; top: parent.top
                                  bottom: parent.bottom; bottomMargin: Tokens.gestureH }
                        onClicked: comp.setControls(false)
                    }
                }

                ControlPanel {
                    anchors.fill: parent
                    layer.enabled: comp.controlsProgress > 0 && comp.controlsProgress < 1
                    transform: Translate {
                        y: (1 - comp.controlsProgress) * controlsLayer.height * 0.9
                    }
                    onCloseRequested: comp.setControls(false)
                    onScreenshotRequested: {
                        comp.setControls(false)
                        // Let the panel get out of the picture first.
                        shotDelay.restart()
                    }
                    onLockRequested: { comp.setControls(false); comp.lock() }
                }
            }

            Timer {
                id: shotDelay
                interval: 260
                onTriggered: comp.takeScreenshot()
            }

            // ---- back, from either side edge -----------------------------
            Repeater {
                model: [ { side: "left" }, { side: "right" } ]
                MouseArea {
                    width: 16
                    height: parent.height - Tokens.statusbarH - Tokens.gestureH
                    y: Tokens.statusbarH
                    x: modelData.side === "left" ? 0 : parent.width - width
                    preventStealing: true
                    enabled: comp.currentApp >= 0 && comp.launcherProgress < 0.01
                             && comp.recentsProgress < 0.01
                    property real startX: 0
                    onPressed: (m) => startX = m.x
                    onReleased: (m) => {
                        if (Math.abs(m.x - startX) > 60)
                            comp.back()
                    }
                }
            }

            StatusBar {
                id: statusBar
                anchors { left: parent.left; right: parent.right; top: parent.top }
                clock: comp.clockText
                network: sysStatus.wifi ? (sysStatus.networkName || "wifi") : ""
                battery: sysStatus.battery
                charging: sysStatus.charging
                micInUse: false
            }

            GestureStrip {
                id: gestures
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                onSwipeHeld: (which) => {
                    // Swipe up the middle and rest: recents, not the launcher.
                    if (which === "launcher") {
                        comp.launcherProgress = 0
                        comp.setRecents(true)
                    }
                }
                onSwipeStarted: (which) => {
                    if (which === "launcher" || which === "controls")
                        comp.launcherDragging = true
                }
                onSwipeMoved: (which, progress) => {
                    if (which === "launcher")
                        comp.launcherProgress = progress
                    else if (which === "controls")
                        comp.controlsProgress = progress
                }
                onSwipeFinished: (which, progress) => {
                    comp.launcherDragging = false
                    if (which === "launcher")
                        comp.setLauncher(progress > 0.25)
                    else if (which === "controls")
                        comp.setControls(progress > 0.25)
                    // Notifications land in milestone 5.
                }
            }
        }
    }

    // Temporary: what frame rate do we actually get while something moves?
    // With LUMEN_FPS_TEST=1, keep one tiny item rotating so the render loop
    // has to draw every vsync: without it an idle second reads as "15 fps".
    Item {
        width: 8; height: 8; visible: fpsTest
        Rectangle { anchors.fill: parent; color: "#01000000" }
        RotationAnimation on rotation {
            running: fpsTest; loops: Animation.Infinite
            from: 0; to: 360; duration: 2000
        }
    }

    FrameAnimation {
        id: frameCounter
        running: fpsTest
        property int frames: 0
        onTriggered: frames++
    }
    Timer {
        interval: 1000; running: true; repeat: true
        property int last: 0
        onTriggered: {
            const fps = frameCounter.frames - last
            last = frameCounter.frames
            if (fps > 0)
                console.warn("lumen: fps", fps)
        }
    }

    // ---- clock and home data ----------------------------------------------
    property string clockText: Qt.formatTime(new Date(), "HH:mm")
    property string dateText: Qt.formatDate(new Date(), "ddd d MMM")

    // Favourites are a GSettings key in the settings milestone; until then
    // these are the apps worth having on a phone that exist on the image.
    readonly property var favoriteDefaults: ["firefox", "org.gnome.Settings",
                                             "org.gnome.TextEditor", "org.gnome.Console",
                                             "org.gnome.Calculator", "org.gnome.Weather"]
    readonly property var favoriteApps: {
        const out = []
        for (const id of favoriteDefaults) {
            const app = appModel.get(id)
            if (app && app.name)
                out.push({ id: id, name: app.name, icon: app.icon || "",
                           note: "", glyph: "" })
        }
        return out
    }

    // One window per app, like a phone. GTK reports app_id as the desktop id,
    // so a second tap on an app that is already open switches to it instead of
    // starting another copy.
    function indexOfApp(appId) {
        for (let i = 0; i < openAppsModel.count; ++i) {
            const entry = openAppsModel.get(i)
            const toplevel = entry && entry.surf ? entry.surf.toplevel : null
            if (!toplevel)
                continue
            const id = toplevel.appId || ""
            if (id === appId || id.toLowerCase() === appId.toLowerCase())
                return i
        }
        return -1
    }

    function launch(appId) {
        const running = indexOfApp(appId)
        if (running >= 0) {
            currentApp = running
            return
        }
        const app = appModel.get(appId)
        if (app && app.exec)
            launcher.launch(app.exec)
    }
    Timer {
        interval: 10000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: {
            comp.clockText = Qt.formatTime(new Date(), "HH:mm")
            comp.dateText = Qt.formatDate(new Date(), "ddd d MMM")
        }
    }

    // ---- launcher state ---------------------------------------------------
    property real launcherProgress: 0     // 0 closed, 1 open; follows the finger
    property bool launcherDragging: false
    readonly property var allApps: appModel.all()
    readonly property var recentFiles: []   // GtkRecentManager wiring comes with the Files tab

    function setLauncher(open) {
        launcherProgress = open ? 1 : 0
        if (open) {
            recentsProgress = 0
            setControls(false)
        }
    }

    // ---- recents ----------------------------------------------------------
    property real recentsProgress: 0

    function setRecents(open) {
        recentsProgress = open ? 1 : 0
    }

    // ---- control panel ----------------------------------------------------
    function takeScreenshot() {
        const path = grabber.grab()
        if (path)
            console.warn("lumen: screenshot", path)
    }

    property real controlsProgress: 0

    function setControls(open) {
        controlsProgress = open ? 1 : 0
        if (open) {
            launcherProgress = 0
            recentsProgress = 0
        }
        // Only poll the services while the panel is on screen.
        controls.setActive(open)
    }

    function closeApp(index) {
        const entry = openAppsModel.get(index)
        if (!entry || !entry.surf)
            return
        if (entry.surf.toplevel)
            entry.surf.toplevel.sendClose()

        // A polite close is a request, and some apps do not take it: GNOME
        // Settings keeps its window up, so the card never went away. Give it
        // three seconds, then end the process -- what the owner meant by
        // tapping close.
        pendingClose.push(entry.surf)
        closeWatch.restart()
    }

    property var pendingClose: []

    function indexOfSurface(surf) {
        for (let i = 0; i < openAppsModel.count; i++)
            if (openAppsModel.get(i).surf === surf)
                return i
        return -1
    }

    Timer {
        id: closeWatch
        interval: 3000
        onTriggered: {
            for (const surf of comp.pendingClose) {
                if (comp.indexOfSurface(surf) >= 0 && surf.client) {
                    console.warn("lumen: close ignored, ending pid", surf.client.processId)
                    surf.client.kill(15)
                }
            }
            comp.pendingClose = []
        }
    }

    // Alt+Left is what GTK and browsers take as "back".
    function back() {
        const seat = comp.defaultSeat
        seat.sendKeyEvent(Qt.Key_Alt, true)
        seat.sendKeyEvent(Qt.Key_Left, true)
        seat.sendKeyEvent(Qt.Key_Left, false)
        seat.sendKeyEvent(Qt.Key_Alt, false)
    }

    Behavior on recentsProgress {
        NumberAnimation {
            duration: 140
            easing { type: Easing.Bezier; bezierCurve: [0.2, 0.9, 0.3, 1.15, 1, 1] }
        }
    }

    Behavior on launcherProgress {
        enabled: !comp.launcherDragging
        NumberAnimation {
            duration: 140
            // The handoff's settle: a small overshoot.
            easing { type: Easing.Bezier; bezierCurve: [0.2, 0.9, 0.3, 1.15, 1, 1] }
        }
    }

    // ---- open apps --------------------------------------------------------
    ListModel { id: openAppsModel }
    readonly property ListModel openApps: openAppsModel
    property int currentApp: -1

    XdgShell {
        onToplevelCreated: (toplevel, xdgSurface) => {
            roleFix.watch(xdgSurface)
            toplevel.sendMaximized(Qt.size(win.width, win.height - Tokens.statusbarH))
            openAppsModel.append({ surf: xdgSurface })
            comp.currentApp = openAppsModel.count - 1
            comp.defaultSeat.keyboardFocus = xdgSurface.surface
        }
        onPopupCreated: (popup, xdgSurface) => roleFix.watch(xdgSurface)
    }
}
