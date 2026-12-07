// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// The magnifier in the menu bar. Clicking it opens or closes search (KRunner), like Spotlight.
// Plasma gives its "Activate Application Launcher" keys (Meta and Alt+F1) to the first widget
// that provides org.kde.plasma.launchermenu; this is that widget, so tapping Meta opens search,
// like Command-Space on a Mac.

import QtQuick
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    // Opens search if it is closed and closes it if it is open. KRunner starts on first use.
    function toggleSearch() {
        executable.connectSource("gdbus call --session --dest org.kde.krunner --object-path /App --method org.kde.krunner.App.toggleDisplay")
    }

    P5Support.DataSource {
        id: executable
        engine: "executable"
        onNewData: sourceName => disconnectSource(sourceName)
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
        icon.name: "vanguard-search-symbolic"
        display: PlasmaComponents.AbstractButton.IconOnly
        text: i18nc("@action:button", "Search")
        onClicked: root.toggleSearch()
        Accessible.description: root.toolTipSubText
    }
}
