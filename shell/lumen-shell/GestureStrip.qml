import QtQuick

// The bottom edge, split in thirds: swipe up from the left for the control
// panel, the centre for the launcher, the right for notifications. The third
// in use lights in accent. Everything in Lumen Shell comes from the bottom.
Item {
    id: strip

    height: Tokens.gestureH

    // "none" | "controls" | "launcher" | "notifications"
    property string active: "none"

    signal swipeStarted(string which)
    signal swipeMoved(string which, real progress)   // 0..1 up the screen
    signal swipeFinished(string which, real progress)

    Row {
        anchors.fill: parent
        Repeater {
            model: [
                { key: "controls",      wide: false },
                { key: "launcher",      wide: true },
                { key: "notifications", wide: false }
            ]
            Item {
                width: strip.width / 3
                height: strip.height

                readonly property bool lit: strip.active === modelData.key

                Rectangle {
                    anchors.centerIn: parent
                    width: modelData.wide ? 96 : 28
                    height: 4
                    radius: height / 2
                    color: parent.lit ? Tokens.c.accent : Tokens.c.ink
                    opacity: parent.lit ? 1 : (modelData.wide ? 0.8 : 0.35)
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                MouseArea {
                    anchors.fill: parent
                    // The strip is thin; take a generous slice above it so a
                    // thumb starting just over the line still counts.
                    anchors.topMargin: -20
                    preventStealing: true
                    property real startY: 0

                    onPressed: (m) => {
                        startY = m.y
                        strip.active = modelData.key
                        strip.swipeStarted(modelData.key)
                    }
                    onPositionChanged: (m) => {
                        const travel = Math.max(0, startY - m.y)
                        strip.swipeMoved(modelData.key,
                                         Math.min(1, travel / (strip.parent.height * 0.4)))
                    }
                    onReleased: (m) => {
                        const travel = Math.max(0, startY - m.y)
                        strip.swipeFinished(modelData.key,
                                            Math.min(1, travel / (strip.parent.height * 0.4)))
                        strip.active = "none"
                    }
                    onCanceled: strip.active = "none"
                }
            }
        }
    }
}
