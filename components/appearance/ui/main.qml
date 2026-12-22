/*
    SPDX-FileCopyrightText: 2026 Airly OS contributors
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.airlyos.shell as Shell

KCM.SimpleKCM {
    id: root

    readonly property string wallpaperDir: "file:///usr/share/wallpapers/AirlyTide/contents/"
    readonly property real tileRadius: Kirigami.Units.smallSpacing * 2

    // The scheme's own accent: gel blue, lighter in dark mode so it stays readable.
    readonly property color defaultAccent: kcm.theme === 0 ? "#3d5bd9" : "#a3bdff"

    function profileName(profile) {
        switch (profile) {
        case "power-saver":
            return i18nc("@option:radio power mode", "Battery saver");
        case "balanced":
            return i18nc("@option:radio power mode", "Balanced");
        case "performance":
            return i18nc("@option:radio power mode", "Performance");
        }
        return profile;
    }

    // A preview of the desktop in light, dark or both, used to pick the appearance.
    component ThemeTile: QQC2.AbstractButton {
        id: tile

        property url image
        property url secondImage // shown on the right half, for Automatic

        // Checked state comes from the setting, not from clicking.
        implicitWidth: Kirigami.Units.gridUnit * 9
        implicitHeight: preview.height + label.implicitHeight + Kirigami.Units.smallSpacing * 2
        Accessible.role: Accessible.RadioButton
        Accessible.name: text

        Image {
            id: firstSource
            visible: false
            source: tile.image
            sourceSize.width: 360
            fillMode: Image.PreserveAspectCrop
        }
        Image {
            id: secondSource
            visible: false
            source: tile.secondImage
            sourceSize.width: 360
            fillMode: Image.PreserveAspectCrop
        }

        Item {
            id: preview
            width: tile.width
            height: Math.round(width * 10 / 16)

            Kirigami.ShadowedTexture {
                anchors.fill: parent
                radius: root.tileRadius
                source: firstSource
            }
            Item {
                visible: tile.secondImage.toString() !== ""
                anchors {
                    top: parent.top
                    bottom: parent.bottom
                    right: parent.right
                }
                width: parent.width / 2
                clip: true

                Kirigami.ShadowedTexture {
                    anchors {
                        top: parent.top
                        bottom: parent.bottom
                        right: parent.right
                    }
                    width: preview.width
                    radius: root.tileRadius
                    source: secondSource
                }
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: -border.width - 1
                radius: root.tileRadius + border.width + 1
                color: "transparent"
                border.width: tile.checked ? 2 : (tile.hovered || tile.visualFocus ? 1 : 0)
                border.color: tile.checked || tile.visualFocus ? Kirigami.Theme.highlightColor : Kirigami.Theme.disabledTextColor
            }
        }

        QQC2.Label {
            id: label
            anchors {
                top: preview.bottom
                topMargin: Kirigami.Units.smallSpacing * 2
                horizontalCenter: preview.horizontalCenter
            }
            text: tile.text
            font.weight: tile.checked ? Font.DemiBold : Font.Normal
        }
    }

    // A round accent colour swatch.
    component Swatch: QQC2.AbstractButton {
        id: swatch

        property color swatchColor
        property string name

        // Checked state comes from the setting, not from clicking.
        implicitWidth: Kirigami.Units.iconSizes.medium
        implicitHeight: Kirigami.Units.iconSizes.medium
        Accessible.role: Accessible.RadioButton
        Accessible.name: name

        QQC2.ToolTip.text: name
        QQC2.ToolTip.visible: hovered
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay

        contentItem: Item {
            Rectangle {
                anchors.centerIn: parent
                width: parent.width
                height: width
                radius: width / 2
                color: "transparent"
                border.width: swatch.checked || swatch.visualFocus ? 2 : 0
                border.color: Kirigami.Theme.textColor
            }
            Rectangle {
                anchors.centerIn: parent
                width: parent.width - 6
                height: width
                radius: width / 2
                color: swatch.swatchColor
                border.width: 1 / Screen.devicePixelRatio
                border.color: Qt.rgba(0, 0, 0, 0.15)
            }
        }
    }

    component Caption: QQC2.Label {
        Layout.maximumWidth: Kirigami.Units.gridUnit * 24
        wrapMode: Text.Wrap
        font: Kirigami.Theme.smallFont
        color: Kirigami.Theme.disabledTextColor
    }

    Kirigami.FormLayout {
        // Appearance ///////////////////////////////////////////////////////////
        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Appearance:")
            spacing: Kirigami.Units.largeSpacing * 2

            ThemeTile {
                text: i18nc("@option:radio appearance", "Light")
                image: root.wallpaperDir + "images/1920x1080.jpg"
                checked: kcm.theme === 0
                onClicked: kcm.theme = 0
            }
            ThemeTile {
                text: i18nc("@option:radio appearance", "Dark")
                image: root.wallpaperDir + "images_dark/1920x1080.jpg"
                checked: kcm.theme === 1
                onClicked: kcm.theme = 1
            }
            ThemeTile {
                text: i18nc("@option:radio appearance", "Automatic")
                image: root.wallpaperDir + "images/1920x1080.jpg"
                secondImage: root.wallpaperDir + "images_dark/1920x1080.jpg"
                checked: kcm.theme === 2
                onClicked: kcm.theme = 2
            }
        }
        Caption {
            visible: kcm.theme === 2
            text: i18nc("@info", "Light during the day and dark at night.")
        }

        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Accent colour:")
            spacing: Kirigami.Units.smallSpacing

            Swatch {
                name: i18nc("@info:tooltip accent colour", "Gel (default)")
                swatchColor: root.defaultAccent
                checked: !kcm.customAccent
                onClicked: kcm.resetAccent()
            }
            Repeater {
                model: [
                    { name: i18nc("@info:tooltip accent colour", "Azure"), color: "#2f7bf6" },
                    { name: i18nc("@info:tooltip accent colour", "Violet"), color: "#8e5cf7" },
                    { name: i18nc("@info:tooltip accent colour", "Rose"), color: "#ec4f8b" },
                    { name: i18nc("@info:tooltip accent colour", "Ember"), color: "#f0623a" },
                    { name: i18nc("@info:tooltip accent colour", "Amber"), color: "#e8a13a" },
                    { name: i18nc("@info:tooltip accent colour", "Leaf"), color: "#3cb46a" },
                    { name: i18nc("@info:tooltip accent colour", "Graphite"), color: "#8b8b94" },
                ]
                delegate: Swatch {
                    required property var modelData
                    name: modelData.name
                    swatchColor: modelData.color
                    checked: kcm.customAccent && Qt.colorEqual(kcm.accentColor, modelData.color)
                    onClicked: kcm.setAccent(modelData.color)
                }
            }
        }

        // Glass and motion /////////////////////////////////////////////////////
        Item {
            Kirigami.FormData.isSection: true
        }

        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Glass:")
            spacing: Kirigami.Units.largeSpacing

            QQC2.RadioButton {
                text: i18nc("@option:radio glass", "Off")
                checked: kcm.glass === 0
                onToggled: kcm.glass = 0
            }
            QQC2.RadioButton {
                text: i18nc("@option:radio glass", "Subtle")
                checked: kcm.glass === 1
                onToggled: kcm.glass = 1
            }
            QQC2.RadioButton {
                text: i18nc("@option:radio glass", "Full")
                checked: kcm.glass === 2
                onToggled: kcm.glass = 2
            }
        }
        Caption {
            text: [
                i18nc("@info", "Solid menu bar, dock, menus and popups. Uses the least power."),
                i18nc("@info", "Frosted glass with a lit edge."),
                i18nc("@info", "Frosted glass with a curved, light-bending edge. Battery saver switches to Subtle while it's on."),
            ][kcm.glass]
        }

        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Window glass:")
            enabled: kcm.glass > 0
            spacing: Kirigami.Units.smallSpacing

            QQC2.Label {
                text: i18nc("@item:inrange the solid end of the window glass slider", "Frosted")
            }
            QQC2.Slider {
                id: claritySlider
                Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                from: 0
                to: 100
                stepSize: 5
                value: kcm.windowClarity
                onMoved: kcm.windowClarity = value
                Accessible.name: i18nc("@label", "Window glass")
            }
            QQC2.Label {
                text: i18nc("@item:inrange the clear end of the window glass slider", "Liquid Clear")
            }
        }
        Caption {
            text: kcm.glass === 0 ? i18nc("@info", "Turn glass on to see through app windows.")
                : kcm.windowClarity === 0 ? i18nc("@info", "App windows are solid.")
                : i18nc("@info", "App windows show the glass through their background; text stays solid. Video, games and terminals stay solid.")
        }

        QQC2.CheckBox {
            Kirigami.FormData.label: i18nc("@label", "Menu bar:")
            text: i18nc("@option:check", "Show menu bar background")
            enabled: kcm.glass > 0
            checked: kcm.menuBarBackground
            onToggled: kcm.menuBarBackground = checked
        }
        Caption {
            text: kcm.menuBarBackground ? i18nc("@info", "The menu bar sits on a strip of glass.")
                : i18nc("@info", "The menu bar is see-through; its text turns black or white to suit the picture behind it.")
        }

        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Widgets:")
            spacing: Kirigami.Units.largeSpacing

            QQC2.RadioButton {
                text: i18nc("@option:radio widget style", "Clear")
                checked: kcm.widgetStyle !== "tinted"
                onToggled: kcm.widgetStyle = "clear"
            }
            QQC2.RadioButton {
                text: i18nc("@option:radio widget style", "Tinted")
                checked: kcm.widgetStyle === "tinted"
                onToggled: kcm.widgetStyle = "tinted"
            }
        }
        Caption {
            text: kcm.widgetStyle === "tinted" ? i18nc("@info", "Desktop widgets take on the colour of your desktop picture.")
                : i18nc("@info", "Desktop widgets are clear glass over your desktop picture.")
        }

        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "App icons:")
            spacing: Kirigami.Units.largeSpacing

            QQC2.RadioButton {
                text: i18nc("@option:radio icon style", "Default")
                checked: kcm.iconStyle !== "tinted" && kcm.iconStyle !== "clear"
                onToggled: kcm.iconStyle = "default"
            }
            QQC2.RadioButton {
                text: i18nc("@option:radio icon style", "Tinted")
                checked: kcm.iconStyle === "tinted"
                onToggled: kcm.iconStyle = "tinted"
            }
            QQC2.RadioButton {
                text: i18nc("@option:radio icon style", "Clear")
                checked: kcm.iconStyle === "clear"
                onToggled: kcm.iconStyle = "clear"
            }
        }
        Caption {
            text: kcm.iconStyle === "tinted" ? i18nc("@info", "The core app icons take on your accent colour. In dark mode they turn dark with the accent colour inside.")
                : kcm.iconStyle === "clear" ? i18nc("@info", "App icons turn to see-through glass in greys, in the dock and Launchpad every app's icon. In dark mode the glass turns smoky.")
                : i18nc("@info", "App icons in their own colours. In dark mode the core apps turn dark too.")
        }

        QQC2.CheckBox {
            Kirigami.FormData.label: i18nc("@label", "Motion:")
            text: i18nc("@option:check", "Reduce motion")
            checked: kcm.reducedMotion
            onToggled: kcm.reducedMotion = checked
        }
        Caption {
            visible: kcm.reducedMotion
            text: i18nc("@info", "Windows, menus and desktops change without animation.")
        }

        // Power ////////////////////////////////////////////////////////////////
        Item {
            Kirigami.FormData.isSection: true
        }

        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Power mode:")
            visible: kcm.powerProfiles.length > 0
            spacing: Kirigami.Units.largeSpacing

            Repeater {
                model: kcm.powerProfiles
                delegate: QQC2.RadioButton {
                    required property string modelData
                    text: root.profileName(modelData)
                    checked: kcm.powerProfile === modelData
                    onToggled: kcm.powerProfile = modelData
                }
            }
        }
        QQC2.Label {
            Kirigami.FormData.label: i18nc("@label", "Power mode:")
            visible: kcm.powerProfiles.length === 0
            text: i18nc("@info", "Not available on this computer.")
        }

        // Screen saver /////////////////////////////////////////////////////////
        Item {
            Kirigami.FormData.isSection: true
        }

        QQC2.CheckBox {
            Kirigami.FormData.label: i18nc("@label", "Screen saver:")
            text: i18nc("@option:check", "Show a screen saver when the computer is left alone")
            checked: kcm.screenSaver
            onToggled: kcm.screenSaver = checked
        }
        // What it shows: every scene in turn, pixel snow, or one of the ASCII scenes, as stills.
        GridLayout {
            id: scenes

            readonly property real tileWidth: Kirigami.Units.gridUnit * 8
            readonly property var choices: (kcm.screenSaverScenes.length > 0
                    ? [{ id: "shuffle", name: i18nc("@item screen saver", "Shuffle All") }] : [])
                .concat([{ id: "snow", name: i18nc("@item screen saver", "Pixel Snow") }])
                .concat(kcm.screenSaverScenes)

            Kirigami.FormData.label: i18nc("@label", "Show:")
            enabled: kcm.screenSaver
            columns: 3
            columnSpacing: Kirigami.Units.largeSpacing
            rowSpacing: Kirigami.Units.largeSpacing

            Repeater {
                model: scenes.choices
                delegate: ColumnLayout {
                    id: tile

                    required property var modelData
                    readonly property bool chosen: kcm.screenSaverScene === modelData.id

                    spacing: Kirigami.Units.smallSpacing

                    QQC2.AbstractButton {
                        Layout.preferredWidth: scenes.tileWidth
                        Layout.preferredHeight: scenes.tileWidth * 9 / 16
                        hoverEnabled: true
                        Accessible.name: tile.modelData.name
                        onClicked: kcm.screenSaverScene = tile.modelData.id

                        contentItem: Item {
                            // One scene: its still. Shuffle: four scenes side by side. Snow: a
                            // night sky with a flake.
                            Kirigami.ShadowedImage {
                                anchors.fill: parent
                                visible: !!tile.modelData.still
                                source: tile.modelData.still || ""
                                fillMode: Image.PreserveAspectCrop
                                radius: Kirigami.Units.cornerRadius * 1.5
                            }
                            Grid {
                                anchors.fill: parent
                                visible: tile.modelData.id === "shuffle"
                                columns: 2
                                spacing: 2
                                Repeater {
                                    model: kcm.screenSaverScenes.slice(0, 4)
                                    delegate: Kirigami.ShadowedImage {
                                        required property var modelData
                                        width: (parent.width - 2) / 2
                                        height: (parent.height - 2) / 2
                                        source: modelData.still
                                        fillMode: Image.PreserveAspectCrop
                                        radius: Kirigami.Units.cornerRadius
                                    }
                                }
                            }
                            Kirigami.ShadowedRectangle {
                                anchors.fill: parent
                                visible: tile.modelData.id === "snow"
                                radius: Kirigami.Units.cornerRadius * 1.5
                                color: "#08101f"
                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: Kirigami.Units.iconSizes.medium
                                    height: width
                                    source: "weather-snow-symbolic"
                                    color: "white"
                                    isMask: true
                                }
                            }
                        }
                        background: Rectangle {
                            anchors.fill: parent
                            anchors.margins: -3
                            radius: Kirigami.Units.cornerRadius * 1.5 + 3
                            color: "transparent"
                            border.width: tile.chosen ? 3 : (parent.hovered ? 2 : 0)
                            border.color: tile.chosen ? Kirigami.Theme.highlightColor
                                : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.25)
                        }
                    }
                    QQC2.Label {
                        Layout.preferredWidth: scenes.tileWidth
                        horizontalAlignment: Text.AlignHCenter
                        text: tile.modelData.name
                        font.weight: tile.chosen ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                    }
                }
            }
        }
        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Start after:")
            enabled: kcm.screenSaver
            spacing: Kirigami.Units.largeSpacing

            QQC2.ComboBox {
                id: saverMinutes

                readonly property var minutes: [1, 2, 3, 5, 10, 15, 20, 30, 60]

                model: minutes.map(m => i18ncp("@item:inlistbox idle time", "%1 minute", "%1 minutes", m))
                currentIndex: {
                    // The closest choice to what is set.
                    let best = 0
                    for (let i = 1; i < minutes.length; ++i) {
                        if (Math.abs(minutes[i] - kcm.screenSaverMinutes) < Math.abs(minutes[best] - kcm.screenSaverMinutes)) {
                            best = i
                        }
                    }
                    return best
                }
                onActivated: index => kcm.screenSaverMinutes = minutes[index]
            }
            QQC2.Button {
                text: i18nc("@action:button", "Preview")
                icon.name: "media-playback-start-symbolic"
                onClicked: kcm.previewScreenSaver()
            }
        }
        Caption {
            text: i18nc("@info", "Any key, click or movement of the pointer ends it. Videos and presentations keep it away. While a song plays, it shows the song and its lyrics.")
        }

        QQC2.CheckBox {
            Kirigami.FormData.label: i18nc("@label", "Song lyrics:")
            text: i18nc("@option:check", "Show the lyrics of the song playing, in the notch and the screen saver")
            checked: kcm.songLyrics
            onToggled: kcm.songLyrics = checked
        }
        Caption {
            text: i18nc("@info", "Each song is looked up once on lrclib.net, a free lyrics database, which is sent only its title, artist, album and length.")
        }

        // Dock /////////////////////////////////////////////////////////////////
        Item {
            Kirigami.FormData.isSection: true
        }

        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Dock size:")
            spacing: Kirigami.Units.largeSpacing

            QQC2.RadioButton {
                text: i18nc("@option:radio dock size", "Small")
                checked: kcm.dockSize === 0
                onToggled: kcm.dockSize = 0
            }
            QQC2.RadioButton {
                text: i18nc("@option:radio dock size", "Medium")
                checked: kcm.dockSize === 1
                onToggled: kcm.dockSize = 1
            }
            QQC2.RadioButton {
                text: i18nc("@option:radio dock size", "Large")
                checked: kcm.dockSize === 2
                onToggled: kcm.dockSize = 2
            }
        }
        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Dock position:")
            spacing: Kirigami.Units.largeSpacing

            QQC2.RadioButton {
                text: i18nc("@option:radio dock position", "Bottom")
                checked: kcm.dockPosition === "bottom"
                onToggled: kcm.dockPosition = "bottom"
            }
            QQC2.RadioButton {
                text: i18nc("@option:radio dock position", "Left")
                checked: kcm.dockPosition === "left"
                onToggled: kcm.dockPosition = "left"
            }
            QQC2.RadioButton {
                text: i18nc("@option:radio dock position", "Right")
                checked: kcm.dockPosition === "right"
                onToggled: kcm.dockPosition = "right"
            }
        }
        QQC2.CheckBox {
            Kirigami.FormData.label: i18nc("@label", "Dock:")
            text: i18nc("@option:check", "Magnify icons under the pointer")
            checked: kcm.dockMagnification
            onToggled: kcm.dockMagnification = checked
        }
        QQC2.CheckBox {
            text: i18nc("@option:check", "Hide the dock until the pointer reaches it")
            checked: kcm.dockAutoHide
            onToggled: kcm.dockAutoHide = checked
        }
        Caption {
            text: i18nc("@info", "Meta+Alt+D turns this on and off. Full-screen apps always hide the dock.")
        }
        QQC2.CheckBox {
            text: i18nc("@option:check", "Hide the dock while a window fills the screen")
            checked: kcm.dockHideForMaximized
            onToggled: kcm.dockHideForMaximized = checked
        }
        Caption {
            text: i18nc("@info", "The window uses the whole screen; point at the bottom edge to bring the dock back.")
        }
        QQC2.CheckBox {
            text: i18nc("@option:check", "Show the notch at the top of the screen")
            checked: kcm.notch
            onToggled: kcm.notch = checked
        }
        Caption {
            text: i18nc("@info", "Point at it for what's playing, this week's dates and your tasks. Drop files on it to keep them on its shelf for later or send them to your phone. While a song plays, it shows the line being sung.")
        }
        QQC2.CheckBox {
            enabled: kcm.notch
            text: i18nc("@option:check", "Let a little face live in the notch")
            checked: kcm.notchCharacter
            onToggled: kcm.notchCharacter = checked
        }
        // The face's eyes, each shown as it looks in the notch; pointing at one brings it to life.
        RowLayout {
            Kirigami.FormData.label: i18nc("@label the notch's little face", "Eyes:")
            enabled: kcm.notch && kcm.notchCharacter
            opacity: enabled ? 1 : 0.5
            spacing: Kirigami.Units.smallSpacing * 2
            Repeater {
                model: [
                    { eyes: "classic", text: i18nc("@option eyes", "Classic") },
                    { eyes: "round", text: i18nc("@option eyes", "Round") },
                    { eyes: "tall", text: i18nc("@option eyes", "Tall") },
                    { eyes: "hearts", text: i18nc("@option eyes", "Hearts") },
                    { eyes: "stars", text: i18nc("@option eyes", "Stars") },
                    { eyes: "visor", text: i18nc("@option eyes", "Visor") }
                ]
                delegate: QQC2.AbstractButton {
                    id: eyesButton
                    required property var modelData
                    readonly property bool current: kcm.dock.NotchEyes === modelData.eyes
                    text: modelData.text
                    hoverEnabled: true
                    onClicked: kcm.setDock("NotchEyes", modelData.eyes)
                    Accessible.checkable: true
                    Accessible.checked: current
                    contentItem: ColumnLayout {
                        spacing: Kirigami.Units.smallSpacing
                        Rectangle {
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 4
                            Layout.preferredHeight: Kirigami.Units.gridUnit * 2
                            radius: Kirigami.Units.gridUnit * 0.6
                            color: "black"
                            border.width: eyesButton.current || eyesButton.visualFocus ? 2 : 0
                            border.color: Kirigami.Theme.highlightColor
                            Shell.NotchFace {
                                anchors.centerIn: parent
                                width: implicitWidth
                                height: implicitHeight
                                dot: 3
                                eyes: eyesButton.modelData.eyes
                                ink: kcm.dock.NotchEyeColor
                                running: eyesButton.hovered
                                watching: true
                            }
                        }
                        QQC2.Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: eyesButton.text
                            font.weight: eyesButton.current ? Font.DemiBold : Font.Normal
                        }
                    }
                }
            }
        }
        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Eye colour:")
            enabled: kcm.notch && kcm.notchCharacter
            opacity: enabled ? 1 : 0.5
            spacing: Kirigami.Units.smallSpacing * 2
            Shell.NotchFace { id: inkNames; visible: false; running: false }
            Repeater {
                model: [
                    { ink: "white", text: i18nc("@option eye colour", "White") },
                    { ink: "blue", text: i18nc("@option eye colour", "Blue") },
                    { ink: "green", text: i18nc("@option eye colour", "Green") },
                    { ink: "amber", text: i18nc("@option eye colour", "Amber") },
                    { ink: "pink", text: i18nc("@option eye colour", "Pink") },
                    { ink: "violet", text: i18nc("@option eye colour", "Violet") }
                ]
                delegate: QQC2.AbstractButton {
                    id: inkButton
                    required property var modelData
                    readonly property bool current: kcm.dock.NotchEyeColor === modelData.ink
                    implicitWidth: Kirigami.Units.gridUnit * 1.5
                    implicitHeight: implicitWidth
                    text: modelData.text
                    hoverEnabled: true
                    onClicked: kcm.setDock("NotchEyeColor", modelData.ink)
                    Accessible.checkable: true
                    Accessible.checked: current
                    QQC2.ToolTip.text: text
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                    contentItem: Item {}
                    background: Rectangle {
                        radius: width / 2
                        color: "transparent"
                        border.width: inkButton.current || inkButton.visualFocus ? 2 : 0
                        border.color: Kirigami.Theme.highlightColor
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 4
                            radius: width / 2
                            color: inkNames.inks[inkButton.modelData.ink]
                            border.width: 1
                            border.color: Qt.alpha(Kirigami.Theme.textColor, 0.3)
                        }
                    }
                }
            }
        }
        QQC2.CheckBox {
            enabled: kcm.notch
            text: i18nc("@option:check", "Show a red light and a timer while an app uses the microphone or camera")
            checked: kcm.dock.NotchRecording
            onToggled: kcm.setDock("NotchRecording", checked)
        }
        QQC2.CheckBox {
            enabled: kcm.notch
            text: i18nc("@option:check", "Say hello in the notch at login")
            checked: kcm.notchHello
            onToggled: kcm.notchHello = checked
        }
        QQC2.CheckBox {
            text: i18nc("@option:check", "Show recent apps in the dock")
            checked: kcm.dockRecents
            onToggled: kcm.dockRecents = checked
        }
        QQC2.CheckBox {
            text: i18nc("@option:check", "Minimise windows into their app's icon")
            checked: kcm.dockMinimizeToApp
            onToggled: kcm.dockMinimizeToApp = checked
        }
        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Minimise using:")
            spacing: Kirigami.Units.largeSpacing
            QQC2.RadioButton {
                text: i18nc("@option:radio minimise animation", "Genie effect")
                checked: kcm.minimizeEffect === "genie"
                onToggled: if (checked) kcm.minimizeEffect = "genie"
            }
            QQC2.RadioButton {
                text: i18nc("@option:radio minimise animation", "Scale effect")
                checked: kcm.minimizeEffect === "scale"
                onToggled: if (checked) kcm.minimizeEffect = "scale"
            }
        }
        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Magnification:")
            enabled: kcm.dockMagnification
            spacing: Kirigami.Units.smallSpacing
            QQC2.Label {
                text: i18nc("@label slider end", "Small")
            }
            QQC2.Slider {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                from: kcm.dock.IconSize
                to: 128
                stepSize: 4
                value: kcm.dock.MagnifiedSize
                onMoved: kcm.setDock("MagnifiedSize", value)
            }
            QQC2.Label {
                text: i18nc("@label slider end", "Large")
            }
        }
        RowLayout {
            Kirigami.FormData.label: i18nc("@label", "Dock glass:")
            spacing: Kirigami.Units.largeSpacing
            Repeater {
                model: [
                    { style: "glass", text: i18nc("@option:radio dock glass", "Liquid") },
                    { style: "frosted", text: i18nc("@option:radio dock glass", "Frosted") },
                    { style: "tinted", text: i18nc("@option:radio dock glass", "Tinted") },
                    { style: "clear", text: i18nc("@option:radio dock glass", "Clear") }
                ]
                delegate: QQC2.RadioButton {
                    required property var modelData
                    text: modelData.text
                    checked: kcm.dock.Style === modelData.style
                    onToggled: if (checked) kcm.setDock("Style", modelData.style)
                }
            }
        }
        Caption {
            text: i18nc("@info", "Tinted takes the accent colour; Clear leaves only the blur.")
        }
        QQC2.CheckBox {
            Kirigami.FormData.label: i18nc("@label", "In the dock:")
            text: i18nc("@option:check", "Animate opening apps")
            checked: kcm.dock.LaunchBounce
            onToggled: kcm.setDock("LaunchBounce", checked)
        }
        QQC2.CheckBox {
            text: i18nc("@option:check", "Show indicators for open apps")
            checked: kcm.dock.ShowIndicators
            onToggled: kcm.setDock("ShowIndicators", checked)
        }
        QQC2.CheckBox {
            text: i18nc("@option:check", "Show only open apps")
            checked: kcm.dock.OpenAppsOnly
            onToggled: kcm.setDock("OpenAppsOnly", checked)
        }
        Caption {
            text: i18nc("@info", "Apps kept in the dock show only while they are open; they stay kept.")
        }
        QQC2.CheckBox {
            text: i18nc("@option:check", "Fade apps whose windows are all minimised")
            checked: kcm.dock.DimHidden
            onToggled: kcm.setDock("DimHidden", checked)
        }
        QQC2.CheckBox {
            text: i18nc("@option:check", "Show Launchpad")
            checked: kcm.dock.ShowLaunchpad
            onToggled: kcm.setDock("ShowLaunchpad", checked)
        }
        QQC2.CheckBox {
            text: i18nc("@option:check", "Show the Downloads stack")
            checked: kcm.dock.ShowDownloads
            onToggled: kcm.setDock("ShowDownloads", checked)
        }
    }
}
