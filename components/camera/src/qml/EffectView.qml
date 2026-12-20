// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

import QtQuick

// The camera's picture through one effect (effects.frag).
ShaderEffect {
    id: view

    property var source // a ShaderEffectSource of the camera's picture
    property int effect: 0
    property int mirrored: 1
    property real time: 0
    property point texel: Qt.point(1 / Math.max(1, sourceWidth), 1 / Math.max(1, sourceHeight))
    property real aspect: width / Math.max(1, height)
    // The camera's picture in pixels, for the effects that look at neighbouring pixels.
    property real sourceWidth: 1280
    property real sourceHeight: 720

    fragmentShader: "qrc:/airly-camera/shaders/effects.frag.qsb"

    NumberAnimation on time {
        running: Effects.moving(view.effect) && view.visible
        from: 0
        to: 3600
        duration: 3600 * 1000
        loops: Animation.Infinite
    }
}
