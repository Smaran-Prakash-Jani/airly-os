// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Left side of the Airly menu bar: the Airly menu (about, settings, store, force quit,
// sleep, restart, shut down, lock, log out) and the bold name of the app in front, which opens
// that app's own menu (hide, hide others, show all, full screen, quit). Apps that don't publish
// menus of their own get File, Window and Help, like every app on a Mac; with no app in front,
// the desktop gets File, Go, Window and Help, like the Finder's.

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
import org.airlyos.shell as Shell

PlasmoidItem {
    id: root

    // No tooltip over the menu bar's left side, like a Mac's: Plasma would show the widget's
    // name and description ("Airly Menu...") while the pointer rests on it.
    toolTipMainText: ""
    toolTipSubText: ""

    // Plasma's Global Menu widget, which shows the front app's menus after this one, writes its own
    // name ("Global Menu") while it has none to show: for the desktop, for apps without menus (which
    // get this widget's File, Window and Help instead) and while the desktop is edited. Its name is
    // only kept in memory, so it is set again whenever a menu bar's widgets change.
    function quietGlobalMenu() {
        const applets = Plasmoid.containment ? Plasmoid.containment.applets : []
        for (let i = 0; i < applets.length; ++i) {
            if (applets[i].pluginName === "org.kde.plasma.appmenu" && applets[i].title !== "\u200b") {
                applets[i].title = "\u200b"
            }
        }
    }
    Connections {
        target: Plasmoid.containment
        function onAppletsChanged() {
            root.quietGlobalMenu()
        }
    }
    Component.onCompleted: quietGlobalMenu()

    // The app in front: its name and its row in `tasks`, or "" and -1 when none is.
    // Read from the rows themselves, never by handing an index back to the model: TasksModel's
    // active index can be stale while the shell starts, and reading through it crashes.
    property string frontApp: ""
    property int frontRow: -1
    property QtObject frontObject: null // the row itself, which keeps its place if rows move
    property bool frontFullScreen: false
    readonly property string frontAppId: frontObject ? frontObject.appId : ""
    // Like on a Mac, the app in front keeps the menu bar until another app comes to the front,
    // or the desktop itself is clicked, or its window is minimised or closed. Menus and popups
    // of the shell (the Airly menu, Control Centre...), the dock and search take the keyboard
    // from the app while they're open, so to `tasks` no app is in front then; that isn't enough
    // to switch to "Desktop". Checked once things settle.
    function checkFront() {
        if (!frontObject || frontObject.active || (!frontObject.minimized && !Shell.FocusWatch.desktopFocused)) {
            return
        }
        frontObject = null
        frontRow = -1
        frontApp = ""
        frontFullScreen = false
        frontMenu = ""
    }
    Timer {
        id: frontCheck
        interval: 150
        onTriggered: root.checkFront()
    }
    Connections {
        target: Shell.FocusWatch
        function onDesktopFocusedChanged() {
            if (Shell.FocusWatch.desktopFocused) {
                frontCheck.restart()
            }
        }
    }
    // A full-screen window is on this Space. Full screen gives a window a Space of its own, so the
    // menu bar is then over that window whichever app or popup has the focus (Plasma's own menus
    // take it from the app while they're open).
    property bool overFullScreen: false
    function checkFullScreen() {
        let found = false
        for (let i = 0; i < rows.count && !found; ++i) {
            const row = rows.objectAt(i)
            found = !!row && row.fullScreen && !row.minimized
        }
        overFullScreen = found
    }
    property bool frontHasMenu: false
    // Menus shown after the app's name when it has none of its own.
    readonly property var standardMenus: frontRow < 0 ? ["file", "go", "window", "help"]
                                       : frontHasMenu ? [] : ["file", "window", "help"]

    function shortcut(component, name) {
        run("busctl --user call org.kde.kglobalaccel /component/" + component
            + " org.kde.kglobalaccel.Component invokeShortcut s '" + name + "'")
    }
    function frontIndex() {
        return tasks.makeModelIndex(frontRow)
    }
    // Hide Others and Show All: minimise or bring back every other window on this Space.
    function hideOthers(hide) {
        for (let i = 0; i < rows.count; ++i) {
            const row = rows.objectAt(i)
            if (row && !row.active && row.minimized !== hide) {
                tasks.requestToggleMinimized(tasks.makeModelIndex(row.index))
            }
        }
    }
    // Whether the app in front publishes menus with anything in them (some publish an empty
    // one): asks its menu over D-Bus for the top-level items. Checked again a moment later, as
    // apps fill their menus in after the window appears.
    property string frontMenu: ""
    onFrontMenuChanged: probeMenu()
    function probeMenu() {
        menuProbeAgain.stop()
        if (frontMenu === "") {
            frontHasMenu = false
            return
        }
        const [service, path] = frontMenu.split(" ")
        menuProbe.connectSource("busctl --user call " + service + " " + path
                                + " com.canonical.dbusmenu GetLayout iias 0 1 0 # " + Date.now())
        menuProbeAgain.start()
    }
    P5Support.DataSource {
        id: menuProbe
        engine: "executable"
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName)
            const [service, path] = root.frontMenu.split(" ")
            if (root.frontMenu === "" || !sourceName.startsWith("busctl --user call " + service + " " + path + " ")) {
                return
            }
            // One "(ia{sv}av)" for the menu itself and one for each item in it.
            const items = ((data["stdout"] || "").match(/\(ia\{sv\}av\)/g) || []).length - 1
            root.frontHasMenu = items > 0
        }
    }
    Timer {
        id: menuProbeAgain
        interval: 1500
        onTriggered: if (root.frontMenu !== "") root.probeMenu()
    }

    // The title whose menu is open keeps its capsule until the menu closes, like on a Mac.
    property Item openFor: null
    function openMenu(menu, button) {
        menu.visualParent = button
        if (menu.status !== undefined) {
            root.openFor = button
            const closed = () => {
                if (menu.status === (PlasmaExtras.Menu.Closed ?? 3)) {
                    menu.statusChanged.disconnect(closed)
                    if (root.openFor === button) {
                        root.openFor = null
                    }
                }
            }
            menu.statusChanged.connect(closed)
        }
        menu.open(0, button.height)
    }

    // The menu bar is see-through, so like a Mac's its words and symbols are black over a light
    // picture and white over a dark one, whatever light or dark mode says. Set here for the whole
    // bar (every widget in it follows its panel's text colour).
    readonly property Shell.WallpaperTone wallpaperTone: Shell.Desk.tone
    Shell.ThemeOverride {
        id: barTheme
        // Over a full-screen app the bar is solid (below), so its words take the mode's colour.
        // The override stays on for that: switching it off leaves Plasma's drawn symbols (the
        // battery, the bell) on a stale palette.
        active: wallpaperTone.brightness >= 0 || root.overFullScreen
        textColor: root.overFullScreen ? solidBar.Kirigami.Theme.textColor
                 : wallpaperTone.bright ? "#1d1d1f" : "#ffffff"
    }
    // Over a full-screen app (the bar comes down over it while the pointer rests on the top edge)
    // the app is behind the bar, not the picture, and its toolbar would show through under the
    // menus. Then, like a Mac's, the bar is solid frosted glass in the light or dark mode colour,
    // with that mode's text colour. It sits behind the whole bar, under every widget in it.
    Rectangle {
        id: solidBar
        parent: barTheme.target
        anchors.fill: parent
        z: -1
        Kirigami.Theme.colorSet: Kirigami.Theme.Window
        Kirigami.Theme.inherit: false
        color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.97)
        opacity: root.overFullScreen ? 1 : 0
        visible: parent !== null && opacity > 0
        Behavior on opacity {
            NumberAnimation { duration: Kirigami.Units.shortDuration }
        }
    }
    // The bar's top item, found once this widget sits in the panel (and again if it moves).
    function findBar() {
        barTheme.target = barTheme.topOf(root)
    }
    onParentChanged: Qt.callLater(findBar)
    Timer {
        interval: 1000
        running: true
        onTriggered: root.findBar()
    }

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

    // How many updates the last check found (Software Update writes it down), shown beside
    // "Software Update…" like the Mac's badge. Read each time the Airly menu opens.
    property int updateCount: 0
    P5Support.DataSource {
        id: updateCache
        engine: "executable"
        onNewData: (sourceName, data) => {
            let count = 0
            try {
                const found = JSON.parse(data.stdout || "{}")
                count = (found.available ? 1 : 0) + (found.apps ? found.apps.length : 0)
            } catch (error) {
                count = 0
            }
            root.updateCount = count
            disconnectSource(sourceName)
        }
    }
    // Only one panel at a time: a menu opening closes Control Centre and the others, and another
    // panel opening closes the Airly menu (the app menus close by themselves).
    Shell.OnePanel {
        open: root.expanded || root.openFor !== null
        onDismissed: root.expanded = false
    }
    onExpandedChanged: {
        if (expanded) {
            updateCache.connectSource("cat \"${XDG_CACHE_HOME:-$HOME/.cache}/airly/software-update.json\" 2>/dev/null || true")
        }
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
        id: rows
        model: tasks
        onObjectAdded: Qt.callLater(root.checkFullScreen)
        onObjectRemoved: Qt.callLater(root.checkFullScreen)
        delegate: QtObject {
            id: taskRow
            required property int index
            required property var model
            readonly property bool active: model.IsActive === true
            readonly property string name: model.AppName || ""
            readonly property string appId: model.AppId || ""
            readonly property bool fullScreen: model.IsFullScreen === true
            readonly property bool minimized: model.IsMinimized === true
            // Apps with a menu of their own publish it, and the menu bar's next widget shows it.
            readonly property string menu: (model.ApplicationMenuServiceName || "") !== "" && (model.ApplicationMenuObjectPath || "") !== ""
                                           ? model.ApplicationMenuServiceName + " " + model.ApplicationMenuObjectPath : ""

            function claim() {
                if (active) {
                    root.frontObject = taskRow
                    root.frontRow = index
                    root.frontApp = name
                    root.frontFullScreen = fullScreen
                    root.frontMenu = menu
                } else if (root.frontObject === taskRow) {
                    frontCheck.restart()
                }
            }
            onActiveChanged: claim()
            onIndexChanged: {
                if (active) {
                    claim()
                } else if (root.frontObject === taskRow) {
                    root.frontRow = index
                }
            }
            onNameChanged: if (active) claim()
            onFullScreenChanged: {
                if (active) {
                    claim()
                }
                Qt.callLater(root.checkFullScreen)
            }
            onMinimizedChanged: {
                Qt.callLater(root.checkFullScreen)
                if (root.frontObject === taskRow) {
                    frontCheck.restart()
                }
            }
            onMenuChanged: if (active) claim()
            Component.onCompleted: if (active) claim()
            Component.onDestruction: {
                if (root.frontObject === taskRow) {
                    root.frontObject = null
                    root.frontRow = -1
                    root.frontApp = ""
                    root.frontFullScreen = false
                    root.frontMenu = ""
                }
            }
        }
    }

    // The highlight behind a menu title or the logo: a capsule while its menu is open (and a
    // fainter one on hover), like the symbols on the right of the menu bar, not Plasma's square.
    component Capsule: Rectangle {
        required property var button
        radius: height / 2
        color: Qt.alpha(Kirigami.Theme.textColor, button.checked || button.down || button.open ? 0.2 : button.hovered ? 0.1 : 0)
        scale: button.down ? 0.94 : 1
        Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
        Behavior on scale { SpringAnimation { spring: 5; damping: 0.28; epsilon: 0.002 } }
    }

    compactRepresentation: RowLayout {
        spacing: 0

        // The Airly logo, which opens the Airly menu.
        PlasmaComponents.ToolButton {
            id: logo
            Layout.fillHeight: true
            readonly property bool open: false
            topInset: 3
            bottomInset: 3
            background: Capsule { button: logo }
            icon.name: "airly-os-symbolic"
            display: PlasmaComponents.AbstractButton.IconOnly
            // Room either side, so the capsule shows around the logo (which would hide one its own size).
            leftPadding: Kirigami.Units.smallSpacing + 3
            rightPadding: Kirigami.Units.smallSpacing + 3
            checkable: true
            checked: root.expanded
            onClicked: root.expanded = !root.expanded
            PlasmaComponents.ToolTip.text: i18nc("@info:tooltip", "Airly menu")
        }

        // The front app's name, bold like on a Mac; opens a small menu for that app.
        PlasmaComponents.ToolButton {
            id: appName
            Layout.fillHeight: true
            readonly property bool open: root.openFor === appName
            topInset: 3
            bottomInset: 3
            background: Capsule { button: appName }
            visible: text !== ""
            text: root.frontApp || i18nc("@label shown when no app is in front", "Desktop")
            font.weight: Font.Bold
            leftPadding: Kirigami.Units.smallSpacing + 3
            rightPadding: Kirigami.Units.smallSpacing + 3
            onClicked: root.frontRow >= 0 ? root.openMenu(appMenu, appName) : root.openMenu(desktopMenu, appName)
            Component.onCompleted: root.appTitle = appName
        }

        Repeater {
            model: root.standardMenus
            delegate: PlasmaComponents.ToolButton {
                id: menuButton
                required property string modelData
                Layout.fillHeight: true
                readonly property bool open: root.openFor === menuButton
                topInset: 3
                bottomInset: 3
                background: Capsule { button: menuButton }
                // The same room around each title as the app's own menus have.
                leftPadding: Kirigami.Units.smallSpacing + 3
                rightPadding: Kirigami.Units.smallSpacing + 3
                text: modelData === "file" ? i18nc("@title:menu", "File")
                    : modelData === "go" ? i18nc("@title:menu", "Go")
                    : modelData === "window" ? i18nc("@title:menu", "Window")
                    : i18nc("@title:menu", "Help")
                onClicked: root.openMenu(modelData === "file" ? (root.frontRow >= 0 ? fileMenu : desktopFileMenu)
                                         : modelData === "go" ? goMenu
                                         : modelData === "window" ? windowMenu : helpMenu, menuButton)
            }
        }
    }

    PlasmaExtras.Menu {
        id: appMenu
        visualParent: root.compactRepresentationItem
        // The Terminal's own setting, where the Mac's Terminal has it too: in its app menu.
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu how see-through the Terminal's background is", "Transparency…")
            visible: root.frontAppId === "org.kde.konsole"
            onClicked: Qt.callLater(root.openTerminalTransparency)
        }
        PlasmaExtras.MenuItem {
            separator: true
            visible: root.frontAppId === "org.kde.konsole"
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu %1 is an app name", "Hide %1", root.frontApp)
            enabled: root.frontRow >= 0
            onClicked: tasks.requestToggleMinimized(tasks.makeModelIndex(root.frontRow))
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Hide Others")
            enabled: root.frontRow >= 0
            onClicked: root.hideOthers(true)
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Show All")
            onClicked: root.hideOthers(false)
        }
        PlasmaExtras.MenuItem { separator: true }
        PlasmaExtras.MenuItem {
            text: root.frontFullScreen ? i18nc("@action:inmenu", "Exit Full Screen") : i18nc("@action:inmenu", "Enter Full Screen")
            icon: root.frontFullScreen ? "view-restore" : "view-fullscreen"
            enabled: root.frontRow >= 0
            // The same as Ctrl+Meta+F and the green button (KWin script airly-fullscreen).
            onClicked: root.run("busctl --user call org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component invokeShortcut s 'Airly Full Screen'")
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu %1 is an app name", "Quit %1", root.frontApp)
            icon: "application-exit"
            enabled: root.frontRow >= 0
            // The same as Alt+Q (KWin script airly-quit): every window of the app closes.
            onClicked: root.run("busctl --user call org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component invokeShortcut s 'Airly Quit App'")
        }
    }

    // Terminal > Transparency...: how see-through the Terminal's background is, on a slider in a
    // popup under the app's name. The glass effect draws the Terminal's background at that level
    // (its TerminalOpacity), so every open Terminal window follows as it moves. Until a level is
    // picked it goes with Liquid Clear (80 % solid at its default). Read again each time it opens.
    property Item appTitle: null
    readonly property string glassConfig: "--file kwinrc --group Effect-airly_glass"
    function openTerminalTransparency() {
        terminalLevel.connectSource("kreadconfig6 " + glassConfig + " --key TerminalOpacity --default -1; kreadconfig6 "
                                    + glassConfig + " --key WindowClarity --default 50 # " + Date.now())
        terminalPanel.visualParent = appTitle
        terminalPanel.visible = true
    }
    P5Support.DataSource {
        id: terminalLevel
        engine: "executable"
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName)
            const [opacity, clarity] = (data.stdout || "").trim().split("\n").map(Number)
            const level = opacity >= 0 ? (1 - opacity) * 100 : (clarity || 0) * 0.4
            if (!isNaN(level)) {
                terminalSlider.value = Math.round(level / 5) * 5
            }
        }
    }
    Timer {
        id: terminalApply
        interval: 120
        onTriggered: root.run("kwriteconfig6 " + root.glassConfig + " --key TerminalOpacity "
                              + (1 - Math.round(terminalSlider.value) / 100).toFixed(2)
                              + " && busctl --user call org.kde.KWin /Effects org.kde.kwin.Effects reconfigureEffect s airly_glass")
    }
    PlasmaCore.Dialog {
        id: terminalPanel
        location: Plasmoid.location
        type: PlasmaCore.Dialog.PopupMenu
        hideOnWindowDeactivate: true
        flags: Qt.WindowStaysOnTopHint
        mainItem: ColumnLayout {
            width: Kirigami.Units.gridUnit * 15
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Theme.colorSet: Kirigami.Theme.Window
            Kirigami.Theme.inherit: false
            Keys.onEscapePressed: terminalPanel.visible = false
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: i18nc("@title", "Terminal Transparency")
                font.weight: Font.DemiBold
            }
            RowLayout {
                Layout.fillWidth: true
                PlasmaComponents.Label {
                    text: i18nc("@label:slider the Terminal's background, not see-through", "Solid")
                    opacity: 0.7
                }
                PlasmaComponents.Slider {
                    id: terminalSlider
                    Layout.fillWidth: true
                    from: 0
                    to: 90
                    stepSize: 5
                    onMoved: terminalApply.restart()
                    Accessible.name: i18nc("@label:slider", "Terminal transparency")
                }
                PlasmaComponents.Label {
                    text: i18nc("@label:slider the Terminal's background, see-through", "Clear")
                    opacity: 0.7
                }
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: i18nc("@info %1 is a number", "%1% see-through", Math.round(terminalSlider.value))
                font: Kirigami.Theme.smallFont
                opacity: 0.7
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }

    // With no app in front: the desktop's own menu.
    PlasmaExtras.Menu {
        id: desktopMenu
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Show All")
            onClicked: root.hideOthers(false)
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Change Wallpaper…")
            onClicked: root.run("systemsettings kcm_wallpaper")
        }
    }

    // File, Go, Window and Help, for apps without menus of their own and for the desktop.
    PlasmaExtras.Menu {
        id: fileMenu
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "New Window")
            onClicked: tasks.requestNewInstance(root.frontIndex())
        }
        PlasmaExtras.MenuItem { separator: true }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Close Window")
            onClicked: tasks.requestClose(root.frontIndex())
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu %1 is an app name", "Quit %1", root.frontApp)
            onClicked: root.shortcut("kwin", "Airly Quit App")
        }
    }
    PlasmaExtras.Menu {
        id: desktopFileMenu
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "New Files Window")
            onClicked: root.run("dolphin --new-window")
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Open Launchpad")
            onClicked: root.run("busctl --user call org.airlyos.Dock /Dock org.airlyos.Dock toggleLaunchpad")
        }
    }
    PlasmaExtras.Menu {
        id: goMenu
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Home")
            onClicked: root.run("dolphin --new-window ~")
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Desktop")
            onClicked: root.run("dolphin --new-window \"$(xdg-user-dir DESKTOP)\"")
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Documents")
            onClicked: root.run("dolphin --new-window \"$(xdg-user-dir DOCUMENTS)\"")
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Downloads")
            onClicked: root.run("dolphin --new-window \"$(xdg-user-dir DOWNLOAD)\"")
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Applications")
            onClicked: root.run("busctl --user call org.airlyos.Dock /Dock org.airlyos.Dock toggleLaunchpad")
        }
        PlasmaExtras.MenuItem { separator: true }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Trash")
            onClicked: root.run("dolphin --new-window trash:/")
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Network")
            onClicked: root.run("dolphin --new-window remote:/")
        }
    }
    PlasmaExtras.Menu {
        id: windowMenu
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Minimise")
            enabled: root.frontRow >= 0
            onClicked: tasks.requestToggleMinimized(root.frontIndex())
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Zoom")
            enabled: root.frontRow >= 0
            onClicked: tasks.requestToggleMaximized(root.frontIndex())
        }
        PlasmaExtras.MenuItem {
            text: root.frontFullScreen ? i18nc("@action:inmenu", "Exit Full Screen") : i18nc("@action:inmenu", "Enter Full Screen")
            enabled: root.frontRow >= 0
            onClicked: root.shortcut("kwin", "Airly Full Screen")
        }
        PlasmaExtras.MenuItem { separator: true }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Show All Windows")
            enabled: root.frontRow >= 0
            onClicked: root.shortcut("kwin", "ExposeClass")
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Mission Control")
            onClicked: root.shortcut("kwin", "Overview")
        }
    }
    PlasmaExtras.Menu {
        id: helpMenu
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Search…")
            onClicked: root.shortcut("plasmashell", "activate application launcher")
        }
        PlasmaExtras.MenuItem { separator: true }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Keyboard Shortcuts…")
            onClicked: root.run("systemsettings kcm_keys")
        }
        PlasmaExtras.MenuItem {
            text: i18nc("@action:inmenu", "Trackpad Gestures…")
            onClicked: root.run("systemsettings kcm_airly_gestures")
        }
    }

    // One row of the Airly menu: a label and, optionally, its shortcut. Text only, like a Mac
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
            text: i18nc("@action:inmenu", "Software Update…")
            icon.name: "system-software-update"
            shortcut: root.updateCount > 0 ? i18ncp("@info beside a menu item", "%1 update", "%1 updates", root.updateCount) : ""
            onClicked: root.run("systemsettings kcm_airly_update")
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
