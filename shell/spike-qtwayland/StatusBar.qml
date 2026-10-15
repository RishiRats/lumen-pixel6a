import QtQuick

// The strip along the top of the screen. The Pixel 6a's front camera is a hole
// punch in the middle of it, so the middle `punchWidth` is kept empty and the
// status items sit to either side of it.
Item {
    id: bar
    height: 28

    property int punchWidth: 64
    property int battery: -1
    property bool charging: false
    property color accent: "#0050ef"
    property bool showHint: false      // the "swipe down" affordance

    Rectangle { anchors.fill: parent; color: "black" }

    Text {   // left of the punch hole: the clock
        id: clock
        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
        color: "white"
        font { pixelSize: 13; weight: Font.Light }
        text: Qt.formatTime(bar.now, "HH:mm")
    }
    property date now: new Date()
    Timer {
        interval: 10000; running: true; repeat: true
        triggeredOnStart: true
        onTriggered: bar.now = new Date()
    }

    Row {   // right of the punch hole: power
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        spacing: 5

        Text {
            anchors.verticalCenter: parent.verticalCenter
            color: "white"
            font { pixelSize: 13; weight: Font.Light }
            visible: bar.battery >= 0
            text: bar.battery + "%"
        }
        Item {   // battery outline, filled to the charge level
            anchors.verticalCenter: parent.verticalCenter
            width: 22; height: 11
            visible: bar.battery >= 0
            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border { color: "white"; width: 1 }
            }
            Rectangle {   // the charge itself; cobalt while charging, white otherwise
                x: 1.5; y: 1.5
                height: parent.height - 3
                width: Math.max(1, (parent.width - 3) * Math.max(0, bar.battery) / 100)
                color: bar.charging ? bar.accent : (bar.battery <= 15 ? "#e51400" : "white")
            }
            Rectangle {   // the nub
                anchors { left: parent.right; verticalCenter: parent.verticalCenter }
                width: 2; height: 5; color: "white"
            }
        }
        Text {   // charging bolt
            anchors.verticalCenter: parent.verticalCenter
            visible: bar.charging
            color: bar.accent
            font.pixelSize: 13
            text: "⚡"
        }
    }

    // A hairline that pulses while the panel can be pulled down, so the gesture
    // is discoverable without a visible handle eating into the screen.
    Rectangle {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
        width: bar.punchWidth; height: 2
        color: "white"
        opacity: bar.showHint ? 0.5 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }
}
