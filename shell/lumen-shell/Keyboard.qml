import QtQuick

// The shell's own on-screen keyboard.
//
// It types by synthesising key events on the compositor's seat, so the client
// receives ordinary wl_keyboard input and needs no text-input support from us
// beyond knowing when a field is focused (InputMethodBridge in
// shellservices.h, DECISIONS 031). Being part of the shell is also what keeps
// keystrokes out of any other process (docs/SECURITY.md).
//
// Two pages, and both of them have a full stop -- the first keyboard did not,
// which was the owner's first complaint about it.
Item {
    id: kbd

    required property var seat          // comp.defaultSeat
    property int page: 0                // 0 letters, 1 symbols
    property bool shift: false

    signal dismissRequested()

    readonly property real gap: 5
    readonly property real unit: (width - gap * 11) / 10
    readonly property real keyH: 54

    implicitHeight: rows.implicitHeight + Tokens.space3 * 2 + Tokens.gestureH

    readonly property var letterRows: [
        ["q","w","e","r","t","y","u","i","o","p"],
        ["a","s","d","f","g","h","j","k","l"],
        ["z","x","c","v","b","n","m"]
    ]
    readonly property var symbolRows: [
        ["1","2","3","4","5","6","7","8","9","0"],
        ["@","#","$","_","&","-","+","(",")"],
        ["*","\"","'",":",";","!","?"]
    ]

    function send(text) {
        if (!seat || text.length === 0)
            return
        const out = kbd.shift ? text.toUpperCase() : text
        const code = out.charCodeAt(0)
        seat.sendUnicodeKeyPressEvent(code)
        seat.sendUnicodeKeyReleaseEvent(code)
        if (kbd.shift)
            kbd.shift = false          // one capital, like every phone keyboard
    }

    function sendKey(qtKey) {
        if (!seat)
            return
        seat.sendKeyEvent(qtKey, true)
        seat.sendKeyEvent(qtKey, false)
    }

    Rectangle {
        anchors.fill: parent
        color: Tokens.c.panel
        border { color: Tokens.c.border; width: Tokens.strokeHair }

        Column {
            id: rows
            anchors { left: parent.left; right: parent.right; top: parent.top
                      margins: Tokens.space3 }
            spacing: kbd.gap

            Repeater {
                model: kbd.page === 0 ? kbd.letterRows : kbd.symbolRows
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: kbd.gap

                    Repeater {
                        model: modelData
                        Key {
                            width: kbd.unit
                            height: kbd.keyH
                            label: kbd.page === 0 && kbd.shift
                                   ? modelData.toUpperCase() : modelData
                            onActivated: kbd.send(modelData)
                        }
                    }
                }
            }

            Row {   // shift, the letters' last row width, backspace
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: kbd.gap

                Key {
                    width: kbd.unit * 1.5 + kbd.gap / 2
                    height: kbd.keyH
                    label: "shift"
                    small: true
                    held: kbd.shift
                    onActivated: kbd.shift = !kbd.shift
                }
                Key {
                    width: kbd.unit * 1.2
                    height: kbd.keyH
                    label: ","
                    onActivated: kbd.send(",")
                }
                Key {
                    width: kbd.unit * 3.6
                    height: kbd.keyH
                    label: "space"
                    small: true
                    onActivated: kbd.send(" ")
                }
                Key {
                    width: kbd.unit * 1.2
                    height: kbd.keyH
                    label: "."
                    onActivated: kbd.send(".")
                }
                Key {
                    width: kbd.unit * 1.5 + kbd.gap / 2
                    height: kbd.keyH
                    label: "back"
                    small: true
                    onActivated: kbd.sendKey(Qt.Key_Backspace)
                }
            }

            Row {   // page, enter, hide
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: kbd.gap

                Key {
                    width: kbd.unit * 2
                    height: kbd.keyH
                    label: kbd.page === 0 ? "?123" : "abc"
                    small: true
                    onActivated: { kbd.page = kbd.page === 0 ? 1 : 0; kbd.shift = false }
                }
                Key {
                    width: kbd.unit * 1.5
                    height: kbd.keyH
                    label: "/"
                    onActivated: kbd.send("/")
                }
                Key {
                    width: kbd.unit * 3
                    height: kbd.keyH
                    label: "enter"
                    small: true
                    accent: true
                    onActivated: kbd.sendKey(Qt.Key_Return)
                }
                Key {
                    width: kbd.unit * 2
                    height: kbd.keyH
                    label: "hide"
                    small: true
                    onActivated: kbd.dismissRequested()
                }
            }
        }
    }
}
