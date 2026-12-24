// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// The card behind an Airly desktop widget, like macOS Tahoe's: clear glass. It shows the part
// of the desktop picture behind it, blurred, under a light tint, with a lit rim all the way round
// (brightest at the top left, where the light comes from, and at the bottom right, where it comes
// out again), a soft glow inside the edge and a soft shadow. (Widgets live in the desktop's own
// window, where KWin's glass can't reach, so the card draws the picture itself, cut to where it
// sits on the screen.) Text and symbols turn black over a light picture and white over a dark
// one: the card's text colour, also given as `ink` for text that doesn't take on that colour.

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import org.airlyos.shell as Shell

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

    readonly property color ink: lightBehind && !tinted ? "#1d1d1f" : "#ffffff"
    Kirigami.Theme.textColor: ink
    // The lit rim: how strong its light is where it is brightest, and the share of that it keeps
    // on the sides facing away from the light, so no part of the edge goes missing.
    readonly property real rimLight: tinted ? 0.55 : lightBehind ? 0.8 : 0.6
    readonly property real rimFloor: 0.38

    function place() {
        const point = card.mapToItem(null, 0, 0)
        if (point.x !== origin.x || point.y !== origin.y) {
            origin = point
        }
    }
    // The card moves when anything it sits in does, so all of those are followed. Once more when
    // things have settled: the desktop scales a widget for a moment while it is dragged.
    property var followed: []
    function moved() {
        place()
        settle.restart()
    }
    function unfollow() {
        for (const item of followed) {
            if (item && item.xChanged) { // not while the desktop itself is closing
                item.xChanged.disconnect(card.moved)
                item.yChanged.disconnect(card.moved)
                item.scaleChanged.disconnect(card.moved)
                item.parentChanged.disconnect(card.follow)
            }
        }
        followed = []
    }
    function follow() {
        unfollow()
        const items = []
        for (let item = card; item; item = item.parent) {
            item.xChanged.connect(card.moved)
            item.yChanged.connect(card.moved)
            item.scaleChanged.connect(card.moved)
            item.parentChanged.connect(card.follow)
            items.push(item)
        }
        followed = items
        moved()
    }
    Component.onCompleted: follow()
    Component.onDestruction: unfollow()
    onWidthChanged: moved()
    onHeightChanged: moved()
    onVisibleChanged: moved()
    Timer {
        id: settle
        interval: 400
        onTriggered: card.place()
    }

    readonly property Shell.WallpaperTone tone: Shell.Desk.tone // one for all widgets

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
    // A light tint...
    Rectangle {
        anchors.fill: parent
        radius: card.radius
        color: card.tinted ? card.tint : card.lightBehind ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.08)
        Behavior on color { ColorAnimation { duration: Kirigami.Units.longDuration } }
    }

    // ...the light caught inside the edge: a wide ring of the rim's light, blurred and kept inside
    // the card...
    Item {
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: shape
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
        MultiEffect {
            anchors.fill: parent
            source: glowRing
            blurEnabled: true
            blur: 1.0
            blurMax: 16
            opacity: 0.55
        }
    }
    Rim {
        id: glowRing
        anchors.fill: parent
        thickness: 4
        radius: card.radius
        light: card.rimLight
        floor: card.rimFloor
        visible: false
        layer.enabled: true
    }
    // ...and the lit rim itself, one pixel wide, all the way round.
    Rim {
        anchors.fill: parent
        thickness: 1 / Screen.devicePixelRatio
        radius: card.radius
        light: card.rimLight
        floor: card.rimFloor
    }

    // A ring along the card's edge, lit from the top left like the glass of the menus and the dock.
    // (An inline component can't see the card, so it is given the card's values.)
    component Rim: Shape {
        id: rim
        property real thickness: 1
        property real radius: 0
        property real light: 0.6
        property real floor: 0.4
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillRule: ShapePath.OddEvenFill
            fillGradient: ConicalGradient {
                centerX: rim.width / 2
                centerY: rim.height / 2
                angle: 135 // the top left; the gradient goes round anticlockwise from there
                GradientStop { position: 0.0; color: Qt.alpha("white", rim.light) }
                GradientStop { position: 0.125; color: Qt.alpha("white", rim.light * 0.75) }
                GradientStop { position: 0.25; color: Qt.alpha("white", rim.light * rim.floor) }
                GradientStop { position: 0.375; color: Qt.alpha("white", rim.light * 0.55) }
                GradientStop { position: 0.5; color: Qt.alpha("white", rim.light * 0.85) }
                GradientStop { position: 0.625; color: Qt.alpha("white", rim.light * 0.55) }
                GradientStop { position: 0.75; color: Qt.alpha("white", rim.light * rim.floor) }
                GradientStop { position: 0.875; color: Qt.alpha("white", rim.light * 0.75) }
                GradientStop { position: 1.0; color: Qt.alpha("white", rim.light) }
            }
            PathRectangle {
                width: rim.width
                height: rim.height
                radius: rim.radius
            }
            PathRectangle {
                x: rim.thickness
                y: rim.thickness
                width: rim.width - 2 * rim.thickness
                height: rim.height - 2 * rim.thickness
                radius: Math.max(0, rim.radius - rim.thickness)
            }
        }
    }

    Item {
        id: inside
        anchors.fill: parent
        anchors.margins: card.padding
    }
}
