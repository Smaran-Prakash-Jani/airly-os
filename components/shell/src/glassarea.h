// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#pragma once

#include <QPointer>
#include <QQuickItem>
#include <QQuickWindow>
#include <QtQmlIntegration/qqmlintegration.h>

class GlassRegion;

/// Marks the rounded rectangle it covers as glass: KWin's glass effect draws the blurred, lit
/// glass behind it. Every GlassArea in a window adds its own piece, and the effect gives each piece
/// its own rim and edge, so a window can hold several separate panes of glass (Control Centre's
/// tiles, say). The region follows the item as it moves, scales, hides or fades out.
class GlassArea : public QQuickItem
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(qreal radius READ radius WRITE setRadius NOTIFY radiusChanged)

public:
    explicit GlassArea(QQuickItem *parent = nullptr);
    ~GlassArea() override;

    qreal radius() const;
    void setRadius(qreal radius);

    /// Where the glass is now, in window coordinates; empty while hidden or faded out.
    QRectF sceneRect() const;

Q_SIGNALS:
    void radiusChanged();

protected:
    void itemChange(ItemChange change, const ItemChangeData &value) override;
    void geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry) override;

private:
    void attach(QQuickWindow *window);

    qreal m_radius = 0;
    QPointer<QQuickWindow> m_window;
};
