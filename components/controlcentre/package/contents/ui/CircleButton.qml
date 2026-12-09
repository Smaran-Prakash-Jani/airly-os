// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// A round Control Centre button, like macOS Tahoe's: a symbol on glass. A switch turns into a
// white disc with an accent-coloured symbol when on; an action just runs. Its name shows on hover.

import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore

GlassTile {
    id: button

    property string iconName
    property string title
    property bool checkable: false
    property bool checked: false
    property bool available: true
    property real iconShare: 0.36

    signal clicked()

    lit: checkable && checked && available
    opacity: available ? 1 : 0.45
    scale: tap.pressed ? 0.93 : 1
    // Gives like jelly: let go, it springs back past its size and settles.
    Behavior on scale { SpringAnimation { spring: 4.5; damping: 0.2; epsilon: 0.002 } }

    activeFocusOnTab: available
    Accessible.role: checkable ? Accessible.CheckBox : Accessible.Button
    Accessible.name: title
    Accessible.checkable: checkable
    Accessible.checked: checked
    Accessible.onPressAction: if (available) button.clicked()
    Keys.onSpacePressed: if (available) button.clicked()
    Keys.onReturnPressed: if (available) button.clicked()

    Kirigami.Icon {
        anchors.centerIn: parent
        width: Math.round(parent.width * button.iconShare)
        height: width
        source: button.iconName
        isMask: true
        color: button.ink
    }
    TapHandler {
        id: tap
        enabled: button.available
        onTapped: button.clicked()
    }
    PlasmaCore.ToolTipArea {
        anchors.fill: parent
        mainText: button.title
    }
}
