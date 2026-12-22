// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#pragma once

#include <QObject>
#include <QTimer>
#include <QtQmlIntegration/qqmlintegration.h>

/// Whether an app has a camera open (for the notch's red light). The kernel says when a camera
/// is opened or closed (inotify), so nothing runs in between; then this user's programs are
/// looked through once for one that holds it.
class CameraWatch : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool inUse READ inUse NOTIFY inUseChanged)

public:
    explicit CameraWatch(QObject *parent = nullptr);
    ~CameraWatch() override;

    bool inUse() const;

Q_SIGNALS:
    void inUseChanged();

private:
    void readEvents();
    void watchCameras();
    void look();

    int m_inotify = -1;
    bool m_inUse = false;
    QTimer m_settle;
};
