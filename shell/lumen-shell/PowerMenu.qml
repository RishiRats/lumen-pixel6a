import QtQuick

// What a long press on the power key gets you. It sits above everything,
// lock screen included: turning a phone off should never require unlocking
// it first, and neither should restarting one that has got itself stuck.
Item {
    id: menu

    property bool open: false

    signal dismissed()
    signal lockRequested()
    signal restartRequested()
    signal restartShellRequested()
    signal powerOffRequested()

    visible: shade.opacity > 0.01

    Rectangle {
        id: shade
        anchors.fill: parent
        color: Tokens.c.scrim
        opacity: menu.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.peek } }

        MouseArea {
            anchors.fill: parent
            onClicked: menu.dismissed()
        }
    }

    Rectangle {
        id: panel
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                  leftMargin: Tokens.edge; rightMargin: Tokens.edge
                  bottomMargin: Tokens.gestureH + Tokens.space4 }
        height: column.implicitHeight + Tokens.space4 * 2
        radius: Tokens.radiusLg
        color: Tokens.c.panel
        border { color: Tokens.c.border; width: Tokens.strokeHair }
        opacity: menu.open ? 1 : 0
        // Rises from the bottom like every other panel.
        transform: Translate { y: (1 - shade.opacity) * Tokens.space8 }
        Behavior on opacity { NumberAnimation { duration: Motion.peek } }

        Column {
            id: column
            anchors { fill: parent; margins: Tokens.space4 }
            spacing: Tokens.space2

            Text {
                text: "Look"
                color: Tokens.c.inkMuted
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size
                       letterSpacing: 1 }
                bottomPadding: Tokens.space1
            }

            // Night / Rose / Day. The same three live in the control panel;
            // they are here as well because this is where the owner went
            // looking for them, and a long press on power is quicker than
            // opening a panel. All three are the same components with
            // different token values ("the rice is the tokens"), so the whole
            // shell follows the moment one is tapped.
            Row {
                id: themeRow
                spacing: Tokens.space2
                readonly property real pillW:
                    (column.width - spacing * (Tokens.themeIds.length - 1))
                    / Tokens.themeIds.length

                Repeater {
                    model: Tokens.themeIds

                    Rectangle {
                        required property string modelData
                        readonly property bool current: Tokens.theme === modelData
                        width: themeRow.pillW
                        height: Tokens.rowH
                        radius: Tokens.radiusSm
                        color: current ? Tokens.c.accent
                             : themePress.pressed ? Tokens.c.tilePress : Tokens.c.tile

                        Text {
                            anchors.centerIn: parent
                            text: Tokens.themeNames[parent.modelData]
                            color: parent.current ? Tokens.c.onAccent : Tokens.c.ink
                            font { family: Tokens.fontFamily
                                   pixelSize: Tokens.type.label.size
                                   weight: parent.current ? Font.DemiBold : Font.Medium }
                        }

                        MouseArea {
                            id: themePress
                            anchors.fill: parent
                            onClicked: appearance.setTheme(parent.modelData)
                        }
                    }
                }
            }

            Text {
                text: "Power"
                color: Tokens.c.inkMuted
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size
                       letterSpacing: 1 }
                topPadding: Tokens.space2
                bottomPadding: Tokens.space1
            }

            Repeater {
                model: [
                    { key: "lock",    label: "Lock",     glyph: "lock",  danger: false },
                    { key: "restart", label: "Restart",  glyph: "rotate", danger: false },
                    // The shell on its own: the container, the modem and audio
                    // keep running, so this is the cheap way out of a wedged
                    // compositor without reaching for SSH.
                    { key: "shell",   label: "Restart shell", glyph: "settings", danger: false },
                    { key: "off",     label: "Power off", glyph: "power", danger: true }
                ]

                Rectangle {
                    width: column.width
                    height: Tokens.rowH
                    radius: Tokens.radiusSm
                    color: rowPress.pressed ? Tokens.c.tilePress : Tokens.c.tile
                    border {
                        width: modelData.danger ? Tokens.strokeHair : 0
                        color: Tokens.c.danger
                    }

                    Row {
                        anchors { left: parent.left; leftMargin: Tokens.space3
                                  verticalCenter: parent.verticalCenter }
                        spacing: Tokens.space3

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 20; height: 20
                            name: modelData.glyph
                            color: modelData.danger ? Tokens.c.danger : Tokens.c.ink
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: modelData.danger ? Tokens.c.danger : Tokens.c.ink
                            font { family: Tokens.fontFamily
                                   pixelSize: Tokens.type.label.size
                                   weight: Font.Medium }
                        }
                    }

                    MouseArea {
                        id: rowPress
                        anchors.fill: parent
                        onClicked: {
                            switch (modelData.key) {
                            case "lock":    menu.lockRequested(); break
                            case "restart": menu.restartRequested(); break
                            case "shell":   menu.restartShellRequested(); break
                            case "off":     menu.powerOffRequested(); break
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: column.width
                height: Tokens.rowH
                radius: Tokens.radiusSm
                color: cancelPress.pressed ? Tokens.c.tilePress : "transparent"
                border { width: Tokens.strokeHair; color: Tokens.c.border }

                Text {
                    anchors.centerIn: parent
                    text: "Cancel"
                    color: Tokens.c.inkMuted
                    font { family: Tokens.fontFamily; pixelSize: Tokens.type.label.size }
                }
                MouseArea {
                    id: cancelPress
                    anchors.fill: parent
                    onClicked: menu.dismissed()
                }
            }
        }
    }
}
