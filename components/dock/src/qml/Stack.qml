// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// The Downloads stack, opened from its dock icon like a Mac's: newest files fan up from the
// icon, or show in a glass grid when there are many (or the dock is at the side, or "Grid" is
// chosen). Clicking a file opens it, files can be dragged out to other apps, and "Open in Files"
// shows the whole folder. Esc or a click anywhere else closes it.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.airlyos.dock

Window {
    id: stack

    property string edge: "bottom"
    property Window dock
    property bool open: false
    /// Where the stack opens from: middle of the icon's side facing the screen, in this window.
    property point anchor: Qt.point(0, 0)
    property bool draggingFile: false

    readonly property int fanStep: 62
    readonly property int fanRoom: Math.max(0, Math.floor((anchor.y - 120) / fanStep))
    readonly property bool fan: edge === "bottom" && files.count > 0
                                && (Dock.stackView === "fan" || (Dock.stackView === "auto" && files.count <= Math.min(12, fanRoom)))
    readonly property int fanCount: Math.min(files.count, 12, fanRoom)

    function toggle(item) {
        if (open) {
            close()
            return
        }
        // The dock window lies along its screen edge, so its position on screen is known.
        const dockX = edge === "right" ? Screen.width - dock.width : 0
        const dockY = edge === "bottom" ? Screen.height - dock.height : 0
        const p = edge === "bottom" ? item.mapToItem(dock.contentItem, item.width / 2, 0)
                : edge === "left" ? item.mapToItem(dock.contentItem, item.width, item.height / 2)
                : item.mapToItem(dock.contentItem, 0, item.height / 2)
        anchor = Qt.point(dockX + p.x, dockY + p.y)
        draggingFile = false
        visible = true
        open = true
        content.forceActiveFocus()
    }
    function close() {
        open = false
    }
    function openFile(url) {
        Qt.openUrlExternally(url)
        close()
    }

    color: "transparent"
    visible: false

    LayerShell.Window.scope: "dock-stack"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityExclusive

    FolderListModel {
        id: files
        folder: Dock.downloadsUrl
        showDirs: true
        showDirsFirst: false
        showDotAndDotDot: false
        showHidden: false
        sortField: FolderListModel.Time
    }

    function syncRegions() {
        if (!visible) {
            return
        }
        Dock.setGlassRegion(stack, open && !fan ? Qt.rect(panel.x, panel.y, panel.width, panel.height) : Qt.rect(0, 0, 0, 0), panel.radius)
        // While a file is dragged out, everything below takes the drop.
        Dock.setInputRegion(stack, draggingFile ? Qt.rect(0, 0, 1, 1) : Qt.rect(0, 0, width, height))
    }
    onOpenChanged: Qt.callLater(syncRegions)
    onFanChanged: Qt.callLater(syncRegions)
    onDraggingFileChanged: Qt.callLater(syncRegions)
    onVisibleChanged: Qt.callLater(syncRegions)

    Item {
        id: content
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: stack.close()
        opacity: stack.draggingFile ? 0.35 : 1

        // A click anywhere else closes the stack.
        MouseArea {
            anchors.fill: parent
            onClicked: stack.close()
        }

        // ---- Fan ---------------------------------------------------------------------------
        Item {
            id: fanView
            visible: stack.fan
            anchors.fill: parent
            property real spread: stack.open ? 1 : 0
            Behavior on spread { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
            onSpreadChanged: if (spread === 0 && !stack.open && stack.fan) stack.visible = false

            Repeater {
                model: stack.fan ? files : null
                delegate: Item {
                    id: fanItem
                    required property int index
                    required property url fileUrl
                    required property string fileName
                    required property bool fileIsDir
                    readonly property bool shown: index < stack.fanCount
                    // Each file rises a step higher and leans a little more to the right.
                    readonly property real lift: (index + 0.5) * stack.fanStep + 18
                    readonly property real lean: index * index * 1.3

                    visible: shown
                    width: 56
                    height: 56
                    x: stack.anchor.x - width / 2 + lean * fanView.spread
                    y: stack.anchor.y - height / 2 - lift * fanView.spread
                    rotation: index * 1.1 * fanView.spread
                    opacity: fanView.spread
                    scale: 0.6 + 0.4 * fanView.spread

                    FileArt {
                        anchors.fill: parent
                        url: fanItem.fileUrl
                        isDir: fanItem.fileIsDir
                    }
                    Rectangle {
                        anchors.right: parent.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(fanLabel.implicitWidth + 20, 280)
                        height: fanLabel.implicitHeight + 8
                        radius: height / 2
                        color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.88)
                        Text {
                            id: fanLabel
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, 260)
                            elide: Text.ElideMiddle
                            text: fanItem.fileName
                            color: Kirigami.Theme.textColor
                            font: Kirigami.Theme.defaultFont
                        }
                    }
                    FileMouse {
                        anchors.fill: parent
                        url: fanItem.fileUrl
                    }
                }
            }

            // "Open in Files" at the top of the fan.
            QQC2.Button {
                visible: stack.fan
                x: stack.anchor.x - width / 2 + Math.pow(stack.fanCount, 2) * 1.3 * fanView.spread
                y: stack.anchor.y - (stack.fanCount * stack.fanStep + 18 + height) * fanView.spread - height / 2
                opacity: fanView.spread
                icon.name: "go-next"
                text: files.count > stack.fanCount ? qsTr("%1 More in Files").arg(files.count - stack.fanCount) : qsTr("Open in Files")
                onClicked: stack.openFile(Dock.downloadsUrl)
            }
        }

        // ---- Grid --------------------------------------------------------------------------
        Item {
            id: panel
            readonly property int columns: 5
            readonly property int cell: 104
            readonly property real radius: 18
            readonly property int rowsShown: Math.max(1, Math.min(3, Math.ceil(files.count / columns)))

            visible: !stack.fan
            width: columns * cell + 32
            height: title.height + rowsShown * (cell + 18) + footer.height + 40
            x: stack.edge === "bottom" ? Math.max(12, Math.min(stack.width - width - 12, stack.anchor.x - width / 2))
               : stack.edge === "left" ? stack.anchor.x + 14 : stack.anchor.x - width - 14
            y: stack.edge === "bottom" ? stack.anchor.y - height - 14
               : Math.max(12, Math.min(stack.height - height - 12, stack.anchor.y - height / 2))
            opacity: stack.open ? 1 : 0
            scale: stack.open ? 1 : 0.92
            transformOrigin: stack.edge === "bottom" ? Item.Bottom : (stack.edge === "left" ? Item.Left : Item.Right)
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            onOpacityChanged: if (opacity === 0 && !stack.open && !stack.fan) stack.visible = false
            onXChanged: Qt.callLater(stack.syncRegions)
            onYChanged: Qt.callLater(stack.syncRegions)
            onWidthChanged: Qt.callLater(stack.syncRegions)
            onHeightChanged: Qt.callLater(stack.syncRegions)

            // Clicks on the panel stay on it.
            MouseArea { anchors.fill: parent }

            Rectangle {
                anchors.fill: parent
                radius: panel.radius
                color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.30)
                border.width: 1 / Screen.devicePixelRatio
                border.color: Qt.alpha(Kirigami.Theme.textColor, 0.12)
            }

            Text {
                id: title
                anchors.top: parent.top
                anchors.topMargin: 14
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Downloads")
                color: Kirigami.Theme.textColor
                font.family: Kirigami.Theme.defaultFont.family
                font.pixelSize: Kirigami.Theme.defaultFont.pixelSize * 1.15
                font.weight: Font.DemiBold
            }

            GridView {
                id: grid
                anchors.top: title.bottom
                anchors.topMargin: 10
                anchors.horizontalCenter: parent.horizontalCenter
                width: panel.columns * panel.cell
                height: panel.rowsShown * (panel.cell + 18)
                cellWidth: panel.cell
                cellHeight: panel.cell + 18
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: stack.fan ? null : files
                QQC2.ScrollBar.vertical: QQC2.ScrollBar {}

                delegate: Item {
                    id: tile
                    required property url fileUrl
                    required property string fileName
                    required property bool fileIsDir
                    width: panel.cell
                    height: panel.cell + 18

                    FileArt {
                        width: 64
                        height: 64
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 8
                        url: tile.fileUrl
                        isDir: tile.fileIsDir
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 78
                        width: panel.cell - 8
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideMiddle
                        text: tile.fileName
                        color: Kirigami.Theme.textColor
                        font.family: Kirigami.Theme.defaultFont.family
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    }
                    FileMouse {
                        anchors.fill: parent
                        url: tile.fileUrl
                    }
                }
            }

            Text {
                anchors.centerIn: grid
                visible: files.count === 0
                text: qsTr("No items")
                color: Kirigami.Theme.disabledTextColor
                font: Kirigami.Theme.defaultFont
            }

            QQC2.Button {
                id: footer
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 12
                anchors.horizontalCenter: parent.horizontalCenter
                flat: true
                icon.name: "go-next"
                text: qsTr("Open in Files")
                onClicked: stack.openFile(Dock.downloadsUrl)
            }
        }
    }

    // A file's picture: images show themselves, everything else its type's icon.
    component FileArt: Item {
        id: art
        property url url
        property bool isDir: false
        readonly property bool image: !isDir && Dock.isImage(url)
        Image {
            anchors.fill: parent
            visible: art.image
            source: art.image ? art.url : ""
            sourceSize.width: 128
            sourceSize.height: 128
            fillMode: Image.PreserveAspectFit
            asynchronous: true
        }
        Kirigami.Icon {
            anchors.fill: parent
            visible: !art.image
            source: Dock.iconsResetting ? "" : (art.isDir ? "folder" : Dock.iconForFile(art.url))
            fallback: "unknown"
        }
    }

    // Click opens the file; dragging takes it to another app.
    component FileMouse: MouseArea {
        id: fileMouse
        property url url
        property point pressPoint
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
        Drag.mimeData: ({ "text/uri-list": String(fileMouse.url) })
        onPressed: event => pressPoint = Qt.point(event.x, event.y)
        onPositionChanged: event => {
            if (pressed && !Drag.active && Math.hypot(event.x - pressPoint.x, event.y - pressPoint.y) > 8) {
                stack.draggingFile = true
                Drag.active = true
            }
        }
        Drag.onDragFinished: {
            stack.draggingFile = false
            stack.close()
        }
        onClicked: if (!Drag.active) stack.openFile(url)
    }
}
