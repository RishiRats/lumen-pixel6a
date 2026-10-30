import QtQuick

// Home: the clock, your favourite apps and the A-Z rail. Nothing else.
//
// There is no launcher any more (the owner found it useless): every app is one
// scrub of the rail away. Favourites and the scrubbed letter's apps share the
// same column and cross over into each other, so it reads as one list changing
// its mind rather than a panel opening over home.
Item {
    id: home

    property var favorites: []
    property var letters: []
    property string clock: "--:--"
    property string date: ""
    property string temperature: ""
    property string conditions: ""

    signal open(string appId)
    signal sleepRequested()

    function closePeek() { rail.closePeek() }

    // 0 while home is showing favourites, 1 while it is showing a letter.
    // Not readonly: a Behavior cannot attach to one.
    property real peek: rail.peeking ? 1 : 0
    Behavior on peek {
        NumberAnimation { duration: Motion.peek; easing.type: Easing.OutCubic }
    }

    Column {   // clock, top-left, with the date and weather under it
        anchors { left: parent.left; top: parent.top
                  leftMargin: Tokens.space6; topMargin: Tokens.statusbarH + Tokens.space6 }
        spacing: Tokens.space2
        // The clock steps back while the rail is in use, but never disappears.
        opacity: 1 - home.peek * 0.55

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

    // ---- the one column: favourites, or the scrubbed letter ---------------
    Item {
        id: listArea
        anchors { left: parent.left; right: rail.left; bottom: parent.bottom
                  leftMargin: Tokens.space6; rightMargin: Tokens.space3
                  bottomMargin: Tokens.gestureH + Tokens.space2 }
        height: Math.max(favorites.implicitHeight, peekList.implicitHeight)

        Favorites {
            id: favorites
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            apps: home.favorites
            // Favourites slide down and out of the way as the letter arrives.
            opacity: 1 - home.peek
            y: parent.height - implicitHeight + home.peek * Tokens.space6
            visible: opacity > 0.01
            onOpen: (appId) => home.open(appId)
        }

        Column {
            id: peekList
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            spacing: 2
            opacity: home.peek
            visible: opacity > 0.01
            // and the letter's apps rise into their place
            transform: Translate { y: (1 - home.peek) * Tokens.space6 }

            // Which row sits at this y, for the rail's drag-to-open.
            function rowAt(y) {
                const top = header.height + spacing
                if (y < top)
                    return -1
                return Math.floor((y - top) / (Tokens.rowH + spacing))
            }

            Row {
                id: header
                spacing: Tokens.space3
                bottomPadding: Tokens.space2

                Rectangle {
                    width: 32; height: 32
                    radius: Tokens.radiusSm
                    color: Tokens.c.accent
                    Text {
                        anchors.centerIn: parent
                        text: rail.letter
                        color: Tokens.c.onAccent
                        font { family: Tokens.fontFamily
                               pixelSize: Tokens.type.label.size
                               weight: Font.DemiBold }
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    // Count only the apps actually at this letter: the rows
                    // below it belong to the letters that follow.
                    text: {
                        let n = 0
                        for (let i = 0; i < rail.peekApps.length; ++i)
                            if (rail.peekApps[i].letter === rail.letter)
                                ++n
                        return n + (n === 1 ? " app" : " apps")
                    }
                    color: Tokens.c.inkMuted
                    font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size }
                }
            }

            Repeater {
                model: rail.peekApps
                delegate: Rectangle {
                    width: peekList.width
                    height: Tokens.rowH
                    radius: Tokens.radiusSm
                    readonly property bool current: index === rail.activeIndex
                    // Apps after the chosen letter are context: still there,
                    // still tappable, but they do not compete with it.
                    readonly property bool onLetter: !modelData.letter
                                                     || modelData.letter === rail.letter
                    opacity: current || onLetter ? 1 : 0.55
                    color: current ? Tokens.c.accent : "transparent"

                    Row {
                        anchors { left: parent.left; leftMargin: Tokens.space2
                                  right: parent.right
                                  verticalCenter: parent.verticalCenter }
                        spacing: Tokens.space3

                        Item {
                            width: 32; height: 32
                            anchors.verticalCenter: parent.verticalCenter

                            Image {
                                id: peekIcon
                                anchors.fill: parent
                                source: modelData.icon ? "image://icon/" + modelData.icon : ""
                                sourceSize: Qt.size(64, 64)
                                smooth: true
                                asynchronous: true
                                cache: true
                                visible: status === Image.Ready
                            }
                            Rectangle {
                                anchors.fill: parent
                                visible: !peekIcon.visible
                                radius: Tokens.radiusSm
                                color: current ? Tokens.c.onAccent : Tokens.c.tile
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.name.charAt(0).toUpperCase()
                                    color: current ? Tokens.c.accent : Tokens.c.ink
                                    font { family: Tokens.fontFamily
                                           pixelSize: Tokens.type.tag.size
                                           weight: Font.DemiBold }
                                }
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.name
                            elide: Text.ElideRight
                            color: current ? Tokens.c.onAccent : Tokens.c.ink
                            font { family: Tokens.fontFamily
                                   pixelSize: Tokens.type.app.size
                                   weight: Font.Medium }
                        }
                    }

                    // For a lift-then-tap, rather than a drag.
                    MouseArea {
                        anchors.fill: parent
                        enabled: rail.peeking && rail.activeIndex < 0
                        onClicked: {
                            rail.closePeek()
                            home.open(modelData.id)
                        }
                    }
                }
            }
        }
    }

    AppRail {
        id: rail
        anchors { right: parent.right; bottom: parent.bottom
                  bottomMargin: Tokens.gestureH + Tokens.space2 }
        height: Math.min(parent.height * 0.52, implicitHeight)
        letters: home.letters
        peekList: peekList
        // Fill the column, no more: from the bottom of the clock block down to
        // the gesture strip, less the letter header. Measured rather than
        // guessed so it still fits if the type scale or the strip changes.
        peekCapacity: {
            const top = Tokens.statusbarH + Tokens.space6 + Tokens.type.display.size
                      + Tokens.space2 + Tokens.type.body.size + Tokens.space6
            const bottom = Tokens.gestureH + Tokens.space2
            const space = home.height - top - bottom - header.height
            return Math.max(3, Math.floor(space / (Tokens.rowH + 2)))
        }
        onOpen: (appId) => home.open(appId)
    }

    MouseArea {   // tap anywhere else goes back to favourites
        anchors.fill: parent
        enabled: rail.peeking && rail.activeIndex < 0
        z: -1
        onClicked: rail.closePeek()
    }

    MouseArea {   // double tap an empty part of home: screen off
        anchors.fill: parent
        // Behind everything, so a favourite row, the rail and the peek list
        // all get the tap first and this only sees the bare wallpaper. While
        // the rail is peeking the tap above means "go back to favourites".
        z: -2
        enabled: !rail.peeking
        onDoubleClicked: home.sleepRequested()
    }
}
