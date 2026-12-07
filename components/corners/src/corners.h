/*
    SPDX-FileCopyrightText: 2026 Vanguard OS contributors

    SPDX-License-Identifier: GPL-3.0-or-later
*/

#pragma once

#include "effect/effect.h"

#include <memory>

namespace KWin
{
class GLShader;
}

namespace Vanguard
{

using namespace KWin;

/*
 * Rounded screen corners: after everything else is painted, each corner of each screen gets a
 * black quarter-circle mask, so the picture ends in a soft curve like a MacBook's display.
 */
class CornersEffect : public Effect
{
    Q_OBJECT

public:
    CornersEffect();
    ~CornersEffect() override;

    static bool supported();

    void reconfigure(ReconfigureFlags flags) override;
    bool paintScreen(const RenderTarget &renderTarget, const RenderViewport &viewport, int mask, const Region &deviceRegion, LogicalOutput *screen) override;
    bool isActive() const override;
    bool blocksDirectScanout() const override;

    // Effects lower in the chain paint around the ones above them, so the corners go on last,
    // over Zoom (10) and everything else: they stay put however the picture is transformed.
    int requestedEffectChainPosition() const override
    {
        return 5;
    }

private:
    std::unique_ptr<GLShader> m_shader;
    int m_matrixLocation = -1;
    int m_radiusLocation = -1;
    qreal m_radius = 10; // logical pixels
};

} // namespace Vanguard
