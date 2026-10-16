import QtQuick

// Two solid pills at the top, waybar-style: the clock on the left, network and
// battery on the right. Display only -- nothing in Lumen Shell is pulled down
// from the top, because the top of a phone is out of thumb reach.
//
// The empty middle is also where the 6a's hole-punch camera sits, so nothing
// is ever drawn under it.
Item {
    id: bar

    height: Tokens.statusbarH

    property string clock: "--:--"
    property string network: ""
    property int battery: -1
    property bool charging: false
    property bool micInUse: false

    // A pill: panel with a hairline border, pill radius, ink-muted text.
    component Pill: Rectangle {
        default property alias content: row.data
        implicitWidth: row.implicitWidth + Tokens.space3 * 2
        implicitHeight: 26
        radius: height / 2
        color: Tokens.c.panel
        border { color: Tokens.c.border; width: Math.max(1, Tokens.strokeHair) }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 10
        }
    }

    Pill {
        anchors { left: parent.left; leftMargin: Tokens.edge; verticalCenter: parent.verticalCenter }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: bar.clock
            color: Tokens.c.ink
            font { family: Tokens.fontFamily; pixelSize: Tokens.type.module.size
                   weight: Font.DemiBold }
        }
    }

    Pill {
        anchors { right: parent.right; rightMargin: Tokens.edge; verticalCenter: parent.verticalCenter }

        Rectangle {   // mic in use: an amber dot, no words
            anchors.verticalCenter: parent.verticalCenter
            width: 6; height: 6; radius: 3
            color: Tokens.c.amber
            visible: bar.micInUse
        }
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 14; height: 14
            name: "wifi"
            color: Tokens.c.info
            visible: bar.network !== ""
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: bar.network
            color: Tokens.c.inkMuted
            visible: bar.network !== ""
            font { family: Tokens.fontFamily; pixelSize: Tokens.type.module.size
                   weight: Font.Medium }
        }
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            width: 14; height: 14
            name: bar.charging ? "flash" : "battery"
            color: bar.battery <= 10 ? Tokens.c.danger
                 : bar.battery <= 20 ? Tokens.c.amber : Tokens.c.inkMuted
            visible: bar.battery >= 0
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            // The number always stays, whatever the colour says.
            text: bar.battery + "%"
            visible: bar.battery >= 0
            color: bar.battery <= 10 ? Tokens.c.danger
                 : bar.battery <= 20 ? Tokens.c.amber : Tokens.c.ink
            font { family: Tokens.fontFamily; pixelSize: Tokens.type.module.size
                   weight: Font.DemiBold }
        }
    }
}
