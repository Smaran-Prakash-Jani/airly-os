// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#include "button.h"

#include "decoration.h"
#include "metrics.h"

#include <KDecoration3/DecoratedWindow>
#include <QPainter>
#include <QPainterPath>

namespace Vanguard
{
using KDecoration3::DecorationButtonType;

Button::Button(DecorationButtonType type, Decoration *decoration, QObject *parent)
    : KDecoration3::DecorationButton(type, decoration, parent)
{
    // Only the circle and the area around it change on hover or press.
    connect(this, &DecorationButton::hoveredChanged, this, [this] {
        update();
    });
    connect(this, &DecorationButton::pressedChanged, this, [this] {
        update();
    });
}

Button::Button(QObject *parent, const QVariantList &args)
    : Button(args.at(0).value<DecorationButtonType>(), args.at(1).value<Decoration *>(), parent)
{
    setGeometry(QRectF(0, 0, Metrics::ButtonSlot, Metrics::MinTitleBarHeight));
}

KDecoration3::DecorationButton *Button::create(DecorationButtonType type, KDecoration3::Decoration *decoration, QObject *parent)
{
    auto *deco = qobject_cast<Decoration *>(decoration);
    if (!deco) {
        return nullptr;
    }
    KDecoration3::DecoratedWindow *w = deco->window();
    Button *button = nullptr;
    switch (type) {
    case DecorationButtonType::Close:
        button = new Button(type, deco, parent);
        button->setVisible(w->isCloseable());
        connect(w, &KDecoration3::DecoratedWindow::closeableChanged, button, &Button::setVisible);
        break;
    case DecorationButtonType::Minimize:
        button = new Button(type, deco, parent);
        button->setVisible(w->isMinimizeable());
        connect(w, &KDecoration3::DecoratedWindow::minimizeableChanged, button, &Button::setVisible);
        break;
    case DecorationButtonType::Maximize:
        button = new Button(type, deco, parent);
        button->setVisible(w->isMaximizeable());
        connect(w, &KDecoration3::DecoratedWindow::maximizeableChanged, button, &Button::setVisible);
        connect(w, &KDecoration3::DecoratedWindow::maximizedChanged, button, [button] {
            button->update();
        });
        break;
    default:
        // Everything else (window menu, keep above, …) lives in the right-click menu.
        break;
    }
    return button;
}

void Button::paint(QPainter *painter, const QRectF &repaintArea)
{
    auto *deco = qobject_cast<Decoration *>(decoration());
    if (!deco || !isVisible() || !geometry().intersects(repaintArea)) {
        return;
    }

    const bool lit = deco->window()->isActive() || deco->buttonsHovered();
    Colors::Light colors = deco->isDark() ? Colors::InactiveDark : Colors::InactiveLight;
    if (lit) {
        switch (type()) {
        case DecorationButtonType::Close:
            colors = Colors::Close;
            break;
        case DecorationButtonType::Minimize:
            colors = Colors::Minimize;
            break;
        case DecorationButtonType::Maximize:
            colors = Colors::Maximize;
            break;
        default:
            break;
        }
    }
    if (isPressed()) {
        colors.fill = colors.fill.darker(118);
        colors.ring = colors.ring.darker(118);
    }

    const QPointF centre = geometry().center();
    const qreal d = Metrics::ButtonDiameter;
    const QRectF circle(centre.x() - d / 2, centre.y() - d / 2, d, d);

    painter->save();
    painter->setRenderHint(QPainter::Antialiasing);
    painter->setPen(Qt::NoPen);
    painter->setBrush(colors.ring);
    painter->drawEllipse(circle);
    painter->setBrush(colors.fill);
    painter->drawEllipse(circle.adjusted(0.6, 0.6, -0.6, -0.6));
    if (lit && deco->buttonsHovered()) {
        paintGlyph(painter, centre, colors.glyph);
    }
    painter->restore();
}

void Button::paintGlyph(QPainter *painter, const QPointF &centre, const QColor &color) const
{
    QPen pen(color, 1.3, Qt::SolidLine, Qt::RoundCap);
    switch (type()) {
    case DecorationButtonType::Close: {
        const qreal a = 2.6;
        painter->setPen(pen);
        painter->drawLine(centre + QPointF(-a, -a), centre + QPointF(a, a));
        painter->drawLine(centre + QPointF(-a, a), centre + QPointF(a, -a));
        break;
    }
    case DecorationButtonType::Minimize: {
        const qreal a = 3.2;
        painter->setPen(pen);
        painter->drawLine(centre + QPointF(-a, 0), centre + QPointF(a, 0));
        break;
    }
    case DecorationButtonType::Maximize: {
        // Two right triangles on the diagonal. Their square corner points outwards, or towards
        // the middle once the window is maximised.
        const bool inward = decoration() && decoration()->window()->isMaximized();
        const qreal reach = inward ? 0.7 : 3.5; // middle to the square corner
        const qreal leg = inward ? 4.0 : 5.0;
        const qreal toward = inward ? 1.0 : -1.0; // legs run away from, or back towards, the middle
        painter->setPen(Qt::NoPen);
        painter->setBrush(color);
        for (const qreal side : {-1.0, 1.0}) {
            const QPointF corner = centre + QPointF(side * reach, side * reach);
            QPainterPath triangle;
            triangle.moveTo(corner);
            triangle.lineTo(corner + QPointF(toward * side * leg, 0));
            triangle.lineTo(corner + QPointF(0, toward * side * leg));
            triangle.closeSubpath();
            painter->drawPath(triangle);
        }
        break;
    }
    default:
        break;
    }
}
}
