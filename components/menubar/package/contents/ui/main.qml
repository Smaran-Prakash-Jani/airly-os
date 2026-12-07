// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// Left side of the Vanguard menu bar: the Vanguard menu (about, settings, store, force quit,
// sleep, restart, shut down, lock, log out) and the bold name of the app in front, which opens
// that app's own menu (hide, full screen, quit).

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.coreaddons as KCoreAddons
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.plasmoid
import org.kde.plasma.private.clipboard as Clipboard
import org.kde.plasma.private.sessions as Sessions
import org.kde.taskmanager as TaskManager

PlasmoidItem {
    id: root

    // The app in front: its name and its row in `tasks`, or "" and -1 when none is.
    // Read from the rows themselves, never by handing an index back to the model: TasksModel's
    // active index can be stale while the shell starts, and reading through it crashes.
    property string frontApp: ""
    property int frontRow: -1
    property bool frontFullScreen: false

    preferredRepresentation: compactRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    function run(command) {
        executable.connectSource(command)
    }

    P5Support.DataSource {
        id: executable
        engine: "executable"
        onNewData: sourceName => disconnectSource(sourceName)
    }
    Sessions.SessionManagement { id: session }
    // Clipboard history (Meta+V) runs inside the shell for as long as something uses it. Its own
    // widget stays out of the menu bar, like on a Mac, so this always-present widget keeps it on.
    Clipboard.KlipperInterface { id: clipboardHistory }
    KCoreAddons.KUser { id: user }

    TaskManager.TasksModel {
        id: tasks
        filterByVirtualDesktop: true
        filterByActivity: true
        groupMode: TaskManager.TasksModel.GroupDisabled
    }

    Instantiator {
        model: tasks
        delegate: QtObject {
            required property int index
            required property var model
            readonly property bool active: model.IsActive === true
            readonly property string name: model.AppName || ""
            readonly property bool fullScreen: model.IsFullScreen === true

            function claim() {
                if (active) {
                    root.frontRow = index
                    root.frontApp = name
                    root.frontFullScreen = fullScreen
                } else if (root.frontRow === index) {
                    root.frontRow = -1
                    root.frontApp = ""
                    root.frontFullScreen = false
                }
            }
            onActiveChanged: claim()
            onIndexChanged: if (active) claim()
            onNameChanged: if (active) claim()
            onFullScreenChanged: if (active) claim()
            Component.onCompleted: if (active) claim()
            Component.onDestruction: if (root.frontRow === index) { root.frontRow = -1; root.frontApp = "" }
        }
    }

    compactRepresentation: RowLayout {
        spacing: 0

        // The Vanguard logo, which opens the Vanguard menu.
        PlasmaComponents.ToolButton {
            id: logo
            Layout.fillHeight: true
            icon.name: "vanguard-os-symbolic"
            display: PlasmaComponents.AbstractButton.IconOnly
            checkable: true
            checked: root.expanded
            onClicked: root.expanded = !root.expanded
            PlasmaComponents.ToolTip.text: i18nc("@info:tooltip", "Vanguard menu")
        }

        // The front app's name, bold like on a Mac; opens a small menu for that app.
        PlasmaComponents.ToolButton {
            id: appName
            Layout.fillHeight: true
            visible: text !== ""
            text: root.frontApp || i18nc("@label shown when no app is in front", "Desktop")
            font.weight: Font.Bold
            onClicked: appMenu.open(0, height)
        }
    }

    PlasmaExtras.Menu {
        id: appMenu
        visualParent: root.compactRepresentationItem
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu %1 is an app name", "Hide %1", root.frontApp)
            enabled: root.frontRow >= 0
            onClicked: tasks.requestToggleMinimized(tasks.makeModelIndex(root.frontRow))
        }
        PlasmaExtras.MenuItem {
            text: root.frontFullScreen ? i18nc("@action:inmenu", "Exit Full Screen") : i18nc("@action:inmenu", "Enter Full Screen")
            icon: root.frontFullScreen ? "view-restore" : "view-fullscreen"
            enabled: root.frontRow >= 0
            // The same as Ctrl+Meta+F and the green button (KWin script vanguard-fullscreen).
            onClicked: root.run("busctl --user call org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component invokeShortcut s 'Vanguard Full Screen'")
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu %1 is an app name", "Quit %1", root.frontApp)
            icon: "application-exit"
            enabled: root.frontRow >= 0
            // The same as Alt+Q (KWin script vanguard-quit): every window of the app closes.
            onClicked: root.run("busctl --user call org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component invokeShortcut s 'Vanguard Quit App'")
        }
    }

    // One row of the Vanguard menu: a label and, optionally, its shortcut. Text only, like a Mac
    // menu; `icon.name` is kept for screen readers and the accessibility tree.
    component MenuRow: PlasmaComponents.ItemDelegate {
        id: row
        property string shortcut
        Layout.fillWidth: true
        leftPadding: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
        rightPadding: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
        topPadding: Kirigami.Units.smallSpacing + 1
        bottomPadding: Kirigami.Units.smallSpacing + 1
        contentItem: RowLayout {
            spacing: Kirigami.Units.gridUnit
            PlasmaComponents.Label {
                text: row.text
                color: row.highlighted || row.hovered ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                Layout.fillWidth: true
            }
            PlasmaComponents.Label {
                text: row.shortcut
                visible: text !== ""
                color: row.highlighted || row.hovered ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                opacity: 0.55
            }
        }
        onClicked: root.expanded = false
    }
    component Divider: Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        Layout.topMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        implicitHeight: 1
        color: Kirigami.Theme.textColor
        opacity: 0.14
    }

    fullRepresentation: ColumnLayout {
        spacing: 0
        Layout.preferredWidth: Kirigami.Units.gridUnit * 15
        Layout.minimumWidth: Kirigami.Units.gridUnit * 13

        MenuRow {
            text: i18nc("@action:inmenu", "About This Computer")
            icon.name: "computer"
            onClicked: root.run("kinfocenter")
        }
        Divider {}
        MenuRow {
            text: i18nc("@action:inmenu", "System Settings…")
            icon.name: "settings-configure"
            onClicked: root.run("systemsettings")
        }
        MenuRow {
            text: i18nc("@action:inmenu", "App Store…")
            icon.name: "plasmadiscover"
            onClicked: root.run("plasma-discover")
        }
        Divider {}
        MenuRow {
            text: i18nc("@action:inmenu", "Force Quit…")
            icon.name: "process-stop"
            shortcut: "Ctrl+Alt+Esc"
            // KWin turns the pointer into a target; the next window clicked is closed by force.
            onClicked: root.run("busctl --user call org.kde.KWin /KWin org.kde.KWin killWindow")
        }
        Divider {}
        MenuRow {
            text: i18nc("@action:inmenu", "Sleep")
            icon.name: "system-suspend"
            onClicked: session.suspend()
        }
        MenuRow {
            text: i18nc("@action:inmenu", "Restart…")
            icon.name: "system-reboot"
            onClicked: session.requestReboot()
        }
        MenuRow {
            text: i18nc("@action:inmenu", "Shut Down…")
            icon.name: "system-shutdown"
            onClicked: session.requestShutdown()
        }
        Divider {}
        MenuRow {
            text: i18nc("@action:inmenu", "Lock Screen")
            icon.name: "system-lock-screen"
            shortcut: "Meta+L"
            onClicked: session.lock()
        }
        MenuRow {
            text: i18nc("@action:inmenu %1 is the user's name", "Log Out %1…", user.fullName || user.loginName)
            icon.name: "system-log-out"
            onClicked: session.requestLogout()
        }
    }
}
