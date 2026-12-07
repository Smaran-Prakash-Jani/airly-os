// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#pragma once

#include <QObject>
#include <QtQmlIntegration/qqmlintegration.h>

#include <KConfigWatcher>

/// How bright the desktop picture is along the top of the screen, under the menu bar, from 0
/// (black) to 1 (white); -1 when it can't be told (a slideshow, a plain colour...). Like a Mac's
/// see-through menu bar, which writes in black on a light picture and in white on a dark one.
/// Follows changes of picture and of light or dark mode (pictures with a dark variant).
class WallpaperTone : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(qreal brightness READ brightness NOTIFY brightnessChanged)
    Q_PROPERTY(bool bright READ bright NOTIFY brightnessChanged)
    Q_PROPERTY(QString picture READ picture NOTIFY brightnessChanged)

public:
    explicit WallpaperTone(QObject *parent = nullptr);

    qreal brightness() const;
    bool bright() const;
    QString picture() const;

Q_SIGNALS:
    void brightnessChanged();

private:
    void update();
    QString findPicture() const;

    KConfigWatcher::Ptr m_globalsWatcher;
    qreal m_brightness = -1;
    QString m_picture;
};
