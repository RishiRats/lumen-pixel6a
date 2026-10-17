import QtQuick

// A banner for a notification that has just arrived: it slides down under the
// status bar, waits, and leaves. Tapping it opens the panel; swiping it up
// sends it away early. Do-not-disturb suppresses banners but not the list.
Item {
    id: banner

    property string appName: ""
    property string summary: ""
    property string body: ""
    property int urgency: 1
    readonly property bool showing: slide > 0.001

    signal opened()
    signal expired()

    property real slide: 0        // 0 hidden, 1 fully down
    visible: showing

    function show(app, title, text, level) {
        appName = app; summary = title; body = text; urgency = level
        slide = 1
        // Critical notifications stay up longer -- they are the ones worth
        // interrupting for.
        life.interval = level === 2 ? 8000 : 4500
        life.restart()
    }

    function hide() {
        life.stop()
        slide = 0
    }

    Timer {
        id: life
        onTriggered: { banner.slide = 0; banner.expired() }
    }

    Behavior on slide {
        NumberAnimation {
            duration: Motion.notice
            easing { type: Easing.Bezier; bezierCurve: [0.2, 0.9, 0.3, 1.15, 1, 1] }
        }
    }

    Rectangle {
        id: card
        anchors { left: parent.left; right: parent.right
                  leftMargin: Tokens.edge; rightMargin: Tokens.edge }
        y: Tokens.statusbarH + Tokens.space2 - (1 - banner.slide) * (height + Tokens.statusbarH)
        height: text.implicitHeight + Tokens.space3 * 2
        radius: Tokens.radiusMd
        color: Tokens.c.panel
        opacity: banner.slide
        border {
            width: banner.urgency === 2 ? Tokens.strokeActive : Tokens.strokeHair
            color: banner.urgency === 2 ? Tokens.c.danger : Tokens.c.border
        }

        Column {
            id: text
            anchors { left: parent.left; right: parent.right; top: parent.top
                      margins: Tokens.space3 }
            spacing: 1

            Text {
                text: banner.appName
                color: Tokens.c.inkMuted
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size }
            }
            Text {
                width: parent.width
                text: banner.summary
                elide: Text.ElideRight
                color: Tokens.c.ink
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.label.size
                       weight: Font.Medium }
            }
            Text {
                width: parent.width
                visible: banner.body !== ""
                text: banner.body
                elide: Text.ElideRight
                maximumLineCount: 2
                wrapMode: Text.WordWrap
                color: Tokens.c.inkMuted
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.body.size }
            }
        }

        MouseArea {
            anchors.fill: parent
            preventStealing: true
            property real startY: 0
            onPressed: (m) => startY = m.y
            onReleased: (m) => {
                if (startY - m.y > 24)
                    banner.hide()          // flicked up: dismiss
                else
                    banner.opened()
            }
        }
    }
}
