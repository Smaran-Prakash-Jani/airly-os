// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// What the on-screen display shows. A level (volume, brightness...) is drawn as the Control
// Centre's slider: a rounded track filled with white, with the symbol inside on the left, and
// the name of the device above it when Plasma gives one. A message (e.g. "Microphone muted")
// is its symbol and text on one line.

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

ColumnLayout {
    id: root

    // Set by Plasma: how long the display stays (ms), the value (a number for a level, otherwise
    // the text), the largest value, the device name for a level, and the symbol.
    property int timeout: 1800
    property var osdValue
    property int osdMaxValue: 100
    property string osdAdditionalText: ""
    property string icon
    property bool showingProgress: false

    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    readonly property real level: Number(osdValue) || 0
    readonly property real ratio: osdMaxValue > 0 ? Math.max(0, Math.min(1, level / osdMaxValue)) : 0
    readonly property string symbol: icon + (Application.layoutDirection === Qt.RightToLeft ? "-rtl" : "")
    // The level's symbol, drawn in one colour like the Control Centre's. Plasma names the display
    // brightness "video-display-brightness", which icon themes lack (KDE would then show a
    // monitor), so it becomes the sun; volume and microphone names have a symbolic form as is.
    readonly property string levelSymbol: {
        const name = icon.replace(/-symbolic$/, "")
        if (name.startsWith("video-display-brightness") || name === "display-brightness") {
            return "display-brightness-symbolic"
        }
        if (name.startsWith("input-keyboard-brightness")) {
            return "keyboard-brightness-symbolic"
        }
        return name + "-symbolic"
    }

    spacing: Kirigami.Units.smallSpacing

    PlasmaComponents3.Label {
        Layout.fillWidth: true
        visible: root.showingProgress && text !== ""
        text: root.osdAdditionalText
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.weight: Font.DemiBold
    }

    // A level.
    Rectangle {
        id: track
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(Kirigami.Units.gridUnit * 1.4)
        visible: root.showingProgress
        radius: height / 2
        color: root.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08)

        Accessible.role: Accessible.ProgressBar
        Accessible.name: root.osdAdditionalText
        Accessible.description: i18nc("Percentage value", "%1%", Math.round(root.level))

        // The fill always keeps a full circle at its end, so the symbol stays inside it. Above
        // 100 % (louder than the speaker's normal maximum) it turns orange, as a warning.
        Rectangle {
            height: parent.height
            width: parent.height + (parent.width - parent.height) * root.ratio
            radius: height / 2
            color: root.level > 100 ? Kirigami.Theme.neutralTextColor : (root.dark ? Qt.rgba(1, 1, 1, 0.92) : "white")
            Behavior on width {
                NumberAnimation {
                    duration: Kirigami.Units.shortDuration
                    easing.type: Easing.OutCubic
                }
            }
        }

        Kirigami.Icon {
            anchors.left: parent.left
            anchors.leftMargin: (parent.height - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            width: Kirigami.Units.iconSizes.small
            height: width
            source: root.levelSymbol
            fallback: root.icon
            isMask: true
            color: "#6e6e73" // on the white fill, in light and dark alike
        }
    }

    // A message.
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        visible: !root.showingProgress
        spacing: Kirigami.Units.largeSpacing

        Kirigami.Icon {
            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
            source: root.symbol
            visible: valid
        }

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: root.showingProgress ? "" : String(root.osdValue ?? "")
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font.weight: Font.DemiBold
        }
    }
}
