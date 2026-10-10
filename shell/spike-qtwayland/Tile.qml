import QtQuick

// One start-screen tile. `turn` (0..1) drives the turnstile: the tile swings
// away around the left edge of the screen, like a page on a hinge.
Rectangle {
    id: tile

    property string label
    property var command: []
    property int order: 0          // stagger position, top-left first
    property real turn: 0
    property alias content: slot.data
    signal activated()

    color: "#0050ef"
    opacity: 1 - turn * 0.6

    transform: [
        Rotation {
            origin.x: -tile.x - (tile.parent ? tile.parent.x : 0) // hinge on screen edge
            origin.y: tile.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: tile.turn * -90
        },
        // tilt on press
        Scale {
            origin.x: tile.width / 2; origin.y: tile.height / 2
            xScale: area.pressed ? 0.96 : 1; yScale: xScale
            Behavior on xScale { NumberAnimation { duration: 80 } }
        }
    ]

    Item { id: slot; anchors.fill: parent }

    Text {
        text: tile.label
        color: "white"
        font.pixelSize: 14
        anchors { left: parent.left; bottom: parent.bottom; margins: 8 }
    }

    MouseArea { id: area; anchors.fill: parent; onClicked: tile.activated() }

    SequentialAnimation {
        id: outAnim
        PauseAnimation { duration: tile.order * 45 }
        NumberAnimation { target: tile; property: "turn"; to: 1; duration: 220; easing.type: Easing.InQuad }
    }
    SequentialAnimation {
        id: inAnim
        PauseAnimation { duration: tile.order * 45 }
        NumberAnimation { target: tile; property: "turn"; to: 0; duration: 260; easing.type: Easing.OutQuad }
    }
    function swingOut() { inAnim.stop(); outAnim.restart() }
    function swingIn() { outAnim.stop(); inAnim.restart() }
}
