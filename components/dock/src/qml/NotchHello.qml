// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// "hello", written in one flowing stroke as if by hand, for the notch to show when a session starts.
// The stroke is a dash as long as the whole word, slid along it, so the pen seems to move.

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

Item {
    id: hello

    // The word is drawn at 480 x 170 and scaled to fit.
    readonly property real naturalWidth: 480
    readonly property real naturalHeight: 170
    // Where the pen has got to: 0 nothing, 1 the whole word.
    property real progress: 0
    property int duration: 2100

    signal written()

    function write() {
        pen.restart()
    }

    implicitWidth: naturalWidth
    implicitHeight: naturalHeight

    Item {
        id: word

        width: hello.naturalWidth
        height: hello.naturalHeight
        anchors.centerIn: parent
        scale: Math.min(hello.width / width, hello.height / height)
        layer.enabled: true
        layer.samples: 4 // smooth edges: dashed strokes need Qt's geometry renderer, which has none
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(1, 1, 1, 0.55)
            shadowBlur: 0.6
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 0
        }

        Shape {
            anchors.fill: parent
            ShapePath {
                // The word is about 182 stroke widths long; the dash and the gap are a little longer.
                strokeColor: "white"
                strokeWidth: 7
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                strokeStyle: ShapePath.DashLine
                dashPattern: [190, 190]
                dashOffset: 190 * (1 - hello.progress)
                PathSvg {
                    path: "M 14 120 C 40 112 66 66 76 36 C 84 12 66 6 60 30 C 54 58 50 96 46 122 C 56 92 72 78 86 82 C 100 86 96 106 98 118 C 100 126 112 124 122 112 C 136 98 154 92 150 80 C 146 70 126 74 124 94 C 122 114 138 124 156 120 C 172 116 182 100 190 78 C 198 54 210 22 200 16 C 188 10 178 42 178 72 C 178 102 184 122 202 120 C 216 118 226 100 234 76 C 242 52 254 22 244 16 C 232 10 222 42 222 72 C 222 102 230 122 248 120 C 262 118 268 104 276 92 C 284 82 296 80 300 82 C 278 80 268 118 290 121 C 312 124 320 94 304 83 C 296 78 288 84 292 92 C 298 100 322 96 350 82"
                }
            }
        }
    }

    NumberAnimation {
        id: pen
        target: hello
        property: "progress"
        from: 0
        to: 1
        duration: hello.duration
        easing.type: Easing.InOutSine
        onFinished: hello.written()
    }
}
