// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// One piece of Control Centre glass, like macOS Tahoe's: see-through, with a lit rim along its
// top edge. `lit` fills it (white in dark mode, the accent colour in light mode) for a control
// that is on. Round by default; set `radius` for other shapes.

import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: tile

    default property alias content: inside.data
    property real radius: height / 2
    property bool lit: false
    readonly property bool hovered: hover.hovered
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    // What goes on the glass: dark on a lit light-mode tile is white; otherwise the text colour,
    // or the accent colour on a lit dark-mode tile.
    readonly property color ink: lit ? (dark ? Kirigami.Theme.highlightColor : "white") : Kirigami.Theme.textColor

    Rectangle {
        anchors.fill: parent
        radius: tile.radius
        color: tile.lit ? (tile.dark ? "white" : Kirigami.Theme.highlightColor)
             : tile.dark ? Qt.rgba(1, 1, 1, tile.hovered ? 0.17 : 0.11)
             : Qt.rgba(1, 1, 1, tile.hovered ? 0.66 : 0.5)
        border.width: 1
        border.color: tile.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)
        Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
    }
    // The lit rim: the border's upper half, brighter, as if light falls on the glass from above;
    // it fades out towards the middle, drawn in thin bands of falling strength.
    Repeater {
        model: tile.lit ? 0 : 8
        Item {
            id: band
            required property int index
            y: index * height
            width: tile.width
            height: tile.height * 0.55 / 8
            clip: true
            Rectangle {
                y: -band.y
                width: tile.width
                height: tile.height
                radius: tile.radius
                color: "transparent"
                border.width: 1
                border.color: Qt.alpha("white", (tile.dark ? 0.3 : 0.9) * (1 - band.index / 8))
            }
        }
    }
    HoverHandler { id: hover }
    Item {
        id: inside
        anchors.fill: parent
    }
}
