// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// One notification as a pane of glass, like macOS Tahoe's: the app's icon on the left, the title in
// bold over the text, and when it came on the right. A picture the app sent (a contact's photo, a
// screenshot) sits at the far right. Hovering shows a close button on the top-left corner and the
// notification's buttons; Reply opens a field under the text. A swipe to the right puts it away.
// In a collapsed stack (Notification Centre) up to two cards peek out under it.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.airlyos.shell as Shell

Item {
    id: card

    // What it shows: the notification model's roles.
    property string summary
    property string body
    property string appName
    property string appIcon
    property var image
    property string iconName
    property var time
    property var actionNames: []
    property var actionLabels: []
    property bool hasReplyAction: false
    property string replyLabel
    property string replyPlaceholder
    property string replySubmitText
    property bool closable: true
    property bool isJob: false
    property int percentage: 0
    property string jobText
    // Cards peeking out under this one: the rest of a collapsed stack.
    property int peeks: 0
    // Lines of text shown before it is cut short with "…".
    property int bodyLines: 4
    // The buttons show while the pointer is over the card (and always while replying).
    readonly property bool showButtons: (hovered || replying) && (actionNames.length > 0 || hasReplyAction)
    // The current time, for "5m ago"; the owner ticks it.
    property real now: Date.now()

    readonly property bool hovered: hover.hovered
    property bool replying: false

    signal activated
    signal closeRequested
    signal swiped
    signal actionInvoked(string name)
    signal replied(string text)

    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    readonly property real radius: Math.round(Kirigami.Units.gridUnit * 1.15)
    readonly property real padding: Math.round(Kirigami.Units.gridUnit * 0.7)
    readonly property real peekStep: Math.round(Kirigami.Units.gridUnit * 0.45)
    readonly property color faint: Qt.alpha(Kirigami.Theme.textColor, 0.6)
    // A picture the app sent (a photo, a screenshot: an image, or a file) shows at the right; an
    // icon name stands in for the app's icon when the app has none of its own.
    readonly property bool iconIsFile: iconName.startsWith("/") || iconName.startsWith("file:")
    readonly property var picture: image ? image : (iconIsFile ? iconName : "")
    readonly property string leftIcon: appIcon || (!iconIsFile && iconName) || "preferences-desktop-notification-bell"

    implicitWidth: Kirigami.Units.gridUnit * 19
    implicitHeight: pane.height + peeks * peekStep

    function ago(t) {
        if (!t || isNaN(t.getTime())) {
            return ""
        }
        const seconds = (card.now - t.getTime()) / 1000
        if (seconds < 60) {
            return i18nc("@label notification time", "now")
        }
        if (seconds < 3600) {
            return i18nc("@label notification time, in minutes", "%1m ago", Math.floor(seconds / 60))
        }
        const today = new Date(card.now)
        if (t.toDateString() === today.toDateString()) {
            return Qt.formatTime(t, Qt.locale().timeFormat(Locale.ShortFormat))
        }
        const yesterday = new Date(card.now - 86400000)
        if (t.toDateString() === yesterday.toDateString()) {
            return i18nc("@label notification time", "Yesterday")
        }
        return Qt.formatDate(t, Qt.locale().dateFormat(Locale.ShortFormat))
    }

    function sendReply() {
        if (replyField.text.length > 0) {
            card.replied(replyField.text)
            replyField.text = ""
            card.replying = false
        }
    }

    // The rest of a collapsed stack: the bottom edges of up to two more cards under this one, each
    // showing only below the card in front of it (the cards are see-through).
    Repeater {
        model: card.peeks
        Item {
            required property int index
            x: pane.x + pane.width * (index + 1) * 0.035
            width: pane.width * (1 - (index + 1) * 0.07)
            y: pane.height + index * card.peekStep
            height: card.peekStep
            clip: true
            Rectangle {
                width: parent.width
                height: card.radius * 2
                y: parent.height - height
                radius: card.radius
                color: card.dark ? Qt.rgba(0.24, 0.24, 0.27, 0.62 - parent.index * 0.17) : Qt.rgba(1, 1, 1, 0.62 - parent.index * 0.17)
                border.width: 1 / Screen.devicePixelRatio
                border.color: card.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.07)
            }
        }
    }

    Item {
        id: pane
        width: card.width
        height: content.implicitHeight + card.padding * 2
        Behavior on height {
            NumberAnimation {
                duration: Kirigami.Units.shortDuration
                easing.type: Easing.OutCubic
            }
        }

        // Back to its place, or off to the right and away, when a swipe ends.
        NumberAnimation {
            id: settle
            target: pane
            property: "x"
            duration: 200
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            id: away
            target: pane
            property: "x"
            to: card.width * 1.3
            duration: 180
            easing.type: Easing.InCubic
            onFinished: card.swiped()
        }

        Shell.GlassArea {
            anchors.fill: parent
            radius: card.radius
        }
        Rectangle {
            anchors.fill: parent
            radius: card.radius
            color: card.dark ? Qt.rgba(1, 1, 1, card.hovered ? 0.13 : 0.08) : Qt.rgba(1, 1, 1, card.hovered ? 0.52 : 0.4)
            Behavior on color {
                ColorAnimation {
                    duration: Kirigami.Units.shortDuration
                }
            }
        }

        HoverHandler {
            id: hover
        }
        TapHandler {
            onTapped: card.activated()
        }
        DragHandler {
            id: drag
            target: pane
            yAxis.enabled: false
            xAxis.minimum: 0
            onActiveChanged: {
                if (active) {
                    settle.stop()
                } else if (pane.x > pane.width * 0.3) {
                    away.start()
                } else {
                    settle.to = 0
                    settle.start()
                }
            }
        }

        RowLayout {
            id: content
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: card.padding
            }
            spacing: Math.round(Kirigami.Units.gridUnit * 0.55)

            Kirigami.Icon {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: Math.round(Kirigami.Units.gridUnit * 2)
                Layout.preferredHeight: Layout.preferredWidth
                source: card.leftIcon
                roundToIconSize: false
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                spacing: Math.round(Kirigami.Units.smallSpacing / 2)

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    Text {
                        Layout.fillWidth: true
                        text: card.summary || card.appName
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        color: Kirigami.Theme.textColor
                        font.weight: Font.DemiBold
                    }
                    Text {
                        text: card.isJob ? "" : card.ago(card.time)
                        color: card.faint
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: card.isJob ? card.jobText : card.body
                    textFormat: card.isJob ? Text.PlainText : Text.StyledText
                    wrapMode: Text.Wrap
                    maximumLineCount: card.bodyLines
                    elide: Text.ElideRight
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.85)
                    linkColor: Kirigami.Theme.linkColor
                    onLinkActivated: link => Qt.openUrlExternally(link)
                }
                // A file copy or download: how far it has got.
                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.smallSpacing
                    visible: card.isJob
                    height: Math.round(Kirigami.Units.smallSpacing * 1.2)
                    radius: height / 2
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.15)
                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(100, card.percentage)) / 100
                        height: parent.height
                        radius: height / 2
                        color: Kirigami.Theme.highlightColor
                        Behavior on width {
                            NumberAnimation {
                                duration: Kirigami.Units.longDuration
                            }
                        }
                    }
                }

                // The notification's buttons, like a Mac's: capsules under the text.
                Flow {
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.smallSpacing
                    visible: card.showButtons && !card.replying
                    spacing: Kirigami.Units.smallSpacing
                    Capsule {
                        visible: card.hasReplyAction
                        text: card.replyLabel || i18nc("@action:button reply to a notification", "Reply")
                        onClicked: {
                            card.replying = true
                            replyField.forceActiveFocus()
                        }
                    }
                    Repeater {
                        model: card.actionNames.length
                        Capsule {
                            required property int index
                            text: card.actionLabels[index] || ""
                            onClicked: card.actionInvoked(card.actionNames[index])
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.smallSpacing
                    visible: card.replying
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.TextField {
                        id: replyField
                        Layout.fillWidth: true
                        placeholderText: card.replyPlaceholder || i18nc("@info:placeholder", "Reply…")
                        onAccepted: card.sendReply()
                        Keys.onEscapePressed: card.replying = false
                    }
                    Capsule {
                        text: card.replySubmitText || i18nc("@action:button send a reply", "Send")
                        enabled: replyField.text.length > 0
                        onClicked: card.sendReply()
                    }
                }
            }

            Kirigami.Icon {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: Math.round(Kirigami.Units.gridUnit * 2.2)
                Layout.preferredHeight: Layout.preferredWidth
                visible: card.picture !== ""
                source: card.picture
                roundToIconSize: false
            }
        }

        // Close, on the top-left corner while the pointer is over the card, like a Mac's.
        QQC2.AbstractButton {
            id: close
            x: -Math.round(width / 3)
            y: -Math.round(height / 3)
            width: Math.round(Kirigami.Units.gridUnit * 1.15)
            height: width
            visible: card.closable && (card.hovered || close.hovered)
            onClicked: card.closeRequested()
            Accessible.name: i18nc("@action:button close a notification", "Close")
            background: Rectangle {
                radius: width / 2
                color: card.dark ? Qt.rgba(0.3, 0.3, 0.33, close.hovered ? 1 : 0.92) : Qt.rgba(0.97, 0.97, 0.98, close.hovered ? 1 : 0.92)
                border.width: 1 / Screen.devicePixelRatio
                border.color: card.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.12)
            }
            padding: Math.round(width * 0.22)
            contentItem: Kirigami.Icon {
                source: "window-close-symbolic"
                isMask: true
                color: Qt.alpha(Kirigami.Theme.textColor, 0.75)
            }
        }
    }

    component Capsule: QQC2.AbstractButton {
        id: capsule
        implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.4)
        implicitWidth: label.implicitWidth + Kirigami.Units.largeSpacing * 2
        hoverEnabled: true
        background: Rectangle {
            radius: height / 2
            color: card.dark ? Qt.rgba(1, 1, 1, capsule.down ? 0.24 : capsule.hovered ? 0.18 : 0.12) : Qt.rgba(0, 0, 0, capsule.down ? 0.14 : capsule.hovered ? 0.1 : 0.06)
        }
        contentItem: Text {
            id: label
            text: capsule.text
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: Kirigami.Theme.textColor
            opacity: capsule.enabled ? 1 : 0.5
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            font.weight: Font.Medium
        }
    }
}
