import QtQuick

// Home: the clock, your favourite apps and the A-Z rail. Nothing else.
Item {
    id: home

    property var favorites: []
    property var letters: []
    property string clock: "--:--"
    property string date: ""
    property string temperature: ""
    property string conditions: ""

    signal open(string appId)

    Column {   // clock, top-left, with the date and weather under it
        anchors { left: parent.left; top: parent.top
                  leftMargin: Tokens.space6; topMargin: Tokens.statusbarH + Tokens.space6 }
        spacing: Tokens.space2

        Text {
            text: home.clock
            color: Tokens.c.ink
            font { family: Tokens.fontFamily
                   pixelSize: Tokens.type.display.size      // 56
                   weight: Font.Bold
                   letterSpacing: Tokens.type.display.spacing }
        }

        Row {
            spacing: Tokens.space1 * 2
            Text {
                text: home.date
                color: Tokens.c.inkMuted
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.body.size }
            }
            Text {
                text: home.temperature
                visible: text !== ""
                color: Tokens.c.accent
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.body.size
                       weight: Font.DemiBold }
            }
            Text {
                text: home.conditions
                visible: text !== ""
                color: Tokens.c.accent
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.body.size }
            }
        }
    }

    Favorites {
        id: favorites
        anchors { left: parent.left; right: rail.left; bottom: parent.bottom
                  leftMargin: Tokens.space6; rightMargin: Tokens.space3
                  bottomMargin: Tokens.gestureH + Tokens.space2 }
        apps: home.favorites
        // Favourites fade behind an open peek.
        opacity: rail.peeking ? 0.3 : 1
        Behavior on opacity { NumberAnimation { duration: 120 } }
        onOpen: (appId) => home.open(appId)
    }

    AppRail {
        id: rail
        anchors { right: parent.right; bottom: parent.bottom
                  bottomMargin: Tokens.gestureH + Tokens.space2 }
        height: Math.min(parent.height * 0.52, implicitHeight)
        letters: home.letters
        onOpen: (appId) => home.open(appId)
    }

    // The peek panel: that letter's apps beside the thumb, rofi-style.
    Rectangle {
        id: peek
        visible: rail.peeking
        anchors { right: rail.left; rightMargin: Tokens.space2 }
        y: Math.max(Tokens.statusbarH + Tokens.space2,
                    Math.min(parent.height - height - Tokens.gestureH - Tokens.space2,
                             rail.y + rail.height / 2 - height / 2))
        width: Math.min(260, parent.width - Tokens.space6 * 2)
        height: Math.min(peekColumn.implicitHeight + Tokens.space3 * 2, parent.height * 0.5)
        radius: Tokens.radiusLg
        color: Tokens.c.panel
        border { color: Tokens.c.border; width: 1 }

        Column {
            id: peekColumn
            anchors { fill: parent; margins: Tokens.space3 }
            spacing: 2

            Repeater {
                model: rail.peekApps
                Rectangle {
                    width: peekColumn.width
                    height: Tokens.rowH
                    radius: Tokens.radiusSm
                    color: index === 0 ? Tokens.c.accent : "transparent"

                    Row {
                        anchors { left: parent.left; leftMargin: Tokens.space2
                                  verticalCenter: parent.verticalCenter }
                        spacing: Tokens.space3

                        Item {
                            width: 26; height: 26
                            anchors.verticalCenter: parent.verticalCenter

                            Image {
                                id: peekIcon
                                anchors.fill: parent
                                source: modelData.icon ? "image://icon/" + modelData.icon : ""
                                sourceSize: Qt.size(52, 52)
                                smooth: true
                                asynchronous: true
                                cache: true
                                visible: status === Image.Ready
                            }
                            Rectangle {
                                anchors.fill: parent
                                visible: !peekIcon.visible
                                radius: Tokens.radiusSm
                                color: index === 0 ? Tokens.c.onAccent : Tokens.c.tile
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.name.charAt(0).toUpperCase()
                                    color: index === 0 ? Tokens.c.accent : Tokens.c.ink
                                    font { family: Tokens.fontFamily
                                           pixelSize: Tokens.type.tag.size
                                           weight: Font.DemiBold }
                                }
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.name
                            color: index === 0 ? Tokens.c.onAccent : Tokens.c.ink
                            font { family: Tokens.fontFamily
                                   pixelSize: Tokens.type.app.size
                                   weight: Font.Medium }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            rail.peeking = false
                            home.open(modelData.id)
                        }
                    }
                }
            }
        }
    }

    MouseArea {   // tap anywhere else closes the peek
        anchors.fill: parent
        enabled: rail.peeking
        z: -1
        onClicked: rail.peeking = false
    }
}
