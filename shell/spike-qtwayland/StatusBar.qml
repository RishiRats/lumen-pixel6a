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
    property bool wifi: false
    property int wifiSignal: 0      // 0..100
    property bool bluetooth: false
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

    Row {   // right of the punch hole: radios, then power
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        spacing: 7

        // Bluetooth: the rune, drawn rather than fetched, so it needs no icon
        // theme and stays crisp at any scale.
        Canvas {
            anchors.verticalCenter: parent.verticalCenter
            width: 9; height: 14
            visible: bar.bluetooth
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                ctx.strokeStyle = "white"
                ctx.lineWidth = 1.4
                ctx.beginPath()
                ctx.moveTo(1, height * 0.3)
                ctx.lineTo(width - 1, height * 0.7)
                ctx.lineTo(width / 2, height - 1)
                ctx.lineTo(width / 2, 1)
                ctx.lineTo(width - 1, height * 0.3)
                ctx.lineTo(1, height * 0.7)
                ctx.stroke()
            }
        }

        // Wi-Fi: the fan of arcs, not ascending bars -- bars read as cellular
        // signal. Arcs light up with the link quality; a dim arc means the
        // radio is associated but weak.
        Canvas {
            id: wifiIcon
            anchors.verticalCenter: parent.verticalCenter
            width: 17; height: 13
            visible: bar.wifi
            property int level: bar.wifiSignal
            onLevelChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const cx = width / 2
                const cy = height - 1.5
                ctx.strokeStyle = "white"
                ctx.lineWidth = 1.7
                ctx.lineCap = "round"
                for (let i = 0; i < 3; ++i) {
                    ctx.globalAlpha = level >= (i + 1) * 25 ? 1 : 0.25
                    ctx.beginPath()
                    ctx.arc(cx, cy, 3.6 + i * 3.6, Math.PI * 1.25, Math.PI * 1.75)
                    ctx.stroke()
                }
                ctx.globalAlpha = 1
                ctx.fillStyle = "white"
                ctx.beginPath()
                ctx.arc(cx, cy, 1.3, 0, Math.PI * 2)
                ctx.fill()
            }
        }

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
