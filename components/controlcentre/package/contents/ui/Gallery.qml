// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Edit Controls' gallery, like macOS Tahoe's: a pane of glass beside Control Centre with every
// control there is, by section, each drawn as it looks in Control Centre (the real control, live,
// made smaller). The sections are listed down the side, to jump to one; the search field finds
// controls by name. A control is dragged into Control Centre, to the place it should go, or
// clicked to go at the end. One already in Control Centre carries a tick: clicking it makes it
// bounce where it is.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

GlassTile {
    id: gallery

    property var catalogue: ({})
    property var sectionOrder: []
    property var sectionIcons: ({})
    property var chosen: []
    property var controls: ({})
    // Control Centre's grid, so the controls are drawn in their real proportions.
    property real cell: Kirigami.Units.gridUnit * 3.6
    property real gap: Kirigami.Units.gridUnit * 0.75

    signal addRequested(string id)
    signal showRequested(string id)
    signal resetRequested()
    // A control dragged out: where the pointer is (scene coordinates), where on the control it was
    // picked up (0..1 across and down) and how small it is drawn here.
    signal dragStarted(string id, point scenePos, point grab, real previewScale)
    signal dragMoved(string id, point scenePos)
    signal dragEnded(string id, point scenePos)

    function span(cells) {
        return cells * cell + (cells - 1) * gap
    }
    readonly property var cellsOf: ({ pill: [2, 1], circle: [1, 1], square: [2, 2], slider: [4, 1] })

    radius: Kirigami.Units.gridUnit * 1.3

    readonly property real padding: Kirigami.Units.largeSpacing * 1.5
    readonly property string query: search.text.trim().toLowerCase()
    // As small as fits a slider (the widest control) across the list.
    readonly property real previewScale: Math.min(0.62, Math.max(0.3, (flick.width - Kirigami.Units.smallSpacing) / span(4)))

    function matches(id) {
        const info = catalogue[id]
        return query === "" || info.title.toLowerCase().indexOf(query) >= 0 || info.section.toLowerCase().indexOf(query) >= 0
    }
    readonly property var sections: {
        const result = []
        for (const section of sectionOrder) {
            result.push({ title: section, ids: Object.keys(catalogue).filter(id => catalogue[id].section === section && matches(id)) })
        }
        return result
    }
    readonly property bool nothingFound: sections.every(section => section.ids.length === 0)

    // The section at the top of the list now, for the sidebar; or the one last clicked there,
    // until the list is scrolled by hand (the last few can't reach the top).
    property int pickedSection: -1
    readonly property int currentSection: {
        if (pickedSection >= 0) {
            return pickedSection
        }
        const top = flick.contentY + Kirigami.Units.gridUnit
        let current = 0
        for (let i = 0; i < sectionList.count; ++i) {
            const item = sectionList.itemAt(i)
            if (item && item.visible && item.y <= top) {
                current = i
            }
        }
        return current
    }
    function jumpTo(index) {
        const item = sectionList.itemAt(index)
        if (!item) {
            return
        }
        scroll.to = Math.max(0, Math.min(item.y, flick.contentHeight - flick.height))
        scroll.restart()
        pickedSection = index
    }

    // Clicks inside the gallery don't close Control Centre.
    MouseArea {
        anchors.fill: parent
    }
    // A little more frost than the controls have: the gallery is words to read, and windows
    // behind it shouldn't show through as shapes.
    Rectangle {
        anchors.fill: parent
        radius: gallery.radius
        color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.42)
    }

    // The sections, down the side.
    ColumnLayout {
        id: sidebar
        x: gallery.padding
        y: gallery.padding
        width: Kirigami.Units.gridUnit * 7
        height: gallery.height - 2 * gallery.padding
        spacing: 2

        PlasmaComponents.Label {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.largeSpacing
            text: i18nc("@title", "Controls")
            font.weight: Font.Bold
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3
            elide: Text.ElideRight
        }

        Repeater {
            model: gallery.sections
            delegate: Item {
                id: entry
                required property var modelData
                required property int index
                readonly property bool current: index === gallery.currentSection
                readonly property bool empty: modelData.ids.length === 0
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 1.7
                opacity: empty ? 0.35 : 1

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: entry.current ? Qt.alpha(Kirigami.Theme.highlightColor, 0.18)
                         : entryHover.hovered ? Qt.alpha(Kirigami.Theme.textColor, 0.07) : "transparent"
                    Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.smallSpacing * 2
                    anchors.rightMargin: Kirigami.Units.smallSpacing * 2
                    spacing: Kirigami.Units.smallSpacing * 1.5
                    Kirigami.Icon {
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                        source: gallery.sectionIcons[entry.modelData.title] || "configure-symbolic"
                        isMask: true
                        color: entry.current ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                    }
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        text: entry.modelData.title
                        font.weight: entry.current ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                    }
                }
                HoverHandler { id: entryHover }
                TapHandler {
                    enabled: !entry.empty
                    onTapped: gallery.jumpTo(entry.index)
                }
                Accessible.role: Accessible.Button
                Accessible.name: entry.modelData.title
                Accessible.onPressAction: gallery.jumpTo(entry.index)
            }
        }

        Item { Layout.fillHeight: true }

        // Restore Default Controls: quiet, at the foot of the sections.
        PlasmaComponents.Label {
            id: restore
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            text: i18nc("@action:button", "Restore Default Controls")
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            wrapMode: Text.Wrap
            color: restoreHover.hovered ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
            opacity: restoreHover.hovered ? 1 : 0.6
            HoverHandler { id: restoreHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: gallery.resetRequested() }
            Accessible.role: Accessible.Button
            Accessible.name: text
            Accessible.onPressAction: gallery.resetRequested()
        }
    }

    // A hairline between the sections and the controls.
    Rectangle {
        x: sidebar.x + sidebar.width + Math.round(gallery.padding * 0.75)
        y: gallery.padding
        width: 1 / Screen.devicePixelRatio
        height: gallery.height - 2 * gallery.padding
        color: Qt.alpha(Kirigami.Theme.textColor, 0.1)
    }

    ColumnLayout {
        id: main
        x: sidebar.x + sidebar.width + Math.round(gallery.padding * 1.5)
        y: gallery.padding
        width: gallery.width - x - gallery.padding
        height: gallery.height - 2 * gallery.padding
        spacing: Kirigami.Units.largeSpacing

        // The search field: a capsule of its own inside the pane.
        GlassTile {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 1.9
            glass: false
            Kirigami.Icon {
                id: magnifier
                anchors.left: parent.left
                anchors.leftMargin: Kirigami.Units.largeSpacing
                anchors.verticalCenter: parent.verticalCenter
                width: Kirigami.Units.iconSizes.small
                height: width
                source: "search-symbolic"
                isMask: true
                color: Kirigami.Theme.textColor
                opacity: 0.6
            }
            PlasmaComponents.TextField {
                id: search
                anchors.left: magnifier.right
                anchors.right: parent.right
                anchors.leftMargin: Kirigami.Units.smallSpacing
                anchors.rightMargin: Kirigami.Units.largeSpacing
                anchors.verticalCenter: parent.verticalCenter
                placeholderText: i18nc("@info:placeholder", "Search Controls")
                background: null
                clearButtonShown: true
                onTextChanged: flick.contentY = 0
            }
        }

        Flickable {
            id: flick
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: column.height
            boundsBehavior: Flickable.StopAtBounds
            QQC2.ScrollBar.vertical: PlasmaComponents.ScrollBar {}
            onContentYChanged: {
                if (!scroll.running) {
                    gallery.pickedSection = -1
                }
            }

            NumberAnimation {
                id: scroll
                target: flick
                property: "contentY"
                duration: Kirigami.Units.longDuration
                easing.type: Easing.OutCubic
            }

            Column {
                id: column
                width: flick.width
                spacing: Kirigami.Units.largeSpacing * 1.5
                bottomPadding: Kirigami.Units.largeSpacing

                Repeater {
                    id: sectionList
                    model: gallery.sections
                    delegate: Column {
                        id: section
                        required property var modelData
                        width: column.width
                        visible: modelData.ids.length > 0
                        spacing: Kirigami.Units.smallSpacing * 1.5

                        PlasmaComponents.Label {
                            text: section.modelData.title
                            font.weight: Font.DemiBold
                            opacity: 0.7
                        }
                        Flow {
                            width: parent.width
                            spacing: Kirigami.Units.smallSpacing * 1.5
                            Repeater {
                                model: section.modelData.ids
                                delegate: Card { host: gallery }
                            }
                        }
                    }
                }
            }

            // Nothing found.
            ColumnLayout {
                anchors.horizontalCenter: parent.horizontalCenter
                y: Kirigami.Units.gridUnit * 3
                width: flick.width - Kirigami.Units.gridUnit * 2
                visible: gallery.nothingFound
                spacing: Kirigami.Units.smallSpacing
                Kirigami.Icon {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Kirigami.Units.iconSizes.large
                    Layout.preferredHeight: Layout.preferredWidth
                    source: "search-symbolic"
                    isMask: true
                    color: Kirigami.Theme.textColor
                    opacity: 0.35
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: i18nc("@info", "No controls match “%1”.", search.text.trim())
                    wrapMode: Text.Wrap
                    opacity: 0.6
                }
            }
        }
    }

    // One control: the real one, drawn smaller and not working, its name below.
    component Card: Item {
        id: card
        required property string modelData
        required property Item host // the gallery (an inline component can't see its id)
        readonly property var info: host.catalogue[modelData]
        readonly property var cells: host.cellsOf[info.size] || [1, 1]
        readonly property real fullWidth: host.span(cells[0])
        readonly property real fullHeight: host.span(cells[1])
        readonly property real shrink: host.previewScale
        readonly property bool added: host.chosen.indexOf(modelData) >= 0
        property bool dragging: false

        width: Math.max(Math.round(fullWidth * shrink), Kirigami.Units.gridUnit * 4.2)
        height: Math.round(fullHeight * shrink) + Kirigami.Units.smallSpacing + name.implicitHeight

        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: added ? i18nc("@info %1 is a control", "%1, in Control Centre", info.title)
                               : i18nc("@action:button %1 is a control", "Add %1", info.title)
        Accessible.onPressAction: card.activate()
        Keys.onSpacePressed: card.activate()
        Keys.onReturnPressed: card.activate()

        function activate() {
            if (added) {
                host.showRequested(modelData)
            } else {
                bounce.restart()
                host.addRequested(modelData)
            }
        }

        // A little hop as it goes into Control Centre.
        SequentialAnimation {
            id: bounce
            NumberAnimation { target: preview; property: "hop"; to: 1.1; duration: 90; easing.type: Easing.OutQuad }
            NumberAnimation { target: preview; property: "hop"; to: 1; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
        }

        Item {
            id: preview
            // Its glass tiles draw no glass of their own (see GlassTile).
            readonly property bool airlyPreview: true
            property real hop: 1
            x: Math.round((card.width - width) / 2)
            width: Math.round(card.fullWidth * card.shrink)
            height: Math.round(card.fullHeight * card.shrink)
            // Left behind, faint, while it is dragged out; dimmed once it is in Control Centre.
            opacity: card.dragging ? 0.2 : card.added ? 0.55 : 1
            Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
            scale: hop * (mouse.pressed && !card.dragging ? 0.94 : 1)
            Behavior on scale {
                enabled: !bounce.running
                SpringAnimation { spring: 4.5; damping: 0.2; epsilon: 0.002 }
            }

            Loader {
                width: card.fullWidth
                height: card.fullHeight
                scale: card.shrink
                transformOrigin: Item.TopLeft
                enabled: false
                sourceComponent: card.host.controls[card.modelData] || null
            }
        }

        // Its badge at the top right: a green plus while pointed at, a tick once it's added.
        Rectangle {
            readonly property real d: Kirigami.Units.gridUnit * 1.05
            width: d
            height: d
            radius: d / 2
            x: Math.min(preview.x + preview.width - d * 0.7, card.width - d)
            y: -d * 0.3
            color: card.added ? Kirigami.Theme.highlightColor : "#34c759"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.55)
            scale: card.added || ((mouse.containsMouse || card.activeFocus) && !card.dragging) ? 1 : 0
            opacity: scale
            Behavior on scale { SpringAnimation { spring: 5; damping: 0.28; epsilon: 0.002 } }
            Kirigami.Icon {
                anchors.centerIn: parent
                width: Math.round(parent.d * 0.62)
                height: width
                source: card.added ? "checkmark-symbolic" : "list-add-symbolic"
                isMask: true
                color: "white"
            }
        }

        PlasmaComponents.Label {
            id: name
            anchors.top: preview.bottom
            anchors.topMargin: Kirigami.Units.smallSpacing
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: card.info.title
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            opacity: card.added ? 0.6 : 1
        }

        // Click to add; drag to put it in a place of its own.
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: card.added ? Qt.PointingHandCursor : card.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property point start
            property bool moved: false
            onPressed: pointer => {
                start = Qt.point(pointer.x, pointer.y)
                moved = false
            }
            onPositionChanged: pointer => {
                if (!pressed || card.added) {
                    return
                }
                const scenePos = mapToItem(null, pointer.x, pointer.y)
                if (!moved) {
                    if (Math.hypot(pointer.x - start.x, pointer.y - start.y) < Qt.styleHints.startDragDistance) {
                        return
                    }
                    moved = true
                    card.dragging = true
                    const at = mapToItem(preview, start.x, start.y)
                    const grab = Qt.point(Math.max(0, Math.min(1, at.x / preview.width)), Math.max(0, Math.min(1, at.y / preview.height)))
                    card.host.dragStarted(card.modelData, scenePos, grab, card.shrink)
                }
                card.host.dragMoved(card.modelData, scenePos)
            }
            onReleased: pointer => {
                if (card.dragging) {
                    card.dragging = false
                    card.host.dragEnded(card.modelData, mapToItem(null, pointer.x, pointer.y))
                }
            }
            onCanceled: {
                if (card.dragging) {
                    card.dragging = false
                    card.host.dragEnded(card.modelData, Qt.point(-1e6, -1e6))
                }
            }
            onClicked: if (!moved) card.activate()
        }
    }
}
