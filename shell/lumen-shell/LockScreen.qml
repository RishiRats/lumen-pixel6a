import QtQuick

// The lock screen: the handoff's screens 01 and 02.
//
// This is the shell's own surface, not a client's: the shell *is* the
// compositor, so while `locked` is true no app surface is rendered and no
// input reaches one. The brief's warning about faking a lock with an overlay
// is about a lock screen that is a separate client; here there is nothing to
// draw over us.
//
// Nothing on this screen may reveal what a notification says -- only who sent
// it and how many (docs/SECURITY.md).
Item {
    id: lock

    property string clock: "--:--"
    property string date: ""
    property var counts: []          // [{ appName, count, critical }]
    property bool torchAvailable: false
    property bool torchOn: false
    property bool cameraAvailable: false

    signal unlocked()
    signal torchToggled()

    property string pin: ""
    property bool wrong: false
    property bool asking: false      // the keypad is up

    function reset() {
        pin = ""
        wrong = false
        asking = false
    }

    function digit(d) {
        if (pin.length >= 8)
            return
        wrong = false
        pin += d
        if (pin.length >= 4)
            trySoon.restart()        // try as soon as it could be right
    }

    function rub() {
        wrong = false
        pin = pin.slice(0, -1)
    }

    function attempt() {
        if (pin.length < 4)
            return
        if (auth.available && auth.check(lock.user, pin)) {
            lock.reset()
            lock.unlocked()
        } else {
            wrong = true
            pin = ""
        }
    }

    // The phone's only account; PAM wants a user name with the secret.
    property string user: "droidian"

    Timer { id: trySoon; interval: 180; onTriggered: lock.attempt() }

    // Nothing behind the lock screen may see a tap, whatever its opacity or
    // z-order says. This sits at the bottom of the lock's own stack and eats
    // everything the lock's own controls do not take.
    MouseArea {
        anchors.fill: parent
        onClicked: {}
        onPressed: (m) => m.accepted = true
    }

    // ---- the quiet face --------------------------------------------------
    Column {
        id: face
        anchors { horizontalCenter: parent.horizontalCenter
                  top: parent.top
                  topMargin: lock.asking ? Tokens.statusbarH + Tokens.space6
                                         : parent.height * 0.16 }
        spacing: Tokens.space2
        Behavior on anchors.topMargin {
            NumberAnimation { duration: Motion.peek; easing.type: Easing.OutCubic }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: lock.clock
            color: Tokens.c.ink
            font { family: Tokens.fontFamily
                   pixelSize: lock.asking ? Tokens.type.title.size * 2
                                          : Tokens.type.display.size
                   weight: Font.Bold
                   letterSpacing: Tokens.type.display.spacing }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: lock.date
            color: Tokens.c.inkMuted
            font { family: Tokens.fontFamily; pixelSize: Tokens.type.body.size }
        }
    }

    // ---- who wants you, never what they said -----------------------------
    Column {
        id: notices
        visible: !lock.asking && lock.counts.length > 0
        opacity: lock.asking ? 0 : 1
        anchors { left: parent.left; right: parent.right
                  bottom: actions.top
                  leftMargin: Tokens.edge; rightMargin: Tokens.edge
                  bottomMargin: Tokens.space6 }
        spacing: Tokens.space2

        Repeater {
            model: lock.counts
            Rectangle {
                width: notices.width
                height: Tokens.rowH
                radius: Tokens.radiusMd
                color: Tokens.c.tile
                border {
                    width: modelData.critical ? Tokens.strokeActive : 0
                    color: Tokens.c.danger
                }

                Row {
                    anchors { left: parent.left; leftMargin: Tokens.space3
                              verticalCenter: parent.verticalCenter }
                    spacing: Tokens.space3

                    Rectangle {
                        width: 26; height: 26
                        anchors.verticalCenter: parent.verticalCenter
                        radius: Tokens.radiusSm
                        color: Tokens.c.panel
                        Text {
                            anchors.centerIn: parent
                            text: (modelData.appName || "?").charAt(0).toUpperCase()
                            color: Tokens.c.inkMuted
                            font { family: Tokens.fontFamily
                                   pixelSize: Tokens.type.tag.size
                                   weight: Font.DemiBold }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.appName
                        color: Tokens.c.ink
                        font { family: Tokens.fontFamily
                               pixelSize: Tokens.type.app.size
                               weight: Font.Medium }
                    }
                }

                Text {
                    anchors { right: parent.right; rightMargin: Tokens.space3
                              verticalCenter: parent.verticalCenter }
                    // Counts only. No summary, no body, not even on a tap.
                    text: modelData.critical
                          ? "critical"
                          : modelData.count + (modelData.count === 1 ? " new" : " new")
                    color: modelData.critical ? Tokens.c.danger : Tokens.c.inkMuted
                    font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size }
                }
            }
        }
    }

    // ---- torch, unlock, camera -------------------------------------------
    Column {
        id: actions
        visible: !lock.asking
        opacity: lock.asking ? 0 : 1
        anchors { horizontalCenter: parent.horizontalCenter
                  bottom: parent.bottom
                  bottomMargin: Tokens.gestureH + Tokens.space6 }
        spacing: Tokens.space3

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Tokens.space8

            // Torch
            Rectangle {
                width: 56; height: 56
                radius: width / 2
                color: lock.torchOn ? Tokens.c.accent : Tokens.c.tile
                opacity: lock.torchAvailable ? 1 : 0.4
                anchors.verticalCenter: parent.verticalCenter

                Icon {
                    anchors.centerIn: parent
                    width: 22; height: 22
                    name: "flash"
                    color: lock.torchOn ? Tokens.c.onAccent : Tokens.c.ink
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: lock.torchAvailable
                    onClicked: lock.torchToggled()
                }
            }

            // Unlock. The handoff puts a fingerprint here; this device has no
            // working reader yet (it is behind Android's HAL), so the ring is
            // the way to the PIN rather than a promise we cannot keep.
            Rectangle {
                width: 76; height: 76
                radius: width / 2
                color: "transparent"
                border { width: Tokens.strokeActive; color: Tokens.c.accent }

                Icon {
                    anchors.centerIn: parent
                    width: 30; height: 30
                    name: "lock"
                    color: Tokens.c.accent
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: lock.asking = true
                }
            }

            // Camera
            Rectangle {
                width: 56; height: 56
                radius: width / 2
                color: Tokens.c.tile
                opacity: lock.cameraAvailable ? 1 : 0.4
                anchors.verticalCenter: parent.verticalCenter

                Icon {
                    anchors.centerIn: parent
                    width: 22; height: 22
                    name: "camera"
                    color: Tokens.c.ink
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: lock.cameraAvailable
                }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: auth.available ? "tap the ring for PIN" : "PAM is missing: cannot unlock"
            color: auth.available ? Tokens.c.inkMuted : Tokens.c.danger
            font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size }
        }
    }

    // ---- the keypad ------------------------------------------------------
    Rectangle {
        id: pad
        visible: lock.asking
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                  leftMargin: Tokens.edge; rightMargin: Tokens.edge
                  bottomMargin: Tokens.gestureH + Tokens.space2 }
        height: padColumn.implicitHeight + Tokens.space4 * 2
        radius: Tokens.radiusLg
        color: Tokens.c.panel
        border { color: Tokens.c.border; width: Tokens.strokeHair }

        Column {
            id: padColumn
            anchors { fill: parent; margins: Tokens.space4 }
            spacing: Tokens.space3

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: lock.wrong ? "Wrong PIN" : "Enter PIN"
                color: lock.wrong ? Tokens.c.danger : Tokens.c.ink
                font { family: Tokens.fontFamily
                       pixelSize: Tokens.type.label.size
                       weight: Font.DemiBold }
            }

            Row {   // how many digits so far, never which
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Tokens.space3
                Repeater {
                    model: Math.max(4, lock.pin.length)
                    Rectangle {
                        width: 12; height: 12
                        radius: width / 2
                        color: index < lock.pin.length ? Tokens.c.accent : "transparent"
                        border { width: Tokens.strokeHair; color: Tokens.c.outline }
                    }
                }
            }

            Grid {
                anchors.horizontalCenter: parent.horizontalCenter
                columns: 3
                spacing: Tokens.space3

                Repeater {
                    model: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "<"]
                    Item {
                        width: Tokens.keySize + 16
                        height: Tokens.keySize

                        Rectangle {
                            anchors.fill: parent
                            visible: modelData !== ""
                            radius: Tokens.radiusMd
                            color: keyPress.pressed ? Tokens.c.tilePress : Tokens.c.tile

                            Text {
                                anchors.centerIn: parent
                                visible: modelData !== "<"
                                text: modelData
                                color: Tokens.c.ink
                                font { family: Tokens.fontFamily
                                       pixelSize: Tokens.type.title.size
                                       weight: Font.Medium }
                            }
                            Icon {
                                anchors.centerIn: parent
                                visible: modelData === "<"
                                width: 22; height: 22
                                name: "close"
                                color: Tokens.c.inkMuted
                            }

                            MouseArea {
                                id: keyPress
                                anchors.fill: parent
                                enabled: modelData !== ""
                                onClicked: {
                                    if (modelData === "<")
                                        lock.rub()
                                    else
                                        lock.digit(modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Anywhere else puts the keypad away again.
    MouseArea {
        anchors.fill: parent
        enabled: lock.asking
        z: -1
        onClicked: lock.reset()
    }
}
