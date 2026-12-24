// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// The notch's little character: a face of dots, like a dot-matrix display, living in the tab while
// nothing else shows there. Its eyes are lit dots on a faint grid; they blink and glance about,
// smile while the pointer is on the notch, open wide at a message (volume, brightness...), and
// after a while with nothing happening they close and it dozes, "z"s drifting up, until something
// wakes it. Each dot fades on its own, so one face melts into the next. The eyes come in several
// shapes and colours, chosen in Settings > Appearance, where this same face shows them.

import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: face

    // What happens around it (Notch.qml): the pointer is on the notch; a message is showing.
    property bool pointed: false
    property bool alerted: false
    property bool running: visible

    readonly property int columns: 13
    readonly property int rows: 5
    property real dot: 3
    readonly property real gap: Math.max(1, Math.round(dot * 0.45))

    // "open", "blink", "left", "right", "happy", "wide", "asleep"
    property string expression: "open"
    property string resting: "open" // what it goes back to after a blink
    property bool asleep: false

    implicitWidth: columns * dot + (columns - 1) * gap
    implicitHeight: rows * dot + (rows - 1) * gap

    // The eyes to wear: "classic", "round", "tall", "hearts", "stars" or "visor"; and their colour:
    // "white", "blue", "green", "amber", "pink" or "violet" (Settings > Appearance).
    property string eyes: "classic"
    property string ink: "white"
    // Something is being recorded: it stays awake and looks about more.
    property bool watching: false

    readonly property var inks: ({
        "white": "#ffffff", "blue": "#4da3ff", "green": "#3ddc84", "amber": "#ffb340", "pink": "#ff6fae", "violet": "#b18cff"
    })

    // One eye each, three or five dots wide; the other is the same. A glance moves both eyes over
    // by a dot, unless the eye has a pupil that moves instead (`left`, `right`).
    readonly property var eyeShapes: ({
        "classic": { open: ["...", "###", "###", "###", "..."],
                     wide: [".###.", "#...#", "#.#.#", "#...#", ".###."] },
        "round":   { open: [".###.", "#...#", "#.#.#", "#...#", ".###."],
                     left: [".###.", "#...#", "##..#", "#...#", ".###."],
                     right: [".###.", "#...#", "#..##", "#...#", ".###."],
                     wide: [".###.", "#.#.#", "#####", "#.#.#", ".###."] },
        "tall":    { open: [".#.", "###", "###", "###", ".#."] },
        "hearts":  { open: [".#.#.", "#####", "#####", ".###.", "..#.."] },
        "stars":   { open: ["..#..", "#####", ".###.", ".###.", ".#.#."] },
        "visor":   { open: [".....", "#####", "#####", ".....", "....."],
                     wide: ["#####", "#####", "#####", ".....", "....."] }
    })
    // Faces that look the same whichever eyes it wears.
    readonly property var faces: ({
        "happy":  [".............",
                   "...#.....#...",
                   "..#.#...#.#..",
                   ".............",
                   "....#####...."],
        "asleep": [".............",
                   ".............",
                   "..###...###..",
                   ".............",
                   "......#......"]
    })
    // The lit dots as rows of 13: "#" lit.
    readonly property var lit: {
        if (faces[expression]) {
            return faces[expression]
        }
        const shape = eyeShapes[eyes] || eyeShapes.classic
        let eye = shape.open
        let shift = 0
        if (expression === "blink") {
            const line = "#".repeat(eye[0].length)
            const none = ".".repeat(eye[0].length)
            eye = [none, none, none, line, none]
        } else if (expression === "wide") {
            eye = shape.wide || shape.open
        } else if (expression === "left" || expression === "right") {
            if (shape[expression]) {
                eye = shape[expression]
            } else {
                shift = expression === "left" ? -1 : 1
            }
        }
        const width = eye[0].length
        const first = 3 - (width - 1) / 2 + shift // the eyes' middles are at dots 3 and 9
        return eye.map(row => (".".repeat(first) + row + ".".repeat(6 - width) + row).padEnd(columns, "."))
    }

    function lookAround() {
        if (asleep || pointed || alerted) {
            return
        }
        const roll = Math.random()
        resting = roll < 0.22 ? "left" : roll < 0.44 ? "right" : "open"
        expression = resting
    }
    function blink() {
        if (asleep || alerted) {
            return
        }
        expression = "blink"
        unblink.restart()
    }
    function wake() {
        asleep = false
        if (!watching) {
            dozeOff.restart()
        }
        expression = pointed ? "happy" : alerted ? "wide" : resting
    }

    onPointedChanged: wake()
    onAlertedChanged: wake()
    onWatchingChanged: wake()
    onAsleepChanged: if (asleep) expression = "asleep"
    onRunningChanged: if (running) wake()

    Grid {
        anchors.centerIn: parent
        columns: face.columns
        spacing: face.gap

        Repeater {
            model: face.columns * face.rows
            delegate: Rectangle {
                required property int index
                readonly property bool on: face.lit[Math.floor(index / face.columns)].charAt(index % face.columns) === "#"
                width: face.dot
                height: face.dot
                radius: width / 2
                color: face.inks[face.ink] || "white"
                opacity: on ? 0.95 : 0.09
                Behavior on opacity {
                    NumberAnimation { duration: 90; easing.type: Easing.OutQuad }
                }
            }
        }
    }

    // Dozing: "z"s rise from its right side and fade.
    Repeater {
        model: 3
        delegate: Text {
            id: zed
            required property int index
            // Each rises for 2.7 s, 0.9 s after the one before.
            readonly property real time: face.dozed - index * 900
            readonly property real way: Math.max(0, Math.min(1, time / 2700))
            x: face.implicitWidth + face.dot * (1 + 3 * way)
            y: face.implicitHeight * (0.4 - 1.3 * Math.sin(way * Math.PI / 2))
            text: "z"
            color: face.inks[face.ink] || "white"
            opacity: time <= 0 || time >= 2700 ? 0 : 0.85 * (time < 600 ? time / 600 : (2700 - time) / 2100)
            font.pixelSize: Math.round(face.dot * (2.4 + index * 0.5))
            font.weight: Font.Bold
        }
    }
    // They drift in small steps, about 7 a second (as the cat in the menu bar runs), like the dots.
    // Each step has the screen drawn again for as long as it sleeps: at 15 a second the sleeping
    // face cost more than everything else on a desktop at rest.
    property int dozed: 0 // milliseconds
    Timer {
        interval: 135
        repeat: true
        running: face.asleep && face.running
        onRunningChanged: face.dozed = 0
        onTriggered: face.dozed = (face.dozed + interval) % 4500
    }

    Timer {
        id: unblink
        interval: 130
        onTriggered: if (face.expression === "blink") face.expression = face.pointed ? "happy" : face.resting
    }
    // A blink every few seconds, a glance now and then.
    Timer {
        interval: 2600 + Math.random() * 3400
        repeat: true
        running: face.running && !face.asleep
        onTriggered: {
            interval = 2600 + Math.random() * 3400
            face.blink()
        }
    }
    Timer {
        interval: 4200 + Math.random() * 4000
        repeat: true
        running: face.running && !face.asleep
        onTriggered: {
            interval = face.watching ? 1400 + Math.random() * 1600 : 4200 + Math.random() * 4000
            face.lookAround()
        }
    }
    // Three minutes with nothing happening, and it dozes off.
    Timer {
        id: dozeOff
        interval: 3 * 60 * 1000
        running: face.running && !face.pointed && !face.alerted && !face.watching
        onTriggered: face.asleep = true
    }
}
