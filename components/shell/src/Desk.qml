// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// What the desktop widgets and the menu bar all need to know, worked out once for all of them:
// whether an app is in use or fills the screen on this Space, and the desktop picture's tone.

pragma Singleton

import QtQuick
import org.kde.taskmanager as TaskManager
import org.airlyos.shell

Item {
    id: desk

    /// An app window has the focus on this Space.
    property bool appInFront: false
    /// A full-screen window is on this Space (full screen gives a window a Space of its own).
    property bool fullScreenHere: false
    /// Such a window also covers the menu bar: it is kept below while the bar shows over it. With
    /// several screens it may be on another one, so then nothing counts as covered.
    property bool menuBarCovered: false
    readonly property WallpaperTone tone: WallpaperTone {}

    function check() {
        let active = false
        let full = false
        let covering = false
        for (let i = 0; i < rows.count; ++i) {
            const row = rows.objectAt(i)
            if (row && !row.minimized) {
                active = active || row.active
                full = full || row.fullScreen
                covering = covering || (row.fullScreen && !row.keptBelow)
            }
        }
        fullScreenHere = full
        menuBarCovered = covering && Qt.application.screens.length === 1
        if (active) {
            comeBack.stop()
            appInFront = true
        } else if (appInFront && !comeBack.running) {
            comeBack.start()
        }
    }
    // Moving from one app to another leaves none in front for a moment, and so does a menu of
    // the menu bar's: come back only once the desktop really is in front.
    Timer {
        id: comeBack
        interval: 350
        onTriggered: desk.appInFront = false
    }

    TaskManager.TasksModel {
        id: tasks
        filterByVirtualDesktop: true
        filterByActivity: true
        groupMode: TaskManager.TasksModel.GroupDisabled
    }
    Instantiator {
        id: rows
        model: tasks
        onObjectAdded: Qt.callLater(desk.check)
        onObjectRemoved: Qt.callLater(desk.check)
        delegate: QtObject {
            required property var model
            readonly property bool active: model.IsActive === true
            readonly property bool fullScreen: model.IsFullScreen === true
            readonly property bool minimized: model.IsMinimized === true
            readonly property bool keptBelow: model.IsKeepBelow === true
            onActiveChanged: Qt.callLater(desk.check)
            onFullScreenChanged: Qt.callLater(desk.check)
            onMinimizedChanged: Qt.callLater(desk.check)
            onKeptBelowChanged: Qt.callLater(desk.check)
        }
    }
}
