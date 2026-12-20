// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

pragma Singleton

import QtQuick

// The effects, by their number in effects.frag, and how the grid shows them: pages of nine with
// Normal in the middle of each, like Photo Booth's.
QtObject {
    readonly property var names: ({
        0: qsTr("Normal"), 1: qsTr("Warm"), 2: qsTr("Cool"), 3: qsTr("Vivid"), 4: qsTr("Fade"),
        5: qsTr("Mono"), 6: qsTr("Noir"), 7: qsTr("Sepia"), 8: qsTr("Polaroid"), 9: qsTr("Comic"),
        10: qsTr("Pop Art"), 11: qsTr("Thermal"), 12: qsTr("X-Ray"), 13: qsTr("Glow"), 14: qsTr("Fisheye"),
        15: qsTr("Dent"), 16: qsTr("Twirl"), 17: qsTr("Squeeze"), 18: qsTr("Stretch"), 19: qsTr("Mirror"),
        20: qsTr("Kaleidoscope"), 21: qsTr("Light Tunnel"), 22: qsTr("Wave"), 23: qsTr("Pixel"), 24: qsTr("Sketch")
    })
    readonly property var pages: [
        [1, 2, 3, 4, 0, 5, 6, 7, 8],
        [9, 10, 11, 12, 0, 13, 23, 24, 19],
        [14, 15, 16, 17, 0, 18, 20, 21, 22]
    ]
    readonly property int polaroid: 8
    // Effects that move (redrawn every frame even when the camera's picture is still).
    function moving(effect) {
        return effect === 22
    }
}
