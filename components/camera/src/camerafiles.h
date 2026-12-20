// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#pragma once

#include <QFileSystemWatcher>
#include <QImage>
#include <QObject>
#include <QQmlEngine>
#include <QUrl>

// Where Camera keeps what it takes: photos in Pictures/Camera, videos in Videos/Camera, named by
// the time they were taken ("Photo 2026-12-20 at 07.12.03.jpg"), and the newest of them for the
// strip along the bottom.
class Files : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    /// Photos and videos, newest first (up to 40).
    Q_PROPERTY(QList<QUrl> recent READ recent NOTIFY recentChanged)
    /// The desktop's camera shutter sound, if its sound theme has one.
    Q_PROPERTY(QUrl shutterSound READ shutterSound CONSTANT)
    Q_PROPERTY(QUrl photosFolder READ photosFolder CONSTANT)

public:
    explicit Files(QObject *parent = nullptr);

    QList<QUrl> recent() const { return m_recent; }
    QUrl shutterSound() const;
    QUrl photosFolder() const;

    /// Saves a photo (a grabbed picture) as a JPEG of high quality; its path, or "" on failure.
    Q_INVOKABLE QString savePhoto(const QImage &image);
    /// Where a new video goes, with this extension ("mp4", "webm").
    Q_INVOKABLE QUrl newVideo(const QString &extension);
    /// A video has been written.
    Q_INVOKABLE void videoSaved();
    Q_INVOKABLE bool isVideo(const QUrl &url) const;
    Q_INVOKABLE void moveToTrash(const QUrl &url);
    Q_INVOKABLE void showInFolder(const QUrl &url);

Q_SIGNALS:
    void recentChanged();

private:
    void refresh();
    QString folder(bool video) const;
    QString stamp() const;

    QList<QUrl> m_recent;
    QFileSystemWatcher m_watcher;
};
