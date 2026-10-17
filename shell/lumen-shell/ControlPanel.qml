import QtQuick
import QtQuick.Layouts

// The control panel: the handoff's screen 09. A bottom-anchored panel with a
// battery chip and four round buttons, two sliders, then a two-column grid of
// pill toggles. Anything without a service behind it on this device is drawn
// disabled rather than left to pretend (see controls.h).
Item {
    id: panelRoot

    signal closeRequested()
    signal screenshotRequested()
    signal lockRequested()
    signal powerRequested()

    Rectangle {
        id: panel
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                  leftMargin: Tokens.edge; rightMargin: Tokens.edge
                  bottomMargin: Tokens.gestureH }
        height: content.implicitHeight + Tokens.space4 * 2
        radius: Tokens.radiusLg
        color: Tokens.c.panel
        border { color: Tokens.c.border; width: 1 }

        ColumnLayout {
            id: content
            anchors { fill: parent; margins: Tokens.space4 }
            spacing: Tokens.space4

            // ---- battery chip and the round buttons ----------------------
            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.space2

                Rectangle {   // battery chip
                    Layout.preferredHeight: Tokens.touchMin
                    Layout.preferredWidth: batteryRow.implicitWidth + Tokens.space4 * 2
                    radius: Tokens.radiusPill
                    color: Tokens.c.tile

                    Row {
                        id: batteryRow
                        anchors.centerIn: parent
                        spacing: Tokens.space2
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 20; height: 20
                            name: "battery"
                            color: sysStatus.charging ? Tokens.c.accent : Tokens.c.ink
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: sysStatus.battery + "%"
                            color: Tokens.c.ink
                            font { family: Tokens.fontFamily
                                   pixelSize: Tokens.type.label.size
                                   weight: Font.Medium }
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                Repeater {
                    model: [
                        { glyph: "camera",   action: "shot",  live: true  },
                        { glyph: "settings", action: "prefs", live: true  },
                        // The lock screen is milestone 7; until it exists this
                        // button has nothing to call, so it is shown disabled.
                        { glyph: "lock",     action: "lock",  live: false },
                        { glyph: "power",    action: "power", live: true  }
                    ]

                    Rectangle {
                        Layout.preferredWidth: Tokens.touchMin
                        Layout.preferredHeight: Tokens.touchMin
                        radius: Tokens.radiusPill
                        color: press.pressed ? Tokens.c.tilePress : Tokens.c.tile
                        opacity: modelData.live ? 1 : 0.4

                        Icon {
                            anchors.centerIn: parent
                            width: 20; height: 20
                            name: modelData.glyph
                            // Power off is the one button that can lose work.
                            color: modelData.action === "power" && confirmPower.armed
                                   ? Tokens.c.accent : Tokens.c.ink
                        }

                        MouseArea {
                            id: press
                            anchors.fill: parent
                            enabled: modelData.live
                            onClicked: {
                                switch (modelData.action) {
                                case "shot":  panelRoot.screenshotRequested(); break
                                case "prefs": controls.openSettings()
                                              panelRoot.closeRequested(); break
                                case "lock":  panelRoot.lockRequested(); break
                                case "power": confirmPower.press(); break
                                }
                            }
                        }
                    }
                }
            }

            // Power off asks once, in place, rather than opening a dialog.
            Text {
                Layout.fillWidth: true
                visible: confirmPower.armed
                text: "Tap power again to turn off"
                horizontalAlignment: Text.AlignRight
                color: Tokens.c.accent
                font { family: Tokens.fontFamily; pixelSize: Tokens.type.tag.size }
            }

            QtObject {
                id: confirmPower
                property bool armed: false
                function press() {
                    if (armed) {
                        armed = false
                        controls.powerOff()
                    } else {
                        armed = true
                        disarm.restart()
                    }
                }
            }
            Timer { id: disarm; interval: 4000; onTriggered: confirmPower.armed = false }

            QtObject {
                id: confirmModem
                property bool armed: false
                function press() {
                    if (armed) {
                        armed = false
                        controls.restartModem()
                    } else {
                        armed = true
                        disarmModem.restart()
                    }
                }
            }
            Timer { id: disarmModem; interval: 4000; onTriggered: confirmModem.armed = false }

            // ---- sliders -------------------------------------------------
            ControlSlider {
                Layout.fillWidth: true
                glyph: "volume"
                value: controls.volume
                // No audio server answers yet (DECISIONS 031), so the slider
                // is shown but does nothing.
                enabled: controls.volumeAvailable
            }

            ControlSlider {
                Layout.fillWidth: true
                glyph: "sun"
                // The backlight's own range is 64..4095; show it as a percentage.
                value: Math.round((powerManager.brightness - powerManager.brightnessMin)
                                  / (powerManager.brightnessMax - powerManager.brightnessMin) * 100)
                enabled: true
                onMoved: (v) => powerManager.setBrightness(
                    powerManager.brightnessMin
                    + v / 100 * (powerManager.brightnessMax - powerManager.brightnessMin))
            }

            // ---- theme ---------------------------------------------------
            // Night / Rose / Day. The three are the same components with
            // different token values ("the rice is the tokens"), so switching
            // is one property and every panel, card and pill follows.
            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.space2

                Repeater {
                    model: Tokens.themeIds

                    Rectangle {
                        required property string modelData
                        readonly property bool current: Tokens.theme === modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 36
                        radius: Tokens.radiusPill
                        color: current ? Tokens.c.accent
                             : themePress.pressed ? Tokens.c.tilePress : Tokens.c.tile

                        Text {
                            anchors.centerIn: parent
                            text: Tokens.themeNames[parent.modelData]
                            color: parent.current ? Tokens.c.onAccent : Tokens.c.ink
                            font { family: Tokens.fontFamily
                                   pixelSize: Tokens.type.label.size
                                   weight: parent.current ? Font.DemiBold : Font.Medium }
                        }

                        MouseArea {
                            id: themePress
                            anchors.fill: parent
                            onClicked: appearance.setTheme(parent.modelData)
                        }
                    }
                }
            }

            // ---- toggles -------------------------------------------------
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Tokens.space2
                rowSpacing: Tokens.space2

                ControlTile {
                    Layout.fillWidth: true
                    glyph: "wifi"
                    title: "Wi-Fi"
                    subtitle: controls.wifi ? (controls.wifiName || "On") : "Off"
                    on: controls.wifi
                    enabled: controls.wifiAvailable && !controls.airplane
                    hasDetail: true
                    onToggled: controls.setWifi(!controls.wifi)
                    onDetail: { controls.openSettings(); panelRoot.closeRequested() }
                }

                ControlTile {
                    Layout.fillWidth: true
                    // "signal" is ours, not the design system's: it ships no
                    // cellular glyph, and borrowing "wifi" would be a lie. Drawn
                    // to the same rules in gen-icons.py's LUMEN_EXTRA.
                    glyph: "signal"
                    title: "Mobile data"
                    // ofono only exists once the radios are started, so "No
                    // modem" is the honest state rather than a dead "Off".
                    // Activating a context still returns NotImplemented
                    // (DECISIONS 059), so this reports the radio's data side.
                    subtitle: !controls.mobileDataAvailable
                              ? (controls.cellAvailable ? "No service" : "No modem")
                              : (controls.mobileData
                                 ? (controls.cellTech ? controls.cellTech.toUpperCase() : "On")
                                 : "Off")
                    on: controls.mobileData
                    enabled: controls.mobileDataAvailable && !controls.airplane
                    hasDetail: false
                    onToggled: controls.setMobileData(!controls.mobileData)
                }

                ControlTile {
                    Layout.fillWidth: true
                    // Sharing, not receiving: the same radio cannot be client
                    // and access point at once, so turning this on drops the
                    // Wi-Fi connection. It shares the default route, which is
                    // only useful for internet once mobile data works
                    // (DECISIONS 059), hence the subtitle.
                    glyph: "wifi"
                    title: "Hotspot"
                    subtitle: !controls.hotspotAvailable ? "No adapter"
                              : controls.hotspot
                                ? (controls.hotspotName || "On")
                                : (controls.mobileData ? "Off" : "Off, no data")
                    on: controls.hotspot
                    enabled: controls.hotspotAvailable && !controls.airplane
                    hasDetail: true
                    onToggled: controls.setHotspot(!controls.hotspot)
                    onDetail: { controls.openSettings(); panelRoot.closeRequested() }
                }

                ControlTile {
                    Layout.fillWidth: true
                    glyph: "bluetooth"
                    title: "Bluetooth"
                    subtitle: controls.bluetoothAvailable
                              ? (controls.bluetooth ? "On" : "Off") : "No adapter"
                    on: controls.bluetooth
                    enabled: controls.bluetoothAvailable && !controls.airplane
                    hasDetail: true
                    onToggled: controls.setBluetooth(!controls.bluetooth)
                    onDetail: { controls.openSettings(); panelRoot.closeRequested() }
                }

                ControlTile {
                    Layout.fillWidth: true
                    glyph: "leaf"
                    title: "Power"
                    subtitle: controls.powerProfileAvailable
                              ? controls.powerProfile : "No daemon"
                    on: false
                    enabled: controls.powerProfileAvailable
                    hasDetail: true
                }

                ControlTile {
                    Layout.fillWidth: true
                    glyph: "moon"
                    title: "Night Light"
                    subtitle: controls.nightLightAvailable
                              ? (controls.nightLight ? "On" : "Off") : "No gamma path"
                    on: controls.nightLight
                    enabled: controls.nightLightAvailable
                }

                ControlTile {
                    Layout.fillWidth: true
                    glyph: "plane"
                    title: "Airplane"
                    subtitle: controls.airplane ? "On" : "Off"
                    on: controls.airplane
                    enabled: controls.airplaneAvailable
                    onToggled: controls.setAirplane(!controls.airplane)
                }

                ControlTile {
                    Layout.fillWidth: true
                    // ofono crashes and comes back without the SIM, which
                    // leaves the phone with no network and nothing on screen
                    // to do about it (DECISIONS 061). This runs the recovery:
                    // the RIL, then ofono, never the CP. It asks twice, like
                    // power off, because it costs a minute of no telephony.
                    glyph: "signal"
                    title: "Modem"
                    subtitle: controls.modemRestarting ? "Restarting..."
                              : confirmModem.armed ? "Tap again to restart"
                              : controls.cellAvailable
                                ? (controls.cellStatus === "registered"
                                   ? "Registered" : "No service")
                                : "Not answering"
                    on: confirmModem.armed
                    enabled: !controls.modemRestarting
                    onToggled: confirmModem.press()
                }

                ControlTile {
                    Layout.fillWidth: true
                    glyph: "rotate"
                    title: "Rotate"
                    subtitle: controls.rotateAvailable
                              ? (controls.rotateLocked ? "Locked" : "Auto") : "No sensor"
                    on: false
                    enabled: controls.rotateAvailable
                }
            }
        }
    }
}
