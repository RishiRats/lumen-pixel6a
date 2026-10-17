import QtQuick

// The notification panel: the handoff's screen 10. Newest nearest the thumb,
// a Do-not-disturb switch and Clear all along the bottom.
Item {
    id: panelRoot

    property ListModel items
    property bool dnd: false
    property real now: 0          // epoch ms, ticked by the shell for the ages

    signal dismiss(int index)
    signal clearAll()
    signal action(int index, string key)
    signal dndToggled(bool enabled)

    // "now", "14m", "3h", "2d" -- the handoff's shorthand.
    function ageText(stamp) {
        const secs = Math.max(0, (panelRoot.now - stamp) / 1000)
        if (secs < 60)   return "now"
        if (secs < 3600) return Math.floor(secs / 60) + "m"
        if (secs < 86400) return Math.floor(secs / 3600) + "h"
        return Math.floor(secs / 86400) + "d"
    }

    Rectangle {
        id: panel
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                  leftMargin: Tokens.edge; rightMargin: Tokens.edge
                  bottomMargin: Tokens.gestureH }
        height: Math.min(parent.height * 0.75,
                         content.implicitHeight + Tokens.space4 * 2)
        radius: Tokens.radiusLg
        color: Tokens.c.panel
        border { color: Tokens.c.border; width: Tokens.strokeHair }

        Column {
            id: content
            anchors { fill: parent; margins: Tokens.space4 }
            spacing: Tokens.space3

            Row {
                spacing: Tokens.space2
                Text {
                    text: "Notifications"
                    color: Tokens.c.ink
                    font { family: Tokens.fontFamily; pixelSize: Tokens.type.title.size
                           weight: Font.Medium }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: panelRoot.items ? panelRoot.items.count : 0
                    color: Tokens.c.inkMuted
                    font { family: Tokens.fontFamily; pixelSize: Tokens.type.label.size }
                }
            }

            Text {
                visible: !panelRoot.items || panelRoot.items.count === 0
                text: "Nothing new"
                color: Tokens.c.inkMuted
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.body.size }
            }

            ListView {
                id: list
                width: parent.width
                height: Math.min(panelRoot.height * 0.52, Math.max(0, contentHeight))
                clip: true
                spacing: Tokens.space2
                model: panelRoot.items
                boundsBehavior: Flickable.StopAtBounds
                // Newest nearest the thumb: the model is appended to, so the
                // plain direction already puts the newest last. (Reversing it
                // as the launcher does would put the newest on top.)
                onCountChanged: positionViewAtEnd()
                Component.onCompleted: positionViewAtEnd()

                delegate: NotificationCard {
                    width: ListView.view.width
                    appName: model.appName
                    summary: model.summary
                    body: model.body
                    urgency: model.urgency
                    actions: JSON.parse(model.actionsJson)
                    age: panelRoot.ageText(model.stamp)
                    onDismissed: panelRoot.dismiss(index)
                    onActionInvoked: (key) => panelRoot.action(index, key)
                }
            }

            Rectangle {   // divider above the controls, as in the handoff
                width: parent.width
                height: Tokens.strokeHair
                color: Tokens.c.border
            }

            Item {
                width: parent.width
                height: Tokens.touchMin

                Row {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    spacing: Tokens.space3

                    Rectangle {   // the switch
                        id: dndSwitch
                        anchors.verticalCenter: parent.verticalCenter
                        width: 64; height: 34
                        radius: Tokens.radiusPill
                        color: panelRoot.dnd ? Tokens.c.accent : Tokens.c.tile
                        border { width: Tokens.strokeHair; color: Tokens.c.border }

                        Rectangle {
                            width: 26; height: 26
                            radius: width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            x: panelRoot.dnd ? parent.width - width - 4 : 4
                            color: panelRoot.dnd ? Tokens.c.onAccent : Tokens.c.outline
                            Behavior on x { NumberAnimation { duration: Motion.quick } }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Do not disturb"
                        color: Tokens.c.ink
                        font { family: Tokens.fontFamily; pixelSize: Tokens.type.label.size
                               weight: Font.Medium }
                    }
                }

                MouseArea {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: 240
                    onClicked: panelRoot.dndToggled(!panelRoot.dnd)
                }

                Rectangle {   // Clear all
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: clearLabel.implicitWidth + Tokens.space4 * 2
                    height: Tokens.touchMin - 8
                    radius: Tokens.radiusMd
                    color: clearPress.pressed ? Tokens.c.tilePress : "transparent"
                    border { width: Tokens.strokeHair; color: Tokens.c.border }
                    opacity: (panelRoot.items && panelRoot.items.count > 0) ? 1 : 0.4

                    Text {
                        id: clearLabel
                        anchors.centerIn: parent
                        text: "Clear all"
                        color: Tokens.c.ink
                        font { family: Tokens.fontFamily; pixelSize: Tokens.type.label.size
                               weight: Font.Medium }
                    }
                    MouseArea {
                        id: clearPress
                        anchors.fill: parent
                        enabled: panelRoot.items && panelRoot.items.count > 0
                        onClicked: panelRoot.clearAll()
                    }
                }
            }
        }
    }
}
