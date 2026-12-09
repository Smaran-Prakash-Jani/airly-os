// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#include "themeoverride.h"

#include <QQmlEngine>

#include <Kirigami/Platform/PlatformTheme>

using Kirigami::Platform::PlatformTheme;

ThemeOverride::ThemeOverride(QObject *parent)
    : QObject(parent)
{
}

ThemeOverride::~ThemeOverride()
{
    apply(m_target, false);
}

QQuickItem *ThemeOverride::target() const
{
    return m_target;
}

void ThemeOverride::setTarget(QQuickItem *target)
{
    if (m_target == target) {
        return;
    }
    apply(m_target, false);
    m_target = target;
    apply(m_target, true);
    Q_EMIT targetChanged();
}

QColor ThemeOverride::textColor() const
{
    return m_textColor;
}

void ThemeOverride::setTextColor(const QColor &color)
{
    if (m_textColor == color) {
        return;
    }
    m_textColor = color;
    apply(m_target, true);
    Q_EMIT textColorChanged();
}

bool ThemeOverride::active() const
{
    return m_active;
}

void ThemeOverride::setActive(bool active)
{
    if (m_active == active) {
        return;
    }
    m_active = active;
    apply(m_target, true);
    Q_EMIT activeChanged();
}

QQuickItem *ThemeOverride::topOf(QQuickItem *item)
{
    while (item && item->parentItem()) {
        item = item->parentItem();
    }
    return item;
}

void ThemeOverride::apply(QQuickItem *item, bool set)
{
    if (!item) {
        return;
    }
    auto *theme = qobject_cast<PlatformTheme *>(qmlAttachedPropertiesObject<PlatformTheme>(item, true));
    if (!theme) {
        return;
    }
    const bool on = set && m_active && m_textColor.isValid();
    QColor faded = m_textColor;
    faded.setAlphaF(0.55);
    theme->setCustomTextColor(on ? m_textColor : QColor());
    theme->setCustomDisabledTextColor(on ? faded : QColor());
    // App menu titles switch to the "highlighted" text colour while hovered or open. Their
    // highlight is a faint capsule, not an accent-coloured box, so the words keep their colour.
    theme->setCustomHighlightedTextColor(on ? m_textColor : QColor());
}
