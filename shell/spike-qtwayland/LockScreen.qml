import QtQuick

// The lock screen: WP-style clock face, dragged up to reveal the PIN pad.
// The shell is the lock screen (it is the compositor, so nothing can draw over
// it), and the PIN is checked against the account password through PAM --
// the shell keeps no secret of its own. See docs/SECURITY.md.
Item {
    id: lock

    property color accent: "#0050ef"
    property int topInset: 28
    property int battery: -1
    property bool charging: false
    property string user: "droidian"

    signal unlocked()

    // how far the face has been dragged up, 0..1
    property real raise: 0
    property bool padOpen: raise > 0.5
    property string entry: ""
    property bool wrong: false

    function reset() { raise = 0; entry = ""; wrong = false }

    Rectangle { anchors.fill: parent; color: "black" }

    // ---- the face ---------------------------------------------------------

    Item {
        id: face
        anchors.fill: parent
        y: -lock.raise * parent.height * 0.45
        opacity: 1 - lock.raise

        Column {
            anchors { left: parent.left; leftMargin: 24; top: parent.top
                      topMargin: lock.topInset + 70 }
            spacing: 0

            Text {
                color: "white"
                font { pixelSize: 76; weight: Font.Light }
                text: Qt.formatTime(lock.now, "HH:mm")
            }
            Text {
                color: "white"; opacity: 0.75
                font { pixelSize: 18; weight: Font.Light }
                text: Qt.formatDate(lock.now, "dddd d MMMM")
            }
        }

        Row {
            anchors { left: parent.left; leftMargin: 24; bottom: parent.bottom; bottomMargin: 96 }
            spacing: 8
            Text {
                color: "white"; opacity: 0.75
                font { pixelSize: 15; weight: Font.Light }
                visible: lock.battery >= 0
                text: lock.battery + "%" + (lock.charging ? " — charging" : "")
            }
        }

        Text {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom
                      bottomMargin: 40 }
            color: "white"; opacity: 0.5
            font { pixelSize: 13; letterSpacing: 1 }
            text: "SWIPE UP"
        }
    }

    // ---- the PIN pad ------------------------------------------------------

    Item {
        id: pad
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: parent.height * 0.8
        y: parent.height - height * lock.raise
        visible: lock.raise > 0.02

        Column {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 8 }
            spacing: 18

            Row {   // the dots
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12
                Repeater {
                    model: Math.max(4, lock.entry.length)
                    Rectangle {
                        width: 12; height: 12; radius: 6
                        color: index < lock.entry.length
                               ? (lock.wrong ? "#e51400" : "white") : "transparent"
                        border { color: lock.wrong ? "#e51400" : "white"; width: 1 }
                    }
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                color: "#e51400"
                font.pixelSize: 13
                opacity: lock.wrong ? 1 : 0
                text: "Wrong PIN"
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }

            Grid {   // 1-9, then clear / 0 / enter
                anchors.horizontalCenter: parent.horizontalCenter
                columns: 3
                spacing: 10

                Repeater {
                    model: ["1","2","3","4","5","6","7","8","9","✕","0","✓"]
                    Rectangle {
                        width: 74; height: 58
                        color: pressArea.pressed ? lock.accent : "#161616"
                        Text {
                            anchors.centerIn: parent
                            color: "white"
                            font { pixelSize: modelData.length > 1 ? 18 : 24; weight: Font.Light }
                            text: modelData
                        }
                        MouseArea {
                            id: pressArea
                            anchors.fill: parent
                            onClicked: {
                                lock.wrong = false
                                if (modelData === "✕") {
                                    lock.entry = lock.entry.slice(0, -1)
                                } else if (modelData === "✓") {
                                    lock.submit()
                                } else {
                                    lock.entry += modelData
                                    if (lock.entry.length >= 4)
                                        submitTimer.restart()   // 4 digits: try it
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Timer { id: submitTimer; interval: 120; onTriggered: lock.submit() }

    function submit() {
        if (entry.length === 0)
            return
        if (authenticator.check(lock.user, entry)) {
            entry = ""
            wrong = false
            lock.unlocked()
        } else {
            wrong = true
            entry = ""
        }
    }

    property date now: new Date()
    Timer { interval: 5000; running: true; repeat: true; onTriggered: lock.now = new Date() }

    // Drag anywhere on the face to raise the pad; the pad itself keeps its taps.
    MouseArea {
        anchors.fill: parent
        enabled: !lock.padOpen
        property real startY: 0
        onPressed: (m) => startY = m.y
        onPositionChanged: (m) => lock.raise = Math.max(0, Math.min(1, (startY - m.y) / (lock.height * 0.35)))
        onReleased: lock.raise = lock.raise > 0.3 ? 1 : 0
        Behavior on enabled { enabled: false }
    }
    Behavior on raise { NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }
}
