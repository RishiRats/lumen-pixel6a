import QtQuick

// The favourite apps on home: 4-7 rows anchored to the bottom, just above the
// gesture strip, in `pin` type with 32px square glyphs. Everything else is one
// scrub of the rail or one swipe up to the launcher.
Column {
    id: favorites

    property var apps: []            // [{ id, name, note, glyph }]
    signal open(string appId)
    signal addRequested()

    spacing: 0

    Repeater {
        model: favorites.apps
        delegate: Item {
            width: favorites.width
            height: Tokens.touchMin      // 48: the minimum hit target

            Row {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                spacing: Tokens.space3

                // The app's own icon (Numix Circle); the lettered tile is the
                // fallback when a .desktop entry has no icon we can resolve.
                Item {
                    width: 32; height: 32
                    anchors.verticalCenter: parent.verticalCenter

                    Image {
                        id: appIcon
                        anchors.fill: parent
                        source: modelData.icon ? "image://icon/" + modelData.icon : ""
                        sourceSize: Qt.size(64, 64)
                        smooth: true
                        asynchronous: true
                        cache: true
                        visible: status === Image.Ready
                        opacity: press.pressed ? 0.7 : 1
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: !appIcon.visible
                        radius: Tokens.radiusSm
                        color: press.pressed ? Tokens.c.tilePress : Tokens.c.tile
                        border { color: Tokens.c.border; width: 1 }

                        Text {
                            anchors.centerIn: parent
                            text: modelData.glyph || modelData.name.charAt(0).toUpperCase()
                            color: Tokens.c.ink
                            font { family: Tokens.fontFamily
                                   pixelSize: Tokens.type.label.size
                                   weight: Font.DemiBold }
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.name
                    color: Tokens.c.ink
                    font { family: Tokens.fontFamily
                           pixelSize: Tokens.type.pin.size
                           weight: Font.Medium }
                }

                Text {   // one-line preview, e.g. "Heroes Tonight"
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.note || ""
                    visible: text !== ""
                    color: Tokens.c.inkMuted
                    font { family: Tokens.fontFamily
                           pixelSize: Tokens.type.tag.size
                           weight: Font.Medium }
                }
            }

            Rectangle {   // the accent dot that says there is something new
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: 6; height: 6; radius: 3
                color: Tokens.c.accent
                visible: (modelData.note || "") !== ""
            }

            MouseArea {
                id: press
                anchors.fill: parent
                onClicked: favorites.open(modelData.id)
                onPressAndHold: favorites.addRequested()
            }
        }
    }
}
