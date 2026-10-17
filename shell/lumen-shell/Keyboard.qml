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

    // What hides under a key on a long press. Accents for letters, and the
    // punctuation that will not fit on two pages.
    readonly property var extras: ({
        "a": ["à", "á", "â", "ä", "ã", "å"],
        "c": ["ç", "ć", "č"],
        "e": ["è", "é", "ê", "ë", "ē"],
        "i": ["ì", "í", "î", "ï", "ī"],
        "n": ["ñ", "ń"],
        "o": ["ò", "ó", "ô", "ö", "õ", "ø"],
        "s": ["ß", "ś", "š"],
        "u": ["ù", "ú", "û", "ü", "ū"],
        "y": ["ÿ", "ý"],
        "z": ["ž", "ź"],
        ".": [",", "?", "!", ";", ":", "…"],
        ",": ["'", "\"", "-"],
        "/": ["\\", "|", "~"],
        "-": ["–", "—", "_"],
        "1": ["¹", "½"],
        "2": ["²"],
        "3": ["³"],
        "0": ["°"],
        "$": ["€", "£", "¥", "₹", "¢"],
        "?": ["¿"],
        "!": ["¡"]
    })

    function extrasFor(ch) {
        return extras[ch] !== undefined ? extras[ch] : []
    }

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

    // Ctrl+<key>, for the clipboard row.
    function sendCtrl(qtKey) {
        if (!seat)
            return
        seat.sendKeyEvent(Qt.Key_Control, true)
        seat.sendKeyEvent(qtKey, true)
        seat.sendKeyEvent(qtKey, false)
        seat.sendKeyEvent(Qt.Key_Control, false)
    }

    function sendKey(qtKey) {
        if (!seat)
            return
        seat.sendKeyEvent(qtKey, true)
        seat.sendKeyEvent(qtKey, false)
    }

    // The droplets: a key's alternates, above the key, picked by sliding.
    Item {
        id: droplets
        anchors.fill: parent
        z: 10
        visible: characters.length > 0

        property var characters: []
        property int chosen: 0
        property real originX: 0
        property real originY: 0

        function open(origin, list) {
            characters = list
            chosen = 0
            const p = origin.mapToItem(kbd, 0, 0)
            originX = p.x + origin.width / 2
            originY = p.y
        }

        function track(sceneX) {
            if (characters.length === 0)
                return
            const local = kbd.mapFromItem(null, sceneX, 0).x
            const left = bubble.x
            const index = Math.floor((local - left) / dropWidth)
            chosen = Math.max(0, Math.min(characters.length - 1, index))
        }

        function close(pick) {
            if (pick && characters.length > 0)
                kbd.send(characters[chosen])
            characters = []
        }

        readonly property real dropWidth: kbd.unit * 1.05

        Rectangle {
            id: bubble
            width: droplets.characters.length * droplets.dropWidth + Tokens.space2
            height: kbd.keyH + Tokens.space2
            // Kept on screen even for a key at the edge.
            x: Math.max(Tokens.space2,
                        Math.min(kbd.width - width - Tokens.space2,
                                 droplets.originX - width / 2))
            y: droplets.originY - height - Tokens.space2
            radius: Tokens.radiusMd
            color: Tokens.c.panel
            border { color: Tokens.c.accent; width: Tokens.strokeHair }

            Row {
                anchors.centerIn: parent
                spacing: 0
                Repeater {
                    model: droplets.characters
                    Rectangle {
                        width: droplets.dropWidth
                        height: kbd.keyH
                        radius: Tokens.radiusSm
                        color: index === droplets.chosen ? Tokens.c.accent : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: modelData
                            color: index === droplets.chosen ? Tokens.c.onAccent : Tokens.c.ink
                            font { family: Tokens.fontFamily
                                   pixelSize: Tokens.type.title.size
                                   weight: Font.Medium }
                        }
                    }
                }
            }
        }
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

            Row {   // the clipboard, which a phone keyboard has no other room for
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: kbd.gap

                Key {
                    width: kbd.unit * 2.4
                    height: kbd.keyH * 0.72
                    label: "select all"
                    small: true
                    onActivated: kbd.sendCtrl(Qt.Key_A)
                }
                Key {
                    width: kbd.unit * 1.8
                    height: kbd.keyH * 0.72
                    label: "cut"
                    small: true
                    onActivated: kbd.sendCtrl(Qt.Key_X)
                }
                Key {
                    width: kbd.unit * 1.8
                    height: kbd.keyH * 0.72
                    label: "copy"
                    small: true
                    onActivated: kbd.sendCtrl(Qt.Key_C)
                }
                Key {
                    width: kbd.unit * 1.8
                    height: kbd.keyH * 0.72
                    label: "paste"
                    small: true
                    onActivated: kbd.sendCtrl(Qt.Key_V)
                }
                Key {
                    width: kbd.unit * 1.8
                    height: kbd.keyH * 0.72
                    label: "undo"
                    small: true
                    onActivated: kbd.sendCtrl(Qt.Key_Z)
                }
            }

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
                            alternates: kbd.extrasFor(modelData)
                            onActivated: kbd.send(modelData)
                            onAlternatesOpened: (origin, characters) =>
                                droplets.open(origin, characters)
                            onAlternatesMoved: (sceneX) => droplets.track(sceneX)
                            onAlternatesClosed: (pick) => droplets.close(pick)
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
                    alternates: kbd.extrasFor(",")
                    onActivated: kbd.send(",")
                    onAlternatesOpened: (origin, characters) => droplets.open(origin, characters)
                    onAlternatesMoved: (sceneX) => droplets.track(sceneX)
                    onAlternatesClosed: (pick) => droplets.close(pick)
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
                    alternates: kbd.extrasFor(".")
                    onActivated: kbd.send(".")
                    onAlternatesOpened: (origin, characters) => droplets.open(origin, characters)
                    onAlternatesMoved: (sceneX) => droplets.track(sceneX)
                    onAlternatesClosed: (pick) => droplets.close(pick)
                }
                Key {
                    width: kbd.unit * 1.5 + kbd.gap / 2
                    height: kbd.keyH
                    label: "back"
                    small: true
                    repeats: true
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
                    alternates: kbd.extrasFor("/")
                    onActivated: kbd.send("/")
                    onAlternatesOpened: (origin, characters) => droplets.open(origin, characters)
                    onAlternatesMoved: (sceneX) => droplets.track(sceneX)
                    onAlternatesClosed: (pick) => droplets.close(pick)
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
