/*
    SPDX-FileCopyrightText: 2026 Airly OS contributors
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: root

    component Caption: QQC2.Label {
        Layout.fillWidth: true
        Layout.maximumWidth: Kirigami.Units.gridUnit * 26
        wrapMode: Text.Wrap
        font: Kirigami.Theme.smallFont
        opacity: 0.75
    }

    // One slider row: a name on the left, the slider, and its value or two end labels.
    component PictureSlider: RowLayout {
        id: row
        property alias from: slider.from
        property alias to: slider.to
        property alias stepSize: slider.stepSize
        property int value
        property string leftText
        property string rightText
        property string valueText
        signal moved(int value)

        spacing: Kirigami.Units.smallSpacing

        QQC2.Label {
            visible: row.leftText !== ""
            text: row.leftText
            opacity: 0.75
        }
        QQC2.Slider {
            id: slider
            Layout.preferredWidth: Kirigami.Units.gridUnit * 13
            value: row.value
            onMoved: row.moved(Math.round(value))
            Accessible.name: row.Kirigami.FormData.label
        }
        QQC2.Label {
            visible: row.rightText !== ""
            text: row.rightText
            opacity: 0.75
        }
        QQC2.Label {
            visible: row.valueText !== ""
            text: row.valueText
            font.features: { "tnum": 1 }
            Layout.minimumWidth: Kirigami.Units.gridUnit * 2.5
        }
    }

    // A text size choice: a little picture of the screen with lines of "text" in it, smaller the
    // more space it gives, and how large the screen looks.
    component SizeTile: QQC2.AbstractButton {
        id: tile
        required property var size
        readonly property bool current: Math.abs(kcm.scale - size.scale) < 0.01

        implicitWidth: Kirigami.Units.gridUnit * 6.5
        implicitHeight: screenPicture.height + caption.implicitHeight + Kirigami.Units.smallSpacing * 2
        Accessible.role: Accessible.RadioButton
        Accessible.name: caption.plain.replace("<br>", " ")
        Accessible.checked: current

        Rectangle {
            id: screenPicture
            width: parent.width
            height: width * 0.62
            radius: Kirigami.Units.smallSpacing * 2
            color: Kirigami.Theme.backgroundColor
            border.width: tile.current ? 2 : 1 / Screen.devicePixelRatio
            border.color: tile.current ? Kirigami.Theme.highlightColor
                        : Qt.alpha(Kirigami.Theme.textColor, tile.hovered ? 0.35 : 0.18)

            // Lines of text: as large as the text would be at this size.
            Column {
                anchors.fill: parent
                anchors.margins: Kirigami.Units.smallSpacing * 2
                spacing: lineHeight * 0.7
                clip: true
                readonly property real lineHeight: Math.max(2, 3.2 * tile.size.scale)
                Repeater {
                    model: 12
                    Rectangle {
                        required property int index
                        width: parent.width * (index % 3 === 2 ? 0.55 : 0.9)
                        height: parent.lineHeight
                        radius: height / 2
                        color: Qt.alpha(Kirigami.Theme.textColor, 0.28)
                    }
                }
            }
        }
        QQC2.Label {
            id: caption
            anchors.top: screenPicture.bottom
            anchors.topMargin: Kirigami.Units.smallSpacing
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            // The chosen size is bold through its text: a whole font plus font.bold stops the page
            // from loading.
            font: Kirigami.Theme.smallFont
            textFormat: Text.StyledText
            readonly property string plain: (tile.size.recommended ? i18nc("@label text size choice", "Default") + "<br>" : "")
                + i18nc("@label how large the screen looks, in pixels", "%1 × %2", tile.size.width, tile.size.height)
            text: tile.current ? "<b>" + plain + "</b>" : plain
        }
        onClicked: kcm.setScale(size.scale)
    }

    Kirigami.FormLayout {
        QQC2.ComboBox {
            Kirigami.FormData.label: i18nc("@label:listbox", "Screen:")
            visible: kcm.screens.length > 1
            model: kcm.screens
            textRole: "label"
            currentIndex: kcm.screen
            onActivated: index => kcm.screen = index
        }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: kcm.error !== ""
            type: Kirigami.MessageType.Warning
            text: kcm.error
        }

        // Text size --------------------------------------------------------------------------
        ColumnLayout {
            Kirigami.FormData.label: i18nc("@label", "Text size:")
            spacing: Kirigami.Units.smallSpacing
            visible: kcm.sizes.length > 0

            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Repeater {
                    model: kcm.sizes
                    SizeTile {
                        required property var modelData
                        size: modelData
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                QQC2.Label {
                    text: i18nc("@label left end of the text size choices", "Larger Text")
                    font: Kirigami.Theme.smallFont
                    opacity: 0.75
                }
                Item { Layout.fillWidth: true }
                QQC2.Label {
                    text: i18nc("@label right end of the text size choices", "More Space")
                    font: Kirigami.Theme.smallFont
                    opacity: 0.75
                }
            }
            Caption {
                text: i18nc("@info", "Default is picked for the size and sharpness of this screen, so text looks about as large as on a Mac. Whole-quarter sizes keep everything sharpest.")
            }
        }

        // Picture ----------------------------------------------------------------------------
        Item {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18nc("@title:group", "Picture")
        }

        QQC2.ComboBox {
            Kirigami.FormData.label: i18nc("@label:listbox", "Preset:")
            model: kcm.presets.concat([i18nc("@item picture preset", "Custom")])
            currentIndex: kcm.preset >= 0 ? kcm.preset : kcm.presets.length
            onActivated: index => {
                if (index < kcm.presets.length) {
                    kcm.applyPreset(index)
                }
            }
        }

        PictureSlider {
            Kirigami.FormData.label: i18nc("@label:slider", "Contrast:")
            from: 50; to: 150; stepSize: 1
            value: kcm.contrast
            valueText: i18nc("@label percent", "%1%", kcm.contrast)
            onMoved: value => kcm.contrast = value
        }
        PictureSlider {
            Kirigami.FormData.label: i18nc("@label:slider", "Gamma:")
            from: 160; to: 280; stepSize: 5
            value: kcm.gamma
            valueText: (kcm.gamma / 100).toLocaleString(Qt.locale(), "f", 2)
            onMoved: value => kcm.gamma = value
        }
        Caption {
            text: i18nc("@info", "2.20 is standard. Higher makes the mid-tones darker and richer, lower makes them lighter.")
        }
        PictureSlider {
            Kirigami.FormData.label: i18nc("@label:slider", "Saturation:")
            from: 50; to: 180; stepSize: 1
            value: kcm.saturation
            valueText: i18nc("@label percent", "%1%", kcm.saturation)
            onMoved: value => kcm.saturation = value
        }
        PictureSlider {
            Kirigami.FormData.label: i18nc("@label:slider", "Colour temperature:")
            from: -100; to: 100; stepSize: 1
            value: kcm.warmth
            leftText: i18nc("@item:inrange", "Warmer")
            rightText: i18nc("@item:inrange", "Cooler")
            onMoved: value => kcm.warmth = value
        }

        Item {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18nc("@title:group", "Colour Balance")
        }
        PictureSlider {
            Kirigami.FormData.label: i18nc("@label:slider", "Red:")
            from: 50; to: 100; stepSize: 1
            value: kcm.red
            valueText: i18nc("@label percent", "%1%", kcm.red)
            onMoved: value => kcm.red = value
        }
        PictureSlider {
            Kirigami.FormData.label: i18nc("@label:slider", "Green:")
            from: 50; to: 100; stepSize: 1
            value: kcm.green
            valueText: i18nc("@label percent", "%1%", kcm.green)
            onMoved: value => kcm.green = value
        }
        PictureSlider {
            Kirigami.FormData.label: i18nc("@label:slider", "Blue:")
            from: 50; to: 100; stepSize: 1
            value: kcm.blue
            valueText: i18nc("@label percent", "%1%", kcm.blue)
            onMoved: value => kcm.blue = value
        }

        QQC2.Button {
            Kirigami.FormData.label: " "
            text: i18nc("@action:button", "Reset Picture")
            icon.name: "edit-reset"
            enabled: !kcm.standard
            onClicked: kcm.reset()
        }
        Caption {
            text: i18nc("@info", "Changes show straight away. They go into the screen's own gamma table, so they cost no speed, and Night Light still works on top.")
        }
    }
}
