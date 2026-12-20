// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "camerafiles.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>

#include <algorithm>

using namespace Qt::StringLiterals;

Files::Files(QObject *parent)
    : QObject(parent)
{
    for (const bool video : {false, true}) {
        QDir().mkpath(folder(video));
        m_watcher.addPath(folder(video));
    }
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &Files::refresh);
    refresh();
}

QString Files::folder(bool video) const
{
    const auto location = video ? QStandardPaths::MoviesLocation : QStandardPaths::PicturesLocation;
    return QStandardPaths::writableLocation(location) + u"/Camera"_s;
}

QUrl Files::photosFolder() const
{
    return QUrl::fromLocalFile(folder(false));
}

QString Files::stamp() const
{
    return QDateTime::currentDateTime().toString(u"yyyy-MM-dd 'at' HH.mm.ss"_s);
}

QString Files::savePhoto(const QImage &image)
{
    if (image.isNull()) {
        return {};
    }
    QString path = folder(false) + u"/Photo "_s + stamp() + u".jpg"_s;
    // Several in one second (4-Up): a number after the time.
    for (int n = 2; QFile::exists(path); ++n) {
        path = folder(false) + u"/Photo "_s + stamp() + u" ("_s + QString::number(n) + u").jpg"_s;
    }
    if (!image.convertToFormat(QImage::Format_RGB888).save(path, "JPG", 92)) {
        return {};
    }
    refresh();
    return path;
}

QUrl Files::newVideo(const QString &extension)
{
    QDir().mkpath(folder(true));
    return QUrl::fromLocalFile(folder(true) + u"/Video "_s + stamp() + u'.' + extension);
}

void Files::videoSaved()
{
    refresh();
}

bool Files::isVideo(const QUrl &url) const
{
    return url.toLocalFile().startsWith(folder(true) + u'/');
}

void Files::moveToTrash(const QUrl &url)
{
    QFile::moveToTrash(url.toLocalFile());
    refresh();
}

void Files::showInFolder(const QUrl &url)
{
    // The file manager opens the folder with this file selected.
    QDBusMessage call = QDBusMessage::createMethodCall(u"org.freedesktop.FileManager1"_s, u"/org/freedesktop/FileManager1"_s,
                                                       u"org.freedesktop.FileManager1"_s, u"ShowItems"_s);
    call << QStringList{url.toString()} << QString();
    QDBusConnection::sessionBus().call(call, QDBus::NoBlock);
}

QUrl Files::shutterSound() const
{
    for (const auto &theme : {u"ocean"_s, u"freedesktop"_s}) {
        for (const auto &name : {u"camera-shutter.oga"_s, u"screen-capture.oga"_s}) {
            const QString path = QStandardPaths::locate(QStandardPaths::GenericDataLocation, u"sounds/"_s + theme + u"/stereo/"_s + name);
            if (!path.isEmpty()) {
                return QUrl::fromLocalFile(path);
            }
        }
    }
    return {};
}

void Files::refresh()
{
    QFileInfoList found;
    for (const bool video : {false, true}) {
        const QStringList filters = video ? QStringList{u"*.mp4"_s, u"*.webm"_s, u"*.mkv"_s} : QStringList{u"*.jpg"_s, u"*.jpeg"_s, u"*.png"_s};
        found += QDir(folder(video)).entryInfoList(filters, QDir::Files);
    }
    std::sort(found.begin(), found.end(), [](const QFileInfo &a, const QFileInfo &b) {
        return a.lastModified() > b.lastModified();
    });
    QList<QUrl> recent;
    for (const QFileInfo &info : std::as_const(found)) {
        if (info.size() == 0) {
            continue; // a video still being written
        }
        recent.append(QUrl::fromLocalFile(info.absoluteFilePath()));
        if (recent.size() >= 40) {
            break;
        }
    }
    if (recent != m_recent) {
        m_recent = recent;
        Q_EMIT recentChanged();
    }
}
