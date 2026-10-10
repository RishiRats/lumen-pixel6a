import QtQuick

// One start-screen tile, filled from the installed app's .desktop entry.
// `turn` (0..1) drives the turnstile: the tile swings away around the left
// edge of the screen, like a page on a hinge.
Rectangle {
    id: tile

    property string appId
    property string size: "medium"     // "small" 1x1 · "medium" 2x2 · "wide" 4x2
    property int order: 0              // stagger position (row), top first
    property real turn: 0
    property bool editing: false
    readonly property var info: appModel.get(appId)
    readonly property bool isClock: appId === "org.gnome.clocks"

    signal activated()
    signal unpinRequested()
    signal resizeRequested()
    signal editRequested()

    color: "#0050ef"
    opacity: 1 - turn * 0.6

    transform: [
        Rotation {
            origin.x: -tile.x - (tile.parent ? tile.parent.x : 0)   // hinge on screen edge
            origin.y: tile.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: tile.turn * -90
        },
        Scale {   // tilt on press; shrink slightly while being edited
            origin.x: tile.width / 2; origin.y: tile.height / 2
            xScale: area.pressed ? 0.96 : tile.editing ? 0.92 : 1
            yScale: xScale
            Behavior on xScale { NumberAnimation { duration: 80 } }
        }
    ]

    Image {   // white symbolic icon, the tile look
        visible: !tile.isClock
        anchors.centerIn: parent
        anchors.verticalCenterOffset: tile.size === "small" ? 0 : -8
        readonly property int px: tile.size === "small" ? 40 : 64
        width: px; height: px
        sourceSize: Qt.size(px, px)
        source: tile.info.icon ? "image://icon/" + tile.info.icon + "/white" : ""
        smooth: true
    }

    Text {   // live tile: system clock
        id: clockText
        visible: tile.isClock
        color: "white"
        font { pixelSize: tile.size === "wide" ? 64 : tile.size === "medium" ? 44 : 18; weight: Font.Light }
        anchors { left: parent.left; top: parent.top; margins: 10 }
        Timer {
            interval: 1000; running: tile.isClock; repeat: true; triggeredOnStart: true
            onTriggered: clockText.text = Qt.formatTime(new Date(), "hh:mm")
        }
    }

    Text {
        visible: tile.size !== "small"
        text: tile.info.name ?? tile.appId
        color: "white"
        font.pixelSize: 14
        elide: Text.ElideRight
        width: parent.width - 16
        anchors { left: parent.left; bottom: parent.bottom; margins: 8 }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        pressAndHoldInterval: 450
        onClicked: tile.editing ? tile.editRequested() : tile.activated()
        onPressAndHold: tile.editRequested()
    }

    // edit mode: unpin (top right) and resize (bottom right), like WP
    component EditButton: Rectangle {
        property alias glyph: g.text
        signal tapped()
        width: 30; height: 30; radius: 15
        color: "white"
        visible: tile.editing
        z: 2
        Text { id: g; anchors.centerIn: parent; color: "black"; font.pixelSize: 16 }
        MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: parent.tapped() }
    }
    EditButton { glyph: "✕"; anchors { right: parent.right; top: parent.top; margins: -8 } onTapped: tile.unpinRequested() }
    EditButton { glyph: "⤡"; anchors { right: parent.right; bottom: parent.bottom; margins: -8 } onTapped: tile.resizeRequested() }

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
