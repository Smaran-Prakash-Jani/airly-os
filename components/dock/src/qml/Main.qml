// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// The Airly dock, made to feel like a Mac's: a glass bar on the bottom, left or right edge
// with Launchpad and the kept and open apps; then up to three recently used apps; then the
// Downloads stack, minimised windows and the Trash. Icons magnify under the pointer, can be
// dragged into a new order or off the dock, and take files dropped on them. A full-screen window
// hides the dock until the pointer touches its edge.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.taskmanager as TaskManager
import org.airlyos.dock

Window {
    id: root

    readonly property string edge: Dock.position
    readonly property bool vertical: edge !== "bottom"
    // While the divider is dragged the size follows the pointer; it is saved on release.
    property int liveSize: 0
    readonly property int base: liveSize > 0 ? liveSize : Dock.iconSize
    readonly property int peak: Dock.magnification && liveSize === 0 ? Dock.magnifiedSize : base
    // Icon artwork has its own margin (about a tenth of its size), so the glass hugs the icons
    // and they sit close together, like a Mac's dock: about 10 px apart at the standard size.
    readonly property int pad: Math.round(base * 0.07)        // glass around the icons
    readonly property int spacing: Math.round(base * 0.03)    // between icons
    readonly property int dotRoom: Math.round(base * 0.11)    // room for the open-app dot
    readonly property int separatorRoom: 1 + Math.round(base * 0.24) // around a divider
    readonly property int gap: 6                              // dock to screen edge
    readonly property int thickness: base + dotRoom + 2 * pad // the bar, across the edge
    readonly property int labelRoom: 46                       // for the name bubble
    readonly property int windowThickness: gap + thickness + (peak - base) + labelRoom

    // A full-screen window is in front: the dock hides, and shows over it at the edge. A maximised
    // window in front does the same (unless that's turned off), and has the whole screen to fill.
    property bool overFullScreen: false
    property bool overMaximized: false
    readonly property bool hidesItself: Dock.autoHide || overFullScreen || (Dock.hideForMaximized && overMaximized)
    // The full-screen window in front, for the title bar that comes down with the menu bar.
    property QtObject fullScreenWindow: null

    // Magnification: where the pointer is along the dock, in the dock's resting layout. When the
    // pointer leaves, the icons shrink back from where it was.
    property real pointer: -1
    property real lastPointer: -1
    property real magnify: pointer >= 0 ? 1 : 0
    Behavior on magnify { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    readonly property real reach: 2.6 * (base + spacing)
    property Item hoveredItem: null

    // Dragging an app along or off the dock.
    property Item dragItem: null
    property int dragRow: -1
    property point dragPos
    property bool dragOff: false
    readonly property bool dragging: dragItem !== null
    property int puffs: 0 // clouds still puffing where apps were dragged off; the window stays tall
    readonly property bool tall: dragging || puffs > 0
    // Files from another app held over the dock.
    property bool dropping: false
    property Item dropTarget: null

    property bool revealed: false
    readonly property bool menuOpen: taskMenu.visible || recentMenu.visible || trashMenu.visible || stackMenu.visible
    readonly property bool shown: !hidesItself || revealed || menuOpen || dragging || dropping || stack.open

    // Sections beside the apps: recently used apps, and minimised windows in the order they went.
    property var recents: []
    property var minimized: []

    // The title without the app's name, as the window frames show it: "Home", not "Home — Dolphin".
    function documentTitle(caption) {
        const separator = caption.lastIndexOf(" \u2014 ")
        return separator > 0 ? caption.slice(0, separator) : caption
    }

    function sizeAt(restCentre) {
        const at = pointer >= 0 ? pointer : lastPointer
        if (at < 0 || peak === base || magnify === 0) {
            return base
        }
        const d = Math.abs(at - restCentre)
        if (d >= reach) {
            return base
        }
        const f = Math.cos(d / reach * Math.PI / 2)
        return base + (peak - base) * f * f * magnify
    }

    // Gives every icon and divider its place in the resting layout, for the magnification maths.
    function relayout() {
        let at = 0
        for (let i = 0; i < layout.children.length; ++i) {
            const child = layout.children[i]
            if (!child.visible || child.dockSlot === undefined) {
                continue
            }
            if (child.isDivider) {
                at += separatorRoom + spacing
            } else {
                child.restCentre = at + base / 2
                at += base + spacing
            }
        }
        strip.restLength = Math.max(0, at - spacing)
    }

    color: "transparent"
    width: vertical ? (tall ? Screen.width : windowThickness) : Screen.width
    height: vertical ? Screen.height : (tall ? Screen.height : windowThickness)

    LayerShell.Window.scope: "dock"
    LayerShell.Window.layer: overFullScreen ? LayerShell.Window.LayerOverlay : LayerShell.Window.LayerTop
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
    LayerShell.Window.anchors: edge === "bottom" ? LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
                             : edge === "left" ? LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
                             : LayerShell.Window.AnchorRight | LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
    // Room kept free for the dock, so windows don't go under it; none while it hides for
    // maximised windows, so they fill the screen and don't resize when they gain or lose focus.
    LayerShell.Window.exclusionZone: Dock.autoHide || Dock.hideForMaximized ? 0 : gap + thickness

    // Layer-shell settings must be in place before the window first appears.
    Component.onCompleted: visible = true

    // The system closes the dock when the display it is on goes away (a monitor unplugged or
    // switched off, a visit to a text console). It opens again as soon as there is a display.
    onVisibleChanged: if (!visible) comeBack.start()
    Timer {
        id: comeBack
        interval: 400
        repeat: true
        onTriggered: {
            if (!root.visible && Dock.hasDisplay()) {
                root.visible = true;
            }
            running = !root.visible;
        }
    }

    TaskManager.VirtualDesktopInfo { id: desktops }
    TaskManager.ActivityInfo { id: activities }

    // Kept and open apps, one icon per app. Like a Mac, the dock shows the apps of every Space.
    TaskManager.TasksModel {
        id: tasks
        groupMode: TaskManager.TasksModel.GroupApplications
        groupInline: false
        sortMode: TaskManager.TasksModel.SortManual
        separateLaunchers: false
        launchInPlace: true
        hideActivatedLaunchers: true
        filterByVirtualDesktop: false
        filterByActivity: true
        activity: activities.currentActivity
        // The kept apps' order is the user's and lives in airlydockrc. TasksModel also reorders
        // its launchers by itself when windows of kept apps come and go (all of them at once
        // after KWin restarts), so it is saved only when the user moves, keeps or removes an
        // app (saveLaunchers), and any other reordering is put back.
        Component.onCompleted: launcherList = Dock.launchers
        onLauncherListChanged: {
            const kept = Dock.launchers
            if (root.savingLaunchers || root.launcherRestores >= 3 || launcherList.length !== kept.length
                || launcherList.every((url, i) => url === kept[i]) || !launcherList.every(url => kept.includes(url))) {
                return
            }
            root.launcherRestores += 1
            restoreReset.restart()
            Qt.callLater(() => tasks.launcherList = Dock.launchers)
        }
    }
    // Followed when the order changes elsewhere (another dock, or the file itself).
    Connections {
        target: Dock
        function onLaunchersChanged() {
            if (!root.savingLaunchers) {
                tasks.launcherList = Dock.launchers
            }
        }
    }
    property bool savingLaunchers: false
    property int launcherRestores: 0 // a guard, in case TasksModel insists on its own order
    Timer {
        id: restoreReset
        interval: 2000
        onTriggered: root.launcherRestores = 0
    }
    function saveLaunchers() {
        savingLaunchers = true
        Dock.launchers = tasks.launcherList
        savingLaunchers = false
    }

    // TasksModel can also shuffle the icons themselves without touching the list: when the
    // windows of kept apps all go and come back (KWin restarting), it puts launchers and windows
    // back in a different order. Once windows stop coming and going, the kept apps (with their
    // windows) are put back in the user's order, ahead of apps that aren't kept, like on a Mac.
    Connections {
        target: tasks
        function onRowsInserted() { reorder.restart() }
        function onRowsRemoved() { reorder.restart() }
        function onModelReset() { reorder.restart() }
        function onLauncherListChanged() { reorder.restart() }
    }
    Timer {
        id: reorder
        interval: 400
        onTriggered: root.keepLauncherOrder()
    }
    function keepLauncherOrder() {
        if (dragItem) {
            return // the user is moving one; endDrag saves the new order
        }
        let target = 0
        for (let position = 0; position < tasks.launcherCount; ++position) {
            let row = -1
            for (let r = target; r < tasks.count && row < 0; ++r) {
                const url = tasks.data(tasks.makeModelIndex(r), TaskManager.AbstractTasksModel.LauncherUrlWithoutIcon)
                if (url && tasks.launcherPosition(url) === position) {
                    row = r
                }
            }
            if (row < 0) {
                continue // not shown (yet)
            }
            if (row !== target) {
                tasks.move(row, target)
            }
            target += 1
        }
    }

    // Every window, one row each: for minimised windows, the full-screen check and where each
    // window minimises to.
    TaskManager.TasksModel {
        id: windows
        groupMode: TaskManager.TasksModel.GroupDisabled
        filterByVirtualDesktop: false
        filterByActivity: true
        activity: activities.currentActivity
    }

    Instantiator {
        id: watch
        model: windows
        delegate: QtObject {
            required property int index
            required property var model
            readonly property string winId: model.WinIdList && model.WinIdList.length > 0 ? String(model.WinIdList[0]) : ""
            readonly property bool front: model.IsActive === true && model.IsFullScreen === true && model.IsMinimized !== true
            readonly property bool frontMaximized: model.IsActive === true && model.IsMaximized === true
                                                   && model.IsFullScreen !== true && model.IsMinimized !== true
            readonly property bool isMinimized: model.IsWindow === true && model.IsMinimized === true

            onFrontChanged: Qt.callLater(root.updateFullScreen)
            onFrontMaximizedChanged: Qt.callLater(root.updateFullScreen)
            onIsMinimizedChanged: isMinimized ? root.addMinimized(this) : root.removeMinimized(winId)
            Component.onCompleted: if (isMinimized) root.addMinimized(this)
            Component.onDestruction: {
                root.removeMinimized(winId)
                Qt.callLater(root.updateFullScreen)
            }
        }
        onObjectAdded: Qt.callLater(root.publishTargets)
    }

    function updateFullScreen() {
        let full = null
        let maximized = false
        for (let i = 0; i < watch.count; ++i) {
            const w = watch.objectAt(i)
            if (w && w.front) {
                full = w
            } else if (w && w.frontMaximized) {
                maximized = true
            }
        }
        overFullScreen = full !== null
        overMaximized = maximized
        fullScreenWindow = full
    }

    // The shell's own windows, the settings of a widget ("Weather Settings"), show the widget's
    // icon and name in the dock, not Plasma's logo: the shell is the app that owns them.
    function isShellWindow(model) {
        const id = model.AppId || ""
        return model.IsWindow === true && (id === "org.kde.plasmashell" || id === "plasmashell")
    }
    function taskIcon(model) {
        if (isShellWindow(model)) {
            return Dock.shellWindowIcon(model.display || "") || "preferences-desktop-plasma"
        }
        return model.decoration
    }

    function addMinimized(w) {
        if (!w.winId || minimized.some(m => m.id === w.winId)) {
            return
        }
        minimized = minimized.concat([{ id: w.winId, icon: root.taskIcon(w.model), title: root.documentTitle(w.model.display || "") }])
    }
    function removeMinimized(id) {
        if (minimized.some(m => m.id === id)) {
            minimized = minimized.filter(m => m.id !== id)
        }
    }
    function restoreWindow(id) {
        for (let i = 0; i < watch.count; ++i) {
            const w = watch.objectAt(i)
            if (w && w.winId === id) {
                windows.requestActivate(windows.makeModelIndex(w.index))
                return
            }
        }
    }

    // Where each window minimises to, for KWin's Genie-like animation: the next free place beside
    // the Trash, or for a minimised window its own place. (With "minimise into app icon", each app
    // icon publishes this for its windows instead.)
    function publishTargets() {
        if (Dock.minimizeToApp) {
            return
        }
        for (let i = 0; i < watch.count; ++i) {
            const w = watch.objectAt(i)
            if (!w || !w.winId) {
                continue
            }
            let target = trash
            if (w.isMinimized) {
                for (let j = 0; j < minimizedIcons.count; ++j) {
                    const m = minimizedIcons.itemAt(j)
                    if (m && m.windowId === w.winId) {
                        target = m
                        break
                    }
                }
            }
            const p = target.mapToGlobal(0, 0)
            windows.requestPublishDelegateGeometry(windows.makeModelIndex(w.index), Qt.rect(p.x, p.y, target.width, target.height), target)
        }
    }

    function publishAppIcons() {
        for (let i = 0; i < icons.count; ++i) {
            const icon = icons.itemAt(i)
            if (icon) {
                icon.publishGeometry()
            }
        }
    }

    function updateRecents() {
        if (!Dock.showRecents) {
            recents = []
            return
        }
        const urls = new Set()
        const names = new Set()
        for (let i = 0; i < icons.count; ++i) {
            const icon = icons.itemAt(i)
            if (icon) {
                urls.add(icon.launcherUrl)
                names.add(icon.label)
            }
        }
        recents = Dock.recentApps.filter(app => !urls.has(app.url) && !names.has(app.name)).slice(0, 3)
    }
    Connections {
        target: Dock
        function onRecentAppsChanged() { Qt.callLater(root.updateRecents) }
        function onSettingsChanged() {
            Qt.callLater(root.updateRecents)
            Qt.callLater(root.publishTargets)
            Qt.callLater(root.publishAppIcons)
        }
        function onLaunchpadRequested() { launchpad.toggle() }
    }

    // ---------------------------------------------------------------------------------------------
    // Dragging an app

    function beginDrag(item, row) {
        dragItem = item
        dragRow = row
        dragOff = false
        hoveredItem = null
    }

    function moveDrag(position) {
        if (!dragItem) {
            return
        }
        // The window grows to the whole screen while dragging; work in screen-edge distances.
        dragPos = position
        const barPos = bar.mapToItem(root.contentItem, 0, 0)
        const away = edge === "bottom" ? barPos.y - position.y
                   : edge === "left" ? position.x - (barPos.x + bar.width)
                   : barPos.x - position.x
        dragOff = dragItem.pinned && away > base * 1.1
        if (dragOff) {
            return
        }
        // The icon takes the place of the icon it's over.
        const along = vertical ? position.y : position.x
        let target = icons.count - 1
        for (let i = 0; i < icons.count; ++i) {
            const icon = icons.itemAt(i)
            const c = icon.mapToItem(root.contentItem, icon.width / 2, icon.height / 2)
            if (along < (vertical ? c.y : c.x)) {
                target = i
                break
            }
        }
        if (target !== dragRow && tasks.move(dragRow, target)) {
            dragRow = target
        }
    }

    function endDrag() {
        if (!dragItem) {
            return
        }
        if (dragOff && dragItem.pinned) {
            root.puffs += 1
            poof.createObject(root.contentItem, { x: dragPos.x, y: dragPos.y })
            tasks.requestRemoveLauncher(dragItem.launcherUrl)
        }
        tasks.syncLaunchers()
        saveLaunchers()
        dragItem = null
        dragRow = -1
        dragOff = false
    }

    // ---------------------------------------------------------------------------------------------

    Item {
        id: bar

        // Length along the edge follows the icons (which grow), thickness is fixed.
        readonly property real length: (root.vertical ? layout.height : layout.width) + 2 * root.pad
        readonly property real restLength: strip.restLength + 2 * root.pad
        readonly property real radius: Math.min(root.thickness * 0.42, 26)

        width: root.vertical ? root.thickness : length
        height: root.vertical ? length : root.thickness
        // On whole screen pixels at any scale, so the glass edge lines up with the tint.
        x: root.edge === "bottom" ? Math.round((root.width - width) / 2 * Screen.devicePixelRatio) / Screen.devicePixelRatio
           : root.edge === "left" ? (root.shown ? root.gap : -width - 2) : root.width - width - (root.shown ? root.gap : -width - 2)
        y: root.edge === "bottom" ? root.height - height - (root.shown ? root.gap : -height - 2) : Math.round((root.height - height) / 2)

        Behavior on x { enabled: root.vertical; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on y { enabled: !root.vertical; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

        // The tint over the glass. Airly Glass draws the blur behind it and the edge (a dark
        // outer pixel and a lit inner one, on whole screen pixels) over it.
        // Its strength follows the dock style chosen in Appearance: frosted is milkier, tinted takes
        // the accent colour, clear is barely there.
        Rectangle {
            anchors.fill: parent
            radius: bar.radius
            color: Dock.style === "frosted" ? Qt.alpha(Kirigami.Theme.backgroundColor, 0.5)
                : Dock.style === "tinted" ? Qt.alpha(Kirigami.Theme.highlightColor, 0.3)
                : Dock.style === "clear" ? Qt.alpha(Kirigami.Theme.backgroundColor, 0.03)
                : Qt.alpha(Kirigami.Theme.backgroundColor, 0.16)
            Behavior on color { ColorAnimation { duration: 200 } }
        }

        Item {
            id: strip
            // Length of the resting layout, every icon at base size (set by relayout()).
            property real restLength: 0

            x: root.vertical ? (root.edge === "left" ? root.pad : bar.width - width - root.pad) : root.pad
            y: root.vertical ? root.pad : bar.height - height - root.pad
            width: root.vertical ? root.base + root.dotRoom : layout.width
            height: root.vertical ? layout.height : root.base + root.dotRoom

            Grid {
                id: layout
                // One row (or one column).
                columns: root.vertical ? 1 : 10000
                spacing: root.spacing
                // Icons grow away from the screen edge.
                verticalItemAlignment: Grid.AlignBottom
                horizontalItemAlignment: root.edge === "right" ? Grid.AlignRight : Grid.AlignLeft
                x: root.edge === "right" ? strip.width - width : 0
                y: root.vertical ? 0 : strip.height - height

                // Icons slide aside when one is added or removed (not while magnifying).
                move: Transition {
                    enabled: root.magnify === 0 && !root.dragging
                    NumberAnimation { properties: "x,y"; duration: 260; easing.type: Easing.OutCubic }
                }
                add: Transition {
                    enabled: root.magnify === 0
                    NumberAnimation { property: "scale"; from: 0.2; to: 1; duration: 260; easing.type: Easing.OutBack }
                }
                onChildrenChanged: Qt.callLater(root.relayout)

                DockItem {
                    id: launchpadIcon
                    edge: root.edge
                    dotRoom: root.dotRoom
                    size: root.sizeAt(restCentre)
                    source: "airly-launchpad"
                    label: qsTr("Launchpad")
                    visible: Dock.showLaunchpad
                    onVisibleChanged: Qt.callLater(root.relayout)
                    onActivated: launchpad.toggle()
                    onHoveredChanged: if (hovered) root.hoveredItem = launchpadIcon
                }

                // Kept and open apps.
                Repeater {
                    id: icons
                    model: tasks
                    onItemAdded: Qt.callLater(root.updateRecents)
                    onItemRemoved: Qt.callLater(root.updateRecents)

                    DockItem {
                        id: task
                        required property int index
                        required property var model

                        readonly property string launcherUrl: model.LauncherUrlWithoutIcon ? model.LauncherUrlWithoutIcon.toString() : ""
                        readonly property bool pinned: { tasks.launcherList; return launcherUrl !== "" && tasks.launcherPosition(launcherUrl) !== -1 }
                        readonly property var appBadge: { Dock.badgeRevision; return Dock.badge(launcherUrl) }
                        readonly property bool acceptsDrops: true
                        readonly property bool isWindow: model.IsWindow === true

                        edge: root.edge
                        dotRoom: root.dotRoom
                        size: root.sizeAt(restCentre)
                        source: root.taskIcon(model)
                        label: root.isShellWindow(model) ? (model.display || "") : (model.AppName || model.display || "")
                        running: model.IsWindow === true && model.IsStartup !== true
                        launching: model.IsStartup === true
                        attention: model.IsDemandingAttention === true || appBadge.urgent === true
                        badgeCount: appBadge.countVisible === true ? Number(appBadge.count) : 0
                        progress: appBadge.progressVisible === true ? Number(appBadge.progress) : -1
                        draggable: model.IsStartup !== true
                        lifted: root.dragItem === task
                        // "Show only open apps": a kept app shows only while it is open.
                        visible: !(Dock.openAppsOnly && model.IsLauncher === true)
                        onVisibleChanged: Qt.callLater(root.relayout)
                        // "Dim hidden apps": every window minimised.
                        opacity: Dock.dimHidden && model.IsWindow === true && model.IsMinimized === true ? 0.45 : 1
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                        highlighted: root.dropTarget === task

                        function dropUrls(urls) {
                            tasks.requestOpenUrls(tasks.makeModelIndex(index), urls)
                        }

                        onActivated: root.activateApp(index, model)
                        onNewInstanceRequested: tasks.requestNewInstance(tasks.makeModelIndex(index))
                        onMenuRequested: taskMenu.openFor(task, index, model)
                        onHoveredChanged: if (hovered && !root.dragging) root.hoveredItem = task
                        onDragStarted: root.beginDrag(task, index)
                        onDragMoved: position => root.moveDrag(position)
                        onDragEnded: root.endDrag()

                        // Lets KWin animate minimising into this icon ("minimise into app icon").
                        function publishGeometry() {
                            if (!Dock.minimizeToApp) {
                                return
                            }
                            const p = mapToGlobal(0, 0)
                            tasks.requestPublishDelegateGeometry(tasks.makeModelIndex(index), Qt.rect(p.x, p.y, width, height), task)
                        }
                        onXChanged: Qt.callLater(publishGeometry)
                        onYChanged: Qt.callLater(publishGeometry)

                        // An app that wasn't kept in the dock goes to the recent apps when it quits.
                        Component.onDestruction: {
                            if (launcherUrl.startsWith("applications:") && isWindow && !pinned) {
                                Dock.noteRecent(launcherUrl)
                            }
                        }
                    }
                }

                Divider { visible: recentIcons.count > 0 }

                // Recently used apps that aren't kept in the dock.
                Repeater {
                    id: recentIcons
                    model: root.recents

                    DockItem {
                        id: recent
                        required property var modelData
                        readonly property string launcherUrl: modelData.url
                        readonly property bool acceptsDrops: true

                        edge: root.edge
                        dotRoom: root.dotRoom
                        size: root.sizeAt(restCentre)
                        source: modelData.icon
                        label: modelData.name

                        function dropUrls(urls) {
                            Dock.launch(launcherUrl, urls)
                        }

                        onActivated: Dock.launch(launcherUrl)
                        onMenuRequested: recentMenu.openFor(recent)
                        onHoveredChanged: if (hovered) root.hoveredItem = recent
                    }
                }

                Divider {}

                // The Downloads stack.
                DockItem {
                    id: downloads
                    edge: root.edge
                    dotRoom: root.dotRoom
                    size: root.sizeAt(restCentre)
                    source: "folder-downloads"
                    fallback: "folder-download"
                    label: qsTr("Downloads")
                    visible: Dock.showDownloads
                    onVisibleChanged: Qt.callLater(root.relayout)
                    onActivated: stack.toggle(downloads)
                    onMenuRequested: stackMenu.popup(downloads, root.edge === "bottom" ? 0 : downloads.width, root.edge === "bottom" ? -stackMenu.implicitHeight - 8 : 0)
                    onHoveredChanged: if (hovered) root.hoveredItem = downloads
                }

                // Minimised windows, in the order they went.
                Repeater {
                    id: minimizedIcons
                    model: Dock.minimizeToApp ? [] : root.minimized
                    onItemAdded: Qt.callLater(root.publishTargets)
                    onItemRemoved: Qt.callLater(root.publishTargets)

                    DockItem {
                        id: minimizedWindow
                        required property var modelData

                        edge: root.edge
                        dotRoom: root.dotRoom
                        size: root.sizeAt(restCentre)
                        source: modelData.icon
                        label: modelData.title
                        windowId: modelData.id
                        onActivated: root.restoreWindow(modelData.id)
                        onHoveredChanged: if (hovered) root.hoveredItem = minimizedWindow
                    }
                }

                DockItem {
                    id: trash
                    readonly property bool acceptsDrops: true
                    edge: root.edge
                    dotRoom: root.dotRoom
                    size: root.sizeAt(restCentre)
                    source: Dock.trashFull ? "user-trash-full" : "user-trash"
                    fallback: "user-trash"
                    label: qsTr("Trash")
                    highlighted: root.dropTarget === trash

                    function dropUrls(urls) {
                        Dock.moveToTrash(urls)
                    }

                    onActivated: Qt.openUrlExternally("trash:/")
                    onMenuRequested: trashMenu.popup(trash, root.edge === "bottom" ? 0 : trash.width, root.edge === "bottom" ? -trashMenu.implicitHeight - 8 : 0)
                    onHoveredChanged: if (hovered) root.hoveredItem = trash
                    onXChanged: Qt.callLater(root.publishTargets)
                    onYChanged: Qt.callLater(root.publishTargets)
                }
            }
        }
        onXChanged: Qt.callLater(root.publishTargets)
        onYChanged: Qt.callLater(root.publishTargets)
    }

    // A divider between sections. Dragging it changes the dock's size, like a Mac.
    component Divider: Item {
        id: divider
        readonly property bool dockSlot: true
        readonly property bool isDivider: true
        property int startSize: 0
        property real startAlong: 0

        width: root.vertical ? root.base : root.separatorRoom
        height: root.vertical ? root.separatorRoom : root.base + root.dotRoom

        Rectangle {
            anchors.centerIn: parent
            width: root.vertical ? root.base * 0.7 : 1
            height: root.vertical ? 1 : root.base * 0.7
            color: Kirigami.Theme.textColor
            opacity: 0.22
        }
        MouseArea {
            anchors.fill: parent
            anchors.margins: -2
            cursorShape: root.vertical ? Qt.SizeHorCursor : Qt.SizeVerCursor
            preventStealing: true
            onPressed: event => {
                const p = mapToItem(null, event.x, event.y)
                divider.startSize = Dock.iconSize
                divider.startAlong = root.vertical ? p.x : p.y
            }
            onPositionChanged: event => {
                if (!pressed) {
                    return
                }
                const p = mapToItem(null, event.x, event.y)
                // Away from the screen edge makes the dock bigger.
                const moved = root.edge === "bottom" ? divider.startAlong - p.y
                            : root.edge === "left" ? p.x - divider.startAlong : divider.startAlong - p.x
                root.liveSize = Math.max(32, Math.min(128, Math.round(divider.startSize + moved)))
            }
            onReleased: {
                if (root.liveSize > 0) {
                    Dock.setIconSize(root.liveSize)
                }
                root.liveSize = 0
            }
        }
    }

    // ---------------------------------------------------------------------------------------------
    // Pointer: where it reveals a hidden dock and where it magnifies. Covers the bar out to the
    // screen edge (and the magnified icons above it), or a thin strip at the edge while hidden.

    Item {
        id: hoverZone
        readonly property real grow: hover.hovered ? root.peak - root.base + root.labelRoom : 0
        x: root.vertical ? (root.edge === "left" ? 0 : (root.shown ? bar.x - grow : root.width - 3)) : bar.x
        y: root.vertical ? bar.y : (root.shown ? bar.y - grow : root.height - 3)
        width: root.vertical ? (root.shown ? (root.edge === "left" ? bar.x + bar.width + grow : root.width - x) : 3) : bar.width
        height: root.vertical ? bar.height : (root.shown ? root.height - y : 3)

        HoverHandler {
            id: hover
            onPointChanged: {
                if (!hovered || root.dragging || !root.shown) {
                    root.pointer = -1
                    return
                }
                // Map the pointer into the resting layout, centred like the bar is.
                const along = root.vertical ? point.position.y + hoverZone.y - bar.y : point.position.x + hoverZone.x - bar.x
                if (along < 0 || along > bar.length) {
                    root.pointer = -1
                    return
                }
                const offset = (along - bar.length / 2) * (bar.restLength / Math.max(bar.length, 1))
                root.pointer = strip.restLength / 2 + offset
                root.lastPointer = root.pointer
            }
            onHoveredChanged: {
                if (!hovered) {
                    root.pointer = -1
                    root.hoveredItem = null
                    revealTimer.stop()
                    if (root.revealed) {
                        concealTimer.start()
                    }
                } else {
                    concealTimer.stop()
                    if (!root.revealed && root.hidesItself) {
                        revealTimer.start()
                    }
                }
            }
        }

        // Files dragged from another app: icons magnify under them, and an app (or the Trash)
        // takes them when they're dropped on it.
        DropArea {
            anchors.fill: parent
            function itemAt(drag) {
                const p = layout.mapFromItem(hoverZone, drag.x, drag.y)
                const child = layout.childAt(p.x, p.y)
                return child && child.acceptsDrops === true ? child : null
            }
            onEntered: drag => {
                if (!drag.hasUrls) {
                    drag.accepted = false
                    return
                }
                root.dropping = true
                root.dropTarget = itemAt(drag)
            }
            onPositionChanged: drag => {
                const along = root.vertical ? drag.y + hoverZone.y - bar.y : drag.x + hoverZone.x - bar.x
                root.pointer = strip.restLength / 2 + (along - bar.length / 2) * (bar.restLength / Math.max(bar.length, 1))
                root.lastPointer = root.pointer
                root.dropTarget = itemAt(drag)
            }
            onExited: {
                root.dropping = false
                root.dropTarget = null
                root.pointer = -1
            }
            onDropped: drop => {
                const target = itemAt(drop)
                if (target && drop.hasUrls) {
                    target.dropUrls(drop.urls)
                    drop.accept(Qt.CopyAction)
                }
                root.dropping = false
                root.dropTarget = null
                root.pointer = -1
            }
        }
    }

    Timer {
        id: revealTimer
        interval: 180
        onTriggered: root.revealed = true
    }
    Timer {
        id: concealTimer
        interval: 400
        onTriggered: root.revealed = false
    }

    // The app's name above (or beside) the icon under the pointer.
    Rectangle {
        id: bubble
        readonly property Item target: root.hoveredItem
        visible: target !== null && !root.menuOpen && root.shown && !root.dragging && !stack.open
        width: name.implicitWidth + 24
        height: name.implicitHeight + 10
        radius: height / 2
        color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.86)
        border.width: 1 / Screen.devicePixelRatio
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

    // The icon following the pointer while an app is dragged; off the dock it says "Remove".
    Item {
        id: ghost
        visible: root.dragging
        width: root.base
        height: root.base
        x: root.dragPos.x - width / 2
        y: root.dragPos.y - height / 2
        Kirigami.Icon {
            anchors.fill: parent
            source: root.dragItem ? root.dragItem.source : ""
            opacity: root.dragOff ? 0.6 : 1
        }
        Rectangle {
            visible: root.dragOff
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            anchors.bottomMargin: 8
            width: removeLabel.implicitWidth + 20
            height: removeLabel.implicitHeight + 8
            radius: height / 2
            color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.86)
            Text {
                id: removeLabel
                anchors.centerIn: parent
                text: qsTr("Remove")
                color: Kirigami.Theme.textColor
                font: Kirigami.Theme.defaultFont
            }
        }
    }

    // A small cloud that puffs away where an app was dragged off the dock.
    Component {
        id: poof
        Item {
            id: cloud
            width: 0
            height: 0
            Repeater {
                model: 6
                Rectangle {
                    required property int index
                    readonly property real angle: index / 6 * 2 * Math.PI
                    width: root.base * 0.42
                    height: width
                    radius: width / 2
                    color: Kirigami.Theme.textColor
                    x: Math.cos(angle) * root.base * 0.18 * cloud.spread - width / 2
                    y: Math.sin(angle) * root.base * 0.18 * cloud.spread - height / 2
                    opacity: 0.35 * (1 - cloud.progress)
                    scale: 0.4 + 0.9 * cloud.progress
                }
            }
            property real progress: 0
            readonly property real spread: 1 + 1.6 * progress
            NumberAnimation on progress {
                from: 0
                to: 1
                duration: 380
                easing.type: Easing.OutCubic
                onFinished: {
                    root.puffs -= 1
                    cloud.destroy()
                }
            }
        }
    }

    // ---------------------------------------------------------------------------------------------
    // Clicking an app: start it, or bring its windows forward. If all of them are minimised, the
    // last one comes back. Clicking the app in front does nothing more, like on a Mac.

    function activateApp(row, model) {
        if (model.IsLauncher || model.IsStartup) {
            tasks.requestNewInstance(tasks.makeModelIndex(row))
            return
        }
        if (!model.IsGroupParent) {
            tasks.requestActivate(tasks.makeModelIndex(row))
            return
        }
        const shown = []
        for (let i = model.ChildCount - 1; i >= 0; --i) {
            const child = tasks.makeModelIndex(row, i)
            if (tasks.data(child, TaskManager.AbstractTasksModel.IsMinimized) !== true) {
                shown.push(child)
            }
        }
        if (shown.length === 0) {
            tasks.requestActivate(tasks.makeModelIndex(row, model.ChildCount - 1))
        } else {
            shown.forEach(child => tasks.requestActivate(child))
        }
    }

    function popupFor(menu, item) {
        menu.popup(item, root.edge === "bottom" ? 0 : (root.edge === "left" ? item.width + 8 : -menu.implicitWidth - 8),
                   root.edge === "bottom" ? -menu.implicitHeight - 8 : 0)
    }

    // Right-click (or click and hold) on an app, like a Mac: its windows, then New Window, then
    // Options, then Show All Windows, Hide and Quit.
    QQC2.Menu {
        id: taskMenu
        popupType: QQC2.Popup.Window
        // The icon it was opened on: its row can change while the menu is open (an app starts or
        // quits), and the menu must keep acting on the app it was opened for.
        property var item: null
        readonly property int row: item ? item.index : -1
        property var task: ({})
        property var windowList: []
        property bool autostart: false
        readonly property string launcherUrl: task.LauncherUrlWithoutIcon ? task.LauncherUrlWithoutIcon.toString() : ""
        readonly property bool pinned: { tasks.launcherList; return launcherUrl !== "" && tasks.launcherPosition(launcherUrl) !== -1 }
        readonly property bool open: task.IsWindow === true

        function openFor(item, row, task) {
            taskMenu.item = item
            taskMenu.task = task
            const list = []
            if (task.IsGroupParent) {
                for (let i = 0; i < task.ChildCount; ++i) {
                    const child = tasks.makeModelIndex(row, i)
                    list.push({ title: tasks.data(child, Qt.DisplayRole) || "", child: i,
                                active: tasks.data(child, TaskManager.AbstractTasksModel.IsActive) === true })
                }
            } else if (task.IsWindow) {
                list.push({ title: root.documentTitle(task.display || ""), child: -1, active: task.IsActive === true })
            }
            taskMenu.windowList = list
            taskMenu.autostart = launcherUrl !== "" && Dock.isAutostart(launcherUrl)
            root.popupFor(taskMenu, item)
        }

        Instantiator {
            model: taskMenu.windowList
            delegate: QQC2.MenuItem {
                required property var modelData
                text: modelData.title
                checkable: true
                checked: modelData.active
                onTriggered: tasks.requestActivate(modelData.child >= 0 ? tasks.makeModelIndex(taskMenu.row, modelData.child)
                                                                         : tasks.makeModelIndex(taskMenu.row))
            }
            onObjectAdded: (index, object) => taskMenu.insertItem(index, object)
            onObjectRemoved: (index, object) => taskMenu.removeItem(object)
        }
        QQC2.MenuSeparator {
            visible: taskMenu.windowList.length > 0
            height: visible ? implicitHeight : 0
        }
        QQC2.MenuItem {
            text: taskMenu.open ? qsTr("New Window") : qsTr("Open")
            visible: !taskMenu.open || taskMenu.task.CanLaunchNewInstance !== false
            height: visible ? implicitHeight : 0
            onTriggered: tasks.requestNewInstance(tasks.makeModelIndex(taskMenu.row))
        }
        QQC2.MenuSeparator {}
        QQC2.Menu {
            title: qsTr("Options")
            popupType: QQC2.Popup.Window
            enabled: taskMenu.launcherUrl !== ""
            QQC2.MenuItem {
                text: taskMenu.pinned ? qsTr("Remove from Dock") : qsTr("Keep in Dock")
                onTriggered: {
                    if (taskMenu.pinned) {
                        tasks.requestRemoveLauncher(taskMenu.launcherUrl)
                    } else {
                        tasks.requestAddLauncher(taskMenu.launcherUrl)
                    }
                    root.saveLaunchers()
                }
            }
            QQC2.MenuItem {
                text: qsTr("Open at Login")
                checkable: true
                checked: taskMenu.autostart
                onTriggered: Dock.setAutostart(taskMenu.launcherUrl, checked)
            }
        }
        QQC2.MenuSeparator {
            visible: taskMenu.open
            height: visible ? implicitHeight : 0
        }
        QQC2.MenuItem {
            text: qsTr("Show All Windows")
            visible: taskMenu.open
            height: visible ? implicitHeight : 0
            onTriggered: Dock.showWindows(taskMenu.task.WinIdList || [])
        }
        QQC2.MenuItem {
            text: qsTr("Hide")
            visible: taskMenu.open
            height: visible ? implicitHeight : 0
            onTriggered: tasks.requestToggleMinimized(tasks.makeModelIndex(taskMenu.row))
        }
        QQC2.MenuItem {
            text: qsTr("Quit")
            visible: taskMenu.open
            height: visible ? implicitHeight : 0
            onTriggered: tasks.requestClose(tasks.makeModelIndex(taskMenu.row))
        }
    }

    QQC2.Menu {
        id: recentMenu
        popupType: QQC2.Popup.Window
        property string launcherUrl: ""
        property bool autostart: false
        function openFor(item) {
            recentMenu.launcherUrl = item.launcherUrl
            recentMenu.autostart = Dock.isAutostart(item.launcherUrl)
            root.popupFor(recentMenu, item)
        }
        QQC2.Menu {
            title: qsTr("Options")
            popupType: QQC2.Popup.Window
            QQC2.MenuItem {
                text: qsTr("Keep in Dock")
                onTriggered: {
                    tasks.requestAddLauncher(recentMenu.launcherUrl)
                    root.saveLaunchers()
                    Dock.forgetRecent(recentMenu.launcherUrl)
                }
            }
            QQC2.MenuItem {
                text: qsTr("Open at Login")
                checkable: true
                checked: recentMenu.autostart
                onTriggered: Dock.setAutostart(recentMenu.launcherUrl, checked)
            }
            QQC2.MenuItem {
                text: qsTr("Remove from Recents")
                onTriggered: Dock.forgetRecent(recentMenu.launcherUrl)
            }
        }
        QQC2.MenuSeparator {}
        QQC2.MenuItem {
            text: qsTr("Open")
            onTriggered: Dock.launch(recentMenu.launcherUrl)
        }
    }

    QQC2.Menu {
        id: trashMenu
        popupType: QQC2.Popup.Window
        QQC2.MenuItem {
            text: qsTr("Open")
            onTriggered: Qt.openUrlExternally("trash:/")
        }
        QQC2.MenuSeparator {}
        QQC2.MenuItem {
            text: qsTr("Empty Trash…")
            enabled: Dock.trashFull
            onTriggered: emptyTrash.ask()
        }
    }

    QQC2.Menu {
        id: stackMenu
        popupType: QQC2.Popup.Window
        QQC2.MenuItem {
            text: qsTr("Open “Downloads”")
            onTriggered: Qt.openUrlExternally(Dock.downloadsUrl)
        }
        QQC2.MenuSeparator {}
        QQC2.Menu {
            title: qsTr("View Content As")
            popupType: QQC2.Popup.Window
            QQC2.MenuItem {
                text: qsTr("Automatic")
                checkable: true
                checked: Dock.stackView === "auto"
                onTriggered: Dock.stackView = "auto"
            }
            QQC2.MenuItem {
                text: qsTr("Fan")
                checkable: true
                checked: Dock.stackView === "fan"
                onTriggered: Dock.stackView = "fan"
            }
            QQC2.MenuItem {
                text: qsTr("Grid")
                checkable: true
                checked: Dock.stackView === "grid"
                onTriggered: Dock.stackView = "grid"
            }
        }
    }

    Stack {
        id: stack
        edge: root.edge
        dock: root
    }
    EmptyTrashDialog { id: emptyTrash }
    Launchpad { id: launchpad }
    FullScreenTitle {
        window: root.fullScreenWindow
        tasks: windows
    }
    Notch { hidden: root.overFullScreen }

    // ---------------------------------------------------------------------------------------------
    // Glass and input regions follow the bar.

    function syncRegions() {
        // The glass follows the bar as it slides off the screen and back, rather than vanishing
        // before the bar has gone; only the part still on the screen is glass.
        const x0 = Math.max(0, bar.x), y0 = Math.max(0, bar.y)
        const x1 = Math.min(root.width, bar.x + bar.width), y1 = Math.min(root.height, bar.y + bar.height)
        const onScreen = x1 - x0 > 1 && y1 - y0 > 1
        Dock.setGlassRegion(root, onScreen ? Qt.rect(bar.x, bar.y, bar.width, bar.height) : Qt.rect(0, 0, 0, 0), bar.radius)
        if (root.dragging) {
            Dock.setInputRegion(root, Qt.rect(0, 0, root.width, root.height))
        } else {
            Dock.setInputRegion(root, Qt.rect(hoverZone.x, hoverZone.y, hoverZone.width, hoverZone.height))
        }
    }
    Connections {
        target: bar
        function onXChanged() { Qt.callLater(root.syncRegions) }
        function onYChanged() { Qt.callLater(root.syncRegions) }
        function onWidthChanged() { Qt.callLater(root.syncRegions) }
        function onHeightChanged() { Qt.callLater(root.syncRegions) }
    }
    Connections {
        target: hoverZone
        function onXChanged() { Qt.callLater(root.syncRegions) }
        function onYChanged() { Qt.callLater(root.syncRegions) }
        function onWidthChanged() { Qt.callLater(root.syncRegions) }
        function onHeightChanged() { Qt.callLater(root.syncRegions) }
    }
    onShownChanged: Qt.callLater(syncRegions)
    onDraggingChanged: Qt.callLater(syncRegions)
    onWidthChanged: Qt.callLater(syncRegions)
    onHeightChanged: Qt.callLater(syncRegions)
    onBaseChanged: Qt.callLater(relayout)
}
