// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// Control Centre: the menu-bar button with two switches. It opens one panel with the everyday
// controls, like on a Mac: Wi-Fi, Bluetooth, Focus (do not disturb), Dark Mode, display
// brightness, sound and what is playing. Every control drives Plasma's own service, so it stays
// in step with System Settings and the rest of the desktop; the words beside a switch open its
// page in System Settings.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.bluezqt as BluezQt
import org.kde.kcmutils as KCMUtils
import org.kde.kirigami as Kirigami
import org.kde.notificationmanager as NotificationManager
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.networkmanagement as PlasmaNM
import org.kde.plasma.plasmoid
import org.kde.plasma.private.brightnesscontrolplugin
import org.kde.plasma.private.mpris as Mpris
import org.kde.plasma.private.volume

PlasmoidItem {
    id: root

    // Wi-Fi and the network in use. NetworkStatus lists active connections as "name: state"
    // lines; the first name is the one shown. Without a Wi-Fi card the tile shows the network.
    readonly property bool wifiAvailable: availableDevices.wirelessDeviceAvailable
    readonly property bool wifiOn: wifiAvailable && enabledConnections.wirelessEnabled && enabledConnections.wirelessHwEnabled
    readonly property string networkName: {
        const first = (networkStatus.activeConnections || "").split("\n")[0]
        const colon = first.lastIndexOf(":")
        return colon > 0 ? first.substring(0, colon).trim() : ""
    }

    // Bluetooth.
    readonly property QtObject bluetooth: BluezQt.Manager
    readonly property bool bluetoothAvailable: bluetooth.adapters.length > 0
    readonly property bool bluetoothOn: bluetooth.bluetoothOperational

    // Focus: notifications held back until a time, or by an app (say, during a presentation).
    property date now: new Date()
    readonly property bool focusOn: notificationSettings.notificationsInhibitedByApplication
        || notificationSettings.notificationsInhibitedUntil > now

    // Sound: the default output. 65536 is 100 % in PulseAudio's units.
    readonly property var sink: PreferredDevice.sink
    readonly property real normalVolume: 65536

    readonly property var player: mpris.currentPlayer

    function openSettings(module) {
        root.expanded = false
        KCMUtils.KCMLauncher.openSystemSettings(module)
    }

    function toggleBluetooth() {
        const enable = !bluetoothOn
        bluetooth.bluetoothBlocked = !enable
        for (const adapter of bluetooth.adapters) {
            adapter.powered = enable
        }
    }

    function toggleFocus() {
        if (focusOn) {
            notificationSettings.notificationsInhibitedUntil = undefined
            notificationSettings.revokeApplicationInhibitions()
            notificationSettings.screensMirrored = false
        } else {
            // Until switched off again, like Do Not Disturb on a Mac.
            const until = new Date()
            until.setFullYear(until.getFullYear() + 1)
            notificationSettings.notificationsInhibitedUntil = until
        }
        notificationSettings.save()
    }

    preferredRepresentation: compactRepresentation
    Plasmoid.icon: "vanguard-control-centre-symbolic"
    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    toolTipMainText: i18nc("@info:tooltip", "Control Centre")
    toolTipSubText: ""

    onExpandedChanged: if (root.expanded) now = new Date()

    PlasmaNM.AvailableDevices { id: availableDevices }
    PlasmaNM.EnabledConnections { id: enabledConnections }
    PlasmaNM.Handler { id: networkHandler }
    PlasmaNM.NetworkStatus { id: networkStatus }
    NotificationManager.Settings { id: notificationSettings; live: true }
    ScreenBrightnessControl { id: screenBrightness; isSilent: root.expanded }
    Mpris.Mpris2Model { id: mpris }

    compactRepresentation: PlasmaComponents.ToolButton {
        icon.name: "vanguard-control-centre-symbolic"
        display: PlasmaComponents.AbstractButton.IconOnly
        text: i18nc("@action:button", "Control Centre")
        checkable: true
        checked: root.expanded
        onClicked: root.expanded = !root.expanded
    }

    fullRepresentation: ColumnLayout {
        readonly property real gap: Kirigami.Units.largeSpacing

        Layout.preferredWidth: Kirigami.Units.gridUnit * 20
        Layout.minimumWidth: Kirigami.Units.gridUnit * 18
        spacing: gap

        // Connections on the left; Focus and Dark Mode on the right.
        RowLayout {
            Layout.fillWidth: true
            spacing: parent.gap

            Tile {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: Kirigami.Units.gridUnit * 11

                contentItem: ColumnLayout {
                    spacing: Kirigami.Units.largeSpacing * 1.5

                    Toggle {
                        Layout.fillWidth: true
                        title: root.wifiAvailable ? i18nc("@title", "Wi-Fi") : i18nc("@title", "Network")
                        iconName: root.wifiAvailable ? "network-wireless-symbolic" : "network-wired-symbolic"
                        checked: root.wifiAvailable ? root.wifiOn : root.networkName !== ""
                        subtitle: root.networkName !== "" ? root.networkName
                            : (root.wifiOn ? i18nc("@info", "Not connected") : i18nc("@info", "Off"))
                        onToggled: if (root.wifiAvailable) networkHandler.enableWireless(!root.wifiOn)
                        onDetailsRequested: root.openSettings("kcm_networkmanagement")
                    }
                    Toggle {
                        Layout.fillWidth: true
                        title: i18nc("@title", "Bluetooth")
                        iconName: "bluetooth-symbolic"
                        available: root.bluetoothAvailable
                        checked: root.bluetoothOn
                        subtitle: !root.bluetoothAvailable ? i18nc("@info", "Not available")
                            : (root.bluetoothOn ? i18nc("@info", "On") : i18nc("@info", "Off"))
                        onToggled: root.toggleBluetooth()
                        onDetailsRequested: root.openSettings("kcm_bluetooth")
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                spacing: parent.spacing

                Tile {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentItem: Toggle {
                        title: i18nc("@title do not disturb", "Focus")
                        iconName: "weather-clear-night-symbolic"
                        checked: root.focusOn
                        subtitle: root.focusOn ? i18nc("@info", "On") : i18nc("@info", "Off")
                        onToggled: root.toggleFocus()
                        onDetailsRequested: root.openSettings("kcm_notifications")
                    }
                }
                Tile {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentItem: Toggle {
                        title: i18nc("@title", "Dark Mode")
                        iconName: "vanguard-dark-mode-symbolic"
                        checked: DarkModeControl.darkMode
                        subtitle: DarkModeControl.darkMode ? i18nc("@info", "On") : i18nc("@info", "Off")
                        onToggled: DarkModeControl.darkMode = !DarkModeControl.darkMode
                        onDetailsRequested: root.openSettings("kcm_vanguard_appearance")
                    }
                }
            }
        }

        // Display brightness, one slider per screen that can change it.
        Tile {
            Layout.fillWidth: true
            visible: screenBrightness.isBrightnessAvailable

            contentItem: ColumnLayout {
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents.Label {
                    text: i18nc("@title", "Display")
                    font.weight: Font.DemiBold
                }
                Repeater {
                    model: screenBrightness.displays
                    delegate: PillSlider {
                        required property string displayName
                        required property string label
                        required property int brightness
                        required property int maxBrightness

                        Layout.fillWidth: true
                        name: label
                        iconName: "display-brightness-symbolic"
                        from: 0
                        to: maxBrightness
                        value: brightness
                        onMoved: value => screenBrightness.setBrightness(displayName, Math.round(value))
                    }
                }
            }
        }

        // Sound: the default output.
        Tile {
            Layout.fillWidth: true
            visible: !!root.sink

            contentItem: ColumnLayout {
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents.Label {
                    text: i18nc("@title", "Sound")
                    font.weight: Font.DemiBold
                }
                PillSlider {
                    Layout.fillWidth: true
                    name: i18nc("@label", "Volume")
                    iconName: root.sink && (root.sink.muted || root.sink.volume === 0)
                        ? "audio-volume-muted-symbolic" : "audio-volume-high-symbolic"
                    from: 0
                    to: root.normalVolume
                    value: root.sink && !root.sink.muted ? root.sink.volume : 0
                    onMoved: value => {
                        root.sink.muted = false
                        root.sink.volume = Math.round(value)
                    }
                    onIconClicked: root.sink.muted = !root.sink.muted
                }
            }
        }

        // What is playing, when anything is.
        Tile {
            Layout.fillWidth: true
            visible: !!root.player

            contentItem: NowPlaying {
                player: root.player
            }
        }
    }
}
