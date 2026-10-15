import QtQuick

// The shell's on-screen keyboard, in the tile design language: flat keys, no
// rounding, cobalt accent on press.
//
// It types by synthesising key events on the compositor's seat
// (sendUnicodeKeyPressEvent / sendKeyEvent), so the client receives ordinary
// wl_keyboard input and needs no text-input support from us beyond knowing
// when a field is focused. Qt's own text-input-v3 path never reaches its
// input method (see InputMethodBridge in shellservices.h), which is why the
// keyboard does its own thing here.
Item {
    id: kbd

    property color accent: "#0050ef"
    required property var seat          // comp.defaultSeat
    property int mode: 0                // 0 = letters, 1 = numbers/symbols (Item.layer is FINAL, hence mode)
    property bool shift: false

    signal dismissRequested()

    implicitHeight: grid.height + 16
    // Keys are sized from the screen width, not fixed: the panel is 540 dp
    // wide at scale 2 and fixed 32 dp keys left a third of it empty.
    readonly property real keyGap: 4
    readonly property real unit: (width - 2 * keyGap - 9 * keyGap) / 10
    readonly property real keyHeight: 62

    readonly property var letterRows: [
        ["q","w","e","r","t","y","u","i","o","p"],
        ["a","s","d","f","g","h","j","k","l"],
        ["z","x","c","v","b","n","m"]
    ]
    readonly property var symbolRows: [
        ["1","2","3","4","5","6","7","8","9","0"],
        ["@","#","$","%","&","-","_","+","("],
        ["!","\"","'",":",";","/","?"]
    ]

    function send(text) {
        if (!seat || text.length === 0)
            return
        const code = text.charCodeAt(0)
        seat.sendUnicodeKeyPressEvent(code)
        seat.sendUnicodeKeyReleaseEvent(code)
    }
    function sendKey(qtKey) {
        if (!seat)
            return
        seat.sendKeyEvent(qtKey, true)
        seat.sendKeyEvent(qtKey, false)
    }

    Rectangle { anchors.fill: parent; color: "#0d0d0d" }

    Column {
        id: grid
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 8 }
        spacing: 4

        Repeater {
            model: kbd.mode === 0 ? kbd.letterRows : kbd.symbolRows
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 4
                Repeater {
                    model: modelData
                    Key {
                        label: kbd.shift && kbd.mode === 0 ? modelData.toUpperCase() : modelData
                        onActivated: {
                            kbd.send(label)
                            kbd.shift = false
                        }
                    }
                }
            }
        }

        Row {   // shift, mode switch, space, backspace, enter
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: kbd.keyGap

            Key {
                label: kbd.mode === 0 ? "⇧" : "123"
                width: 46
                held: kbd.shift
                onActivated: {
                    if (kbd.mode === 0) kbd.shift = !kbd.shift
                    else kbd.mode = 0
                }
            }
            Key {
                label: kbd.mode === 0 ? "&123" : "abc"
                width: kbd.unit * 1.5
                onActivated: kbd.mode = kbd.mode === 0 ? 1 : 0
            }
            Key {
                label: "space"
                width: kbd.unit * 4 + kbd.keyGap * 3
                onActivated: kbd.send(" ")
            }
            Key {
                label: "⌫"
                width: kbd.unit * 1.5
                onActivated: kbd.sendKey(Qt.Key_Backspace)
            }
            Key {
                label: "↵"
                width: kbd.unit * 1.5
                accentKey: true
                onActivated: kbd.sendKey(Qt.Key_Return)
            }
        }

        Row {   // a way out: a client that keeps input focus never asks us to hide
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: kbd.keyGap
            Key {
                label: "⌄  hide keyboard"
                width: kbd.unit * 5
                height: 34
                onActivated: kbd.dismissRequested()
            }
        }
    }

    // One key. Kept inline so the keyboard is a single file.
    component Key: Rectangle {
        id: key
        property string label: ""
        property bool accentKey: false
        property bool held: false
        signal activated()

        width: kbd.unit
        height: kbd.keyHeight
        color: press.pressed || held ? kbd.accent : (accentKey ? "#1d1d1d" : "#1d1d1d")
        border { color: press.pressed || held ? kbd.accent : "#2a2a2a"; width: 1 }

        Text {
            anchors.centerIn: parent
            color: "white"
            font { pixelSize: key.label.length > 1 ? 14 : 24; weight: Font.Light }
            text: key.label
        }
        MouseArea {
            id: press
            anchors.fill: parent
            onClicked: key.activated()
        }
    }
}
