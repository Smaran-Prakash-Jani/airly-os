// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Whether a maximised or full-screen window covers this screen, for Airly Live to stand still.

import QtQuick
import org.kde.taskmanager as TaskManager

Item {
    readonly property bool covered: {
        windows.count; windows.revision
        for (let i = 0; i < windows.count; ++i) {
            const index = windows.index(i, 0)
            if (windows.data(index, TaskManager.AbstractTasksModel.IsMinimized) !== true
                && (windows.data(index, TaskManager.AbstractTasksModel.IsMaximized) === true
                    || windows.data(index, TaskManager.AbstractTasksModel.IsFullScreen) === true)) {
                return true
            }
        }
        return false
    }

    property TaskManager.VirtualDesktopInfo desktops: TaskManager.VirtualDesktopInfo {}
    property TaskManager.ActivityInfo activities: TaskManager.ActivityInfo {}
    property TaskManager.TasksModel windows: TaskManager.TasksModel {
        property int revision: 0
        groupMode: TaskManager.TasksModel.GroupDisabled
        filterByVirtualDesktop: true
        filterByActivity: true
        filterByScreen: true
        filterNotMinimized: true
        virtualDesktop: desktops.currentDesktop
        activity: activities.currentActivity
        screenGeometry: Screen.virtualX !== undefined ? Qt.rect(Screen.virtualX, Screen.virtualY, Screen.width, Screen.height) : Qt.rect(0, 0, 0, 0)
        onDataChanged: revision += 1
        onCountChanged: revision += 1
    }
}
