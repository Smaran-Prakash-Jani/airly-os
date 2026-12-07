// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// The Control Centre slider: a thick rounded track that fills with white up to a round knob,
// with the control's symbol inside on the left (clicking the symbol emits iconClicked, e.g. to
// mute). `value` is only ever set from outside, so it always shows the real state; dragging,
// the wheel and the arrow keys emit `moved` with the new value.

import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: slider

    property real from: 0
    property real to: 1
    property real value: 0
    property real stepSize: (to - from) / 20
    property string iconName
    property string name

    signal moved(real value)
    signal iconClicked()

    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    readonly property real ratio: to > from ? Math.max(0, Math.min(1, (value - from) / (to - from))) : 0

    function move(newValue) {
        slider.moved(Math.max(from, Math.min(to, newValue)))
    }

    implicitWidth: Kirigami.Units.gridUnit * 12
    implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.4)

    activeFocusOnTab: true
    Accessible.role: Accessible.Slider
    Accessible.name: name
    Accessible.onIncreaseAction: move(value + stepSize)
    Accessible.onDecreaseAction: move(value - stepSize)
    Keys.onRightPressed: move(value + stepSize)
    Keys.onUpPressed: move(value + stepSize)
    Keys.onLeftPressed: move(value - stepSize)
    Keys.onDownPressed: move(value - stepSize)

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: slider.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08)
        border.width: slider.activeFocus ? 2 : 0
        border.color: Kirigami.Theme.focusColor

        // The fill always keeps a full circle at its end, so the knob sits inside it.
        Rectangle {
            id: fill
            height: parent.height
            width: parent.height + (parent.width - parent.height) * slider.ratio
            radius: height / 2
            color: slider.dark ? Qt.rgba(1, 1, 1, 0.92) : "white"
        }

        Rectangle {
            x: fill.width - width
            width: parent.height
            height: parent.height
            radius: height / 2
            color: "white"
            border.width: 1
            border.color: Qt.rgba(0, 0, 0, 0.12)
        }
    }

    MouseArea {
        anchors.fill: parent
        preventStealing: true
        cursorShape: Qt.PointingHandCursor

        function valueAt(x) {
            const usable = width - height
            return slider.from + (slider.to - slider.from) * Math.max(0, Math.min(1, (x - height / 2) / usable))
        }

        onPressed: mouse => {
            slider.forceActiveFocus()
            slider.move(valueAt(mouse.x))
        }
        onPositionChanged: mouse => slider.move(valueAt(mouse.x))
        onWheel: wheel => slider.move(slider.value + (wheel.angleDelta.y > 0 ? slider.stepSize : -slider.stepSize))
    }

    Kirigami.Icon {
        anchors.left: parent.left
        anchors.leftMargin: (parent.height - width) / 2
        anchors.verticalCenter: parent.verticalCenter
        width: Kirigami.Units.iconSizes.small
        height: width
        source: slider.iconName
        isMask: true
        color: "#6e6e73" // on the white fill, in light and dark alike

        MouseArea {
            anchors.fill: parent
            anchors.margins: -Kirigami.Units.smallSpacing
            cursorShape: Qt.PointingHandCursor
            onClicked: slider.iconClicked()
        }
    }
}
