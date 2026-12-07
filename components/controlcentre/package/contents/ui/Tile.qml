// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// One rounded card of the Control Centre, a shade lighter than the glass behind it.
// Put what goes inside in `contentItem`.

import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

QQC2.Control {
    id: tile

    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark

    padding: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing

    background: Rectangle {
        radius: Kirigami.Units.cornerRadius * 3
        color: tile.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.5)
        border.width: 1
        border.color: tile.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.06)
    }
}
