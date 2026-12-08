// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#pragma once

#include <QColor>
#include <QtGlobal>

// Sizes are in logical pixels; KWin scales them for the screen.
namespace Vanguard::Metrics
{
constexpr qreal CornerRadius = 14;
constexpr qreal MinTitleBarHeight = 30;
constexpr qreal TitleBarPadding = 7;       // above and below the title text
constexpr qreal ButtonDiameter = 12;
constexpr qreal ButtonSlot = 20;           // each button's click area; the circle sits in the middle
constexpr qreal ButtonEdgeMargin = 5;      // window edge to the first slot
constexpr qreal TitleGap = 12;             // buttons to title text
constexpr qreal ResizeArea = 6;            // invisible grab area outside the window
}

// The three button colours, a darker ring for each, and the glyph colour shown on hover.
namespace Vanguard::Colors
{
struct Light {
    QColor fill;
    QColor ring;
    QColor glyph;
};
inline const Light Close{QColor(0xff, 0x5f, 0x57), QColor(0xe2, 0x46, 0x3f), QColor(0x4d, 0x00, 0x00, 200)};
inline const Light Minimize{QColor(0xfe, 0xbc, 0x2e), QColor(0xe1, 0xa1, 0x16), QColor(0x99, 0x57, 0x00, 210)};
inline const Light Maximize{QColor(0x28, 0xc8, 0x40), QColor(0x14, 0xae, 0x2b), QColor(0x00, 0x65, 0x00, 210)};
inline const Light InactiveLight{QColor(0xdc, 0xdc, 0xdb), QColor(0xc6, 0xc6, 0xc5), QColor()};
inline const Light InactiveDark{QColor(0x4c, 0x4c, 0x50), QColor(0x3c, 0x3c, 0x40), QColor()};
}
