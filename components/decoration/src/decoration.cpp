// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "decoration.h"

#include "button.h"
#include "metrics.h"
#include "shadow.h"

#include <KDecoration3/DecoratedWindow>
#include <KDecoration3/DecorationButtonGroup>
#include <KDecoration3/DecorationSettings>
#include <QFontMetricsF>
#include <QHash>
#include <QHoverEvent>
#include <QPainter>
#include <QPainterPath>
#include <QTimer>
#include <cmath>

namespace Airly
{
namespace
{
using KDecoration3::DecoratedWindow;
using KDecoration3::DecorationSettings;

// Shadows are the same for every window of a look, so they are built once and shared.
struct ShadowSet {
    std::shared_ptr<KDecoration3::DecorationShadow> active;
    std::shared_ptr<KDecoration3::DecorationShadow> inactive;
};
ShadowSet g_lightShadows;
ShadowSet g_darkShadows;
int g_liveDecorations = 0;

// The title without the app's name. KDE, Qt and Firefox end a title with " — App", and the menu
// bar already shows the front app, so like a Mac the frame shows "Home", not "Home — Dolphin".
// Apps whose whole title is their KDE name show the plain name Airly gives them everywhere else
// (/usr/libexec/airly/app-names): "KCalc" is Calculator, like on a Mac.
const QHash<QString, QString> &plainNames()
{
    static const QHash<QString, QString> names = {
        {QStringLiteral("KCalc"), QStringLiteral("Calculator")},
        {QStringLiteral("Dolphin"), QStringLiteral("Files")},
        {QStringLiteral("Konsole"), QStringLiteral("Terminal")},
        {QStringLiteral("Discover"), QStringLiteral("App Store")},
        {QStringLiteral("Kate"), QStringLiteral("Text Editor")},
        {QStringLiteral("Spectacle"), QStringLiteral("Screenshot")},
        {QStringLiteral("Filelight"), QStringLiteral("Disk Usage")},
        {QStringLiteral("Ark"), QStringLiteral("Archive Manager")},
        {QStringLiteral("KCharSelect"), QStringLiteral("Characters")},
        {QStringLiteral("Info Center"), QStringLiteral("System Information")},
        {QStringLiteral("Desktop Sharing"), QStringLiteral("Screen Sharing")},
        {QStringLiteral("KWalletManager"), QStringLiteral("Passwords")},
        {QStringLiteral("KDE Partition Manager"), QStringLiteral("Disks")},
        {QStringLiteral("Emoji Selector"), QStringLiteral("Emoji")},
        {QStringLiteral("Gwenview"), QStringLiteral("Photos")},
        {QStringLiteral("Haruna"), QStringLiteral("Videos")},
        {QStringLiteral("Okular"), QStringLiteral("Document Viewer")},
        {QStringLiteral("KClock"), QStringLiteral("Clock")},
        {QStringLiteral("Flatseal"), QStringLiteral("App Permissions")},
        {QStringLiteral("Cider"), QStringLiteral("Apple Music")},
    };
    return names;
}

QString documentTitle(const QString &caption)
{
    const qsizetype separator = caption.lastIndexOf(QStringLiteral(" \u2014 "));
    const QString title = separator > 0 ? caption.left(separator) : caption;
    return plainNames().value(title, title);
}

ShadowSet &shadowsFor(bool dark)
{
    ShadowSet &set = dark ? g_darkShadows : g_lightShadows;
    if (!set.active) {
        // Dark windows need a stronger shadow to separate from a dark desktop.
        const qreal k = dark ? 1.6 : 1.0;
        set.active = makeShadow(Metrics::CornerRadius, {{1, 1.0, 0.16 * k}, {20, 26, 0.30 * k}});
        set.inactive = makeShadow(Metrics::CornerRadius, {{1, 1.0, 0.10 * k}, {10, 15, 0.17 * k}});
    }
    return set;
}
}

Decoration::Decoration(QObject *parent, const QVariantList &args)
    : KDecoration3::Decoration(parent, args)
{
    ++g_liveDecorations;
}

Decoration::~Decoration()
{
    if (--g_liveDecorations == 0) {
        g_lightShadows = {};
        g_darkShadows = {};
    }
}

bool Decoration::init()
{
    DecoratedWindow *w = window();
    const auto s = settings();

    const auto relayout = [this] {
        updateLayout();
    };
    const auto restyle = [this] {
        updateLayout();
        updateShadow();
        update();
    };

    connect(w, &DecoratedWindow::activeChanged, this, restyle);
    connect(w, &DecoratedWindow::paletteChanged, this, restyle);
    connect(w, &DecoratedWindow::captionChanged, this, [this] {
        update(titleBar());
    });
    connect(w, &DecoratedWindow::widthChanged, this, relayout);
    connect(w, &DecoratedWindow::maximizedChanged, this, relayout);
    connect(w, &DecoratedWindow::adjacentScreenEdgesChanged, this, relayout);
    connect(w, &DecoratedWindow::shadedChanged, this, relayout);
    connect(w, &DecoratedWindow::nextScaleChanged, this, relayout);
    connect(s.get(), &DecorationSettings::fontChanged, this, relayout);
    connect(s.get(), &DecorationSettings::reconfigured, this, relayout);
    // The button groups rebuild themselves when the layout setting changes; place them after.
    const auto placeButtons = [this] {
        QTimer::singleShot(0, this, &Decoration::updateButtons);
    };
    connect(s.get(), &DecorationSettings::decorationButtonsLeftChanged, this, placeButtons);
    connect(s.get(), &DecorationSettings::decorationButtonsRightChanged, this, placeButtons);

    if (titled()) {
        m_left = new KDecoration3::DecorationButtonGroup(KDecoration3::DecorationButtonGroup::Position::Left, this, &Button::create);
        m_right = new KDecoration3::DecorationButtonGroup(KDecoration3::DecorationButtonGroup::Position::Right, this, &Button::create);
    }

    updateLayout();
    updateShadow();
    return true;
}

bool Decoration::titled() const
{
    return style() != KDecoration3::Style::Shadow;
}

bool Decoration::cornersRounded() const
{
    // Like a Mac, windows keep their rounded corners when they fill the screen or sit against an
    // edge; only full screen (which has no frame at all) is square.
    return true;
}

qreal Decoration::titleBarHeight() const
{
    const qreal text = settings()->fontMetrics().height();
    return std::max(Metrics::MinTitleBarHeight, std::ceil(text + 2 * Metrics::TitleBarPadding));
}

bool Decoration::isDark() const
{
    return titleBarColor().lightnessF() < 0.5;
}

QColor Decoration::titleBarColor() const
{
    // The window's own background, so the title bar and the app's toolbar read as one surface.
    return window()->palette().color(QPalette::Window);
}

bool Decoration::buttonsHovered() const
{
    return m_buttonsHovered;
}

bool Decoration::altHeld() const
{
    return m_altHeld;
}

void Decoration::updateLayout()
{
    const qreal top = titled() ? titleBarHeight() : 0;
    setBorders(QMarginsF(0, top, 0, 0));
    setTitleBar(QRectF(0, 0, window()->width(), top));

    const qreal grab = window()->isMaximized() ? 0 : Metrics::ResizeArea;
    setResizeOnlyBorders(QMarginsF(grab, grab, grab, grab));

    const qreal r = cornersRounded() ? Metrics::CornerRadius : 0;
    // KWin clips the window to these corners. A title bar paints its own top corners.
    const qreal topRadius = (titled() && !window()->isShaded()) ? 0 : r;
    setBorderRadius(KDecoration3::BorderRadius(topRadius, topRadius, r, r));

    // A one-device-pixel edge, so windows stay distinct on top of each other (filled ones too).
    const bool active = window()->isActive();
    const QColor edge = isDark() ? QColor(255, 255, 255, active ? 44 : 30) : QColor(0, 0, 0, active ? 50 : 34);
    const qreal pixel = 1.0 / std::max<qreal>(window()->nextScale(), 1.0);
    setBorderOutline(KDecoration3::BorderOutline(pixel, edge, KDecoration3::BorderRadius(r, r, r, r)));

    updateButtons();
}

void Decoration::updateButtons()
{
    if (!m_left || !m_right) {
        return;
    }
    const QSizeF slot(Metrics::ButtonSlot, titleBarHeight());
    for (auto *group : {m_left, m_right}) {
        group->setSpacing(0);
        for (KDecoration3::DecorationButton *button : group->buttons()) {
            button->setGeometry(QRectF(QPointF(0, 0), slot));
        }
    }
    m_left->setPos(QPointF(Metrics::ButtonEdgeMargin, 0));
    m_right->setPos(QPointF(size().width() - m_right->geometry().width() - Metrics::ButtonEdgeMargin, 0));
    update();
}

void Decoration::updateShadow()
{
    ShadowSet &set = shadowsFor(isDark());
    setShadow(window()->isActive() ? set.active : set.inactive);
}

QRectF Decoration::buttonsArea() const
{
    if (!m_left || !m_right) {
        return {};
    }
    return m_left->geometry().united(m_right->geometry());
}

void Decoration::setButtonsHovered(bool hovered)
{
    if (hovered == m_buttonsHovered) {
        return;
    }
    m_buttonsHovered = hovered;
    if (m_left) {
        update(m_left->geometry());
    }
    if (m_right) {
        update(m_right->geometry());
    }
}

void Decoration::hoverMoveEvent(QHoverEvent *event)
{
    KDecoration3::Decoration::hoverMoveEvent(event);
    const QPointF pos = event->position();
    setButtonsHovered((m_left && m_left->geometry().contains(pos)) || (m_right && m_right->geometry().contains(pos)));
    const bool alt = event->modifiers() & Qt::AltModifier;
    if (alt != m_altHeld) {
        m_altHeld = alt; // the green button shows a plus: Alt-click fills instead of full screen
        if (m_left) {
            update(m_left->geometry());
        }
        if (m_right) {
            update(m_right->geometry());
        }
    }
}

void Decoration::hoverLeaveEvent(QHoverEvent *event)
{
    KDecoration3::Decoration::hoverLeaveEvent(event);
    m_altHeld = false;
    setButtonsHovered(false);
}

void Decoration::paint(QPainter *painter, const QRectF &repaintArea)
{
    if (!titled()) {
        return; // KWin draws the outline and shadow; the window draws everything else.
    }

    const QRectF bar(0, 0, size().width(), borderTop());
    const qreal r = cornersRounded() ? Metrics::CornerRadius : 0;

    painter->save();
    painter->setRenderHint(QPainter::Antialiasing);
    painter->setPen(Qt::NoPen);
    painter->setBrush(titleBarColor());
    if (r <= 0) {
        painter->drawRect(bar);
    } else if (window()->isShaded()) {
        painter->drawRoundedRect(bar, r, r);
    } else {
        // Round only the top corners; the window below continues the bottom edge.
        QPainterPath path;
        path.moveTo(bar.left(), bar.bottom());
        path.lineTo(bar.left(), bar.top() + r);
        path.arcTo(QRectF(bar.left(), bar.top(), 2 * r, 2 * r), 180, -90);
        path.lineTo(bar.right() - r, bar.top());
        path.arcTo(QRectF(bar.right() - 2 * r, bar.top(), 2 * r, 2 * r), 90, -90);
        path.lineTo(bar.right(), bar.bottom());
        path.closeSubpath();
        painter->drawPath(path);
    }
    painter->restore();

    // Title: centred on the window, kept clear of the buttons, shortened with … if needed.
    const QString caption = documentTitle(window()->caption());
    if (!caption.isEmpty() && repaintArea.intersects(bar)) {
        QFont font = settings()->font();
        font.setWeight(QFont::DemiBold);
        const QFontMetricsF metrics(font);

        const qreal leftLimit = (m_left && !m_left->buttons().isEmpty() ? m_left->geometry().right() : Metrics::ButtonEdgeMargin) + Metrics::TitleGap;
        const qreal rightLimit = (m_right && !m_right->buttons().isEmpty() ? m_right->geometry().left() : bar.width() - Metrics::ButtonEdgeMargin) - Metrics::TitleGap;
        const qreal room = std::max<qreal>(0, rightLimit - leftLimit);
        const QString text = metrics.elidedText(caption, Qt::ElideRight, room);
        const qreal width = metrics.horizontalAdvance(text);
        const qreal x = std::clamp((bar.width() - width) / 2, leftLimit, std::max(leftLimit, rightLimit - width));

        QColor ink = window()->palette().color(QPalette::WindowText);
        ink.setAlphaF(window()->isActive() ? 0.86 : 0.42);

        painter->save();
        painter->setFont(font);
        painter->setPen(ink);
        painter->drawText(QRectF(x, bar.top(), width + 1, bar.height()), Qt::AlignLeft | Qt::AlignVCenter | Qt::TextSingleLine, text);
        painter->restore();
    }

    if (m_left) {
        m_left->paint(painter, repaintArea);
    }
    if (m_right) {
        m_right->paint(painter, repaintArea);
    }
}
}
