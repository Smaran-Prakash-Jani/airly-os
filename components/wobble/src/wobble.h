/*
    Based on KWin's Wobbly Windows effect.

    SPDX-FileCopyrightText: 2008 Cédric Borgese <cedric.borgese@gmail.com>
    SPDX-FileCopyrightText: 2026 Airly OS contributors

    SPDX-License-Identifier: GPL-3.0-or-later
*/

#pragma once

#include "wobblemodel.h"

#include "effect/effectwindow.h"
#include "effect/offscreeneffect.h"
#include "effect/timeline.h"

#include <unordered_map>

namespace Airly
{

using namespace KWin;

/*
 * Windows wobble while they are dragged or resized, like jelly.
 */
class WobbleEffect : public OffscreenEffect
{
    Q_OBJECT

public:
    WobbleEffect();
    ~WobbleEffect() override;

    static bool supported();

    void reconfigure(ReconfigureFlags flags) override;
    void prePaintWindow(RenderView *view, EffectWindow *w, WindowPrePaintData &data) override;
    void postPaintScreen() override;
    bool isActive() const override;

    // After the Maximize effect, like KWin's: otherwise dragging a maximised window leaves marks.
    int requestedEffectChainPosition() const override
    {
        return 70;
    }

protected:
    void apply(EffectWindow *w, int mask, WindowPaintData &data, WindowQuadList &quads) override;

private:
    struct Wobble {
        WobbleModel model;
        AnimationClock clock;
        RectF start; ///< the window when it was grabbed
        bool held = true;
    };

    void watch(EffectWindow *w);
    void grabbed(EffectWindow *w);
    void moved(EffectWindow *w);
    void letGo(EffectWindow *w);
    void settle(EffectWindow *w); ///< its size changed by itself: straight again
    void release(std::unordered_map<EffectWindow *, Wobble>::iterator it);
    static QRectF reachOf(const EffectWindow *w, const WobbleModel &model);
    void freeEdges(EffectWindow *w, Wobble &wobble) const;

    std::unordered_map<EffectWindow *, Wobble> m_windows;
    Region m_repaint;
    WobbleSprings m_springs;
    bool m_moveWobble = true;
    bool m_resizeWobble = true;
};

} // namespace Airly
