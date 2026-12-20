// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

import QtQuick
import QtMultimedia
import org.airlyos.screensaver

// The ASCII scenes: one, looping, or all of them in turn ("shuffle": a new one after two loops,
// in a random order, each screen starting at a different one), cross-faded. Two players take
// turns, so the next scene is already moving when it fades in; the one faded out stops.
Item {
    id: root

    property string scene: "shuffle"
    property int seed: 0
    // Two loops of a 12-second scene.
    property int sceneSeconds: 24

    readonly property var scenes: Saver.scenes
    property var order: []
    property int step: 0
    property Video front: first
    property Video back: second

    function videoOf(id) {
        for (const entry of scenes) {
            if (entry.id === id) {
                return entry.video
            }
        }
        return scenes.length > 0 ? scenes[0].video : ""
    }
    function shuffled() {
        const videos = scenes.map(entry => entry.video)
        for (let i = videos.length - 1; i > 0; --i) {
            const j = Math.floor(Math.random() * (i + 1))
            const swap = videos[i]
            videos[i] = videos[j]
            videos[j] = swap
        }
        return videos
    }
    function show(video) {
        if (front.source.toString() === "") {
            front.source = video
            front.play()
            return
        }
        back.source = video
        back.play()
        // The one coming in is drawn on top while it fades in.
        back.z = 1
        front.z = 0
        fade.restart()
    }
    function next() {
        if (order.length === 0) {
            return
        }
        step = (step + 1) % order.length
        show(order[step])
    }

    Component.onCompleted: {
        if (scene === "shuffle") {
            order = shuffled()
            step = order.length > 0 ? seed % order.length : 0
            show(order[step] || "")
        } else {
            show(videoOf(scene))
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
    }

    Video {
        id: first

        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
        loops: MediaPlayer.Infinite
        muted: true
    }
    Video {
        id: second

        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
        loops: MediaPlayer.Infinite
        muted: true
        opacity: 0
    }

    SequentialAnimation {
        id: fade

        NumberAnimation {
            target: root.back
            property: "opacity"
            from: 0
            to: 1
            duration: 1600
            easing.type: Easing.InOutQuad
        }
        ScriptAction {
            script: {
                const old = root.front
                old.stop()
                old.opacity = 0
                root.front = root.back
                root.back = old
            }
        }
    }

    Timer {
        interval: root.sceneSeconds * 1000
        repeat: true
        running: root.scene === "shuffle" && root.order.length > 1
        onTriggered: root.next()
    }
}
