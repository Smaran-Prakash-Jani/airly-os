// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// The calendar in Notification Centre, drawn like the desktop's calendar widget (and a Mac's):
// today's weekday in red over a large date on the left, the month on the right with today circled.
// Weeks start on the day the language and region use.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.airlyos.shell as Shell

Item {
    id: card

    property date now: new Date()

    readonly property int firstDay: Qt.locale().firstDayOfWeek // 0 Sunday … 6 Saturday
    readonly property int daysInMonth: new Date(now.getFullYear(), now.getMonth() + 1, 0).getDate()
    readonly property int offset: (new Date(now.getFullYear(), now.getMonth(), 1).getDay() - firstDay + 7) % 7
    readonly property int weeks: Math.ceil((offset + daysInMonth) / 7)

    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    readonly property real radius: Math.round(Kirigami.Units.gridUnit * 1.15)
    readonly property color red: dark ? "#ff453a" : "#ff3b30"
    readonly property color ink: Kirigami.Theme.textColor
    readonly property color faint: Qt.alpha(Kirigami.Theme.textColor, 0.5)
    readonly property real unit: height / 9 // the text sizes follow the card's height

    implicitWidth: Kirigami.Units.gridUnit * 19
    implicitHeight: Math.round(Kirigami.Units.gridUnit * 8.4)

    Shell.GlassArea {
        anchors.fill: parent
        radius: card.radius
    }
    Rectangle {
        anchors.fill: parent
        radius: card.radius
        color: card.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.4)
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: Math.round(Kirigami.Units.gridUnit * 0.8)
        spacing: card.unit * 1.2

        ColumnLayout {
            Layout.fillHeight: true
            Layout.preferredWidth: parent.width * 0.3
            Layout.maximumWidth: parent.width * 0.3
            spacing: 0

            Text {
                Layout.fillWidth: true
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: Math.max(1, Math.round(card.unit * 0.6))
                text: Qt.locale().dayName(card.now.getDay(), Locale.LongFormat).toUpperCase()
                color: card.red
                font.family: "Inter"
                font.pixelSize: Math.max(1, card.unit * 0.85)
                font.weight: Font.Bold
                font.letterSpacing: 0.5
            }
            Text {
                text: card.now.getDate()
                color: card.ink
                font.family: "Inter"
                font.pixelSize: Math.max(1, card.unit * 3.3)
                font.weight: Font.Light
                Layout.topMargin: -card.unit * 0.3
            }
            Item {
                Layout.fillHeight: true
            }
            Text {
                Layout.fillWidth: true
                text: card.now.getFullYear()
                color: card.faint
                elide: Text.ElideRight
                font.family: "Inter"
                font.pixelSize: Math.max(1, card.unit * 0.68)
                font.weight: Font.Medium
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: card.unit * 0.15

            Text {
                text: Qt.locale().standaloneMonthName(card.now.getMonth(), Locale.LongFormat).toUpperCase()
                color: card.red
                font.family: "Inter"
                font.pixelSize: Math.max(1, card.unit * 0.7)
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
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        horizontalAlignment: Text.AlignHCenter
                        text: Qt.locale().dayName((card.firstDay + index) % 7, Locale.ShortFormat).charAt(0).toUpperCase()
                        color: card.faint
                        font.family: "Inter"
                        font.pixelSize: Math.max(1, card.unit * 0.58)
                        font.weight: Font.DemiBold
                    }
                }
                Repeater {
                    model: card.weeks * 7
                    Item {
                        id: cell
                        required property int index
                        readonly property int day: index - card.offset + 1
                        readonly property bool today: day === card.now.getDate()
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        implicitHeight: card.unit * 0.9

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
                            visible: cell.day >= 1 && cell.day <= card.daysInMonth
                            text: cell.day
                            color: cell.today ? "white" : card.ink
                            font.family: "Inter"
                            font.pixelSize: Math.max(1, card.unit * 0.52)
                            font.weight: cell.today ? Font.Bold : Font.Medium
                            font.features: {
                                "tnum": 1
                            }
                        }
                    }
                }
            }
        }
    }
}
