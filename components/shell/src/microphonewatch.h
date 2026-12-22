// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#pragma once

#include <QObject>
#include <QtQmlIntegration/qqmlintegration.h>

namespace PulseAudioQt
{
class SourceOutput;
}

/// Whether an app is listening to a microphone (for the notch's red light). Apps on pause, the
/// sound system's own streams and apps that record what the speakers play don't count.
class MicrophoneWatch : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool inUse READ inUse NOTIFY inUseChanged)

public:
    explicit MicrophoneWatch(QObject *parent = nullptr);

    bool inUse() const;

Q_SIGNALS:
    void inUseChanged();

private:
    void follow(PulseAudioQt::SourceOutput *stream);
    void update();

    bool m_inUse = false;
};
