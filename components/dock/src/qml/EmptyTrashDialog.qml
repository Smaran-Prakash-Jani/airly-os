// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// Asks before the Trash is emptied, like a Mac.

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.vanguard.dock

Window {
    id: dialog

    function ask() {
        visible = true
        requestActivate()
        emptyButton.forceActiveFocus()
    }

    title: qsTr("Empty Trash")
    flags: Qt.Dialog
    width: 460
    height: body.implicitHeight + 2 * Kirigami.Units.largeSpacing * 2
    minimumWidth: width
    maximumWidth: width
    minimumHeight: height
    maximumHeight: height
    color: Kirigami.Theme.backgroundColor
    visible: false

    RowLayout {
        id: body
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing * 2
        spacing: Kirigami.Units.largeSpacing * 2

        Kirigami.Icon {
            Layout.alignment: Qt.AlignTop
            implicitWidth: 64
            implicitHeight: 64
            source: "user-trash-full"
            fallback: "user-trash"
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                font.weight: Font.Bold
                text: qsTr("Are you sure you want to permanently erase the items in the Trash?")
            }
            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: qsTr("You can’t undo this action.")
            }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                Layout.topMargin: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.smallSpacing

                QQC2.Button {
                    text: qsTr("Cancel")
                    onClicked: dialog.close()
                    Keys.onEscapePressed: dialog.close()
                }
                QQC2.Button {
                    id: emptyButton
                    text: qsTr("Empty Trash")
                    highlighted: true
                    onClicked: {
                        Dock.emptyTrash()
                        dialog.close()
                    }
                    Keys.onReturnPressed: clicked()
                    Keys.onEnterPressed: clicked()
                    Keys.onEscapePressed: dialog.close()
                }
            }
        }
    }
}
