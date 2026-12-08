// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// One icon in the dock: grows with magnification, bounces while its app starts or asks for
// attention, shows a dot while the app is open, a red badge and a progress bar when the app
// publishes them, and can be dragged.

import QtQuick
import org.kde.kirigami as Kirigami
import org.vanguard.dock

Item {
    id: dockItem

    /// Edge length of the icon; grows when the pointer is near.
    property real size: 56
    property var source
    property string fallback: "application-x-executable"
    property string label
    property bool running: false
    property bool launching: false
    property bool attention: false
    /// Which screen edge the dock sits on: "bottom", "left" or "right".
    property string edge: "bottom"
    /// Room between the icon and the screen-side edge of the dock, where the dot sits.
    property int dotRoom: 8
    /// Where the icon's centre is along the dock when nothing is magnified (set by the dock).
    property real restCentre: 0
    readonly property bool dockSlot: true
    /// Unread count on a red badge (0: none) and progress from 0 to 1 (below 0: none).
    property int badgeCount: 0
    property real progress: -1
    /// Darkened while files are dragged over it, to show it would take them.
    property bool highlighted: false
    /// Can be dragged along the dock (and off it, to remove it).
    property bool draggable: false
    /// Left as a gap while its icon follows the pointer during a drag.
    property bool lifted: false
    /// A minimised window (its KWin id): shown as a small live picture of the window with the
    /// app's icon in the corner, instead of the icon alone.
    property string windowId: ""

    readonly property bool vertical: edge !== "bottom"
    readonly property alias hovered: mouse.containsMouse
    readonly property Item icon: art

    signal activated()
    signal newInstanceRequested()
    signal menuRequested()
    signal dragStarted()
    /// Pointer position in the dock window while this icon is dragged.
    signal dragMoved(point position)
    signal dragEnded()

    implicitWidth: vertical ? size + dotRoom : size
    implicitHeight: vertical ? size : size + dotRoom

    // Icon, badge and progress move together when the icon bounces.
    Item {
        id: body
        // Icons sit away from the screen edge; the dot sits between them and the edge.
        x: dockItem.edge === "left" ? dockItem.dotRoom : 0
        y: 0
        width: dockItem.size
        height: dockItem.size
        opacity: dockItem.lifted ? 0 : 1
        transform: Translate { id: lift }

        // A minimised window: a picture of it, the app's icon over its corner.
        Loader {
            id: thumbnail
            anchors.fill: parent
            anchors.margins: Math.round(parent.width * 0.04)
            active: dockItem.windowId !== ""
            source: "Thumbnail.qml"
            onLoaded: {
                thumbnail.item.windowId = Qt.binding(() => dockItem.windowId)
                thumbnail.item.appIcon = Qt.binding(() => dockItem.source)
            }
        }

        // At rest the icon is drawn at its exact size, pixel for pixel. While it magnifies (or the
        // dock is resized), one picture drawn once at the largest size is scaled on the GPU instead:
        // drawing an icon again at every size in between is slow, and enlarging a small one blurs.
        Item {
            id: art
            visible: dockItem.windowId === ""
            anchors.fill: parent
            // Pressing, or files held over it, darken the icon a little.
            opacity: dockItem.highlighted ? 0.55 : (mouse.pressed && !mouse.dragged) ? 0.72 : 1

            readonly property real restSize: Dock.iconSize
            readonly property real largeSize: Math.max(Dock.magnifiedSize, Dock.iconSize)
            readonly property bool resting: Math.abs(dockItem.size - restSize) < 0.5
            property bool grown: false
            onRestingChanged: if (!resting) grown = true

            Kirigami.Icon {
                anchors.fill: parent
                visible: art.resting
                source: dockItem.source
                fallback: dockItem.fallback
                smooth: true
                roundToIconSize: false
            }
            Loader {
                // Made the first time the icon grows, then kept.
                active: art.grown
                visible: !art.resting
                sourceComponent: Kirigami.Icon {
                    width: art.largeSize
                    height: art.largeSize
                    scale: dockItem.size / art.largeSize
                    transformOrigin: Item.TopLeft
                    source: dockItem.source
                    fallback: dockItem.fallback
                    smooth: true
                    roundToIconSize: false
                }
            }
        }

        Rectangle {
            id: progressBar
            visible: dockItem.progress >= 0
            x: parent.width * 0.14
            width: parent.width * 0.72
            height: Math.max(4, Math.round(parent.height * 0.075))
            y: parent.height * 0.80
            radius: height / 2
            color: Qt.rgba(0, 0, 0, 0.45)
            Rectangle {
                width: parent.width * Math.max(0, Math.min(dockItem.progress, 1))
                height: parent.height
                radius: parent.radius
                color: Kirigami.Theme.highlightColor
            }
        }

        Rectangle {
            id: badge
            readonly property real diameter: Math.max(18, Math.round(parent.width * 0.34))
            visible: dockItem.badgeCount > 0
            height: diameter
            width: Math.max(diameter, count.implicitWidth + diameter * 0.55)
            radius: diameter / 2
            x: parent.width - width * 0.78
            y: -diameter * 0.18
            color: "#ff3b30"
            border.width: 1 / Screen.devicePixelRatio
            border.color: Qt.rgba(0, 0, 0, 0.12)
            Text {
                id: count
                anchors.centerIn: parent
                text: dockItem.badgeCount > 999 ? "999+" : dockItem.badgeCount
                color: "white"
                font.family: Kirigami.Theme.defaultFont.family
                font.weight: Font.DemiBold
                font.pixelSize: Math.round(badge.diameter * 0.6)
            }
        }
    }

    Rectangle {
        id: dot
        visible: dockItem.running && !dockItem.lifted
        width: 5
        height: 5
        radius: 2.5
        color: Kirigami.Theme.textColor
        opacity: 0.75
        x: dockItem.edge === "bottom" ? (dockItem.size - width) / 2 : (dockItem.edge === "left" ? (dockItem.dotRoom - width) / 2 - 1 : dockItem.size + (dockItem.dotRoom - width) / 2 + 1)
        y: dockItem.edge === "bottom" ? dockItem.size + (dockItem.dotRoom - height) / 2 + 1 : (dockItem.size - height) / 2
    }

    // Bounce away from the screen edge while launching or demanding attention.
    SequentialAnimation {
        id: bounce
        loops: dockItem.launching ? Animation.Infinite : 3
        readonly property real distance: -Math.round(dockItem.size * 0.32) * (dockItem.edge === "right" ? -1 : 1)
        readonly property string axis: dockItem.vertical ? "x" : "y"
        NumberAnimation { target: lift; property: bounce.axis; to: bounce.distance; duration: 260; easing.type: Easing.OutQuad }
        NumberAnimation { target: lift; property: bounce.axis; to: 0; duration: 340; easing.type: Easing.OutBounce }
        onStopped: { lift.x = 0; lift.y = 0 }
    }
    onLaunchingChanged: launching ? bounce.restart() : bounce.loops = 1
    onAttentionChanged: if (attention && !bounce.running) bounce.restart()

    MouseArea {
        id: mouse
        property point pressPoint
        property bool dragged: false
        property bool menuShown: false

        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        // Click and hold opens the menu, like a Mac.
        pressAndHoldInterval: 600

        onPressed: event => {
            pressPoint = Qt.point(event.x, event.y)
            dragged = false
            menuShown = false
        }
        onPositionChanged: event => {
            if (!pressed || !dockItem.draggable || !(pressedButtons & Qt.LeftButton)) {
                return
            }
            if (!dragged && Math.hypot(event.x - pressPoint.x, event.y - pressPoint.y) > 8) {
                dragged = true
                dockItem.dragStarted()
            }
            if (dragged) {
                dockItem.dragMoved(mapToItem(null, event.x, event.y))
            }
        }
        onReleased: if (dragged) dockItem.dragEnded()
        onCanceled: if (dragged) { dragged = false; dockItem.dragEnded() }
        onPressAndHold: event => {
            if (!dragged && event.button === Qt.LeftButton) {
                menuShown = true
                dockItem.menuRequested()
            }
        }
        onClicked: event => {
            if (dragged || menuShown) {
                return
            }
            if (event.button === Qt.RightButton) {
                dockItem.menuRequested()
            } else if (event.button === Qt.MiddleButton) {
                dockItem.newInstanceRequested()
            } else {
                dockItem.activated()
            }
        }
    }
}
