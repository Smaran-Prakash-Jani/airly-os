/*
    SPDX-FileCopyrightText: 2026 Airly OS contributors
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

// Like a Mac's Software Update: what is installed, whether something new is out, and one button.
KCM.SimpleKCM {
    id: root

    readonly property string phase: kcm.state
    readonly property var info: kcm.info || ({})
    readonly property var os: info.os || null
    readonly property var available: info.available || null
    readonly property var apps: info.apps || []
    readonly property var previous: info.rollback || null
    readonly property bool nvidia: info.edition === "nvidia"

    // "0.1.20261219-1a2b3c4" -> "0.1 (19 December 2026)"; a date alone stays a date.
    function versionText(entry) {
        if (!entry) {
            return ""
        }
        const match = /^(\d+\.\d+)\.(\d{4})(\d{2})(\d{2})/.exec(entry.version || "")
        if (match) {
            const day = new Date(Number(match[2]), Number(match[3]) - 1, Number(match[4]))
            return i18nc("@info %1 version, %2 date", "%1 (%2)", match[1], day.toLocaleDateString(Qt.locale(), "d MMMM yyyy"))
        }
        if (entry.version) {
            return entry.version
        }
        if (entry.date) {
            return new Date(entry.date + "T12:00:00").toLocaleDateString(Qt.locale(), "d MMMM yyyy")
        }
        return ""
    }
    function appNames(list) {
        const names = list.slice(0, 4).map(app => app.name || app.id)
        return list.length > 4 ? i18nc("@info list of apps, then how many more", "%1 and %2 more", names.join(", "), list.length - 4) : names.join(", ")
    }

    component Caption: QQC2.Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        font: Kirigami.Theme.smallFont
        color: Kirigami.Theme.disabledTextColor
    }

    ColumnLayout {
        width: parent.width
        spacing: Kirigami.Units.largeSpacing * 2

        // What this computer runs.
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing * 2

            Kirigami.Icon {
                source: "airly-os"
                implicitWidth: Kirigami.Units.iconSizes.huge
                implicitHeight: Kirigami.Units.iconSizes.huge
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                Kirigami.Heading {
                    level: 2
                    text: i18nc("@title", "Airly OS")
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: root.os && root.versionText(root.os) !== "" ? i18nc("@info %1 version", "Version %1", root.versionText(root.os)) : i18nc("@info", "Version 0.2")
                }
                Caption {
                    text: root.nvidia ? i18nc("@info", "Edition with the NVIDIA graphics driver") : i18nc("@info", "Standard edition")
                }
            }
        }

        // The state of things, and the one button for it.
        Kirigami.AbstractCard {
            Layout.fillWidth: true
            contentItem: ColumnLayout {
                spacing: Kirigami.Units.largeSpacing

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing

                    QQC2.BusyIndicator {
                        visible: root.phase === "checking" || root.phase === "updating"
                        running: visible
                        implicitWidth: Kirigami.Units.iconSizes.medium
                        implicitHeight: Kirigami.Units.iconSizes.medium
                    }
                    Kirigami.Icon {
                        visible: !(root.phase === "checking" || root.phase === "updating")
                        implicitWidth: Kirigami.Units.iconSizes.medium
                        implicitHeight: Kirigami.Units.iconSizes.medium
                        source: root.phase === "current" ? "checkmark"
                              : root.phase === "error" ? "dialog-warning"
                              : root.phase === "restart" ? "system-reboot"
                              : root.phase === "live" ? "drive-removable-media-usb"
                              : "system-software-update"
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing
                        Kirigami.Heading {
                            Layout.fillWidth: true
                            level: 3
                            wrapMode: Text.Wrap
                            text: root.phase === "checking" ? i18nc("@info", "Checking for updates…")
                                : root.phase === "current" ? i18nc("@info", "Airly OS is up to date")
                                : root.phase === "available" ? (root.available ? i18nc("@info", "A new version of Airly OS is available") : i18ncp("@info", "%1 app update is available", "%1 app updates are available", root.apps.length))
                                : root.phase === "updating" ? (kcm.stage === "apps" ? i18nc("@info", "Updating apps…")
                                                              : kcm.stage === "rollback" ? i18nc("@info", "Going back to the previous version…")
                                                              : kcm.stage === "system" ? i18nc("@info", "Downloading and installing Airly OS…")
                                                              : i18nc("@info", "Getting ready…"))
                                : root.phase === "restart" ? (kcm.goingBack ? i18nc("@info", "Restart to go back to the previous version") : i18nc("@info", "Restart to finish updating"))
                                : root.phase === "live" ? i18nc("@info", "Updates come once Airly OS is installed")
                                : kcm.error
                        }
                        Caption {
                            visible: text !== ""
                            text: root.phase === "available" && root.available
                                    ? i18nc("@info %1 version", "Airly OS %1", root.versionText(root.available))
                                      + (root.apps.length > 0 ? "\n" + i18ncp("@info %2 app names", "And %1 app: %2", "And %1 apps: %2", root.apps.length, root.appNames(root.apps)) : "")
                                : root.phase === "available" ? root.appNames(root.apps)
                                : root.phase === "updating" ? kcm.step
                                : root.phase === "restart" ? i18nc("@info", "Open apps close first. If you restart later, the new version starts the next time you turn on the computer.")
                                : root.phase === "live" ? i18nc("@info", "This is Airly OS running from the USB stick. Install it to get new versions as they come out.")
                                : root.phase === "current" && root.info.checked ? i18nc("@info %1 time", "Checked %1", new Date(root.info.checked * 1000).toLocaleString(Qt.locale(), Locale.ShortFormat))
                                : root.phase === "error" ? kcm.detail
                                : ""
                        }
                    }
                }

                QQC2.ProgressBar {
                    Layout.fillWidth: true
                    visible: root.phase === "updating"
                    indeterminate: true
                }

                RowLayout {
                    Layout.fillWidth: true
                    Item { Layout.fillWidth: true }
                    QQC2.Button {
                        visible: root.phase === "current" || root.phase === "error"
                        text: root.phase === "error" ? i18nc("@action:button", "Try Again") : i18nc("@action:button", "Check Again")
                        icon.name: "view-refresh"
                        onClicked: kcm.check()
                    }
                    QQC2.Button {
                        visible: root.phase === "available"
                        highlighted: true
                        text: i18nc("@action:button", "Update Now")
                        icon.name: "system-software-update"
                        onClicked: kcm.updateNow()
                    }
                    QQC2.Button {
                        visible: root.phase === "restart"
                        highlighted: true
                        text: i18nc("@action:button", "Restart Now")
                        icon.name: "system-reboot"
                        onClicked: kcm.restartNow()
                    }
                }
            }
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true

            QQC2.CheckBox {
                Kirigami.FormData.label: i18nc("@label", "Automatic updates:")
                text: i18nc("@option:check", "Check every day, and tell me when there's something new")
                checked: kcm.autoCheck
                onToggled: kcm.autoCheck = checked
            }

            Item {
                Kirigami.FormData.isSection: true
                visible: root.previous !== null
            }

            ColumnLayout {
                Kirigami.FormData.label: i18nc("@label", "Previous version:")
                visible: root.previous !== null
                spacing: Kirigami.Units.smallSpacing
                QQC2.Label {
                    text: root.previous ? i18nc("@info %1 version", "Airly OS %1", root.versionText(root.previous)) : ""
                }
                QQC2.Button {
                    text: i18nc("@action:button", "Go Back to This Version…")
                    icon.name: "edit-undo"
                    enabled: root.phase !== "updating" && root.phase !== "checking"
                    onClicked: goBackPrompt.open()
                }
                Caption {
                    Layout.maximumWidth: Kirigami.Units.gridUnit * 24
                    text: i18nc("@info", "If something stopped working after an update. Your files, apps and settings stay as they are.")
                }
            }
        }
    }

    Kirigami.PromptDialog {
        id: goBackPrompt
        title: i18nc("@title:window", "Go back to the previous version?")
        subtitle: root.previous ? i18nc("@info %1 version", "After a restart this computer starts Airly OS %1 again. You can update again at any time.", root.versionText(root.previous)) : ""
        standardButtons: Kirigami.Dialog.NoButton
        customFooterActions: [
            Kirigami.Action {
                text: i18nc("@action:button", "Go Back")
                icon.name: "edit-undo"
                onTriggered: {
                    goBackPrompt.close()
                    kcm.goBack()
                }
            },
            Kirigami.Action {
                text: i18nc("@action:button", "Cancel")
                icon.name: "dialog-cancel"
                onTriggered: goBackPrompt.close()
            }
        ]
    }
}
