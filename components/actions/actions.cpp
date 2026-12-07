// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// Quick actions in search, like Spotlight's Actions in macOS Tahoe. Each action has a few words it
// answers to ("timer", "screenshot", "dark", "wifi"...); typing the start of one lists it under
// Actions, and typing "actions" lists them all. Switches say what they'll do ("Turn Dark Mode
// Off"), from the current state.

#include <KConfig>
#include <KConfigGroup>
#include <KLocalizedString>
#include <KPluginFactory>
#include <KRunner/AbstractRunner>
#include <KRunner/QueryMatch>
#include <KRunner/RunnerContext>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusVariant>
#include <QDateTime>
#include <QProcess>

namespace
{
const QString s_lightLook = QStringLiteral("org.vanguard.desktop.light");
const QString s_darkLook = QStringLiteral("org.vanguard.desktop");
const QString s_properties = QStringLiteral("org.freedesktop.DBus.Properties");

QVariant dbusGet(const QDBusConnection &bus, const QString &service, const QString &path, const QString &interface, const QString &name)
{
    QDBusMessage message = QDBusMessage::createMethodCall(service, path, s_properties, QStringLiteral("Get"));
    message << interface << name;
    // A service that isn't running (Bluetooth without an adapter, say) means "not here": don't
    // wait for it to start.
    message.setAutoStartService(false);
    const QDBusMessage reply = bus.call(message, QDBus::Block, 300);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
        return {};
    }
    return reply.arguments().constFirst().value<QDBusVariant>().variant();
}

void dbusSet(const QDBusConnection &bus, const QString &service, const QString &path, const QString &interface, const QString &name, const QVariant &value)
{
    QDBusMessage message = QDBusMessage::createMethodCall(service, path, s_properties, QStringLiteral("Set"));
    message << interface << name << QVariant::fromValue(QDBusVariant(value));
    bus.asyncCall(message);
}

// Runs one of a component's global shortcuts, as if its keys were pressed.
void shortcut(const QString &component, const QString &name)
{
    QDBusMessage message = QDBusMessage::createMethodCall(QStringLiteral("org.kde.kglobalaccel"),
                                                          QStringLiteral("/component/") + component,
                                                          QStringLiteral("org.kde.kglobalaccel.Component"),
                                                          QStringLiteral("invokeShortcut"));
    message << name;
    QDBusConnection::sessionBus().asyncCall(message);
}

void start(const QString &program, const QStringList &arguments = {})
{
    QProcess::startDetached(program, arguments);
}

struct Action {
    QString id;
    QString title;
    QString subtitle;
    QString icon;
    QStringList words;
};
}

class VanguardActions : public KRunner::AbstractRunner
{
    Q_OBJECT

public:
    VanguardActions(QObject *parent, const KPluginMetaData &metaData)
        : KRunner::AbstractRunner(parent, metaData)
    {
        addSyntax(QStringLiteral("timer"), i18nc("@info", "Finds quick actions, such as Start a Timer, Take a Screenshot or Turn Dark Mode On"));
        addSyntax(QStringLiteral("actions"), i18nc("@info", "Lists every quick action"));
        setMinLetterCount(2);
    }

    void match(KRunner::RunnerContext &context) override
    {
        const QString query = context.query().trimmed().toLower();
        const bool all = QStringLiteral("actions").startsWith(query) && query.size() >= 3;

        const QList<Action> list = actions();
        for (const Action &action : list) {
            bool exact = false;
            bool found = all;
            for (const QString &word : action.words) {
                if (word == query) {
                    exact = true;
                    found = true;
                } else if (word.startsWith(query)) {
                    found = true;
                }
            }
            if (!found && query.size() >= 3 && action.title.toLower().contains(query)) {
                found = true;
            }
            if (!found) {
                continue;
            }
            KRunner::QueryMatch match(this);
            match.setId(action.id);
            match.setData(action.id);
            match.setText(action.title);
            match.setSubtext(action.subtitle);
            match.setIconName(action.icon);
            match.setMatchCategory(i18nc("@title search results", "Actions"));
            match.setCategoryRelevance(exact ? KRunner::QueryMatch::CategoryRelevance::Highest : KRunner::QueryMatch::CategoryRelevance::Moderate);
            match.setRelevance(exact ? 1.0 : 0.7);
            context.addMatch(match);
        }
    }

