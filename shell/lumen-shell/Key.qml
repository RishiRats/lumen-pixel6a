import QtQuick

// One key. Repeats while held, like a real keyboard, and says what it is in
// the shell's own type rather than a glyph nobody has to learn.
Rectangle {
    id: key

    property string label: ""
    property bool small: false      // a word rather than a character
    property bool held: false       // shift, when it is on
    property bool accent: false     // enter

    signal activated()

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

    MouseArea {
        id: press
        anchors.fill: parent
        onPressed: key.activated()
        onPressAndHold: repeater.start()
        onReleased: repeater.stop()
        onCanceled: repeater.stop()
    }

    Timer {
        id: repeater
        interval: 90
        repeat: true
        onTriggered: key.activated()
    }
}
