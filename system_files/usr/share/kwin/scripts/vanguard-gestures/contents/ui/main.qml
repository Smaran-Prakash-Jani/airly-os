// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// Trackpad gestures like a Mac's. Each swipe (up, down, left, right) and pinch (in, out) with
// three, four or five fingers can do one thing, chosen in System Settings > Trackpad Gestures
// (kwinrc, group Script-vanguard-gestures). Four-finger swipes stay KWin's own, which follow the
// fingers as they move: up for Overview, left and right between Spaces.
//
// The defaults, like a Mac's:
//   three fingers up: Mission Control (Overview)   down: App Exposé
//   three fingers left / right: the next / previous Space
//   pinch with four fingers: Launchpad              spread four fingers: Show Desktop
//   five fingers up: Search                         down: Show Desktop
//   pinch with five fingers: Launchpad              spread five fingers: Show Desktop
// System Settings keeps the same list (components/gestures); change both together.

import QtQuick
import org.kde.kwin

Item {
    id: root

    readonly property var defaults: ({
        "Swipe3Up": "overview", "Swipe3Down": "appexpose", "Swipe3Left": "next-space", "Swipe3Right": "previous-space",
        "Swipe5Up": "search", "Swipe5Down": "showdesktop", "Swipe5Left": "none", "Swipe5Right": "none",
        "Pinch3In": "none", "Pinch3Out": "none",
        "Pinch4In": "launchpad", "Pinch4Out": "showdesktop",
        "Pinch5In": "launchpad", "Pinch5Out": "showdesktop",
    })

    // Only gestures that do something are handed to KWin, so the rest stay free for apps.
    function chosen(kind, fingerCounts, directions) {
        const list = []
        for (const fingers of fingerCounts) {
            for (const direction of directions) {
                const key = kind + fingers + direction
                const action = String(KWin.readConfig(key, defaults[key] || "none"))
                if (action !== "none") {
                    list.push({ fingers: fingers, direction: direction, action: action })
                }
            }
        }
        return list
    }
    readonly property var swipes: chosen("Swipe", [3, 5], ["Up", "Down", "Left", "Right"])
    readonly property var pinches: chosen("Pinch", [3, 4, 5], ["In", "Out"])

    // A keyboard shortcut of KWin's or another program's, through KGlobalAccel.
    function shortcut(component, name) {
        call.service = "org.kde.kglobalaccel"
        call.path = "/component/" + component
        call.dbusInterface = "org.kde.kglobalaccel.Component"
        call.method = "invokeShortcut"
        call.arguments = [name]
        call.call()
    }

    function run(action) {
        switch (action) {
        case "overview": shortcut("kwin", "Overview"); break
        case "appexpose": shortcut("kwin", "ExposeClass"); break
        case "allwindows": shortcut("kwin", "ExposeAll"); break
        case "next-space": Workspace.slotSwitchDesktopRight(); break
        case "previous-space": Workspace.slotSwitchDesktopLeft(); break
        case "showdesktop": Workspace.slotToggleShowDesktop(); break
        case "fullscreen": shortcut("kwin", "Vanguard Full Screen"); break
        case "minimize": Workspace.slotWindowMinimize(); break
        case "close": Workspace.slotWindowClose(); break
        case "search": shortcut("plasmashell", "activate application launcher"); break
        case "screenshot": shortcut("org_kde_spectacle_desktop", "RectangularRegionScreenShot"); break
        case "lock": shortcut("ksmserver", "Lock Session"); break
        case "launchpad":
            call.service = "org.vanguard.Dock"
            call.path = "/Dock"
            call.dbusInterface = "org.vanguard.Dock"
            call.method = "toggleLaunchpad"
            call.arguments = []
            call.call()
            break
        }
    }

    DBusCall { id: call }

    Instantiator {
        model: root.swipes
        delegate: SwipeGestureHandler {
            required property var modelData
            fingerCount: modelData.fingers
            direction: modelData.direction === "Up" ? SwipeGestureHandler.Direction.Up
                     : modelData.direction === "Down" ? SwipeGestureHandler.Direction.Down
                     : modelData.direction === "Left" ? SwipeGestureHandler.Direction.Left
                     : SwipeGestureHandler.Direction.Right
            deviceType: SwipeGestureHandler.Device.Touchpad
            onActivated: root.run(modelData.action)
        }
    }

    Instantiator {
        model: root.pinches
        delegate: PinchGestureHandler {
            required property var modelData
            fingerCount: modelData.fingers
            direction: modelData.direction === "In" ? PinchGestureHandler.Direction.Contracting
                                                    : PinchGestureHandler.Direction.Expanding
            onActivated: root.run(modelData.action)
        }
    }
}
