// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// Edit Controls' gallery, like macOS Tahoe's: a pane of glass beside Control Centre with the
// controls not shown, by section, each drawn the way it looks in Control Centre (a round button,
// a pill, a slider or a square), with a search field on top. Pointing at a control brings up its
// plus; a click adds it at the end, and it pops out of the gallery.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

GlassTile {
    id: gallery

    property var catalogue: ({})
    property var sectionOrder: []
    property var chosen: []

    signal addRequested(string id)
    signal resetRequested()

    radius: Kirigami.Units.gridUnit * 1.3

    readonly property string query: search.text.trim().toLowerCase()
    readonly property int columns: 3
    readonly property real cardWidth: Math.floor((list.availableWidth - (columns - 1) * Kirigami.Units.smallSpacing) / columns)
    readonly property real previewHeight: Kirigami.Units.gridUnit * 2.6

    // Sections with the controls not shown (and matching the search), in the catalogue's order.
    readonly property var sections: {
        const result = []
        for (const section of sectionOrder) {
            const ids = Object.keys(catalogue).filter(id => catalogue[id].section === section && chosen.indexOf(id) < 0
                && (query === "" || catalogue[id].title.toLowerCase().indexOf(query) >= 0
                    || section.toLowerCase().indexOf(query) >= 0))
            if (ids.length > 0) {
                result.push({ title: section, ids: ids })
            }
        }
        return result
    }
    readonly property bool everythingShown: Object.keys(catalogue).every(id => chosen.indexOf(id) >= 0)

    // Clicks inside the gallery don't close Control Centre.
    MouseArea { anchors.fill: parent }
    // A little more frost than the controls have: the gallery is words to read, and windows
    // behind it shouldn't show through as shapes.
    Rectangle {
        anchors.fill: parent
        radius: gallery.radius
        color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.42)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing * 1.5
        spacing: Kirigami.Units.largeSpacing

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            PlasmaComponents.Label {
                text: i18nc("@title", "Add Controls")
                font.weight: Font.Bold
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: i18nc("@info", "Click a control to add it to Control Centre.")
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                wrapMode: Text.Wrap
                opacity: 0.6
            }
        }

        // The search field: a capsule of its own inside the pane.
        GlassTile {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 1.9
            glass: false
            visible: !gallery.everythingShown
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
            }
        }

        PlasmaComponents.ScrollView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            PlasmaComponents.ScrollBar.horizontal.policy: PlasmaComponents.ScrollBar.AlwaysOff

            ColumnLayout {
                width: list.availableWidth
                spacing: Kirigami.Units.largeSpacing

                Repeater {
                    model: gallery.sections
                    delegate: ColumnLayout {
                        id: section
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        PlasmaComponents.Label {
                            text: section.modelData.title
                            font.weight: Font.DemiBold
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            opacity: 0.6
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing
                            Repeater {
                                model: section.modelData.ids
                                delegate: Card { host: gallery }
                            }
                        }
                    }
                }

                // Nothing to add, or nothing found.
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.gridUnit * 2
                    visible: gallery.sections.length === 0
                    spacing: Kirigami.Units.smallSpacing
                    Kirigami.Icon {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: Kirigami.Units.iconSizes.large
                        Layout.preferredHeight: Layout.preferredWidth
                        source: gallery.everythingShown ? "checkmark-symbolic" : "search-symbolic"
                        isMask: true
                        color: Kirigami.Theme.textColor
                        opacity: 0.35
                    }
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: gallery.everythingShown ? i18nc("@info", "Every control is in Control Centre.")
                                                      : i18nc("@info", "No controls match “%1”.", search.text.trim())
                        wrapMode: Text.Wrap
                        opacity: 0.6
                    }
                }
            }
        }

        // Restore Default Controls: a capsule button of its own.
        GlassTile {
            id: restore
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: restoreLabel.implicitWidth + Kirigami.Units.gridUnit * 2
            Layout.preferredHeight: Kirigami.Units.gridUnit * 1.8
            glass: false
            scale: restoreTap.pressed ? 0.94 : 1
            Behavior on scale { SpringAnimation { spring: 4.5; damping: 0.2; epsilon: 0.002 } }
            PlasmaComponents.Label {
                id: restoreLabel
                anchors.centerIn: parent
                text: i18nc("@action:button", "Restore Default Controls")
                font.pointSize: Kirigami.Theme.smallFont.pointSize
            }
            TapHandler {
                id: restoreTap
                onTapped: gallery.resetRequested()
            }
            Accessible.role: Accessible.Button
            Accessible.name: restoreLabel.text
            Accessible.onPressAction: gallery.resetRequested()
        }
    }

    // One control: drawn as it looks in Control Centre, its name below.
    component Card: Item {
        id: card
        required property string modelData
        required property Item host // the gallery (an inline component can't see its id)
        readonly property var info: card.host.catalogue[modelData]
        readonly property string size: info.size
        readonly property bool pointed: hover.hovered

        width: card.host.cardWidth
        height: card.host.previewHeight + name.implicitHeight + Kirigami.Units.smallSpacing

        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: i18nc("@action:button %1 is a control", "Add %1", info.title)
        Accessible.onPressAction: card.add()
        Keys.onSpacePressed: card.add()
        Keys.onReturnPressed: card.add()

        function add() {
            if (!pop.running) {
                pop.start()
            }
        }

        // Pops out of the gallery as it goes into Control Centre.
        SequentialAnimation {
            id: pop
            NumberAnimation { target: preview; property: "scale"; to: 1.12; duration: 90; easing.type: Easing.OutQuad }
            ParallelAnimation {
                NumberAnimation { target: preview; property: "scale"; to: 0.2; duration: 160; easing.type: Easing.InBack }
                NumberAnimation { target: card; property: "opacity"; to: 0; duration: 160 }
            }
            ScriptAction { script: card.host.addRequested(card.modelData) }
        }

        Item {
            id: preview
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            height: card.host.previewHeight
            // Gives like jelly when pressed.
            scale: tap.pressed ? 0.92 : 1
            Behavior on scale {
                enabled: !pop.running
                SpringAnimation { spring: 4.5; damping: 0.2; epsilon: 0.002 }
            }

            readonly property real disc: Math.round(card.host.previewHeight * 0.86)

            // The control's shape.
            GlassTile {
                id: shape
                anchors.centerIn: parent
                glass: false
                width: card.size === "circle" ? preview.disc
                     : card.size === "square" ? preview.disc
                     : preview.width - Kirigami.Units.smallSpacing
                height: card.size === "slider" ? Math.round(preview.disc * 0.5) : preview.disc
                radius: card.size === "square" ? Kirigami.Units.gridUnit * 0.7 : height / 2

                // A slider: its track filled part of the way, the symbol at the start.
                Rectangle {
                    visible: card.size === "slider"
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * 0.62
                    radius: height / 2
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.85)
                }
                // A pill: a round switch at its start, as in Control Centre.
                Rectangle {
                    id: pillDisc
                    visible: card.size === "pill"
                    x: 3
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.height - 6
                    height: width
                    radius: width / 2
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.1)
                }
                Kirigami.Icon {
                    width: Math.round(preview.disc * (card.size === "slider" ? 0.34 : 0.48))
                    height: width
                    x: card.size === "pill" ? pillDisc.x + (pillDisc.width - width) / 2
                     : card.size === "slider" ? Math.round(parent.height * 0.35)
                     : (parent.width - width) / 2
                    anchors.verticalCenter: parent.verticalCenter
                    source: card.info.icon
                    isMask: true
                    color: card.size === "slider" ? Kirigami.Theme.backgroundColor : Kirigami.Theme.textColor
                }
            }

            // The plus, springing in while the control is pointed at.
            Rectangle {
                readonly property real d: Kirigami.Units.gridUnit * 1.05
                width: d
                height: d
                radius: d / 2
                x: Math.min(shape.x + shape.width - d * 0.7, preview.width - d)
                y: shape.y - d * 0.3
                color: "#34c759"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.5)
                scale: card.pointed || card.activeFocus ? 1 : 0
                opacity: scale
                Behavior on scale { SpringAnimation { spring: 5; damping: 0.28; epsilon: 0.002 } }
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: Math.round(parent.d * 0.62)
                    height: width
                    source: "list-add-symbolic"
                    isMask: true
                    color: "white"
                }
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
        }

        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            id: tap
            onTapped: card.add()
        }
    }
}
