// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// A calendar widget like a Mac's: today's weekday in red over a large date on the left, and the
// month on the right with today circled. Weeks start on the day the language and region use.

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    // Fades back while an app is in use and doesn't show on a full-screen Space (Recede.qml).
    Recede { id: recede }
    opacity: recede.shown
    layer.enabled: recede.muted > 0
    layer.effect: MultiEffect { saturation: -recede.muted }

    property date now: new Date()
    readonly property int firstDay: Qt.locale().firstDayOfWeek // 0 Sunday … 6 Saturday
    readonly property int daysInMonth: new Date(now.getFullYear(), now.getMonth() + 1, 0).getDate()
    readonly property int offset: (new Date(now.getFullYear(), now.getMonth(), 1).getDay() - firstDay + 7) % 7
    readonly property int weeks: Math.ceil((offset + daysInMonth) / 7)

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation
    toolTipMainText: Qt.formatDate(now, Qt.locale().dateFormat(Locale.LongFormat))

    // Once a minute is enough to turn the page at midnight.
    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    fullRepresentation: Item {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 13
        Layout.minimumHeight: Kirigami.Units.gridUnit * 6
        Layout.preferredWidth: Kirigami.Units.gridUnit * 18.9
        Layout.preferredHeight: Kirigami.Units.gridUnit * 9

        Card {
            id: card
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing

            readonly property color red: !card.lightBehind ? "#ff453a" : "#ff3b30"
            readonly property color ink: !card.lightBehind ? "#f2f2f7" : "#1c1c1e"
            readonly property color faint: !card.lightBehind ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0, 0, 0, 0.42)
            readonly property real unit: height / 9 // the text sizes follow the card's height

            RowLayout {
                anchors.fill: parent
                spacing: card.unit * 1.2

                ColumnLayout {
                    Layout.fillHeight: true
                    Layout.preferredWidth: parent.width * 0.30
                    Layout.maximumWidth: parent.width * 0.30
                    spacing: 0

                    Text {
                        // Long names ("WEDNESDAY") shrink to the column rather than run into the month.
                        Layout.fillWidth: true
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: Math.round(card.unit * 0.6)
                        text: Qt.locale().dayName(root.now.getDay(), Locale.LongFormat).toUpperCase()
                        color: card.red
                        font.family: "Inter"
                        font.pixelSize: card.unit * 0.95
                        font.weight: Font.Bold
                        font.letterSpacing: 0.5
                    }
                    Text {
                        text: root.now.getDate()
                        color: card.ink
                        font.family: "Inter"
                        font.pixelSize: card.unit * 3.6
                        font.weight: Font.Light
                        Layout.topMargin: -card.unit * 0.3
                    }
                    Item { Layout.fillHeight: true }
                    Text {
                        Layout.fillWidth: true
                        text: root.now.getFullYear()
                        color: card.faint
                        elide: Text.ElideRight
                        font.family: "Inter"
                        font.pixelSize: card.unit * 0.72
                        font.weight: Font.Medium
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: card.unit * 0.15

                    Text {
                        text: Qt.locale().standaloneMonthName(root.now.getMonth(), Locale.LongFormat).toUpperCase()
                        color: card.red
                        font.family: "Inter"
                        font.pixelSize: card.unit * 0.75
                        font.weight: Font.Bold
                        font.letterSpacing: 0.5
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        columns: 7
                        rowSpacing: 0
                        columnSpacing: 0

                        Repeater {
                            model: 7
                            Text {
                                required property int index
                                // Every column the same width, whatever its letter.
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                horizontalAlignment: Text.AlignHCenter
                                // One letter, like a Mac's (the narrow names are numbers in some languages).
                                text: Qt.locale().dayName((root.firstDay + index) % 7, Locale.ShortFormat).charAt(0).toUpperCase()
                                color: card.faint
                                font.family: "Inter"
                                font.pixelSize: card.unit * 0.62
                                font.weight: Font.DemiBold
                            }
                        }
                        Repeater {
                            model: root.weeks * 7
                            Item {
                                id: cell
                                required property int index
                                readonly property int day: index - root.offset + 1
                                readonly property bool today: day === root.now.getDate()
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.preferredWidth: 1
                                implicitHeight: card.unit * 0.95

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: Math.min(parent.width, parent.height) * 0.92
                                    height: width
                                    radius: width / 2
                                    color: card.red
                                    visible: cell.today
                                }
                                Text {
                                    anchors.centerIn: parent
                                    visible: cell.day >= 1 && cell.day <= root.daysInMonth
                                    text: cell.day
                                    color: cell.today ? "white" : card.ink
                                    font.family: "Inter"
                                    font.pixelSize: card.unit * 0.56
                                    font.weight: cell.today ? Font.Bold : Font.Medium
                                    font.features: { "tnum": 1 }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
