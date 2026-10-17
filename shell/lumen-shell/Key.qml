import QtQuick

// One key. Holding a key that has alternates opens them above it (the owner's
// "droplets"): slide onto one and let go to type it. Keys without alternates
// repeat while held instead, which is what backspace is for.
Rectangle {
    id: key

    property string label: ""
    property bool small: false      // a word rather than a character
    property bool held: false       // shift, when it is on
    property bool accent: false     // enter
    property var alternates: []     // extra characters, shown on a long press
    property bool repeats: false    // hold to repeat (backspace)

    signal activated()
    signal alternatePicked(string character)
    // The keyboard draws the popup, because a key cannot draw outside itself.
    signal alternatesOpened(Item origin, var characters)
    signal alternatesMoved(real sceneX)
    signal alternatesClosed(bool pick)

    radius: Tokens.radiusSm
    color: held || accent ? Tokens.c.accent
                          : (press.pressed ? Tokens.c.tilePress : Tokens.c.tile)

    Text {
        anchors.centerIn: parent
        text: key.label
        color: key.held || key.accent ? Tokens.c.onAccent : Tokens.c.ink
        font {
            family: Tokens.fontFamily
            pixelSize: key.small ? Tokens.type.tag.size : Tokens.type.title.size
            weight: Font.Medium
        }
    }

    // A hint that there is more under this key, as every phone keyboard has.
    Text {
        visible: key.alternates.length > 0 && !key.small
        anchors { right: parent.right; top: parent.top
                  rightMargin: 4; topMargin: 2 }
        text: key.alternates[0]
        color: Tokens.c.inkMuted
        font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size - 2 }
    }

    property bool showingAlternates: false

    MouseArea {
        id: press
        anchors.fill: parent
        preventStealing: true

        onPressed: {
            if (!key.repeats)
                key.activated()      // type on press: it feels immediate
        }
        onPressAndHold: {
            if (key.alternates.length > 0) {
                key.showingAlternates = true
                key.alternatesOpened(key, key.alternates)
            } else if (key.repeats) {
                repeater.start()
            }
        }
        onPositionChanged: (m) => {
            if (key.showingAlternates)
                key.alternatesMoved(key.mapToItem(null, m.x, m.y).x)
        }
        onReleased: {
            repeater.stop()
            if (key.showingAlternates) {
                key.showingAlternates = false
                key.alternatesClosed(true)
            } else if (key.repeats) {
                key.activated()      // a plain tap on a repeating key
            }
        }
        onCanceled: {
            repeater.stop()
            if (key.showingAlternates) {
                key.showingAlternates = false
                key.alternatesClosed(false)
            }
        }
    }

    Timer {
        id: repeater
        interval: 90
        repeat: true
        onTriggered: key.activated()
    }
}
