/*
    SPDX-FileCopyrightText: 2026 Vanguard OS contributors
    SPDX-License-Identifier: GPL-3.0-or-later
*/

// The Vanguard start-up screen: the logo and a thin progress bar on black, like the boot screen
// before it, so turning on the computer and logging in read as one calm sequence.
// KSplash raises `stage` from 1 to 6 as the desktop comes up, then closes this screen.
import QtQuick

Rectangle {
    id: root

    property int stage

    readonly property real unit: Math.max(1, Math.min(width, height) / 900) // scales with the screen

    color: "black"

    // The logo: a pane with a bar on its right, drawn from shapes so it stays sharp at any size.
    Item {
        id: logo
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -24 * root.unit
        width: 76 * root.unit
        height: 64 * root.unit
        opacity: 0

        Rectangle {
            anchors.fill: parent
            radius: 18 * root.unit
            color: "transparent"
            border.color: "white"
            border.width: 9 * root.unit
        }
        Rectangle {
            x: 51 * root.unit
            y: 17 * root.unit
            width: 10.5 * root.unit
            height: 30 * root.unit
            radius: width / 2
            color: "white"
        }
    }

    // Progress: a thin white line in a faint track.
    Rectangle {
        id: track
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: logo.bottom
        anchors.topMargin: 56 * root.unit
        width: 180 * root.unit
        height: Math.round(5 * root.unit)
        radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.22)
        opacity: 0

        Rectangle {
            height: parent.height
            radius: parent.radius
            color: "white"
            width: parent.width * Math.min(root.stage, 6) / 6
            Behavior on width {
                NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
            }
        }
    }

    SequentialAnimation {
        running: true
        NumberAnimation { target: logo; property: "opacity"; to: 1; duration: 450; easing.type: Easing.OutCubic }
        NumberAnimation { target: track; property: "opacity"; to: 1; duration: 250 }
    }
}
