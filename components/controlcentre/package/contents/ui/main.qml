// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Control Centre, like macOS Tahoe's: the menu-bar button with two switches opens panes of glass
// that float over the desktop on their own, with no panel around them. The default set and order
// are Tahoe's: Wi-Fi and what is playing; Bluetooth and KDE Connect (for AirDrop); Focus, Mission
// Control and Screen Mirroring; Display; Sound; Dark Mode, Calculator, Timer and Screenshot.
// "Edit Controls" opens a gallery of every control beside it (Night Shift, Launchpad, Lock
// Screen, ...). Panes take a four-column grid in order, each in the first place it fits, as on a
// Mac. In Edit Controls a control is dragged to another place (the others make room as it moves),
// dragged in from the gallery or back out to it, taken out with its minus, or resized with its
// corner handle (a button to a pill, Now Playing to a wide bar): its glass stretches after the
// pointer like liquid and the others spring to their new places.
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
import org.kde.plasma.private.battery as Battery
import org.kde.plasma.private.batterymonitor as BatteryMonitor
import org.kde.plasma.private.brightnesscontrolplugin
import org.kde.plasma.private.mpris as Mpris
import org.kde.plasma.private.sessions as Sessions
import org.kde.plasma.private.volume
import org.airlyos.shell as Shell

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
    // The microphone in use.
    readonly property var source: PreferredDevice.source

    // VPN: whether a VPN or WireGuard connection is up (read each time Control Centre opens),
    // and the VPN app (Proton VPN) that the pane opens.
    property bool vpnOn: false
    property string vpnName: ""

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
            readVpn()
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
        "darkmode": { size: "circle", section: i18nc("@title", "Display"), title: i18nc("@title", "Dark Mode"), icon: "airly-dark-mode-symbolic" },
        "nightshift": { size: "circle", section: i18nc("@title", "Display"), title: i18nc("@title", "Night Shift"), icon: "redshift-status-on" },
        "sound": { size: "slider", section: i18nc("@title", "Sound"), title: i18nc("@title", "Sound"), icon: "audio-volume-high-symbolic" },
        "timer": { size: "circle", section: i18nc("@title", "Clock"), title: i18nc("@title", "Timer"), icon: "timer-symbolic" },
        "stopwatch": { size: "circle", section: i18nc("@title", "Clock"), title: i18nc("@title", "Stopwatch"), icon: "chronometer-symbolic" },
        "alarm": { size: "circle", section: i18nc("@title", "Clock"), title: i18nc("@title", "Alarm"), icon: "alarm-symbolic" },
        "calculator": { size: "circle", section: i18nc("@title", "Utilities"), title: i18nc("@title", "Calculator"), icon: "accessories-calculator-symbolic" },
        "screenshot": { size: "circle", section: i18nc("@title", "Utilities"), title: i18nc("@title", "Screenshot"), icon: "camera-photo-symbolic" },
        "recording": { size: "circle", section: i18nc("@title", "Utilities"), title: i18nc("@title", "Screen Recording"), icon: "media-record-symbolic" },
        "lock": { size: "circle", section: i18nc("@title", "Utilities"), title: i18nc("@title", "Lock Screen"), icon: "system-lock-screen-symbolic" },
        "settings": { size: "circle", section: i18nc("@title", "Utilities"), title: i18nc("@title", "System Settings"), icon: "preferences-system-symbolic" },
        "airplane": { size: "circle", section: i18nc("@title", "Connectivity"), title: i18nc("@title", "Airplane Mode"), icon: "network-flightmode-on" },
        "hotspot": { size: "circle", section: i18nc("@title", "Connectivity"), title: i18nc("@title", "Personal Hotspot"), icon: "network-wireless-hotspot" },
        "vpn": { size: "pill", section: i18nc("@title", "Connectivity"), title: i18nc("@title", "VPN"), icon: "network-vpn-symbolic" },
        "showdesktop": { size: "circle", section: i18nc("@title", "Windows"), title: i18nc("@title", "Show Desktop"), icon: "user-desktop-symbolic" },
        "keyboard": { size: "slider", section: i18nc("@title", "Display"), title: i18nc("@title", "Keyboard Brightness"), icon: "input-keyboard-brightness" },
        "screensaver": { size: "circle", section: i18nc("@title", "Display"), title: i18nc("@title", "Screen Saver"), icon: "preferences-desktop-screensaver-symbolic" },
        "microphone": { size: "circle", section: i18nc("@title", "Sound"), title: i18nc("@title", "Microphone"), icon: "audio-input-microphone-symbolic" },
        "battery": { size: "pill", section: i18nc("@title", "Battery"), title: i18nc("@title", "Battery"), icon: "battery-good-symbolic" },
        "lowpower": { size: "circle", section: i18nc("@title", "Battery"), title: i18nc("@title", "Low Power Mode"), icon: "battery-profile-powersave-symbolic" },
        "keepawake": { size: "circle", section: i18nc("@title", "Battery"), title: i18nc("@title", "Keep Awake"), icon: "system-suspend-inhibited-symbolic" },
        "invert": { size: "circle", section: i18nc("@title", "Accessibility"), title: i18nc("@title", "Invert Colours"), icon: "invertimage-symbolic" },
        "zoom": { size: "circle", section: i18nc("@title", "Accessibility"), title: i18nc("@title", "Zoom"), icon: "zoom-in-symbolic" },
        "accessibility": { size: "circle", section: i18nc("@title", "Accessibility"), title: i18nc("@title", "Accessibility"), icon: "preferences-desktop-accessibility-symbolic" },
        "camera": { size: "circle", section: i18nc("@title", "Utilities"), title: i18nc("@title", "Camera"), icon: "camera-web-symbolic" },
        "terminal": { size: "circle", section: i18nc("@title", "Utilities"), title: i18nc("@title", "Terminal"), icon: "utilities-terminal-symbolic" },
        "colorpicker": { size: "circle", section: i18nc("@title", "Utilities"), title: i18nc("@title", "Colour Picker"), icon: "color-picker" },
        "sleep": { size: "circle", section: i18nc("@title", "Utilities"), title: i18nc("@title", "Sleep"), icon: "system-suspend-symbolic" },
        "switchuser": { size: "circle", section: i18nc("@title", "Utilities"), title: i18nc("@title", "Switch User"), icon: "system-switch-user-symbolic" }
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
        i18nc("@title", "Windows"), i18nc("@title", "Display"), i18nc("@title", "Sound"), i18nc("@title", "Battery"),
        i18nc("@title", "Clock"), i18nc("@title", "Accessibility"), i18nc("@title", "Utilities")]
    readonly property var sectionIcons: {
        const icons = ["network-wireless-symbolic", "media-playback-start-symbolic", "weather-clear-night-symbolic",
            "view-grid-symbolic", "display-brightness-symbolic", "audio-volume-high-symbolic", "battery-good-symbolic",
            "chronometer-symbolic", "preferences-desktop-accessibility-symbolic", "configure-symbolic"]
        const result = {}
        sectionOrder.forEach((section, i) => result[section] = icons[i])
        return result
    }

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
        if (id === "microphone") {
            return !!root.source
        }
        if (id === "keyboard") {
            return keyboardBrightness.isBrightnessAvailable
        }
        if (id === "battery") {
            return power.hasInternalBatteries
        }
        if (id === "lowpower") {
            return profiles.isPowerProfileDaemonInstalled && profiles.profiles.indexOf("power-saver") >= 0
        }
        if (id === "hotspot" || id === "airplane") {
            return root.wifiAvailable || root.bluetoothAvailable
        }
        return true
    }

    // Dragging a control in Edit Controls: one in Control Centre, to move it, or one from the
    // gallery, to add it. Where it was picked up (0..1 across and down), where its middle is now
    // (in the panes' coordinates), and where among the others it would go: -1 for nowhere (over
    // the gallery, or from the gallery and not over Control Centre). The others make room for it.
    property string draggingId: ""
    property bool draggingNew: false
    property point dragGrab: Qt.point(0.5, 0.5)
    property point dragPoint: Qt.point(0, 0)
    property point dragScenePos: Qt.point(0, 0)
    property real dragStartScale: 1
    property int dropIndex: -1
    readonly property var layoutOrder: {
        if (draggingId === "") {
            return shown
        }
        const others = shown.filter(id => id !== draggingId)
        if (dropIndex >= 0) {
            others.splice(Math.min(dropIndex, others.length), 0, draggingId)
        }
        return others
    }
    signal pulseRequested(string id)

    function beginDrag(id, isNew, grab, scenePos, startScale) {
        draggingNew = isNew
        dragGrab = grab
        dragStartScale = startScale
        dropIndex = isNew ? -1 : shown.indexOf(id)
        draggingId = id
        dragTo(scenePos)
    }
    function dragTo(scenePos) {
        if (draggingId === "") {
            return
        }
        dragScenePos = scenePos
        const [columns, rowSpan] = sizes[sizeOf(draggingId)]
        const width = overlay.span(columns)
        const height = overlay.span(rowSpan)
        const at = panes.mapFromItem(null, scenePos.x, scenePos.y)
        dragPoint = Qt.point(at.x - dragGrab.x * width + width / 2, at.y - dragGrab.y * height + height / 2)
        if (overGallery(scenePos)) {
            dropIndex = -1
            return
        }
        const reach = overlay.pitch
        if (at.x < -reach || at.x > panes.width + reach || at.y < -reach || at.y > panes.height + reach) {
            // Away from Control Centre: one from the gallery isn't going in; one being moved
            // keeps the place it had.
            if (draggingNew) {
                dropIndex = -1
            }
            return
        }
        // The place among the others where it would sit nearest to where it is held.
        const others = shown.filter(id => id !== draggingId)
        const distanceAt = index => {
            const order = others.slice()
            order.splice(index, 0, draggingId)
            const spot = placeAll(order).find(place => place.id === draggingId)
            const x = spot.column * overlay.pitch + overlay.span(spot.width) / 2
            const y = spot.row * overlay.pitch + overlay.span(spot.height) / 2
            return (x - dragPoint.x) ** 2 + (y - dragPoint.y) ** 2
        }
        let best = 0
        let bestDistance = Infinity
        for (let i = 0; i <= others.length; ++i) {
            const distance = distanceAt(i)
            if (distance < bestDistance) {
                bestDistance = distance
                best = i
            }
        }
        // Stay put unless the new place is clearly nearer, so the others don't flick to and fro.
        if (dropIndex >= 0 && dropIndex <= others.length && best !== dropIndex && bestDistance > distanceAt(dropIndex) * 0.6) {
            return
        }
        dropIndex = best
    }
    function endDrag() {
        if (draggingId === "") {
            return
        }
        const id = draggingId
        if (dropIndex >= 0) {
            commitOrder(layoutOrder)
        } else if (!draggingNew && overGallery(dragScenePos)) {
            // Dragged back into the gallery: out of Control Centre.
            removeControl(id)
        }
        draggingId = ""
        draggingNew = false
        dropIndex = -1
    }
    function overGallery(scenePos) {
        if (!gallery.visible) {
            return false
        }
        const at = gallery.mapFromItem(null, scenePos.x, scenePos.y)
        return at.x >= 0 && at.y >= 0 && at.x <= gallery.width && at.y <= gallery.height
    }
    // Saves a new order of the controls shown; those this computer can't use keep their places.
    function commitOrder(order) {
        const result = []
        let next = 0
        for (const id of chosen) {
            if (shown.indexOf(id) >= 0) {
                if (next < order.length) {
                    result.push(order[next++])
                }
            } else if (order.indexOf(id) < 0) {
                result.push(id)
            }
        }
        while (next < order.length) {
            result.push(order[next++])
        }
        setControls(result)
    }

    // Places each control in the first free spot of a four-column grid, row by row.
    readonly property var placements: placeAll(layoutOrder)
    function placeAll(order) {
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
        for (const id of order) {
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
    onLayoutOrderChanged: syncTiles()
    Component.onCompleted: syncTiles()
    function syncTiles() {
        for (let i = tiles.count - 1; i >= 0; --i) {
            const id = tiles.get(i).control
            // A control being moved keeps its pane even over the gallery: the pane holds the pointer.
            if (layoutOrder.indexOf(id) < 0 && !(id === draggingId && !draggingNew)) {
                tiles.remove(i)
            }
        }
        for (const id of layoutOrder) {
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
    function readVpn() {
        vpnProbe.connectSource("nmcli -t -f NAME,TYPE connection show --active # " + Date.now())
    }
    // Like the Mac's Low Power Mode: the power-saver profile, or back to balanced.
    function toggleLowPower() {
        profiles.setProfile(profiles.activeProfile === "power-saver" ? "balanced" : "power-saver")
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
    Plasmoid.icon: "airly-control-centre-symbolic"
    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    // No tooltip, like the Mac's menu bar: one that comes up under the pointer can take the first
    // tap, so Control Centre seemed slow to open.
    readonly property string title: i18nc("@title", "Control Centre")
    toolTipMainText: ""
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

    // Only one panel at a time: another one opening closes this one, at once instead of fading
    // away: a window that goes later would take the keyboard with it, and the new menu would close.
    property bool replaced: false
    Shell.OnePanel {
        open: root.open
        onOpenChanged: if (open) root.replaced = false
        onDismissed: {
            root.replaced = true
            root.open = false
        }
    }

    PlasmaNM.AvailableDevices { id: availableDevices }
    PlasmaNM.EnabledConnections { id: enabledConnections }
    PlasmaNM.Handler { id: networkHandler }
    PlasmaNM.NetworkStatus { id: networkStatus }
    NotificationManager.Settings { id: notificationSettings; live: true }
    ScreenBrightnessControl { id: screenBrightness; isSilent: root.open }
    KeyboardBrightnessControl { id: keyboardBrightness; isSilent: root.open }
    Battery.BatteryControlModel { id: power }
    BatteryMonitor.PowerProfilesControl { id: profiles; isSilent: true }
    BatteryMonitor.InhibitionControl { id: inhibitions; isSilent: true }
    Sessions.SessionManagement { id: sessions }
    P5Support.DataSource {
        id: vpnProbe
        engine: "executable"
        onNewData: (sourceName, data) => {
            const vpn = (data.stdout || "").trim().split("\n").find(line => /:(vpn|wireguard)$/.test(line))
            root.vpnOn = !!vpn
            root.vpnName = vpn ? vpn.substring(0, vpn.lastIndexOf(":")).replace(/\\:/g, ":") : ""
            disconnectSource(sourceName)
        }
    }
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
        // Opens as the button goes down, like a Mac's menu bar, not when it comes up again.
        onPressed: {
            if (!root.open && Date.now() - root.closedAt < 400) {
                return
            }
            root.open = !root.open
        }
        Component.onCompleted: root.button = compact
        Accessible.role: Accessible.Button
        Accessible.name: root.title
        Accessible.onPressAction: root.open = !root.open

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
            source: "airly-control-centre-symbolic"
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

        visible: root.open || (fadeOut.running && !root.replaced)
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
        LayerShell.Window.scope: "airly-controlcentre"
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
                        required property int index
                        readonly property var spot: root.placementOf[control] || null
                        readonly property bool resizing: root.resizingId === control
                        readonly property bool resizable: root.sizesOf(control).length > 1
                        // Being dragged: it follows the pointer, lifted a little.
                        readonly property bool held: root.draggingId === control
                        readonly property var heldCells: held ? root.sizes[root.sizeOf(control)] : [1, 1]

                        visible: spot !== null || held
                        // Over the gallery the pane being moved gives way to its ghost there.
                        opacity: held && root.dropIndex < 0 ? 0 : 1
                        z: held ? 3 : resizing ? 2 : 0
                        x: held ? root.dragPoint.x - width / 2 : spot ? spot.column * overlay.pitch : 0
                        y: held ? root.dragPoint.y - height / 2 : spot ? spot.row * overlay.pitch : 0
                        width: held ? overlay.span(heldCells[0]) : (spot ? overlay.span(spot.width) : overlay.cell) + (resizing ? root.stretchX : 0)
                        height: held ? overlay.span(heldCells[1]) : (spot ? overlay.span(spot.height) : overlay.cell) + (resizing ? root.stretchY : 0)
                        // Springs, a little loose, like Liquid Glass: up and down quicker than
                        // sideways, so panes make way before others slide past. A held pane
                        // follows the pointer on a stiff spring, then settles loosely into place.
                        Behavior on x { enabled: overlay.visible; SpringAnimation { spring: place.held ? 14 : 2.8; damping: place.held ? 0.85 : 0.26; epsilon: 0.25 } }
                        Behavior on y { enabled: overlay.visible; SpringAnimation { spring: place.held ? 14 : 5; damping: place.held ? 0.85 : 0.3; epsilon: 0.25 } }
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

                        // A control added in Edit Controls springs up from smaller; a held one
                        // is lifted a little.
                        property real appear: 1
                        property real lift: held ? 1.06 : 1
                        scale: appear * lift
                        Behavior on appear { SpringAnimation { spring: 4; damping: 0.28; epsilon: 0.01 } }
                        Behavior on lift { SpringAnimation { spring: 4.5; damping: 0.3; epsilon: 0.002 } }
                        Component.onCompleted: {
                            if (overlay.visible && !held) {
                                appear = 0.5
                                appear = 1
                            }
                        }

                        // Taken out with its minus: it shrinks away, then the others close up.
                        function leave() {
                            if (!leaving.running) {
                                leaving.start()
                            }
                        }
                        ParallelAnimation {
                            id: leaving
                            NumberAnimation { target: place; property: "appear"; to: 0.3; duration: 170; easing.type: Easing.InBack }
                            NumberAnimation { target: place; property: "opacity"; to: 0; duration: 170 }
                            onFinished: Qt.callLater(root.removeControl, place.control)
                        }
                        // Clicked in the gallery while it is already here: it bounces.
                        SequentialAnimation {
                            id: pulse
                            NumberAnimation { target: place; property: "appear"; to: 1.12; duration: 110; easing.type: Easing.OutQuad }
                            NumberAnimation { target: place; property: "appear"; to: 1; duration: 380; easing.type: Easing.OutBack; easing.overshoot: 2.4 }
                        }
                        Connections {
                            target: root
                            function onPulseRequested(id) {
                                if (id === place.control) {
                                    pulse.restart()
                                }
                            }
                        }

                        Loader {
                            id: content
                            anchors.fill: parent
                            enabled: !root.editing
                            sourceComponent: root.controls[place.control] || null
                        }

                        // In Edit Controls the pane is picked up and moved anywhere but its resize
                        // corner.
                        MouseArea {
                            anchors.fill: parent
                            enabled: root.editing && root.resizingId === ""
                            preventStealing: true
                            cursorShape: place.held ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            property point start
                            property bool moved: false
                            onPressed: pointer => {
                                const corner = Kirigami.Units.gridUnit * 1.3
                                if (place.resizable && pointer.x > width - corner && pointer.y > height - corner) {
                                    pointer.accepted = false
                                    return
                                }
                                start = Qt.point(pointer.x, pointer.y)
                                moved = false
                            }
                            onPositionChanged: pointer => {
                                const scenePos = mapToItem(null, pointer.x, pointer.y)
                                if (!moved) {
                                    if (Math.hypot(pointer.x - start.x, pointer.y - start.y) < Qt.styleHints.startDragDistance) {
                                        return
                                    }
                                    moved = true
                                    root.beginDrag(place.control, false, Qt.point(start.x / width, start.y / height), scenePos, 1)
                                }
                                root.dragTo(scenePos)
                            }
                            onReleased: if (moved) Qt.callLater(root.endDrag)
                            onCanceled: if (moved) Qt.callLater(root.endDrag)
                        }

                        // Its minus, at the top-left: a frosted disc that pops in a moment after
                        // the one before it, so they ripple in across Control Centre.
                        Item {
                            id: minus
                            readonly property bool shown: root.editing && root.resizingId === "" && root.draggingId === ""
                            readonly property real d: Math.round(Kirigami.Units.gridUnit * 1.15)
                            width: d
                            height: d
                            x: -Math.round(d * 0.32)
                            y: -Math.round(d * 0.32)
                            z: 2
                            visible: scale > 0.01
                            scale: shown ? (minusMouse.pressed ? 0.82 : 1) : 0
                            Behavior on scale {
                                SequentialAnimation {
                                    PauseAnimation { duration: minus.shown && !minusMouse.pressed ? Math.min(place.index, 14) * 18 : 0 }
                                    NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 2 }
                                }
                            }
                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
                                     ? Qt.rgba(0.32, 0.32, 0.35, 0.96) : Qt.rgba(0.97, 0.97, 0.98, 0.96)
                                border.width: 1 / Screen.devicePixelRatio
                                border.color: Qt.alpha(Kirigami.Theme.textColor, 0.16)
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.round(parent.d * 0.44)
                                height: Math.max(2, Math.round(parent.d * 0.1))
                                radius: height / 2
                                color: Kirigami.Theme.textColor
                                opacity: 0.85
                            }
                            MouseArea {
                                id: minusMouse
                                anchors.fill: parent
                                anchors.margins: -Kirigami.Units.smallSpacing
                                enabled: minus.shown
                                cursorShape: Qt.PointingHandCursor
                                onClicked: place.leave()
                            }
                            Accessible.role: Accessible.Button
                            Accessible.name: i18nc("@action:button %1 is a control", "Remove %1", root.catalogue[place.control].title)
                            Accessible.onPressAction: place.leave()
                        }
                        ResizeHandle {
                            anchors.fill: parent
                            visible: opacity > 0
                            opacity: place.resizable && root.editing && root.draggingId === "" && (root.resizingId === "" || place.resizing) ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
                            radius: content.item && content.item.radius !== undefined ? content.item.radius : height / 2
                            onStarted: root.beginResize(place.control)
                            onMoved: (dx, dy) => root.moveResize(dx, dy, overlay.cell, overlay.span)
                            onFinished: root.endResize()
                        }
                    }
                }
            }

            // Edit Controls, under the panes; "Done" while editing, in the accent colour.
            GlassTile {
                id: editButton
                anchors.top: panes.bottom
                anchors.topMargin: overlay.gap
                anchors.horizontalCenter: panes.horizontalCenter
                width: editLabel.implicitWidth + Kirigami.Units.largeSpacing * 3
                height: editLabel.implicitHeight + Kirigami.Units.smallSpacing * 3
                Behavior on width { SpringAnimation { spring: 4; damping: 0.3; epsilon: 0.25 } }
                scale: editTap.pressed ? 0.94 : 1
                Behavior on scale { SpringAnimation { spring: 4.5; damping: 0.2; epsilon: 0.002 } }
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Kirigami.Theme.highlightColor
                    opacity: root.editing ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
                }
                PlasmaComponents.Label {
                    id: editLabel
                    anchors.centerIn: parent
                    text: root.editing ? i18nc("@action:button", "Done") : i18nc("@action:button", "Edit Controls")
                    font.weight: root.editing ? Font.DemiBold : Font.Normal
                    color: root.editing ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                }
                TapHandler {
                    id: editTap
                    onTapped: root.editing = !root.editing
                }
                Accessible.role: Accessible.Button
                Accessible.name: editLabel.text
                Accessible.onPressAction: root.editing = !root.editing
            }

            // Every control, to add, beside the panes while editing: it grows out from beside
            // Control Centre and shrinks back when done.
            Gallery {
                id: gallery
                visible: root.editing || galleryMotion.running
                anchors.top: panes.top
                anchors.right: panes.left
                anchors.rightMargin: overlay.gap * 2
                width: Kirigami.Units.gridUnit * 23
                height: Math.max(panes.height + overlay.gap + editButton.height, Kirigami.Units.gridUnit * 20)
                transformOrigin: Item.TopRight
                scale: root.editing ? 1 : 0.9
                Behavior on scale {
                    NumberAnimation {
                        id: galleryMotion
                        duration: root.editing ? 360 : 130
                        easing.type: root.editing ? Easing.OutBack : Easing.InCubic
                        easing.overshoot: 1.2
                    }
                }
                catalogue: root.catalogue
                sectionOrder: root.sectionOrder
                sectionIcons: root.sectionIcons
                chosen: root.chosen
                controls: root.controls
                cell: overlay.cell
                gap: overlay.gap
                onAddRequested: id => root.addControl(id)
                onShowRequested: id => root.pulseRequested(id)
                onResetRequested: root.setControls(root.defaultControls)
                onDragStarted: (id, scenePos, grab, previewScale) => root.beginDrag(id, true, grab, scenePos, previewScale)
                onDragMoved: (id, scenePos) => root.dragTo(scenePos)
                onDragEnded: (id, scenePos) => {
                    root.dragTo(scenePos)
                    root.endDrag()
                }
            }

            // A control being dragged where Control Centre has no place for it (from the gallery,
            // or back over it): drawn on its own under the pointer, at full size. Coming out of
            // the gallery it grows from the gallery's size.
            Item {
                id: ghost
                readonly property string control: root.draggingId
                readonly property var cells: control !== "" ? root.sizes[root.sizeOf(control)] : [1, 1]
                visible: control !== "" && root.dropIndex < 0
                width: overlay.span(cells[0])
                height: overlay.span(cells[1])
                x: root.dragScenePos.x - root.dragGrab.x * width
                y: root.dragScenePos.y - root.dragGrab.y * height
                property real lift: 1.06
                scale: lift
                Behavior on lift {
                    id: ghostLift
                    SpringAnimation { spring: 4; damping: 0.32; epsilon: 0.002 }
                }
                onControlChanged: {
                    if (control !== "") {
                        ghostLift.enabled = false
                        lift = root.dragStartScale
                        ghostLift.enabled = true
                        lift = 1.06
                    }
                }
                Loader {
                    anchors.fill: parent
                    enabled: false
                    sourceComponent: ghost.control !== "" ? root.controls[ghost.control] || null : null
                }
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
        "lock": lockControl, "settings": settingsControl,
        "airplane": airplaneControl, "hotspot": hotspotControl, "vpn": vpnControl, "showdesktop": showDesktopControl,
        "keyboard": keyboardControl, "screensaver": screenSaverControl, "microphone": microphoneControl,
        "battery": batteryControl, "lowpower": lowPowerControl, "keepawake": keepAwakeControl,
        "invert": invertControl, "zoom": zoomControl, "accessibility": accessibilityControl,
        "camera": cameraControl, "terminal": terminalControl, "colorpicker": colorPickerControl,
        "sleep": sleepControl, "switchuser": switchUserControl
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
            onClicked: root.act("busctl --user call org.airlyos.Dock /Dock org.airlyos.Dock toggleLaunchpad")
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

    // The controls added in Airly 0.2 ////////////////////////////////////////////////////
    Component {
        id: airplaneControl
        ControlButton {
            title: root.catalogue.airplane.title
            iconName: PlasmaNM.Configuration.airplaneModeEnabled ? "network-flightmode-on" : "network-flightmode-off"
            checkable: true
            checked: PlasmaNM.Configuration.airplaneModeEnabled
            onClicked: {
                const on = !PlasmaNM.Configuration.airplaneModeEnabled
                networkHandler.enableAirplaneMode(on)
                PlasmaNM.Configuration.airplaneModeEnabled = on
            }
        }
    }
    Component {
        id: hotspotControl
        ControlButton {
            title: root.catalogue.hotspot.title
            iconName: root.catalogue.hotspot.icon
            checkable: true
            checked: networkHandler.hotspotActive
            available: networkHandler.hotspotSupported || networkHandler.hotspotActive
            onClicked: {
                if (PlasmaNM.Configuration.hotspotConnectionPath) {
                    networkHandler.stopHotspot()
                } else {
                    networkHandler.createHotspot()
                }
            }
        }
    }
    Component {
        id: vpnControl
        ControlButton {
            title: root.catalogue.vpn.title
            iconName: root.catalogue.vpn.icon
            checkable: true
            details: true
            checked: root.vpnOn
            subtitle: root.vpnOn ? (root.vpnName || i18nc("@info", "Connected")) : i18nc("@info", "Not Connected")
            // Proton VPN, where it is installed; otherwise the network's settings, to add one.
            onClicked: root.act("flatpak info com.protonvpn.www >/dev/null 2>&1 && flatpak run com.protonvpn.www"
                + " || systemsettings kcm_networkmanagement")
            onDetailsRequested: root.openSettings("kcm_networkmanagement")
        }
    }
    Component {
        id: showDesktopControl
        ControlButton {
            title: root.catalogue.showdesktop.title
            iconName: root.catalogue.showdesktop.icon
            onClicked: root.act("busctl --user call org.kde.kglobalaccel /component/kwin"
                + " org.kde.kglobalaccel.Component invokeShortcut s 'Show Desktop'")
        }
    }
    Component {
        id: keyboardControl
        LevelSlider {
            title: root.catalogue.keyboard.title
            lowIcon: "input-keyboard-brightness-low"
            highIcon: "input-keyboard-brightness"
            from: 0
            to: Math.max(1, keyboardBrightness.brightnessMax)
            stepSize: 1
            value: keyboardBrightness.brightness
            onMoved: value => keyboardBrightness.brightness = Math.round(value)
        }
    }
    Component {
        id: screenSaverControl
        ControlButton {
            title: root.catalogue.screensaver.title
            iconName: root.catalogue.screensaver.icon
            onClicked: root.act("airly-screensaver --preview")
        }
    }
    Component {
        id: microphoneControl
        ControlButton {
            title: root.catalogue.microphone.title
            iconName: root.source && root.source.muted ? "microphone-sensitivity-muted-symbolic" : "audio-input-microphone-symbolic"
            checkable: true
            checked: !!root.source && !root.source.muted
            subtitle: root.source && root.source.muted ? i18nc("@info microphone", "Muted") : ""
            onClicked: root.source.muted = !root.source.muted
        }
    }
    Component {
        id: batteryControl
        ControlButton {
            readonly property int percent: Math.round(power.percent)
            readonly property bool charging: power.pluggedIn && power.state === Battery.BatteryControlModel.Charging
            title: root.catalogue.battery.title
            iconName: {
                const level = percent >= 90 ? "100" : percent >= 70 ? "080" : percent >= 50 ? "060" : percent >= 30 ? "040" : percent >= 10 ? "020" : "000"
                return "battery-" + level + (charging ? "-charging" : "") + "-symbolic"
            }
            subtitle: charging ? i18nc("@info battery", "%1%, Charging", percent)
                : power.pluggedIn ? i18nc("@info battery", "%1%, Plugged In", percent)
                : i18nc("@info battery", "%1%", percent)
            onClicked: root.openSettings("kcm_powerdevilprofilesconfig")
        }
    }
    Component {
        id: lowPowerControl
        ControlButton {
            title: root.catalogue.lowpower.title
            iconName: root.catalogue.lowpower.icon
            checkable: true
            checked: profiles.activeProfile === "power-saver"
            onClicked: root.toggleLowPower()
        }
    }
    Component {
        id: keepAwakeControl
        // Like Amphetamine on a Mac: no sleeping and no screen lock until switched off.
        ControlButton {
            title: root.catalogue.keepawake.title
            iconName: inhibitions.isManuallyInhibited ? "system-suspend-inhibited-symbolic" : "system-suspend-uninhibited-symbolic"
            checkable: true
            checked: inhibitions.isManuallyInhibited
            onClicked: {
                if (inhibitions.isManuallyInhibited) {
                    inhibitions.uninhibit()
                } else {
                    inhibitions.inhibit(i18nc("@info why the computer stays awake", "Keep Awake is on in Control Centre"))
                }
            }
        }
    }
    Component {
        id: invertControl
        ControlButton {
            title: root.catalogue.invert.title
            iconName: root.catalogue.invert.icon
            onClicked: root.run("busctl --user call org.kde.kglobalaccel /component/kwin"
                + " org.kde.kglobalaccel.Component invokeShortcut s Invert")
        }
    }
    Component {
        id: zoomControl
        // A press zooms in a step; Meta and 0 (or the menu) zoom back out.
        ControlButton {
            title: root.catalogue.zoom.title
            iconName: root.catalogue.zoom.icon
            onClicked: root.act("busctl --user call org.kde.kglobalaccel /component/kwin"
                + " org.kde.kglobalaccel.Component invokeShortcut s view_zoom_in")
        }
    }
    Component {
        id: accessibilityControl
        ControlButton {
            title: root.catalogue.accessibility.title
            iconName: root.catalogue.accessibility.icon
            onClicked: root.openSettings("kcm_access")
        }
    }
    Component {
        id: cameraControl
        ControlButton {
            title: root.catalogue.camera.title
            iconName: root.catalogue.camera.icon
            onClicked: root.act("airly-camera")
        }
    }
    Component {
        id: terminalControl
        ControlButton {
            title: root.catalogue.terminal.title
            iconName: root.catalogue.terminal.icon
            onClicked: root.act("konsole")
        }
    }
    Component {
        id: colorPickerControl
        // KWin picks the colour under the pointer; the colour goes to the clipboard as #rrggbb.
        ControlButton {
            title: root.catalogue.colorpicker.title
            iconName: root.catalogue.colorpicker.icon
            onClicked: root.act("/usr/libexec/airly/pick-colour")
        }
    }
    Component {
        id: sleepControl
        ControlButton {
            title: root.catalogue.sleep.title
            iconName: root.catalogue.sleep.icon
            available: sessions.canSuspend
            onClicked: {
                root.open = false
                sessions.suspend()
            }
        }
    }
    Component {
        id: switchUserControl
        ControlButton {
            title: root.catalogue.switchuser.title
            iconName: root.catalogue.switchuser.icon
            available: sessions.canSwitchUser
            onClicked: {
                root.open = false
                sessions.switchUser()
            }
        }
    }
}
