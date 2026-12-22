// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Airly Runner: a cat in the menu bar that runs faster the busier the processor is. Its menu
// shows processor, memory, storage and network use. The numbers come from Plasma's own system
// statistics service (ksystemstats), which System Monitor uses too.

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.ksysguard.sensors as Sensors
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.plasmoid
import org.airlyos.shell as Shell

PlasmoidItem {
    id: root

    // The five frames of one stride (images/runner-N.svg, drawn by branding/runner_frames.py).
    readonly property int frameCount: 5
    property int frame: 0

    readonly property real load: Math.max(0, Math.min(100, cpu.value || 0))
    // One frame every 150 ms when idle, down to every 30 ms when the processor is fully busy.
    readonly property int frameInterval: Math.round(150 - load * 1.2)
    // With animations switched off (Motion: Reduced), the cat stands still.
    readonly property bool animate: Kirigami.Units.longDuration > 0

    function run(command) {
        executable.connectSource(command)
    }

    preferredRepresentation: compactRepresentation
    Plasmoid.icon: "utilities-system-monitor"
    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    toolTipMainText: i18nc("@info:tooltip", "Processor %1", cpu.formattedValue || "–")
    toolTipSubText: i18nc("@info:tooltip", "Memory %1 used", memoryUsed.formattedValue || "–")

    // While the menu is closed only the processor is watched; the rest update while it is open.
    Sensors.Sensor { id: cpu; sensorId: "cpu/all/usage"; updateRateLimit: 1000 }
    Sensors.Sensor { id: memoryUsed; sensorId: "memory/physical/used"; updateRateLimit: 2000 }
    Sensors.Sensor { id: memoryTotal; sensorId: "memory/physical/total"; enabled: root.expanded }
    Sensors.Sensor { id: memoryPercent; sensorId: "memory/physical/usedPercent"; enabled: root.expanded; updateRateLimit: 2000 }
    Sensors.Sensor { id: diskUsed; sensorId: "disk/all/used"; enabled: root.expanded }
    Sensors.Sensor { id: diskTotal; sensorId: "disk/all/total"; enabled: root.expanded }
    Sensors.Sensor { id: diskPercent; sensorId: "disk/all/usedPercent"; enabled: root.expanded }
    Sensors.Sensor { id: download; sensorId: "network/all/download"; enabled: root.expanded; updateRateLimit: 1000 }
    Sensors.Sensor { id: upload; sensorId: "network/all/upload"; enabled: root.expanded; updateRateLimit: 1000 }

    P5Support.DataSource {
        id: executable
        engine: "executable"
        onNewData: sourceName => disconnectSource(sourceName)
    }

    Timer {
        interval: root.frameInterval
        repeat: true
        // Not behind a full-screen app, where nobody sees it.
        running: root.animate && !Shell.Desk.menuBarCovered && root.compactRepresentationItem !== null && root.compactRepresentationItem.visible
        onTriggered: root.frame = (root.frame + 1) % root.frameCount
    }

    compactRepresentation: PlasmaComponents.ToolButton {
        id: button

        // A capsule behind the cat while its menu is open (and a fainter one on hover), like the
        // other symbols in the menu bar; it gives a little when pressed.
        topInset: 3
        bottomInset: 3
        background: Rectangle {
            radius: height / 2
            color: Qt.alpha(Kirigami.Theme.textColor, button.checked || button.down ? 0.2 : button.hovered ? 0.1 : 0)
            scale: button.down ? 0.92 : 1
            Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
            Behavior on scale { SpringAnimation { spring: 5; damping: 0.28; epsilon: 0.002 } }
        }
        display: PlasmaComponents.AbstractButton.IconOnly
        text: i18nc("@action:button", "Runner")
        checkable: true
        checked: root.expanded
        onClicked: root.expanded = !root.expanded
        Accessible.description: root.toolTipMainText

        // As tall as every symbol in the menu bar (15 px at 100 %): the cat fills 14.7/18 of its frame.
        readonly property int catHeight: Math.round(Kirigami.Units.iconSizes.small * 1.15)
        readonly property int catWidth: Math.round(catHeight * 28 / 18)
        Layout.preferredWidth: catWidth + Kirigami.Units.largeSpacing * 2
        Layout.fillHeight: true

        // All five frames stay loaded; only the current one is shown, so running costs no reloads.
        contentItem: Item {
            implicitWidth: button.catWidth
            implicitHeight: button.catHeight
            Repeater {
                model: root.frameCount
                Kirigami.Icon {
                    required property int index
                    anchors.centerIn: parent
                    width: button.catWidth
                    height: button.catHeight
                    source: Qt.resolvedUrl("../images/runner-%1.svg".arg(index))
                    isMask: true
                    color: Kirigami.Theme.textColor
                    animated: false
                    roundToIconSize: false  // the cat isn't square; keep it at its own size
                    visible: index === root.frame
                }
            }
        }
    }

    fullRepresentation: ColumnLayout {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 16
        Layout.minimumWidth: Kirigami.Units.gridUnit * 14
        spacing: Kirigami.Units.largeSpacing

        Meter {
            title: i18nc("@title", "Processor")
            iconName: "cpu-symbolic"
            value: root.load
            detail: cpu.formattedValue
        }
        Meter {
            title: i18nc("@title", "Memory")
            iconName: "memory-symbolic"
            value: memoryPercent.value || 0
            detail: i18nc("@info used of total", "%1 of %2", memoryUsed.formattedValue, memoryTotal.formattedValue)
        }
        Meter {
            title: i18nc("@title", "Storage")
            iconName: "drive-harddisk-symbolic"
            value: diskPercent.value || 0
            detail: i18nc("@info used of total", "%1 of %2", diskUsed.formattedValue, diskTotal.formattedValue)
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Icon {
                source: "network-transmit-receive-symbolic"
                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                Layout.preferredHeight: Kirigami.Units.iconSizes.small
            }
            PlasmaComponents.Label {
                text: i18nc("@title", "Network")
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            PlasmaComponents.Label {
                text: i18nc("@info download and upload speed", "↓ %1   ↑ %2", download.formattedValue, upload.formattedValue)
                opacity: 0.75
            }
        }

        Kirigami.Separator {
            Layout.fillWidth: true
        }
        PlasmaComponents.Button {
            Layout.alignment: Qt.AlignHCenter
            text: i18nc("@action:button", "Open System Monitor")
            icon.name: "utilities-system-monitor"
            onClicked: {
                root.expanded = false
                root.run("plasma-systemmonitor")
            }
        }
    }

    // One row of the menu: a symbol, a name, the amount used and a slim bar.
    component Meter: ColumnLayout {
        id: meter

        property string title
        property string iconName
        property string detail
        property real value  // 0 to 100

        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.rightMargin: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon {
                source: meter.iconName
                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                Layout.preferredHeight: Kirigami.Units.iconSizes.small
            }
            PlasmaComponents.Label {
                text: meter.title
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            PlasmaComponents.Label {
                text: meter.detail || "–"
                opacity: 0.75
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 6
            radius: 3
            color: Qt.alpha(Kirigami.Theme.textColor, 0.12)
            Rectangle {
                width: parent.width * Math.max(0, Math.min(100, meter.value)) / 100
                height: parent.height
                radius: parent.radius
                color: Kirigami.Theme.highlightColor
                Behavior on width { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
            }
        }
    }
}
