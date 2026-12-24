// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Airly Benchmark: a page to start from, one that follows the run, and the outcome. Nothing here
// moves by itself while a run goes on: the window would count towards what it measures.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.airlyos.benchmark

QQC2.ApplicationWindow {
    id: window

    readonly property bool finished: Bench.result.text !== undefined
    readonly property var signs: ({ good: "✓", warn: "▲", over: "✕", none: "–" })
    readonly property var colours: ({ good: "#0aac23", warn: "#fbb315", over: "#dc3c3d", none: "#8e8e93" })

    title: qsTr("Benchmark")
    width: 720
    height: 640
    minimumWidth: 520
    minimumHeight: 480
    visible: true

    component Sign: Rectangle {
        property string level: "none"
        implicitWidth: 20
        implicitHeight: 20
        radius: 10
        color: window.colours[level] ?? window.colours.none
        QQC2.Label {
            anchors.centerIn: parent
            text: window.signs[parent.level] ?? "–"
            color: parent.level === "warn" ? "#191919" : "#ffffff"
            font.pixelSize: 12
            font.bold: true
        }
    }

    component Tile: Rectangle {
        id: tile
        property string name
        property var use
        property var heat
        Layout.fillWidth: true
        implicitHeight: tileText.implicitHeight + Kirigami.Units.gridUnit * 1.5
        radius: 14
        color: Qt.alpha(Kirigami.Theme.textColor, 0.06)
        ColumnLayout {
            id: tileText
            anchors.fill: parent
            anchors.margins: Kirigami.Units.gridUnit * 0.75
            spacing: 2
            QQC2.Label { text: tile.name; opacity: 0.7 }
            QQC2.Label {
                text: typeof tile.use === "number" ? Math.round(tile.use) + " %" : "–"
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 2
                font.weight: Font.DemiBold
            }
            QQC2.Label { text: typeof tile.heat === "number" ? Math.round(tile.heat) + " °C" : qsTr("No temperature"); opacity: 0.7 }
        }
    }

    StackLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.gridUnit * 1.5
        currentIndex: Bench.running ? 1 : window.finished ? 2 : 0

        // Start
        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Icon {
                source: "org.airlyos.benchmark"
                fallback: "utilities-system-monitor"
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 96
                Layout.preferredHeight: 96
            }
            Kirigami.Heading {
                text: qsTr("How well does this computer run?")
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: qsTr("Measures the desktop at rest and in motion, then loads the CPU and GPU fully. It takes about 6 minutes.\n\nPlug in the charger, close your other apps, and leave the computer alone until it asks you to shake a window. The fans will get loud. It stops by itself if the computer gets too hot.")
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                Layout.fillWidth: true
                Layout.maximumWidth: Kirigami.Units.gridUnit * 28
                Layout.alignment: Qt.AlignHCenter
            }
            QQC2.Label {
                visible: Bench.error !== ""
                text: Bench.error
                color: Kirigami.Theme.negativeTextColor
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                Layout.fillWidth: true
            }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.largeSpacing
                QQC2.Button {
                    text: qsTr("Quick Trial")
                    onClicked: Bench.start(true)
                    QQC2.ToolTip.text: qsTr("About a minute: too short to judge heat")
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                }
                QQC2.Button {
                    text: qsTr("Start")
                    highlighted: true
                    focus: true
                    onClicked: Bench.start(false)
                }
            }
            Item { Layout.fillHeight: true }
            QQC2.Label { visible: Bench.reports.length > 0; text: qsTr("Earlier reports"); opacity: 0.7 }
            Flow {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                Repeater {
                    model: Bench.reports
                    QQC2.Button {
                        required property var modelData
                        text: modelData.when
                        flat: true
                        onClicked: Qt.openUrlExternally(modelData.url)
                    }
                }
            }
        }

        // Running
        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing
            QQC2.Label {
                text: Bench.part.step ? qsTr("Part %1 of %2").arg(Bench.part.step).arg(Bench.part.steps) : ""
                opacity: 0.7
            }
            Kirigami.Heading {
                text: Bench.part.title ?? qsTr("Getting ready…")
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: Bench.part.say ?? ""
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            // Drawn plainly: the style's own bar glides from value to value, which costs frames.
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 8
                radius: 4
                color: Qt.alpha(Kirigami.Theme.textColor, 0.12)
                Accessible.role: Accessible.ProgressBar
                Accessible.name: qsTr("Progress of this part")
                Rectangle {
                    width: Math.max(height, parent.width * Math.min(1, Bench.reading.done ?? 0))
                    height: parent.height
                    radius: 4
                    color: Kirigami.Theme.highlightColor
                }
            }
            RowLayout {
                Layout.topMargin: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.largeSpacing
                Tile { name: qsTr("CPU"); use: Bench.reading.cpu; heat: Bench.reading.cpuTemp }
                Tile { name: qsTr("GPU"); use: Bench.reading.gpu; heat: Bench.reading.gpuTemp }
            }
            Item { Layout.fillHeight: true }
            QQC2.Button {
                text: qsTr("Stop")
                Layout.alignment: Qt.AlignRight
                onClicked: Bench.stop()
            }
        }

        // The outcome
        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Sign { level: Bench.result.state ?? "none" }
                Kirigami.Heading {
                    level: 3
                    text: Bench.result.text ?? ""
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
            Repeater {
                model: Bench.result.notes ?? []
                QQC2.Label {
                    required property string modelData
                    text: modelData
                    wrapMode: Text.Wrap
                    opacity: 0.7
                    Layout.fillWidth: true
                }
            }
            QQC2.ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: availableWidth
                ListView {
                    clip: true
                    model: Bench.result.levels ?? []
                    delegate: RowLayout {
                        id: row
                        required property var modelData
                        width: ListView.view.width
                        height: Kirigami.Units.gridUnit * 2.4
                        spacing: Kirigami.Units.largeSpacing
                        Sign { level: row.modelData.state }
                        ColumnLayout {
                            spacing: 0
                            Layout.fillWidth: true
                            QQC2.Label { text: row.modelData.label; elide: Text.ElideRight; Layout.fillWidth: true }
                            QQC2.Label { text: row.modelData.result; opacity: 0.7; font: Kirigami.Theme.smallFont }
                        }
                        ColumnLayout {
                            spacing: 0
                            Layout.rightMargin: Kirigami.Units.gridUnit
                            QQC2.Label { text: row.modelData.measured; font.weight: Font.DemiBold; Layout.alignment: Qt.AlignRight }
                            QQC2.Label { text: row.modelData.recommended; opacity: 0.7; font: Kirigami.Theme.smallFont; Layout.alignment: Qt.AlignRight }
                        }
                    }
                }
            }
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                QQC2.Button { text: qsTr("Done"); onClicked: Bench.clear() }
                Item { Layout.fillWidth: true }
                QQC2.Button { text: qsTr("Show in Files"); onClicked: Bench.openFolder() }
                QQC2.Button { text: qsTr("Open Full Report"); highlighted: true; onClicked: Bench.openReport() }
            }
        }
    }
}
