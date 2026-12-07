/*
    SPDX-FileCopyrightText: 2026 Vanguard OS contributors
    SPDX-License-Identifier: GPL-3.0-or-later
*/

#include "gestures.h"

#include <KConfigGroup>
#include <KPluginFactory>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QHash>

K_PLUGIN_CLASS_WITH_JSON(VanguardGestures, "kcm_vanguard_gestures.json")

namespace
{
const QString s_script = QStringLiteral("vanguard-gestures");
const QString s_group = QStringLiteral("Script-vanguard-gestures");

// The same defaults as KWin script vanguard-gestures; change both together.
const QHash<QString, QString> &gestureDefaults()
{
    static const QHash<QString, QString> table = {
        {QStringLiteral("Swipe3Up"), QStringLiteral("overview")},
        {QStringLiteral("Swipe3Down"), QStringLiteral("appexpose")},
        {QStringLiteral("Swipe3Left"), QStringLiteral("next-space")},
        {QStringLiteral("Swipe3Right"), QStringLiteral("previous-space")},
        {QStringLiteral("Swipe5Up"), QStringLiteral("search")},
        {QStringLiteral("Swipe5Down"), QStringLiteral("showdesktop")},
        {QStringLiteral("Swipe5Left"), QStringLiteral("none")},
        {QStringLiteral("Swipe5Right"), QStringLiteral("none")},
        {QStringLiteral("Pinch3In"), QStringLiteral("none")},
        {QStringLiteral("Pinch3Out"), QStringLiteral("none")},
        {QStringLiteral("Pinch4In"), QStringLiteral("launchpad")},
        {QStringLiteral("Pinch4Out"), QStringLiteral("showdesktop")},
        {QStringLiteral("Pinch5In"), QStringLiteral("launchpad")},
        {QStringLiteral("Pinch5Out"), QStringLiteral("showdesktop")},
    };
    return table;
}
}

VanguardGestures::VanguardGestures(QObject *parent, const KPluginMetaData &data)
    : KQuickConfigModule(parent, data)
    , m_kwin(KSharedConfig::openConfig(QStringLiteral("kwinrc")))
{
    // Like the rest of Vanguard: changes apply as soon as they are made.
    setButtons(NoAdditionalButton);
}

void VanguardGestures::load()
{
    m_kwin->reparseConfiguration();
    ++m_revision;
    Q_EMIT choicesChanged();
}

int VanguardGestures::revision() const
{
    return m_revision;
}

bool VanguardGestures::atDefaults() const
{
    const KConfigGroup group = m_kwin->group(s_group);
    for (auto it = gestureDefaults().cbegin(); it != gestureDefaults().cend(); ++it) {
        if (group.readEntry(it.key(), it.value()) != it.value()) {
            return false;
        }
    }
    return true;
}

QString VanguardGestures::choice(const QString &key) const
{
    return m_kwin->group(s_group).readEntry(key, gestureDefaults().value(key, QStringLiteral("none")));
}

void VanguardGestures::setChoice(const QString &key, const QString &action)
{
    if (!gestureDefaults().contains(key) || action.isEmpty() || choice(key) == action) {
        return;
    }
    KConfigGroup group = m_kwin->group(s_group);
    if (action == gestureDefaults().value(key)) {
        group.deleteEntry(key);
    } else {
        group.writeEntry(key, action);
    }
    apply();
}

void VanguardGestures::restoreDefaults()
{
    m_kwin->deleteGroup(s_group);
    apply();
}

void VanguardGestures::apply()
{
    m_kwin->sync();
    ++m_revision;
    Q_EMIT choicesChanged();

    // KWin reads kwinrc again, then the script, which reads its settings when it starts, is
    // stopped and started again, as System Settings' own KWin Scripts page does.
    QDBusConnection bus = QDBusConnection::sessionBus();
    bus.call(QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"), QStringLiteral("org.kde.KWin"),
                                            QStringLiteral("reconfigure")));
    QDBusMessage unload = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/Scripting"),
                                                         QStringLiteral("org.kde.kwin.Scripting"), QStringLiteral("unloadScript"));
    unload << s_script;
    bus.call(unload);
    bus.call(QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/Scripting"), QStringLiteral("org.kde.kwin.Scripting"),
                                            QStringLiteral("start")));
}

#include "gestures.moc"
