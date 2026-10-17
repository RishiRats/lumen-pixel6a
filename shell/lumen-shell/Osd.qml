import QtQuick

// The on-screen display: the handoff's screen 05. A pill under the status bar
// that says what a hardware key just did and gets out of the way again.
Item {
    id: osd

    property string glyph: "volume"
    property string label: "Volume"
    property int value: 0            // 0..100
    property bool unavailable: false // shown, but nothing is behind it

    property real shown: 0           // 0 hidden, 1 up
    visible: shown > 0.001

    function show(glyph, label, value, unavailable) {
        osd.glyph = glyph
        osd.label = label
        osd.value = value
        osd.unavailable = unavailable === true
        osd.shown = 1
        life.restart()
    }

    Timer {
        id: life
        interval: Motion.osdHold
        onTriggered: osd.shown = 0
    }

    Behavior on shown {
        NumberAnimation { duration: Motion.notice; easing.type: Easing.OutCubic }
    }

    Rectangle {
        id: pill
        // Positioned by hand, not anchored to the top: an explicit y and a
        // top anchor fight, and the loser was the whole pill (invisible).
        anchors { right: parent.right; rightMargin: Tokens.edge }
        width: Math.min(parent.width * 0.62, 260)
        height: row.implicitHeight + Tokens.space3 * 2
        radius: Tokens.radiusMd
        color: Tokens.c.panel
        border { color: Tokens.c.border; width: Tokens.strokeHair }
        opacity: osd.shown
        // It drops in from under the status bar rather than appearing.
        y: (Tokens.statusbarH + Tokens.space2) - (1 - osd.shown) * Tokens.space6

        Row {
            id: row
            anchors { left: parent.left; right: parent.right
                      verticalCenter: parent.verticalCenter
                      leftMargin: Tokens.space4; rightMargin: Tokens.space4 }
            spacing: Tokens.space3

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 28; height: 28
                name: osd.glyph
                color: osd.unavailable ? Tokens.c.inkMuted : Tokens.c.accent
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 28 - Tokens.space3
                spacing: Tokens.space2

                Text {
                    text: osd.unavailable
                          ? osd.label + " : unavailable"
                          : osd.label + " : " + osd.value + "%"
                    color: Tokens.c.ink
                    font { family: Tokens.fontFamily
                           pixelSize: Tokens.type.label.size
                           weight: Font.Medium }
                }

                Rectangle {   // the level
                    width: parent.width
                    height: 6
                    radius: height / 2
                    color: Tokens.c.tile

                    Rectangle {
                        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                        width: parent.width * (osd.unavailable
                                               ? 0 : Math.max(0, Math.min(100, osd.value)) / 100)
                        radius: parent.radius
                        color: Tokens.c.accent
                        Behavior on width { NumberAnimation { duration: Motion.quick } }
                    }
                }
            }
        }
    }
}
