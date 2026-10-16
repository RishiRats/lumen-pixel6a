import QtQuick

// One pill in the control panel's grid: glyph, title, state underneath. Tiles
// that lead somewhere carry a chevron behind a divider, so the tap that
// toggles and the tap that opens settings never collide. A tile with no
// service behind it is dimmed and takes no taps.
Item {
    id: tile

    property string glyph: ""
    property string title: ""
    property string subtitle: ""
    property bool on: false
    property bool hasDetail: false

    // The brand book has no disabled token; dimming the whole pill keeps its
    // contrast ratio intact, which a muted colour would not.
    readonly property real disabledOpacity: 0.4
    readonly property color fg: on && enabled ? Tokens.c.onAccent : Tokens.c.ink

    signal toggled()
    signal detail()

    implicitHeight: Tokens.toggleH

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusPill
        color: !tile.enabled ? Tokens.c.tile
               : tile.on ? Tokens.c.accent
               : (mainPress.pressed ? Tokens.c.tilePress : Tokens.c.tile)
        opacity: tile.enabled ? 1 : tile.disabledOpacity

        Icon {
            id: glyphIcon
            anchors { left: parent.left; leftMargin: Tokens.space3
                      verticalCenter: parent.verticalCenter }
            width: 22; height: 22
            name: tile.glyph
            color: tile.fg
        }

        Column {
            anchors { left: glyphIcon.right; leftMargin: Tokens.space3
                      right: divider.visible ? divider.left : parent.right
                      rightMargin: Tokens.space2
                      verticalCenter: parent.verticalCenter }
            spacing: 1

            Text {
                width: parent.width
                text: tile.title
                elide: Text.ElideRight
                color: tile.fg
                font { family: Tokens.fontFamily
                       pixelSize: Tokens.type.label.size
                       weight: Font.Medium }
            }
            Text {
                width: parent.width
                text: tile.subtitle
                elide: Text.ElideRight
                color: tile.on && tile.enabled ? Tokens.c.onAccent : Tokens.c.inkMuted
                opacity: tile.on && tile.enabled ? 0.8 : 1
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size }
            }
        }

        Rectangle {
            id: divider
            visible: tile.hasDetail
            anchors { right: chevron.left; rightMargin: Tokens.space2
                      top: parent.top; bottom: parent.bottom
                      topMargin: Tokens.space2; bottomMargin: Tokens.space2 }
            width: 1
            color: tile.on && tile.enabled ? Tokens.c.onAccent : Tokens.c.border
            opacity: 0.4
        }

        Icon {
            id: chevron
            visible: tile.hasDetail
            anchors { right: parent.right; rightMargin: Tokens.space3
                      verticalCenter: parent.verticalCenter }
            width: 18; height: 18
            name: "chevron"
            color: tile.fg
        }

        MouseArea {
            id: mainPress
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom
                      right: tile.hasDetail ? divider.left : parent.right }
            enabled: tile.enabled
            onClicked: tile.toggled()
        }

        MouseArea {
            anchors { left: divider.right; top: parent.top; bottom: parent.bottom
                      right: parent.right }
            enabled: tile.enabled && tile.hasDetail
            onClicked: tile.detail()
        }
    }
}
