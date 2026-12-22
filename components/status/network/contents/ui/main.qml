// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Wi-Fi in the menu bar, like a Mac's: the fan shows the signal (Ethernet shows its own sign).
// The menu turns Wi-Fi on and off, shows the network in use and the others in reach, joins one
// with a click (asking for its password right there when it needs one) and leads to the
// settings. Everything goes through NetworkManager, as Plasma's own network widget does.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.kcmutils as KCMUtils
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.networkmanagement as PlasmaNM
import org.kde.plasma.plasmoid
import org.airlyos.shell as Shell

PlasmoidItem {
    id: root

    // What the menu bar shows, read from Plasma's icon name for the connection:
    // "wifi" with a strength of 0 … 3, "wired", or "off".
    readonly property string iconName: connectionIcon.connectionIcon || ""
    readonly property string kind: iconName.indexOf("wireless") >= 0 && iconName.indexOf("disconnected") < 0 && iconName.indexOf("offline") < 0 ? "wifi"
                                  : iconName.indexOf("wired") >= 0 && iconName.indexOf("disconnected") < 0 ? "wired"
                                  : "off"
    readonly property int strength: {
        const match = iconName.match(/(\d+)/)
        const value = match ? parseInt(match[1]) : (kind === "wifi" ? 100 : 0)
        return value >= 70 ? 3 : value >= 40 ? 2 : value > 0 ? 1 : 0
    }
    readonly property bool wifiAvailable: availableDevices.wirelessDeviceAvailable
    readonly property bool wifiOn: enabledConnections.wirelessEnabled && enabledConnections.wirelessHwEnabled

    // The network whose password is being typed, by its unique name.
    property string joining: ""

    function signalLevel(signal) {
        return signal >= 70 ? 3 : signal >= 40 ? 2 : signal > 0 ? 1 : 0
    }
    // A Wi-Fi network in range that isn't the one in use.
    function inReach(network) {
        return wifiAvailable && network.Type === PlasmaNM.Enums.Wireless
            && network.ConnectionState !== PlasmaNM.Enums.Activated && network.ConnectionState !== PlasmaNM.Enums.Activating
            && (network.Signal || 0) > 0
    }
    function openSettings() {
        root.expanded = false
        KCMUtils.KCMLauncher.openSystemSettings("kcm_networkmanagement")
    }

    preferredRepresentation: compactRepresentation
    Plasmoid.icon: "network-wireless-symbolic"
    toolTipMainText: kind === "wired" ? i18nc("@info:tooltip", "Ethernet") : i18nc("@info:tooltip", "Wi-Fi")
    toolTipSubText: networkStatus.activeConnections || ""

    onExpandedChanged: {
        joining = ""
        if (expanded && wifiOn) {
            handler.requestScan()
        }
    }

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

    PlasmaNM.ConnectionIcon { id: connectionIcon }
    PlasmaNM.AvailableDevices { id: availableDevices }
    PlasmaNM.EnabledConnections { id: enabledConnections }
    PlasmaNM.NetworkStatus { id: networkStatus }
    PlasmaNM.Handler { id: handler }
    PlasmaNM.NetworkModel { id: networkModel }
    PlasmaNM.AppletProxyModel {
        id: connections
        sourceModel: networkModel
    }

    // The Wi-Fi fan: a dot and two arcs; the ones beyond the signal's strength are faint. The
    // drawing sits in an Item of the glyph's size (a Shape would size itself from its drawing).
    component WifiGlyph: Item {
        id: fan
        property int level: 3
        property color ink: Kirigami.Theme.textColor
        readonly property real s: height / 12
        readonly property real cx: width / 2
        readonly property real cy: height - s * 0.6
        implicitHeight: Math.round(Kirigami.Units.iconSizes.small * 0.78)
        implicitWidth: Math.round(implicitHeight * 1.36)

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: "transparent"
                fillColor: Qt.alpha(fan.ink, fan.level >= 1 ? 1 : 0.3)
                startX: fan.cx
                startY: fan.cy
                PathAngleArc {
                    centerX: fan.cx; centerY: fan.cy
                    radiusX: fan.s * 1.5; radiusY: radiusX
                    startAngle: -135; sweepAngle: 90
                    moveToStart: false
                }
                PathLine { x: fan.cx; y: fan.cy }
            }
            ShapePath {
                strokeColor: Qt.alpha(fan.ink, fan.level >= 2 ? 1 : 0.3)
                strokeWidth: fan.s * 1.55
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: fan.cx; centerY: fan.cy
                    radiusX: fan.s * 5.0; radiusY: radiusX
                    startAngle: -135; sweepAngle: 90
                }
            }
            ShapePath {
                strokeColor: Qt.alpha(fan.ink, fan.level >= 3 ? 1 : 0.3)
                strokeWidth: fan.s * 1.55
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: fan.cx; centerY: fan.cy
                    radiusX: fan.s * 8.6; radiusY: radiusX
                    startAngle: -135; sweepAngle: 90
                }
            }
        }
    }

    // Ethernet, like a Mac's: two angle brackets around three dots.
    component WiredGlyph: Item {
        id: wired
        property color ink: Kirigami.Theme.textColor
        readonly property real s: height / 12
        implicitHeight: Math.round(Kirigami.Units.iconSizes.small * 0.78)
        implicitWidth: Math.round(implicitHeight * 1.5)

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: wired.ink
                strokeWidth: wired.s * 1.5
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg {
                    path: "M %1 %2 L %3 %4 L %1 %5 M %6 %2 L %7 %4 L %6 %5"
                        .arg(wired.s * 4).arg(wired.s * 1.5).arg(wired.s * 0.9).arg(wired.height / 2).arg(wired.height - wired.s * 1.5)
                        .arg(wired.width - wired.s * 4).arg(wired.width - wired.s * 0.9)
                }
            }
        }
        Repeater {
            model: 3
            Rectangle {
                required property int index
                width: wired.s * 1.7
                height: width
                radius: width / 2
                color: wired.ink
                x: wired.width / 2 - width / 2 + (index - 1) * wired.s * 3.2
                y: wired.height / 2 - height / 2
            }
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
        text: root.toolTipMainText
        checkable: true
        checked: root.expanded
        onClicked: root.toggle()
        Layout.preferredWidth: implicitContentWidth + Kirigami.Units.largeSpacing * 2
        Layout.fillHeight: true
        Accessible.description: root.toolTipSubText

        contentItem: Item {
            // As tall as every symbol in the menu bar (15 px at 100 %): the fan and the brackets
            // fill 10/12 of their box. (The menu's badges keep the smaller size.)
            readonly property int glyphHeight: Math.round(Kirigami.Units.iconSizes.small * 1.12)
            implicitWidth: root.kind === "wired" ? wiredGlyph.implicitWidth : wifiGlyph.implicitWidth
            implicitHeight: wifiGlyph.implicitHeight
            WifiGlyph {
                id: wifiGlyph
                implicitHeight: parent.glyphHeight
                anchors.centerIn: parent
                width: implicitWidth
                height: implicitHeight
                visible: root.kind !== "wired"
                level: root.kind === "wifi" ? root.strength : 0
                opacity: root.kind === "off" ? 0.55 : 1
            }
            WiredGlyph {
                id: wiredGlyph
                implicitHeight: parent.glyphHeight
                anchors.centerIn: parent
                width: implicitWidth
                height: implicitHeight
                visible: root.kind === "wired"
            }
        }
    }

    // One network in the menu: a round badge with its sign, the name and a lock if it has one.
    component NetworkRow: PlasmaComponents.ItemDelegate {
        id: row
        required property var model
        readonly property bool wireless: row.model.Type === PlasmaNM.Enums.Wireless
        readonly property bool connected: row.model.ConnectionState === PlasmaNM.Enums.Activated
        readonly property bool busy: row.model.ConnectionState === PlasmaNM.Enums.Activating
        readonly property bool secured: row.model.SecurityType !== undefined && row.model.SecurityType !== PlasmaNM.Enums.NoneSecurity
        readonly property bool saved: (row.model.Uuid || "") !== ""

        Layout.fillWidth: true
        leftPadding: Kirigami.Units.largeSpacing
        rightPadding: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
        topPadding: Kirigami.Units.smallSpacing
        bottomPadding: Kirigami.Units.smallSpacing

        contentItem: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Rectangle {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 1.6
                    Layout.preferredHeight: Layout.preferredWidth
                    radius: width / 2
                    color: row.connected ? Kirigami.Theme.highlightColor : Qt.alpha(Kirigami.Theme.textColor, 0.12)
                    WifiGlyph {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -1
                        width: implicitWidth
                        height: implicitHeight
                        visible: row.wireless
                        level: root.signalLevel(row.model.Signal || 0)
                        ink: row.connected ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                    }
                    WiredGlyph {
                        anchors.centerIn: parent
                        width: implicitWidth
                        height: implicitHeight
                        visible: !row.wireless
                        ink: row.connected ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                    }
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    text: row.model.ItemUniqueName || row.model.Name || ""
                    elide: Text.ElideRight
                    color: row.hovered ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                }
                PlasmaComponents.BusyIndicator {
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    visible: row.busy
                    running: visible
                }
                Kirigami.Icon {
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    visible: row.wireless && row.secured
                    source: "object-locked-symbolic"
                    isMask: true
                    color: row.hovered ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                    opacity: 0.6
                }
            }
            // The password, asked for here when joining a protected network for the first time.
            RowLayout {
                visible: root.joining !== "" && root.joining === row.model.ItemUniqueName
                Layout.leftMargin: Kirigami.Units.gridUnit * 1.6 + Kirigami.Units.largeSpacing
                PlasmaComponents.TextField {
                    id: password
                    Layout.fillWidth: true
                    echoMode: TextInput.Password
                    placeholderText: i18nc("@info:placeholder", "Password")
                    onAccepted: join.clicked()
                    onVisibleChanged: if (visible) forceActiveFocus()
                }
                PlasmaComponents.Button {
                    id: join
                    text: i18nc("@action:button", "Join")
                    enabled: password.text.length > 0
                    onClicked: {
                        handler.addAndActivateConnection(row.model.DevicePath, row.model.SpecificPath, password.text)
                        root.joining = ""
                    }
                }
            }
        }

        onClicked: {
            if (connected || busy) {
                return
            }
            if (saved) {
                handler.activateConnection(row.model.ConnectionPath, row.model.DevicePath, row.model.SpecificPath)
            } else if (wireless && secured) {
                root.joining = row.model.ItemUniqueName
            } else {
                handler.addAndActivateConnection(row.model.DevicePath, row.model.SpecificPath)
            }
        }
    }

    component SectionTitle: PlasmaComponents.Label {
        Layout.leftMargin: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
        Layout.topMargin: Kirigami.Units.smallSpacing
        font.weight: Font.DemiBold
        opacity: 0.6
    }

    // The networks that `accepts` lets through, how many there are, and whether one is connected.
    component NetworkSection: ColumnLayout {
        id: section
        required property var accepts
        property int shown: 0
        property bool connected: false
        function count() {
            let shown = 0
            let connected = false
            for (let i = 0; i < rows.count; ++i) {
                const row = rows.itemAt(i)
                if (row && row.active) {
                    ++shown
                    connected = connected || row.on
                }
            }
            section.shown = shown
            section.connected = connected
        }
        Layout.fillWidth: true
        visible: shown > 0
        spacing: 0
        Repeater {
            id: rows
            model: connections
            onItemAdded: Qt.callLater(section.count)
            onItemRemoved: Qt.callLater(section.count)
            delegate: Loader {
                id: entry
                required property var model
                required property int index
                readonly property bool on: entry.model.ConnectionState === PlasmaNM.Enums.Activated
                Layout.fillWidth: true
                active: section.accepts(entry.model)
                visible: active
                onActiveChanged: Qt.callLater(section.count)
                onOnChanged: Qt.callLater(section.count)
                sourceComponent: NetworkRow { model: entry.model }
            }
        }
    }

    fullRepresentation: ColumnLayout {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 17
        Layout.minimumWidth: Kirigami.Units.gridUnit * 15
        Layout.maximumHeight: Kirigami.Units.gridUnit * 30
        spacing: 0

        // Wi-Fi and its switch; Ethernet on computers without Wi-Fi.
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing
            Layout.topMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: root.wifiAvailable ? i18nc("@title", "Wi-Fi") : i18nc("@title", "Ethernet")
                font.weight: Font.Bold
            }
            PlasmaComponents.Label {
                visible: !root.wifiAvailable
                text: root.kind === "wired" ? i18nc("@info", "Connected") : i18nc("@info", "Not connected")
                opacity: 0.6
            }
            PlasmaComponents.Switch {
                visible: root.wifiAvailable
                checked: root.wifiOn
                onToggled: handler.enableWireless(checked)
                Accessible.name: i18nc("@action:button", "Wi-Fi")
            }
        }

        PlasmaComponents.ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: Math.min(list.implicitHeight, Kirigami.Units.gridUnit * 22)
            visible: !root.wifiAvailable || root.wifiOn
            contentWidth: availableWidth

            ColumnLayout {
                id: list
                width: parent.width
                spacing: 0

                // The network in use, then the saved ones in reach, then the rest. Without Wi-Fi:
                // the wired ones. A heading shows only while its list has something in it.
                SectionTitle {
                    visible: root.wifiAvailable
                    text: inUse.connected ? i18nc("@title", "Connected Network")
                        : inUse.shown > 0 ? i18nc("@title", "Connecting…") : i18nc("@info", "Not Connected")
                }
                NetworkSection {
                    id: inUse
                    accepts: network => (network.Type === PlasmaNM.Enums.Wireless) === root.wifiAvailable
                        && (network.Type === PlasmaNM.Enums.Wireless || network.Type === PlasmaNM.Enums.Wired)
                        && (network.ConnectionState === PlasmaNM.Enums.Activated || network.ConnectionState === PlasmaNM.Enums.Activating
                            || !root.wifiAvailable)
                }
                SectionTitle {
                    visible: root.wifiAvailable && savedNetworks.shown > 0
                    text: i18nc("@title", "Known Networks")
                }
                NetworkSection {
                    id: savedNetworks
                    accepts: network => root.inReach(network) && (network.Uuid || "") !== ""
                }
                SectionTitle {
                    visible: root.wifiAvailable && otherNetworks.shown > 0
                    text: i18nc("@title", "Other Networks")
                }
                NetworkSection {
                    id: otherNetworks
                    accepts: network => root.inReach(network) && (network.Uuid || "") === ""
                }
            }
        }

        Divider {}
        MenuRow {
            text: root.wifiAvailable ? i18nc("@action:inmenu", "Wi-Fi Settings…") : i18nc("@action:inmenu", "Network Settings…")
            onClicked: root.openSettings()
        }
    }
}
