// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// The resize handle of a control in Edit Controls, like macOS Tahoe's: a short white arc hugging
// the control's bottom-right corner. Dragging it reports how far it has moved; Control Centre
// picks the size nearest the pointer and the control stretches after it.

import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami

Item {
    id: handle

    property real radius: Math.min(width, height) / 2 // the control's corner radius
    readonly property bool dragging: drag.active

    signal started()
    signal moved(real dx, real dy)
    signal finished()

    readonly property real corner: Math.min(radius, width / 2, height / 2)
    readonly property real thickness: Math.max(3, Math.round(Kirigami.Units.smallSpacing * 0.9))

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: Qt.rgba(1, 1, 1, handle.dragging ? 1 : 0.92)
            strokeWidth: handle.thickness
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: handle.width - handle.corner
                centerY: handle.height - handle.corner
                radiusX: handle.corner + handle.thickness
                radiusY: radiusX
                startAngle: 12
                sweepAngle: 66
            }
        }
    }

    // A finger-sized place to grab, over the arc.
    Item {
        width: Kirigami.Units.gridUnit * 1.6
        height: width
        x: handle.width - width * 0.7
        y: handle.height - height * 0.7

        DragHandler {
            id: drag
            target: null
            cursorShape: Qt.SizeFDiagCursor
            onActiveChanged: active ? handle.started() : handle.finished()
            onActiveTranslationChanged: if (active) handle.moved(activeTranslation.x, activeTranslation.y)
        }
        HoverHandler { cursorShape: Qt.SizeFDiagCursor }
    }
}
