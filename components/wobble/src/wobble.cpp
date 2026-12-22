/*
    Based on KWin's Wobbly Windows effect.

    SPDX-FileCopyrightText: 2008 Cédric Borgese <cedric.borgese@gmail.com>
    SPDX-FileCopyrightText: 2026 Airly OS contributors

    SPDX-License-Identifier: GPL-3.0-or-later
*/

#include "wobble.h"

#include "effect/effecthandler.h"

#include <KConfigGroup>
#include <KSharedConfig>

#include <algorithm>

namespace Airly
{

// Pieces the window is cut into, each way, to bend it.
static constexpr int Pieces = 20;

// KWin's five levels, from a short shiver to jelly.
static constexpr std::array<WobbleSprings, 5> Levels{{
    {0.15, 0.80, 0.10},
    {0.10, 0.85, 0.10},
    {0.06, 0.90, 0.10},
    {0.03, 0.92, 0.20},
    {0.01, 0.97, 0.25},
}};

// Where a window is bent to, for the glass behind it (the same number as in components/glass).
static constexpr int WobbleReachRole = 0x41490001;

static WobbleFrame frameOf(const EffectWindow *w)
{
    const RectF frame = w->frameGeometry();
    return {frame.x(), frame.y(), frame.width(), frame.height()};
}

WobbleEffect::WobbleEffect()
{
    reconfigure(ReconfigureAll);
    connect(effects, &EffectsHandler::windowAdded, this, &WobbleEffect::watch);
    connect(effects, &EffectsHandler::windowDeleted, this, [this](EffectWindow *w) {
        m_windows.erase(w);
    });
    const auto windows = effects->stackingOrder();
    for (EffectWindow *w : windows) {
        watch(w);
    }
}

WobbleEffect::~WobbleEffect() = default;

bool WobbleEffect::supported()
{
    return OffscreenEffect::supported() && effects->animationsSupported();
}

void WobbleEffect::reconfigure(ReconfigureFlags)
{
    const KConfigGroup group = effects->config()->group(QStringLiteral("Effect-airly_wobble"));
    m_springs = Levels[std::clamp(group.readEntry("WobblynessLevel", 0), 0, int(Levels.size()) - 1)];
    m_moveWobble = group.readEntry("MoveWobble", true);
    m_resizeWobble = group.readEntry("ResizeWobble", true);
}

bool WobbleEffect::isActive() const
{
    return !m_windows.empty();
}

void WobbleEffect::watch(EffectWindow *w)
{
    connect(w, &EffectWindow::windowStartUserMovedResized, this, &WobbleEffect::grabbed);
    connect(w, &EffectWindow::windowStepUserMovedResized, this, &WobbleEffect::moved);
    connect(w, &EffectWindow::windowFinishUserMovedResized, this, &WobbleEffect::letGo);
    // Going in or out of full screen, or filling the screen, is not a pull on the window: bent
    // towards its new size it would shoot past the screen's edges and swing back.
    connect(w, &EffectWindow::windowFullScreenChanged, this, &WobbleEffect::settle);
    connect(w, &EffectWindow::windowMaximizedStateChanged, this, &WobbleEffect::settle);
}

void WobbleEffect::settle(EffectWindow *w)
{
    const auto it = m_windows.find(w);
    if (it == m_windows.end()) {
        return;
    }
    if (it->second.held) {
        // Dragged out of filling the screen: it wobbles on from the size it has now.
        const QPointF pointer = effects->cursorPos();
        it->second.start = w->frameGeometry();
        it->second.model.reset(frameOf(w));
        it->second.model.grab(frameOf(w), pointer.x(), pointer.y());
        w->setData(WobbleReachRole, QVariant());
    } else {
        release(it);
    }
    effects->addRepaintFull();
}

void WobbleEffect::release(std::unordered_map<EffectWindow *, Wobble>::iterator it)
{
    EffectWindow *w = it->first;
    m_windows.erase(it);
    w->setData(WobbleReachRole, QVariant());
    unredirect(w);
    if (m_windows.empty()) {
        effects->addRepaintFull();
    }
}

QRectF WobbleEffect::reachOf(const EffectWindow *w, const WobbleModel &model)
{
    // A Bézier patch stays within its net; the shadow is around it, stretched a little.
    WobblePoint first = model.point(0);
    double left = first.x, right = first.x, top = first.y, bottom = first.y;
    for (int i = 1; i < WobbleModel::Count; ++i) {
        const WobblePoint at = model.point(i);
        left = std::min(left, at.x);
        right = std::max(right, at.x);
        top = std::min(top, at.y);
        bottom = std::max(bottom, at.y);
    }
    const RectF frame = w->frameGeometry();
    const RectF whole = w->expandedGeometry();
    const auto room = [](double shadow) {
        return std::max(shadow, 0.0) * 1.5 + 2;
    };
    return QRectF(QPointF(left - room(frame.left() - whole.left()), top - room(frame.top() - whole.top())),
                  QPointF(right + room(whole.right() - frame.right()), bottom + room(whole.bottom() - frame.bottom())));
}

void WobbleEffect::grabbed(EffectWindow *w)
{
    if (w->isSpecialWindow() || !((w->isUserMove() && m_moveWobble) || (w->isUserResize() && m_resizeWobble))) {
        return;
    }
    const auto [it, isNew] = m_windows.try_emplace(w);
    Wobble &wobble = it->second;
    if (isNew) {
        wobble.model.reset(frameOf(w));
        redirect(w);
    }
    wobble.held = true;
    wobble.start = w->frameGeometry();
    const QPointF pointer = effects->cursorPos();
    wobble.model.grab(frameOf(w), pointer.x(), pointer.y());
    // While resizing, an edge stays straight until it has moved.
    const bool all = !w->isUserResize();
    wobble.model.left = wobble.model.top = wobble.model.right = wobble.model.bottom = all;
}

void WobbleEffect::freeEdges(EffectWindow *w, Wobble &wobble) const
{
    const RectF frame = w->frameGeometry();
    wobble.model.left |= frame.x() != wobble.start.x();
    wobble.model.top |= frame.y() != wobble.start.y();
    wobble.model.right |= frame.right() != wobble.start.right();
    wobble.model.bottom |= frame.bottom() != wobble.start.bottom();
}

void WobbleEffect::moved(EffectWindow *w)
{
    if (const auto it = m_windows.find(w); it != m_windows.end()) {
        freeEdges(w, it->second);
        // Bent, the window lies between pixels: whole ones would make it tremble.
        setVertexSnappingMode(RenderGeometry::VertexSnappingMode::None);
    }
}

void WobbleEffect::letGo(EffectWindow *w)
{
    if (const auto it = m_windows.find(w); it != m_windows.end()) {
        it->second.held = false;
        freeEdges(w, it->second);
    }
}

void WobbleEffect::prePaintWindow(RenderView *view, EffectWindow *w, WindowPrePaintData &data)
{
    if (const auto it = m_windows.find(w); it != m_windows.end()) {
        Wobble &wobble = it->second;
        const auto elapsed = wobble.clock.tick(view);
        if (elapsed.count() > 0) {
            wobble.model.advance(frameOf(w), m_springs, elapsed.count());
        }
        if (elapsed.count() > 0 && !wobble.model.wobbling()) {
            if (wobble.held) {
                setVertexSnappingMode(RenderGeometry::VertexSnappingMode::Round);
            } else {
                release(it);
            }
        }
        if (const auto still = m_windows.find(w); still != m_windows.end()) {
            data.setTransformed();
            const WobbleModel &model = still->second.model;
            w->setData(WobbleReachRole, model.wobbling() ? QVariant(reachOf(w, model)) : QVariant());
        }
    }
    effects->prePaintWindow(view, w, data);
}

void WobbleEffect::apply(EffectWindow *w, int, WindowPaintData &data, WindowQuadList &quads)
{
    const auto it = m_windows.find(w);
    if (it == m_windows.end() || !it->second.model.wobbling()) {
        return;
    }
    const RectF frame = w->frameGeometry();
    if (frame.width() <= 0 || frame.height() <= 0) {
        return;
    }

    std::array<WobblePoint, WobbleModel::Count> net;
    for (int i = 0; i < WobbleModel::Count; ++i) {
        net[i] = it->second.model.point(i);
    }
    // The place of a point of the window (0 to 1 each way) on the bent surface: a Bézier patch.
    const auto bend = [&net](double u, double v) {
        const auto weights = [](double t) {
            const double s = 1.0 - t;
            return std::array<double, WobbleModel::Side>{s * s * s, 3 * s * s * t, 3 * s * t * t, t * t * t};
        };
        const auto across = weights(u);
        const auto down = weights(v);
        WobblePoint place;
        for (int j = 0; j < WobbleModel::Side; ++j) {
            for (int i = 0; i < WobbleModel::Side; ++i) {
                const double weight = across[i] * down[j];
                place.x += weight * net[j * WobbleModel::Side + i].x;
                place.y += weight * net[j * WobbleModel::Side + i].y;
            }
        }
        return place;
    };

    double left = 0;
    double top = 0;
    double right = w->width();
    double bottom = w->height();
    quads = quads.makeRegularGrid(Pieces, Pieces);
    for (WindowQuad &quad : quads) {
        for (int i = 0; i < 4; ++i) {
            WindowVertex &vertex = quad[i];
            const WobblePoint place = bend(vertex.x() / frame.width(), vertex.y() / frame.height());
            vertex.move(place.x - frame.x(), place.y - frame.y());
        }
        left = std::min(left, quad.left());
        top = std::min(top, quad.top());
        right = std::max(right, quad.right());
        bottom = std::max(bottom, quad.bottom());
    }

    // What it covers now has to be painted again next time; one pixel more, for rounding.
    RectF covered(left * data.xScale() + w->x() + data.xTranslation(),
                  top * data.yScale() + w->y() + data.yTranslation(),
                  (right - left + 1.0) * data.xScale(),
                  (bottom - top + 1.0) * data.yScale());
    covered.adjust(-1.0, -1.0, 1.0, 1.0);
    m_repaint = m_repaint.united(covered.toAlignedRect());
}

void WobbleEffect::postPaintScreen()
{
    if (!m_repaint.isEmpty()) {
        effects->addRepaint(m_repaint);
        m_repaint = Region();
    }
    effects->postPaintScreen();
}

} // namespace Airly

#include "moc_wobble.cpp"
