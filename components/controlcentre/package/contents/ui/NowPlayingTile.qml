// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// What's playing, like macOS Tahoe's square in Control Centre: the cover, the title and artist,
// and previous, play or pause, and next. "Not Playing" with faint buttons when nothing plays.

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.private.mpris as Mpris

GlassTile {
    id: tile

    property var player: null
    readonly property bool playing: player && player.playbackStatus === Mpris.PlaybackStatus.Playing

    radius: Math.round(width * 0.17)

    component Control: Kirigami.Icon {
        id: control
        property bool usable: true
        signal activated()
        Layout.preferredWidth: Math.round(tile.width * 0.17)
        Layout.preferredHeight: Layout.preferredWidth
        isMask: true
        color: Kirigami.Theme.textColor
        opacity: usable ? (controlTap.pressed ? 0.6 : 1) : 0.35
        TapHandler {
            id: controlTap
            enabled: control.usable
            onTapped: control.activated()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Math.round(tile.width * 0.1)
        spacing: 0

        Item {
            Layout.preferredWidth: Math.round(tile.width * 0.34)
            Layout.preferredHeight: Layout.preferredWidth

            Kirigami.ShadowedImage {
                id: cover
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
                visible: !cover.visible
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
        Item { Layout.fillHeight: true }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            text: tile.player ? (tile.player.track || tile.player.identity) : i18nc("@info", "Not Playing")
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            text: tile.player ? (tile.player.artist || "") : ""
            visible: text !== ""
            font: Kirigami.Theme.smallFont
            opacity: 0.7
            elide: Text.ElideRight
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Math.round(tile.width * 0.05)
            Control {
                source: "media-skip-backward-symbolic"
                usable: !!tile.player && tile.player.canGoPrevious
                onActivated: tile.player.Previous()
                Accessible.name: i18nc("@action:button", "Previous")
            }
            Item { Layout.fillWidth: true }
            Control {
                source: tile.playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                usable: !!tile.player && (tile.playing ? tile.player.canPause : tile.player.canPlay)
                onActivated: tile.player.PlayPause()
                Accessible.name: tile.playing ? i18nc("@action:button", "Pause") : i18nc("@action:button", "Play")
            }
            Item { Layout.fillWidth: true }
            Control {
                source: "media-skip-forward-symbolic"
                usable: !!tile.player && tile.player.canGoNext
                onActivated: tile.player.Next()
                Accessible.name: i18nc("@action:button", "Next")
            }
        }
    }
}
