// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// The card behind a Vanguard desktop widget, like a Mac's: rounded, softly see-through and
// lifted off the wallpaper by a faint shadow. Light or dark with the rest of the system.

import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami

Item {
    id: card

    default property alias content: inside.data
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    readonly property real radius: Math.min(width, height) * 0.14
    readonly property real padding: Math.round(Math.min(width, height) * 0.09)

    Rectangle {
        id: face
        anchors.fill: parent
        radius: card.radius
        color: card.dark ? Qt.rgba(0.11, 0.11, 0.13, 0.72) : Qt.rgba(1, 1, 1, 0.80)
        border.width: 1
        border.color: card.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.55)
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.55)
            shadowBlur: 0.7
            shadowVerticalOffset: 3
            shadowOpacity: 0.35
        }
    }
    Item {
        id: inside
        anchors.fill: parent
        anchors.margins: card.padding
    }
}
