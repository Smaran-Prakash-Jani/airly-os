// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

import QtQuick
import QtQuick.Effects
import QtQuick.Window
import org.kde.layershell as LayerShell
import org.airlyos.screensaver

// The screen saver on one screen, above everything, the menu bar and dock too: pixel snow over a
// night sky or the ASCII scenes, and the song playing. Any input ends it.
Window {
    id: window

    required property var modelData
    required property int index

    screen: modelData
    width: modelData.width
    height: modelData.height
    color: "transparent"

    LayerShell.Window.scope: "screensaver"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    // Keys come here, so the key that ends the screen saver does not also reach an app.
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityExclusive
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
                               | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1

    // Layer-shell settings must be in place before the window first appears.
    Component.onCompleted: {
        visible = true
        scene.opacity = 1
    }

    Item {
        id: scene

        anchors.fill: parent
        opacity: 0
        focus: true

        states: State {
            when: Saver.closing
            PropertyChanges { scene.opacity: 0 }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: Saver.closing ? 380 : 1400
                easing.type: Easing.InOutQuad
            }
        }

        Keys.onPressed: event => {
            event.accepted = true
            Saver.dismiss()
        }

        // Pixel snow, or the ASCII scenes (videos).
        Loader {
            anchors.fill: parent
            sourceComponent: Saver.scene === "snow" ? snowScene : videoScenes
        }
        Component {
            id: snowScene

            Snow {
                seed: window.index + 1
            }
        }
        Component {
            id: videoScenes

            Scenes {
                scene: Saver.scene
                seed: window.index
            }
        }

        // The song playing, with its lyrics.
        NowPlaying {
            anchors.fill: parent
        }

        MouseArea {
            id: input

            property point first
            property bool placed: false

            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
            cursorShape: Qt.BlankCursor

            // The first position is where the pointer rests; a real movement away from it ends
            // the screen saver, a twitch of the desk does not.
            onPositionChanged: mouse => {
                if (!placed) {
                    first = Qt.point(mouse.x, mouse.y)
                    placed = true
                } else if (Math.abs(mouse.x - first.x) + Math.abs(mouse.y - first.y) > 6) {
                    Saver.dismiss()
                }
            }
            onPressed: Saver.dismiss()
            onWheel: Saver.dismiss()
        }
    }
}
