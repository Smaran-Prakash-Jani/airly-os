// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// A Control Centre slider, like macOS Tahoe's Display and Sound: a title, then a thin line that
// fills from the left between a small and a large icon. Drag or click anywhere on the line, roll
// the wheel, or use the arrow keys. `value` is only ever set from outside, so it always shows the
// real state; changes are asked for through `moved`. The small icon can be clicked (to mute).
// Anything put in `trailing` sits at the right end, such as a button for the output device.

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

GlassTile {
    id: slider

    property string title
    property real from: 0
    property real to: 1
    property real value: 0
    property real stepSize: (to - from) / 20
    property string lowIcon
    property string highIcon
    default property alias trailing: end.data

    signal moved(real value)
    signal lowIconClicked()

    readonly property real ratio: to > from ? Math.max(0, Math.min(1, (value - from) / (to - from))) : 0

    function move(newValue) {
        slider.moved(Math.max(from, Math.min(to, newValue)))
    }

    radius: Math.round(height * 0.34)
    activeFocusOnTab: true
    Accessible.role: Accessible.Slider
    Accessible.name: title
    Accessible.onIncreaseAction: move(value + stepSize)
    Accessible.onDecreaseAction: move(value - stepSize)
    Keys.onRightPressed: move(value + stepSize)
    Keys.onUpPressed: move(value + stepSize)
    Keys.onLeftPressed: move(value - stepSize)
    Keys.onDownPressed: move(value - stepSize)

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: Math.round(slider.height * 0.24)
        anchors.rightMargin: Math.round(slider.height * 0.24)
        anchors.topMargin: Math.round(slider.height * 0.16)
        anchors.bottomMargin: Math.round(slider.height * 0.16)
        spacing: 0

        PlasmaComponents.Label {
            text: slider.title
            font.weight: Font.DemiBold
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Kirigami.Units.largeSpacing

            Kirigami.Icon {
                Layout.preferredWidth: Kirigami.Units.iconSizes.small * 0.85
                Layout.preferredHeight: Layout.preferredWidth
                source: slider.lowIcon
                isMask: true
                color: Kirigami.Theme.textColor
                TapHandler { onTapped: slider.lowIconClicked() }
            }
            Item {
                id: track
                Layout.fillWidth: true
                Layout.fillHeight: true

                Rectangle {
                    id: line
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 4
                    radius: height / 2
                    color: Qt.alpha(Kirigami.Theme.textColor, slider.dark ? 0.22 : 0.16)
                    Rectangle {
                        width: Math.max(parent.height, parent.width * slider.ratio)
                        height: parent.height
                        radius: parent.radius
                        color: Kirigami.Theme.textColor
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    preventStealing: true
                    function at(x) {
                        slider.move(slider.from + (slider.to - slider.from) * Math.max(0, Math.min(1, x / width)))
                    }
                    onPressed: mouse => {
                        slider.forceActiveFocus()
                        at(mouse.x)
                    }
                    onPositionChanged: mouse => { if (pressed) at(mouse.x) }
                    onWheel: wheel => slider.move(slider.value + (wheel.angleDelta.y > 0 ? 1 : -1) * slider.stepSize)
                }
            }
            Kirigami.Icon {
                Layout.preferredWidth: Kirigami.Units.iconSizes.small * 1.1
                Layout.preferredHeight: Layout.preferredWidth
                source: slider.highIcon
                isMask: true
                color: Kirigami.Theme.textColor
            }
            Item {
                id: end
                Layout.preferredWidth: childrenRect.width
                Layout.preferredHeight: childrenRect.height
                visible: children.length > 0
            }
        }
    }
}
