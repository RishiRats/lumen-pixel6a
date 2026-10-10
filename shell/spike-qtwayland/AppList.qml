import QtQuick

// The app list (swipe left from start): every installed app, alphabetical,
// with letter headers. Tap a letter for the jump grid; long-press an app to pin it.
Item {
    id: root

    property color accent: "#0050ef"
    signal launchRequested(string appId, var exec)
    signal pinRequested(string appId)

    Text {
        id: header
        text: "apps"
        color: "white"
        font { pixelSize: 44; weight: Font.Light }
        x: 12; y: 16
    }

    ListView {
        id: list
        anchors { fill: parent; topMargin: header.y + header.height + 12; leftMargin: 12; rightMargin: 12 }
        clip: true
        model: appModel
        spacing: 6

        section.property: "letter"
        section.delegate: Item {
            required property string section
            width: list.width; height: 64
            Rectangle {
                width: 52; height: 52
                anchors.verticalCenter: parent.verticalCenter
                color: "transparent"
                border { color: root.accent; width: 2 }
                Text {
                    text: section
                    color: "white"
                    font { pixelSize: 30; weight: Font.Light }
                    anchors { left: parent.left; bottom: parent.bottom; leftMargin: 6; bottomMargin: 2 }
                }
                MouseArea { anchors.fill: parent; onClicked: jump.open = true }
            }
        }

        delegate: Item {
            id: row
            required property string appId
            required property string name
            required property string icon
            required property var exec
            width: list.width; height: 56

            Rectangle {
                id: badge
                width: 52; height: 52
                anchors.verticalCenter: parent.verticalCenter
                color: root.accent
                Image {
                    anchors.centerIn: parent
                    width: 32; height: 32
                    sourceSize: Qt.size(32, 32)
                    source: row.icon ? "image://icon/" + row.icon + "/white" : ""
                }
            }
            Text {
                text: row.name
                color: "white"
                font.pixelSize: 20
                elide: Text.ElideRight
                anchors { left: badge.right; leftMargin: 12; right: parent.right; verticalCenter: parent.verticalCenter }
            }
            transform: Scale {   // tilt on press
                origin.x: row.width / 2; origin.y: row.height / 2
                xScale: rowArea.pressed ? 0.97 : 1; yScale: xScale
            }
            MouseArea {
                id: rowArea
                anchors.fill: parent
                onClicked: root.launchRequested(row.appId, row.exec)
                onPressAndHold: root.pinRequested(row.appId)
            }
        }
    }

    // letter-jump grid
    Rectangle {
        id: jump
        property bool open: false
        anchors.fill: parent
        color: "#e6000000"
        opacity: open ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
        MouseArea { anchors.fill: parent; onClicked: jump.open = false }

        function firstIndexOf(letter) {
            for (let i = 0; i < appModel.rowCount(); ++i)
                if (appModel.data(appModel.index(i, 0), 261 /* LetterRole */) === letter) return i
            return -1
        }

        Grid {
            anchors.centerIn: parent
            columns: 4
            spacing: 8
            Repeater {
                model: "#abcdefghijklmnopqrstuvwxyz".split("")
                Rectangle {
                    required property string modelData
                    readonly property int target: jump.visible ? jump.firstIndexOf(modelData) : -1
                    width: 88; height: 88
                    color: target >= 0 ? root.accent : "#333"
                    Text {
                        text: modelData
                        color: target >= 0 ? "white" : "#777"
                        font { pixelSize: 36; weight: Font.Light }
                        anchors { left: parent.left; bottom: parent.bottom; leftMargin: 8; bottomMargin: 4 }
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: target >= 0
                        onClicked: { list.positionViewAtIndex(target, ListView.Beginning); jump.open = false }
                    }
                }
            }
        }
    }
}
