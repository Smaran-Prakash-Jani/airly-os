// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Airly Live: the Airly wallpapers moving, as seamless loops (branding/live.py). The first frame
// shows at once, as a picture, and the video fades in over it when it starts. It stands still
// while windows cover the desktop (optional), when motion is reduced, and while its window is
// hidden. Used by the lock screen too (kscreenlockerrc), so the lock screen moves.

import QtQuick
import QtMultimedia
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid

WallpaperItem {
    id: root

    readonly property string folder: "file:///usr/share/airly/live/"
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    // Tide has a night version that follows dark mode.
    readonly property string scene: {
        const chosen = root.configuration.Scene || "Tide"
        return chosen === "Tide" && dark ? "TideDark" : chosen
    }
    readonly property bool reducedMotion: Kirigami.Units.longDuration <= 1
    readonly property bool covered: root.configuration.PauseWhenCovered && watcher.item !== null && watcher.item.covered
    readonly property bool moving: !reducedMotion && !covered && Window.window !== null && Window.window.visibility !== Window.Hidden
    // The scene's picture couldn't be read: show the Tide wallpaper instead.
    property bool missing: false
    onSceneChanged: missing = false

    accentColor: dark ? "#3d5bd9" : "#2f6fe0"

    Image {
        id: still
        anchors.fill: parent
        source: root.missing ? "file:///usr/share/wallpapers/AirlyTide/contents/" + (root.dark ? "images_dark" : "images") + "/1920x1080.jpg" : root.folder + root.scene + ".jpg"
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        // Never a black screen: a missing scene shows the Tide picture.
        onStatusChanged: if (status === Image.Error && !root.missing) root.missing = true
    }

    Video {
        id: video
        anchors.fill: parent
        source: root.folder + root.scene + ".webm"
        fillMode: VideoOutput.PreserveAspectCrop
        loops: MediaPlayer.Infinite
        muted: true
        // Shown once it has a frame; when paused it keeps its frame instead of jumping back.
        opacity: !root.missing && playbackState !== MediaPlayer.StoppedState && position > 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 600 } }
        onSourceChanged: if (root.moving) play()
        Component.onCompleted: if (root.moving) play()
    }
    onMovingChanged: moving ? video.play() : video.pause()

    // Whether a maximised or full-screen window covers this screen (the desktop only: the lock
    // screen turns PauseWhenCovered off in kscreenlockerrc, as nothing covers it there).
    Loader {
        id: watcher
        active: root.configuration.PauseWhenCovered
        source: "Watcher.qml"
    }
}
