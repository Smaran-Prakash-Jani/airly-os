// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#include "glassarea.h"

#include <QHash>
#include <QPointer>
#include <QPainterPath>
#include <QQuickWindow>
#include <QRegion>
#include <QSet>

#include <algorithm>
#include <utility>

#include <KWindowEffects>

/// The glass of one window: the union of its GlassAreas, sent to KWin when it changes. It is
/// worked out once per frame (QQuickWindow::afterAnimating), so moving and animated items keep
/// their glass under them without a signal from every ancestor.
class GlassRegion : public QObject
{
public:
    static GlassRegion *of(QQuickWindow *window)
    {
        auto &region = s_regions[window];
        if (!region) {
            region = new GlassRegion(window);
        }
        return region;
    }

    void add(GlassArea *area)
    {
        m_areas.insert(area);
        changed();
    }

    void remove(GlassArea *area)
    {
        m_areas.remove(area);
        changed();
    }

    void changed()
    {
        if (m_window) {
            m_window->update();
        }
    }

private:
    explicit GlassRegion(QQuickWindow *window)
        : QObject(window)
        , m_window(window)
        , m_key(window)
    {
        connect(window, &QQuickWindow::afterAnimating, this, &GlassRegion::sync);
        connect(window, &QWindow::visibleChanged, this, [this](bool visible) {
            if (visible) {
                m_sent = QRegion();
                m_haveSent = false;
                changed();
            }
        });
    }

    ~GlassRegion() override
    {
        s_regions.remove(m_key);
    }

    void sync()
    {
        QRegion region;
        for (GlassArea *area : std::as_const(m_areas)) {
            const QRectF rect = area->sceneRect();
            if (rect.isEmpty()) {
                continue;
            }
            const qreal radius = std::min({area->radius(), rect.width() / 2, rect.height() / 2});
            QPainterPath path;
            path.addRoundedRect(rect, radius, radius);
            region += QRegion(path.toFillPolygon().toPolygon());
        }
        if (m_haveSent && region == m_sent) {
            return;
        }
        m_sent = region;
        m_haveSent = true;
        KWindowEffects::enableBlurBehind(m_window, !region.isEmpty(), region);
    }

    QPointer<QQuickWindow> m_window;
    QQuickWindow *const m_key; // the window, still known while it is being destroyed
    QSet<GlassArea *> m_areas;
    QRegion m_sent;
    bool m_haveSent = false;

    static QHash<QQuickWindow *, GlassRegion *> s_regions;
};

QHash<QQuickWindow *, GlassRegion *> GlassRegion::s_regions;

GlassArea::GlassArea(QQuickItem *parent)
    : QQuickItem(parent)
{
}

GlassArea::~GlassArea()
{
    attach(nullptr);
}

qreal GlassArea::radius() const
{
    return m_radius;
}

void GlassArea::setRadius(qreal radius)
{
    if (qFuzzyCompare(m_radius, radius)) {
        return;
    }
    m_radius = radius;
    Q_EMIT radiusChanged();
    if (m_window) {
        GlassRegion::of(m_window)->changed();
    }
}

QRectF GlassArea::sceneRect() const
{
    if (!isVisible() || width() <= 0 || height() <= 0) {
        return {};
    }
    // Faded out (by itself or a parent): no glass.
    qreal opacity = 1;
    for (const QQuickItem *item = this; item; item = item->parentItem()) {
        opacity *= item->opacity();
    }
    if (opacity < 0.02) {
        return {};
    }
    return mapRectToScene(boundingRect());
}

void GlassArea::itemChange(ItemChange change, const ItemChangeData &value)
{
    QQuickItem::itemChange(change, value);
    if (change == ItemSceneChange) {
        attach(value.window);
    } else if ((change == ItemVisibleHasChanged || change == ItemOpacityHasChanged) && m_window) {
        GlassRegion::of(m_window)->changed();
    }
}

void GlassArea::geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry)
{
    QQuickItem::geometryChange(newGeometry, oldGeometry);
    if (m_window) {
        GlassRegion::of(m_window)->changed();
    }
}

void GlassArea::attach(QQuickWindow *window)
{
    if (m_window == window) {
        return;
    }
    if (m_window) {
        GlassRegion::of(m_window)->remove(this);
    }
    m_window = window;
    if (m_window) {
        GlassRegion::of(m_window)->add(this);
    }
}
