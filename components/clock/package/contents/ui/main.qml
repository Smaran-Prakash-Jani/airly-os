// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// The menu bar's clock and the notifications, like macOS Tahoe's.
//  - The clock: "Fri 11 Dec 20:11", in the menu's type, on the right end of the menu bar.
//  - Banners: a new notification slides in from the right edge as a pane of glass under the menu
//    bar, newest on top. It stays while the pointer is over it and leaves after a few seconds
//    (Plasma's setting), to wait in Notification Centre. A swipe to the right sends it there at
//    once; the close button on its corner clears it.
//  - Notification Centre: a click on the clock slides in a column of glass on the right:
//    notifications stacked by app (a click on a stack opens it), then widgets: the calendar,
//    weather, what's playing, tasks, battery and the system (CentreWidgets.qml), with Edit Widgets.
// It is Plasma's notification service underneath (org.kde.notificationmanager): Do Not Disturb
// (Focus in Control Centre), the apps' settings in System Settings and their sounds all apply.
// Plasma's own notifications item is not in the menu bar, so this is the only one showing them.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Window
import org.kde.kcmutils as KCMUtils
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.notificationmanager as NotificationManager
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.airlyos.shell as Shell

PlasmoidItem {
    id: root

    property date now: new Date()
    // Notification Centre is open.
    property bool open: false
    property real closedAt: 0
    property Item button: null
    // How many banners have their reply field open (they need the keyboard then).
    property int replying: 0

    readonly property real cardWidth: Kirigami.Units.gridUnit * 19
    readonly property real gap: Math.round(Kirigami.Units.gridUnit * 0.6)
    readonly property string clockText: Qt.locale().toString(now, "ddd d MMM") + "  " + Qt.locale().toString(now, Qt.locale().timeFormat(Locale.ShortFormat))

    // Do Not Disturb, decided the way Plasma's notifications decide it.
    readonly property bool inhibited: {
        if (!NotificationManager.Server.valid) {
            return false
        }
        const until = notificationSettings.notificationsInhibitedUntil
        return (until && !isNaN(until.getTime()) && root.now.getTime() < until.getTime())
            || notificationSettings.notificationsInhibitedByApplication
            || (notificationSettings.inhibitNotificationsWhenScreensMirrored && notificationSettings.screensMirrored)
            || (notificationSettings.inhibitNotificationsWhenFullscreen && notificationSettings.fullscreenFocused)
    }

    // The screen of the menu bar this clock is in.
    readonly property var barScreen: {
        const screens = Qt.application.screens
        const name = root.button ? root.button.screenName : ""
        for (let i = 0; i < screens.length; ++i) {
            if (screens[i].name === name) {
                return screens[i]
            }
        }
        return screens[0]
    }

    function openSettings(module) {
        root.open = false
        KCMUtils.KCMLauncher.openSystemSettings(module)
    }

    // Clear All: everything but file copies and downloads still running.
    function clearAll() {
        historyModel.clear(NotificationManager.Notifications.ClearExpired)
        for (let i = historyModel.count - 1; i >= 0; --i) {
            const idx = historyModel.index(i, 0)
            if (historyModel.data(idx, NotificationManager.Notifications.TypeRole) === NotificationManager.Notifications.NotificationType
                    && historyModel.data(idx, NotificationManager.Notifications.IsGroupRole) !== true) {
                historyModel.close(idx)
            }
        }
    }

    // Like a Mac's: while Notification Centre is open, banners go straight into it.
    function bannersIntoCentre() {
        for (let i = bannerModel.count - 1; i >= 0; --i) {
            const idx = bannerModel.index(i, 0)
            if (bannerModel.data(idx, NotificationManager.Notifications.TransientRole) === true) {
                bannerModel.close(idx)
            } else {
                bannerModel.expire(idx)
            }
        }
    }

    onOpenChanged: {
        if (open) {
            bannersIntoCentre()
            historyModel.collapseAllGroups()
        } else {
            historyModel.lastRead = new Date()
        }
    }

    preferredRepresentation: compactRepresentation
    Plasmoid.icon: "preferences-system-time"
    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    toolTipMainText: Qt.locale().toString(now, Qt.locale().dateFormat(Locale.LongFormat))
    toolTipSubText: ""

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: i18nc("@action:inmenu", "Adjust Date and Time…")
            icon.name: "clock"
            onTriggered: root.openSettings("kcm_clock")
        },
        PlasmaCore.Action {
            text: i18nc("@action:inmenu", "Notification Settings…")
            icon.name: "preferences-desktop-notification-bell"
            onTriggered: root.openSettings("kcm_notifications")
        }
    ]

    // Plasma's own popup is never shown (Plasma needs one to show the clock at all): asked to
    // expand (its shortcut, say), it opens Notification Centre instead.
    fullRepresentation: Item {}
    onExpandedChanged: {
        if (root.expanded) {
            Qt.callLater(() => root.expanded = false)
            root.open = !root.open
        }
    }

    // Only one panel at a time: another one opening closes this one, at once instead of fading
    // away: a window that goes later would take the keyboard with it, and the new menu would close.
    property bool replaced: false
    Shell.OnePanel {
        open: root.open
        onOpenChanged: if (open) root.replaced = false
        onDismissed: {
            root.replaced = true
            root.open = false
        }
    }

    // The clock turns over on the minute, also straight after the computer wakes up.
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            const time = new Date()
            if (time.getMinutes() !== root.now.getMinutes() || Math.abs(time.getTime() - root.now.getTime()) >= 60000) {
                root.now = time
            }
        }
    }

    NotificationManager.Settings {
        id: notificationSettings
        live: true
    }

    // What comes in as a banner: what hasn't timed out, been put away or blocked from popping up.
    NotificationManager.Notifications {
        id: bannerModel
        limit: 3
        showExpired: false
        showDismissed: false
        showAddedDuringInhibition: false
        showNotifications: true
        showJobs: false
        blacklistedDesktopEntries: notificationSettings.popupBlacklistedApplications
        blacklistedNotifyRcNames: notificationSettings.popupBlacklistedServices
        whitelistedDesktopEntries: root.inhibited ? notificationSettings.doNotDisturbPopupWhitelistedApplications : []
        whitelistedNotifyRcNames: root.inhibited ? notificationSettings.doNotDisturbPopupWhitelistedServices : []
        sortMode: NotificationManager.Notifications.SortByDate
        sortOrder: Qt.DescendingOrder
        groupMode: NotificationManager.Notifications.GroupDisabled
        window: banners
        urgencies: {
            let urgencies = 0
            if (!root.inhibited || notificationSettings.criticalPopupsInDoNotDisturbMode) {
                urgencies |= NotificationManager.Notifications.CriticalUrgency
            }
            if (!root.inhibited) {
                urgencies |= NotificationManager.Notifications.NormalUrgency
                if (notificationSettings.lowPriorityPopups) {
                    urgencies |= NotificationManager.Notifications.LowUrgency
                }
            }
            return urgencies
        }
    }

    // A notification's sound when it comes in (Plasma leaves that to whoever shows it), also
    // while Notification Centre is open, where it then goes straight in.
    Connections {
        target: bannerModel
        function onRowsInserted(parent, first, last) {
            for (let row = first; row <= last; ++row) {
                bannerModel.playSoundHint(bannerModel.index(row, 0))
            }
            if (root.open) {
                Qt.callLater(root.bannersIntoCentre)
            }
        }
    }

    // Notification Centre: everything kept, stacked by app, a stack showing its newest.
    NotificationManager.Notifications {
        id: historyModel
        showExpired: true
        showDismissed: true
        showNotifications: true
        showJobs: notificationSettings.jobsInNotifications
        sortMode: NotificationManager.Notifications.SortByTypeAndUrgency
        groupMode: NotificationManager.Notifications.GroupApplicationsFlat
        groupLimit: 1
        expandUnread: false
        blacklistedDesktopEntries: notificationSettings.historyBlacklistedApplications
        blacklistedNotifyRcNames: notificationSettings.historyBlacklistedServices
        window: centre
        urgencies: NotificationManager.Notifications.CriticalUrgency | NotificationManager.Notifications.NormalUrgency
            | (notificationSettings.lowPriorityHistory ? NotificationManager.Notifications.LowUrgency : 0)
    }

    // The clock in the menu bar; on a capsule of glass while Notification Centre is open.
    compactRepresentation: MouseArea {
        id: compact
        // Where Notification Centre and the banners open: this clock's screen, below its bar.
        readonly property string screenName: Screen.name
        readonly property real barHeight: Window.height
        Layout.preferredWidth: label.implicitWidth + Kirigami.Units.largeSpacing * 2
        Layout.fillHeight: true
        hoverEnabled: true
        onClicked: {
            if (!root.open && Date.now() - root.closedAt < 400) {
                return
            }
            root.open = !root.open
        }
        Component.onCompleted: root.button = compact
        Accessible.role: Accessible.Button
        Accessible.name: root.clockText

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 3
            anchors.bottomMargin: 3
            radius: height / 2
            color: Qt.alpha(Kirigami.Theme.textColor, root.open || compact.pressed ? 0.2 : compact.containsMouse ? 0.1 : 0)
            Behavior on color {
                ColorAnimation {
                    duration: Kirigami.Units.shortDuration
                }
            }
        }
        Text {
            id: label
            anchors.centerIn: parent
            text: root.clockText
            color: Kirigami.Theme.textColor
            // The same type as the menus.
            font.family: "Inter"
            font.pointSize: 10
            font.features: {
                "tnum": 1
            }
        }
    }

    // The banners: a see-through strip down the right of the screen, always there and always one
    // size (resizing a layer window as banners come and go sometimes left it blank); only the
    // banners in it take the pointer, everything else in it lets clicks through.
    Window {
        id: banners
        // Shown once made, so it is a layer window from the start.
        property bool made: false
        Component.onCompleted: made = true

        readonly property bool wanted: made && !root.open
        visible: wanted
        // The system closes it when the display it is on goes away (a monitor unplugged or switched
        // off, a visit to a text console): it opens again with the next real display, or no
        // banner would show from then on. (Without one Qt has a nameless stand-in.)
        Timer {
            interval: 400
            repeat: true
            running: banners.wanted && !banners.visible
            onTriggered: {
                const screens = Qt.application.screens
                for (let i = 0; i < screens.length; ++i) {
                    if (screens[i].name !== "") {
                        banners.visible = Qt.binding(() => banners.wanted)
                        return
                    }
                }
            }
        }
        color: "transparent"
        screen: root.barScreen
        width: root.cardWidth + root.gap * 2
        height: Math.round((screen ? screen.height : 800) * 0.8)
        LayerShell.Window.scope: "airly-notification-banners"
        LayerShell.Window.layer: LayerShell.Window.LayerOverlay
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorRight
        LayerShell.Window.keyboardInteractivity: root.replying > 0 ? LayerShell.Window.KeyboardInteractivityOnDemand : LayerShell.Window.KeyboardInteractivityNone

        Shell.InputMask {
            window: banners
            rect: bannerList.count > 0 ? Qt.rect(0, 0, banners.width, bannerList.y + bannerList.contentHeight + root.gap) : Qt.rect(0, 0, 0, 0)
        }

        ListView {
            id: bannerList
            x: root.gap
            y: root.gap
            width: root.cardWidth
            height: contentHeight
            interactive: false
            spacing: root.gap
            model: bannerModel

            delegate: NotificationCard {
                id: banner
                required property int index
                required property var model

                // Time out after Plasma's popup time unless the app asks otherwise; urgent ones stay.
                readonly property int timeout: {
                    if (model.urgency === NotificationManager.Notifications.CriticalUrgency) {
                        return 0
                    }
                    return model.timeout > 0 ? model.timeout : model.timeout === 0 ? 0 : notificationSettings.popupTimeout
                }

                width: root.cardWidth
                summary: model.summary || ""
                body: model.body || ""
                appName: model.applicationName || ""
                appIcon: model.applicationIconName || ""
                image: model.image
                iconName: model.iconName || ""
                time: model.updated && !isNaN(model.updated.getTime()) ? model.updated : model.created
                actionNames: model.actionNames || []
                actionLabels: model.actionLabels || []
                hasReplyAction: model.hasReplyAction === true
                replyLabel: model.replyActionLabel || ""
                replyPlaceholder: model.replyPlaceholderText || ""
                replySubmitText: model.replySubmitButtonText || ""
                closable: model.closable !== false
                bodyLines: 3
                now: root.now.getTime()

                onReplyingChanged: root.replying += replying ? 1 : -1
                Component.onDestruction: {
                    if (replying) {
                        root.replying -= 1
                    }
                }
                // An app that updates its notification (a download, a call) starts its time again.
                onTimeChanged: timer.restart()

                Timer {
                    id: timer
                    interval: Math.max(1, banner.timeout)
                    running: banner.timeout > 0 && !banner.hovered && !banner.replying
                    onTriggered: {
                        const idx = bannerModel.index(banner.index, 0)
                        if (banner.model.transient) {
                            bannerModel.close(idx)
                        } else {
                            bannerModel.expire(idx)
                        }
                    }
                }

                onActivated: {
                    const idx = bannerModel.index(index, 0)
                    if (model.hasDefaultAction) {
                        bannerModel.invokeDefaultAction(idx, NotificationManager.Notifications.Close)
                    } else {
                        bannerModel.expire(idx)
                    }
                }
                onCloseRequested: bannerModel.close(bannerModel.index(index, 0))
                onSwiped: bannerModel.expire(bannerModel.index(index, 0))
                onActionInvoked: name => bannerModel.invokeAction(bannerModel.index(index, 0), name, NotificationManager.Notifications.Close)
                onReplied: text => bannerModel.reply(bannerModel.index(index, 0), text, NotificationManager.Notifications.Close)
            }

            add: Transition {
                NumberAnimation {
                    property: "x"
                    from: banners.width
                    to: 0
                    duration: 420
                    easing.type: Easing.OutBack
                    easing.overshoot: 0.7
                }
            }
            remove: Transition {
                NumberAnimation {
                    property: "x"
                    to: banners.width
                    duration: 220
                    easing.type: Easing.InCubic
                }
            }
            displaced: Transition {
                NumberAnimation {
                    property: "y"
                    duration: 260
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    // Notification Centre: a see-through window under the menu bar; the column of glass slides in
    // from the right. A click beside it, or Escape, closes it.
    Window {
        id: centre
        readonly property real barHeight: root.button && root.button.barHeight > 0 ? root.button.barHeight : Kirigami.Units.gridUnit * 1.75

        visible: root.open || (slide.running && !root.replaced)
        color: "transparent"
        screen: root.barScreen
        width: screen ? screen.width : 1280
        height: screen ? screen.height - barHeight : 800
        LayerShell.Window.scope: "airly-notification-centre"
        LayerShell.Window.layer: LayerShell.Window.LayerTop
        LayerShell.Window.anchors: LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand

        onVisibleChanged: if (visible) requestActivate()
        onActiveChanged: {
            if (!active && root.open) {
                root.closedAt = Date.now()
                root.open = false
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.open = false
        }

        Item {
            id: column
            focus: true
            Keys.onEscapePressed: root.open = false
            width: root.cardWidth
            height: parent.height
            x: root.open ? centre.width - width - root.gap : centre.width + root.gap
            Behavior on x {
                NumberAnimation {
                    id: slide
                    duration: root.open ? 380 : 220
                    easing.type: root.open ? Easing.OutCubic : Easing.InCubic
                }
            }

            // Clicks between the cards don't close Notification Centre.
            MouseArea {
                anchors.fill: parent
            }

            // No clip: what scrolls up goes under the menu bar, out of the window, glass and all.
            Flickable {
                anchors.fill: parent
                contentHeight: stack.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: stack
                    width: parent.width
                    topPadding: root.gap
                    bottomPadding: root.gap
                    spacing: root.gap

                    // Clear All, at the top right of the notifications.
                    Item {
                        width: parent.width
                        height: clear.implicitHeight
                        visible: list.count > 0
                        QQC2.AbstractButton {
                            id: clear
                            anchors.right: parent.right
                            implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.5)
                            implicitWidth: clearLabel.implicitWidth + Kirigami.Units.largeSpacing * 2
                            hoverEnabled: true
                            onClicked: root.clearAll()
                            background: Item {
                                Shell.GlassArea {
                                    anchors.fill: parent
                                    radius: height / 2
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    radius: height / 2
                                    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
                                    color: dark ? Qt.rgba(1, 1, 1, clear.hovered ? 0.15 : 0.08) : Qt.rgba(1, 1, 1, clear.hovered ? 0.52 : 0.4)
                                }
                            }
                            contentItem: Text {
                                id: clearLabel
                                text: i18nc("@action:button remove every notification", "Clear All")
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                color: Kirigami.Theme.textColor
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                font.weight: Font.Medium
                            }
                        }
                    }

                    ListView {
                        id: list
                        width: parent.width
                        height: contentHeight
                        interactive: false
                        model: historyModel
                        delegate: CentreRow {}

                        remove: Transition {
                            NumberAnimation {
                                property: "x"
                                to: root.cardWidth * 1.3
                                duration: 200
                                easing.type: Easing.InCubic
                            }
                        }
                        displaced: Transition {
                            NumberAnimation {
                                property: "y"
                                duration: 260
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    // The calendar and the other widgets, with Edit Widgets under them.
                    CentreWidgets {
                        width: parent.width
                        now: root.now
                        open: root.open
                        gap: root.gap
                    }
                }
            }
        }
    }

    // One row of Notification Centre: an app's stack header (only while its stack is open), or a
    // notification; the newest of a closed stack shows the stack's other cards peeking under it.
    component CentreRow: Item {
        id: row
        required property int index
        required property var model

        readonly property bool isGroup: model.isGroup === true
        readonly property bool inGroup: model.isInGroup === true
        readonly property bool isJob: model.type === NotificationManager.Notifications.JobType
        // The stack this notification is in: a notification in a stack carries the stack's size
        // and whether it is open.
        readonly property bool stackOpen: inGroup && model.isGroupExpanded === true
        readonly property int stackCount: inGroup ? (model.groupChildrenCount || 0) : 0
        readonly property bool shown: isGroup ? model.isGroupExpanded === true : true

        function idx() {
            return historyModel.index(row.index, 0)
        }
        // A stack's header row comes just before its notifications.
        function openStack() {
            for (let r = row.index - 1; r >= 0; --r) {
                const header = historyModel.index(r, 0)
                if (historyModel.data(header, NotificationManager.Notifications.IsGroupRole) === true) {
                    historyModel.setData(header, true, NotificationManager.Notifications.IsGroupExpandedRole)
                    return
                }
            }
        }

        width: ListView.view ? ListView.view.width : root.cardWidth
        height: shown ? (isGroup ? header.height : card.implicitHeight) + root.gap : 0
        visible: shown

        // An open stack's header: the app, Show Less, and a button clearing the stack.
        RowLayout {
            id: header
            visible: row.isGroup
            width: parent.width
            height: Math.round(Kirigami.Units.gridUnit * 1.6)
            spacing: Kirigami.Units.smallSpacing
            Text {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.smallSpacing
                text: row.model.applicationName || ""
                elide: Text.ElideRight
                color: Kirigami.Theme.textColor
                font.weight: Font.Bold
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.1
            }
            HeaderButton {
                text: i18nc("@action:button close an opened stack of notifications", "Show Less")
                onClicked: row.model.isGroupExpanded = false
            }
            HeaderButton {
                iconName: "window-close-symbolic"
                Accessible.name: i18nc("@action:button", "Clear these notifications")
                onClicked: historyModel.close(row.idx())
            }
        }

        NotificationCard {
            id: card
            visible: !row.isGroup
            width: parent.width
            summary: row.model.summary || ""
            body: row.model.body || ""
            appName: row.model.applicationName || ""
            appIcon: row.model.applicationIconName || ""
            image: row.model.image
            iconName: row.model.iconName || ""
            time: row.model.updated && !isNaN(row.model.updated.getTime()) ? row.model.updated : row.model.created
            actionNames: row.model.actionNames || []
            actionLabels: row.model.actionLabels || []
            hasReplyAction: row.model.hasReplyAction === true
            replyLabel: row.model.replyActionLabel || ""
            replyPlaceholder: row.model.replyPlaceholderText || ""
            replySubmitText: row.model.replySubmitButtonText || ""
            closable: row.isJob ? row.model.killable === true : row.model.closable !== false
            isJob: row.isJob
            percentage: row.model.percentage || 0
            jobText: row.model.body || ""
            peeks: row.inGroup && !row.stackOpen ? Math.min(2, Math.max(0, row.stackCount - 1)) : 0
            now: root.now.getTime()

            onActivated: {
                if (row.inGroup && !row.stackOpen) {
                    row.openStack()
                } else if (row.model.hasDefaultAction) {
                    historyModel.invokeDefaultAction(row.idx(), NotificationManager.Notifications.Close)
                    root.open = false
                }
            }
            onCloseRequested: row.isJob ? historyModel.killJob(row.idx()) : historyModel.close(row.idx())
            onSwiped: row.isJob ? historyModel.killJob(row.idx()) : historyModel.close(row.idx())
            onActionInvoked: name => {
                historyModel.invokeAction(row.idx(), name, NotificationManager.Notifications.Close)
                root.open = false
            }
            onReplied: text => historyModel.reply(row.idx(), text, NotificationManager.Notifications.Close)
        }
    }

    component HeaderButton: QQC2.AbstractButton {
        id: headerButton
        // A symbol instead of words (the close button).
        property string iconName
        implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.4)
        implicitWidth: iconName ? implicitHeight : headerLabel.implicitWidth + Kirigami.Units.largeSpacing * 2
        hoverEnabled: true
        background: Item {
            Shell.GlassArea {
                anchors.fill: parent
                radius: height / 2
            }
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
                color: dark ? Qt.rgba(1, 1, 1, headerButton.hovered ? 0.15 : 0.08) : Qt.rgba(1, 1, 1, headerButton.hovered ? 0.52 : 0.4)
            }
        }
        contentItem: Item {
            Text {
                id: headerLabel
                anchors.fill: parent
                visible: !headerButton.iconName
                text: headerButton.text
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                color: Kirigami.Theme.textColor
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                font.weight: Font.Medium
            }
            Kirigami.Icon {
                anchors.centerIn: parent
                width: Math.round(parent.height * 0.55)
                height: width
                visible: headerButton.iconName !== ""
                source: headerButton.iconName
                isMask: true
                color: Qt.alpha(Kirigami.Theme.textColor, 0.8)
            }
        }
    }
}
