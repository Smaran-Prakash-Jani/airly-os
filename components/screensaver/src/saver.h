// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#pragma once

#include <KConfigWatcher>
#include <KSharedConfig>
#include <QElapsedTimer>
#include <QObject>
#include <QQmlEngine>
#include <QVariantList>

// When the screen saver shows. It starts after the idle time from airlyscreensaverrc (KIdleTime,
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
    // What shows: "snow" (pixel snow), "shuffle" (every scene in turn) or one scene's id.
    Q_PROPERTY(QString scene READ scene NOTIFY sceneChanged)
    // The scenes (videos) installed: maps with id, name and the video's and still's URLs.
    Q_PROPERTY(QVariantList scenes READ scenes CONSTANT)

public:
    explicit Saver(QObject *parent = nullptr);

    bool active() const { return m_active; }
    bool closing() const { return m_closing; }
    QString scene() const { return m_scene; }
    QVariantList scenes() const { return m_scenes; }

    // Show the screen saver now (idle, or a preview from System Settings).
    Q_INVOKABLE void start();
    // Any input: fade out, then close.
    Q_INVOKABLE void dismiss();

Q_SIGNALS:
    void activeChanged();
    void closingChanged();
    void sceneChanged();

private Q_SLOTS:
    void lockChanged(bool locked);

private:
    void readConfig();
    void close();
    void watchForInput();
    bool screenLocked() const;
    /// An app asks for the screen to stay on (a video, a call, a presentation).
    bool screenKeptOn() const;

    KSharedConfig::Ptr m_config;
    KConfigWatcher::Ptr m_watcher;
    int m_timeout = -1;
    bool m_active = false;
    bool m_closing = false;
    QElapsedTimer m_shown;
    QString m_scene;
    QVariantList m_scenes;
};
