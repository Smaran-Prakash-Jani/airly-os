// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// The notch: a black tab at the top centre of the screen, over the menu bar, as on a MacBook.
// While music plays it widens a little to show the cover and a moving level. Pointing at it
// springs it open into a panel: what's playing with its controls and this week's dates on one
// page, the shelf on the other. Dragging files onto it opens two places to drop them: the shelf,
// which keeps them for later (drag them out again anywhere), or Send to Phone (KDE Connect).
// Plasma's on-screen messages (volume, brightness, "Performance Mode"...) drop down from it for a
// moment as an island under the tab, instead of a popup in the corner.
// It has more to say: while a song plays, the line being sung shows in the tab (kept within the
// menu bar's height, so it covers no window); a little dot-matrix face lives in the tab while
// nothing else does (NotchFace.qml); when a session starts it drops down and writes "hello"
// (NotchHello.qml); and the panel has a page of tasks (NotchTasks.qml).
// While an app uses the microphone or a camera, the tab shows a blinking red light, for how long,
// and which of the two, whatever else is going on.
// At 20 % and 10 % of battery it warns, with a button for Low Power (LowBattery.qml).
// Hidden while a full-screen window is in front, and when turned off in Appearance.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.plasma.private.mpris as Mpris
import org.airlyos.dock
import org.airlyos.shell as Shell

