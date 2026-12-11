// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// A minimised window in the dock: a small live picture of the window (streamed by KWin) on a
// card, with the app's icon over the bottom-right corner, like a Mac. Until the picture arrives,
// or where KWin can't stream it, the card shows the app's icon instead. Loaded on its own, so the
// dock still works if the PipeWire module is missing.

import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.pipewire as PipeWire
import org.kde.taskmanager as TaskManager

Item {
    id: thumb

    property string windowId
    property var appIcon

    Rectangle {
        anchors.fill: parent
        radius: Math.round(width * 0.12)
        color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.55)
        border.width: 1 / Screen.devicePixelRatio
        border.color: Qt.alpha(Kirigami.Theme.textColor, 0.12)
    }

    Kirigami.Icon {
        anchors.centerIn: parent
        width: parent.width * 0.62
        height: width
        source: Dock.iconsResetting ? "" : thumb.appIcon
        visible: stream.nodeId <= 0
    }

    TaskManager.ScreencastingRequest {
        id: request
        uuid: thumb.windowId
    }

    PipeWire.PipeWireSourceItem {
        id: stream
        anchors.fill: parent
        anchors.margins: 2
        nodeId: request.nodeId
        visible: nodeId > 0
    }

    Kirigami.Icon {
        width: Math.round(parent.width * 0.42)
        height: width
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: -Math.round(width * 0.12)
        anchors.bottomMargin: -Math.round(width * 0.12)
        source: Dock.iconsResetting ? "" : thumb.appIcon
    }
}
