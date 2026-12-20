// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

import QtQuick
import QtQuick.Effects
import org.airlyos.screensaver

// Pixel snow falling over a deep night sky, with a soft glow.
Item {
    id: root

    property int seed: 1

    // A deep night sky, a little lighter towards the horizon.
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#03050b" }
            GradientStop { position: 0.65; color: "#08101f" }
            GradientStop { position: 1.0; color: "#0f1b30" }
        }
    }

    // The glow around the snow: a blurred copy underneath it.
    MultiEffect {
        anchors.fill: snow
        source: snow
        blurEnabled: true
        blur: 1.0
        blurMax: 40
        blurMultiplier: 0.4
        brightness: 0.15
        opacity: 0.75
    }

    PixelSnow {
        id: snow

        anchors.fill: parent
        running: root.visible
        seed: root.seed
        cellSize: 3
        density: 0.55
        wind: 0.2
    }
}
