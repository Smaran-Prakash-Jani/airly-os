// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// Edit Controls' gallery, like macOS Tahoe's: a pane of glass beside Control Centre listing the
// controls not shown, by section. A click on one (or its plus) adds it at the end.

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

    // Sections with the controls not shown, in the catalogue's order.
    readonly property var sections: {
        const result = []
        for (const section of sectionOrder) {
            const ids = Object.keys(catalogue).filter(id => catalogue[id].section === section && chosen.indexOf(id) < 0)
            if (ids.length > 0) {
                result.push({ title: section, ids: ids })
            }
        }
        return result
    }

    // Clicks inside the gallery don't close Control Centre.
    MouseArea { anchors.fill: parent }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing * 1.5
        spacing: Kirigami.Units.smallSpacing

        PlasmaComponents.Label {
            text: i18nc("@title", "Add Controls")
            font.weight: Font.Bold
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.15
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            visible: gallery.sections.length === 0
            text: i18nc("@info", "Every control is in Control Centre.")
            wrapMode: Text.Wrap
            opacity: 0.7
        }

        PlasmaComponents.ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth

            ColumnLayout {
                width: parent.width
                spacing: Kirigami.Units.smallSpacing

                Repeater {
                    model: gallery.sections
                    delegate: ColumnLayout {
                        id: section
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 2

                        PlasmaComponents.Label {
                            Layout.topMargin: Kirigami.Units.smallSpacing
                            text: section.modelData.title
                            font.weight: Font.DemiBold
                            opacity: 0.65
                        }
                        Repeater {
                            model: section.modelData.ids
                            delegate: PlasmaComponents.ItemDelegate {
                                id: row
                                required property string modelData
                                Layout.fillWidth: true
                                onClicked: gallery.addRequested(row.modelData)
                                contentItem: RowLayout {
                                    spacing: Kirigami.Units.largeSpacing
                                    GlassTile {
                                        Layout.preferredWidth: Kirigami.Units.gridUnit * 1.8
                                        Layout.preferredHeight: Layout.preferredWidth
                                        glass: false
                                        Kirigami.Icon {
                                            anchors.centerIn: parent
                                            width: parent.width * 0.5
                                            height: width
                                            source: gallery.catalogue[row.modelData].icon
                                            isMask: true
                                            color: Kirigami.Theme.textColor
                                        }
                                    }
                                    PlasmaComponents.Label {
                                        Layout.fillWidth: true
                                        text: gallery.catalogue[row.modelData].title
                                        elide: Text.ElideRight
                                    }
                                    Kirigami.Icon {
                                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                        Layout.preferredHeight: Layout.preferredWidth
                                        source: "list-add-symbolic"
                                        isMask: true
                                        color: Kirigami.Theme.textColor
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        PlasmaComponents.ToolButton {
            Layout.alignment: Qt.AlignHCenter
            text: i18nc("@action:button", "Restore Default Controls")
            onClicked: gallery.resetRequested()
        }
    }
}
