// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Airly Camera: the camera's picture large, as in a mirror, and a red shutter button under it.
// Effects (the button at the right) opens a grid of live previews, nine to a page with Normal in
// the middle, like Photo Booth's. Photo takes one picture, 4-Up four in a row put together on one
// sheet, Video records (effects are for photos). The timer counts down from three first; the
// screen flashes white as a picture is taken. Recent photos and videos run along the bottom:
// click one to open it.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts
import QtMultimedia
import org.kde.kirigami as Kirigami
import org.airlyos.camera

QQC2.ApplicationWindow {
    id: window

    property int effect: 0
    property string mode: "photo" // "photo", "fourUp" or "video"
    property bool timerOn: false
    property bool grid: false     // the effects grid is showing
    property int page: 0
    property int countdown: 0
    property bool busy: false     // counting down, or taking a 4-Up
    property var sheet: []        // the four pictures of a 4-Up, while it is put together
    property size shotSize: Qt.size(1280, 720) // the size of the last picture taken
    readonly property bool recording: recorder.recorderState === MediaRecorder.RecordingState
    readonly property int shownEffect: mode === "video" ? 0 : effect
    readonly property bool hasCamera: devices.videoInputs.length > 0
    property var chosenDevice: devices.defaultVideoInput

    title: qsTr("Camera")
    width: 1100
    // On small screens, short enough that the dock does not cover the shutter button.
    height: Math.max(minimumHeight, Math.min(800, Screen.height - 215))
    minimumWidth: 720
    minimumHeight: 540
    visible: true
    color: "#111113"

    function capture() {
        if (!hasCamera) {
            return
        }
        if (mode === "video") {
            toggleRecording()
            return
        }
        if (busy) {
            return
        }
        if (timerOn) {
            busy = true
            countdown = 3
            countdownTimer.start()
        } else {
            shoot()
        }
    }
    function shoot() {
        if (mode === "fourUp") {
            busy = true
            sheet = []
            fourUpTimer.shots = 0
            fourUpTimer.start()
            fourUpTimer.triggered()
        } else {
            busy = false
            snap(shownEffect === Effects.polaroid ? polaroid : single, result => Files.savePhoto(result.image))
        }
    }
    // A picture of what is on screen (the effect, the Polaroid frame), at the camera's own size.
    function snap(item, done) {
        flash.restart()
        if (Files.shutterSound.toString() !== "") {
            shutterSound.stop()
            shutterSound.play()
        }
        const scale = Math.max(1, Math.min(3, output.sourceRect.height / Math.max(1, output.contentRect.height)))
        shotSize = Qt.size(Math.round(item.width * scale), Math.round(item.height * scale))
        item.grabToImage(result => done(result), shotSize)
    }
    function toggleRecording() {
        if (recording) {
            recorder.stop()
            return
        }
        recorder.outputLocation = Files.newVideo(recorder.mediaFormat.fileFormat === MediaFormat.WebM ? "webm" : "mp4")
        recorder.record()
    }

    MediaDevices { id: devices }

    CaptureSession {
        id: session
        camera: Camera {
            id: camera
            cameraDevice: window.chosenDevice
            active: window.hasCamera && window.visibility !== Window.Minimized
        }
        videoOutput: output
        audioInput: window.mode === "video" ? microphone : null
        recorder: MediaRecorder {
            id: recorder
            onRecorderStateChanged: {
                if (recorderState === MediaRecorder.StoppedState) {
                    Files.videoSaved()
                }
            }
        }
    }
    AudioInput { id: microphone }
    MediaPlayer {
        id: shutterSound
        source: Files.shutterSound
        audioOutput: AudioOutput { volume: 0.6 }
    }
    // Videos as MP4 (H.264 and AAC) where this system can make them, otherwise as WebM.
    Component.onCompleted: {
        const codecs = recorder.mediaFormat.supportedVideoCodecs(MediaFormat.Encode)
        const format = recorder.mediaFormat
        if (codecs.indexOf(MediaFormat.VideoCodec.H264) >= 0) {
            format.fileFormat = MediaFormat.MPEG4
            format.videoCodec = MediaFormat.VideoCodec.H264
            format.audioCodec = MediaFormat.AudioCodec.AAC
        } else {
            format.fileFormat = MediaFormat.WebM
            format.videoCodec = codecs.indexOf(MediaFormat.VideoCodec.VP9) >= 0 ? MediaFormat.VideoCodec.VP9 : MediaFormat.VideoCodec.VP8
            format.audioCodec = MediaFormat.AudioCodec.Opus
        }
        recorder.mediaFormat = format
        recorder.quality = MediaRecorder.HighQuality
    }

    Shortcut { sequences: ["Space", "Return"]; onActivated: window.capture() }
    Shortcut { sequence: "E"; onActivated: if (window.mode !== "video") window.grid = !window.grid }
    Shortcut { sequence: "Escape"; onActivated: window.grid = false }
    Shortcut { sequence: "Left"; enabled: window.grid; onActivated: window.page = Math.max(0, window.page - 1) }
    Shortcut { sequence: "Right"; enabled: window.grid; onActivated: window.page = Math.min(Effects.pages.length - 1, window.page + 1) }
    Shortcut { sequence: StandardKey.Quit; onActivated: Qt.quit() }

    // The picture ///////////////////////////////////////////////////////////////////////
    Item {
        id: stage
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: strip.top
        anchors.margins: Kirigami.Units.gridUnit * 0.8
        anchors.bottomMargin: Kirigami.Units.smallSpacing

        // Rounded like a window's corners.
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: stageMask
        }
        Rectangle {
            id: stageMask
            anchors.fill: parent
            radius: Kirigami.Units.gridUnit * 0.9
            visible: false
            layer.enabled: true
        }

        Rectangle {
            anchors.fill: parent
            color: "black"
        }
        VideoOutput {
            id: output
            anchors.fill: parent
            fillMode: VideoOutput.PreserveAspectCrop
        }
        ShaderEffectSource {
            id: feed
            sourceItem: output
            hideSource: true
            live: true
            visible: false
        }
        // The square middle of the picture, for the Polaroid.
        ShaderEffectSource {
            id: squareFeed
            sourceItem: output
            hideSource: true
            live: true
            visible: false
            sourceRect: Qt.rect((output.width - output.height) / 2, 0, output.height, output.height)
        }

        // One effect, filling the stage.
        EffectView {
            id: single
            anchors.fill: parent
            source: feed
            effect: window.shownEffect
            sourceWidth: output.sourceRect.width
            sourceHeight: output.sourceRect.height
            visible: !window.grid && window.shownEffect !== Effects.polaroid
        }

        // Polaroid: the picture in an instant photo's white frame, wider at the bottom.
        Rectangle {
            id: polaroid
            readonly property real side: Math.min(stage.width * 0.78, (stage.height * 0.9) / 1.2)
            anchors.centerIn: parent
            width: side
            height: side * 1.2
            visible: !window.grid && window.shownEffect === Effects.polaroid
            color: "#f7f5ef"
            radius: 2
            EffectView {
                x: polaroid.side * 0.06
                y: polaroid.side * 0.06
                width: polaroid.side * 0.88
                height: width
                source: squareFeed
                effect: Effects.polaroid
                sourceWidth: output.sourceRect.height
                sourceHeight: output.sourceRect.height
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: polaroid.side * 0.07
                text: new Date().toLocaleDateString(Qt.locale(), "d MMMM yyyy")
                color: "#6d6a63"
                font.pixelSize: Math.round(polaroid.side * 0.045)
                font.italic: true
            }
        }
        // Behind the Polaroid, a soft table.
        Rectangle {
            anchors.fill: parent
            z: -1
            visible: polaroid.visible
            gradient: Gradient {
                GradientStop { position: 0; color: "#2a2724" }
                GradientStop { position: 1; color: "#151311" }
            }
        }

        // The effects: nine live previews to a page.
        Item {
            id: effectsGrid
            anchors.fill: parent
            visible: window.grid
            opacity: window.grid ? 1 : 0
            scale: window.grid ? 1 : 1.04
            Behavior on opacity { NumberAnimation { duration: 180 } }
            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            Grid {
                id: tiles
                anchors.fill: parent
                anchors.margins: 3
                columns: 3
                spacing: 3
                Repeater {
                    model: Effects.pages[window.page]
                    delegate: Item {
                        id: tile
                        required property int modelData
                        width: (tiles.width - 2 * tiles.spacing) / 3
                        height: (tiles.height - 2 * tiles.spacing) / 3
                        EffectView {
                            anchors.fill: parent
                            source: tile.modelData === Effects.polaroid ? squareFeed : feed
                            effect: tile.modelData
                            sourceWidth: output.sourceRect.width
                            sourceHeight: output.sourceRect.height
                        }
                        Rectangle {
                            anchors.fill: parent
                            color: "transparent"
                            border.width: window.effect === tile.modelData ? 3 : 0
                            border.color: Kirigami.Theme.highlightColor
                        }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: Kirigami.Units.smallSpacing * 1.5
                            width: label.implicitWidth + Kirigami.Units.gridUnit
                            height: label.implicitHeight + Kirigami.Units.smallSpacing * 1.5
                            radius: height / 2
                            color: Qt.rgba(0, 0, 0, 0.45)
                            Text {
                                id: label
                                anchors.centerIn: parent
                                text: Effects.names[tile.modelData]
                                color: "white"
                                font.weight: Font.DemiBold
                            }
                        }
                        TapHandler {
                            onTapped: {
                                window.effect = tile.modelData
                                window.grid = false
                            }
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                    }
                }
            }
        }

        // No camera.
        ColumnLayout {
            anchors.centerIn: parent
            visible: !window.hasCamera
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Icon {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Kirigami.Units.iconSizes.huge
                Layout.preferredHeight: Layout.preferredWidth
                source: "camera-off-symbolic"
                fallback: "camera-photo"
                isMask: true
                color: Qt.rgba(1, 1, 1, 0.5)
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: qsTr("No camera found")
                color: "white"
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.4
                font.weight: Font.DemiBold
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: qsTr("Connect a camera, and it shows here.")
                color: Qt.rgba(1, 1, 1, 0.6)
            }
        }

        // The count before a picture.
        Rectangle {
            anchors.centerIn: parent
            width: Kirigami.Units.gridUnit * 7
            height: width
            radius: width / 2
            color: Qt.rgba(0, 0, 0, 0.35)
            visible: window.countdown > 0
            Text {
                id: count
                anchors.centerIn: parent
                text: window.countdown
                color: "white"
                font.pixelSize: parent.height * 0.6
                font.weight: Font.Bold
                font.features: { "tnum": 1 }
                onTextChanged: pop.restart()
                NumberAnimation on scale { id: pop; from: 1.35; to: 1; duration: 380; easing.type: Easing.OutBack }
            }
        }

        // Recording: a red dot and the time so far.
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: Kirigami.Units.gridUnit
            visible: window.recording
            width: recRow.implicitWidth + Kirigami.Units.gridUnit * 1.4
            height: Kirigami.Units.gridUnit * 1.8
            radius: height / 2
            color: Qt.rgba(0, 0, 0, 0.5)
            Row {
                id: recRow
                anchors.centerIn: parent
                spacing: Kirigami.Units.smallSpacing * 2
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Kirigami.Units.gridUnit * 0.6
                    height: width
                    radius: width / 2
                    color: "#ff3b30"
                    SequentialAnimation on opacity {
                        running: window.recording
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.3; duration: 600 }
                        NumberAnimation { to: 1; duration: 600 }
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property int seconds: Math.floor(recorder.duration / 1000)
                    text: Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0")
                    color: "white"
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }
    }

    // Recent photos and videos ///////////////////////////////////////////////////////////
    ListView {
        id: strip
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: bar.top
        anchors.leftMargin: Kirigami.Units.gridUnit * 0.8
        anchors.rightMargin: Kirigami.Units.gridUnit * 0.8
        height: Files.recent.length > 0 ? Kirigami.Units.gridUnit * 3.6 : 0
        orientation: ListView.Horizontal
        spacing: Kirigami.Units.smallSpacing
        clip: true
        model: Files.recent
        boundsBehavior: Flickable.StopAtBounds
        Behavior on height { NumberAnimation { duration: 200 } }
        add: Transition {
            NumberAnimation { property: "scale"; from: 0.4; to: 1; duration: 320; easing.type: Easing.OutBack }
        }
        delegate: Item {
            id: shot
            required property url modelData
            readonly property bool video: Files.isVideo(modelData)
            width: height * 4 / 3
            height: ListView.view.height - Kirigami.Units.smallSpacing
            y: Kirigami.Units.smallSpacing / 2
            Kirigami.ShadowedRectangle {
                anchors.fill: parent
                radius: Kirigami.Units.cornerRadius
                color: "#222"
            }
            Kirigami.ShadowedImage {
                anchors.fill: parent
                visible: !shot.video
                source: shot.video ? "" : shot.modelData
                sourceSize: Qt.size(width * 2, height * 2)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                radius: Kirigami.Units.cornerRadius
            }
            Kirigami.Icon {
                anchors.centerIn: parent
                width: parent.height * 0.45
                height: width
                visible: shot.video
                source: "media-playback-start-symbolic"
                isMask: true
                color: "white"
            }
            TapHandler {
                acceptedButtons: Qt.LeftButton
                onTapped: Qt.openUrlExternally(shot.modelData)
            }
            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: shotMenu.popup()
            }
            QQC2.Menu {
                id: shotMenu
                QQC2.MenuItem {
                    text: qsTr("Open")
                    icon.name: "document-open"
                    onTriggered: Qt.openUrlExternally(shot.modelData)
                }
                QQC2.MenuItem {
                    text: qsTr("Show in Files")
                    icon.name: "folder-open"
                    onTriggered: Files.showInFolder(shot.modelData)
                }
                QQC2.MenuSeparator {}
                QQC2.MenuItem {
                    text: qsTr("Move to Trash")
                    icon.name: "user-trash"
                    onTriggered: Files.moveToTrash(shot.modelData)
                }
            }
        }
    }

    // The controls ///////////////////////////////////////////////////////////////////////
    Item {
        id: bar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Kirigami.Units.gridUnit * 5.2

        // A capsule button on the dark bar.
        component BarButton: QQC2.AbstractButton {
            id: barButton
            property bool on: false
            implicitWidth: Math.max(implicitHeight, row.implicitWidth + Kirigami.Units.gridUnit * 1.2)
            implicitHeight: Kirigami.Units.gridUnit * 2
            hoverEnabled: true
            background: Rectangle {
                radius: height / 2
                color: barButton.on ? Qt.rgba(1, 1, 1, 0.92) : Qt.rgba(1, 1, 1, barButton.pressed ? 0.22 : barButton.hovered ? 0.16 : 0.1)
                Behavior on color { ColorAnimation { duration: 140 } }
            }
            contentItem: Item {
                Row {
                    id: row
                    anchors.centerIn: parent
                    spacing: Kirigami.Units.smallSpacing
                    Kirigami.Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Kirigami.Units.iconSizes.small
                        height: width
                        visible: barButton.icon.name !== ""
                        source: barButton.icon.name
                        isMask: true
                        color: barButton.on ? "black" : "white"
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: barButton.text !== ""
                        text: barButton.text
                        color: barButton.on ? "black" : "white"
                        font.weight: Font.DemiBold
                    }
                }
            }
            opacity: enabled ? 1 : 0.4
        }

        // Photo, 4-Up, Video.
        Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: Kirigami.Units.gridUnit
            anchors.verticalCenter: parent.verticalCenter
            width: modes.implicitWidth + 6
            height: Kirigami.Units.gridUnit * 2 + 6
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.08)
            Row {
                id: modes
                anchors.centerIn: parent
                spacing: 2
                Repeater {
                    model: [
                        { mode: "photo", icon: "camera-photo-symbolic", text: qsTr("Photo") },
                        { mode: "fourUp", icon: "view-grid-symbolic", text: qsTr("4-Up") },
                        { mode: "video", icon: "camera-video-symbolic", text: qsTr("Video") }
                    ]
                    delegate: BarButton {
                        required property var modelData
                        icon.name: modelData.icon
                        text: modelData.text
                        on: window.mode === modelData.mode
                        enabled: !window.recording && !window.busy
                        onClicked: {
                            window.mode = modelData.mode
                            if (window.mode === "video") {
                                window.grid = false
                            }
                        }
                    }
                }
            }
        }

        // The shutter: white ring, red middle; a red square while recording.
        QQC2.AbstractButton {
            id: shutter
            anchors.centerIn: parent
            width: Kirigami.Units.gridUnit * 3.6
            height: width
            enabled: window.hasCamera
            Accessible.name: window.mode === "video" ? (window.recording ? qsTr("Stop Recording") : qsTr("Record")) : qsTr("Take Photo")
            onClicked: window.capture()
            background: Rectangle {
                radius: width / 2
                color: "transparent"
                border.width: Math.round(shutter.width * 0.07)
                border.color: "white"
                Rectangle {
                    anchors.centerIn: parent
                    width: window.recording ? parent.width * 0.42 : parent.width * 0.78
                    height: width
                    radius: window.recording ? width * 0.18 : width / 2
                    color: "#ff3b30"
                    scale: shutter.pressed ? 0.88 : 1
                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Behavior on radius { NumberAnimation { duration: 200 } }
                    Behavior on scale { NumberAnimation { duration: 110 } }
                }
            }
        }

        RowLayout {
            anchors.right: parent.right
            anchors.rightMargin: Kirigami.Units.gridUnit
            anchors.verticalCenter: parent.verticalCenter
            spacing: Kirigami.Units.smallSpacing * 2

            // Which camera, when there is more than one.
            BarButton {
                visible: devices.videoInputs.length > 1
                icon.name: "camera-web-symbolic"
                onClicked: cameraMenu.popup()
                QQC2.Menu {
                    id: cameraMenu
                    Repeater {
                        model: devices.videoInputs
                        delegate: QQC2.MenuItem {
                            required property var modelData
                            text: modelData.description
                            checkable: true
                            checked: window.chosenDevice.description === modelData.description
                            onTriggered: window.chosenDevice = modelData
                        }
                    }
                }
            }
            BarButton {
                icon.name: "chronometer-symbolic"
                text: qsTr("3s")
                on: window.timerOn
                enabled: window.mode !== "video"
                onClicked: window.timerOn = !window.timerOn
                QQC2.ToolTip.text: qsTr("Count down from three before taking the picture")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
            BarButton {
                icon.name: "color-management-symbolic"
                text: window.effect === 0 || window.mode === "video" ? qsTr("Effects") : Effects.names[window.effect]
                on: window.grid
                enabled: window.mode !== "video" && window.hasCamera
                onClicked: window.grid = !window.grid
            }
        }

        // The pages of effects, under the grid.
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Kirigami.Units.smallSpacing * 1.5
            spacing: Kirigami.Units.smallSpacing * 2
            visible: window.grid
            Repeater {
                model: Effects.pages.length
                delegate: Rectangle {
                    required property int index
                    width: 7
                    height: 7
                    radius: 3.5
                    color: window.page === index ? "white" : Qt.rgba(1, 1, 1, 0.3)
                    TapHandler {
                        margin: 6
                        onTapped: window.page = parent.index
                    }
                }
            }
        }
    }

    // Swiping or scrolling through the pages of effects.
    WheelHandler {
        target: null
        enabled: window.grid
        onWheel: event => {
            const step = (event.angleDelta.x || event.angleDelta.y) < 0 ? 1 : -1
            window.page = Math.max(0, Math.min(Effects.pages.length - 1, window.page + step))
        }
    }

    // The flash: the whole window turns white for a moment, lighting the face.
    Rectangle {
        id: flashLight
        anchors.fill: parent
        color: "white"
        opacity: 0
        SequentialAnimation {
            id: flash
            NumberAnimation { target: flashLight; property: "opacity"; to: 1; duration: 60 }
            PauseAnimation { duration: 90 }
            NumberAnimation { target: flashLight; property: "opacity"; to: 0; duration: 380; easing.type: Easing.OutQuad }
        }
    }

    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            window.countdown -= 1
            if (window.countdown <= 0) {
                stop()
                window.shoot()
            }
        }
    }

    // 4-Up: four pictures a second apart, then one sheet of all four.
    Timer {
        id: fourUpTimer
        property int shots: 0
        interval: 1100
        repeat: true
        onTriggered: {
            if (shots >= 4) {
                return
            }
            shots += 1
            window.snap(window.shownEffect === Effects.polaroid ? polaroid : single, result => {
                window.sheet = window.sheet.concat([result])
                if (window.sheet.length === 4) {
                    fourUpTimer.stop()
                    Qt.callLater(window.saveSheet)
                }
            })
        }
    }
    function saveSheet() {
        sheetView.grabToImage(result => {
            Files.savePhoto(result.image)
            window.sheet = []
            window.busy = false
        })
    }
    // The 4-Up sheet: out of sight, drawn only to be grabbed.
    Rectangle {
        id: sheetView
        x: -width - 100
        width: sheetGrid.width
        height: sheetGrid.height
        color: "#f7f5ef"
        Grid {
            id: sheetGrid
            columns: 2
            spacing: Math.round(window.shotSize.width * 0.012)
            padding: spacing
            Repeater {
                model: window.sheet
                delegate: Image {
                    required property var modelData
                    width: window.shotSize.width
                    height: window.shotSize.height
                    source: modelData.url
                }
            }
        }
    }
}
