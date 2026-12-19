/*
    The Airly OS Software Update page: is there a new Airly OS or new versions of apps, install
    them with one button, restart to finish, or go back to the version before. The work is done
    by /usr/libexec/airly/software-update; this page runs it and shows where it is.

    SPDX-FileCopyrightText: 2026 Airly OS contributors
    SPDX-License-Identifier: GPL-3.0-or-later
*/

#pragma once

#include <KQuickConfigModule>

#include <QPointer>
#include <QProcess>
#include <QVariantMap>

class AirlyUpdate : public KQuickConfigModule
{
    Q_OBJECT

    /// "checking", "current", "available", "updating", "restart", "error" or "live" (running from
    /// the USB stick, where there is nothing to update).
    Q_PROPERTY(QString state READ state NOTIFY changed)
    /// What the last check found (see software-update check): os, staged, rollback, available, apps.
    Q_PROPERTY(QVariantMap info READ info NOTIFY changed)
    /// While updating: "system", "apps" or "rollback", and the latest line of progress.
    Q_PROPERTY(QString stage READ stage NOTIFY changed)
    Q_PROPERTY(QString step READ step NOTIFY changed)
    /// What went wrong, in a sentence, and the last line the tools printed.
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(QString detail READ detail NOTIFY changed)
    /// Restarting will go back to the previous version (not on to a new one).
    Q_PROPERTY(bool goingBack READ goingBack NOTIFY changed)
    /// Look for updates once a day and say when there are some.
    Q_PROPERTY(bool autoCheck READ autoCheck WRITE setAutoCheck NOTIFY changed)

public:
    AirlyUpdate(QObject *parent, const KPluginMetaData &data);
    ~AirlyUpdate() override;

    QString state() const;
    QVariantMap info() const;
    QString stage() const;
    QString step() const;
    QString error() const;
    QString detail() const;
    bool goingBack() const;
    bool autoCheck() const;
    void setAutoCheck(bool on);

    Q_INVOKABLE void check();
    Q_INVOKABLE void updateNow();
    Q_INVOKABLE void goBack();
    Q_INVOKABLE void restartNow();

    void load() override;

Q_SIGNALS:
    void changed();

private:
    void runHelper(const QString &command);
    void readLines();
    void helperFinished(int exitCode);
    void applyCheck(const QByteArray &json);

    QPointer<QProcess> m_process;
    QString m_command;
    QByteArray m_pending;
    QString m_state = QStringLiteral("checking");
    QVariantMap m_info;
    QString m_stage;
    QString m_step;
    QString m_error;
    QString m_detail;
    bool m_goingBack = false;
    bool m_restartWaiting = false;
};
