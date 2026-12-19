/*
    SPDX-FileCopyrightText: 2026 Airly OS contributors
    SPDX-License-Identifier: GPL-3.0-or-later
*/

#include "update.h"

#include <KConfigGroup>
#include <KLocalizedString>
#include <KPluginFactory>
#include <KSharedConfig>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

K_PLUGIN_CLASS_WITH_JSON(AirlyUpdate, "kcm_airly_update.json")

namespace
{
const QString s_helper = QStringLiteral("/usr/libexec/airly/software-update");

KConfigGroup settings()
{
    return KConfigGroup(KSharedConfig::openConfig(QStringLiteral("airlyupdaterc")), QStringLiteral("General"));
}
}

AirlyUpdate::AirlyUpdate(QObject *parent, const KPluginMetaData &data)
    : KQuickConfigModule(parent, data)
{
    // Nothing to apply: every button does its work at once.
    setButtons(NoAdditionalButton);
}

AirlyUpdate::~AirlyUpdate()
{
    // A check is only reading; an update or going back is left to finish by itself.
    if (m_process && m_command == QLatin1String("check")) {
        m_process->kill();
    }
}

void AirlyUpdate::load()
{
    if (!m_process && m_state != QLatin1String("restart")) {
        check();
    }
}

QString AirlyUpdate::state() const
{
    return m_state;
}

QVariantMap AirlyUpdate::info() const
{
    return m_info;
}

QString AirlyUpdate::stage() const
{
    return m_stage;
}

QString AirlyUpdate::step() const
{
    return m_step;
}

QString AirlyUpdate::error() const
{
    return m_error;
}

QString AirlyUpdate::detail() const
{
    return m_detail;
}

bool AirlyUpdate::goingBack() const
{
    return m_goingBack;
}

bool AirlyUpdate::autoCheck() const
{
    return settings().readEntry("AutoCheck", true);
}

void AirlyUpdate::setAutoCheck(bool on)
{
    if (on == autoCheck()) {
        return;
    }
    KConfigGroup group = settings();
    group.writeEntry("AutoCheck", on);
    group.sync();
    Q_EMIT changed();
}

void AirlyUpdate::check()
{
    if (m_process) {
        return;
    }
    m_state = QStringLiteral("checking");
    m_error.clear();
    m_detail.clear();
    Q_EMIT changed();
    runHelper(QStringLiteral("check"));
}

void AirlyUpdate::updateNow()
{
    if (m_process) {
        return;
    }
    m_state = QStringLiteral("updating");
    m_stage.clear();
    m_step.clear();
    m_error.clear();
    m_detail.clear();
    m_goingBack = false;
    Q_EMIT changed();
    runHelper(QStringLiteral("update"));
}

void AirlyUpdate::goBack()
{
    if (m_process) {
        return;
    }
    m_state = QStringLiteral("updating");
    m_stage = QStringLiteral("rollback");
    m_step.clear();
    m_error.clear();
    m_detail.clear();
    m_goingBack = true;
    Q_EMIT changed();
    runHelper(QStringLiteral("rollback"));
}

void AirlyUpdate::restartNow()
{
    // Straight to a restart, like a Mac's Restart Now (apps are asked to close first).
    QDBusMessage message = QDBusMessage::createMethodCall(QStringLiteral("org.kde.Shutdown"),
                                                          QStringLiteral("/Shutdown"),
                                                          QStringLiteral("org.kde.Shutdown"),
                                                          QStringLiteral("logoutAndReboot"));
    QDBusConnection::sessionBus().asyncCall(message);
}

