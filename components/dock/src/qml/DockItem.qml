// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// One icon in the dock: grows with magnification, bounces while its app starts or asks for
// attention, and shows a dot while the app is open.

import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: item

    /// Edge length of the icon; grows when the pointer is near.
    property real size: 56
    property var source
    property string label
    property bool running: false
    property bool launching: false
    property bool attention: false
    /// Which screen edge the dock sits on: "bottom", "left" or "right".
    property string edge: "bottom"
    /// Room between the icon and the screen-side edge of the dock, where the dot sits.
    property int dotRoom: 8

    readonly property bool vertical: edge !== "bottom"
    readonly property alias hovered: mouse.containsMouse

    signal activated()
    signal newInstanceRequested()
    signal menuRequested()

    implicitWidth: vertical ? size + dotRoom : size
    implicitHeight: vertical ? size : size + dotRoom

    Kirigami.Icon {
        id: icon
        source: item.source
        width: item.size
        height: item.size
        // Icons sit away from the screen edge; the dot sits between them and the edge.
        x: item.edge === "left" ? item.dotRoom : 0
        y: 0
        smooth: true
        roundToIconSize: false
        // Pressing darkens the icon a little.
        opacity: mouse.pressed ? 0.72 : 1
        transform: Translate { id: lift }
    }

    Rectangle {
        id: dot
        visible: item.running
        width: 5
        height: 5
        radius: 2.5
        color: Kirigami.Theme.textColor
        opacity: 0.75
        x: item.edge === "bottom" ? (item.size - width) / 2 : (item.edge === "left" ? (item.dotRoom - width) / 2 - 1 : item.size + (item.dotRoom - width) / 2 + 1)
        y: item.edge === "bottom" ? item.size + (item.dotRoom - height) / 2 + 1 : (item.size - height) / 2
    }

    // Bounce away from the screen edge while launching or demanding attention.
    SequentialAnimation {
        id: bounce
        loops: item.launching ? Animation.Infinite : 3
        readonly property real distance: -Math.round(item.size * 0.32) * (item.edge === "right" ? -1 : 1)
        readonly property string axis: item.vertical ? "x" : "y"
        NumberAnimation { target: lift; property: bounce.axis; to: bounce.distance; duration: 260; easing.type: Easing.OutQuad }
        NumberAnimation { target: lift; property: bounce.axis; to: 0; duration: 340; easing.type: Easing.OutBounce }
        onStopped: { lift.x = 0; lift.y = 0 }
    }
    onLaunchingChanged: launching ? bounce.restart() : bounce.loops = 1
    onAttentionChanged: if (attention && !bounce.running) bounce.restart()

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onClicked: event => {
            if (event.button === Qt.RightButton) {
                item.menuRequested()
            } else if (event.button === Qt.MiddleButton) {
                item.newInstanceRequested()
            } else {
                item.activated()
            }
        }
    }
}
