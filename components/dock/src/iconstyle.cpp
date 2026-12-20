// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "iconstyle.h"

#include <KConfigGroup>
#include <KIconLoader>
#include <KIconTheme>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QIcon>

using namespace Qt::StringLiterals;

namespace
{
// Each look's icon theme, and the tinted and clear themes that stand in for it.
struct Family {
    QString plain;
    QString tinted;
    QString clear;
};
const QList<Family> s_families = {
    {u"Airly"_s, u"Airly-Tinted"_s, u"Airly-Clear"_s},
    {u"Airly-Dark"_s, u"Airly-Tinted-Dark"_s, u"Airly-Clear-Dark"_s},
};
}

IconStyle::IconStyle(QObject *parent)
    : QObject(parent)
    , m_globals(KSharedConfig::openConfig(u"kdeglobals"_s))
    , m_watcher(KConfigWatcher::create(m_globals))
{
    // The icon loader picks up a new theme when org.kde.KIconLoader's iconChanged arrives, which
    // can come a little after the setting; the dock draws its icons again once both are in.
    m_changed.setSingleShot(true);
    m_changed.setInterval(400);
    connect(&m_changed, &QTimer::timeout, this, [this] {
        // Switch this process's icon loader by hand: it reads the theme from Qt's theme name,
        // and doesn't always see the change by itself (seen with the tinted themes).
        m_globals->reparseConfiguration();
        KSharedConfig::openConfig()->reparseConfiguration();
        QIcon::setThemeName(m_globals->group(u"Icons"_s).readEntry("Theme", u"Airly"_s));
        KIconTheme::reconfigure();
        KIconLoader::global()->newIconLoader();
        Q_EMIT iconThemeChanged();
    });
    connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &group, const QByteArrayList &names) {
        if ((group.name() == "Icons"_L1 && names.contains("Theme")) || (group.name() == "Airly"_L1 && names.contains("IconStyle"))) {
            apply();
            m_changed.start();
        }
    });
    apply();
}

void IconStyle::apply()
{
    m_globals->reparseConfiguration();
    const QString style = m_globals->group(u"Airly"_s).readEntry("IconStyle", u"default"_s);
    KConfigGroup icons = m_globals->group(u"Icons"_s);
    const QString theme = icons.readEntry("Theme", u"Airly"_s);
    QString wanted = theme;
    for (const Family &family : s_families) {
        if (theme == family.plain || theme == family.tinted || theme == family.clear) {
            wanted = style == "tinted"_L1 ? family.tinted : style == "clear"_L1 ? family.clear : family.plain;
        }
    }
    if (wanted == theme) {
        return; // another icon theme the user picked stays as it is
    }
    // Notify: GTK apps follow too (KDE's GTK settings module watches this key). Not Global:
    // this is kdeglobals itself, and KConfig leaves "global" entries out when it writes it.
    icons.writeEntry("Theme", wanted, KConfig::Notify);
    m_globals->sync();
    // What KIconLoader::emitChange sends: every KDE app reloads its icons. Sent on a connection
    // of its own: the dock's icon loader listens on the main one, and the bus doesn't hand a
    // connection back its own signal.
    QDBusMessage changed = QDBusMessage::createSignal(u"/KIconLoader"_s, u"org.kde.KIconLoader"_s, u"iconChanged"_s);
    changed << 0; // KIconLoader::Desktop
    QDBusConnection::connectToBus(QDBusConnection::SessionBus, u"airly-icon-style"_s).send(changed);
}
