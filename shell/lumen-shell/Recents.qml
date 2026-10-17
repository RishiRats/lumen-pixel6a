import QtQuick

// Recents. Not one of the handoff's ten screens -- the owner asked for it --
// so it follows the same rules as the rest: a bottom-anchored panel, newest at
// the bottom nearest the thumb, rofi-style selection, mono type, no blur.
Item {
    id: recents

    property ListModel apps                 // the compositor's open toplevels
    property int current: -1

    signal activate(int index)
    signal closeApp(int index)
    signal home()


    Rectangle {
        id: panel
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                  leftMargin: Tokens.edge; rightMargin: Tokens.edge
                  bottomMargin: Tokens.gestureH }
        height: Math.min(parent.height * 0.6, content.implicitHeight + Tokens.space4 * 2)
        radius: Tokens.radiusLg
        color: Tokens.c.panel
        border { color: Tokens.c.border; width: 1 }

        Column {
            id: content
            anchors { fill: parent; margins: Tokens.space4 }
            spacing: Tokens.space2

            Text {
                text: recents.apps && recents.apps.count > 0 ? "Open apps" : "Nothing open"
                color: Tokens.c.inkMuted
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size
                       letterSpacing: 1 }
            }

            ListView {
                width: parent.width
                height: Math.min(recents.height * 0.4, Math.max(0, contentHeight))
                clip: true
                verticalLayoutDirection: ListView.BottomToTop   // newest nearest the thumb
                model: recents.apps
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: row
                    width: ListView.view.width
                    // A window the shell has put away keeps running but is not
                    // listed (see closeApp in Main.qml).
                    visible: !model.hidden
                    height: model.hidden ? 0 : Tokens.rowH
                    radius: Tokens.radiusSm

                    // Swipe a card aside to close it. The row follows the
                    // finger and fades with the distance; let go past a third
                    // of the width and it carries on off the edge.
                    property real slide: 0
                    x: slide
                    opacity: 1 - Math.min(1, Math.abs(slide) / (width * 0.6))
                    Behavior on slide {
                        enabled: !rowPress.dragging
                        NumberAnimation { duration: Motion.peek; easing.type: Easing.OutCubic }
                    }

                    readonly property bool selected: index === recents.current
                    color: selected ? Tokens.c.accent
                                    : (rowPress.pressed ? Tokens.c.tilePress : Tokens.c.tile)

                    readonly property string appId: (model.surf && model.surf.toplevel)
                                                    ? model.surf.toplevel.appId : ""
                    readonly property string title: (model.surf && model.surf.toplevel
                                                     && model.surf.toplevel.title)
                                                    ? model.surf.toplevel.title : appId

                    Row {
                        anchors { left: parent.left; leftMargin: Tokens.space2
                                  right: closeButton.left; rightMargin: Tokens.space2
                                  verticalCenter: parent.verticalCenter }
                        spacing: Tokens.space3

                        Image {
                            width: 26; height: 26
                            anchors.verticalCenter: parent.verticalCenter
                            source: appId ? "image://icon/" + appId : ""
                            sourceSize: Qt.size(52, 52)
                            smooth: true
                            asynchronous: true
                            cache: true
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: title || "Untitled"
                            elide: Text.ElideRight
                            color: selected ? Tokens.c.onAccent : Tokens.c.ink
                            font { family: Tokens.fontFamily
                                   pixelSize: Tokens.type.app.size
                                   weight: Font.Medium }
                        }
                    }

                    MouseArea {
                        id: rowPress
                        anchors { left: parent.left; top: parent.top; bottom: parent.bottom
                                  right: closeButton.left }
                        preventStealing: true

                        property real startX: 0
                        property bool dragging: false
                        readonly property bool active: dragging

                        // The row follows the finger, and this MouseArea moves
                        // with it, so a plain m.x stays put while the card
                        // slides. Measure against the row's own offset instead.
                        onPressed: (m) => { startX = m.x + row.slide; dragging = false }
                        onPositionChanged: (m) => {
                            const dx = m.x + row.slide - startX
                            if (!dragging && Math.abs(dx) > 8)
                                dragging = true
                            if (dragging)
                                row.slide = dx
                        }
                        onReleased: (m) => {
                            if (!dragging) {
                                recents.activate(index)
                            } else if (Math.abs(row.slide) > row.width * 0.35) {
                                // far enough: see it off the edge, then close
                                row.slide = row.slide > 0 ? row.width : -row.width
                                closeAfterSlide.start()
                            } else {
                                row.slide = 0
                            }
                            dragging = false
                        }
                        onCanceled: { row.slide = 0; dragging = false }
                    }

                    Timer {
                        id: closeAfterSlide
                        interval: 150
                        onTriggered: recents.closeApp(index)
                    }

                    Rectangle {   // close
                        id: closeButton
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter
                                  rightMargin: Tokens.space1 }
                        width: Tokens.touchMin - 8
                        height: Tokens.touchMin - 8
                        radius: width / 2
                        color: closePress.pressed ? Tokens.c.tilePress : "transparent"

                        Icon {
                            anchors.centerIn: parent
                            width: 16; height: 16
                            name: "close"
                            color: selected ? Tokens.c.onAccent : Tokens.c.inkMuted
                        }

                        MouseArea {
                            id: closePress
                            anchors.fill: parent
                            onClicked: recents.closeApp(index)
                        }
                    }
                }
            }

            Rectangle {   // the way back to home, as a row like everything else
                width: parent.width
                height: Tokens.rowH
                radius: Tokens.radiusSm
                color: homePress.pressed ? Tokens.c.tilePress : Tokens.c.tile

                // No icon: the built-in set has no "home" glyph and the brand
                // book allows no others.
                Text {
                    anchors.centerIn: parent
                    text: "Home"
                    color: Tokens.c.ink
                    font { family: Tokens.fontFamily
                           pixelSize: Tokens.type.label.size
                           weight: Font.Medium }
                }
                MouseArea { id: homePress; anchors.fill: parent; onClicked: recents.home() }
            }
        }
    }
}
