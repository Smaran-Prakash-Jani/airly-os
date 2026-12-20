/*
    SPDX-FileCopyrightText: 2026 Airly OS

    SPDX-License-Identifier: GPL-2.0-or-later
*/

// The lock screen's clock, like macOS Tahoe's: the date, then the time in large Liquid Glass
// digits. The wallpaper shows through them frosted, brightened and a little magnified, as
// through a lens, with light caught along their upper edges, shade inside their lower edges, a
// bright rim, light from above and a soft shadow. They rise into place as the lock screen opens,
// and each new minute slides in. With software rendering (no effects) the digits are plain white.
//
// This item fills the screen, like the wallpaper, so the two line up; the glass layers only
// cover the digits.

import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.plasma.clock as PlasmaClock

Item {
    id: clock

    // The wallpaper item, seen through the digits (null: the digits are white).
    property Item backdrop
    readonly property bool softwareRendering: GraphicsInfo.api === GraphicsInfo.Software
    readonly property bool glass: !softwareRendering && backdrop !== null

    // The time as a Mac shows it: no AM/PM, and 12-hour if the locale uses AM/PM.
    readonly property string localeTimeFormat: Qt.locale().timeFormat(Locale.ShortFormat)
    // (AM/PM is A, a, AP, ap, Ap or aP in Qt's formats.)
    readonly property bool twelveHour: /\b[Aa][Pp]?\b/.test(localeTimeFormat)
    readonly property string timeText: {
        const now = timeSource.dateTime;
        if (!twelveHour) {
            return Qt.formatTime(now, localeTimeFormat);
        }
        return (now.getHours() % 12 || 12) + ":" + String(now.getMinutes()).padStart(2, "0");
    }
    // The locale's long date without the year: "Tuesday, 9 December".
    readonly property string dateFormat: Qt.locale().dateFormat(Locale.LongFormat)
        .replace(/(\s*'[^']*')?[\s,.\/-]*\by+\b[年년]?[\s.]*/, "").trim()
    readonly property string dateText: Qt.formatDate(timeSource.dateTime, dateFormat)

    readonly property real digitsSize: Math.round(Math.min(height * 0.2, width * 0.15))
    readonly property real pad: Math.round(digitsSize * 0.08)
    // Where the digits end, for laying out what goes under them.
    readonly property real digitsBottom: region.y + region.height - pad
    // The glass's bevel: how far its lit and shaded edges reach in.
    readonly property real bevel: Math.max(1.5, digitsSize * 0.018)

    // Opening: the date and digits rise a little and come into focus.
    property real arrival: 0
    NumberAnimation on arrival {
        from: 0
        to: 1
        duration: 900
        easing.type: Easing.OutCubic
        running: true
    }

    PlasmaClock.Clock {
        id: timeSource
        trackSeconds: false
    }

    component Digits: Text {
        x: clock.pad
        y: clock.pad
        text: clock.timeText
        textFormat: Text.PlainText
        font.family: Kirigami.Theme.defaultFont.family
        font.weight: Font.Bold
        font.pixelSize: clock.digitsSize
        font.letterSpacing: -clock.digitsSize * 0.035
        font.features: ({ "tnum": 1 })
        renderType: Text.NativeRendering
    }

    // The bevel: the digits' shape moved down and to the right, cut out of a white fill and
    // kept only inside the digits, leaves light along their upper-left edges; moved the other
    // way, a shade along their lower-right edges.
    component Shifted: Item {
        property real dx: 0
        property real dy: 0
        anchors.fill: parent
        visible: false
        layer.enabled: clock.glass
        Digits {
            x: clock.pad + parent.dx
            y: clock.pad + parent.dy
            color: "white"
        }
    }

    component Edge: Item {
        id: edge
        property Item cut
        property color tone
        property real strength
        property Item mask
        anchors.fill: parent
        visible: clock.glass
        Item {
            id: crescent
            anchors.fill: parent
            visible: false
            layer.enabled: clock.glass
            Rectangle {
                anchors.fill: parent
                visible: false
                id: fill
                color: edge.tone
                layer.enabled: clock.glass
            }
            MultiEffect {
                anchors.fill: parent
                source: fill
                maskEnabled: true
                maskSource: edge.cut
                maskInverted: true
                maskThresholdMin: 0.3
                maskSpreadAtMin: 0.3
            }
        }
        MultiEffect {
            anchors.fill: parent
            source: crescent
            opacity: edge.strength
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 0.15
            blurMax: 8
            maskEnabled: true
            maskSource: edge.mask
            maskThresholdMin: 0.2
            maskSpreadAtMin: 0.2
        }
    }

    Text {
        id: date
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(clock.height * 0.065 + (1 - clock.arrival) * clock.digitsSize * 0.12)
        opacity: clock.arrival
        text: clock.dateText
        textFormat: Text.PlainText
        color: Qt.rgba(1, 1, 1, 0.92)
        font.family: Kirigami.Theme.defaultFont.family
        font.weight: Font.DemiBold
        font.pixelSize: Math.round(clock.digitsSize * 0.17)
        style: clock.softwareRendering ? Text.Outline : Text.Normal
        styleColor: Qt.rgba(0, 0, 0, 0.3)
        layer.enabled: !clock.softwareRendering
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "black"
            shadowOpacity: 0.3
            shadowBlur: 0.5
            shadowVerticalOffset: 1
        }
    }

    // Measures the digits.
    Digits {
        id: measure
        visible: false
    }

    // The digits' box; everything below is drawn inside it.
    Item {
        id: region
        x: Math.round((clock.width - width) / 2)
        y: Math.round(date.y + date.height - clock.digitsSize * 0.12) - clock.pad
        width: Math.ceil(measure.implicitWidth) + clock.pad * 2
        height: Math.ceil(measure.implicitHeight) + clock.pad * 2
        opacity: clock.arrival
        scale: 0.94 + 0.06 * clock.arrival

        // A new minute: the digits dip and come back, as if the glass were poured again.
        property string shown: clock.timeText
        onShownChanged: tick.restart()
        SequentialAnimation {
            id: tick
            NumberAnimation { target: region; property: "tickOffset"; to: clock.digitsSize * 0.05; duration: 160; easing.type: Easing.InQuad }
            NumberAnimation { target: region; property: "tickOffset"; to: 0; duration: 420; easing.type: Easing.OutBack }
        }
        property real tickOffset: 0
        transform: Translate { y: region.tickOffset }

        // The digits' shape, for masking.
        Item {
            id: shape
            anchors.fill: parent
            visible: false
            layer.enabled: clock.glass
            Digits { color: "white" }
        }

        // The same digits a pixel bolder: under the glass they show as a bright rim, and they
        // cast the shadow.
        Item {
            id: rimShape
            anchors.fill: parent
            visible: false
            layer.enabled: clock.glass
            Digits {
                color: "white"
                style: Text.Outline
                styleColor: "white"
            }
        }
        MultiEffect {
            anchors.fill: parent
            visible: clock.glass
            source: rimShape
            opacity: 0.85
            shadowEnabled: true
            shadowColor: "black"
            shadowOpacity: 0.25
            shadowBlur: 0.7
            shadowVerticalOffset: Math.round(clock.digitsSize * 0.02)
        }

        // The glass: the wallpaper behind the digits, frosted and brightened, seen only through
        // them. (The wallpaper fills the screen as this item does, so the rectangles match.)
        ShaderEffectSource {
            id: behind
            anchors.fill: parent
            visible: false
            sourceItem: clock.glass ? clock.backdrop : null
            // A little magnified, as through thick glass.
            sourceRect: Qt.rect(region.x + region.width * 0.03, region.y + region.height * 0.03,
                                region.width * 0.94, region.height * 0.94)
            live: true
            hideSource: false
        }
        MultiEffect {
            anchors.fill: parent
            visible: clock.glass
            source: behind
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 0.7
            blurMax: 48
            brightness: 0.42
            saturation: 0.25
            maskEnabled: true
            maskSource: shape
            maskThresholdMin: 0.2
            maskSpreadAtMin: 0.2
        }

        // A milky tint, so the digits read on any wallpaper (white digits without the glass).
        Digits {
            color: Qt.rgba(1, 1, 1, clock.glass ? 0.3 : 0.95)
            style: clock.softwareRendering ? Text.Outline : Text.Normal
            styleColor: Qt.rgba(0, 0, 0, 0.3)
        }

        Shifted { id: downRight; dx: clock.bevel; dy: clock.bevel }
        Shifted { id: upLeft; dx: -clock.bevel; dy: -clock.bevel }
        Edge { cut: downRight; mask: shape; tone: "white"; strength: 0.75 }
        Edge { cut: upLeft; mask: shape; tone: Qt.rgba(0.05, 0.08, 0.2, 1); strength: 0.22 }

        // Light from above: bright along the top of each digit, fading down.
        Rectangle {
            id: light
            anchors.fill: parent
            visible: false
            layer.enabled: clock.glass
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.55) }
                GradientStop { position: 0.55; color: "transparent" }
            }
        }
        MultiEffect {
            anchors.fill: parent
            visible: clock.glass
            source: light
            autoPaddingEnabled: false
            maskEnabled: true
            maskSource: shape
            maskThresholdMin: 0.2
            maskSpreadAtMin: 0.2
        }
    }
}
