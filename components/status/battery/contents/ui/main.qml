// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// The battery in the menu bar, like a Mac's: the charge as a number and a battery shape that
// fills (red when low, a bolt while charging). Its menu shows the power source, the time left,
// the energy mode and a way to Battery settings. Hidden on computers without a battery.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.kcmutils as KCMUtils
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.private.battery
import org.kde.plasma.private.batterymonitor as BatteryMonitor
import org.airlyos.shell as Shell

PlasmoidItem {
    id: root

    readonly property bool present: battery.hasInternalBatteries
    readonly property int percent: Math.round(battery.percent)
    readonly property bool charging: battery.pluggedIn && battery.state === BatteryControlModel.Charging
    readonly property bool full: battery.pluggedIn && (battery.state === BatteryControlModel.FullyCharged || percent >= 100)
    readonly property bool low: !battery.pluggedIn && percent <= 20

    function remaining() {
        const msec = battery.smoothedRemainingMsec || battery.remainingMsec
        if (!msec || msec <= 0) {
            return ""
        }
        const minutes = Math.round(msec / 60000)
        const hours = Math.floor(minutes / 60)
        const time = "%1:%2".arg(hours).arg(String(minutes % 60).padStart(2, "0"))
        return root.charging ? i18nc("@info time until full", "%1 until full", time)
                             : i18nc("@info time left on battery", "%1 remaining", time)
    }

    function profileName(profile) {
        switch (profile) {
        case "power-saver": return i18nc("@option energy mode", "Low Power")
        case "balanced": return i18nc("@option energy mode", "Automatic")
        case "performance": return i18nc("@option energy mode", "High Power")
        }
        return profile
    }

    preferredRepresentation: compactRepresentation
    Plasmoid.status: present ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.HiddenStatus
    Plasmoid.icon: "battery-good-symbolic"
    toolTipMainText: i18nc("@info:tooltip", "Battery %1%", percent)
    toolTipSubText: remaining()

    // Only one panel at a time: another one opening closes this one.
    Shell.OnePanel {
        id: onePanel
        open: root.expanded
        onDismissed: root.expanded = false
        onTookOver: openSoon.restart()
    }
    // Opens once the panel that was open has gone, or it would take the keyboard and close this.
    Timer {
        id: openSoon
        interval: 120
        onTriggered: root.expanded = true
    }
    function toggle() {
        if (!root.expanded && onePanel.closeOthers()) {
            openSoon.restart()
        } else {
            openSoon.stop()
            root.expanded = !root.expanded
        }
    }

    BatteryControlModel { id: battery }
    BatteryMonitor.PowerProfilesControl {
        id: profiles
        isSilent: !root.expanded
    }

    // The battery shape: an outline with a nub, filled as far as the charge; a bolt while the
    // power adapter is in.
    component Glyph: Item {
        id: glyph
        property color ink: Kirigami.Theme.textColor
        // About as tall as every symbol in the menu bar (15 px at 100 %); a box looks bigger than a
        // line drawing of the same height, so it is a pixel shorter.
        implicitHeight: Math.round(Kirigami.Units.iconSizes.small * 0.875)
        implicitWidth: Math.round(implicitHeight * 2.15)

        Rectangle {
            id: body
            width: parent.width - nub.width - 1
            height: parent.height
            radius: height * 0.3
            color: "transparent"
            border.width: 1 / Screen.devicePixelRatio
            border.color: Qt.alpha(glyph.ink, 0.45)

            Rectangle {
                x: 2
                y: 2
                height: parent.height - 4
                width: Math.max(1.5, (parent.width - 4) * Math.min(100, root.percent) / 100)
                radius: Math.max(1, parent.radius - 2)
                // Like a Mac's: red when low, yellow in Low Power mode, otherwise the menu bar's ink.
                color: root.low ? "#ff453a" : (profiles.activeProfile === "power-saver" ? "#ffd60a" : glyph.ink)
            }
            // The bolt, cut out of the fill.
            Shape {
                id: bolt
                anchors.centerIn: parent
                width: parent.height * 0.62
                height: parent.height * 0.95
                visible: battery.pluggedIn
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: glyph.ink
                    strokeColor: Kirigami.Theme.backgroundColor
                    strokeWidth: 1
                    joinStyle: ShapePath.RoundJoin
                    scale: Qt.size(bolt.width / 10, bolt.height / 16)
                    PathSvg { path: "M 6 0 L 0 9 L 4.6 9 L 3.6 16 L 10 6.6 L 5.4 6.6 Z" }
                }
            }
        }
        Rectangle {
            id: nub
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(1.5, glyph.height * 0.13)
            height: glyph.height * 0.36
            radius: width / 2
            color: Qt.alpha(glyph.ink, 0.45)
        }
    }

    compactRepresentation: PlasmaComponents.ToolButton {
        id: button
        // A capsule behind the symbol while its menu is open (and a fainter one on hover), like a Mac's.
        topInset: 3
        bottomInset: 3
        background: Rectangle {
            radius: height / 2
            color: Qt.alpha(Kirigami.Theme.textColor, button.checked || button.down ? 0.2 : button.hovered ? 0.1 : 0)
            Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
        }
        display: PlasmaComponents.AbstractButton.IconOnly
        text: i18nc("@action:button", "Battery")
        checkable: true
        checked: root.expanded
        onClicked: root.toggle()
        Layout.preferredWidth: implicitContentWidth + Kirigami.Units.largeSpacing * 2
        Layout.fillHeight: true
        Accessible.description: root.toolTipMainText

        contentItem: RowLayout {
            spacing: Kirigami.Units.smallSpacing + 1
            PlasmaComponents.Label {
                text: i18nc("@label battery charge", "%1%", root.percent)
                font.family: "Inter"
                font.pointSize: 10
                color: Kirigami.Theme.textColor
            }
            Glyph {
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }

    fullRepresentation: ColumnLayout {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 15
        Layout.minimumWidth: Kirigami.Units.gridUnit * 13
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
            Layout.topMargin: Kirigami.Units.smallSpacing
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: i18nc("@title", "Battery")
                font.weight: Font.Bold
            }
            PlasmaComponents.Label {
                text: i18nc("@label battery charge", "%1%", root.percent)
                opacity: 0.7
            }
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
            Layout.topMargin: Kirigami.Units.smallSpacing
            text: battery.pluggedIn ? i18nc("@info", "Power Source: Power Adapter") : i18nc("@info", "Power Source: Battery")
            opacity: 0.7
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
            visible: text !== ""
            text: root.full ? i18nc("@info", "Fully Charged") : root.remaining()
            opacity: 0.7
        }

        Divider { visible: profiles.isPowerProfileDaemonInstalled && profiles.profiles.length > 0 }
        PlasmaComponents.Label {
            Layout.leftMargin: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
            visible: profiles.isPowerProfileDaemonInstalled && profiles.profiles.length > 0
            text: i18nc("@title", "Energy Mode")
            font.weight: Font.DemiBold
            opacity: 0.7
        }
        Repeater {
            model: profiles.isPowerProfileDaemonInstalled ? profiles.profiles : []
            MenuRow {
                required property string modelData
                text: root.profileName(modelData)
                current: profiles.activeProfile === modelData
                onClicked: profiles.setProfile(modelData)
            }
        }

        Divider {}
        MenuRow {
            text: i18nc("@action:inmenu", "Battery Settings…")
            onClicked: {
                root.expanded = false
                KCMUtils.KCMLauncher.openSystemSettings("kcm_powerdevilprofilesconfig")
            }
        }
    }
}
