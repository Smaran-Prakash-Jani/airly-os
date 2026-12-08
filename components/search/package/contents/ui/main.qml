// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// The magnifier in the menu bar. Clicking it opens or closes search (KRunner), like Spotlight.
// Plasma gives its "Activate Application Launcher" keys (Meta and Alt+F1) to the first widget
// that provides org.kde.plasma.launchermenu; this is that widget, so tapping Meta opens search,
// like Command-Space on a Mac.

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasmoid
import org.kde.plasma.workspace.dbus as DBus

PlasmoidItem {
    id: root

    // Opens search if it is closed and closes it if it is open. D-Bus starts KRunner on first use.
    function toggleSearch() {
        DBus.SessionBus.asyncCall({
            "service": "org.kde.krunner",
            "path": "/App",
            "iface": "org.kde.krunner.App",
            "member": "toggleDisplay"
        })
    }

    // A plain button with no popup, so it is the widget's whole view (like Show Desktop's).
    preferredRepresentation: fullRepresentation
    activationTogglesExpanded: false
    Plasmoid.icon: "vanguard-search-symbolic"
    toolTipMainText: i18nc("@info:tooltip", "Search")
    toolTipSubText: i18nc("@info:tooltip", "Apps, files, settings and more. Tap Meta to open it from anywhere.")

    Connections {
        target: Plasmoid
        function onActivated() {
            root.toggleSearch()
        }
    }

    fullRepresentation: PlasmaComponents.ToolButton {
        id: button
        icon.name: "vanguard-search-symbolic"
        // Every symbol in the menu bar is drawn about as tall as the notification bell (15 px at
        // 100 %); the magnifier fills its square, so a small icon is that tall.
        icon.width: Kirigami.Units.iconSizes.small
        icon.height: Kirigami.Units.iconSizes.small
        // A capsule behind the symbol on hover and press, like the menu bar's other items.
        topInset: 3
        bottomInset: 3
        background: Rectangle {
            radius: height / 2
            color: Qt.alpha(Kirigami.Theme.textColor, button.down ? 0.2 : button.hovered ? 0.1 : 0)
            Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
        }
        display: PlasmaComponents.AbstractButton.IconOnly
        text: i18nc("@action:button", "Search")
        // The same room as every status item in the menu bar, so they're evenly spaced.
        Layout.preferredWidth: Kirigami.Units.iconSizes.small + Kirigami.Units.largeSpacing * 2
        Layout.fillHeight: true
        onClicked: root.toggleSearch()
        Accessible.description: root.toolTipSubText
    }
}
