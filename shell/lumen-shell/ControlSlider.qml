import QtQuick

// A control-panel slider: glyph, track, percentage. Dragging anywhere on the
// track moves it, since a 10px handle is no touch target.
Item {
    id: slider

    property string glyph: ""
    property int value: 0
    property int minimum: 0
    property int maximum: 100

    signal moved(int value)

    readonly property real disabledOpacity: 0.4

    implicitHeight: Math.max(Tokens.touchMin, 32)

    Icon {
        id: glyphIcon
        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
        width: 22; height: 22
        name: slider.glyph
        color: slider.enabled ? Tokens.c.ink : Tokens.c.inkMuted
        opacity: slider.enabled ? 1 : slider.disabledOpacity
    }

    Text {
        id: readout
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: 58
        horizontalAlignment: Text.AlignRight
        text: slider.enabled ? slider.value + "%" : "--"
        color: Tokens.c.inkMuted
        font { family: Tokens.fontFamily; pixelSize: Tokens.type.label.size }
    }

    Item {
        id: track
        anchors { left: glyphIcon.right; leftMargin: Tokens.space3
                  right: readout.left; rightMargin: Tokens.space3
                  verticalCenter: parent.verticalCenter }
        height: Tokens.touchMin
        opacity: slider.enabled ? 1 : slider.disabledOpacity

        readonly property real span: Math.max(1, slider.maximum - slider.minimum)
        readonly property real fraction: Math.max(0, Math.min(1,
            (slider.value - slider.minimum) / span))

        Rectangle {
            id: groove
            anchors { left: parent.left; right: parent.right
                      verticalCenter: parent.verticalCenter }
            height: 6
            radius: height / 2
            color: Tokens.c.tile

            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: parent.width * track.fraction
                radius: parent.radius
                color: slider.enabled ? Tokens.c.accent : Tokens.c.inkMuted
            }
        }

        Rectangle {
            x: groove.width * track.fraction - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: 26; height: 26
            radius: width / 2
            color: slider.enabled ? Tokens.c.accent : Tokens.c.inkMuted
            border { color: Tokens.c.panel; width: 2 }
        }

        MouseArea {
            anchors.fill: parent
            enabled: slider.enabled
            preventStealing: true
            onPressed: (m) => set(m.x)
            onPositionChanged: (m) => { if (pressed) set(m.x) }

            function set(x) {
                const f = Math.max(0, Math.min(1, x / Math.max(1, groove.width)))
                slider.moved(Math.round(slider.minimum + f * track.span))
            }
        }
    }
}
