// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Room in the menu bar: the gap between the app's menus and the status items, and a little after
// the clock. Plasma's own spacer fills itself with the accent colour while the desktop is being
// edited, a solid strip across a see-through menu bar; this one draws nothing, so the bar looks the
// same while widgets are moved. It keeps a little width then, to be picked up and moved.

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    readonly property bool horizontal: Plasmoid.formFactor !== PlasmaCore.Types.Vertical
    readonly property bool expanding: Plasmoid.configuration.expanding
    readonly property bool editing: Plasmoid.containment?.corona?.editMode ?? false
    readonly property int length: Math.max(Plasmoid.configuration.length, 0)

    Layout.fillWidth: expanding
    Layout.fillHeight: expanding
    Layout.minimumWidth: editing ? Kirigami.Units.gridUnit * 2 : 1
    Layout.minimumHeight: editing ? Kirigami.Units.gridUnit * 2 : 1
    Layout.preferredWidth: horizontal && !expanding ? length : 0
    Layout.preferredHeight: !horizontal && !expanding ? length : 0

    preferredRepresentation: fullRepresentation
    fullRepresentation: Item {}
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    // Nothing to hover: no name or description pops up over empty menu bar.
    toolTipMainText: ""
    toolTipSubText: ""

    Component.onCompleted: Plasmoid.removeInternalAction("configure")
}
