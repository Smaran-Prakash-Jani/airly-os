// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#pragma once

#include <KConfigWatcher>
#include <KSharedConfig>
#include <QElapsedTimer>
#include <QObject>
#include <QQmlEngine>

// When the screen saver shows. It starts after the idle time from vanguardscreensaverrc (KIdleTime,
// which waits while an app keeps the screen awake) and ends at the next input; QML draws it.
class Saver : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    // Windows exist on every screen.
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
    // Fading out, just before the windows go.
    Q_PROPERTY(bool closing READ closing NOTIFY closingChanged)

public:
    explicit Saver(QObject *parent = nullptr);

    bool active() const { return m_active; }
    bool closing() const { return m_closing; }

    // Show the screen saver now (idle, or a preview from System Settings).
    Q_INVOKABLE void start();
    // Any input: fade out, then close.
    Q_INVOKABLE void dismiss();

Q_SIGNALS:
    void activeChanged();
    void closingChanged();

private Q_SLOTS:
    void lockChanged(bool locked);

private:
    void readConfig();
    void close();
    void watchForInput();
    bool screenLocked() const;

    KSharedConfig::Ptr m_config;
    KConfigWatcher::Ptr m_watcher;
    int m_timeout = -1;
    bool m_active = false;
    bool m_closing = false;
    QElapsedTimer m_shown;
};
