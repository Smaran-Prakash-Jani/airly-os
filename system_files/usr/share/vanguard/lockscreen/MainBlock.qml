/*
    SPDX-FileCopyrightText: 2016 David Edmundson <davidedmundson@kde.org>
    SPDX-FileCopyrightText: 2026 Vanguard OS

    SPDX-License-Identifier: LGPL-2.0-or-later
*/

// The lock screen's bottom, like macOS Tahoe's: your picture and name, and once you press a key
// or click, a glass "Enter Password" capsule with an arrow to unlock. The password handling is
// KDE's (MainBlock.qml in plasma-desktop), only the look is Vanguard's.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2

import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami
import org.kde.kscreenlocker as ScreenLocker

import org.kde.breeze.components

Item {
    id: sessionManager

    property alias passwordInputVisible: passwordLayout.visible
    readonly property alias mainPasswordBox: passwordBox
    readonly property alias passwordRow: passwordLayout
    property bool lockScreenUiVisible: false
    property alias showPassword: passwordBox.showPassword

    property var userListModel
    property Item authenticationTypeItem
    property list<Item> actionItems
    property string notificationMessage

    // The user shown: the lock screen has one.
    readonly property var user: userListModel && userListModel.count > 0 ? userListModel.get(0) : null

    /*
     * Login has been requested with the following password.
     */
    signal passwordResult(string password)
    // Something was typed while the prompt was hidden.
    signal wakeRequested()

    function startLogin() {
        const password = passwordBox.text

        // This is partly because it looks nicer, but more importantly it
        // works round a Qt bug that can trigger if the app is closed with a
        // TextField focused.
        //
        // See https://bugreports.qt.io/browse/QTBUG-55460
        loginButton.forceActiveFocus();
        passwordBox.showPassword = false;
        passwordResult(password);
    }

    // The same message again (wrong password twice, say): it pulses.
    function playHighlightAnimation() {
        highlight.restart();
    }

    // Shown while the prompt is up; the picture and name stay, like a Mac's.
    readonly property real promptOpacity: lockScreenUiVisible ? 1 : 0

    ColumnLayout {
        id: column
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.round(sessionManager.height * 0.07)
        width: Math.min(Kirigami.Units.gridUnit * 16, sessionManager.width - Kirigami.Units.gridUnit * 2)
        spacing: Kirigami.Units.smallSpacing * 2

        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Math.round(Kirigami.Units.gridUnit * 3.4)
            Layout.preferredHeight: Layout.preferredWidth
            Kirigami.Avatar {
                anchors.fill: parent
                source: sessionManager.user ? sessionManager.user.icon : ""
                name: sessionManager.user ? sessionManager.user.realName : ""
            }
            // A hairline of light around the picture.
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.45)
            }
        }

        PlasmaComponents3.Label {
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: column.width
            text: sessionManager.user ? sessionManager.user.realName : ""
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: "white"
            font.weight: Font.DemiBold
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.15
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: passwordLayout.visible ? passwordBox.implicitHeight : 0

            RowLayout {
                id: passwordLayout
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(Kirigami.Units.gridUnit * 12, parent.width)
                opacity: sessionManager.promptOpacity
                Behavior on opacity { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }

                PlasmaExtras.PasswordField {
                    id: passwordBox
                    Layout.fillWidth: true
                    implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.9)
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize
                    text: PasswordSync.password
                    color: "white"
                    placeholderText: i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:placeholder in text field", "Enter Password")
                    placeholderTextColor: Qt.rgba(1, 1, 1, 0.6)
                    leftPadding: Math.round(height * 0.5)
                    rightPadding: Math.round(height * 0.5) + (loginButton.visible ? loginButton.width : 0)
                    focus: true
                    // No reveal button, as on a Mac (and the arrow sits there).
                    rightActions: []

                    // A capsule of glass.
                    background: Rectangle {
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, passwordBox.activeFocus ? 0.22 : 0.16)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.38)
                    }

                    // In Qt this is implicitly active based on focus rather than visibility
                    // in any other application having a focussed invisible object would be weird
                    // but here we are using to wake out of screensaver mode
                    // We need to explicitly disable cursor flashing to avoid unnecessary renders
                    cursorVisible: visible && sessionManager.lockScreenUiVisible

                    onTextChanged: {
                        if (text.length > 0 && !sessionManager.lockScreenUiVisible) {
                            sessionManager.wakeRequested();
                        }
                    }

                    onAccepted: {
                        if (sessionManager.lockScreenUiVisible) {
                            sessionManager.startLogin();
                        }
                    }

                    Connections {
                        target: root
                        function onClearPassword() {
                            passwordBox.forceActiveFocus()
                            passwordBox.text = "";
                            passwordBox.text = Qt.binding(() => PasswordSync.password);
                        }
                        function onNotificationRepeated() {
                            sessionManager.playHighlightAnimation();
                        }
                    }

                    // The arrow, inside the capsule at the right once something is typed.
                    PlasmaComponents3.ToolButton {
                        id: loginButton
                        anchors.right: parent.right
                        anchors.rightMargin: Math.round(parent.height * 0.12)
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.round(parent.height * 0.76)
                        height: width
                        visible: passwordBox.text.length > 0
                        Accessible.name: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button accessible only", "Unlock")
                        icon.name: LayoutMirroring.enabled ? "go-previous" : "go-next"
                        icon.color: "white"
                        display: QQC2.AbstractButton.IconOnly
                        background: Rectangle {
                            radius: width / 2
                            color: Qt.rgba(1, 1, 1, loginButton.down ? 0.4 : loginButton.hovered ? 0.3 : 0.22)
                        }
                        onClicked: sessionManager.startLogin()
                        Keys.onEnterPressed: clicked()
                        Keys.onReturnPressed: clicked()
                    }
                }
                Binding {
                    target: PasswordSync
                    property: "password"
                    value: passwordBox.text
                }
            }
        }

        // Caps Lock, a wrong password and other messages, small under the capsule.
        PlasmaComponents3.Label {
            id: message
            Layout.fillWidth: true
            Layout.minimumHeight: implicitHeight
            text: sessionManager.notificationMessage
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: "white"
            opacity: text !== "" ? sessionManager.promptOpacity : 0
            Behavior on opacity { NumberAnimation { duration: Kirigami.Units.longDuration } }
            SequentialAnimation {
                id: highlight
                PropertyAnimation { target: message; property: "opacity"; to: 0.3; duration: Kirigami.Units.shortDuration }
                PropertyAnimation { target: message; property: "opacity"; to: 1; duration: Kirigami.Units.longDuration }
            }
        }

        component FailableLabel : PlasmaComponents3.Label {
            id: _failableLabel
            required property int kind
            required property string label

            visible: authenticator.authenticatorTypes & kind
            text: label
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: Qt.rgba(1, 1, 1, 0.75)
            opacity: sessionManager.promptOpacity
            Layout.fillWidth: true

            RejectPasswordAnimation {
                id: _rejectAnimation
                target: _failableLabel
                onFinished: _timer.restart()
            }

            Connections {
                target: authenticator
                function onNoninteractiveError(kind, authenticator) {
                    if (kind & _failableLabel.kind) {
                        _failableLabel.text = Qt.binding(() => authenticator.errorMessage)
                        _rejectAnimation.start()
                    }
                }
            }
            Timer {
                id: _timer
                interval: Kirigami.Units.humanMoment
                onTriggered: {
                    _failableLabel.text = Qt.binding(() => _failableLabel.label)
                }
            }
        }

        FailableLabel {
            kind: ScreenLocker.Authenticator.Fingerprint
            label: i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:usagetip", "(or scan your fingerprint on the reader)")
        }
        FailableLabel {
            kind: ScreenLocker.Authenticator.Smartcard
            label: i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:usagetip", "(or scan your smartcard)")
        }

        // Password, fingerprint or smartcard, when there's a choice.
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: sessionManager.authenticationTypeItem && sessionManager.authenticationTypeItem.visible
                ? sessionManager.authenticationTypeItem.implicitHeight : 0
            opacity: sessionManager.promptOpacity
            children: sessionManager.authenticationTypeItem ? [sessionManager.authenticationTypeItem] : []
            onChildrenChanged: {
                if (sessionManager.authenticationTypeItem) {
                    sessionManager.authenticationTypeItem.anchors.horizontalCenter = horizontalCenter
                }
            }
        }

        // Sleep, Hibernate, Switch User: small, under the prompt.
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.gridUnit
            opacity: sessionManager.promptOpacity
            enabled: sessionManager.lockScreenUiVisible
            Behavior on opacity { NumberAnimation { duration: Kirigami.Units.longDuration } }
            children: sessionManager.actionItems
        }
    }
}
