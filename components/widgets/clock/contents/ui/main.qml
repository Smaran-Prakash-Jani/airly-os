// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// A clock widget like a Mac's: an analog face, white by day and dark at night, with the
// numbers, an orange second hand and the first letters of the time zone's city.

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    // Fades back while an app is in use and doesn't show on a full-screen Space (Recede.qml).
    Recede { id: recede }
    opacity: recede.shown
    layer.enabled: recede.muted > 0
    layer.effect: MultiEffect { saturation: -recede.muted }

    property date now: new Date()
    readonly property bool night: now.getHours() < 6 || now.getHours() >= 18
    readonly property string city: {
        const local = time.data["Local"]
        return local && local["Timezone City"] ? String(local["Timezone City"]) : ""
    }

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation
    toolTipMainText: Qt.formatTime(now, Qt.locale().timeFormat(Locale.ShortFormat))
    toolTipSubText: Qt.formatDate(now, Qt.locale().dateFormat(Locale.LongFormat))

    Timer {
        interval: 1000
        running: recede.shown > 0 // not behind a full-screen app
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }
    P5Support.DataSource {
        id: time
        engine: "time"
        connectedSources: ["Local"]
        interval: 60000
    }

    component Hand: Rectangle {
        id: hand
        property real r // the dial's radius; the hand turns about its centre
        property real length
        property real tail: 0
        property real angle
        x: r - width / 2
        y: r - length
        height: length + tail
        radius: width / 2
        antialiasing: true
        transform: Rotation {
            origin.x: hand.width / 2
            origin.y: hand.length
            angle: hand.angle
        }
    }

    fullRepresentation: Item {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 6
        Layout.minimumHeight: Kirigami.Units.gridUnit * 6
        Layout.preferredWidth: Kirigami.Units.gridUnit * 9
        Layout.preferredHeight: Kirigami.Units.gridUnit * 9

        Card {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing

            Item {
                id: dial
                readonly property real r: width / 2
                readonly property color ink: root.night ? "#f2f2f7" : "#1c1c1e"
                anchors.centerIn: parent
                width: Math.min(parent.width, parent.height)
                height: width

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: root.night ? "#1c1c1e" : "#ffffff"
                    border.width: 1 / Screen.devicePixelRatio
                    border.color: root.night ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)
                }

                Repeater {
                    model: 12
                    Text {
                        required property int index
                        readonly property real angle: (index + 1) * Math.PI / 6
                        x: dial.r + Math.sin(angle) * dial.r * 0.76 - width / 2
                        y: dial.r - Math.cos(angle) * dial.r * 0.76 - height / 2
                        text: index + 1
                        color: dial.ink
                        font.family: "Inter"
                        font.pixelSize: dial.r * 0.21
                        font.weight: Font.Medium
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: dial.r * 0.50
                    visible: root.city !== ""
                    text: root.city.slice(0, 3).toUpperCase()
                    color: Qt.alpha(dial.ink, 0.5)
                    font.family: "Inter"
                    font.pixelSize: dial.r * 0.13
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1
                }

                Hand {
                    r: dial.r
                    width: dial.r * 0.075
                    length: dial.r * 0.50
                    tail: dial.r * 0.06
                    color: dial.ink
                    angle: (root.now.getHours() % 12 + root.now.getMinutes() / 60) * 30
                }
                Hand {
                    r: dial.r
                    width: dial.r * 0.06
                    length: dial.r * 0.74
                    tail: dial.r * 0.06
                    color: dial.ink
                    angle: (root.now.getMinutes() + root.now.getSeconds() / 60) * 6
                }
                Hand {
                    r: dial.r
                    width: Math.max(1.5, dial.r * 0.02)
                    length: dial.r * 0.80
                    tail: dial.r * 0.16
                    color: "#ff9f0a"
                    angle: root.now.getSeconds() * 6
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: dial.r * 0.09
                    height: width
                    radius: width / 2
                    color: "#ff9f0a"
                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width * 0.4
                        height: width
                        radius: width / 2
                        color: root.night ? "#1c1c1e" : "#ffffff"
                    }
                }
            }
        }
    }
}
