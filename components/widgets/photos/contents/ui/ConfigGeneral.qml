// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// The Photos widget's settings: which folder, and how often a new photo comes up.

import QtCore
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

KCM.SimpleKCM {
    id: page

    property string cfg_folder
    property int cfg_interval

    Kirigami.FormLayout {
        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Photos from:")
            QQC2.Label {
                Layout.maximumWidth: Kirigami.Units.gridUnit * 16
                elide: Text.ElideMiddle
                text: page.cfg_folder !== "" ? decodeURIComponent(page.cfg_folder.replace(/^file:\/\//, ""))
                                             : i18nc("@info the Pictures folder", "Pictures")
            }
            QQC2.Button {
                text: i18nc("@action:button", "Choose…")
                icon.name: "folder-open"
                onClicked: chooser.open()
            }
            QQC2.Button {
                visible: page.cfg_folder !== ""
                text: i18nc("@action:button", "Use Pictures")
                onClicked: page.cfg_folder = ""
            }
        }
        QQC2.SpinBox {
            Kirigami.FormData.label: i18nc("@label", "A new photo every:")
            from: 1
            to: 24 * 60
            value: page.cfg_interval
            onValueModified: page.cfg_interval = value
            textFromValue: value => i18ncp("@item:valuesuffix", "%1 minute", "%1 minutes", value)
            valueFromText: text => parseInt(text) || 15
        }
    }

    FolderDialog {
        id: chooser
        currentFolder: page.cfg_folder !== "" ? page.cfg_folder : StandardPaths.writableLocation(StandardPaths.PicturesLocation)
        onAccepted: page.cfg_folder = selectedFolder.toString()
    }
}
