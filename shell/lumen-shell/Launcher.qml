import QtQuick

// Rofi-style launcher, opened by swiping up from the centre of the bottom
// edge. Bottom-up throughout: the tabs are the bottom row, the search field
// sits right above them, and results grow upwards with the best match nearest
// the thumb.
Item {
    id: launcher

    property var apps: []            // [{ id, name, icon, hint }]
    property var files: []           // [{ name, path }]
    property string tab: "apps"      // apps | files
    property string query: ""

    signal pick(string id)
    signal closeRequested()
    signal home()                    // the owner asked for this where Run was

    // ---- filtering --------------------------------------------------------
    // A subsequence match, like rofi: "tx" matches "Text Editor".
    function matches(name, q) {
        if (q === "")
            return true
        let qi = 0
        const lower = name.toLowerCase()
        const lq = q.toLowerCase()
        for (let i = 0; i < lower.length && qi < lq.length; ++i)
            if (lower[i] === lq[qi])
                qi++
        return qi === lq.length
    }

    readonly property var results: {
        const out = []
        const list = tab === "files" ? files : apps
        for (const item of list)
            if (matches(item.name, query))
                out.push(item)
        return out
    }

    // Swipe down anywhere on the panel to put it away, as the brand book says.
    MouseArea {
        anchors.fill: panel
        propagateComposedEvents: true
        preventStealing: false
        property real startY: 0
        onPressed: (m) => { startY = m.y; m.accepted = false }
        onReleased: (m) => {
            if (m.y - startY > 60)
                launcher.closeRequested()
        }
    }

    Rectangle {
        id: panel
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                  leftMargin: Tokens.edge; rightMargin: Tokens.edge
                  bottomMargin: Tokens.gestureH }
        height: Math.min(parent.height * 0.72, content.implicitHeight + Tokens.space4 * 2)
        radius: Tokens.radiusLg
        color: Tokens.c.panel
        border { color: Tokens.c.border; width: 1 }

        Column {
            id: content
            anchors { fill: parent; margins: Tokens.space4 }
            spacing: Tokens.space3

            // Results grow upwards; the best match is the bottom row, right
            // above the search field.
            ListView {
                id: list
                width: parent.width
                height: Math.min(launcher.height * 0.46,
                                 Math.max(Tokens.rowH, contentHeight))
                clip: true
                verticalLayoutDirection: ListView.BottomToTop
                model: launcher.results
                boundsBehavior: Flickable.StopAtBounds
                spacing: 2

                delegate: Rectangle {
                    width: list.width
                    height: Tokens.rowH
                    radius: Tokens.radiusSm
                    readonly property bool selected: index === 0
                    color: selected ? Tokens.c.accent
                                    : (rowPress.pressed ? Tokens.c.tilePress : "transparent")

                    Row {
                        anchors { left: parent.left; leftMargin: Tokens.space2
                                  right: parent.right; rightMargin: Tokens.space2
                                  verticalCenter: parent.verticalCenter }
                        spacing: Tokens.space3

                        Item {
                            width: 26; height: 26
                            anchors.verticalCenter: parent.verticalCenter

                            Image {
                                id: rowIcon
                                anchors.fill: parent
                                source: modelData.icon ? "image://icon/" + modelData.icon : ""
                                sourceSize: Qt.size(52, 52)
                                smooth: true
                                asynchronous: true
                                cache: true
                                visible: status === Image.Ready
                            }
                            Rectangle {
                                anchors.fill: parent
                                visible: !rowIcon.visible
                                radius: Tokens.radiusSm
                                color: selected ? Tokens.c.onAccent : Tokens.c.tile
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.name.charAt(0).toUpperCase()
                                    color: selected ? Tokens.c.accent : Tokens.c.ink
                                    font { family: Tokens.fontFamily
                                           pixelSize: Tokens.type.tag.size
                                           weight: Font.DemiBold }
                                }
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.name
                            color: selected ? Tokens.c.onAccent : Tokens.c.ink
                            font { family: Tokens.fontFamily
                                   pixelSize: Tokens.type.app.size
                                   weight: Font.Medium }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.hint || ""
                            visible: text !== ""
                            color: selected ? Tokens.c.onAccent : Tokens.c.inkMuted
                            opacity: selected ? 0.8 : 1
                            font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size }
                        }
                    }

                    MouseArea {
                        id: rowPress
                        anchors.fill: parent
                        onClicked: launcher.pick(modelData.id || modelData.path)
                    }
                }
            }

            Text {   // honest empty state rather than a blank panel
                width: parent.width
                visible: launcher.results.length === 0
                text: launcher.tab === "files" ? "No recent files" : "No matches"
                color: Tokens.c.inkMuted
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.body.size }
            }

            Rectangle {   // search field
                width: parent.width
                height: Tokens.touchMin
                radius: Tokens.radiusSm
                color: Tokens.c.tile
                border { color: Tokens.c.border; width: 1 }
                visible: true   // the Run tab is gone; search applies to both tabs

                Text {
                    anchors { left: parent.left; leftMargin: Tokens.space3
                              verticalCenter: parent.verticalCenter }
                    text: launcher.query === "" ? "Search..." : launcher.query
                    color: launcher.query === "" ? Tokens.c.inkMuted : Tokens.c.ink
                    font { family: Tokens.fontFamily; pixelSize: Tokens.type.app.size }
                }
            }

            Row {   // the tabs are always the bottom row
                width: parent.width
                height: Tokens.rowH
                spacing: Tokens.space2

                Repeater {
                    // Home takes the slot the Run tab had: a terminal is a
                    // thing you reach for rarely, home is every other tap.
                    model: [ { key: "apps", label: "Apps" },
                             { key: "home", label: "Home" },
                             { key: "files", label: "Files" } ]
                    Rectangle {
                        width: (content.width - Tokens.space2 * 2) / 3
                        height: Tokens.rowH
                        radius: Tokens.radiusSm
                        // Home is a button, not a tab: it never looks selected.
                        readonly property bool active: modelData.key !== "home"
                                                       && launcher.tab === modelData.key
                        color: active ? Tokens.c.accent : Tokens.c.tile

                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: active ? Tokens.c.onAccent : Tokens.c.inkMuted
                            font { family: Tokens.fontFamily
                                   pixelSize: Tokens.type.label.size
                                   weight: active ? Font.DemiBold : Font.Medium }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (modelData.key === "home") {
                                    launcher.home()
                                    return
                                }
                                launcher.tab = modelData.key
                                launcher.query = ""
                            }
                        }
                    }
                }
            }
        }
    }
}
