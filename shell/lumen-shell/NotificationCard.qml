import QtQuick

// One notification: who sent it and when, the summary, the body, and whatever
// actions the app offered. Critical ones are outlined rather than coloured in,
// so the text keeps its contrast (brand book).
Item {
    id: card

    property string appName: ""
    property string summary: ""
    property string body: ""
    property int urgency: 1          // 0 low, 1 normal, 2 critical
    property var actions: []         // [{ key, label }, ...]
    property string age: ""

    signal dismissed()
    signal actionInvoked(string key)

    readonly property bool critical: urgency === 2

    implicitHeight: box.implicitHeight

    Rectangle {
        id: box
        anchors { left: parent.left; right: parent.right }
        implicitHeight: column.implicitHeight + Tokens.space3 * 2
        radius: Tokens.radiusMd
        color: Tokens.c.tile
        border {
            width: card.critical ? Tokens.strokeActive : 0
            color: Tokens.c.danger
        }

        Column {
            id: column
            anchors { left: parent.left; right: parent.right; top: parent.top
                      margins: Tokens.space3 }
            spacing: 2

            Item {   // app name, age, dismiss
                width: parent.width
                height: Math.max(nameRow.implicitHeight, Tokens.touchMin - 20)

                Row {
                    id: nameRow
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    spacing: Tokens.space2

                    Text {
                        visible: card.critical
                        text: "CRITICAL"
                        color: Tokens.c.danger
                        font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size
                               weight: Font.Medium; letterSpacing: 1 }
                    }
                    Text {
                        text: card.appName
                        color: Tokens.c.inkMuted
                        font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size }
                    }
                }

                Text {
                    anchors { right: dismiss.left; rightMargin: Tokens.space2
                              verticalCenter: parent.verticalCenter }
                    text: card.age
                    color: Tokens.c.inkMuted
                    font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size }
                }

                Item {
                    id: dismiss
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: 28; height: 28

                    Icon {
                        anchors.centerIn: parent
                        width: 16; height: 16
                        name: "close"
                        color: dismissPress.pressed ? Tokens.c.ink : Tokens.c.inkMuted
                    }
                    MouseArea {
                        id: dismissPress
                        // The glyph is small; the target is not.
                        anchors.centerIn: parent
                        width: Tokens.touchMin; height: Tokens.touchMin
                        onClicked: card.dismissed()
                    }
                }
            }

            Text {
                width: parent.width
                text: card.summary
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                color: Tokens.c.ink
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.label.size
                       weight: Font.Medium }
            }

            Text {
                width: parent.width
                visible: card.body !== ""
                text: card.body
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                elide: Text.ElideRight
                color: Tokens.c.inkMuted
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.body.size }
            }

            Item { width: 1; height: card.actions.length ? Tokens.space2 : 0 }

            Row {
                spacing: Tokens.space2
                visible: card.actions.length > 0

                Repeater {
                    model: card.actions
                    Rectangle {
                        // The first action is the one the app expects you to
                        // take, so it is the filled one.
                        readonly property bool primary: index === 0
                        height: Tokens.touchMin - 8
                        width: actionLabel.implicitWidth + Tokens.space4 * 2
                        radius: Tokens.radiusPill
                        color: primary ? Tokens.c.accent
                                       : (actionPress.pressed ? Tokens.c.tilePress : "transparent")
                        border {
                            width: primary ? 0 : Tokens.strokeHair
                            color: Tokens.c.border
                        }

                        Text {
                            id: actionLabel
                            anchors.centerIn: parent
                            text: modelData.label
                            color: parent.primary ? Tokens.c.onAccent : Tokens.c.ink
                            font { family: Tokens.fontFamily
                                   pixelSize: Tokens.type.label.size
                                   weight: Font.Medium }
                        }
                        MouseArea {
                            id: actionPress
                            anchors.fill: parent
                            onClicked: card.actionInvoked(modelData.key)
                        }
                    }
                }
            }
        }
    }
}
