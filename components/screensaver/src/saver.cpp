// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#include "saver.h"

#include <KConfigGroup>
#include <KIdleTime>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QTimer>

#include <algorithm>

using namespace Qt::StringLiterals;

namespace
{
// Input in the first moments after the snow appears does not end it: the click on "Preview"
// and a hand still settling on the mouse.
constexpr int GraceMs = 900;
// Length of the fade out (SnowWindow.qml fades for slightly less).
constexpr int FadeOutMs = 420;
}

Saver::Saver(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"vanguardscreensaverrc"_s))
    , m_watcher(KConfigWatcher::create(m_config))
{
    connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this] {
        m_config->reparseConfiguration();
        readConfig();
    });
    connect(KIdleTime::instance(), &KIdleTime::timeoutReached, this, [this](int identifier, int) {
        if (identifier == m_timeout) {
            start();
        }
    });
    connect(KIdleTime::instance(), &KIdleTime::resumingFromIdle, this, &Saver::dismiss);
    // The lock screen covers everything: stop drawing underneath it.
    QDBusConnection::sessionBus().connect(u"org.freedesktop.ScreenSaver"_s, u"/ScreenSaver"_s, u"org.freedesktop.ScreenSaver"_s,
                                          u"ActiveChanged"_s, this, SLOT(lockChanged(bool)));
    readConfig();
}

void Saver::readConfig()
{
    if (m_timeout >= 0) {
        KIdleTime::instance()->removeIdleTimeout(m_timeout);
        m_timeout = -1;
    }
    const KConfigGroup general(m_config, u"General"_s);
    if (!general.readEntry("Enabled", true)) {
        return;
    }
    const int minutes = std::clamp(general.readEntry("IdleMinutes", 3), 1, 180);
    m_timeout = KIdleTime::instance()->addIdleTimeout(minutes * 60 * 1000);
}

bool Saver::screenLocked() const
{
    const QDBusMessage call = QDBusMessage::createMethodCall(u"org.freedesktop.ScreenSaver"_s, u"/ScreenSaver"_s,
                                                             u"org.freedesktop.ScreenSaver"_s, u"GetActive"_s);
    const QDBusReply<bool> reply = QDBusConnection::sessionBus().call(call, QDBus::Block, 500);
    return reply.isValid() && reply.value();
}

void Saver::start()
{
    if (m_active && !m_closing) {
        return;
    }
    if (screenLocked()) {
        return;
    }
    m_shown.start();
    if (m_closing) {
        m_closing = false;
        Q_EMIT closingChanged();
    }
    if (!m_active) {
        m_active = true;
        Q_EMIT activeChanged();
    }
    watchForInput();
}

void Saver::watchForInput()
{
    // KIdleTime reports the next input anywhere, also on the other screens. (The windows catch
    // input on themselves too.)
    KIdleTime::instance()->catchNextResumeEvent();
}

void Saver::dismiss()
{
    if (!m_active || m_closing) {
        return;
    }
    if (m_shown.isValid() && m_shown.elapsed() < GraceMs) {
        // Too soon: listen again once the grace time is over.
        QTimer::singleShot(int(GraceMs - m_shown.elapsed() + 10), this, [this] {
            if (m_active && !m_closing) {
                watchForInput();
            }
        });
        return;
    }
    m_closing = true;
    Q_EMIT closingChanged();
    QTimer::singleShot(FadeOutMs, this, [this] {
        if (m_closing) {
            close();
        }
    });
}

void Saver::close()
{
    m_closing = false;
    m_active = false;
    Q_EMIT closingChanged();
    Q_EMIT activeChanged();
}

void Saver::lockChanged(bool locked)
{
    if (locked && m_active) {
        close();
    }
}
