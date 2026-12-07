// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#include "dock.h"

#include <KWindowEffects>
#include <QPainterPath>
#include <QRegion>
#include <QWindow>
#include <algorithm>

using namespace Qt::StringLiterals;

namespace
{
constexpr int MinIconSize = 32;
constexpr int MaxIconSize = 128;

QRegion roundedRegion(const QRectF &rect, qreal radius)
{
    QPainterPath path;
    path.addRoundedRect(rect, radius, radius);
    return QRegion(path.toFillPolygon().toPolygon());
}
}

Dock::Dock(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"vanguarddockrc"_s))
    , m_watcher(KConfigWatcher::create(m_config))
{
    connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &changed, const QByteArrayList &names) {
        if (changed.name() != "General"_L1) {
            return;
        }
        if (names.contains("Launchers")) {
            Q_EMIT launchersChanged();
        }
        Q_EMIT settingsChanged();
    });
}

KConfigGroup Dock::group() const
{
    return m_config->group(u"General"_s);
}

int Dock::iconSize() const
{
    return std::clamp(group().readEntry("IconSize", 56), MinIconSize, MaxIconSize);
}

bool Dock::magnification() const
{
    return group().readEntry("Magnification", true);
}

int Dock::magnifiedSize() const
{
    return std::clamp(group().readEntry("MagnifiedSize", 88), iconSize(), MaxIconSize);
}

QString Dock::position() const
{
    const QString position = group().readEntry("Position", u"bottom"_s);
    return (position == "left"_L1 || position == "right"_L1) ? position : u"bottom"_s;
}

bool Dock::autoHide() const
{
    return group().readEntry("AutoHide", false);
}

QStringList Dock::launchers() const
{
    return group().readEntry("Launchers", QStringList());
}

void Dock::setLaunchers(const QStringList &launchers)
{
    if (launchers == this->launchers()) {
        return;
    }
    KConfigGroup general = group();
    general.writeEntry("Launchers", launchers, KConfig::Notify);
    m_config->sync();
    Q_EMIT launchersChanged();
}

void Dock::setGlassRegion(QWindow *window, const QRectF &rect, qreal radius)
{
    if (!window) {
        return;
    }
    if (rect.isEmpty()) {
        KWindowEffects::enableBlurBehind(window, false);
        return;
    }
    KWindowEffects::enableBlurBehind(window, true, roundedRegion(rect, radius));
}

void Dock::setInputRegion(QWindow *window, const QRectF &rect)
{
    if (window) {
        window->setMask(rect.toAlignedRect());
    }
}
