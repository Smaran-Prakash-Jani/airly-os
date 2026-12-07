// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// What is playing: the cover, the title and artist, and back / play-pause / forward.
// `player` is the current MPRIS player from Plasma's media model.

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.private.mpris as Mpris

RowLayout {
    id: row

    required property var player

    readonly property bool playing: player && player.playbackStatus === Mpris.PlaybackStatus.Playing

    spacing: Kirigami.Units.largeSpacing

    Item {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 2.25
        Layout.preferredHeight: Layout.preferredWidth

        Kirigami.ShadowedImage {
            id: cover
            anchors.fill: parent
            source: row.player ? row.player.artUrl : ""
            fillMode: Image.PreserveAspectCrop
            radius: Kirigami.Units.cornerRadius * 1.5
            asynchronous: true
            visible: status === Image.Ready
        }
        Kirigami.Icon {
            anchors.fill: parent
            visible: !cover.visible
            source: row.player && row.player.iconName ? row.player.iconName : "media-default-album"
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0

        PlasmaComponents.Label {
            Layout.fillWidth: true
            text: row.player ? (row.player.track || row.player.identity) : ""
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            text: row.player ? row.player.artist : ""
            visible: text !== ""
            font: Kirigami.Theme.smallFont
            opacity: 0.65
            elide: Text.ElideRight
        }
    }

    PlasmaComponents.ToolButton {
        icon.name: "media-skip-backward-symbolic"
        enabled: row.player && row.player.canGoPrevious
        display: PlasmaComponents.AbstractButton.IconOnly
        text: i18nc("@action:button", "Previous")
        onClicked: row.player.Previous()
    }
    PlasmaComponents.ToolButton {
        icon.name: row.playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
        enabled: row.player && (row.playing ? row.player.canPause : row.player.canPlay)
        display: PlasmaComponents.AbstractButton.IconOnly
        text: row.playing ? i18nc("@action:button", "Pause") : i18nc("@action:button", "Play")
        onClicked: row.player.PlayPause()
    }
    PlasmaComponents.ToolButton {
        icon.name: "media-skip-forward-symbolic"
        enabled: row.player && row.player.canGoNext
        display: PlasmaComponents.AbstractButton.IconOnly
        text: i18nc("@action:button", "Next")
        onClicked: row.player.Next()
    }
}
