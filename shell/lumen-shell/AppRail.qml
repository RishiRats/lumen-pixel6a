import QtQuick

// The A-Z rail on home's right edge, worked the way Niagara's is: put a thumb
// on it and home's favourites give way to the apps at that letter in the same
// column, so the two lists are one surface rather than a panel over a panel.
// Slide up and down to change letter, slide left onto a row and let go to
// open it, or lift and tap -- the list stays until something is chosen.
//
// The list does not stop at the chosen letter. It starts there and carries on
// down the alphabet until the column is full, because a letter with one app
// used to give one row and a screen of nothing; the letter you picked heads
// the list and the rest is context you can still reach without re-scrubbing.
Item {
    id: rail

    property var letters: []
    property bool peeking: false
    property string letter: ""
    property var peekApps: []
    property int activeIndex: -1      // row under the finger, -1 while on the rail
    // How many rows the column has space for; Home measures it and sets it.
    property int peekCapacity: 8

    // The list that replaces the favourites. Home hands it over so a drag off
    // the rail can be hit-tested against the rows without the list needing a
    // grab of its own: while a finger is down the rail owns the events.
    property Item peekList: null

    signal open(string appId)
    signal peekChanged(bool open)

    width: 50                      // the touch strip; the pill itself is rail-w
    implicitHeight: pill.implicitHeight

    function closePeek() {
        if (!peeking)
            return
        peeking = false
        activeIndex = -1
        peekChanged(false)
    }

    Rectangle {
        id: pill
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: Tokens.railW        // 28
        implicitHeight: column.implicitHeight + Tokens.space2 * 2
        height: implicitHeight
        radius: width / 2
        color: Tokens.c.panel
        border { color: Tokens.c.border; width: Tokens.strokeHair }

        // The rail itself leans out a little while it is being used, so the
        // thumb has something to feel its way along.
        scale: rail.peeking ? 1.08 : 1
        transformOrigin: Item.Right
        Behavior on scale { NumberAnimation { duration: Motion.peek; easing.type: Easing.OutCubic } }

        Column {
            id: column
            anchors.centerIn: parent
            spacing: 2

            Repeater {
                model: rail.letters
                Text {
                    width: pill.width
                    horizontalAlignment: Text.AlignHCenter
                    readonly property bool current: rail.peeking && rail.letter === modelData
                    text: modelData
                    color: current ? Tokens.c.accent : Tokens.c.inkMuted
                    font { family: Tokens.fontFamily
                           pixelSize: Tokens.type.tag.size
                           weight: current ? Font.DemiBold : Font.Medium }
                    // The letter under the thumb leans out further still.
                    scale: current ? 1.35 : 1
                    Behavior on scale {
                        NumberAnimation { duration: Motion.quick; easing.type: Easing.OutCubic }
                    }
                }
            }
        }
    }

    MouseArea {
        id: scrub
        anchors.fill: parent
        preventStealing: true        // keep the grab when the finger slides off

        function letterAt(y) {
            const local = y - pill.y - Tokens.space2
            const step = column.implicitHeight / Math.max(1, rail.letters.length)
            const index = Math.floor(local / step)
            return rail.letters[Math.max(0, Math.min(rail.letters.length - 1, index))] || ""
        }

        // Which row of the peek list the finger is over, or -1 when it is
        // still on the rail.
        function rowAt(x, y) {
            if (!rail.peekList || x > rail.width * 0.4)
                return -1
            const p = rail.peekList.mapFromItem(rail, x, y)
            if (p.x < 0 || p.x > rail.peekList.width)
                return -1
            const index = rail.peekList.rowAt(p.y)
            return (index >= 0 && index < rail.peekApps.length) ? index : -1
        }

        function scrubTo(x, y) {
            const row = rowAt(x, y)
            if (row >= 0) {
                rail.activeIndex = row       // the finger has moved onto the list
                return
            }
            rail.activeIndex = -1

            const letter = scrub.letterAt(y)
            if (letter === "")
                return
            if (letter !== rail.letter) {
                rail.letter = letter
                rail.peekApps = appModel.appsFromLetter(letter, rail.peekCapacity)
            }
            if (!rail.peeking) {
                rail.peeking = true
                rail.peekChanged(true)
            }
        }

        onPressed: (m) => scrubTo(m.x, m.y)
        onPositionChanged: (m) => scrubTo(m.x, m.y)
        onReleased: (m) => {
            // Let go over a row and it opens; let go on the rail and the list
            // stays up to be tapped.
            if (rail.activeIndex >= 0 && rail.activeIndex < rail.peekApps.length) {
                const app = rail.peekApps[rail.activeIndex]
                rail.closePeek()
                rail.open(app.id)
            }
        }
        onCanceled: rail.activeIndex = -1
    }
}
