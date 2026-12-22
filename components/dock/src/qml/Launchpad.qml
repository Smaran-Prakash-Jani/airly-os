// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Launchpad: every app in pages of a grid over the blurred desktop, with search. Opens from the
// dock; Esc, a click on empty space or starting an app closes it.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.airlyos.dock

Window {
    id: pad

    readonly property int columns: 7
    readonly property int rows: 5
    readonly property int perPage: columns * rows
    readonly property real cellWidth: Math.floor(width * 0.82 / columns)
    readonly property real cellHeight: Math.floor((height - 220) / rows)
    readonly property real iconSize: Math.min(96, Math.floor(cellWidth * 0.58), Math.floor(cellHeight * 0.62))
    property bool open: false

    function toggle() {
        if (open) {
            close()
        } else {
            apps.reload()
            apps.query = ""
            search.text = ""
            pages.currentIndex = 0
            visible = true
            open = true
            search.forceActiveFocus()
        }
    }
    function close() {
        open = false
    }
    function launch(app) {
        apps.launch(app.storageId || "")
        close()
    }

    color: "transparent"
    visible: false

    LayerShell.Window.scope: "launchpad"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityExclusive

    onWidthChanged: if (visible) Dock.setGlassRegion(pad, Qt.rect(0, 0, width, height), 0)
    onVisibleChanged: if (visible) Dock.setGlassRegion(pad, Qt.rect(0, 0, width, height), 0)

    Apps { id: apps }

    // Zoom and fade, like the Mac: content settles in from slightly larger.
    Item {
        id: content
        anchors.fill: parent
        opacity: pad.open ? 1 : 0
        scale: pad.open ? 1 : 1.06
        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        onOpacityChanged: if (opacity === 0 && !pad.open) pad.visible = false

        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.22)
        }

        // A click on empty space closes Launchpad.
        MouseArea {
            anchors.fill: parent
            onClicked: pad.close()
        }

        QQC2.TextField {
            id: search
            anchors.horizontalCenter: parent.horizontalCenter
            y: 56
            width: 260
            placeholderText: qsTr("Search")
            horizontalAlignment: activeFocus || text !== "" ? TextInput.AlignLeft : TextInput.AlignHCenter
            leftPadding: 30
            background: Rectangle {
                radius: height / 2
                color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.45)
                border.width: 1 / Screen.devicePixelRatio
                border.color: Qt.alpha(Kirigami.Theme.textColor, 0.14)
                Kirigami.Icon {
                    source: "search"
                    width: 16
                    height: 16
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: 0.6
                }
            }
            onTextChanged: {
                apps.query = text
                pages.currentIndex = 0
            }
            Keys.onEscapePressed: pad.close()
            Keys.onReturnPressed: if (apps.count > 0) pad.launch(apps.at(0))
            Keys.onRightPressed: event => {
                if (text === "" && pages.currentIndex < pages.count - 1) pages.currentIndex++
                else event.accepted = false
            }
            Keys.onLeftPressed: event => {
                if (text === "" && pages.currentIndex > 0) pages.currentIndex--
                else event.accepted = false
            }
        }

        ListView {
            id: pages
            anchors.fill: parent
            anchors.topMargin: 120
            anchors.bottomMargin: 80
            orientation: ListView.Horizontal
            snapMode: ListView.SnapOneItem
            highlightRangeMode: ListView.StrictlyEnforceRange
            highlightMoveDuration: 320
            boundsBehavior: Flickable.StopAtBounds
            clip: false
            model: Math.max(1, Math.ceil(apps.count / pad.perPage))

            delegate: Item {
                id: page
                required property int index
                width: pages.width
                height: pages.height

                Grid {
                    anchors.centerIn: parent
                    columns: pad.columns

                    Repeater {
                        model: Math.min(pad.perPage, apps.count - page.index * pad.perPage)

                        Item {
                            id: cell
                            required property int index
                            readonly property int row: page.index * pad.perPage + index
                            // Read again whenever the list changes (countChanged comes with every
                            // change, also when the count stays the same). Without that, a page that
                            // stays full kept its old icons after an app was installed or a search
                            // was typed, and a click opened the app that had moved into that place.
                            readonly property var app: { apps.count; return apps.at(row) }
                            width: pad.cellWidth
                            height: pad.cellHeight

                            Kirigami.Icon {
                                id: appIcon
                                source: Dock.iconsResetting ? "" : (cell.app.iconName || "application-x-executable")
                                width: pad.iconSize
                                height: pad.iconSize
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: Math.round((parent.height - height - label.height - 8) / 2)
                                opacity: tap.pressed ? 0.7 : 1
                                roundToIconSize: false
                                layer.enabled: Dock.clearIcons
                                layer.effect: MultiEffect {
                                    saturation: -1
                                    brightness: 0.06
                                }
                            }
                            QQC2.Label {
                                id: label
                                text: cell.app.name || ""
                                width: parent.width - 12
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.top: appIcon.bottom
                                anchors.topMargin: 8
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                color: Kirigami.Theme.textColor
                                // A faint halo in the opposite colour keeps the name readable over
                                // a window behind the glass that has the same tone as the text.
                                style: Text.Outline
                                styleColor: Qt.alpha(Kirigami.Theme.backgroundColor, 0.5)
                                font.pointSize: Kirigami.Theme.defaultFont.pointSize
                            }
                            MouseArea {
                                id: tap
                                anchors.fill: appIcon
                                onClicked: pad.launch(cell.app)
                            }
                        }
                    }
                }
            }
        }

        // Page dots.
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 44
            spacing: 10
            visible: pages.count > 1
            Repeater {
                model: pages.count
                Rectangle {
                    required property int index
                    width: 8
                    height: 8
                    radius: 4
                    color: Kirigami.Theme.textColor
                    opacity: index === pages.currentIndex ? 0.8 : 0.25
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        onClicked: pages.currentIndex = parent.index
                    }
                }
            }
        }
    }
}
