import QtQuick
import QtQuick.Layouts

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
    // Cellular gets its own icon and label rather than sharing the Wi-Fi slot:
    // a phone shows both, and the owner looked for the signal while on Wi-Fi
    // and found nothing. DECISIONS 060.
    property string cell: ""
    property int battery: -1
    property bool charging: false
    property bool micInUse: false

    // The 6a's camera is a hole punch in the middle of this bar. Nothing may
    // cross the middle band, however long an SSID is -- measured on the
    // device: "VODAFONE-B410" pushed the right pill under the camera.
    property real punchWidth: 64
    readonly property real pillMax: (width - punchWidth) / 2 - Tokens.edge

    // A pill: panel with a hairline border, pill radius, ink-muted text.
    // A pill shrinks its content to fit rather than letting it spill: measured
    // on device, a long SSID pushed the Wi-Fi icon out through the left edge
    // and clipped the battery percentage on the right.
    component Pill: Rectangle {
        default property alias content: row.data
        implicitWidth: Math.min(row.implicitWidth + Tokens.space3 * 2, bar.pillMax)
        implicitHeight: 26
        radius: height / 2
        color: Tokens.c.panel
        border { color: Tokens.c.border; width: Math.max(1, Tokens.strokeHair) }

        RowLayout {
            id: row
            anchors { fill: parent; leftMargin: Tokens.space3; rightMargin: Tokens.space3 }
            spacing: 10
        }
    }

    Pill {
        anchors { left: parent.left; leftMargin: Tokens.edge; verticalCenter: parent.verticalCenter }
        Text {
            text: bar.clock
            color: Tokens.c.ink
            font { family: Tokens.fontFamily; pixelSize: Tokens.type.module.size
                   weight: Font.DemiBold }
        }
    }

    Pill {
        anchors { right: parent.right; rightMargin: Tokens.edge; verticalCenter: parent.verticalCenter }

        Rectangle {   // mic in use: an amber dot, no words
            Layout.preferredWidth: 6
            Layout.preferredHeight: 6
            radius: 3
            color: Tokens.c.amber
            visible: bar.micInUse
        }
        Icon {
            width: 14; height: 14
            name: "signal"
            Layout.preferredWidth: 14
            Layout.preferredHeight: 14
            color: Tokens.c.info
            visible: bar.cell !== ""
        }
        Text {
            text: bar.cell
            color: Tokens.c.inkMuted
            visible: bar.cell !== ""
            // The operator name is short; let the SSID be the thing that
            // shrinks when the pill runs out of room.
            font { family: Tokens.fontFamily; pixelSize: Tokens.type.module.size
                   weight: Font.Medium }
        }
        Icon {
            width: 14; height: 14
            name: "wifi"
            Layout.preferredWidth: 14
            Layout.preferredHeight: 14
            color: Tokens.c.info
            visible: bar.network !== ""
        }
        Text {
            text: bar.network
            color: Tokens.c.inkMuted
            visible: bar.network !== ""
            // The SSID is the only part that may shrink; everything else keeps
            // its size, so the icons and the percentage stay intact.
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.maximumWidth: implicitWidth
            font { family: Tokens.fontFamily; pixelSize: Tokens.type.module.size
                   weight: Font.Medium }
        }
        Icon {
            width: 14; height: 14
            name: bar.charging ? "flash" : "battery"
            Layout.preferredWidth: 14
            Layout.preferredHeight: 14
            color: bar.battery <= 10 ? Tokens.c.danger
                 : bar.battery <= 20 ? Tokens.c.amber : Tokens.c.inkMuted
            visible: bar.battery >= 0
        }
        Text {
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
