// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// A switch of the Control Centre: a round button that lights up in the accent colour when on,
// with a title and a line about the current state beside it. The round button switches; the
// words open the matching page of System Settings.

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

RowLayout {
    id: toggle

    property string title
    property string subtitle
    property string iconName
    property bool checked
    property bool available: true

    signal toggled()
    signal detailsRequested()

    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark

    spacing: Kirigami.Units.largeSpacing
    opacity: available ? 1 : 0.5

    Rectangle {
        id: knob

        readonly property bool lit: toggle.checked && toggle.available

        Layout.preferredWidth: Kirigami.Units.gridUnit * 1.75
        Layout.preferredHeight: Layout.preferredWidth
        radius: width / 2
        color: lit ? Kirigami.Theme.highlightColor
                   : (toggle.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08))
        Behavior on color {
            ColorAnimation { duration: Kirigami.Units.shortDuration }
        }

        activeFocusOnTab: toggle.available
        Accessible.role: Accessible.CheckBox
        Accessible.name: toggle.title
        Accessible.description: toggle.subtitle
        Accessible.checkable: true
        Accessible.checked: toggle.checked
        Accessible.onPressAction: toggle.toggled()
        Keys.onSpacePressed: toggle.toggled()
        Keys.onReturnPressed: toggle.toggled()

        Kirigami.Icon {
            anchors.centerIn: parent
            width: Kirigami.Units.iconSizes.small
            height: width
            source: toggle.iconName
            isMask: true
            color: knob.lit ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
        }

        // A thin ring while the keyboard is on this switch.
        Rectangle {
            anchors.fill: parent
            anchors.margins: -2
            radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: Kirigami.Theme.focusColor
            visible: knob.activeFocus
        }

        MouseArea {
            anchors.fill: parent
            enabled: toggle.available
            cursorShape: Qt.PointingHandCursor
            onClicked: toggle.toggled()
        }
    }

    // The words: they open the settings page.
    Item {
        Layout.fillWidth: true
        implicitWidth: labels.implicitWidth
        implicitHeight: labels.implicitHeight

        ColumnLayout {
            id: labels
            width: parent.width
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0

            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: toggle.title
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: toggle.subtitle
                visible: text !== ""
                font: Kirigami.Theme.smallFont
                opacity: 0.65
                elide: Text.ElideRight
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: toggle.detailsRequested()
        }
    }
}
