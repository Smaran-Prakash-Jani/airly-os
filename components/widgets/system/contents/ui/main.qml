// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// A system widget in the style of a Mac's battery rings: how busy the processor is and how much
// memory apps are using, each as a ring that fills, with the figure in the middle.

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import org.kde.ksysguard.sensors as Sensors
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    // Fades back while an app is in use and doesn't show on a full-screen Space (Recede.qml).
    Recede { id: recede }
    opacity: recede.shown
    layer.enabled: recede.muted > 0
    layer.effect: MultiEffect { saturation: -recede.muted }

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation
    toolTipMainText: i18nc("@info:tooltip", "Processor %1%, memory %2%", Math.round(cpu.value || 0), Math.round(memory.value || 0))

    Sensors.Sensor {
        id: cpu
        sensorId: "cpu/all/usage"
        updateRateLimit: 2000
    }
    Sensors.Sensor {
        id: memory
        sensorId: "memory/physical/applicationPercent"
        updateRateLimit: 2000
    }

    component Ring: ColumnLayout {
        id: ring
        property real value: 0 // 0 … 100
        property color tint
        property string label
        property bool dark
        property real size
        spacing: size * 0.08

        Item {
            id: dial
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: ring.size
            implicitHeight: ring.size

            // The ring glides when the figure in it changes. It is drawn again only once its end has
            // moved by a pixel: at 165 Hz a glide too small to see cost a hundred redraws of the
            // screen, every two seconds, on a computer at rest.
            property real gliding: Math.max(0, Math.min(100, Math.round(ring.value)))
            Behavior on gliding { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
            readonly property real pixels: Math.PI * (ring.size - arcs.stroke) * Screen.devicePixelRatio
            readonly property real shown: pixels > 0 ? Math.round(gliding / 100 * pixels) / pixels * 100 : gliding

            Shape {
                id: arcs
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                readonly property real stroke: ring.size * 0.12
                ShapePath {
                    strokeColor: Qt.alpha(ring.tint, 0.22)
                    strokeWidth: arcs.stroke
                    fillColor: "transparent"
                    PathAngleArc {
                        centerX: ring.size / 2
                        centerY: ring.size / 2
                        radiusX: (ring.size - arcs.stroke) / 2
                        radiusY: radiusX
                        startAngle: -90
                        sweepAngle: 360
                    }
                }
                ShapePath {
                    strokeColor: ring.tint
                    strokeWidth: arcs.stroke
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: ring.size / 2
                        centerY: ring.size / 2
                        radiusX: (ring.size - arcs.stroke) / 2
                        radiusY: radiusX
                        startAngle: -90
                        sweepAngle: 3.6 * Math.max(0.5, dial.shown)
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                text: Math.round(ring.value) + "%"
                color: ring.dark ? "#f2f2f7" : "#1c1c1e"
                font.family: "Inter"
                font.pixelSize: ring.size * 0.24
                font.weight: Font.DemiBold
            }
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: ring.label
            color: ring.dark ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(0, 0, 0, 0.5)
            font.family: "Inter"
            font.pixelSize: ring.size * 0.17
            font.weight: Font.Medium
        }
    }

    fullRepresentation: Item {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 6
        Layout.minimumHeight: Kirigami.Units.gridUnit * 6
        Layout.preferredWidth: Kirigami.Units.gridUnit * 9
        Layout.preferredHeight: Kirigami.Units.gridUnit * 9

        Card {
            id: card
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing

            RowLayout {
                anchors.centerIn: parent
                spacing: card.width * 0.08
                Ring {
                    size: card.width * 0.36
                    dark: !card.lightBehind
                    tint: !card.lightBehind ? "#0a84ff" : "#007aff"
                    value: cpu.value || 0
                    label: i18nc("@label short for processor", "CPU")
                }
                Ring {
                    size: card.width * 0.36
                    dark: !card.lightBehind
                    tint: !card.lightBehind ? "#30d158" : "#34c759"
                    value: memory.value || 0
                    label: i18nc("@label", "Memory")
                }
            }
        }
    }
}
