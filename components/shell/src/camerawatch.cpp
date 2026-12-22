// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "camerawatch.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QSocketNotifier>

#include <chrono>
#include <sys/inotify.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

CameraWatch::CameraWatch(QObject *parent)
    : QObject(parent)
{
    // Browsers open every camera for a moment just to list them: only one held longer counts.
    m_settle.setSingleShot(true);
    m_settle.setInterval(std::chrono::milliseconds(600));
    connect(&m_settle, &QTimer::timeout, this, &CameraWatch::look);

    m_inotify = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
    if (m_inotify < 0) {
        return;
    }
    auto *notifier = new QSocketNotifier(m_inotify, QSocketNotifier::Read, this);
    connect(notifier, &QSocketNotifier::activated, this, &CameraWatch::readEvents);
    // Cameras plugged in later; the user may only be let in a moment after (IN_ATTRIB).
    inotify_add_watch(m_inotify, "/dev", IN_CREATE | IN_ATTRIB);
    watchCameras();
    m_settle.start();
}

CameraWatch::~CameraWatch()
{
    if (m_inotify >= 0) {
        close(m_inotify);
    }
}

bool CameraWatch::inUse() const
{
    return m_inUse;
}

void CameraWatch::watchCameras()
{
    const QStringList cameras = QDir(u"/dev"_s).entryList({u"video*"_s}, QDir::System);
    for (const QString &camera : cameras) {
        // Watching one again changes nothing.
        inotify_add_watch(m_inotify, QFile::encodeName(u"/dev/"_s + camera).constData(), IN_OPEN | IN_CLOSE);
    }
}

void CameraWatch::readEvents()
{
    alignas(inotify_event) char buffer[4096];
    bool camera = false;
    ssize_t size = 0;
    while ((size = read(m_inotify, buffer, sizeof(buffer))) > 0) {
        for (ssize_t at = 0; at < size;) {
            const auto *event = reinterpret_cast<const inotify_event *>(buffer + at);
            if (event->mask & (IN_CREATE | IN_ATTRIB)) {
                if (event->len > 0 && QByteArrayView(event->name).startsWith("video")) {
                    watchCameras();
                    camera = true;
                }
            } else {
                camera = true;
            }
            at += sizeof(inotify_event) + event->len;
        }
    }
    if (camera) {
        m_settle.start();
    }
}

void CameraWatch::look()
{
    const auto holdsCamera = [](const QString &process) {
        // WirePlumber only asks cameras what they can do.
        QFile name(process + u"/comm"_s);
        if (!name.open(QIODevice::ReadOnly) || name.readAll().trimmed() == "wireplumber") {
            return false;
        }
        const QDir files(process + u"/fd"_s);
        const QStringList numbers = files.entryList(QDir::Files | QDir::System | QDir::NoDotAndDotDot);
        for (const QString &number : numbers) {
            char target[64];
            const ssize_t length = readlink(QFile::encodeName(files.filePath(number)).constData(), target, sizeof(target));
            if (length > 0 && QByteArrayView(target, length).startsWith("/dev/video")) {
                return true;
            }
        }
        return false;
    };

    bool inUse = false;
    const QStringList cameras = QDir(u"/dev"_s).entryList({u"video*"_s}, QDir::System);
    if (!cameras.isEmpty()) {
        const QStringList processes = QDir(u"/proc"_s).entryList({u"[0-9]*"_s}, QDir::Dirs);
        for (const QString &process : processes) {
            if (holdsCamera(u"/proc/"_s + process)) {
                inUse = true;
                break;
            }
        }
    }
    if (inUse != m_inUse) {
        m_inUse = inUse;
        Q_EMIT inUseChanged();
    }
}
