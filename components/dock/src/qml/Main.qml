// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// The Vanguard dock: a glass bar on the bottom, left or right edge of the screen with Launchpad,
// pinned and open apps, and the trash. Icons magnify under the pointer.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.taskmanager as TaskManager
import org.vanguard.dock

Window {
    id: root

    readonly property string edge: Dock.position
    readonly property bool vertical: edge !== "bottom"
    readonly property int base: Dock.iconSize
    readonly property int peak: Dock.magnification ? Dock.magnifiedSize : base
    // Icon artwork has its own margin (about a tenth of its size), so the glass hugs the icons
    // and they sit close together, like a Mac's dock: about 10 px apart at the standard size.
    readonly property int pad: Math.round(base * 0.07)        // glass around the icons
    readonly property int spacing: Math.round(base * 0.03)    // between icons
    readonly property int dotRoom: Math.round(base * 0.11)    // room for the open-app dot
    readonly property int separatorRoom: 1 + Math.round(base * 0.24) // around the divider
    readonly property int gap: 6                              // dock to screen edge
    readonly property int thickness: base + dotRoom + 2 * pad // the bar, across the edge
    readonly property int labelRoom: 46                       // for the name bubble
    readonly property int windowThickness: gap + thickness + (peak - base) + labelRoom

    // Magnification: where the pointer is along the dock, in the dock's resting layout.
    property real pointer: -1
    readonly property real reach: 2.6 * (base + spacing)
    property Item hoveredItem: null
    property bool menuOpen: taskMenu.visible
    readonly property bool shown: !Dock.autoHide || hover.hovered || menuOpen

    function sizeAt(restCentre) {
        if (pointer < 0 || peak === base) {
            return base
        }
        const d = Math.abs(pointer - restCentre)
        if (d >= reach) {
            return base
        }
        const f = Math.cos(d / reach * Math.PI / 2)
        return base + (peak - base) * f * f
    }

    color: "transparent"
    width: vertical ? windowThickness : Screen.width
    height: vertical ? Screen.height : windowThickness

    LayerShell.Window.scope: "dock"
    LayerShell.Window.layer: LayerShell.Window.LayerTop
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
    LayerShell.Window.anchors: edge === "bottom" ? LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
                             : edge === "left" ? LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
                             : LayerShell.Window.AnchorRight | LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
    LayerShell.Window.exclusionZone: Dock.autoHide ? 0 : gap + thickness

    // Layer-shell settings must be in place before the window first appears.
    Component.onCompleted: visible = true

    TaskManager.VirtualDesktopInfo { id: desktops }
    TaskManager.ActivityInfo { id: activities }

    TaskManager.TasksModel {
        id: tasks
        groupMode: TaskManager.TasksModel.GroupApplications
        groupInline: false
        sortMode: TaskManager.TasksModel.SortManual
        separateLaunchers: false
        launchInPlace: true
        hideActivatedLaunchers: true
        filterByVirtualDesktop: true
        virtualDesktop: desktops.currentDesktop
        filterByActivity: true
        activity: activities.currentActivity
        launcherList: Dock.launchers
        onLauncherListChanged: Dock.launchers = launcherList
    }

    // ---------------------------------------------------------------------------------------------

    Item {
        id: bar

        // Length along the edge follows the icons (which grow), thickness is fixed.
        readonly property real length: strip.implicitLength + 2 * root.pad
        readonly property real restLength: strip.restLength + 2 * root.pad
        readonly property real radius: Math.min(root.thickness * 0.42, 26)

        width: root.vertical ? root.thickness : length
        height: root.vertical ? length : root.thickness
        x: root.edge === "bottom" ? Math.round((root.width - width) / 2)
           : root.edge === "left" ? (root.shown ? root.gap : -width - 2) : root.width - width - (root.shown ? root.gap : -width - 2)
        y: root.edge === "bottom" ? root.height - height - (root.shown ? root.gap : -height - 2) : Math.round((root.height - height) / 2)

        Behavior on x { enabled: root.vertical; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on y { enabled: !root.vertical; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        // The tint over the glass and its fine edge; Vanguard Glass draws blur and rim behind it.
        Rectangle {
            anchors.fill: parent
            radius: bar.radius
            color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.20)
            border.width: 1
            border.color: Qt.alpha(Kirigami.Theme.textColor, 0.14)
        }

        Item {
            id: strip
            // Resting layout: every icon at base size. Used for the magnification maths.
            readonly property int count: icons.count + 2
            // Gaps: one after every icon but the last, plus the one around the separator.
            readonly property real restLength: count * root.base + count * root.spacing + separator.restSpan
            readonly property real implicitLength: root.vertical ? layout.height : layout.width

            x: root.vertical ? (root.edge === "left" ? root.pad : bar.width - width - root.pad) : root.pad
            y: root.vertical ? root.pad : bar.height - height - root.pad
            width: root.vertical ? root.base + root.dotRoom : layout.width
            height: root.vertical ? layout.height : root.base + root.dotRoom

            Grid {
                id: layout
                // One row (or one column): Launchpad, the apps, a separator and the trash.
                columns: root.vertical ? 1 : icons.count + 3
                spacing: root.spacing
                // Icons grow away from the screen edge.
                verticalItemAlignment: Grid.AlignBottom
                horizontalItemAlignment: root.edge === "right" ? Grid.AlignRight : Grid.AlignLeft
                x: root.edge === "right" ? strip.width - width : 0
                y: root.vertical ? 0 : strip.height - height

                DockItem {
                    id: launchpadIcon
                    edge: root.edge
                    dotRoom: root.dotRoom
                    size: root.sizeAt(root.base / 2)
                    source: "vanguard-launchpad"
                    label: qsTr("Launchpad")
                    onActivated: launchpad.toggle()
                    onHoveredChanged: if (hovered) root.hoveredItem = launchpadIcon
                }

                Repeater {
                    id: icons
                    model: tasks

                    DockItem {
                        id: task
                        required property int index
                        required property var model

                        edge: root.edge
                        dotRoom: root.dotRoom
                        size: root.sizeAt((index + 1) * (root.base + root.spacing) + root.base / 2)
                        source: model.decoration
                        label: model.AppName || model.display || ""
                        running: model.IsWindow === true && model.IsStartup !== true
                        launching: model.IsStartup === true
                        attention: model.IsDemandingAttention === true

                        onActivated: {
                            if (model.IsLauncher || model.IsStartup) {
                                tasks.requestNewInstance(tasks.makeModelIndex(index))
                            } else if (model.IsGroupParent) {
                                // Like a Mac: clicking an app brings all its windows forward.
                                for (let i = model.ChildCount - 1; i >= 0; --i) {
                                    tasks.requestActivate(tasks.makeModelIndex(index, i))
                                }
                            } else {
                                tasks.requestActivate(tasks.makeModelIndex(index))
                            }
                        }
                        onNewInstanceRequested: tasks.requestNewInstance(tasks.makeModelIndex(index))
                        onMenuRequested: taskMenu.openFor(task, index, model)
                        onHoveredChanged: if (hovered) root.hoveredItem = task

                        // Lets KWin animate minimising into this icon.
                        function publishGeometry() {
                            const p = mapToGlobal(0, 0)
                            tasks.requestPublishDelegateGeometry(tasks.makeModelIndex(index), Qt.rect(p.x, p.y, width, height), task)
                        }
                        onXChanged: Qt.callLater(publishGeometry)
                        onYChanged: Qt.callLater(publishGeometry)
                    }
                }

                // Separator between apps and the trash.
                Item {
                    id: separator
                    readonly property int restSpan: root.vertical ? height : width
                    width: root.vertical ? root.base : root.separatorRoom
                    height: root.vertical ? root.separatorRoom : root.base + root.dotRoom
                    Rectangle {
                        anchors.centerIn: parent
                        width: root.vertical ? root.base * 0.7 : 1
                        height: root.vertical ? 1 : root.base * 0.7
                        color: Kirigami.Theme.textColor
                        opacity: 0.22
                    }
                }

                DockItem {
                    id: trash
                    edge: root.edge
                    dotRoom: root.dotRoom
                    size: root.sizeAt(strip.restLength - root.base / 2)
                    source: "user-trash"
                    label: qsTr("Trash")
                    onActivated: Qt.openUrlExternally("trash:/")
                    onHoveredChanged: if (hovered) root.hoveredItem = trash
                }
            }
        }

        HoverHandler {
            id: hover
            onPointChanged: {
                if (!hovered) {
                    root.pointer = -1
                    return
                }
                // Map the pointer into the resting layout, centred like the bar is.
                const along = root.vertical ? point.position.y : point.position.x
                const offset = (along - bar.length / 2) * (bar.restLength / Math.max(bar.length, 1))
                root.pointer = strip.restLength / 2 + offset
            }
            onHoveredChanged: if (!hovered) { root.pointer = -1; root.hoveredItem = null }
        }
    }

    // The app's name above (or beside) the icon under the pointer.
    Rectangle {
        id: bubble
        readonly property Item target: root.hoveredItem
        visible: target !== null && !root.menuOpen && root.shown
        width: name.implicitWidth + 24
        height: name.implicitHeight + 10
        radius: height / 2
        color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.86)
        border.width: 1
        border.color: Qt.alpha(Kirigami.Theme.textColor, 0.14)
        x: {
            if (!target) return 0
            const p = target.mapToItem(root.contentItem, 0, 0)
            if (root.edge === "bottom") return Math.round(p.x + target.width / 2 - width / 2)
            return root.edge === "left" ? bar.x + bar.width + 10 : bar.x - width - 10
        }
        y: {
            if (!target) return 0
            const p = target.mapToItem(root.contentItem, 0, 0)
            if (root.edge === "bottom") return Math.round(p.y - height - 10)
            return Math.round(p.y + target.height / 2 - height / 2)
        }
        Text {
            id: name
            anchors.centerIn: parent
            text: bubble.target ? bubble.target.label : ""
            color: Kirigami.Theme.textColor
            font: Kirigami.Theme.defaultFont
        }
    }

    // Right-click menu for an app.
    QQC2.Menu {
        id: taskMenu
        popupType: QQC2.Popup.Window
        property int row: -1
        property var task: ({})
        readonly property string launcherUrl: task.LauncherUrlWithoutIcon ? task.LauncherUrlWithoutIcon.toString() : ""
        readonly property bool pinned: launcherUrl !== "" && tasks.launcherPosition(launcherUrl) !== -1

        function openFor(item, row, task) {
            taskMenu.row = row
            taskMenu.task = task
            popup(item, root.edge === "bottom" ? 0 : item.width, root.edge === "bottom" ? -implicitHeight - 8 : 0)
        }

        QQC2.MenuItem {
            text: qsTr("New Window")
            icon.name: "window-new"
            visible: taskMenu.task.CanLaunchNewInstance !== false
            onTriggered: tasks.requestNewInstance(tasks.makeModelIndex(taskMenu.row))
        }
        QQC2.MenuItem {
            text: qsTr("Keep in Dock")
            checkable: true
            checked: taskMenu.pinned
            enabled: taskMenu.launcherUrl !== ""
            onTriggered: taskMenu.pinned ? tasks.requestRemoveLauncher(taskMenu.launcherUrl)
                                         : tasks.requestAddLauncher(taskMenu.launcherUrl)
        }
        QQC2.MenuSeparator { visible: taskMenu.task.IsWindow === true }
        QQC2.MenuItem {
            text: qsTr("Quit")
            icon.name: "application-exit"
            visible: taskMenu.task.IsWindow === true
            onTriggered: tasks.requestClose(tasks.makeModelIndex(taskMenu.row))
        }
    }

    Launchpad { id: launchpad }
    Connections {
        target: Dock
        function onLaunchpadRequested() { launchpad.toggle() }
    }

    // ---------------------------------------------------------------------------------------------
    // Glass and input regions follow the bar.

    function syncRegions() {
        const r = Qt.rect(bar.x, bar.y, bar.width, bar.height)
        Dock.setGlassRegion(root, root.shown ? r : Qt.rect(0, 0, 0, 0), bar.radius)
        let input = r
        if (!root.shown) {
            // A thin strip along the edge reveals the hidden dock.
            input = root.edge === "bottom" ? Qt.rect(bar.x, root.height - 3, bar.width, 3)
                  : root.edge === "left" ? Qt.rect(0, bar.y, 3, bar.height) : Qt.rect(root.width - 3, bar.y, 3, bar.height)
        } else if (hover.hovered) {
            // While magnified, the grown icons stick out of the bar.
            const grow = root.peak - root.base + root.labelRoom
            input = root.edge === "bottom" ? Qt.rect(r.x, r.y - grow, r.width, r.height + grow)
                  : root.edge === "left" ? Qt.rect(r.x, r.y, r.width + grow, r.height) : Qt.rect(r.x - grow, r.y, r.width + grow, r.height)
        }
        Dock.setInputRegion(root, input)
    }
    Connections {
        target: bar
        function onXChanged() { Qt.callLater(root.syncRegions) }
        function onYChanged() { Qt.callLater(root.syncRegions) }
        function onWidthChanged() { Qt.callLater(root.syncRegions) }
        function onHeightChanged() { Qt.callLater(root.syncRegions) }
    }
    onShownChanged: Qt.callLater(syncRegions)
    onWidthChanged: Qt.callLater(syncRegions)
    onHeightChanged: Qt.callLater(syncRegions)
    Connections {
        target: hover
        function onHoveredChanged() { Qt.callLater(root.syncRegions) }
    }
}