    void run(const KRunner::RunnerContext &, const KRunner::QueryMatch &match) override
    {
        const QString id = match.data().toString();
        if (id == QLatin1String("timer")) {
            start(QStringLiteral("kclock"), {QStringLiteral("--page"), QStringLiteral("Timers")});
        } else if (id == QLatin1String("stopwatch")) {
            start(QStringLiteral("kclock"), {QStringLiteral("--page"), QStringLiteral("Stopwatch")});
        } else if (id == QLatin1String("alarm")) {
            start(QStringLiteral("kclock"), {QStringLiteral("--page"), QStringLiteral("Alarms")});
        } else if (id == QLatin1String("screenshot")) {
            start(QStringLiteral("spectacle"));
        } else if (id == QLatin1String("screenshot-area")) {
            start(QStringLiteral("spectacle"), {QStringLiteral("--region")});
        } else if (id == QLatin1String("screenshot-window")) {
            start(QStringLiteral("spectacle"), {QStringLiteral("--activewindow")});
        } else if (id == QLatin1String("record")) {
            start(QStringLiteral("spectacle"), {QStringLiteral("--record"), QStringLiteral("region")});
        } else if (id == QLatin1String("darkmode")) {
            const bool dark = isDark();
            KConfig globals(QStringLiteral("kdeglobals"));
            KConfigGroup kde = globals.group(QStringLiteral("KDE"));
            kde.writeEntry("AutomaticLookAndFeel", false, KConfig::Notify);
            globals.sync();
            start(QStringLiteral("plasma-apply-lookandfeel"), {QStringLiteral("--apply"), dark ? s_lightLook : s_darkLook});
        } else if (id == QLatin1String("wifi")) {
            const bool on = dbusGet(QDBusConnection::systemBus(), QStringLiteral("org.freedesktop.NetworkManager"),
                                     QStringLiteral("/org/freedesktop/NetworkManager"), QStringLiteral("org.freedesktop.NetworkManager"),
                                     QStringLiteral("WirelessEnabled"))
                                .toBool();
            dbusSet(QDBusConnection::systemBus(), QStringLiteral("org.freedesktop.NetworkManager"), QStringLiteral("/org/freedesktop/NetworkManager"),
                        QStringLiteral("org.freedesktop.NetworkManager"), QStringLiteral("WirelessEnabled"), !on);
        } else if (id == QLatin1String("bluetooth")) {
            const bool on = dbusGet(QDBusConnection::systemBus(), QStringLiteral("org.bluez"), QStringLiteral("/org/bluez/hci0"),
                                     QStringLiteral("org.bluez.Adapter1"), QStringLiteral("Powered"))
                                .toBool();
            dbusSet(QDBusConnection::systemBus(), QStringLiteral("org.bluez"), QStringLiteral("/org/bluez/hci0"), QStringLiteral("org.bluez.Adapter1"),
                        QStringLiteral("Powered"), !on);
        } else if (id == QLatin1String("focus")) {
            shortcut(QStringLiteral("plasmashell"), QStringLiteral("toggle do not disturb"));
        } else if (id == QLatin1String("nightshift")) {
            shortcut(QStringLiteral("kwin"), QStringLiteral("Toggle Night Color"));
        } else if (id == QLatin1String("missioncontrol")) {
            shortcut(QStringLiteral("kwin"), QStringLiteral("Overview"));
        } else if (id == QLatin1String("desktop")) {
            shortcut(QStringLiteral("kwin"), QStringLiteral("Show Desktop"));
        } else if (id == QLatin1String("launchpad")) {
            QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(QStringLiteral("org.vanguard.Dock"), QStringLiteral("/Dock"),
                                                                                   QStringLiteral("org.vanguard.Dock"), QStringLiteral("toggleLaunchpad")));
        } else if (id == QLatin1String("trash")) {
            start(QStringLiteral("ktrash6"), {QStringLiteral("--empty")});
        }
    }

