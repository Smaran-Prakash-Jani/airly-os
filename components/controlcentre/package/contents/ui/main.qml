// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// Control Centre, like macOS Tahoe's: the menu-bar button with two switches opens panes of glass
// that float over the desktop on their own, with no panel around them. The default set and order
// are Tahoe's: Wi-Fi and what is playing; Bluetooth and KDE Connect (for AirDrop); Focus, Mission
// Control and Screen Mirroring; Display; Sound; Dark Mode, Calculator, Timer and Screenshot.
// "Edit Controls" removes controls and adds others (Night Shift, Launchpad, Lock Screen, ...).
// Panes take a four-column grid in order, each in the first place it fits, as on a Mac. In Edit
// Controls a control's corner handle resizes it (a button to a pill, Now Playing to a wide bar):
// its glass stretches after the pointer like liquid and the others spring to their new places.
// Every control drives Plasma's own service, so it stays in step with System Settings; the words
// beside a switch open its page in System Settings.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import org.kde.bluezqt as BluezQt
import org.kde.kcmutils as KCMUtils
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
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
    // lines; the first name is the one shown. Without a Wi-Fi card the pane shows the network.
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
    // and whether it is tinting the screen now; read each time Control Centre opens.
    property bool nightLightEnabled: false
    property bool nightLightRunning: false
    readonly property bool nightShiftOn: nightLightRunning && !NightLightInhibitor.inhibited

    // Open, and whether its controls are being edited. The menu-bar button (for the screen and
    // the menu bar's height) is kept once it exists.
    property bool open: false
    property bool editing: false
    property var button: null
    // When Control Centre last closed because another window took the focus: a click on its
    // menu-bar button right then (which took the focus) shouldn't open it again.
    property double closedAt: 0
    onOpenChanged: {
        if (open) {
            now = new Date()
            readNightLight()
        } else {
            editing = false
        }
    }
    onEditingChanged: if (!editing) endResize()

    // Every control there is. `size`: pill (two cells wide), circle (one cell), square (two by
    // two) or slider (the full width), its own size; see sizesOf() for the others it can take.
    // `section` groups them in Edit Controls.
    readonly property var catalogue: ({
        "wifi": { size: "pill", section: i18nc("@title", "Connectivity"), title: root.wifiAvailable ? i18nc("@title", "Wi-Fi") : i18nc("@title", "Network"), icon: "network-wireless-symbolic" },
        "bluetooth": { size: "circle", section: i18nc("@title", "Connectivity"), title: i18nc("@title", "Bluetooth"), icon: "bluetooth-symbolic" },
        "kdeconnect": { size: "circle", section: i18nc("@title", "Connectivity"), title: i18nc("@title", "KDE Connect"), icon: "kdeconnect-symbolic" },
        "nowplaying": { size: "square", section: i18nc("@title", "Now Playing"), title: i18nc("@title", "Now Playing"), icon: "media-playback-start-symbolic" },
        "focus": { size: "pill", section: i18nc("@title", "Focus"), title: i18nc("@title do not disturb", "Focus"), icon: "weather-clear-night-symbolic" },
        "missioncontrol": { size: "circle", section: i18nc("@title", "Windows"), title: i18nc("@title", "Mission Control"), icon: "view-grid-symbolic" },
        "mirroring": { size: "circle", section: i18nc("@title", "Windows"), title: i18nc("@title", "Screen Mirroring"), icon: "window-duplicate-symbolic" },
        "launchpad": { size: "circle", section: i18nc("@title", "Windows"), title: i18nc("@title", "Launchpad"), icon: "view-app-grid-symbolic" },
        "display": { size: "slider", section: i18nc("@title", "Display"), title: i18nc("@title", "Display"), icon: "display-brightness-symbolic" },
        "darkmode": { size: "circle", section: i18nc("@title", "Display"), title: i18nc("@title", "Dark Mode"), icon: "vanguard-dark-mode-symbolic" },
        "nightshift": { size: "circle", section: i18nc("@title", "Display"), title: i18nc("@title", "Night Shift"), icon: "redshift-status-on" },
        "sound": { size: "slider", section: i18nc("@title", "Sound"), title: i18nc("@title", "Sound"), icon: "audio-volume-high-symbolic" },
        "timer": { size: "circle", section: i18nc("@title", "Clock"), title: i18nc("@title", "Timer"), icon: "timer-symbolic" },
        "stopwatch": { size: "circle", section: i18nc("@title", "Clock"), title: i18nc("@title", "Stopwatch"), icon: "chronometer-symbolic" },
        "alarm": { size: "circle", section: i18nc("@title", "Clock"), title: i18nc("@title", "Alarm"), icon: "alarm-symbolic" },
        "calculator": { size: "circle", section: i18nc("@title", "Utilities"), title: i18nc("@title", "Calculator"), icon: "accessories-calculator-symbolic" },
        "screenshot": { size: "circle", section: i18nc("@title", "Utilities"), title: i18nc("@title", "Screenshot"), icon: "camera-photo-symbolic" },
        "recording": { size: "circle", section: i18nc("@title", "Utilities"), title: i18nc("@title", "Screen Recording"), icon: "media-record-symbolic" },
        "lock": { size: "circle", section: i18nc("@title", "Utilities"), title: i18nc("@title", "Lock Screen"), icon: "system-lock-screen-symbolic" },
        "settings": { size: "circle", section: i18nc("@title", "Utilities"), title: i18nc("@title", "System Settings"), icon: "preferences-system-symbolic" }
    })
    readonly property var sizes: ({ pill: [2, 1], circle: [1, 1], square: [2, 2], wide: [4, 1], slider: [4, 1] })
    // The sizes a control can take: buttons and switches round or as a pill, Now Playing square
    // or as a wide bar; sliders keep the full width.
    function sizesOf(id) {
        const own = catalogue[id].size
        return own === "circle" || own === "pill" ? ["circle", "pill"] : own === "square" ? ["square", "wide"] : [own]
    }
    // Sizes chosen in Edit Controls, by control.
    readonly property var chosenSizes: {
        const result = {}
        for (const entry of Plasmoid.configuration.sizes || []) {
            const colon = entry.indexOf(":")
            if (colon > 0) {
                result[entry.substring(0, colon)] = entry.substring(colon + 1)
            }
        }
        return result
    }
    function sizeOf(id) {
        const wanted = id === resizingId ? liveSize : chosenSizes[id]
        return wanted && sizesOf(id).indexOf(wanted) >= 0 ? wanted : catalogue[id].size
    }
    function setSize(id, size) {
        const list = (Plasmoid.configuration.sizes || []).filter(entry => !entry.startsWith(id + ":"))
        if (size !== catalogue[id].size) {
            list.push(id + ":" + size)
        }
        Plasmoid.configuration.sizes = list
    }

    // Resizing a control: which, at what size now, and how far the pointer is past that size
    // (the control stretches part of the way after it, like liquid, and snaps back on release).
    property string resizingId: ""
    property string liveSize: ""
    property string resizeFrom: ""
    property real stretchX: 0
    property real stretchY: 0
    function beginResize(id) {
        resizeFrom = sizeOf(id)
        liveSize = resizeFrom
        stretchX = 0
        stretchY = 0
        resizingId = id
    }
    function moveResize(dx, dy, cell, span) {
        const from = sizes[resizeFrom]
        const wantWidth = span(from[0]) + dx
        const wantHeight = span(from[1]) + dy
        let best = liveSize
        let bestDistance = Infinity
        for (const size of sizesOf(resizingId)) {
            const [width, height] = sizes[size]
            const distance = (span(width) - wantWidth) ** 2 + (span(height) - wantHeight) ** 2
            if (distance < bestDistance) {
                bestDistance = distance
                best = size
            }
        }
        liveSize = best
        const [width, height] = sizes[best]
        const rubber = past => Math.max(-cell * 0.4, Math.min(cell * 0.4, past * 0.3))
        stretchX = rubber(wantWidth - span(width))
        stretchY = rubber(wantHeight - span(height))
    }
    function endResize() {
        if (resizingId === "") {
            return
        }
        setSize(resizingId, liveSize)
        stretchX = 0
        stretchY = 0
        resizingId = ""
    }
    // macOS Tahoe's own set and order (also the default in config/main.xml).
    readonly property var defaultControls: ["wifi", "nowplaying", "bluetooth", "kdeconnect", "focus", "missioncontrol",
        "mirroring", "display", "sound", "darkmode", "calculator", "timer", "screenshot"]
    readonly property var sectionOrder: [i18nc("@title", "Connectivity"), i18nc("@title", "Now Playing"), i18nc("@title", "Focus"),
        i18nc("@title", "Windows"), i18nc("@title", "Display"), i18nc("@title", "Sound"), i18nc("@title", "Clock"), i18nc("@title", "Utilities")]

    // The controls shown: the chosen ones this computer can use, in order.
    readonly property var chosen: (Plasmoid.configuration.controls || []).filter(id => id in catalogue)
    readonly property var shown: chosen.filter(id => available(id))
    function available(id) {
        if (id === "display") {
            return screenBrightness.isBrightnessAvailable
        }
        if (id === "sound") {
            return !!root.sink
        }
        return true
    }

    // Places each control in the first free spot of a four-column grid, row by row.
    readonly property var placements: {
        const taken = []
        const isFree = (column, row, width, height) => {
            for (let y = row; y < row + height; ++y) {
                for (let x = column; x < column + width; ++x) {
                    if (taken[y] && taken[y][x]) {
                        return false
                    }
                }
            }
            return true
        }
        const result = []
        for (const id of shown) {
            const [width, height] = sizes[sizeOf(id)]
            let placed = false
            for (let row = 0; !placed; ++row) {
                for (let column = 0; column + width <= 4 && !placed; ++column) {
                    if (isFree(column, row, width, height)) {
                        for (let y = row; y < row + height; ++y) {
                            taken[y] = taken[y] || []
                            for (let x = column; x < column + width; ++x) {
                                taken[y][x] = true
                            }
                        }
                        result.push({ id: id, column: column, row: row, width: width, height: height })
                        placed = true
                    }
                }
            }
        }
        return result
    }
    readonly property int rows: placements.reduce((most, place) => Math.max(most, place.row + place.height), 0)
    readonly property var placementOf: {
        const result = {}
        for (const place of placements) {
            result[place.id] = place
        }
        return result
    }

    // The panes, one per control shown and kept while the layout changes (so they move to their
    // new places instead of being made again there).
    ListModel { id: tiles }
    onShownChanged: syncTiles()
    Component.onCompleted: syncTiles()
    function syncTiles() {
        for (let i = tiles.count - 1; i >= 0; --i) {
            if (shown.indexOf(tiles.get(i).control) < 0) {
                tiles.remove(i)
            }
        }
        for (const id of shown) {
            let known = false
            for (let i = 0; i < tiles.count && !known; ++i) {
                known = tiles.get(i).control === id
            }
            if (!known) {
                tiles.append({ control: id })
            }
        }
    }

    function setControls(list) {
        Plasmoid.configuration.controls = list
    }
    function removeControl(id) {
        setControls(chosen.filter(other => other !== id))
    }
    function addControl(id) {
        setControls(chosen.concat([id]))
    }

    // Runs a command line (through the shell).
    function run(command) {
        executable.connectSource(command)
    }
    function act(command) {
        root.open = false
        run(command)
    }
    function openSettings(module) {
        root.open = false
        KCMUtils.KCMLauncher.openSystemSettings(module)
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

    // Plasma's own popup is never shown (Plasma needs one to show the button at all): asked to
    // expand (its shortcut, say), it opens the panes instead.
    fullRepresentation: Item {}
    onExpandedChanged: {
        if (root.expanded) {
            // Closed again on the next turn: Plasma ignores a change made while it is still
            // handling this one.
            Qt.callLater(() => root.expanded = false)
            root.open = !root.open
        }
    }

    PlasmaNM.AvailableDevices { id: availableDevices }
    PlasmaNM.EnabledConnections { id: enabledConnections }
    PlasmaNM.Handler { id: networkHandler }
    PlasmaNM.NetworkStatus { id: networkStatus }
    NotificationManager.Settings { id: notificationSettings; live: true }
    ScreenBrightnessControl { id: screenBrightness; isSilent: root.open }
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

    // The menu-bar button: the symbol on a capsule of glass while Control Centre is open, as on a Mac.
    compactRepresentation: MouseArea {
        id: compact
        Layout.preferredWidth: Kirigami.Units.iconSizes.small + Kirigami.Units.largeSpacing * 2
        Layout.fillHeight: true
        // Where Control Centre opens: this button's screen, below its bar.
        readonly property string screenName: Screen.name
        readonly property real barHeight: Window.height
        hoverEnabled: true
        onClicked: {
            if (!root.open && Date.now() - root.closedAt < 400) {
                return
            }
            root.open = !root.open
        }
        Component.onCompleted: root.button = compact
        Accessible.role: Accessible.Button
        Accessible.name: root.toolTipMainText

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 3
            anchors.bottomMargin: 3
            radius: height / 2
            color: Qt.alpha(Kirigami.Theme.textColor, root.open || compact.pressed ? 0.2 : compact.containsMouse ? 0.1 : 0)
            Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
        }
        Kirigami.Icon {
            anchors.centerIn: parent
            // As tall as every symbol in the menu bar (15 px at 100 %): the switches fill 13/16 of
            // the square.
            width: Math.round(Kirigami.Units.iconSizes.small * 1.15)
            height: width
            roundToIconSize: false
            source: "vanguard-control-centre-symbolic"
            isMask: true
            color: Kirigami.Theme.textColor
        }
    }

    // The floating panes: a see-through window over the screen, below the menu bar. A click
    // outside the panes, or Escape, closes it, like on a Mac.
    Window {
        id: overlay

        readonly property real barHeight: root.button && root.button.barHeight > 0 ? root.button.barHeight : Kirigami.Units.gridUnit * 1.75
        readonly property real cell: Math.round(Kirigami.Units.gridUnit * 3.6)
        readonly property real gap: Math.round(Kirigami.Units.gridUnit * 0.75)
        readonly property real margin: Math.round(Kirigami.Units.gridUnit * 0.6)
        readonly property real pitch: cell + gap
        function span(cells) {
            return cells * cell + (cells - 1) * gap
        }

        visible: root.open || fadeOut.running
        color: "transparent"
        screen: {
            const screens = Qt.application.screens
            const name = root.button ? root.button.screenName : ""
            for (let i = 0; i < screens.length; ++i) {
                if (screens[i].name === name) {
                    return screens[i]
                }
            }
            return screens[0]
        }
        width: screen ? screen.width : 1280
        height: screen ? screen.height - barHeight : 800
        LayerShell.Window.scope: "vanguard-controlcentre"
        LayerShell.Window.layer: LayerShell.Window.LayerTop
        LayerShell.Window.anchors: LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand

        onVisibleChanged: if (visible) requestActivate()
        onActiveChanged: {
            if (!active && root.open && !root.editing) {
                root.closedAt = Date.now()
                root.open = false
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.open = false
        }

        Item {
            id: content
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: {
                if (root.editing) {
                    root.editing = false
                } else {
                    root.open = false
                }
            }

            // Opens like Tahoe's: the panes spring out of the menu bar at full strength, their glass
            // growing with them (glass can't fade, so a fade-in would show it before the panes).
            // Closing is a quick fade.
            opacity: root.open ? 1 : 0
            Behavior on opacity {
                NumberAnimation { id: fadeOut; duration: root.open ? 0 : 110; easing.type: Easing.InCubic }
            }

            // The controls, right-aligned under the menu bar's right end.
            Item {
                id: panes
                x: overlay.width - width - overlay.margin
                y: overlay.margin
                width: overlay.span(4)
                height: overlay.span(Math.max(1, root.rows))
                Behavior on height { enabled: overlay.visible; SpringAnimation { spring: 5; damping: 0.3; epsilon: 0.25 } }
                transformOrigin: Item.TopRight
                scale: root.open ? 1 : 0.9
                Behavior on scale {
                    NumberAnimation {
                        duration: root.open ? 300 : 110
                        easing.type: root.open ? Easing.OutBack : Easing.InCubic
                        easing.overshoot: 1.15
                    }
                }

                // Clicks between the panes don't close Control Centre.
                MouseArea { anchors.fill: parent }

                Repeater {
                    model: tiles
                    delegate: Item {
                        id: place
                        required property string control
                        readonly property var spot: root.placementOf[control] || null
                        readonly property bool resizing: root.resizingId === control
                        readonly property bool resizable: root.sizesOf(control).length > 1

                        visible: spot !== null
                        z: resizing ? 2 : 0
                        x: spot ? spot.column * overlay.pitch : 0
                        y: spot ? spot.row * overlay.pitch : 0
                        width: (spot ? overlay.span(spot.width) : overlay.cell) + (resizing ? root.stretchX : 0)
                        height: (spot ? overlay.span(spot.height) : overlay.cell) + (resizing ? root.stretchY : 0)
                        // Springs, a little loose, like Liquid Glass: up and down quicker than
                        // sideways, so panes make way before others slide past.
                        Behavior on x { enabled: overlay.visible; SpringAnimation { spring: 2.8; damping: 0.26; epsilon: 0.25 } }
                        Behavior on y { enabled: overlay.visible; SpringAnimation { spring: 5; damping: 0.3; epsilon: 0.25 } }
                        Behavior on width { enabled: overlay.visible; SpringAnimation { spring: 2.4; damping: 0.22; epsilon: 0.25 } }
                        Behavior on height { enabled: overlay.visible; SpringAnimation { spring: 5; damping: 0.3; epsilon: 0.25 } }

                        // A pane on the move stretches a little along its way and narrows
                        // across it, like a drop of liquid, then settles round again.
                        property real velocityX: 0
                        property real velocityY: 0
                        property real lastX: x
                        property real lastY: y
                        property double lastTime: 0
                        onXChanged: measure()
                        onYChanged: measure()
                        function measure() {
                            const now = Date.now()
                            const elapsed = Math.max(8, now - lastTime)
                            velocityX = lastTime > 0 ? (x - lastX) / elapsed * 1000 : 0
                            velocityY = lastTime > 0 ? (y - lastY) / elapsed * 1000 : 0
                            lastX = x
                            lastY = y
                            lastTime = now
                            settle.restart()
                        }
                        Timer {
                            id: settle
                            interval: 60
                            onTriggered: {
                                place.velocityX = 0
                                place.velocityY = 0
                            }
                        }
                        readonly property real stretchAlongX: Math.min(0.08, Math.abs(velocityX) / 6000)
                        readonly property real stretchAlongY: Math.min(0.08, Math.abs(velocityY) / 6000)
                        transform: Scale {
                            origin.x: place.width / 2
                            origin.y: place.height / 2
                            xScale: 1 + place.stretchAlongX - place.stretchAlongY / 2
                            yScale: 1 + place.stretchAlongY - place.stretchAlongX / 2
                        }

                        // A control added in Edit Controls springs up from smaller.
                        property real appear: 1
                        scale: appear
                        Behavior on appear { SpringAnimation { spring: 4; damping: 0.28; epsilon: 0.01 } }
                        Component.onCompleted: {
                            if (overlay.visible) {
                                appear = 0.5
                                appear = 1
                            }
                        }

                        Loader {
                            id: content
                            anchors.fill: parent
                            enabled: !root.editing
                            sourceComponent: root.controls[place.control] || null
                        }

                        // In Edit Controls: a button to take the control out at its top-left, and
                        // a handle to resize it at its bottom-right. Both step aside while a
                        // control is being resized.
                        GlassTile {
                            readonly property bool shown: root.editing && root.resizingId === ""
                            opacity: shown ? 1 : 0
                            visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
                            x: -width / 3
                            y: -height / 3
                            width: Kirigami.Units.iconSizes.smallMedium + 2
                            height: width
                            glass: false
                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width * 0.45
                                height: 2
                                radius: 1
                                color: Kirigami.Theme.textColor
                            }
                            TapHandler { onTapped: root.removeControl(place.control) }
                            Accessible.role: Accessible.Button
                            Accessible.name: i18nc("@action:button %1 is a control", "Remove %1", root.catalogue[place.control].title)
                        }
                        ResizeHandle {
                            anchors.fill: parent
                            visible: opacity > 0
                            opacity: place.resizable && root.editing && (root.resizingId === "" || place.resizing) ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
                            radius: content.item && content.item.radius !== undefined ? content.item.radius : height / 2
                            onStarted: root.beginResize(place.control)
                            onMoved: (dx, dy) => root.moveResize(dx, dy, overlay.cell, overlay.span)
                            onFinished: root.endResize()
                        }
                    }
                }
            }

            // Edit Controls, under the panes; "Done" while editing.
            GlassTile {
                id: editButton
                anchors.top: panes.bottom
                anchors.topMargin: overlay.gap
                anchors.horizontalCenter: panes.horizontalCenter
                width: editLabel.implicitWidth + Kirigami.Units.largeSpacing * 3
                height: editLabel.implicitHeight + Kirigami.Units.smallSpacing * 3
                PlasmaComponents.Label {
                    id: editLabel
                    anchors.centerIn: parent
                    text: root.editing ? i18nc("@action:button", "Done") : i18nc("@action:button", "Edit Controls")
                }
                TapHandler { onTapped: root.editing = !root.editing }
                Accessible.role: Accessible.Button
                Accessible.name: editLabel.text
            }

            // The controls not shown, to add, beside the panes while editing.
            Gallery {
                visible: root.editing
                anchors.top: panes.top
                anchors.right: panes.left
                anchors.rightMargin: overlay.gap * 2
                width: Kirigami.Units.gridUnit * 16
                height: Math.max(panes.height, Kirigami.Units.gridUnit * 18)
                catalogue: root.catalogue
                sectionOrder: root.sectionOrder
                chosen: root.chosen
                onAddRequested: id => root.addControl(id)
                onResetRequested: root.setControls(root.defaultControls)
            }
        }
    }

    // What each control is, by name.
    readonly property var controls: ({
        "wifi": wifiControl, "bluetooth": bluetoothControl, "kdeconnect": kdeconnectControl,
        "nowplaying": nowPlayingControl, "focus": focusControl, "missioncontrol": missionControl,
        "mirroring": mirroringControl, "launchpad": launchpadControl, "display": displayControl,
        "darkmode": darkModeControl, "nightshift": nightShiftControl, "sound": soundControl,
        "timer": timerControl, "stopwatch": stopwatchControl, "alarm": alarmControl,
        "calculator": calculatorControl, "screenshot": screenshotControl, "recording": recordingControl,
        "lock": lockControl, "settings": settingsControl
    })

    Component {
        id: wifiControl
        ControlButton {
            checkable: true
            details: true
            title: root.catalogue.wifi.title
            iconName: root.wifiAvailable ? "network-wireless-symbolic" : "network-wired-symbolic"
            checked: root.wifiAvailable ? root.wifiOn : root.networkName !== ""
            subtitle: root.networkName !== "" ? root.networkName
                : (root.wifiOn ? i18nc("@info", "Not Connected") : i18nc("@info", "Off"))
            onClicked: if (root.wifiAvailable) networkHandler.enableWireless(!root.wifiOn)
            onDetailsRequested: root.openSettings("kcm_networkmanagement")
        }
    }
    Component {
        id: bluetoothControl
        ControlButton {
            title: root.catalogue.bluetooth.title
            iconName: root.catalogue.bluetooth.icon
            checkable: true
            checked: root.bluetoothOn
            available: root.bluetoothAvailable
            onClicked: root.toggleBluetooth()
        }
    }
    Component {
        id: kdeconnectControl
        ControlButton {
            title: root.catalogue.kdeconnect.title
            iconName: root.catalogue.kdeconnect.icon
            onClicked: root.act("kdeconnect-app")
        }
    }
    Component {
        id: nowPlayingControl
        NowPlayingTile {
            player: root.player
        }
    }
    Component {
        id: focusControl
        ControlButton {
            checkable: true
            details: true
            title: root.catalogue.focus.title
            iconName: root.catalogue.focus.icon
            checked: root.focusOn
            subtitle: root.focusOn ? i18nc("@info", "Do Not Disturb") : ""
            onClicked: root.toggleFocus()
            onDetailsRequested: root.openSettings("kcm_notifications")
        }
    }
    Component {
        id: missionControl
        ControlButton {
            title: root.catalogue.missioncontrol.title
            iconName: root.catalogue.missioncontrol.icon
            onClicked: root.act("busctl --user call org.kde.kglobalaccel /component/kwin"
                + " org.kde.kglobalaccel.Component invokeShortcut s Overview")
        }
    }
    Component {
        id: mirroringControl
        ControlButton {
            title: root.catalogue.mirroring.title
            iconName: root.catalogue.mirroring.icon
            onClicked: root.openSettings("kcm_kscreen")
        }
    }
    Component {
        id: launchpadControl
        ControlButton {
            title: root.catalogue.launchpad.title
            iconName: root.catalogue.launchpad.icon
            onClicked: root.act("busctl --user call org.vanguard.Dock /Dock org.vanguard.Dock toggleLaunchpad")
        }
    }
    Component {
        id: displayControl
        // The first screen that can change its brightness (a laptop's own, usually).
        Item {
            LevelSlider {
                anchors.fill: parent
                title: root.catalogue.display.title
                lowIcon: "display-brightness-low-symbolic"
                highIcon: "display-brightness-symbolic"
                from: 0
                to: displays.count > 0 ? displays.itemAt(0).maxBrightness : 1
                value: displays.count > 0 ? displays.itemAt(0).brightness : 0
                onMoved: value => {
                    if (displays.count > 0) {
                        screenBrightness.setBrightness(displays.itemAt(0).displayName, Math.round(value))
                    }
                }
            }
            Repeater {
                id: displays
                model: screenBrightness.displays
                delegate: Item {
                    required property string displayName
                    required property int brightness
                    required property int maxBrightness
                    visible: false
                }
            }
        }
    }
    Component {
        id: darkModeControl
        ControlButton {
            title: root.catalogue.darkmode.title
            iconName: root.catalogue.darkmode.icon
            checkable: true
            checked: DarkModeControl.darkMode
            onClicked: DarkModeControl.darkMode = !DarkModeControl.darkMode
        }
    }
    Component {
        id: nightShiftControl
        ControlButton {
            title: root.catalogue.nightshift.title
            iconName: root.catalogue.nightshift.icon
            checkable: true
            checked: root.nightShiftOn
            onClicked: root.toggleNightShift()
        }
    }
    Component {
        id: soundControl
        LevelSlider {
            title: root.catalogue.sound.title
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

            // The output: speakers, headphones... picked in System Settings.
            CircleButton {
                width: Kirigami.Units.iconSizes.medium + Kirigami.Units.smallSpacing
                height: width
                glass: false
                iconShare: 0.5
                title: i18nc("@action:button", "Sound Output")
                iconName: "audio-speakers-symbolic"
                onClicked: root.openSettings("kcm_pulseaudio")
            }
        }
    }
    Component {
        id: timerControl
        ControlButton {
            title: root.catalogue.timer.title
            iconName: root.catalogue.timer.icon
            onClicked: root.act("kclock --page Timers")
        }
    }
    Component {
        id: stopwatchControl
        ControlButton {
            title: root.catalogue.stopwatch.title
            iconName: root.catalogue.stopwatch.icon
            onClicked: root.act("kclock --page Stopwatch")
        }
    }
    Component {
        id: alarmControl
        ControlButton {
            title: root.catalogue.alarm.title
            iconName: root.catalogue.alarm.icon
            onClicked: root.act("kclock --page Alarms")
        }
    }
    Component {
        id: calculatorControl
        ControlButton {
            title: root.catalogue.calculator.title
            iconName: root.catalogue.calculator.icon
            onClicked: root.act("kcalc")
        }
    }
    Component {
        id: screenshotControl
        ControlButton {
            title: root.catalogue.screenshot.title
            iconName: root.catalogue.screenshot.icon
            onClicked: root.act("spectacle")
        }
    }
    Component {
        id: recordingControl
        ControlButton {
            title: root.catalogue.recording.title
            iconName: root.catalogue.recording.icon
            onClicked: root.act("spectacle --record region")
        }
    }
    Component {
        id: lockControl
        ControlButton {
            title: root.catalogue.lock.title
            iconName: root.catalogue.lock.icon
            onClicked: root.act("loginctl lock-session")
        }
    }
    Component {
        id: settingsControl
        ControlButton {
            title: root.catalogue.settings.title
            iconName: root.catalogue.settings.icon
            onClicked: root.act("systemsettings")
        }
    }
}
