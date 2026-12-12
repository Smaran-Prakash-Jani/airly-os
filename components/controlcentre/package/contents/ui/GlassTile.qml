// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// One pane of Control Centre glass, like macOS Tahoe's: real glass behind it (KWin's glass effect,
// through GlassArea), a light tint and a rim lit from above. `lit` makes it a white disc, as Tahoe
// shows a control that is on (its symbol then takes the accent colour, see `ink`). Round by
// default; set `radius` for other shapes. `glass: false` for panes inside another pane; a pane
// inside an item marked `airlyPreview` (a control drawn in Edit Controls' gallery) is one too.

import QtQuick
import org.kde.kirigami as Kirigami
import org.airlyos.shell as Shell

Item {
    id: tile

    default property alias content: inside.data
    property real radius: height / 2
    property bool lit: false
    property bool glass: true
    readonly property bool inPreview: {
        for (let item = parent; item; item = item.parent) {
            if (item.airlyPreview === true) {
                return true
            }
        }
        return false
    }
    readonly property bool realGlass: glass && !inPreview
    readonly property bool hovered: hover.hovered
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    readonly property color ink: lit ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor

    Shell.GlassArea {
        anchors.fill: parent
        radius: tile.radius
        visible: tile.realGlass && !tile.lit
    }
    Rectangle {
        anchors.fill: parent
        radius: tile.radius
        color: tile.lit ? "white"
             : tile.dark ? Qt.rgba(1, 1, 1, tile.hovered ? 0.15 : 0.08)
             : Qt.rgba(1, 1, 1, tile.hovered ? 0.48 : 0.34)
        // Glass panes get their edge from Airly Glass (a dark outer pixel, a lit inner one, on
        // whole screen pixels); panes inside another pane draw a fine one of their own.
        border.width: tile.realGlass ? 0 : 1 / Screen.devicePixelRatio
        border.color: tile.lit ? "transparent" : tile.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.05)
        Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
    }
    // The lit rim of a pane inside another pane: the border's upper half, brighter, as if light
    // falls on it from above; it fades out towards the middle, in thin bands of falling strength.
    Repeater {
        model: tile.lit || tile.realGlass ? 0 : 8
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
                border.width: 1 / Screen.devicePixelRatio
                border.color: Qt.alpha("white", (tile.dark ? 0.26 : 0.85) * (1 - band.index / 8))
            }
        }
    }
    HoverHandler { id: hover }
    Item {
        id: inside
        anchors.fill: parent
    }
}
