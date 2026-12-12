// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// A Control Centre control, like macOS Tahoe's, in either of its two sizes: a round button (a
// symbol on glass) or a wide pill (a round switch on the left, its name and state beside it).
// Its shape follows its size continuously, so while it is resized the disc slides to the left and
// the words fade in as the glass stretches, and back. A switch that is on turns its disc white
// with an accent-coloured symbol. In the pill the words open the control's page in System
// Settings (`details`), or do what the disc does.

import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore

GlassTile {
    id: button

    property string iconName
    property string title
    property string subtitle
    property bool checkable: false
    property bool checked: false
    property bool available: true
    property bool details: false

    signal clicked()
    signal detailsRequested()

    readonly property bool on: checkable && checked && available
    // 0 round .. 1 a full pill (two cells wide).
    readonly property real wide: Math.max(0, Math.min(1, (width / Math.max(1, height) - 1) / 1.1))
    readonly property real inset: Math.round(height * 0.13) * wide
    readonly property string stateText: subtitle !== "" ? subtitle
        : checkable ? (on ? i18nc("@info control is on", "On") : i18nc("@info control is off", "Off")) : ""

    radius: height / 2
    opacity: available ? 1 : 0.45

    activeFocusOnTab: available
    Accessible.role: checkable ? Accessible.CheckBox : Accessible.Button
    Accessible.name: title
    Accessible.description: stateText
    Accessible.checkable: checkable
    Accessible.checked: checked
    Accessible.onPressAction: if (available) button.clicked()
    Keys.onSpacePressed: if (available) button.clicked()
    Keys.onReturnPressed: if (available) button.clicked()

    // The disc: the whole button when round, the switch at the left of the pill.
    Item {
        id: disc
        x: button.inset
        y: button.inset
        width: button.height - 2 * button.inset
        height: width
        scale: discTap.pressed ? 0.93 : 1
        // Gives like jelly: let go, it springs back past its size and settles.
        Behavior on scale { SpringAnimation { spring: 4.5; damping: 0.2; epsilon: 0.002 } }

        // Its own pane inside the pill, faded in as the pill forms (round, the glass is the pane).
        GlassTile {
            anchors.fill: parent
            glass: false
            visible: opacity > 0
            opacity: button.on ? 1 : button.wide
        }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "white"
            visible: button.on
        }
        Kirigami.Icon {
            anchors.centerIn: parent
            width: Math.round(button.height * 0.36)
            height: width
            source: button.iconName
            isMask: true
            color: button.on ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
        }
        TapHandler {
            id: discTap
            enabled: button.available
            onTapped: button.clicked()
        }
    }

    // The name and state, beside the disc in the pill.
    Column {
        id: words
        x: disc.x + disc.width + Math.round(button.height * 0.12)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, button.width - x - Math.round(button.height * 0.16))
        opacity: Math.max(0, (button.wide - 0.6) / 0.4)
        visible: opacity > 0
        spacing: 0

        // Long names shrink a little to fit, or take two lines when there is no state under them
        // ("Screen Mirroring"), as on a Mac.
        PlasmaComponents.Label {
            width: parent.width
            text: button.title
            font.weight: Font.DemiBold
            fontSizeMode: Text.HorizontalFit
            minimumPointSize: Kirigami.Theme.defaultFont.pointSize * 0.85
            wrapMode: button.stateText === "" ? Text.WordWrap : Text.NoWrap
            maximumLineCount: button.stateText === "" ? 2 : 1
            lineHeight: 0.9
            elide: Text.ElideRight
        }
        PlasmaComponents.Label {
            width: parent.width
            text: button.stateText
            visible: text !== ""
            opacity: 0.75
            elide: Text.ElideRight
        }
        TapHandler {
            enabled: button.available && words.visible
            onTapped: button.details ? button.detailsRequested() : button.clicked()
        }
    }

    PlasmaCore.ToolTipArea {
        anchors.fill: parent
        mainText: button.title
        // Not while Control Centre is being edited (its controls don't work then).
        active: button.wide < 0.5 && button.enabled
    }
}
