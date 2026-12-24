// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "saver.h"

#include <KConfigGroup>
#include <KIdleTime>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

#include <algorithm>

using namespace Qt::StringLiterals;

namespace
{
// Input in the first moments after the snow appears does not end it: the click on "Preview"
// and a hand still settling on the mouse.
constexpr int GraceMs = 900;
// Length of the fade out (SnowWindow.qml fades for slightly less).
constexpr int FadeOutMs = 420;

// The scenes listed in screensaver/scenes.json (in /usr/share/airly), whose video is there too.
QVariantList readScenes()
{
    QVariantList scenes;
    const QString list = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"airly/screensaver/scenes.json"_s);
    QFile file(list);
    if (list.isEmpty() || !file.open(QIODevice::ReadOnly)) {
        return scenes;
    }
    const QString folder = list.section(u'/', 0, -2) + u'/';
    const QJsonArray entries = QJsonDocument::fromJson(file.readAll()).array();
    for (const QJsonValue &value : entries) {
        const QJsonObject entry = value.toObject();
        const QString video = folder + entry.value(u"video"_s).toString();
        if (entry.value(u"id"_s).toString().isEmpty() || !QFile::exists(video)) {
            continue;
        }
        scenes.append(QVariantMap{
            {u"id"_s, entry.value(u"id"_s).toString()},
            {u"name"_s, entry.value(u"name"_s).toString()},
            {u"video"_s, QUrl::fromLocalFile(video)},
            {u"still"_s, QUrl::fromLocalFile(folder + entry.value(u"still"_s).toString())},
        });
    }
    return scenes;
}
}

Saver::Saver(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"airlyscreensaverrc"_s))
    , m_watcher(KConfigWatcher::create(m_config))
{
    m_scenes = readScenes();
    connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this] {
        m_config->reparseConfiguration();
        readConfig();
    });
    connect(KIdleTime::instance(), &KIdleTime::timeoutReached, this, [this](int identifier, int) {
        // Not while something asks for the screen to stay as it is: a video, a call, Keep Awake.
        if (identifier == m_timeout && !screenKeptOn()) {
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
    QString scene = general.readEntry("Scene", u"shuffle"_s);
    const bool known = std::any_of(m_scenes.cbegin(), m_scenes.cend(), [&scene](const QVariant &entry) {
        return entry.toMap().value(u"id"_s).toString() == scene;
    });
    if (m_scenes.isEmpty() || (!known && scene != u"shuffle"_s)) {
        scene = u"snow"_s; // no videos installed, or one that has gone
    }
    if (scene != m_scene) {
        m_scene = scene;
        Q_EMIT sceneChanged();
    }
    if (!general.readEntry("Enabled", true)) {
        return;
    }
    const int minutes = std::clamp(general.readEntry("IdleMinutes", 3), 1, 180);
    m_timeout = KIdleTime::instance()->addIdleTimeout(minutes * 60 * 1000);
}

bool Saver::screenKeptOn() const
{
    constexpr uint ChangeScreenSettings = 4; // PowerDevil::PolicyAgent::RequiredPolicy
    QDBusMessage call = QDBusMessage::createMethodCall(u"org.kde.Solid.PowerManagement.PolicyAgent"_s,
                                                       u"/org/kde/Solid/PowerManagement/PolicyAgent"_s,
                                                       u"org.kde.Solid.PowerManagement.PolicyAgent"_s, u"HasInhibition"_s);
    call << ChangeScreenSettings;
    const QDBusReply<bool> reply = QDBusConnection::sessionBus().call(call, QDBus::Block, 500);
    return reply.isValid() && reply.value();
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