private:
    static bool isDark()
    {
        KConfig globals(QStringLiteral("kdeglobals"));
        return globals.group(QStringLiteral("KDE")).readEntry("LookAndFeelPackage", s_darkLook) != s_lightLook;
    }

    // Do Not Disturb is on until the time Plasma keeps in its notification settings.
    static bool isFocused()
    {
        KConfig notifications(QStringLiteral("plasmanotifyrc"), KConfig::SimpleConfig);
        const QDateTime until = notifications.group(QStringLiteral("DoNotDisturb")).readEntry("Until", QDateTime());
        return until.isValid() && until > QDateTime::currentDateTime();
    }

    QList<Action> actions() const
    {
        QList<Action> list{
            {QStringLiteral("timer"), i18nc("@action", "Start a Timer"), i18nc("@info", "Clock"), QStringLiteral("org.kde.kclock"),
             {QStringLiteral("timer"), QStringLiteral("countdown"), QStringLiteral("clock")}},
            {QStringLiteral("stopwatch"), i18nc("@action", "Start the Stopwatch"), i18nc("@info", "Clock"), QStringLiteral("org.kde.kclock"),
             {QStringLiteral("stopwatch"), QStringLiteral("clock")}},
            {QStringLiteral("alarm"), i18nc("@action", "Set an Alarm"), i18nc("@info", "Clock"), QStringLiteral("org.kde.kclock"),
             {QStringLiteral("alarm"), QStringLiteral("wake"), QStringLiteral("clock")}},
            {QStringLiteral("screenshot"), i18nc("@action", "Take a Screenshot"), i18nc("@info", "Screenshot"), QStringLiteral("org.kde.spectacle"),
             {QStringLiteral("screenshot"), QStringLiteral("capture"), QStringLiteral("screen")}},
            {QStringLiteral("screenshot-area"), i18nc("@action", "Take a Screenshot of an Area"), i18nc("@info", "Screenshot"),
             QStringLiteral("org.kde.spectacle"), {QStringLiteral("screenshot"), QStringLiteral("area"), QStringLiteral("region")}},
            {QStringLiteral("screenshot-window"), i18nc("@action", "Take a Screenshot of the Window"), i18nc("@info", "Screenshot"),
             QStringLiteral("org.kde.spectacle"), {QStringLiteral("screenshot"), QStringLiteral("window")}},
            {QStringLiteral("record"), i18nc("@action", "Record the Screen"), i18nc("@info", "Screenshot"), QStringLiteral("media-record"),
             {QStringLiteral("record"), QStringLiteral("recording"), QStringLiteral("video"), QStringLiteral("screen")}},
            {QStringLiteral("darkmode"), isDark() ? i18nc("@action", "Turn Dark Mode Off") : i18nc("@action", "Turn Dark Mode On"),
             i18nc("@info", "Appearance"), QStringLiteral("vanguard-dark-mode-symbolic"),
             {QStringLiteral("dark"), QStringLiteral("light"), QStringLiteral("mode"), QStringLiteral("appearance"), QStringLiteral("theme")}},
            {QStringLiteral("focus"), isFocused() ? i18nc("@action", "Turn Do Not Disturb Off") : i18nc("@action", "Turn Do Not Disturb On"),
             i18nc("@info", "Focus"), QStringLiteral("weather-clear-night-symbolic"),
             {QStringLiteral("focus"), QStringLiteral("disturb"), QStringLiteral("dnd"), QStringLiteral("notifications"), QStringLiteral("quiet")}},
            {QStringLiteral("missioncontrol"), i18nc("@action", "Mission Control"), i18nc("@info", "Show all windows"), QStringLiteral("view-grid-symbolic"),
             {QStringLiteral("mission"), QStringLiteral("overview"), QStringLiteral("windows")}},
            {QStringLiteral("desktop"), i18nc("@action", "Show the Desktop"), i18nc("@info", "Move windows aside"), QStringLiteral("user-desktop"),
             {QStringLiteral("desktop")}},
            {QStringLiteral("launchpad"), i18nc("@action", "Open Launchpad"), i18nc("@info", "All apps"), QStringLiteral("view-app-grid-symbolic"),
             {QStringLiteral("launchpad"), QStringLiteral("apps")}},
            {QStringLiteral("trash"), i18nc("@action", "Empty the Trash"), i18nc("@info", "Files"), QStringLiteral("user-trash-full"),
             {QStringLiteral("trash"), QStringLiteral("empty"), QStringLiteral("bin")}},
        };

        // Switches for what this computer has.
        const QVariant nightLight = dbusGet(QDBusConnection::sessionBus(), QStringLiteral("org.kde.KWin"), QStringLiteral("/org/kde/KWin/NightLight"),
                                             QStringLiteral("org.kde.KWin.NightLight"), QStringLiteral("enabled"));
        if (nightLight.toBool()) {
            const bool inhibited = dbusGet(QDBusConnection::sessionBus(), QStringLiteral("org.kde.KWin"), QStringLiteral("/org/kde/KWin/NightLight"),
                                            QStringLiteral("org.kde.KWin.NightLight"), QStringLiteral("inhibited"))
                                       .toBool();
            list.append({QStringLiteral("nightshift"), inhibited ? i18nc("@action", "Turn Night Shift On") : i18nc("@action", "Turn Night Shift Off"),
                         i18nc("@info", "Display"), QStringLiteral("redshift-status-on"),
                         {QStringLiteral("night"), QStringLiteral("shift"), QStringLiteral("warm"), QStringLiteral("display")}});
        }
        const QVariant wifi = dbusGet(QDBusConnection::systemBus(), QStringLiteral("org.freedesktop.NetworkManager"), QStringLiteral("/org/freedesktop/NetworkManager"),
                                       QStringLiteral("org.freedesktop.NetworkManager"), QStringLiteral("WirelessHardwareEnabled"));
        if (wifi.toBool()) {
            const bool on = dbusGet(QDBusConnection::systemBus(), QStringLiteral("org.freedesktop.NetworkManager"), QStringLiteral("/org/freedesktop/NetworkManager"),
                                     QStringLiteral("org.freedesktop.NetworkManager"), QStringLiteral("WirelessEnabled"))
                                .toBool();
            list.append({QStringLiteral("wifi"), on ? i18nc("@action", "Turn Wi-Fi Off") : i18nc("@action", "Turn Wi-Fi On"), i18nc("@info", "Network"),
                         QStringLiteral("network-wireless-symbolic"), {QStringLiteral("wifi"), QStringLiteral("wi-fi"), QStringLiteral("wireless"), QStringLiteral("network")}});
        }
        const QVariant bluetooth = dbusGet(QDBusConnection::systemBus(), QStringLiteral("org.bluez"), QStringLiteral("/org/bluez/hci0"),
                                            QStringLiteral("org.bluez.Adapter1"), QStringLiteral("Powered"));
        if (bluetooth.isValid()) {
            list.append({QStringLiteral("bluetooth"), bluetooth.toBool() ? i18nc("@action", "Turn Bluetooth Off") : i18nc("@action", "Turn Bluetooth On"),
                         i18nc("@info", "Bluetooth"), QStringLiteral("bluetooth-symbolic"), {QStringLiteral("bluetooth")}});
        }
        return list;
    }
};

K_PLUGIN_CLASS_WITH_JSON(VanguardActions, "actions.json")

#include "actions.moc"