void AirlyUpdate::runHelper(const QString &command)
{
    m_command = command;
    m_pending.clear();
    auto *process = new QProcess(this);
    m_process = process;
    process->setProgram(s_helper);
    process->setArguments({command});
    // A check reads one JSON answer at the end; the others report each step as it happens.
    process->setProcessChannelMode(command == QLatin1String("check") ? QProcess::SeparateChannels : QProcess::MergedChannels);
    connect(process, &QProcess::readyReadStandardOutput, this, &AirlyUpdate::readLines);
    connect(process, &QProcess::finished, this, [this, process](int exitCode) {
        readLines();
        if (m_process == process) {
            m_process = nullptr;
        }
        process->deleteLater();
        helperFinished(exitCode);
    });
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart) {
            return;
        }
        if (m_process == process) {
            m_process = nullptr;
        }
        process->deleteLater();
        m_state = QStringLiteral("error");
        m_error = i18n("Software Update couldn't start.");
        Q_EMIT changed();
    });
    process->start();
}

void AirlyUpdate::readLines()
{
    if (!m_process) {
        return;
    }
    m_pending += m_process->readAllStandardOutput();
    if (m_command == QLatin1String("check")) {
        return; // all of it at the end
    }
    bool any = false;
    qsizetype newline;
    while ((newline = m_pending.indexOf('\n')) >= 0) {
        const QString line = QString::fromUtf8(m_pending.left(newline)).trimmed();
        m_pending.remove(0, newline + 1);
        const qsizetype space = line.indexOf(QLatin1Char(' '));
        const QString kind = space > 0 ? line.left(space) : line;
        const QString text = space > 0 ? line.mid(space + 1).trimmed() : QString();
        if (kind == QLatin1String("STAGE")) {
            m_stage = text;
            m_step.clear();
        } else if (kind == QLatin1String("STEP")) {
            m_step = text.left(160);
        } else if (kind == QLatin1String("ERROR")) {
            m_error = text;
        } else if (kind == QLatin1String("DETAIL")) {
            m_detail = text.left(300);
        } else if (kind == QLatin1String("DONE")) {
            m_restartWaiting = text == QLatin1String("restart");
        } else {
            continue;
        }
        any = true;
    }
    if (any) {
        Q_EMIT changed();
    }
}

void AirlyUpdate::helperFinished(int exitCode)
{
    const QString command = m_command;
    m_command.clear();
    if (command == QLatin1String("check")) {
        applyCheck(m_pending);
        return;
    }
    if (exitCode != 0 || !m_error.isEmpty()) {
        m_state = QStringLiteral("error");
        if (m_error.isEmpty()) {
            m_error = command == QLatin1String("rollback") ? i18n("Couldn't go back to the previous version.") : i18n("The update couldn't be installed.");
        }
        Q_EMIT changed();
        return;
    }
    if (m_restartWaiting) {
        m_state = QStringLiteral("restart");
        Q_EMIT changed();
        return;
    }
    // Only apps were updated: nothing to restart; see what is left.
    check();
}

void AirlyUpdate::applyCheck(const QByteArray &json)
{
    const QJsonObject result = QJsonDocument::fromJson(json).object();
    if (result.isEmpty()) {
        m_state = QStringLiteral("error");
        m_error = i18n("Couldn't check for updates.");
        Q_EMIT changed();
        return;
    }
    m_info = result.toVariantMap();
    const bool installed = result.value(QLatin1String("installed")).toBool();
    const bool system = result.value(QLatin1String("available")).isObject();
    const bool apps = !result.value(QLatin1String("apps")).toArray().isEmpty();
    const bool staged = result.value(QLatin1String("staged")).isObject();
    m_error = result.value(QLatin1String("error")).toString();
    if (staged && !m_goingBack) {
        // An update already waits for a restart (installed by the daily check's notification,
        // or before this page was opened).
        m_state = system || apps ? QStringLiteral("available") : QStringLiteral("restart");
    } else if (system || apps) {
        m_state = QStringLiteral("available");
    } else if (!installed) {
        m_state = QStringLiteral("live");
    } else if (!m_error.isEmpty()) {
        m_state = QStringLiteral("error");
    } else {
        m_state = QStringLiteral("current");
    }
    Q_EMIT changed();
}

#include "update.moc"