Window {
    id: notch

    property bool hidden: false // a full-screen window is in front

    // "idle" (the tab), "open" (pointed at) or "drop" (files dragged over it).
    property string mode: "idle"
    property int page: 0 // 0 what's playing and the dates, 1 the shelf, 2 tasks

    readonly property var player: mpris.currentPlayer
    readonly property bool playing: !!player && player.playbackStatus === Mpris.PlaybackStatus.Playing
    // Files are being dragged over the notch or one of its drop targets.
    readonly property bool dragInside: drops.containsDrag || shelfTarget.hot || phoneTarget.hot

    // Sizes: the tab is as tall as the menu bar (never taller, so it never reaches into the
    // windows below) and about as wide as a MacBook's notch; the panel about a third of a laptop
    // screen wide.
    readonly property real unit: Kirigami.Units.gridUnit
    // The menu bar's own height, as Plasma keeps it; until that is known, worked out the way the
    // desktop layout first set it (from the height of an "M", not Kirigami's taller grid unit,
    // which made the tab 4 px taller than the menu bar).
    readonly property int barHeight: Dock.menuBarHeight > 0 ? Dock.menuBarHeight : 2 * Math.round(layoutUnit * 1.75 / 2)
    readonly property int layoutUnit: {
        const height = Math.ceil(letterM.boundingRect("M").height)
        return height % 2 === 0 ? height : height + 1
    }
    FontMetrics { id: letterM; font: Kirigami.Theme.defaultFont }
    readonly property real tabWidth: Math.round(unit * 8.5)
    readonly property real liveWidth: tabWidth + 2 * barHeight
    readonly property real panelWidth: Math.round(unit * 35)
    readonly property real panelHeight: Math.round(unit * 10.6)
    readonly property real ear: Math.round(unit * 0.45)      // the inward curve where it meets the top edge
    readonly property real shadowRoom: Math.round(unit * 1.6)

    // An on-screen message from Plasma (Dock.osdLevel and osdMessage): { icon, text, level }, the
    // level 0..1, or -1 for a message without one. Shown for a moment, unless the notch is open.
    // While it shows, Plasma's own popup stays hidden (KWin script airly-osd).
    property var osd: null
    property var shownOsd: ({ icon: "", text: "", level: -1 }) // kept while the island closes
    readonly property bool showingOsd: osd !== null && mode === "idle" && !batteryAlert
    readonly property real osdWidth: Math.round(unit * 17)
    readonly property real osdHeight: barHeight + Math.round(unit * 2.3)
    function showOsd(message) {
        osd = message
        shownOsd = message
        osdTimer.restart()
    }
    Timer {
        id: osdTimer
        interval: 1800 // as long as Plasma shows its own
        onTriggered: notch.osd = null
    }
    Connections {
        target: Dock
        function onOsdLevel(icon, value, maximum, text) {
            notch.showOsd({ icon: icon, text: text, level: maximum > 0 ? Math.max(0, Math.min(1, value / maximum)) : 0 })
        }
        function onOsdMessage(icon, text) {
            notch.showOsd({ icon: icon, text: text, level: -1 })
        }
    }

    // The song's lyrics, line by line (org.airlyos.shell; off in Appearance). While they show, the
    // tab widens to hold the line being sung between the cover and the level.
    Shell.Lyrics {
        id: lyrics
        title: notch.player ? notch.player.track : ""
        artist: notch.player ? notch.player.artist : ""
        album: notch.player ? notch.player.album : ""
        length: notch.player ? notch.player.length : 0
        position: notch.player ? notch.player.position : 0
        playing: notch.playing
    }
    Timer {
        // MPRIS only reports the position when asked.
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: notch.playing && notch.visible && lyrics.available
        onTriggered: notch.player.updatePosition()
    }
    // The battery runs low: an island with what is left and a button for Low Power. It stays until
    // it is answered, or for a while. Without the notch (off, or a full-screen window in front), it
    // comes as a notification.
    property int batteryLeft: 0
    property bool batteryAlert: false
    // Low Power was just pressed: the pointer still rests on the notch, but not to open it.
    property bool answered: false
    readonly property bool showingBattery: batteryAlert && mode === "idle"
    readonly property real batteryWidth: Math.round(unit * 21)
    LowBattery {
        id: lowBattery
        onWarn: percent => {
            notch.batteryLeft = percent
            if (notch.visible) {
                notch.batteryAlert = true
                batteryTimer.restart()
            } else {
                Dock.notify("battery-caution", qsTr("Battery Low"), qsTr("%1% left. Connect the power adapter soon.").arg(percent))
            }
        }
        onDrainingChanged: if (!draining) notch.batteryAlert = false // plugged in
    }
    Timer {
        id: batteryTimer
        interval: 12000
        onTriggered: notch.batteryAlert = false
    }

    // An app is recording sound or using a camera: since when, and for how long now.
    readonly property bool micInUse: microphoneWatch.inUse
    readonly property bool capturing: Dock.notchRecording && (micInUse || cameraWatch.inUse)
    property double captureStart: 0
    property int captureSeconds: 0
    property bool lightOn: true
    readonly property string captureTime: {
        const pad = value => String(value).padStart(2, "0")
        const hours = Math.floor(captureSeconds / 3600)
        const minutes = Math.floor(captureSeconds / 60) % 60
        return hours > 0 ? hours + ":" + pad(minutes) + ":" + pad(captureSeconds % 60) : minutes + ":" + pad(captureSeconds % 60)
    }
    onCapturingChanged: {
        if (capturing) {
            captureStart = Date.now()
            captureSeconds = 0
            lightOn = true
        }
    }
    Timer {
        interval: 500
        repeat: true
        running: notch.capturing && notch.visible
        onTriggered: {
            notch.lightOn = !notch.lightOn
            notch.captureSeconds = Math.floor((Date.now() - notch.captureStart) / 1000)
        }
    }
    Shell.CameraWatch { id: cameraWatch }
    Shell.MicrophoneWatch { id: microphoneWatch }
    readonly property int openTasks: Dock.tasks.filter(task => !task.done).length
    readonly property bool showingLyrics: playing && lyrics.available
    readonly property real lyricsWidth: Math.round(unit * 24)

    // "hello", written in the notch once when a session starts (Dock.claimHello; off in Appearance).
    property bool showingHello: false
    readonly property real helloWidth: Math.round(unit * 17)
    readonly property real helloHeight: barHeight + Math.round(unit * 5.4)
    Timer {
        id: helloStart
        interval: 1400 // the desktop settles first
        onTriggered: {
            if (notch.visible && notch.mode === "idle") {
                notch.showingHello = true
                helloPen.start()
            }
        }
    }
    Timer {
        id: helloPen
        interval: 320 // the island opens, then the pen starts
        onTriggered: helloWord.write()
    }
    Timer {
        id: helloEnd
        interval: 1500
        onTriggered: notch.showingHello = false
    }

    readonly property bool expanded: mode !== "idle"
    readonly property real targetWidth: expanded ? panelWidth : showingBattery ? batteryWidth : showingHello ? helloWidth : showingOsd ? osdWidth
        : capturing ? liveWidth : playing ? (showingLyrics ? lyricsWidth : liveWidth) : tabWidth
    readonly property real targetHeight: expanded ? panelHeight : showingBattery ? osdHeight : showingHello ? helloHeight : showingOsd ? osdHeight : barHeight
    // How open it is, 0 the tab .. 1 the panel: the panel's contents follow it.
    readonly property real openness: Math.max(0, Math.min(1, (shape.h - barHeight) / (panelHeight - barHeight)))

    color: "transparent"
    width: panelWidth + 2 * (ear + shadowRoom)
    height: panelHeight + shadowRoom
    readonly property bool wanted: Dock.notch && !hidden
    visible: wanted
    // Closed by the system because its display went away: opens again with the next one (see Main.qml).
    Timer {
        id: comeBack
        interval: 400
        repeat: true
        running: notch.wanted && !notch.visible
        onTriggered: {
            if (Dock.hasDisplay()) {
                notch.visible = Qt.binding(() => notch.wanted);
            }
        }
    }

    LayerShell.Window.scope: "notch"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    // The keyboard only while the tasks page is open, for typing a task.
    LayerShell.Window.keyboardInteractivity: expanded && page === 2 ? LayerShell.Window.KeyboardInteractivityOnDemand
                                                                    : LayerShell.Window.KeyboardInteractivityNone
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop
    LayerShell.Window.exclusionZone: -1

    Mpris.Mpris2Model { id: mpris }

    // Opens after the pointer rests on it a moment, so passing by on the way to the menus or to
    // the top of a window below doesn't open it over that window; a click opens it at once.
    // Closes a moment after the pointer leaves.
    Timer {
        id: openTimer
        interval: 380
        onTriggered: if (notch.mode === "idle" && !notch.showingBattery && !notch.answered) notch.mode = "open"
    }
    Timer {
        id: closeTimer
        interval: 320 // longer after files land on the shelf, to see them there
        onTriggered: {
            if (!hover.hovered && !notch.dragInside && !(notch.page === 2 && tasksPage.typing)) {
                notch.mode = "idle"
            }
        }
    }
    onModeChanged: {
        if (mode === "idle") {
            page = 0
        }
    }

    // Only the notch takes the pointer; the rest of this window lets it through. The tab's area
    // reaches a little to the sides, so files dragged up near it find it, but not below it: the
    // top of a window under the menu bar keeps every click.
    function syncRegion() {
        const grow = notch.expanded ? 0 : Math.round(notch.unit * 0.5)
        Dock.setInputRegion(notch, Qt.rect(shape.leftEdge - notch.ear - grow, 0, shape.w + 2 * (notch.ear + grow), Math.min(shape.h, notch.expanded || notch.showingBattery ? shape.h : notch.barHeight)))
    }
    onVisibleChanged: if (visible) Qt.callLater(syncRegion)
    onShowingBatteryChanged: Qt.callLater(syncRegion)
    Component.onCompleted: {
        Qt.callLater(syncRegion)
        if (Dock.claimHello()) {
            helloStart.start()
        }
    }

    Item {
        id: shape

        // The notch's size, springing between the tab and the panel like liquid.
        property real w: notch.targetWidth
        property real h: notch.targetHeight
        property real radius: notch.expanded ? Math.round(notch.unit * 1.6)
                            : notch.showingOsd || notch.showingBattery ? Math.round(notch.unit * 1.15) : Math.round(notch.barHeight * 0.42)
        Behavior on w { SpringAnimation { spring: 3.2; damping: 0.3; epsilon: 0.25 } }
        Behavior on h { SpringAnimation { spring: 4.2; damping: 0.32; epsilon: 0.25 } }
        Behavior on radius { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        onWChanged: Qt.callLater(notch.syncRegion)
        onHChanged: Qt.callLater(notch.syncRegion)

        readonly property real leftEdge: Math.round((notch.width - w) / 2)
        anchors.fill: parent

        // The window takes the pointer only over the notch, so hovering anywhere in it counts.
        HoverHandler {
            id: hover
            onHoveredChanged: {
                if (hovered) {
                    closeTimer.stop()
                    openTimer.restart()
                } else {
                    notch.answered = false
                    openTimer.stop()
                    closeTimer.interval = 320
                    closeTimer.restart()
                }
            }
        }

        // The black shape: flat along the top of the screen, curving in at the top corners and
        // round at the bottom, with a soft shadow once it opens.
        Item {
            id: body
            anchors.fill: parent
            layer.enabled: notch.openness > 0.01
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "black"
                shadowOpacity: 0.45 * notch.openness
                shadowBlur: 0.9
                shadowVerticalOffset: Math.round(notch.unit * 0.3)
            }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    id: outline
                    readonly property real x0: shape.leftEdge
                    readonly property real x1: shape.leftEdge + shape.w
                    readonly property real e: notch.ear
                    readonly property real r: Math.min(shape.radius, shape.h / 2, shape.w / 2)
                    fillColor: "black"
                    strokeColor: "transparent"
                    startX: outline.x0 - outline.e
                    startY: 0
                    PathQuad { x: outline.x0; y: outline.e; controlX: outline.x0; controlY: 0 }
                    PathLine { x: outline.x0; y: shape.h - outline.r }
                    PathArc { x: outline.x0 + outline.r; y: shape.h; radiusX: outline.r; radiusY: outline.r; direction: PathArc.Counterclockwise }
                    PathLine { x: outline.x1 - outline.r; y: shape.h }
                    PathArc { x: outline.x1; y: shape.h - outline.r; radiusX: outline.r; radiusY: outline.r; direction: PathArc.Counterclockwise }
                    PathLine { x: outline.x1; y: outline.e }
                    PathQuad { x: outline.x1 + outline.e; y: 0; controlX: outline.x1; controlY: 0 }
                    PathLine { x: outline.x0 - outline.e; y: 0 }
                }
            }
        }

        // Where the pointer and dragged files are noticed: the notch as it is now.
        Item {
            id: sensor
            x: shape.leftEdge - notch.ear
            width: shape.w + 2 * notch.ear
            height: shape.h

            TapHandler {
                enabled: notch.mode === "idle" && !notch.showingBattery && !notch.answered
                onTapped: notch.mode = "open"
            }
            DropArea {
                id: drops
                anchors.fill: parent
                onEntered: drag => {
                    if (drag.hasUrls) {
                        closeTimer.stop()
                        notch.mode = "drop"
                    } else {
                        drag.accepted = false
                    }
                }
                onExited: {
                    closeTimer.interval = 320
                    closeTimer.restart()
                }
            }
        }

        // While music plays, the tab shows the cover on the left and a moving level on the right.
        Item {
            id: live
            x: shape.leftEdge
            width: shape.w
            height: notch.barHeight
            opacity: notch.playing && !notch.capturing && !notch.expanded ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 180 } }

            Kirigami.Icon {
                x: Math.round(notch.barHeight * 0.55) + Math.round(notch.barHeight * 0.08)
                anchors.verticalCenter: parent.verticalCenter
                width: Math.round(notch.barHeight * 0.5)
                height: width
                visible: liveCover.status !== Image.Ready
                source: "emblem-music-symbolic"
                isMask: true
                color: Kirigami.Theme.highlightColor
            }
            Image {
                id: liveCover
                x: Math.round(notch.barHeight * 0.55)
                anchors.verticalCenter: parent.verticalCenter
                width: Math.round(notch.barHeight * 0.66)
                height: width
                source: notch.player ? notch.player.artUrl : ""
                sourceSize: Qt.size(width * 2, height * 2)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: coverMask
                }
            }
            Rectangle {
                id: coverMask
                width: Math.round(notch.barHeight * 0.66)
                height: width
                radius: Math.round(width * 0.25)
                visible: false
                layer.enabled: true
            }
            Row {
                id: bars
                anchors.right: parent.right
                anchors.rightMargin: Math.round(notch.barHeight * 0.6)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Math.max(2, Math.round(notch.barHeight * 0.08))
                // 30 steps a second: bars this small look the same at the screen's full rate, which
                // would have the notch drawn all the time while music plays.
                property int time: 0 // milliseconds
                Timer {
                    interval: 33
                    repeat: true
                    running: live.visible && notch.visible
                    onTriggered: bars.time += interval
                }
                Repeater {
                    model: [0.55, 0.9, 0.7, 1.0]
                    delegate: Rectangle {
                        id: level
                        required property real modelData
                        required property int index
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(2, Math.round(notch.barHeight * 0.09))
                        height: Math.round(notch.barHeight * 0.5 * reach)
                        radius: width / 2
                        color: Kirigami.Theme.highlightColor
                        // Up and down again, each bar at its own pace.
                        readonly property real reach: {
                            const up = 260 + index * 70
                            const down = 300 + index * 50
                            const time = bars.time % (up + down)
                            const way = time < up ? time / up : 1 - (time - up) / down
                            return 0.25 + (modelData - 0.25) * (1 - Math.cos(way * Math.PI)) / 2
                        }
                    }
                }
            }
            // The line being sung, between the cover and the level; each new line rises in.
            Text {
                id: liveLyric
                anchors.left: liveCover.right
                anchors.leftMargin: Math.round(notch.barHeight * 0.45)
                anchors.right: bars.left
                anchors.rightMargin: Math.round(notch.barHeight * 0.45)
                anchors.verticalCenter: parent.verticalCenter
                visible: notch.showingLyrics
                text: lyrics.line
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                color: "white"
                font.pixelSize: Math.round(notch.barHeight * 0.42)
                font.weight: Font.DemiBold
                Connections {
                    target: lyrics
                    function onCurrentChanged() {
                        lyricRise.restart()
                    }
                }
                ParallelAnimation {
                    id: lyricRise
                    NumberAnimation { target: liveLyric; property: "opacity"; from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic }
                    NumberAnimation { target: liveLyric; property: "anchors.verticalCenterOffset"; from: notch.barHeight * 0.3; to: 0; duration: 320; easing.type: Easing.OutCubic }
                }
            }
        }

        // Recording: the red light and the time on the left, the microphone or camera on the right.
        Item {
            x: shape.leftEdge
            width: shape.w
            height: notch.barHeight
            opacity: notch.capturing && !notch.expanded && !notch.showingHello ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 180 } }

            Rectangle {
                id: recordLight
                x: Math.round(notch.barHeight * 0.55)
                anchors.verticalCenter: parent.verticalCenter
                width: Math.round(notch.barHeight * 0.3)
                height: width
                radius: width / 2
                color: "#ff3b30"
                opacity: notch.lightOn ? 1 : 0.25
                Behavior on opacity { NumberAnimation { duration: 220 } }
            }
            Text {
                anchors.left: recordLight.right
                anchors.leftMargin: Math.round(notch.barHeight * 0.22)
                anchors.verticalCenter: parent.verticalCenter
                text: notch.captureTime
                textFormat: Text.PlainText
                color: "white"
                font.pixelSize: Math.round(notch.barHeight * 0.42)
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Row {
                anchors.right: parent.right
                anchors.rightMargin: Math.round(notch.barHeight * 0.5)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Math.round(notch.barHeight * 0.12)
                Repeater {
                    model: [{ icon: "camera-web-symbolic", on: cameraWatch.inUse }, { icon: "audio-input-microphone-symbolic", on: notch.micInUse }]
                    delegate: Kirigami.Icon {
                        required property var modelData
                        width: Math.round(notch.barHeight * 0.52)
                        height: width
                        roundToIconSize: false
                        visible: modelData.on
                        source: modelData.icon
                        isMask: true
                        color: "white"
                    }
                }
            }
        }

        // The little face, while the tab has nothing else to show, or keeping watch over a recording.
        Shell.NotchFace {
            x: shape.leftEdge + Math.round((shape.w - width) / 2)
            y: Math.round((notch.barHeight - height) / 2)
            width: implicitWidth
            height: implicitHeight
            dot: Math.max(2, Math.round(notch.barHeight * 0.1))
            pointed: hover.hovered
            alerted: notch.showingOsd || notch.showingBattery
            eyes: Dock.notchEyes
            ink: Dock.notchEyeColor
            watching: notch.capturing
            opacity: Dock.notchCharacter && (!notch.playing || notch.capturing) && !notch.expanded && !notch.showingHello ? 1 : 0
            visible: opacity > 0
            running: visible && notch.visible
            Behavior on opacity { NumberAnimation { duration: 180 } }
        }

        // "hello", under the tab, when a session starts.
        Item {
            x: shape.leftEdge
            y: notch.barHeight
            width: shape.w
            height: Math.max(0, shape.h - notch.barHeight)
            clip: true
            opacity: notch.showingHello ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: notch.showingHello ? 200 : 260 } }

            NotchHello {
                id: helloWord
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round(notch.unit * 0.1)
                width: notch.helloWidth - Math.round(notch.unit * 2.4)
                height: notch.helloHeight - notch.barHeight - Math.round(notch.unit * 0.7)
                onWritten: helloEnd.start()
            }
        }

        // The battery is low: how much is left, and Low Power.
        Item {
            x: shape.leftEdge
            y: notch.barHeight
            width: shape.w
            height: Math.max(0, shape.h - notch.barHeight)
            clip: true
            opacity: notch.showingBattery ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: notch.showingBattery ? 220 : 120 } }

            RowLayout {
                x: Math.round((parent.width - width) / 2)
                y: Math.round((notch.osdHeight - notch.barHeight - height) / 2) - Math.round(notch.unit * 0.1)
                width: savePower.visible ? notch.batteryWidth - 2 * Math.round(notch.unit * 1.1) : implicitWidth
                spacing: Math.round(notch.unit * 0.6)

                // A battery with a sliver of red left.
                Item {
                    Layout.preferredWidth: Math.round(notch.unit * 1.5)
                    Layout.preferredHeight: Math.round(notch.unit * 0.76)
                    Rectangle {
                        width: parent.width - 3
                        height: parent.height
                        radius: height * 0.3
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.6)
                        Rectangle {
                            x: 2
                            y: 2
                            width: Math.max(2, (parent.width - 4) * notch.batteryLeft / 100)
                            height: parent.height - 4
                            radius: Math.min(width, height) * 0.25
                            color: "#ff453a"
                        }
                    }
                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2
                        height: Math.round(parent.height * 0.4)
                        radius: 1
                        color: Qt.rgba(1, 1, 1, 0.6)
                    }
                }
                Text {
                    Layout.fillWidth: savePower.visible
                    text: qsTr("%1% battery left").arg(notch.batteryLeft)
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: "white"
                    font.pixelSize: Math.round(notch.unit * 0.86)
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
                Rectangle {
                    id: savePower
                    visible: lowBattery.canSave
                    Layout.preferredWidth: savePowerText.implicitWidth + Math.round(notch.unit * 1.3)
                    Layout.preferredHeight: Math.round(notch.unit * 1.45)
                    radius: height / 2
                    color: "#ffd60a"
                    scale: savePowerArea.pressed ? 0.94 : 1
                    Behavior on scale { NumberAnimation { duration: 110 } }
                    Accessible.role: Accessible.Button
                    Accessible.name: savePowerText.text
                    Accessible.onPressAction: savePowerArea.clicked(null)
                    Text {
                        id: savePowerText
                        anchors.centerIn: parent
                        text: qsTr("Low Power")
                        color: "black"
                        font.pixelSize: Math.round(notch.unit * 0.78)
                        font.weight: Font.DemiBold
                    }
                    MouseArea {
                        id: savePowerArea
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            notch.answered = true
                            lowBattery.savePower()
                            notch.batteryAlert = false
                            notch.showOsd({ icon: "battery-profile-powersave", text: qsTr("Low Power Mode On"), level: -1 })
                        }
                    }
                }
            }
        }

        // An on-screen message, under the tab: its symbol, then the level as a bar (with how
        // much) or the message's text.
        Item {
            id: osdView
            x: shape.leftEdge
            y: notch.barHeight
            width: shape.w
            height: Math.max(0, shape.h - notch.barHeight)
            clip: true
            opacity: notch.showingOsd ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: notch.showingOsd ? 220 : 120 } }

            // Plasma names the display brightness "video-display-brightness", which icon themes
            // lack, so it becomes the sun; others have a one-colour form under their own name.
            readonly property string symbol: {
                const name = notch.shownOsd.icon.replace(/-symbolic$/, "")
                if (name.startsWith("video-display-brightness") || name === "display-brightness") {
                    return "display-brightness-symbolic"
                }
                if (name.startsWith("input-keyboard-brightness")) {
                    return "keyboard-brightness-symbolic"
                }
                return name + "-symbolic"
            }
            readonly property bool hasLevel: notch.shownOsd.level >= 0

            // A level fills the island's width; a message sits in the middle with its symbol, under
            // the face. It drops in as the island opens.
            RowLayout {
                readonly property real room: notch.osdWidth - 2 * Math.round(notch.unit * 1.1)
                width: osdView.hasLevel ? room : Math.min(room, implicitWidth)
                x: Math.round((osdView.width - width) / 2)
                y: Math.round((notch.osdHeight - notch.barHeight - height) / 2) - Math.round(notch.unit * 0.1)
                transform: Translate {
                    y: notch.showingOsd ? 0 : -Math.round(notch.unit * 0.6)
                    Behavior on y { SpringAnimation { spring: 4.2; damping: 0.36; epsilon: 0.25 } }
                }
                scale: notch.showingOsd ? 1 : 0.86
                Behavior on scale { SpringAnimation { spring: 4.2; damping: 0.36; epsilon: 0.005 } }
                spacing: Math.round(notch.unit * 0.7)

                Kirigami.Icon {
                    Layout.preferredWidth: Math.round(notch.unit * 1.25)
                    Layout.preferredHeight: Layout.preferredWidth
                    source: osdView.symbol
                    fallback: notch.shownOsd.icon
                    isMask: true
                    color: "white"
                }
                // The level: white filling a faint track, moving to each new value.
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(notch.unit * 0.38)
                    visible: osdView.hasLevel
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.22)
                    Rectangle {
                        height: parent.height
                        radius: parent.radius
                        color: "white"
                        width: Math.max(height, parent.width * notch.shownOsd.level)
                        opacity: notch.shownOsd.level > 0 ? 1 : 0
                        Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    }
                }
                Text {
                    Layout.fillWidth: !osdView.hasLevel
                    Layout.minimumWidth: osdView.hasLevel ? Math.round(notch.unit * 1.6) : 0
                    horizontalAlignment: osdView.hasLevel ? Text.AlignRight : Text.AlignLeft
                    verticalAlignment: Text.AlignVCenter
                    Layout.alignment: Qt.AlignVCenter
                    text: osdView.hasLevel ? Math.round(notch.shownOsd.level * 100) : notch.shownOsd.text
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: "white"
                    font.pixelSize: Math.round(notch.unit * (osdView.hasLevel ? 0.78 : 0.86))
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }

        // The panel's contents, showing as it opens; clipped to the notch as it grows, so nothing
        // shows outside the black shape.
        Item {
            x: shape.leftEdge
            width: shape.w
            height: shape.h
            clip: true

            Item {
                id: panel
                x: Math.round((shape.w - notch.panelWidth) / 2) + padding
                y: Math.round(notch.barHeight * 0.3)
                width: notch.panelWidth - 2 * padding
                height: notch.panelHeight - y - padding
                readonly property real padding: Math.round(notch.unit * 1.1)
                opacity: Math.max(0, notch.openness * 1.6 - 0.6)
                visible: opacity > 0
                scale: 0.96 + 0.04 * notch.openness
                transformOrigin: Item.Top

                // Tabs at the top left, like a Mac app's segmented control.
                Row {
                    id: tabs
                    spacing: Math.round(notch.unit * 0.3)
                    visible: notch.mode !== "drop"
                    Repeater {
                        model: [
                            { icon: "media-playback-start-symbolic", text: qsTr("Now", "the notch's first page") },
                            { icon: "folder-download-symbolic", text: qsTr("Shelf", "files kept for later") },
                            { icon: "checkbox-symbolic", text: qsTr("Tasks", "the notch's to-do list") }
                        ]
                        delegate: Rectangle {
                            id: tab
                            required property var modelData
                            required property int index
                            readonly property bool current: notch.page === index
                            width: tabRow.implicitWidth + Math.round(notch.unit * 1.2)
                            height: Math.round(notch.unit * 1.5)
                            radius: height / 2
                            color: Qt.rgba(1, 1, 1, current ? 0.16 : tabTap.pressed ? 0.1 : 0)
                            Behavior on color { ColorAnimation { duration: 150 } }
                            Row {
                                id: tabRow
                                anchors.centerIn: parent
                                spacing: Math.round(notch.unit * 0.3)
                                Kirigami.Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.round(notch.unit * 0.85)
                                    height: width
                                    source: tab.modelData.icon
                                    isMask: true
                                    color: "white"
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tab.index === 1 && Dock.shelf.length > 0 ? tab.modelData.text + " " + Dock.shelf.length
                                        : tab.index === 2 && notch.openTasks > 0 ? tab.modelData.text + " " + notch.openTasks
                                        : tab.modelData.text
                                    color: "white"
                                    font.weight: Font.DemiBold
                                }
                            }
                            TapHandler {
                                id: tabTap
                                onTapped: notch.page = tab.index
                            }
                        }
                    }
                }

                // Now: what's playing, and this week.
                RowLayout {
                    anchors.top: tabs.bottom
                    anchors.topMargin: Math.round(notch.unit * 0.7)
                    anchors.bottom: parent.bottom
                    width: parent.width
                    spacing: Math.round(notch.unit * 1.2)
                    visible: notch.mode !== "drop" && notch.page === 0

                    // The cover.
                    Rectangle {
                        Layout.fillHeight: true
                        Layout.preferredWidth: height
                        radius: Math.round(height * 0.18)
                        color: Qt.rgba(1, 1, 1, 0.1)
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: parent.width * 0.45
                            height: width
                            visible: cover.status !== Image.Ready
                            source: "emblem-music-symbolic"
                            isMask: true
                            color: Qt.rgba(1, 1, 1, 0.5)
                        }
                        Image {
                            id: cover
                            anchors.fill: parent
                            source: notch.player ? notch.player.artUrl : ""
                            sourceSize: Qt.size(width * 2, height * 2)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            visible: false
                        }
                        MultiEffect {
                            anchors.fill: parent
                            source: cover
                            visible: cover.status === Image.Ready
                            maskEnabled: true
                            maskSource: bigCoverMask
                        }
                        Rectangle {
                            id: bigCoverMask
                            anchors.fill: parent
                            radius: parent.radius
                            visible: false
                            layer.enabled: true
                        }
                    }

                    // Title, artist and the controls.
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0
                        Item { Layout.fillHeight: true }
                        Text {
                            Layout.fillWidth: true
                            text: notch.player ? (notch.player.track || notch.player.identity) : qsTr("Nothing playing")
                            color: "white"
                            font.weight: Font.DemiBold
                            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.1
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: notch.player ? (notch.player.artist || "") : ""
                            visible: text !== ""
                            color: Qt.rgba(1, 1, 1, 0.6)
                            elide: Text.ElideRight
                        }
                        // The line being sung.
                        Text {
                            Layout.fillWidth: true
                            Layout.topMargin: Math.round(notch.unit * 0.25)
                            text: lyrics.line
                            visible: notch.showingLyrics && text !== ""
                            textFormat: Text.PlainText
                            color: Kirigami.Theme.highlightColor
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Item { Layout.fillHeight: true }
                        RowLayout {
                            spacing: Math.round(notch.unit * 1.1)
                            component Control: Kirigami.Icon {
                                id: control
                                property bool usable: true
                                signal activated()
                                Layout.preferredWidth: Math.round(notch.unit * 1.3)
                                Layout.preferredHeight: Layout.preferredWidth
                                isMask: true
                                color: "white"
                                opacity: usable ? (controlTap.pressed ? 0.55 : 1) : 0.3
                                scale: controlTap.pressed ? 0.88 : 1
                                Behavior on scale { NumberAnimation { duration: 120 } }
                                TapHandler {
                                    id: controlTap
                                    enabled: control.usable
                                    onTapped: control.activated()
                                }
                            }
                            Control {
                                source: "media-skip-backward-symbolic"
                                usable: !!notch.player && notch.player.canGoPrevious
                                onActivated: notch.player.Previous()
                            }
                            Control {
                                source: notch.playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                                usable: !!notch.player && (notch.playing ? notch.player.canPause : notch.player.canPlay)
                                onActivated: notch.player.PlayPause()
                            }
                            Control {
                                source: "media-skip-forward-symbolic"
                                usable: !!notch.player && notch.player.canGoNext
                                onActivated: notch.player.Next()
                            }
                        }
                        Item { Layout.fillHeight: true }
                    }

                    Rectangle {
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1 / Screen.devicePixelRatio
                        color: Qt.rgba(1, 1, 1, 0.14)
                    }

                    // This week, today marked.
                    ColumnLayout {
                        id: week
                        Layout.preferredWidth: Math.round(notch.unit * 12)
                        Layout.fillHeight: true
                        spacing: Math.round(notch.unit * 0.3)

                        property date today: new Date()
                        Timer {
                            interval: 60000
                            repeat: true
                            running: notch.visible
                            onTriggered: week.today = new Date()
                        }
                        // Monday (or the locale's first day) to the week's last day.
                        readonly property var days: {
                            const first = Qt.locale().firstDayOfWeek % 7
                            const start = new Date(today)
                            start.setDate(today.getDate() - ((today.getDay() - first + 7) % 7))
                            const result = []
                            for (let i = 0; i < 7; ++i) {
                                const day = new Date(start)
                                day.setDate(start.getDate() + i)
                                result.push(day)
                            }
                            return result
                        }

                        Item { Layout.fillHeight: true }
                        Text {
                            text: week.today.toLocaleDateString(Qt.locale(), "dddd")
                            color: Kirigami.Theme.highlightColor
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: week.today.toLocaleDateString(Qt.locale(), "d MMMM")
                            color: "white"
                            font.weight: Font.DemiBold
                            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.25
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: Math.round(notch.unit * 0.3)
                            spacing: 0
                            Repeater {
                                model: week.days
                                delegate: ColumnLayout {
                                    id: day
                                    required property date modelData
                                    readonly property bool isToday: modelData.toDateString() === week.today.toDateString()
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: Qt.locale().dayName(day.modelData.getDay(), Locale.NarrowFormat)
                                        color: Qt.rgba(1, 1, 1, 0.45)
                                        font: Kirigami.Theme.smallFont
                                    }
                                    Rectangle {
                                        Layout.alignment: Qt.AlignHCenter
                                        Layout.preferredWidth: Math.round(notch.unit * 1.35)
                                        Layout.preferredHeight: Layout.preferredWidth
                                        radius: width / 2
                                        color: day.isToday ? Kirigami.Theme.highlightColor : "transparent"
                                        Text {
                                            anchors.centerIn: parent
                                            text: day.modelData.getDate()
                                            color: "white"
                                            font.weight: day.isToday ? Font.Bold : Font.Normal
                                        }
                                    }
                                }
                            }
                        }
                        Item { Layout.fillHeight: true }
                    }
                }

                // The shelf: files kept for later. Drag one out to put it somewhere; click to open.
                Item {
                    anchors.top: tabs.bottom
                    anchors.topMargin: Math.round(notch.unit * 0.7)
                    anchors.bottom: parent.bottom
                    width: parent.width
                    visible: notch.mode !== "drop" && notch.page === 1

                    Text {
                        anchors.right: parent.right
                        anchors.bottom: parent.top
                        anchors.bottomMargin: Math.round(notch.unit * 0.95)
                        visible: Dock.shelf.length > 0
                        text: qsTr("Clear", "empty the shelf")
                        color: clearTap.pressed ? Qt.rgba(1, 1, 1, 0.5) : Kirigami.Theme.highlightColor
                        font.weight: Font.DemiBold
                        TapHandler {
                            id: clearTap
                            onTapped: Dock.shelf = []
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        visible: Dock.shelf.length === 0
                        radius: Math.round(notch.unit * 0.9)
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.2)
                        Text {
                            anchors.centerIn: parent
                            width: parent.width - 2 * notch.unit
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: qsTr("Drop files on the notch to keep them here for later.")
                            color: Qt.rgba(1, 1, 1, 0.55)
                        }
                    }
                    ListView {
                        anchors.fill: parent
                        orientation: ListView.Horizontal
                        spacing: Math.round(notch.unit * 0.5)
                        clip: true
                        model: Dock.shelf
                        boundsBehavior: Flickable.StopAtBounds
                        delegate: Item {
                            id: file
                            required property url modelData
                            required property int index
                            width: Math.round(notch.unit * 5.2)
                            height: ListView.view.height

                            Drag.active: dragOut.active
                            Drag.dragType: Drag.Automatic
                            Drag.supportedActions: Qt.CopyAction
                            Drag.mimeData: ({ "text/uri-list": file.modelData.toString() + "\r\n" })

                            Rectangle {
                                anchors.fill: parent
                                radius: Math.round(notch.unit * 0.7)
                                color: Qt.rgba(1, 1, 1, fileHover.hovered ? 0.1 : 0)
                            }
                            Kirigami.Icon {
                                id: fileIcon
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: Math.round(notch.unit * 0.3)
                                width: Math.round(notch.unit * 2.8)
                                height: width
                                source: Dock.isImage(file.modelData) ? file.modelData : Dock.iconForFile(file.modelData)
                            }
                            Text {
                                anchors.top: fileIcon.bottom
                                anchors.topMargin: 4
                                width: parent.width - 8
                                anchors.horizontalCenter: parent.horizontalCenter
                                horizontalAlignment: Text.AlignHCenter
                                text: decodeURIComponent(file.modelData.toString().split("/").pop())
                                color: "white"
                                font: Kirigami.Theme.smallFont
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                maximumLineCount: 2
                                elide: Text.ElideMiddle
                            }
                            // Take it off the shelf.
                            Rectangle {
                                x: Math.round(notch.unit * 0.2)
                                y: x
                                width: Math.round(notch.unit * 1.1)
                                height: width
                                radius: width / 2
                                color: Qt.rgba(1, 1, 1, 0.85)
                                visible: fileHover.hovered
                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: parent.width * 0.6
                                    height: width
                                    source: "window-close-symbolic"
                                    isMask: true
                                    color: "black"
                                }
                                TapHandler {
                                    onTapped: Dock.shelf = Dock.shelf.filter((_, i) => i !== file.index)
                                }
                            }
                            HoverHandler { id: fileHover }
                            DragHandler {
                                id: dragOut
                                target: null
                                grabPermissions: PointerHandler.CanTakeOverFromAnything // over scrolling the shelf
                            }
                            TapHandler { onTapped: Qt.openUrlExternally(file.modelData) }
                        }
                    }
                }

                // Tasks: type one, tick them off.
                NotchTasks {
                    id: tasksPage
                    anchors.top: tabs.bottom
                    anchors.topMargin: Math.round(notch.unit * 0.7)
                    anchors.bottom: parent.bottom
                    width: parent.width
                    unit: notch.unit
                    visible: notch.mode !== "drop" && notch.page === 2
                }

                // Files dragged over the notch: drop them on the shelf, or send them to a phone.
                RowLayout {
                    anchors.fill: parent
                    visible: notch.mode === "drop"
                    spacing: Math.round(notch.unit * 0.8)

                    component Target: Rectangle {
                        id: target
                        readonly property bool hot: area.containsDrag
                        property string iconName
                        property string text
                        signal dropped(var urls)
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Math.round(notch.unit * 1.1)
                        color: area.containsDrag ? Qt.alpha(Kirigami.Theme.highlightColor, 0.35) : Qt.rgba(1, 1, 1, 0.07)
                        border.width: 1
                        border.color: area.containsDrag ? Kirigami.Theme.highlightColor : Qt.rgba(1, 1, 1, 0.18)
                        scale: area.containsDrag ? 1.03 : 1
                        Behavior on scale { SpringAnimation { spring: 4; damping: 0.3; epsilon: 0.005 } }
                        Behavior on color { ColorAnimation { duration: 150 } }
                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: Math.round(notch.unit * 0.4)
                            Kirigami.Icon {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: Math.round(notch.unit * 2.2)
                                Layout.preferredHeight: Layout.preferredWidth
                                source: Dock.iconsResetting ? "" : target.iconName
                                isMask: true
                                color: "white"
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: target.text
                                color: "white"
                                font.weight: Font.DemiBold
                            }
                        }
                        DropArea {
                            id: area
                            anchors.fill: parent
                            onEntered: drag => {
                                drag.accepted = drag.hasUrls
                                closeTimer.stop()
                            }
                            onExited: closeTimer.restart()
                            onDropped: drop => {
                                if (drop.hasUrls) {
                                    target.dropped(drop.urls)
                                    drop.acceptProposedAction()
                                }
                            }
                        }
                    }

                    Target {
                        id: shelfTarget
                        iconName: "folder-download-symbolic"
                        text: qsTr("Keep on Shelf", "keep files on the notch's shelf")
                        onDropped: urls => {
                            const kept = Dock.shelf.map(url => url.toString())
                            Dock.shelf = Dock.shelf.concat(urls.filter(url => !kept.includes(url.toString())))
                            notch.page = 1
                            notch.mode = "open"
                            closeTimer.interval = 1600
                            closeTimer.restart()
                        }
                    }
                    Target {
                        id: phoneTarget
                        iconName: "kdeconnect-symbolic"
                        text: qsTr("Send to Phone", "send files with KDE Connect")
                        onDropped: urls => {
                            Dock.shareToPhone(urls)
                            notch.mode = "idle"
                        }
                    }
                }
            }
        }
    }
}
