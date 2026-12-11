// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "iconstyle.h"

#include <KConfigGroup>
#include <QDBusConnection>
#include <QDBusMessage>

using namespace Qt::StringLiterals;

namespace
{
// Each look's icon theme, and the tinted theme that stands in for it.
const QList<std::pair<QString, QString>> s_tinted = {
    {u"Airly"_s, u"Airly-Tinted"_s},
    {u"Airly-Dark"_s, u"Airly-Tinted-Dark"_s},
};
}

IconStyle::IconStyle(QObject *parent)
    : QObject(parent)
    , m_globals(KSharedConfig::openConfig(u"kdeglobals"_s))
    , m_watcher(KConfigWatcher::create(m_globals))
{
    connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &group, const QByteArrayList &names) {
        if ((group.name() == "Icons"_L1 && names.contains("Theme")) || (group.name() == "Airly"_L1 && names.contains("IconStyle"))) {
            apply();
        }
    });
    apply();
}

void IconStyle::apply()
{
    m_globals->reparseConfiguration();
    const bool tinted = m_globals->group(u"Airly"_s).readEntry("IconStyle", u"default"_s) == "tinted"_L1;
    KConfigGroup icons = m_globals->group(u"Icons"_s);
    const QString theme = icons.readEntry("Theme", u"Airly"_s);
    QString wanted = theme;
    for (const auto &[plain, tint] : s_tinted) {
        if (theme == plain || theme == tint) {
            wanted = tinted ? tint : plain;
        }
    }
    if (wanted == theme) {
        return; // another icon theme the user picked stays as it is
    }
    // Notify: GTK apps follow too (KDE's GTK settings module watches this key). Not Global:
    // this is kdeglobals itself, and KConfig leaves "global" entries out when it writes it.
    icons.writeEntry("Theme", wanted, KConfig::Notify);
    m_globals->sync();
    // What KIconLoader::emitChange sends: every KDE app reloads its icons.
    QDBusMessage changed = QDBusMessage::createSignal(u"/KIconLoader"_s, u"org.kde.KIconLoader"_s, u"iconChanged"_s);
    changed << 0; // KIconLoader::Desktop
    QDBusConnection::sessionBus().send(changed);
}
