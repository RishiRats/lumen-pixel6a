import QtQuick

// The notification panel: pulled down from the top edge, WP action-centre
// style -- date and quick actions at the top, then the notification list.
// Notifications come from the shell's own org.freedesktop.Notifications
// server (shellservices.h), never from app-side code.
Item {
    id: panel

    property color accent: "#0050ef"
    property int topInset: 28
    property int punchWidth: 64
    property alias model: list.model
    property int battery: -1
    property bool charging: false

    signal dismiss(int id)
    signal clearAll()
    signal closeRequested()
    signal openSettings()
    signal startRadios()
    signal brightnessRequested(int value)

    property int brightness: 4095

    property bool radiosUp: false

    Rectangle { anchors.fill: parent; color: "#0a0a0a" }

    Column {
        id: header
        anchors { left: parent.left; right: parent.right; top: parent.top
                  topMargin: panel.topInset + 8; leftMargin: 16; rightMargin: 16 }
        spacing: 2

        Text {
            color: "white"
            font { pixelSize: 40; weight: Font.Light }
            text: Qt.formatTime(panel.now, "HH:mm")
        }
        Text {
            color: "white"; opacity: 0.6
            font { pixelSize: 14; weight: Font.Light }
            text: Qt.formatDate(panel.now, "dddd d MMMM")
        }
        Text {
            color: "white"; opacity: 0.6
            font { pixelSize: 13; weight: Font.Light }
            visible: panel.battery >= 0
            text: panel.battery + "%" + (panel.charging ? " — charging" : "")
        }
    }
    // Drag the header back up to dismiss the panel. The strip at the bottom of
    // the panel is under the shell's bottom-edge gesture, which is declared
    // later and therefore wins, so the panel needs a grab of its own up here.
    MouseArea {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: header.y + header.height + 12
        property real startY: 0
        property real dy: 0
        onPressed: (m) => { startY = m.y; dy = 0 }
        onPositionChanged: (m) => dy = m.y - startY
        onReleased: if (dy < -30) panel.closeRequested()
        onCanceled: dy = 0
    }

    property date now: new Date()
    Timer { interval: 10000; running: panel.visible; repeat: true; onTriggered: panel.now = new Date() }

    Row {   // quick actions. Only things the shell can actually do itself.
        id: quick
        anchors { left: parent.left; leftMargin: 16; top: header.bottom; topMargin: 16 }
        spacing: 8

        Rectangle {
            width: 120; height: 40; color: panel.accent
            Text {
                anchors.centerIn: parent; color: "white"
                font.pixelSize: 13; text: "All settings"
            }
            MouseArea { anchors.fill: parent; onClicked: panel.openSettings() }
        }
        Rectangle {   // Wi-Fi, Bluetooth and the camera live in the Android
                      // container, which cannot be started at boot (DECISIONS
                      // 025), so it is one tap here rather than a laptop.
            width: 104; height: 40
            color: panel.radiosUp ? "#161616" : panel.accent
            border { color: panel.radiosUp ? "#2a2a2a" : panel.accent; width: 1 }
            Text {
                anchors.centerIn: parent; color: "white"
                font.pixelSize: 13
                text: panel.radiosUp ? "Radios on" : "Start radios"
            }
            MouseArea {
                anchors.fill: parent
                enabled: !panel.radiosUp
                onClicked: panel.startRadios()
            }
        }
        Rectangle {
            width: 100; height: 40
            color: "transparent"; border { color: "white"; width: 1 }
            opacity: list.count > 0 ? 1 : 0.3
            Text {
                anchors.centerIn: parent; color: "white"
                font.pixelSize: 13; text: "Clear all"
            }
            MouseArea {
                anchors.fill: parent
                enabled: list.count > 0
                onClicked: panel.clearAll()
            }
        }
    }

    Item {   // brightness, 64..4095 (never to zero: that is a black screen
             // with the backlight still on, which helps nobody)
        id: brightnessRow
        anchors { left: parent.left; right: parent.right; top: quick.bottom
                  leftMargin: 16; rightMargin: 16; topMargin: 16 }
        height: 38

        Text {
            id: sunIcon
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            color: "white"; opacity: 0.7
            font.pixelSize: 16
            text: "☀"
        }
        Rectangle {   // track
            id: track
            anchors { left: sunIcon.right; leftMargin: 12; right: parent.right
                      verticalCenter: parent.verticalCenter }
            height: 6
            color: "#2a2a2a"

            Rectangle {   // fill
                width: Math.max(6, track.width * (panel.brightness - 64) / (4095 - 64))
                height: parent.height
                color: panel.accent
            }
            Rectangle {   // handle
                width: 4; height: 22
                x: Math.min(track.width - width,
                            Math.max(0, track.width * (panel.brightness - 64) / (4095 - 64) - 2))
                anchors.verticalCenter: parent.verticalCenter
                color: "white"
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -14      // a 6 px track is not a touch target
                preventStealing: true
                function apply(x) {
                    const f = Math.max(0, Math.min(1, x / track.width))
                    panel.brightnessRequested(Math.round(64 + f * (4095 - 64)))
                }
                onPressed: (m) => apply(m.x)
                onPositionChanged: (m) => apply(m.x)
            }
        }
    }

    Text {
        anchors { left: parent.left; leftMargin: 16; top: brightnessRow.bottom; topMargin: 16 }
        color: "white"; opacity: 0.5
        font { pixelSize: 12; letterSpacing: 1 }
        text: list.count > 0 ? "NOTIFICATIONS" : "NO NOTIFICATIONS"
    }

    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; top: brightnessRow.bottom
                  topMargin: 40; bottom: parent.bottom; bottomMargin: 36 }
        clip: true
        spacing: 1
        boundsBehavior: Flickable.StopAtBounds

        delegate: Item {
            width: list.width
            height: 64

            Rectangle {
                anchors.fill: parent
                anchors.margins: 0
                color: "#161616"
            }
            Rectangle {   // urgency stripe: cobalt normally, red when critical
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: 3
                color: model.urgency >= 2 ? "#e51400" : panel.accent
            }
            Image {
                id: icon
                anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                width: 28; height: 28
                fillMode: Image.PreserveAspectFit
                source: model.icon ? "image://icon/" + model.icon + "/white" : ""
                visible: status === Image.Ready
            }
            Column {
                anchors { left: icon.visible ? icon.right : parent.left
                          leftMargin: icon.visible ? 12 : 18
                          right: close.left; rightMargin: 8
                          verticalCenter: parent.verticalCenter }
                spacing: 2
                Text {
                    width: parent.width
                    color: "white"; elide: Text.ElideRight
                    font { pixelSize: 14; weight: Font.DemiBold }
                    text: model.summary || model.appName
                }
                Text {
                    width: parent.width
                    color: "white"; opacity: 0.6; elide: Text.ElideRight
                    font.pixelSize: 12
                    maximumLineCount: 1
                    // Apps send a little HTML even when we don't claim the
                    // "body-markup" capability, so strip the tags.
                    text: (model.body || "").replace(/<[^>]*>/g, "")
                }
            }
            Text {
                id: close
                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                width: 36
                horizontalAlignment: Text.AlignHCenter
                color: "white"; opacity: 0.6
                font.pixelSize: 18
                text: "✕"
                MouseArea { anchors.fill: parent; onClicked: panel.dismiss(model.nid) }
            }
        }
    }

    // Pull the panel back up anywhere in the bottom strip, or tap below the list.
    MouseArea {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 36
        onClicked: panel.closeRequested()
        Rectangle {
            anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
            width: 110; height: 4; radius: 2
            color: "white"; opacity: 0.6
        }
    }
}
