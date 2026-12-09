// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// A Photos widget like a Mac's: one of your photos, edge to edge with rounded corners, a new one
// every so often (or on a click) with a soft cross-fade, and the day it was taken in the corner.
// A double-click opens it. With no photos yet, a glass card says where to put them.

pragma ComponentBehavior: Bound

import QtCore
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    // Fades back while an app is in use and doesn't show on a full-screen Space (Recede.qml).
    Recede { id: recede }
    opacity: recede.shown
    layer.enabled: recede.muted > 0
    layer.effect: MultiEffect { saturation: -recede.muted }

    readonly property url folder: Plasmoid.configuration.folder !== "" ? Plasmoid.configuration.folder
                                                                       : StandardPaths.writableLocation(StandardPaths.PicturesLocation)
    property int current: -1
    readonly property bool empty: photos.status === FolderListModel.Ready && photos.count === 0

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation
    toolTipMainText: i18nc("@title", "Photos")
    toolTipSubText: current >= 0 ? photos.get(current, "fileName") : ""

    FolderListModel {
        id: photos
        folder: root.folder
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.avif", "*.heic", "*.jxl", "*.JPG", "*.JPEG", "*.PNG"]
        showDirs: false
        showHidden: false
        sortField: FolderListModel.Time
        onStatusChanged: if (status === FolderListModel.Ready && root.current < 0) root.next()
        onCountChanged: {
            if (root.current >= count) {
                root.current = -1
                root.next()
            }
        }
    }

    // Another photo, never the same one twice in a row.
    function next() {
        if (photos.count === 0) {
            current = -1
            return
        }
        let pick = Math.floor(Math.random() * photos.count)
        if (photos.count > 1 && pick === current) {
            pick = (pick + 1) % photos.count
        }
        current = pick
    }

    Timer {
        interval: Math.max(1, Plasmoid.configuration.interval) * 60 * 1000
        running: photos.count > 1
        repeat: true
        onTriggered: root.next()
    }

    fullRepresentation: Item {
        id: widget
        Layout.minimumWidth: Kirigami.Units.gridUnit * 6
        Layout.minimumHeight: Kirigami.Units.gridUnit * 6
        Layout.preferredWidth: Kirigami.Units.gridUnit * 9
        Layout.preferredHeight: Kirigami.Units.gridUnit * 9

        // The same corner radius as the other widgets (see Card.qml).
        readonly property real radius: Math.min(width, height, 176) * 0.14

        // No photos yet: a glass card that says where to put them.
        Card {
            anchors.fill: parent
            visible: root.empty
            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width
                spacing: Kirigami.Units.smallSpacing
                Kirigami.Icon {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Kirigami.Units.iconSizes.large
                    Layout.preferredHeight: Layout.preferredWidth
                    source: "folder-pictures-symbolic"
                    isMask: true
                    color: Kirigami.Theme.textColor
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: i18nc("@info", "Put photos in your Pictures folder to see them here.")
                    color: Kirigami.Theme.textColor
                }
            }
        }

        // The photo, with a soft shadow under it.
        Rectangle {
            anchors.fill: parent
            visible: !root.empty
            radius: widget.radius
            color: Qt.rgba(0, 0, 0, 0.25)
            opacity: 0.6
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Qt.rgba(0, 0, 0, 0.6)
                shadowBlur: 0.8
                shadowVerticalOffset: 4
                shadowOpacity: 0.35
            }
        }
        Item {
            id: frame
            anchors.fill: parent
            visible: !root.empty
            // Gives a little when clicked, like the rest of Vanguard.
            scale: tap.pressed ? 0.97 : 1
            Behavior on scale { SpringAnimation { spring: 4.5; damping: 0.22; epsilon: 0.002 } }
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: shape
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0.5, 0.5, 0.5, 0.25)
            }
            // Two pictures: the new one fades in over the old.
            Repeater {
                id: layers
                model: 2
                Image {
                    required property int index
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    sourceSize: Qt.size(frame.width * Screen.devicePixelRatio * 1.2, frame.height * Screen.devicePixelRatio * 1.2)
                    opacity: 0
                    Behavior on opacity { NumberAnimation { duration: 900; easing.type: Easing.InOutQuad } }
                    onStatusChanged: if (status === Image.Ready && index === widget.front) {
                        opacity = 1
                        const other = layers.itemAt(1 - index)
                        if (other) other.opacity = 0
                    }
                }
            }
            // The day the photo is from, over a soft dark fade, in the bottom-left corner.
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: parent.height * 0.32
                gradient: Gradient {
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.45) }
                }
            }
            PlasmaComponents.Label {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: Math.round(Math.min(widget.width, widget.height) * 0.08)
                text: root.current >= 0 ? Qt.formatDate(photos.get(root.current, "fileModified"), Qt.locale().dateFormat(Locale.LongFormat)) : ""
                color: "white"
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
        }
        Rectangle {
            id: shape
            anchors.fill: parent
            radius: widget.radius
            color: "black"
            visible: false
            layer.enabled: true
        }

        // Which layer shows the current photo; a new photo goes to the other one.
        property int front: 0
        Connections {
            target: root
            function onCurrentChanged() {
                widget.show()
            }
        }
        function show() {
            if (root.current < 0) {
                return
            }
            front = 1 - front
            const layer = layers.itemAt(front)
            if (layer) {
                layer.source = photos.get(root.current, "fileUrl")
            }
        }
        Component.onCompleted: show()

        TapHandler {
            id: tap
            enabled: !root.empty
            onTapped: root.next()
            onDoubleTapped: if (root.current >= 0) Qt.openUrlExternally(photos.get(root.current, "fileUrl"))
        }
        HoverHandler { cursorShape: root.empty ? Qt.ArrowCursor : Qt.PointingHandCursor }
    }
}
