// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Airly Live's settings: the scene, from pictures of each, and whether it stands still while
// windows cover the desktop.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.FormLayout {
    id: root
    twinFormLayouts: parentLayout

    property string cfg_Scene
    property alias cfg_PauseWhenCovered: pause.checked
    property alias formLayout: root

    readonly property var scenes: [
        { id: "Tide", name: i18nc("@item live wallpaper", "Tide"), still: "Tide" },
        { id: "Aurora", name: i18nc("@item live wallpaper", "Aurora"), still: "Aurora" },
        { id: "Ribbon", name: i18nc("@item live wallpaper", "Ribbon"), still: "Ribbon" },
        { id: "Lagoon", name: i18nc("@item live wallpaper", "Lagoon"), still: "Lagoon" },
        { id: "Peaks", name: i18nc("@item live wallpaper", "Peaks"), still: "Peaks" }
    ]

    GridLayout {
        Kirigami.FormData.label: i18nc("@label", "Scene:")
        columns: 3
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Repeater {
            model: root.scenes
            delegate: ColumnLayout {
                id: tile
                required property var modelData
                spacing: Kirigami.Units.smallSpacing
                Rectangle {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                    Layout.preferredHeight: Layout.preferredWidth * 9 / 16
                    radius: Kirigami.Units.cornerRadius
                    color: "transparent"
                    border.width: root.cfg_Scene === tile.modelData.id ? 3 : 0
                    border.color: Kirigami.Theme.highlightColor
                    Image {
                        anchors.fill: parent
                        anchors.margins: 4
                        source: "file:///usr/share/airly/live/" + tile.modelData.still + ".jpg"
                        sourceSize.width: width * 2
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    TapHandler { onTapped: root.cfg_Scene = tile.modelData.id }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
                QQC2.Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: tile.modelData.name
                }
            }
        }
    }
    QQC2.Label {
        Layout.maximumWidth: Kirigami.Units.gridUnit * 28
        wrapMode: Text.WordWrap
        font: Kirigami.Theme.smallFont
        opacity: 0.7
        text: i18nc("@info", "Tide turns to its night version in dark mode. The lock screen moves too.")
    }
    QQC2.CheckBox {
        id: pause
        Kirigami.FormData.label: i18nc("@label", "Power:")
        text: i18nc("@option:check", "Stand still while a window fills the screen")
    }
}
