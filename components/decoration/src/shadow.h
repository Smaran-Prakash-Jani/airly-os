// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#pragma once

#include <KDecoration3/DecorationShadow>
#include <memory>

namespace Vanguard
{
/// One soft layer of a window shadow.
struct ShadowLayer {
    qreal offsetY;  // pushed down, like light from above
    qreal blur;     // Gaussian sigma
    qreal opacity;
};

/**
 * Builds the nine-slice shadow texture KWin stretches around every window: one or more blurred
 * rounded rectangles, with the window's own area cut out. Built once per look and shared.
 */
std::shared_ptr<KDecoration3::DecorationShadow> makeShadow(qreal cornerRadius, std::initializer_list<ShadowLayer> layers);
}
