// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#pragma once

#include <KConfigWatcher>
#include <KSharedConfig>
#include <QObject>
#include <QTimer>

/// Keeps the app icons in the look chosen in Appearance ("Default" or "Tinted"). The light and
/// dark looks set their own icon theme, Airly or Airly Dark, whenever they're applied (from
/// Appearance, Control Centre's Dark Mode, or by the time of day), so with Tinted chosen this puts
/// Airly Tinted or Airly Tinted Dark in its place each time. The dock runs for the whole session,
/// so it does this for the desktop.
///
/// It also tells the dock when the icon theme changed, whoever changed it, so the dock and
/// Launchpad draw their icons again from the new theme instead of keeping the old ones.
class IconStyle : public QObject
{
    Q_OBJECT

public:
    explicit IconStyle(QObject *parent = nullptr);

Q_SIGNALS:
    void iconThemeChanged();

private:
    void apply();

    KSharedConfig::Ptr m_globals;
    KConfigWatcher::Ptr m_watcher;
    QTimer m_changed;
};
