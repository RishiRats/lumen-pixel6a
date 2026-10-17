import QtQuick
import QtQuick.Layouts

// Two solid pills at the top, waybar-style. Display only -- nothing in Lumen
// Shell is pulled down from the top, because the top of a phone is out of
// thumb reach.
//
// The empty middle is also where the 6a's hole-punch camera sits, so nothing
// is ever drawn under it. That split is what the bar has to live inside, and
// it is tight: with the clock alone on the left, cellular, Wi-Fi and battery
// together on the right ran off the edge of the screen and the battery was
// the part that fell off. So the battery sits beside the clock now -- the left
// pill had the room spare -- and the right pill is the two radios.
Item {
    id: bar

    height: Tokens.statusbarH

    property string clock: "--:--"
    property string network: ""        // Wi-Fi: the SSID, or "" when down
    property int wifiStrength: 0       // 0..100
    // Cellular gets its own icon and label rather than sharing the Wi-Fi slot:
    // a phone shows both, and the owner looked for the signal while on Wi-Fi
    // and found nothing. DECISIONS 060.
    property string cell: ""           // operator and bearer, e.g. "48 4G"
    property int cellStrength: 0       // 0..100
    property int battery: -1
    property bool charging: false
    property bool micInUse: false

    // The 6a's camera is a hole punch in the middle of this bar: about 4.7mm
    // across, which is 26 of these units. 44 leaves a comfortable margin
    // around it and still gives each pill the width it needs.
    property real punchWidth: 44
    readonly property real pillMax: (width - punchWidth) / 2 - Tokens.edge

    // A pill: panel with a hairline border, pill radius, ink-muted text.
    // A pill shrinks its content to fit rather than letting it spill: measured
    // on device, a long SSID pushed the Wi-Fi icon out through the left edge
    // and clipped the battery percentage on the right.
    component Pill: Rectangle {
        default property alias content: row.data
        // space2 of padding, not space3: the last eight units are the
        // difference between "No service" reading in full and eliding.
        implicitWidth: Math.min(row.implicitWidth + Tokens.space2 * 2, bar.pillMax)
        implicitHeight: 26
        radius: height / 2
        color: Tokens.c.panel
        border { color: Tokens.c.border; width: Math.max(1, Tokens.strokeHair) }
        clip: true

        RowLayout {
            id: row
            anchors { fill: parent; leftMargin: Tokens.space2; rightMargin: Tokens.space2 }
            // Modules sit apart; an icon stays tight against its own number.
            spacing: Tokens.space2
        }
    }

    // A reading: the glyph and its number, kept together.
    component Module: RowLayout {
        property alias glyph: moduleIcon.name
        property alias glyphColor: moduleIcon.color
        property alias text: moduleText.text
        property alias textColor: moduleText.color
        spacing: Tokens.space1

        Icon {
            id: moduleIcon
            Layout.preferredWidth: 14
            Layout.preferredHeight: 14
            color: Tokens.c.info
        }
        Text {
            id: moduleText
            color: Tokens.c.inkMuted
            visible: text !== ""
            font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size
                   weight: Font.Medium }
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
        Module {
            // Charging shows the bolt instead of the cell; below a fifth the
            // icon and the number both turn, so the colour is never the only
            // thing saying it.
            visible: bar.battery >= 0
            glyph: bar.charging ? "flash" : "battery"
            glyphColor: bar.battery <= 10 ? Tokens.c.danger
                      : bar.battery <= 20 ? Tokens.c.amber : Tokens.c.inkMuted
            text: bar.battery + "%"
            textColor: bar.battery <= 10 ? Tokens.c.danger
                     : bar.battery <= 20 ? Tokens.c.amber : Tokens.c.ink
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

        // ---- cellular: operator, bearer, strength ------------------------
        Icon {
            name: "signal"
            Layout.preferredWidth: 14
            Layout.preferredHeight: 14
            color: Tokens.c.info
            visible: bar.cell !== ""
        }
        Text {
            // The operator name is the one part allowed to shrink: everything
            // else in the pill is a fixed handful of characters, and losing a
            // letter of the name beats losing the battery off the edge.
            text: bar.cell
            color: Tokens.c.inkMuted
            visible: bar.cell !== ""
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.maximumWidth: implicitWidth
            Layout.leftMargin: -Tokens.space1   // tight against its own glyph
            font { family: Tokens.fontFamily; pixelSize: Tokens.type.module.size
                   weight: Font.Medium }
        }
        Text {
            text: bar.cellStrength > 0 ? bar.cellStrength + "%" : ""
            color: Tokens.c.inkMuted
            visible: bar.cell !== "" && bar.cellStrength > 0
            font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size
                   weight: Font.Medium }
        }

        // ---- Wi-Fi: the glyph and its strength ---------------------------
        // No SSID here: the name is in the control panel's Wi-Fi tile, where
        // there is room for it, and on the bar it was crowding out the things
        // that change.
        Module {
            visible: bar.network !== ""
            glyph: "wifi"
            text: bar.wifiStrength > 0 ? bar.wifiStrength + "%" : ""
        }
    }
}
