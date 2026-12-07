// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// One row of a menu-bar menu, like a Mac's: text, and a check mark when it is the current choice.

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

PlasmaComponents.ItemDelegate {
    id: row
    property bool current: false
    property string detail
    Layout.fillWidth: true
    leftPadding: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
    rightPadding: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
    topPadding: Kirigami.Units.smallSpacing + 1
    bottomPadding: Kirigami.Units.smallSpacing + 1
    contentItem: RowLayout {
        spacing: Kirigami.Units.smallSpacing
        Kirigami.Icon {
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
            source: "checkmark-symbolic"
            isMask: true
            color: row.hovered ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
            opacity: row.current ? 1 : 0
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            text: row.text
            color: row.hovered ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
        }
        PlasmaComponents.Label {
            text: row.detail
            visible: text !== ""
            opacity: 0.55
            color: row.hovered ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
        }
    }
}
