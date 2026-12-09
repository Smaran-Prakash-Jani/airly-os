// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// The title bar of a full-screen window, which comes down under the menu bar when the pointer
// rests on the top edge, like a Mac's: the close, minimise and leave-full-screen buttons and the
// window's title. KWin script vanguard-fullscreen says when (Dock.titleBarShown) and how tall the
// menu bar is (Dock.titleBarTop). Sizes and colours match the window decoration's.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.vanguard.dock

Window {
    id: bar

    // The full-screen window, as one row of the dock's window list (index and model).
    property QtObject window: null
    property var tasks: null
    readonly property bool wanted: Dock.titleBarShown && window !== null
    readonly property int barHeight: 30

    // The title without the app's name, as the window frames show it: "Home", not "Home — Dolphin".
    function documentTitle(caption) {
        const separator = caption.lastIndexOf(" \u2014 ")
        return separator > 0 ? caption.slice(0, separator) : caption
    }

    function act(request) {
        if (!window || !tasks) {
            return
        }
        const index = tasks.makeModelIndex(window.index)
        if (request === "close") {
            tasks.requestClose(index)
        } else if (request === "minimize") {
            return // greyed out in full screen, like a Mac's
        } else {
            tasks.requestToggleFullScreen(index)
        }
        Dock.hideTitleBar()
    }

    color: "transparent"
    width: Screen.width
    height: Dock.titleBarTop + barHeight
    // Stays mapped a moment after it's no longer wanted, so it can slide back up.
    visible: wanted || slide.running || content.y > -barHeight

    LayerShell.Window.scope: "fullscreen-titlebar"
    LayerShell.Window.layer: LayerShell.Window.LayerTop
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1

    // The part under the menu bar shows nothing and lets the pointer through to the menu bar.
    Item {
        id: area
        y: Dock.titleBarTop
        width: parent.width
        height: bar.barHeight
        clip: true

        Item {
            id: content
            width: parent.width
            height: parent.height
            y: bar.wanted ? 0 : -height
            Behavior on y { NumberAnimation { id: slide; duration: 220; easing.type: Easing.OutCubic } }
            onYChanged: Qt.callLater(bar.syncRegions)

            Rectangle {
                anchors.fill: parent
                color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.78)
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1 / Screen.devicePixelRatio
                color: Qt.alpha(Kirigami.Theme.textColor, 0.12)
            }

            HoverHandler { id: lightsHover; target: lights }

            Row {
                id: lights
                x: 5
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: [
                        { kind: "close", fill: "#ff5f57", ring: "#e2463f", glyph: Qt.rgba(0.30, 0, 0, 0.78) },
                        // A full-screen window can't be minimised on a Mac: the yellow light is grey.
                        { kind: "minimize", fill: Kirigami.Theme.textColor.hslLightness > 0.5 ? "#55555a" : "#d4d4d3",
                          ring: Kirigami.Theme.textColor.hslLightness > 0.5 ? "#46464b" : "#bfbfbe", glyph: "transparent" },
                        { kind: "unfullscreen", fill: "#28c840", ring: "#14ae2b", glyph: Qt.rgba(0, 0.40, 0, 0.82) },
                    ]
                    delegate: Item {
                        id: light
                        required property var modelData
                        width: 20
                        height: 20

                        Rectangle {
                            id: circle
                            anchors.centerIn: parent
                            width: 12
                            height: 12
                            radius: 6
                            color: press.pressed ? Qt.darker(light.modelData.fill, 1.15) : light.modelData.fill
                            border.width: 1 / Screen.devicePixelRatio
                            border.color: light.modelData.ring

                            // Glyphs show while the pointer is over the three, like a Mac's.
                            Shape {
                                anchors.fill: parent
                                visible: lightsHover.hovered
                                preferredRendererType: Shape.CurveRenderer
                                ShapePath {
                                    strokeColor: light.modelData.kind === "unfullscreen" ? "transparent" : light.modelData.glyph
                                    strokeWidth: 1.2
                                    fillColor: light.modelData.kind === "unfullscreen" ? light.modelData.glyph : "transparent"
                                    capStyle: ShapePath.RoundCap
                                    PathSvg {
                                        path: light.modelData.kind === "close" ? "M 3.8 3.8 L 8.2 8.2 M 8.2 3.8 L 3.8 8.2"
                                            : light.modelData.kind === "minimize" ? "M 3.2 6 L 8.8 6"
                                            // Two triangles pointing in: leave full screen.
                                            : "M 6.4 5.6 L 6.4 2.6 L 9.4 5.6 Z M 5.6 6.4 L 5.6 9.4 L 2.6 6.4 Z"
                                    }
                                }
                            }
                        }
                        TapHandler {
                            id: press
                            enabled: light.modelData.kind !== "minimize"
                            onTapped: bar.act(light.modelData.kind)
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 2 * (lights.width + 24))
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                text: bar.window && bar.window.model ? bar.documentTitle(bar.window.model.display || "") : ""
                color: Kirigami.Theme.textColor
                font.family: "Inter"
                font.pointSize: 10
                font.weight: Font.DemiBold
            }
        }
    }

    function syncRegions() {
        const visibleHeight = Math.max(0, bar.barHeight + content.y)
        const r = Qt.rect(0, Dock.titleBarTop, bar.width, visibleHeight)
        Dock.setGlassRegion(bar, visibleHeight > 1 ? r : Qt.rect(0, 0, 0, 0), 0)
        Dock.setInputRegion(bar, visibleHeight > 1 ? r : Qt.rect(0, 0, 1, 1))
    }
    onHeightChanged: Qt.callLater(syncRegions)
    onVisibleChanged: Qt.callLater(syncRegions)
}
