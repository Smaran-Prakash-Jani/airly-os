// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// A wide Control Centre switch, like macOS Tahoe's Wi-Fi and Focus: a round switch on the left
// (a white disc with an accent symbol when on) and its name, with the current state under it.
// The round part switches; the words open the matching page of System Settings.

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

GlassTile {
    id: pill

    property string iconName
    property string title
    property string subtitle
    property bool checked: false
    property bool available: true

    signal toggled()
    signal detailsRequested()

    opacity: available ? 1 : 0.45

    RowLayout {
        anchors.fill: parent
        anchors.margins: Math.round(pill.height * 0.13)
        anchors.rightMargin: Math.round(pill.height * 0.25)
        spacing: Math.round(pill.height * 0.15)

        GlassTile {
            id: knob
            Layout.preferredWidth: parent.height
            Layout.preferredHeight: parent.height
            glass: false
            lit: pill.checked && pill.available
            scale: knobTap.pressed ? 0.92 : 1
            Behavior on scale { NumberAnimation { duration: Kirigami.Units.shortDuration } }

            activeFocusOnTab: pill.available
            Accessible.role: Accessible.CheckBox
            Accessible.name: pill.title
            Accessible.description: pill.subtitle
            Accessible.checkable: true
            Accessible.checked: pill.checked
            Accessible.onPressAction: pill.toggled()
            Keys.onSpacePressed: pill.toggled()
            Keys.onReturnPressed: pill.toggled()

            Kirigami.Icon {
                anchors.centerIn: parent
                width: Math.round(parent.width * 0.48)
                height: width
                source: pill.iconName
                isMask: true
                color: knob.ink
            }
            TapHandler {
                id: knobTap
                enabled: pill.available
                onTapped: pill.toggled()
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: pill.title
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: pill.subtitle
                visible: text !== ""
                opacity: 0.75
                elide: Text.ElideRight
            }
            TapHandler {
                onTapped: pill.detailsRequested()
            }
        }
    }
}
