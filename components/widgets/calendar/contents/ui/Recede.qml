// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// Like a Mac's desktop widgets: while an app is in use they fade back, without colour, so they
// don't show through see-through (Liquid Clear) windows as bright shapes; a click on the desktop
// brings them back. A full-screen app has its Space to itself, so they don't show there at all.
// The widget binds its opacity to `shown` and, while `muted` is above 0, draws through a layer
// with the colour taken out by `muted`. (Each widget has its own copy, like Card.qml.)

import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager

Item {
    id: recede
    visible: false

    // An app window has the focus on this Space.
    property bool appInFront: false
    // A full-screen window is on this Space (full screen gives a window a Space of its own).
    property bool fullScreenHere: false

    // 0: full colour; 1: faded back, without colour.
    property real muted: appInFront ? 1 : 0
    Behavior on muted {
        NumberAnimation { duration: Kirigami.Units.longDuration * 2; easing.type: Easing.InOutQuad }
    }
    property real shown: fullScreenHere ? 0 : 1 - 0.6 * muted
    Behavior on shown {
        NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.InOutQuad }
    }

    function check() {
        let active = false
        let full = false
        for (let i = 0; i < rows.count; ++i) {
            const row = rows.objectAt(i)
            if (row && !row.minimized) {
                active = active || row.active
                full = full || row.fullScreen
            }
        }
        fullScreenHere = full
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
        onTriggered: recede.appInFront = false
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
        onObjectAdded: Qt.callLater(recede.check)
        onObjectRemoved: Qt.callLater(recede.check)
        delegate: QtObject {
            required property var model
            readonly property bool active: model.IsActive === true
            readonly property bool fullScreen: model.IsFullScreen === true
            readonly property bool minimized: model.IsMinimized === true
            onActiveChanged: Qt.callLater(recede.check)
            onFullScreenChanged: Qt.callLater(recede.check)
            onMinimizedChanged: Qt.callLater(recede.check)
        }
    }
}
