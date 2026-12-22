// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Like a Mac's desktop widgets: while an app is in use they fade back, without colour, so they
// don't show through see-through (Liquid Clear) windows as bright shapes; a click on the desktop
// brings them back. A full-screen app has its Space to itself, so they don't show there at all.
// The widget binds its opacity to `shown` and, while `muted` is above 0, draws through a layer
// with the colour taken out by `muted`. (Each widget has its own copy, like Card.qml.)

import QtQuick
import org.kde.kirigami as Kirigami
import org.airlyos.shell as Shell

Item {
    id: recede
    visible: false

    // An app window has the focus on this Space.
    readonly property bool appInFront: Shell.Desk.appInFront
    // A full-screen window is on this Space (full screen gives a window a Space of its own).
    readonly property bool fullScreenHere: Shell.Desk.fullScreenHere

    // 0: full colour; 1: faded back, without colour.
    property real muted: appInFront ? 1 : 0
    Behavior on muted {
        NumberAnimation { duration: Kirigami.Units.longDuration * 2; easing.type: Easing.InOutQuad }
    }
    property real shown: fullScreenHere ? 0 : 1 - 0.6 * muted
    Behavior on shown {
        NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.InOutQuad }
    }
}
