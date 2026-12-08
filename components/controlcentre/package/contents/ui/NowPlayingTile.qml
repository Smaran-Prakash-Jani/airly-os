// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// What's playing, like macOS Tahoe's Control Centre, in either of its sizes: a square (the cover
// on top, the title and artist, then previous, play or pause and next) or a wide bar (the cover,
// the title and artist, play or pause and next in one row). While it is resized the glass
// stretches from one shape to the other and the square's contents give way to the bar's.
// "Not Playing" with faint buttons when nothing plays.

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.private.mpris as Mpris

GlassTile {
    id: tile

    property var player: null
    readonly property bool playing: player && player.playbackStatus === Mpris.PlaybackStatus.Playing
    readonly property string titleText: player ? (player.track || player.identity) : i18nc("@info", "Not Playing")
    readonly property string artistText: player ? (player.artist || "") : ""

    // 0 square .. 1 the wide bar; the short side sizes everything, so nothing balloons mid-way.
    readonly property real wide: Math.max(0, Math.min(1, (width / Math.max(1, height) - 1.3) / 1.7))
    readonly property real side: Math.min(width, height)

    radius: Math.round(side * (0.17 + 0.25 * wide))

    component Control: Kirigami.Icon {
        id: control
        property bool usable: true
        property real size: Math.round(tile.side * 0.19)
        signal activated()
        Layout.preferredWidth: size
        Layout.preferredHeight: size
        isMask: true
        color: Kirigami.Theme.textColor
        opacity: usable ? (controlTap.pressed ? 0.6 : 1) : 0.35
        TapHandler {
            id: controlTap
            enabled: control.usable
            onTapped: control.activated()
        }
    }

    component Cover: Item {
        id: art
        Kirigami.ShadowedImage {
            id: picture
            anchors.fill: parent
            source: tile.player ? tile.player.artUrl : ""
            fillMode: Image.PreserveAspectCrop
            radius: Math.round(width * 0.2)
            asynchronous: true
            visible: status === Image.Ready
        }
        Rectangle {
            anchors.fill: parent
            radius: Math.round(width * 0.2)
            visible: !picture.visible
            color: Qt.alpha(Kirigami.Theme.textColor, 0.12)
            Kirigami.Icon {
                anchors.centerIn: parent
                width: parent.width * 0.5
                height: width
                visible: !!tile.player
                source: tile.player && tile.player.iconName ? tile.player.iconName : "media-default-album"
            }
        }
    }

    component PlayPause: Control {
        source: tile.playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
        usable: !!tile.player && (tile.playing ? tile.player.canPause : tile.player.canPlay)
        onActivated: tile.player.PlayPause()
        Accessible.name: tile.playing ? i18nc("@action:button", "Pause") : i18nc("@action:button", "Play")
    }
    component Next: Control {
        source: "media-seek-forward-symbolic"
        usable: !!tile.player && tile.player.canGoNext
        onActivated: tile.player.Next()
        Accessible.name: i18nc("@action:button", "Next")
    }

    // The square.
    ColumnLayout {
        anchors.left: parent.left
        anchors.top: parent.top
        width: tile.side
        height: tile.side
        anchors.margins: 0
        opacity: Math.max(0, 1 - 2 * tile.wide)
        visible: opacity > 0
        spacing: 0

        Item { Layout.preferredHeight: Math.round(tile.side * 0.1) }
        Cover {
            Layout.leftMargin: Math.round(tile.side * 0.1)
            Layout.preferredWidth: Math.round(tile.side * 0.3)
            Layout.preferredHeight: Layout.preferredWidth
        }
        Item { Layout.fillHeight: true }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            Layout.leftMargin: Math.round(tile.side * 0.1)
            Layout.rightMargin: Math.round(tile.side * 0.1)
            text: tile.titleText
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            Layout.leftMargin: Math.round(tile.side * 0.1)
            Layout.rightMargin: Math.round(tile.side * 0.1)
            text: tile.artistText
            visible: text !== ""
            font: Kirigami.Theme.smallFont
            opacity: 0.7
            elide: Text.ElideRight
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Math.round(tile.side * 0.1)
            Layout.rightMargin: Math.round(tile.side * 0.1)
            Layout.topMargin: Math.round(tile.side * 0.05)
            Layout.bottomMargin: Math.round(tile.side * 0.1)
            Control {
                source: "media-seek-backward-symbolic"
                usable: !!tile.player && tile.player.canGoPrevious
                onActivated: tile.player.Previous()
                Accessible.name: i18nc("@action:button", "Previous")
            }
            Item { Layout.fillWidth: true }
            PlayPause {}
            Item { Layout.fillWidth: true }
            Next {}
        }
    }

    // The wide bar.
    RowLayout {
        anchors.fill: parent
        anchors.margins: Math.round(tile.side * 0.14)
        anchors.rightMargin: Math.round(tile.side * 0.28)
        opacity: Math.max(0, 2 * tile.wide - 1)
        visible: opacity > 0
        spacing: Math.round(tile.side * 0.18)

        Cover {
            Layout.preferredWidth: tile.side - Math.round(tile.side * 0.28)
            Layout.preferredHeight: Layout.preferredWidth
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: tile.titleText
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: tile.artistText
                visible: text !== ""
                font: Kirigami.Theme.smallFont
                opacity: 0.7
                elide: Text.ElideRight
            }
        }
        PlayPause { size: Math.round(tile.side * 0.3) }
        Next { size: Math.round(tile.side * 0.3) }
    }
}
