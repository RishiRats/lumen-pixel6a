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
                text: "Power"
                color: Tokens.c.inkMuted
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size
                       letterSpacing: 1 }
                bottomPadding: Tokens.space1
            }

            Repeater {
                model: [
                    { key: "lock",    label: "Lock",     glyph: "lock",  danger: false },
                    { key: "restart", label: "Restart",  glyph: "rotate", danger: false },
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
