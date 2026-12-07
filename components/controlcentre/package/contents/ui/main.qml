// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// Control Centre: the menu-bar button with two switches. It opens one panel of glass tiles laid
// out like macOS Tahoe's: Wi-Fi and what is playing at the top; Bluetooth and Dark Mode; Focus
// (do not disturb), Night Shift and Screenshot; display brightness; sound; then Mission Control,
// Launchpad, Lock Screen and System Settings. Every control drives Plasma's own service, so it
// stays in step with System Settings and the rest of the desktop; the words beside a switch open
// its page in System Settings.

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
import org.kde.plasma.plasma5support as P5Support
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

    // Night Shift (KDE's Night Light). KWin reports whether it is switched on in the settings
    // and whether it is tinting the screen now; read each time the panel opens.
    property bool nightLightEnabled: false
    property bool nightLightRunning: false
    readonly property bool nightShiftOn: nightLightRunning && !NightLightInhibitor.inhibited

    // Runs a command line (through the shell); used for the actions at the bottom.
    function run(command) {
        executable.connectSource(command)
    }
    function readNightLight() {
        nightLightProbe.connectSource("busctl --user get-property org.kde.KWin /org/kde/KWin/NightLight"
            + " org.kde.KWin.NightLight enabled running")
    }
    // Like the Mac's Night Shift switch: on turns it on now, off turns it off. While it is on in
    // the settings it is paused and resumed, as Plasma's own switch does; if it is off there,
    // it's switched on to stay on (KDE's "always on" mode) until switched off again.
    function toggleNightShift() {
        if (nightLightRunning || NightLightInhibitor.inhibited) {
            NightLightInhibitor.toggleInhibition()
        } else {
            run("kwriteconfig6 --file kwinrc --group NightColor --key Active true"
                + " && kwriteconfig6 --file kwinrc --group NightColor --key Mode Constant"
                + " && busctl --user call org.kde.KWin /KWin org.kde.KWin reconfigure")
        }
        nightLightRecheck.restart()
    }
    function act(command) {
        root.expanded = false
        run(command)
    }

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

    onExpandedChanged: {
        if (root.expanded) {
            now = new Date()
            readNightLight()
        }
    }

    PlasmaNM.AvailableDevices { id: availableDevices }
    PlasmaNM.EnabledConnections { id: enabledConnections }
    PlasmaNM.Handler { id: networkHandler }
    PlasmaNM.NetworkStatus { id: networkStatus }
    NotificationManager.Settings { id: notificationSettings; live: true }
    ScreenBrightnessControl { id: screenBrightness; isSilent: root.expanded }
    Mpris.Mpris2Model { id: mpris }

    P5Support.DataSource {
        id: executable
        engine: "executable"
        onNewData: sourceName => disconnectSource(sourceName)
    }
    P5Support.DataSource {
        id: nightLightProbe
        engine: "executable"
        onNewData: (sourceName, data) => {
            const lines = (data.stdout || "").trim().split("\n")
            root.nightLightEnabled = lines[0] === "b true"
            root.nightLightRunning = lines[1] === "b true"
            disconnectSource(sourceName)
        }
    }
    Timer {
        id: nightLightRecheck
        interval: 600
        onTriggered: root.readNightLight()
    }

    compactRepresentation: PlasmaComponents.ToolButton {
        icon.name: "vanguard-control-centre-symbolic"
        display: PlasmaComponents.AbstractButton.IconOnly
        text: i18nc("@action:button", "Control Centre")
        // The same room as every status item in the menu bar, so they're evenly spaced.
        Layout.preferredWidth: Kirigami.Units.iconSizes.small + Kirigami.Units.largeSpacing * 2
        Layout.fillHeight: true
        checkable: true
        checked: root.expanded
        onClicked: root.expanded = !root.expanded
    }

    // Four columns of square cells, like Tahoe's; a tile spans one or more of them.
    fullRepresentation: ColumnLayout {
        id: panel

        readonly property real cell: Math.round(Kirigami.Units.gridUnit * 3.5)
        readonly property real gap: Math.round(Kirigami.Units.largeSpacing * 1.5)
        function span(cells) {
            return cells * cell + (cells - 1) * gap
        }

        Layout.preferredWidth: span(4)
        Layout.minimumWidth: span(4)
        Layout.maximumWidth: span(4)
        spacing: gap

        GridLayout {
            columns: 4
            rowSpacing: panel.gap
            columnSpacing: panel.gap

            PillToggle {
                Layout.columnSpan: 2
                Layout.preferredWidth: panel.span(2)
                Layout.preferredHeight: panel.cell
                title: root.wifiAvailable ? i18nc("@title", "Wi-Fi") : i18nc("@title", "Network")
                iconName: root.wifiAvailable ? "network-wireless-symbolic" : "network-wired-symbolic"
                checked: root.wifiAvailable ? root.wifiOn : root.networkName !== ""
                subtitle: root.networkName !== "" ? root.networkName
                    : (root.wifiOn ? i18nc("@info", "Not Connected") : i18nc("@info", "Off"))
                onToggled: if (root.wifiAvailable) networkHandler.enableWireless(!root.wifiOn)
                onDetailsRequested: root.openSettings("kcm_networkmanagement")
            }
            NowPlayingTile {
                Layout.columnSpan: 2
                Layout.rowSpan: 2
                Layout.preferredWidth: panel.span(2)
                Layout.preferredHeight: panel.span(2)
                player: root.player
            }
            CircleButton {
                Layout.preferredWidth: panel.cell
                Layout.preferredHeight: panel.cell
                title: i18nc("@title", "Bluetooth")
                iconName: "bluetooth-symbolic"
                checkable: true
                checked: root.bluetoothOn
                available: root.bluetoothAvailable
                onClicked: root.toggleBluetooth()
            }
            CircleButton {
                Layout.preferredWidth: panel.cell
                Layout.preferredHeight: panel.cell
                title: i18nc("@title", "Dark Mode")
                iconName: "vanguard-dark-mode-symbolic"
                checkable: true
                checked: DarkModeControl.darkMode
                onClicked: DarkModeControl.darkMode = !DarkModeControl.darkMode
            }
            PillToggle {
                Layout.columnSpan: 2
                Layout.preferredWidth: panel.span(2)
                Layout.preferredHeight: panel.cell
                title: i18nc("@title do not disturb", "Focus")
                iconName: "weather-clear-night-symbolic"
                checked: root.focusOn
                subtitle: root.focusOn ? i18nc("@info", "Do Not Disturb") : ""
                onToggled: root.toggleFocus()
                onDetailsRequested: root.openSettings("kcm_notifications")
            }
            CircleButton {
                Layout.preferredWidth: panel.cell
                Layout.preferredHeight: panel.cell
                title: i18nc("@title", "Night Shift")
                iconName: "redshift-status-on"
                checkable: true
                checked: root.nightShiftOn
                onClicked: root.toggleNightShift()
            }
            CircleButton {
                Layout.preferredWidth: panel.cell
                Layout.preferredHeight: panel.cell
                title: i18nc("@title", "Screenshot")
                iconName: "camera-photo-symbolic"
                onClicked: root.act("spectacle")
            }
        }

        // Display brightness, one slider per screen that can change it.
        Repeater {
            model: screenBrightness.isBrightnessAvailable ? screenBrightness.displays : null
            delegate: LevelSlider {
                required property string displayName
                required property string label
                required property int brightness
                required property int maxBrightness
                required property int index

                Layout.preferredWidth: panel.span(4)
                Layout.preferredHeight: Math.round(panel.cell * 1.1)
                title: index === 0 ? i18nc("@title", "Display") : label
                lowIcon: "display-brightness-low-symbolic"
                highIcon: "display-brightness-symbolic"
                from: 0
                to: maxBrightness
                value: brightness
                onMoved: value => screenBrightness.setBrightness(displayName, Math.round(value))
            }
        }

        // Sound: the default output; the button at the end picks another.
        LevelSlider {
            Layout.preferredWidth: panel.span(4)
            Layout.preferredHeight: Math.round(panel.cell * 1.1)
            visible: !!root.sink
            title: i18nc("@title", "Sound")
            lowIcon: root.sink && (root.sink.muted || root.sink.volume === 0)
                ? "audio-volume-muted-symbolic" : "audio-volume-low-symbolic"
            highIcon: "audio-volume-high-symbolic"
            from: 0
            to: root.normalVolume
            value: root.sink && !root.sink.muted ? root.sink.volume : 0
            onMoved: value => {
                root.sink.muted = false
                root.sink.volume = Math.round(value)
            }
            onLowIconClicked: root.sink.muted = !root.sink.muted

            CircleButton {
                width: Kirigami.Units.iconSizes.medium + Kirigami.Units.smallSpacing
                height: width
                title: i18nc("@action:button", "Sound Output")
                iconName: "audio-speakers-symbolic"
                onClicked: root.openSettings("kcm_pulseaudio")
            }
        }

        // Everyday actions, one press each.
        RowLayout {
            spacing: panel.gap

            CircleButton {
                Layout.preferredWidth: panel.cell
                Layout.preferredHeight: panel.cell
                title: i18nc("@action:button", "Mission Control")
                iconName: "window-duplicate-symbolic"
                onClicked: root.act("busctl --user call org.kde.kglobalaccel /component/kwin"
                    + " org.kde.kglobalaccel.Component invokeShortcut s Overview")
            }
            CircleButton {
                Layout.preferredWidth: panel.cell
                Layout.preferredHeight: panel.cell
                title: i18nc("@action:button", "Launchpad")
                iconName: "view-app-grid-symbolic"
                onClicked: root.act("busctl --user call org.vanguard.Dock /Dock org.vanguard.Dock toggleLaunchpad")
            }
            CircleButton {
                Layout.preferredWidth: panel.cell
                Layout.preferredHeight: panel.cell
                title: i18nc("@action:button", "Lock Screen")
                iconName: "system-lock-screen-symbolic"
                onClicked: root.act("loginctl lock-session")
            }
            CircleButton {
                Layout.preferredWidth: panel.cell
                Layout.preferredHeight: panel.cell
                title: i18nc("@action:button", "System Settings")
                iconName: "preferences-system-symbolic"
                onClicked: root.act("systemsettings")
            }
        }
    }
}
