/*
    SPDX-FileCopyrightText: 2026 Vanguard OS contributors
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: root

    // What a gesture can do; ids match KWin script vanguard-gestures.
    readonly property var actions: [
        { value: "none", text: i18nc("@item:inlistbox gesture action", "Nothing") },
        { value: "overview", text: i18nc("@item:inlistbox gesture action", "Mission Control") },
        { value: "appexpose", text: i18nc("@item:inlistbox gesture action", "App Exposé (the front app's windows)") },
        { value: "allwindows", text: i18nc("@item:inlistbox gesture action", "All windows") },
        { value: "next-space", text: i18nc("@item:inlistbox gesture action", "Next Space") },
        { value: "previous-space", text: i18nc("@item:inlistbox gesture action", "Previous Space") },
        { value: "launchpad", text: i18nc("@item:inlistbox gesture action", "Launchpad") },
        { value: "showdesktop", text: i18nc("@item:inlistbox gesture action", "Show Desktop") },
        { value: "search", text: i18nc("@item:inlistbox gesture action", "Search") },
        { value: "fullscreen", text: i18nc("@item:inlistbox gesture action", "Enter or leave full screen") },
        { value: "minimize", text: i18nc("@item:inlistbox gesture action", "Minimise the window") },
        { value: "close", text: i18nc("@item:inlistbox gesture action", "Close the window") },
        { value: "screenshot", text: i18nc("@item:inlistbox gesture action", "Take a screenshot") },
        { value: "lock", text: i18nc("@item:inlistbox gesture action", "Lock the screen") },
    ]

    component Caption: QQC2.Label {
        Layout.maximumWidth: Kirigami.Units.gridUnit * 24
        wrapMode: Text.Wrap
        font: Kirigami.Theme.smallFont
        color: Kirigami.Theme.disabledTextColor
    }

    // A small picture of the gesture: one dot per finger, and which way they move.
    component Glyph: Item {
        id: glyph
        property int fingers: 3
        property string motion: "Up" // Up, Down, Left, Right, In or Out
        implicitWidth: Kirigami.Units.gridUnit * 3
        implicitHeight: Kirigami.Units.gridUnit * 1.5

        Row {
            id: dots
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Repeater {
                model: glyph.fingers
                Rectangle {
                    width: 6
                    height: 6
                    radius: 3
                    color: Kirigami.Theme.highlightColor
                }
            }
        }
        Kirigami.Icon {
            anchors.left: dots.right
            anchors.leftMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            width: Kirigami.Units.iconSizes.small
            height: width
            source: glyph.motion === "Up" ? "go-up" : glyph.motion === "Down" ? "go-down"
                  : glyph.motion === "Left" ? "go-previous" : glyph.motion === "Right" ? "go-next"
                  : glyph.motion === "In" ? "zoom-out" : "zoom-in"
        }
    }

    // One gesture: its picture and what it does.
    component GestureRow: RowLayout {
        id: row
        property int fingers: 3
        property string kind: "Swipe"
        property string motion: "Up"
        readonly property string key: kind + fingers + motion
        spacing: Kirigami.Units.smallSpacing

        Glyph {
            fingers: row.fingers
            motion: row.motion
        }
        QQC2.ComboBox {
            Layout.minimumWidth: Kirigami.Units.gridUnit * 14
            model: root.actions
            textRole: "text"
            valueRole: "value"
            currentIndex: kcm.revision >= 0 ? Math.max(0, root.actions.findIndex(action => action.value === kcm.choice(row.key))) : 0
            onActivated: kcm.setChoice(row.key, currentValue)
        }
    }

    Kirigami.FormLayout {
        Caption {
            text: i18nc("@info", "Gestures work on a laptop's trackpad. In a virtual machine the trackpad acts as a mouse, so gestures don't arrive there.")
        }

        // Three fingers ////////////////////////////////////////////////////////
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18nc("@title:group", "Three fingers")
        }
        GestureRow { Kirigami.FormData.label: i18nc("@label", "Swipe up:"); fingers: 3; motion: "Up" }
        GestureRow { Kirigami.FormData.label: i18nc("@label", "Swipe down:"); fingers: 3; motion: "Down" }
        GestureRow { Kirigami.FormData.label: i18nc("@label", "Swipe left:"); fingers: 3; motion: "Left" }
        GestureRow { Kirigami.FormData.label: i18nc("@label", "Swipe right:"); fingers: 3; motion: "Right" }
        GestureRow { Kirigami.FormData.label: i18nc("@label", "Pinch:"); fingers: 3; kind: "Pinch"; motion: "In" }
        GestureRow { Kirigami.FormData.label: i18nc("@label", "Spread:"); fingers: 3; kind: "Pinch"; motion: "Out" }

        // Four fingers /////////////////////////////////////////////////////////
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18nc("@title:group", "Four fingers")
        }
        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Swipe:")
            spacing: Kirigami.Units.smallSpacing
            Glyph { fingers: 4; motion: "Up" }
            Caption {
                text: i18nc("@info", "Up for Mission Control, left and right between Spaces. These follow your fingers as they move.")
            }
        }
        GestureRow { Kirigami.FormData.label: i18nc("@label", "Pinch:"); fingers: 4; kind: "Pinch"; motion: "In" }
        GestureRow { Kirigami.FormData.label: i18nc("@label", "Spread:"); fingers: 4; kind: "Pinch"; motion: "Out" }

        // Five fingers /////////////////////////////////////////////////////////
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18nc("@title:group", "Five fingers")
        }
        GestureRow { Kirigami.FormData.label: i18nc("@label", "Swipe up:"); fingers: 5; motion: "Up" }
        GestureRow { Kirigami.FormData.label: i18nc("@label", "Swipe down:"); fingers: 5; motion: "Down" }
        GestureRow { Kirigami.FormData.label: i18nc("@label", "Swipe left:"); fingers: 5; motion: "Left" }
        GestureRow { Kirigami.FormData.label: i18nc("@label", "Swipe right:"); fingers: 5; motion: "Right" }
        GestureRow { Kirigami.FormData.label: i18nc("@label", "Pinch:"); fingers: 5; kind: "Pinch"; motion: "In" }
        GestureRow { Kirigami.FormData.label: i18nc("@label", "Spread:"); fingers: 5; kind: "Pinch"; motion: "Out" }

        Item { Kirigami.FormData.isSection: true }
        QQC2.Button {
            text: i18nc("@action:button", "Restore Defaults")
            icon.name: "edit-undo"
            enabled: !kcm.atDefaults
            onClicked: kcm.restoreDefaults()
        }
    }
}
