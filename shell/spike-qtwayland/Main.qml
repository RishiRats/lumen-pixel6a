import QtQuick
import QtQuick.Window
import QtWayland.Compositor
import QtWayland.Compositor.XdgShell

WaylandCompositor {
    id: comp
    socketName: "lumen-0"

    ListModel { id: apps }         // one entry per open app window
    property bool appShown: false

    function launch(cmd) {
        for (let i = 0; i < tiles.children.length; ++i)
            if (tiles.children[i].swingOut) tiles.children[i].swingOut()
        launchTimer.command = cmd
        launchTimer.restart()
    }
    function showStart() {
        appShown = false
        for (let i = 0; i < tiles.children.length; ++i)
            if (tiles.children[i].swingIn) tiles.children[i].swingIn()
    }

    Timer {   // start the app once the tiles have swung out
        id: launchTimer
        property var command: []
        interval: 400
        onTriggered: launcher.launch(comp.socketName, command)
    }

    Timer {
        id: shotTimer
        interval: 3000
        onTriggered: win.contentItem.grabToImage(r => r.saveToFile(shotPath))
    }

    WaylandOutput {
        sizeFollowsWindow: true
        window: Window {
            id: win
            width: 432; height: 960     // ~Pixel 6a aspect (1080x2400 / 2.5)
            visible: true
            title: "Lumen shell spike"
            color: "black"

            Rectangle { anchors.fill: parent; color: "black" }   // so screenshots aren't transparent

            Item {   // start screen
                id: start
                anchors { fill: parent; bottomMargin: navBar.height }
                visible: !comp.appShown || appView.turn > 0

                Text {
                    id: header
                    text: "start"
                    color: "white"
                    font { pixelSize: 44; weight: Font.Light }
                    x: 12; y: 16
                }

                Flow {
                    id: tiles
                    x: 12; y: header.y + header.height + 16
                    width: parent.width - 24
                    spacing: 8
                    readonly property int medium: (width - spacing) / 2

                    Tile {
                        id: clockTile
                        width: parent.width; height: tiles.medium; order: 0
                        label: "Clocks"; command: ["gnome-clocks"]
                        onActivated: comp.launch(command)
                        content: Text {   // a "live tile" fed by system data
                            id: clockText
                            color: "white"
                            font { pixelSize: 64; weight: Font.Light }
                            anchors { left: parent.left; top: parent.top; margins: 12 }
                            Timer {
                                interval: 1000; running: true; repeat: true; triggeredOnStart: true
                                onTriggered: clockText.text = Qt.formatTime(new Date(), "hh:mm")
                            }
                        }
                    }
                    Tile { width: tiles.medium; height: width; order: 1; label: "Calculator"; command: ["gnome-calculator"]; onActivated: comp.launch(command) }
                    Tile { width: tiles.medium; height: width; order: 2; label: "Text Editor"; command: ["gnome-text-editor"]; onActivated: comp.launch(command) }
                    Tile { width: tiles.medium; height: width; order: 3; label: "Weather"; command: ["gnome-weather"]; onActivated: comp.launch(command) }
                    Tile { width: tiles.medium; height: width; order: 4; label: "Files"; command: ["nautilus", "--new-window"]; onActivated: comp.launch(command) }
                    Tile { width: parent.width; height: tiles.medium; order: 5; label: "Terminal"; command: ["ptyxis", "--standalone"]; onActivated: comp.launch(command) }
                }
            }

            Item {   // app layer: shows the most recent window, full screen
                id: appView
                anchors { fill: parent; bottomMargin: navBar.height }
                property real turn: comp.appShown ? 0 : 1
                Behavior on turn { NumberAnimation { duration: 300; easing.type: Easing.OutQuad } }
                visible: turn < 1
                opacity: 1 - turn * 0.6
                transform: Rotation {
                    origin.x: 0; origin.y: appView.height / 2
                    axis { x: 0; y: 1; z: 0 }
                    angle: appView.turn * 90
                }

                Repeater {
                    model: apps
                    ShellSurfaceItem {
                        shellSurface: model.surf
                        anchors.fill: parent
                        visible: index === apps.count - 1
                        // Phone rule: apps are always maximized. GTK sends
                        // unset_maximized on startup, which would undo ours.
                        Connections {
                            target: model.surf.toplevel
                            function onMaximizedChanged() {
                                if (!target.maximized)
                                    target.sendMaximized(Qt.size(appView.width, appView.height))
                            }
                        }
                        onSurfaceDestroyed: {
                            apps.remove(index)
                            if (apps.count === 0) comp.showStart()
                        }
                    }
                }
            }

            Rectangle {   // navigation bar: back / start
                id: navBar
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 48
                color: "black"
                Row {
                    anchors.centerIn: parent
                    spacing: 96
                    Text {
                        text: "←"; color: "white"; font.pixelSize: 26
                        MouseArea {   // back = close the current app
                            anchors.fill: parent; anchors.margins: -16
                            onClicked: if (comp.appShown && apps.count > 0)
                                apps.get(apps.count - 1).surf.toplevel.sendClose()
                        }
                    }
                    Rectangle {
                        width: 22; height: 22; radius: 11
                        color: "transparent"; border { color: "white"; width: 2 }
                        MouseArea { anchors.fill: parent; anchors.margins: -16; onClicked: comp.showStart() }
                    }
                }
            }
        }
    }

    Component.onCompleted: if (shotPath) shotTimer.restart()   // start-screen shot

    XdgShell {
        onToplevelCreated: (toplevel, xdgSurface) => {
            toplevel.sendMaximized(Qt.size(win.width, win.height - navBar.height))
            apps.append({ surf: xdgSurface })
            comp.appShown = true
            if (shotPath) shotTimer.restart()
        }
    }
    XdgDecorationManagerV1 { preferredMode: XdgToplevel.ServerSideDecoration }
}
