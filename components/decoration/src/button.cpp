// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#include "button.h"

#include "decoration.h"
#include "metrics.h"

#include <KDecoration3/DecoratedWindow>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QMouseEvent>
#include <QPainter>
#include <QPainterPath>
#include <QPointer>
#include <QTimer>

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

    if (type == DecorationButtonType::Maximize) {
        // Like a Mac, the green button takes the window full screen (KWin script vanguard-fullscreen
        // gives it a Space of its own); Alt-click fills the screen between the menu bar and the
        // dock instead, as double-clicking the title bar does. Replaces KDecoration's own
        // connection, which would maximise.
        disconnect(this, &DecorationButton::clicked, decoration, &KDecoration3::Decoration::requestToggleMaximization);
        connect(this, &DecorationButton::clicked, this, &Button::zoom, Qt::QueuedConnection);
    }
}

void Button::mouseReleaseEvent(QMouseEvent *event)
{
    m_altClick = event->modifiers() & Qt::AltModifier;
    KDecoration3::DecorationButton::mouseReleaseEvent(event);
}

void Button::zoom(Qt::MouseButton button)
{
    auto *deco = decoration();
    if (!deco) {
        return;
    }
    if (button != Qt::LeftButton || m_altClick) {
        // Middle and right click keep KDE's maximise vertically and horizontally.
        deco->requestToggleMaximization(Qt::MouseButtons(button));
        return;
    }
    // KWin owns full screen; its script's shortcut acts on the active window, which this one is
    // after the click. Sent on the next turn of the event loop and without waiting for a reply:
    // the shortcut daemon runs inside KWin itself, and going full screen removes this frame.
    QTimer::singleShot(0, [] {
        QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.kde.kglobalaccel"),
                                                           QStringLiteral("/component/kwin"),
                                                           QStringLiteral("org.kde.kglobalaccel.Component"),
                                                           QStringLiteral("invokeShortcut"));
        call << QStringLiteral("Vanguard Full Screen");
        QDBusConnection::sessionBus().send(call);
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
        auto *deco = qobject_cast<Decoration *>(decoration());
        if (deco && deco->altHeld()) {
            // With Alt the button fills the screen instead, and shows a plus, as on a Mac.
            const qreal a = 3.4;
            painter->setPen(pen);
            painter->drawLine(centre + QPointF(-a, 0), centre + QPointF(a, 0));
            painter->drawLine(centre + QPointF(0, -a), centre + QPointF(0, a));
            break;
        }
        // Two right triangles on the diagonal, square corners pointing outwards: full screen.
        const qreal reach = 3.5; // middle to the square corner
        const qreal leg = 5.0;
        painter->setPen(Qt::NoPen);
        painter->setBrush(color);
        for (const qreal side : {-1.0, 1.0}) {
            const QPointF corner = centre + QPointF(side * reach, side * reach);
            QPainterPath triangle;
            triangle.moveTo(corner);
            triangle.lineTo(corner + QPointF(-side * leg, 0));
            triangle.lineTo(corner + QPointF(0, -side * leg));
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
