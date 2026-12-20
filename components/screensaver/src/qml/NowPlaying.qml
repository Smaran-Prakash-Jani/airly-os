// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.mpris as Mpris
import org.airlyos.shell as Shell

// Over the screen saver while a song plays: its cover, title and artist in a glass capsule at the
// top left, with how far it has got, and its lyrics near the bottom, the line being sung large
// and the next one faint below it. Pausing hides it all.
Item {
    id: root

    readonly property var player: mpris.currentPlayer
    readonly property bool playing: !!player && player.playbackStatus === Mpris.PlaybackStatus.Playing
    readonly property real unit: Math.max(height / 1080, 0.6) * 10

    opacity: playing ? 1 : 0
    visible: opacity > 0
    Behavior on opacity {
        NumberAnimation { duration: 900; easing.type: Easing.InOutQuad }
    }

    Mpris.Mpris2Model { id: mpris }

    Shell.Lyrics {
        id: lyrics

        title: root.player ? root.player.track : ""
        artist: root.player ? root.player.artist : ""
        album: root.player ? root.player.album : ""
        length: root.player ? root.player.length : 0
        position: root.player ? root.player.position : 0
        playing: root.playing
    }

    // MPRIS only reports the position when asked.
    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: root.playing
        onTriggered: root.player.updatePosition()
    }

    // The song.
    Rectangle {
        id: capsule

        x: root.unit * 4
        y: root.unit * 4
        width: song.implicitWidth + root.unit * 3.2
        height: root.unit * 8
        radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.10)
        border.color: Qt.rgba(1, 1, 1, 0.18)
        border.width: 1

        RowLayout {
            id: song

            anchors.verticalCenter: parent.verticalCenter
            x: root.unit * 1.0
            spacing: root.unit * 1.4

            Item {
                Layout.preferredWidth: root.unit * 6
                Layout.preferredHeight: root.unit * 6

                Image {
                    id: cover

                    anchors.fill: parent
                    source: root.player ? root.player.artUrl : ""
                    sourceSize: Qt.size(width * 2, height * 2)
                    fillMode: Image.PreserveAspectCrop
                    visible: false
                }
                Rectangle {
                    id: coverMask

                    anchors.fill: parent
                    radius: width / 2
                    visible: false
                    layer.enabled: true
                }
                MultiEffect {
                    anchors.fill: parent
                    source: cover
                    maskEnabled: true
                    maskSource: coverMask
                    visible: cover.status === Image.Ready
                }
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: parent.width * 0.5
                    height: width
                    source: "media-album-cover"
                    color: "white"
                    isMask: true
                    visible: cover.status !== Image.Ready
                }
                // How far the song has got: a ring around the cover.
                Canvas {
                    id: ring

                    readonly property real progress: lyrics.length > 0 ? Math.min(Math.max(lyrics.position / lyrics.length, 0), 1) : 0

                    anchors.fill: parent
                    anchors.margins: -root.unit * 0.45
                    onProgressChanged: requestPaint()
                    onPaint: {
                        const context = getContext("2d")
                        context.reset()
                        const r = width / 2 - root.unit * 0.15
                        context.lineWidth = root.unit * 0.25
                        context.lineCap = "round"
                        context.strokeStyle = Qt.rgba(1, 1, 1, 0.18)
                        context.beginPath()
                        context.arc(width / 2, height / 2, r, 0, Math.PI * 2)
                        context.stroke()
                        if (progress > 0) {
                            context.strokeStyle = Qt.rgba(1, 1, 1, 0.9)
                            context.beginPath()
                            context.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + progress * Math.PI * 2)
                            context.stroke()
                        }
                    }
                }
            }
            ColumnLayout {
                spacing: root.unit * 0.2

                Text {
                    Layout.maximumWidth: root.unit * 40
                    text: root.player ? root.player.track : ""
                    color: "white"
                    font.pixelSize: root.unit * 1.9
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    Layout.maximumWidth: root.unit * 40
                    text: root.player ? [root.player.artist, root.player.identity].filter(part => !!part).join(" · ") : ""
                    color: Qt.rgba(1, 1, 1, 0.68)
                    font.pixelSize: root.unit * 1.5
                    elide: Text.ElideRight
                }
            }
        }
    }

    // The lyrics: the line being sung, then the next, faint. A new line rises into place.
    Item {
        id: words

        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.74
        width: parent.width * 0.8
        height: root.unit * 16
        visible: lyrics.available

        Text {
            id: sung

            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: lyrics.line
            color: "white"
            font.pixelSize: root.unit * 4.4
            font.weight: Font.Bold
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            style: Text.Raised
            styleColor: Qt.rgba(0, 0, 0, 0.35)
        }
        Text {
            anchors.top: sung.bottom
            anchors.topMargin: root.unit * 1.2
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: lyrics.nextLine
            color: Qt.rgba(1, 1, 1, 0.42)
            font.pixelSize: root.unit * 2.6
            font.weight: Font.DemiBold
            wrapMode: Text.WordWrap
            maximumLineCount: 1
            elide: Text.ElideRight
        }

        Connections {
            target: lyrics
            function onCurrentChanged() {
                rise.restart()
            }
        }
        ParallelAnimation {
            id: rise

            NumberAnimation {
                target: sung
                property: "opacity"
                from: 0.2
                to: 1
                duration: 320
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: sung
                property: "y"
                from: root.unit * 2
                to: 0
                duration: 420
                easing.type: Easing.OutBack
            }
        }
    }
}
