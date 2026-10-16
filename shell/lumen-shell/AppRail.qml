import QtQuick

// The slim A-Z rail on home's right edge. Scrub it to peek at a letter's apps
// without leaving home; lift and the peek stays until you tap an app or
// anywhere else.
Item {
    id: rail

    property var letters: []
    property bool peeking: false
    property string letter: ""
    property var peekApps: []

    signal open(string appId)
    signal peekChanged(bool open)

    width: 50                      // the touch strip; the pill itself is rail-w
    implicitHeight: pill.implicitHeight

    Rectangle {
        id: pill
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: Tokens.railW        // 28
        implicitHeight: column.implicitHeight + Tokens.space2 * 2
        height: implicitHeight
        radius: width / 2
        color: Tokens.c.panel
        border { color: Tokens.c.border; width: 1 }

        Column {
            id: column
            anchors.centerIn: parent
            spacing: 2

            Repeater {
                model: rail.letters
                Text {
                    width: pill.width
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    color: (rail.peeking && rail.letter === modelData)
                           ? Tokens.c.accent : Tokens.c.inkMuted
                    font { family: Tokens.fontFamily
                           pixelSize: Tokens.type.tag.size
                           weight: (rail.peeking && rail.letter === modelData)
                                   ? Font.DemiBold : Font.Medium }
                    // The letter under the thumb leans out slightly.
                    scale: (rail.peeking && rail.letter === modelData) ? 1.25 : 1
                    Behavior on scale { NumberAnimation { duration: 120 } }
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        preventStealing: true

        function letterAt(y) {
            const local = y - pill.y - Tokens.space2
            const step = column.implicitHeight / Math.max(1, rail.letters.length)
            const index = Math.floor(local / step)
            return rail.letters[Math.max(0, Math.min(rail.letters.length - 1, index))] || ""
        }
        function show(y) {
            const letter = letterAt(y)
            if (letter === "")
                return
            if (letter !== rail.letter || !rail.peeking) {
                rail.letter = letter
                rail.peekApps = appModel.appsForLetter(letter)
            }
            if (!rail.peeking) {
                rail.peeking = true
                rail.peekChanged(true)
            }
        }

        onPressed: (m) => show(m.y)
        onPositionChanged: (m) => show(m.y)
    }
}
