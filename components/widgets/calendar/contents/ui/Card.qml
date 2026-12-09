// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// The card behind a Vanguard desktop widget, like macOS Tahoe's: clear glass. It shows the part
// of the desktop picture behind it, blurred, under a light tint, with a rim lit from above and a
// soft shadow. (Widgets live in the desktop's own window, where KWin's glass can't reach, so the
// card draws the picture itself, cut to where it sits on the screen.) Text and symbols turn black
// over a light picture and white over a dark one, through the card's text colour.

import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.vanguard.shell as Shell

Item {
    id: card

    default property alias content: inside.data
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    // One corner radius for every size, like a Mac's widgets: a small widget's (176 px) at most.
    readonly property real radius: Math.min(width, height, 176) * 0.14
    readonly property real padding: Math.round(Math.min(width, height) * 0.09)
    readonly property bool lightBehind: tone.bright
    // Tinted (Appearance > Widgets): glass in the desktop picture's own colour, deep enough for
    // white text, like macOS Tahoe's tinted widgets.
    readonly property bool tinted: tone.widgetStyle === "tinted" && tone.accent.valid
    readonly property color tint: Qt.hsla(tone.accent.hslHue, Math.min(Math.max(tone.accent.hslSaturation, 0.35), 0.7), 0.3, 0.62)
    // Where the card sits in its window (the desktop, so on the screen); kept up to date while
    // the widget is moved.
    property point origin: Qt.point(0, 0)
    readonly property real bleed: 40

    Kirigami.Theme.textColor: lightBehind && !tinted ? "#1d1d1f" : "#ffffff"

    function place() {
        const point = card.mapToItem(null, 0, 0)
        if (point.x !== origin.x || point.y !== origin.y) {
            origin = point
        }
    }
    Component.onCompleted: place()
    onWidthChanged: place()
    onHeightChanged: place()
    Timer {
        interval: 400
        running: card.visible
        repeat: true
        onTriggered: card.place()
    }

    Shell.WallpaperTone { id: tone }

    // A soft shadow under the glass.
    Rectangle {
        anchors.fill: parent
        radius: card.radius
        color: Qt.rgba(0, 0, 0, 0.25)
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.6)
            shadowBlur: 0.8
            shadowVerticalOffset: 4
            shadowOpacity: 0.35
        }
        opacity: 0.6
    }

    // The picture behind the card (with some room around it, so the blur has no dark edges)...
    Item {
        id: behind
        x: -card.bleed
        y: -card.bleed
        width: card.width + 2 * card.bleed
        height: card.height + 2 * card.bleed
        visible: false
        clip: true
        Image {
            x: card.bleed - card.origin.x
            y: card.bleed - card.origin.y
            width: card.Window.width
            height: card.Window.height
            source: tone.picture !== "" ? "file://" + tone.picture : ""
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(Math.max(1, width / 2), Math.max(1, height / 2))
            asynchronous: true
        }
    }
    // ...blurred, a little brighter and more colourful, like glass, and cut to the card's
    // rounded shape.
    Item {
        anchors.fill: parent
        clip: true
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: shape
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
        MultiEffect {
            x: -card.bleed
            y: -card.bleed
            width: behind.width
            height: behind.height
            source: behind
            blurEnabled: true
            blur: 1.0
            blurMax: 48
            saturation: 0.3
            brightness: card.lightBehind ? 0.06 : 0.02
        }
    }
    Rectangle {
        id: shape
        anchors.fill: parent
        radius: card.radius
        color: "black"
        visible: false
        layer.enabled: true
    }
    // A light tint, then the rim.
    Rectangle {
        anchors.fill: parent
        radius: card.radius
        color: card.tinted ? card.tint : card.lightBehind ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.08)
        border.width: 1 / Screen.devicePixelRatio
        border.color: Qt.rgba(1, 1, 1, card.tinted ? 0.2 : card.lightBehind ? 0.35 : 0.14)
        Behavior on color { ColorAnimation { duration: Kirigami.Units.longDuration } }
    }
    Repeater {
        model: 8
        Item {
            id: band
            required property int index
            y: index * height
            width: card.width
            height: card.height * 0.45 / 8
            clip: true
            Rectangle {
                y: -band.y
                width: card.width
                height: card.height
                radius: card.radius
                color: "transparent"
                border.width: 1 / Screen.devicePixelRatio
                border.color: Qt.alpha("white", 0.4 * (1 - band.index / 8))
            }
        }
    }

    Item {
        id: inside
        anchors.fill: parent
        anchors.margins: card.padding
    }
}
