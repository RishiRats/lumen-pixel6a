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
    // Night / Rose / Day all come from the same tokens. Appearance owns which
    // one it is -- it remembers the choice across boots and still picks up a
    // theme id written into /tmp/lumen-theme, so the nested laptop session can
    // flip through all three against the handoff's screenshots.
    Binding {
        target: Tokens
        property: "theme"
        value: appearance.theme
    }

    Component.onCompleted: {
        grabber.attach(win)
        imBridge.attach(comp)
        launcher.startSession(comp.socketName)
        powerManager.setScreenOn(true)   // never start on a dark panel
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
                // A picture chosen in Settings' Appearance panel replaces the
                // dusk landscape: it writes GNOME's own background keys, and
                // those are what we read, so the wallpaper picker is Settings
                // and the shell needs none of its own. GNOME keeps a light and
                // a dark picture; Day takes the light one, Night and Rose the
                // dark one, and either falls back to the other.
                source: Tokens.theme === "light"
                        ? (appearance.wallpaper || appearance.wallpaperDark)
                        : (appearance.wallpaperDark || appearance.wallpaper)
            }

            Home {
                id: home
                anchors.fill: parent
                visible: !appLayer.hasApp
                // An item at opacity 0 is still hit-testable: without this the
                // lock screen's dim torch and camera buttons landed on the
                // favourites underneath and opened Console and Calculator.
                enabled: !comp.locked
                opacity: comp.locked ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Motion.unlock } }
                transform: Translate {
                    y: comp.locked ? Motion.unlockRise : 0
                    Behavior on y {
                        NumberAnimation { duration: Motion.unlock
                                          easing.type: Easing.OutCubic }
                    }
                }
                clock: comp.clockText
                date: comp.dateText
                favorites: comp.favoriteApps
                letters: appModel.letters()
                onOpen: (appId) => comp.launch(appId)
                // Double tap an empty part of home: screen off, same as the
                // power key. The matching double tap to wake is read by
                // PowerManager, which sees touches the lock screen never gets.
                onSleepRequested: comp.sleep()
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
                enabled: !comp.locked
                visible: !comp.locked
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

    // ---- notifications -------------------------------------------
            Item {
                id: notifyLayer
                anchors.fill: parent
                visible: comp.notifyProgress > 0.001

                Rectangle {
                    anchors.fill: parent
                    color: Tokens.c.scrim
                    opacity: comp.notifyProgress
                    MouseArea {
                        anchors { left: parent.left; right: parent.right; top: parent.top
                                  bottom: parent.bottom; bottomMargin: Tokens.gestureH }
                        onClicked: comp.setNotifications(false)
                    }
                }

                NotificationPanel {
                    anchors.fill: parent
                    layer.enabled: comp.notifyProgress > 0 && comp.notifyProgress < 1
                    items: comp.notifyModel
                    dnd: comp.doNotDisturb
                    now: comp.nowMs
                    transform: Translate {
                        y: (1 - comp.notifyProgress) * notifyLayer.height * 0.9
                    }
                    onDismiss: (index) => comp.dismissNotification(index)
                    onClearAll: comp.clearNotifications()
                    onAction: (index, key) => comp.invokeNotificationAction(index, key)
                    onDndToggled: (on) => comp.doNotDisturb = on
                }
            }

            // "Opening X..." while an app is on its way, so a slow start does
            // not look like a tap that missed.
            Rectangle {
                visible: comp.startingName !== "" && !appLayer.hasApp
                anchors { horizontalCenter: parent.horizontalCenter
                          bottom: parent.bottom
                          bottomMargin: Tokens.gestureH + Tokens.space4 }
                width: openingText.implicitWidth + Tokens.space6 * 2
                height: Tokens.touchMin
                radius: Tokens.radiusPill
                color: Tokens.c.panel
                border { width: Tokens.strokeHair; color: Tokens.c.border }

                Text {
                    id: openingText
                    anchors.centerIn: parent
                    text: "Opening " + comp.startingName + "..."
                    color: Tokens.c.ink
                    font { family: Tokens.fontFamily; pixelSize: Tokens.type.label.size }
                }
            }

            // ---- lock ----------------------------------------------------
            // Above every other layer: while this is up, no app surface is
            // drawn and no input reaches one.
            LockScreen {
                id: lockScreen
                anchors.fill: parent
                // Unlocking fades the lock out while home rises into place.
                visible: opacity > 0.01
                opacity: comp.locked ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.unlock } }
                clock: comp.clockText
                date: comp.dateText
                counts: comp.lockCounts
                onUnlocked: comp.locked = false
            }

            // The keyboard: shown when a client focuses a text field, above
            // the apps but below the lock screen.
            Keyboard {
                id: keyboard
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                visible: imBridge.wantsInput && !comp.locked && !comp.keyboardSuppressed
                seat: comp.defaultSeat
                onDismissRequested: imBridge.dismiss()

            }

            // The power key held down: above everything, including the lock
            // screen -- turning a phone off should never need unlocking it.
            PowerMenu {
                anchors.fill: parent
                open: comp.powerMenu
                onDismissed: comp.powerMenu = false
                onLockRequested: {
                    comp.powerMenu = false
                    comp.sleep()
                }
                onRestartRequested: { comp.powerMenu = false; controls.restart() }
                onRestartShellRequested: { comp.powerMenu = false; controls.restartShell() }
                onPowerOffRequested: { comp.powerMenu = false; controls.powerOff() }
            }

            // Volume and brightness say what they did, then go away.
            Osd {
                id: osd
                anchors.fill: parent
            }

            Connections {
                target: powerManager

                // Short press: screen off and lock, or wake to the lock
                // screen. Without this the power key does nothing at all,
                // because PowerManager swallows it.
                function onPowerKeyPressed() {
                    if (powerManager.screenOn)
                        comp.sleep()
                    else
                        powerManager.setScreenOn(true)
                }

                // Two taps on a dark panel.
                function onWakeRequested() {
                    powerManager.setScreenOn(true)
                }

                function onPowerKeyHeld() {
                    if (!powerManager.screenOn)
                        return
                    comp.powerMenu = true
                }

                function onIdleTimeout() {
                    comp.sleep()
                }

                function onVolumeKeyPressed(delta) {
                    if (!controls.volumeAvailable) {
                        // Nothing answers on the audio side yet (DECISIONS
                        // 031), so say so rather than move a bar that means
                        // nothing.
                        osd.show("volume", "Volume", 0, true)
                        return
                    }
                    const next = Math.max(0, Math.min(100, controls.volume + delta * 5))
                    controls.setVolume(next)
                    osd.show("volume", "Volume", next, false)
                }

                function onBrightnessChanged() {
                    // Only when the slider that changed it is not on screen.
                    if (comp.controlsProgress > 0.1)
                        return
                    const min = powerManager.brightnessMin
                    const span = powerManager.brightnessMax - min
                    osd.show("sun", "Brightness",
                             Math.round((powerManager.brightness - min) / span * 100), false)
                }
            }

            // A banner sits above everything but the status bar.
            Banner {
                id: banner
                anchors { left: parent.left; right: parent.right; top: parent.top
                          bottom: parent.bottom }
                onOpened: { hide(); comp.setNotifications(true) }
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
                    enabled: comp.currentApp >= 0 && comp.recentsProgress < 0.01 && !comp.locked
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
                wifiStrength: sysStatus.wifiSignal
                // Cellular sits beside Wi-Fi, not instead of it, each with its
                // own glyph. It comes from Controls, which is where the ofono
                // probe lives; the first cut read it off sysStatus, which has
                // no such properties, so the slot was always empty. DECISIONS 060.
                cell: !controls.cellAvailable ? ""
                      : controls.cellStatus === "registered"
                        ? ((controls.cellOperator || "mobile")
                           + (comp.bearerName(controls.cellTech)
                              ? " " + comp.bearerName(controls.cellTech) : ""))
                        : "No service"
                cellStrength: controls.cellStatus === "registered" ? controls.cellStrength : 0
                battery: sysStatus.battery
                charging: sysStatus.charging
                micInUse: false
            }

            GestureStrip {
                id: gestures
                // Nothing the strip opens may be reachable from the lock
                // screen: the panels show notification text, Wi-Fi and
                // airplane switches, and a screenshot button.
                enabled: !comp.locked
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                onSwipeHeld: (which) => {
                    // Swipe up the middle and rest: recents.
                    if (which === "launcher")
                        comp.setRecents(true)
                }
                onSwipeStarted: (which) => {
                    comp.launcherDragging = true
                }
                onSwipeMoved: (which, progress) => {
                    if (which === "controls")
                        comp.controlsProgress = progress
                    else if (which === "notifications")
                        comp.notifyProgress = progress
                }
                onSwipeFinished: (which, progress) => {
                    comp.launcherDragging = false
                    // The middle third is the way home: there is no launcher,
                    // the rail is how apps are found (DECISIONS 041).
                    if (which === "launcher") {
                        if (progress > 0.25) {
                            comp.currentApp = -1
                            comp.setRecents(false)
                            home.closePeek()
                        }
                    } else if (which === "controls")
                        comp.setControls(progress > 0.25)
                    else if (which === "notifications")
                        comp.setNotifications(progress > 0.25)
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

    // Which app is in front, by app_id, or "" on home. The keyboard needs it,
    // and it is the obvious handle for anything else that is per-app.
    readonly property string currentAppId: {
        if (currentApp < 0 || currentApp >= openAppsModel.count)
            return ""
        const entry = openAppsModel.get(currentApp)
        const toplevel = entry && entry.surf ? entry.surf.toplevel : null
        return toplevel ? (toplevel.appId || "") : ""
    }

    // Apps that draw their own keypad. Calculator enables text-input on its
    // display -- you can type an expression into it -- so the shell's keyboard
    // came up and covered the buttons the owner was actually pressing. The
    // keyboard is suppressed for these, not for text fields in general.
    readonly property var noKeyboardApps: ["org.gnome.Calculator", "gnome-calculator"]
    readonly property bool keyboardSuppressed: {
        const id = currentAppId.toLowerCase()
        if (id === "")
            return false
        for (let i = 0; i < noKeyboardApps.length; ++i) {
            const muted = noKeyboardApps[i].toLowerCase()
            if (id === muted || id === muted + ".desktop")
                return true
        }
        return false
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

    // ofono names the bearer the way the standards do; a phone says what
    // generation it is. Anything unknown keeps ofono's own word rather than
    // being guessed at.
    function bearerName(tech) {
        switch (tech) {
        case "nr":   return "5G"
        case "lte":  return "4G"
        case "hspa": case "hsupa": case "hsdpa": case "umts": return "3G"
        case "gsm":  case "edge":  case "gprs": return "2G"
        case "":     case undefined: return ""
        default:     return tech.toUpperCase()
        }
    }

    // Screen off, locked: the power key, the idle timer, the power menu's Lock
    // and a double tap on home all mean exactly this, so they all call it.
    function sleep() {
        refreshLockCounts()
        locked = true
        lockScreen.reset()
        powerManager.setScreenOn(false)
    }

    // What has been started but has not put a window up yet. Calls takes ~20s
    // to appear on this hardware, and with nothing on screen to say so the
    // obvious thing to do is tap again -- which is how the owner ended up with
    // two of everything.
    property var starting: ({})
    property string startingName: ""

    function launch(appId) {
        const running = indexOfApp(appId)
        if (running >= 0) {
            // It may have been put away rather than closed; bring it back.
            openAppsModel.setProperty(running, "hidden", false)
            currentApp = running
            return
        }

        const since = starting[appId]
        if (since && Date.now() - since < 30000)
            return                      // already on its way

        const app = appModel.get(appId)
        if (!app || !app.exec)
            return

        starting[appId] = Date.now()
        startingName = app.name || appId
        startingClear.restart()
        launcher.launch(app.exec)
    }

    function noteWindow(appId) {
        if (!appId)
            return
        delete starting[appId]
        if (startingName !== "" && openAppsModel.count > 0)
            startingName = ""
    }

    Timer {   // a start that never produced a window should not block retrying
        id: startingClear
        interval: 30000
        onTriggered: { comp.starting = ({}); comp.startingName = "" }
    }
    Timer {
        interval: 10000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: {
            comp.clockText = Qt.formatTime(new Date(), "HH:mm")
            comp.dateText = Qt.formatDate(new Date(), "ddd d MMM")
        }
    }

    // Kept only to damp the panel animations while a finger is on the strip.
    property bool launcherDragging: false


    // ---- recents ----------------------------------------------------------
    property real recentsProgress: 0

    function setRecents(open) {
        if (open && locked)
            return
        if (open)
            sweepClosedWindows()
        recentsProgress = open ? 1 : 0
    }

    // ---- lock -------------------------------------------------------------
    property bool locked: false
    property bool powerMenu: false

    onLockedChanged: {
        if (!locked)
            return
        // Whatever was open goes away with the lock, so nothing of it is
        // left on screen or one tap away.
        controlsProgress = 0
        notifyProgress = 0
        recentsProgress = 0
        powerMenu = false
        banner.hide()
        home.closePeek()
    }
    property var lockCounts: []

    // Who has been in touch and how many times. Never what they said: the
    // lock screen gets counts only (docs/SECURITY.md).
    function refreshLockCounts() {
        lockCounts = notificationCounts()
    }

    function notificationCounts() {
        const byApp = {}
        for (let i = 0; i < notifyModelStore.count; i++) {
            const n = notifyModelStore.get(i)
            const key = n.appName || "system"
            if (!byApp[key])
                byApp[key] = { "appName": key, "count": 0, "critical": false }
            byApp[key].count++
            if (n.urgency === 2)
                byApp[key].critical = true
        }
        const out = []
        for (const key in byApp)
            out.push(byApp[key])
        return out
    }

    // ---- notifications ----------------------------------------------------
    ListModel { id: notifyModelStore }
    readonly property ListModel notifyModel: notifyModelStore
    property real notifyProgress: 0
    property bool doNotDisturb: false
    property double nowMs: Date.now()      // ticked so the card ages read right

    function setNotifications(open) {
        if (open && locked)
            return
        notifyProgress = open ? 1 : 0
        if (open) {
            nowMs = Date.now()
            recentsProgress = 0
            setControls(false)
        }
    }

    function indexOfNotification(id) {
        for (let i = 0; i < notifyModelStore.count; i++)
            if (notifyModelStore.get(i).nid === id)
                return i
        return -1
    }

    function dismissNotification(index) {
        const entry = notifyModelStore.get(index)
        if (!entry)
            return
        notifyModelStore.remove(index)
        refreshLockCounts()
        // reason 2: dismissed by the user.
        notifications.close(entry.nid, 2)
    }

    function clearNotifications() {
        while (notifyModelStore.count > 0) {
            const entry = notifyModelStore.get(0)
            notifyModelStore.remove(0)
            notifications.close(entry.nid, 2)
        }
    }

    function invokeNotificationAction(index, key) {
        const entry = notifyModelStore.get(index)
        if (!entry)
            return
        notifications.invokeAction(entry.nid, key)
        dismissNotification(index)
    }

    Connections {
        target: notifications

        function onReceived(id, appName, icon, summary, body, urgency, isTransient,
                            expireTimeout, actions) {
            // The spec's actions are a flat list: key, label, key, label...
            // "default" is what a tap on the body means, not a button.
            const buttons = []
            for (let i = 0; i + 1 < actions.length; i += 2) {
                if (actions[i] !== "default")
                    buttons.push({ "key": actions[i], "label": actions[i + 1] })
            }

            if (!isTransient) {
                const entry = {
                    "nid": id, "appName": appName || "system", "summary": summary,
                    "body": body, "urgency": urgency, "stamp": Date.now(),
                    // A ListModel turns a nested array of objects into
                    // something a Repeater cannot read back, so the buttons
                    // travel as text and are parsed in the delegate.
                    "actionsJson": JSON.stringify(buttons)
                }
                const existing = comp.indexOfNotification(id)
                if (existing >= 0)
                    notifyModelStore.set(existing, entry)
                else
                    notifyModelStore.append(entry)
            }

            // Do not disturb keeps the list but holds the banner back, and a
            // banner over the open panel would be silly.
            comp.refreshLockCounts()

            if (!comp.doNotDisturb && comp.notifyProgress < 0.5)
                banner.show(appName || "system", summary, body, urgency)
        }

        function onClosed(id, reason) {
            const index = comp.indexOfNotification(id)
            // reason 2 is the shell's own dismissal, already removed above.
            if (index >= 0 && reason !== 2)
                notifyModelStore.remove(index)
            comp.refreshLockCounts()
        }
    }

    Timer {   // keeps "14m" honest while the panel is open
        interval: 30000
        repeat: true
        running: comp.notifyProgress > 0.5
        triggeredOnStart: true
        onTriggered: comp.nowMs = Date.now()
    }

    // ---- control panel ----------------------------------------------------
    function takeScreenshot() {
        const path = grabber.grab()
        if (path)
            console.warn("lumen: screenshot", path)
    }

    property real controlsProgress: 0

    function setControls(open) {
        if (open && locked)
            return
        controlsProgress = open ? 1 : 0
        if (open) {
            recentsProgress = 0
            notifyProgress = 0
        }
        // Only poll the services while the panel is on screen.
        controls.setActive(open)
    }

    function closeApp(index) {
        const entry = openAppsModel.get(index)
        if (!entry || !entry.surf)
            return

        const uid = entry.uid
        const appId = entry.surf.toplevel ? (entry.surf.toplevel.appId || "") : ""
        if (entry.surf.toplevel)
            entry.surf.toplevel.sendClose()

        // Background services -- Calls, Software -- answer a close by throwing
        // away the xdg_toplevel while keeping the wl_surface alive, so nothing
        // is ever "destroyed" and the card used to sit there for ever. The
        // sweep below notices the dead role. The process is left alone on
        // purpose: Calls has to stay resident or the phone stops receiving
        // calls.
        closeWatch.pending = closeWatch.pending.concat([{ "uid": uid, "appId": appId,
                                                          "asked": Date.now() }])
        closeWatch.start()
    }

    // One card per app.
    //
    // A dialler opens a fresh xdg_toplevel for every call, and answers a close
    // by keeping its window (DECISIONS 040 -- Calls must stay resident or the
    // phone stops receiving calls). Appending each one meant Recents filled up
    // with a dead card per call that could not be swiped away; the owner hit
    // this after a few calls (DECISIONS 060).
    //
    // So when a window appears for an app that already has one, stop showing
    // the older window. The process is untouched and the surface is left alive,
    // exactly as closeApp does -- this only decides what Recents lists.
    function dropOtherWindowsOf(keepUid, appId) {
        if (!appId)
            return
        for (let i = openAppsModel.count - 1; i >= 0; i--) {
            const e = openAppsModel.get(i)
            if (!e || e.uid === keepUid || !e.surf || !e.surf.toplevel)
                continue
            if ((e.surf.toplevel.appId || "") !== appId)
                continue
            openAppsModel.remove(i)
            if (comp.currentApp >= i)
                comp.currentApp = Math.max(-1, comp.currentApp - 1)
        }
        if (comp.currentApp >= openAppsModel.count)
            comp.currentApp = openAppsModel.count - 1
    }

    function indexOfUid(uid) {
        for (let i = 0; i < openAppsModel.count; i++) {
            const entry = openAppsModel.get(i)
            if (entry && entry.uid === uid)
                return i
        }
        return -1
    }

    // A window whose toplevel role is gone is a closed window, whatever became
    // of its surface.
    function sweepClosedWindows() {
        for (let i = openAppsModel.count - 1; i >= 0; i--) {
            const entry = openAppsModel.get(i)
            if (entry && entry.surf && !entry.surf.toplevel) {
                openAppsModel.remove(i)
                if (currentApp === i)
                    currentApp = -1
                else if (currentApp > i)
                    currentApp--
            }
        }
    }

    function hideApp(index) {
        if (index < 0 || index >= openAppsModel.count)
            return
        openAppsModel.setProperty(index, "hidden", true)
        if (currentApp === index)
            currentApp = -1
    }

    Timer {
        id: closeWatch
        interval: 1200
        repeat: true
        running: false
        property var pending: []

        onTriggered: {
            comp.sweepClosedWindows()

            const still = []
            for (const item of pending) {
                const index = comp.indexOfUid(item.uid)
                if (index < 0)
                    continue                      // the window went: done
                if (Date.now() - item.asked > 2500) {
                    // It still has a live toplevel: it is refusing. Put the
                    // window away instead of ending the process; tapping the
                    // app again brings this very window back.
                    console.warn("lumen:", item.appId, "kept its window; putting it away")
                    comp.hideApp(index)
                    continue
                }
                still.push(item)
            }
            pending = still
            if (still.length === 0)
                stop()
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

    Behavior on notifyProgress {
        enabled: !comp.launcherDragging
        NumberAnimation {
            duration: Motion.panel
            easing { type: Easing.Bezier; bezierCurve: Motion.panelEasing }
        }
    }

    Behavior on recentsProgress {
        NumberAnimation {
            duration: Motion.panel
            easing { type: Easing.Bezier; bezierCurve: Motion.panelEasing }
        }
    }


    // ---- open apps --------------------------------------------------------
    ListModel { id: openAppsModel }
    property int uidCounter: 0
    readonly property ListModel openApps: openAppsModel
    property int currentApp: -1

    // Without these the compositor never advertises text-input, Qt never
    // creates the extension the bridge looks for, and the keyboard never knows
    // a field was focused. v3 is what GTK4 uses; v2 is there for older clients.
    TextInputManagerV3 {}
    TextInputManager {}

    XdgShell {
        onToplevelCreated: (toplevel, xdgSurface) => {
            roleFix.watch(xdgSurface)
            toplevel.sendMaximized(Qt.size(win.width, win.height - Tokens.statusbarH))
            const myUid = ++comp.uidCounter
            openAppsModel.append({ surf: xdgSurface, hidden: false, uid: myUid })
            comp.currentApp = openAppsModel.count - 1
            comp.noteWindow(toplevel.appId)
            // GTK sets app_id a moment after the toplevel exists, so dedupe both
            // now (for clients that set it up front) and when it arrives.
            comp.dropOtherWindowsOf(myUid, toplevel.appId)
            toplevel.appIdChanged.connect(function () {
                comp.noteWindow(toplevel.appId)
                comp.dropOtherWindowsOf(myUid, toplevel.appId)
            })
            comp.defaultSeat.keyboardFocus = xdgSurface.surface
        }
        onPopupCreated: (popup, xdgSurface) => {
            roleFix.watch(xdgSurface)
            console.warn("lumen: popup", popup.unconstrainedPosition.x,
                         popup.unconstrainedPosition.y,
                         "size", popup.windowGeometry.width + "x" + popup.windowGeometry.height)
            xdgSurface.surface.hasContentChanged.connect(function () {
                console.warn("lumen: popup content", xdgSurface.surface.hasContent)
            })
        }
    }
}
