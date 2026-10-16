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
                anchors { left: parent.left; right: parent.right
                          top: parent.top; bottom: parent.bottom
                          topMargin: Tokens.statusbarH }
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
                    MouseArea { anchors.fill: parent; onClicked: comp.setLauncher(false) }
                }

                Launcher {
                    id: launcherPanel
                    anchors.fill: parent
                    apps: comp.allApps
                    files: comp.recentFiles
                    opacity: Math.min(1, comp.launcherProgress * 1.4)
                    transform: Translate {
                        // Follows the finger up from the bottom, then settles.
                        y: (1 - comp.launcherProgress) * launcherLayer.height * 0.9
                    }
                    onPick: (id) => { comp.setLauncher(false); comp.launch(id) }
                    onCloseRequested: comp.setLauncher(false)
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
                onSwipeStarted: (which) => {
                    if (which === "launcher")
                        comp.launcherDragging = true
                }
                onSwipeMoved: (which, progress) => {
                    if (which === "launcher")
                        comp.launcherProgress = progress
                }
                onSwipeFinished: (which, progress) => {
                    comp.launcherDragging = false
                    if (which === "launcher")
                        comp.setLauncher(progress > 0.25)
                    // The control panel and notifications land in milestones
                    // 4 and 5.
                }
            }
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

    function launch(appId) {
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
    }

    Behavior on launcherProgress {
        enabled: !comp.launcherDragging
        NumberAnimation {
            duration: 220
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
