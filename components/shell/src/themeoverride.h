// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#pragma once

#include <QColor>
#include <QPointer>
#include <QQuickItem>
#include <QtQmlIntegration/qqmlintegration.h>

/// Gives `target` and everything inside it its own text colour (Kirigami's textColor, which
/// labels and symbolic icons follow), as if the colour scheme said so. Used on the menu bar's
/// panel, whose text follows the wallpaper behind it rather than light or dark mode. Clearing
/// `textColor` (or `active`) hands the colour back to the scheme.
class ThemeOverride : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QQuickItem *target READ target WRITE setTarget NOTIFY targetChanged)
    Q_PROPERTY(QColor textColor READ textColor WRITE setTextColor NOTIFY textColorChanged)
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)

public:
    explicit ThemeOverride(QObject *parent = nullptr);
    ~ThemeOverride() override;

    QQuickItem *target() const;
    void setTarget(QQuickItem *target);
    QColor textColor() const;
    void setTextColor(const QColor &color);
    bool active() const;
    void setActive(bool active);

    /// The topmost item above `item`: its whole window, as far as items go.
    Q_INVOKABLE static QQuickItem *topOf(QQuickItem *item);

Q_SIGNALS:
    void targetChanged();
    void textColorChanged();
    void activeChanged();

private:
    void apply(QQuickItem *item, bool set);

    QPointer<QQuickItem> m_target;
    QColor m_textColor;
    bool m_active = true;
};
