// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#include "wallpapertone.h"

#include <QColor>
#include <QDir>
#include <QFileInfo>
#include <QImage>
#include <QImageReader>
#include <QTimer>
#include <QUrl>

#include <algorithm>

#include <KConfig>
#include <KConfigGroup>
#include <KDirWatch>
#include <KSharedConfig>
#include <QStandardPaths>

using namespace Qt::StringLiterals;

namespace
{
// The menu bar's share of the screen height, roughly: 28 of 800-1100 pixels.
constexpr qreal StripShare = 0.03;
// Brighter than this, black text reads better than white (WCAG contrast crosses near 0.18
// relative luminance, which is about 0.46 in gamma-encoded grey; Macs switch a little higher).
constexpr qreal BrightAbove = 0.6;
}

WallpaperTone::WallpaperTone(QObject *parent)
    : QObject(parent)
    , m_globalsWatcher(KConfigWatcher::create(KSharedConfig::openConfig(u"kdeglobals"_s)))
{
    // Plasma saves the desktop's settings without announcing it, so watch the file itself.
    const QString desktopFile = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/plasma-org.kde.plasma.desktop-appletsrc"_L1;
    auto *watch = new KDirWatch(this);
    watch->addFile(desktopFile);
    auto *settle = new QTimer(this);
    settle->setSingleShot(true);
    settle->setInterval(500);
    connect(settle, &QTimer::timeout, this, &WallpaperTone::update);
    connect(watch, &KDirWatch::dirty, settle, qOverload<>(&QTimer::start));
    connect(watch, &KDirWatch::created, settle, qOverload<>(&QTimer::start));
    connect(m_globalsWatcher.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &group) {
        if (group.name() == "General"_L1 || group.name().startsWith("Colors:"_L1)) {
            // A light/dark switch: pictures with a dark variant change with it.
            QTimer::singleShot(300, this, &WallpaperTone::update);
        }
    });
    update();
}

qreal WallpaperTone::brightness() const
{
    return m_brightness;
}

bool WallpaperTone::bright() const
{
    return m_brightness > BrightAbove;
}

QString WallpaperTone::picture() const
{
    return m_picture;
}

QString WallpaperTone::findPicture() const
{
    // Fresh, private copies: never re-read the live settings Plasma itself holds.
    const KConfig desktop(u"plasma-org.kde.plasma.desktop-appletsrc"_s, KConfig::SimpleConfig);
    const KConfigGroup containments = desktop.group(u"Containments"_s);

    // The desktop on the first screen, or else any desktop with a picture.
    QString image;
    for (const QString &id : containments.groupList()) {
        const KConfigGroup containment = containments.group(id);
        if (containment.readEntry("wallpaperplugin", QString()) != "org.kde.image"_L1) {
            continue;
        }
        const QString candidate = containment.group(u"Wallpaper"_s).group(u"org.kde.image"_s).group(u"General"_s).readEntry("Image", QString());
        if (candidate.isEmpty()) {
            continue;
        }
        if (image.isEmpty() || containment.readEntry("lastScreen", -1) == 0) {
            image = candidate;
        }
    }
    if (image.isEmpty()) {
        return {};
    }

    const QString path = image.startsWith("file:"_L1) ? QUrl(image).toLocalFile() : image;
    const QFileInfo info(path);
    if (!info.isDir()) {
        return info.exists() ? path : QString();
    }

    // A wallpaper package: its pictures, or the dark ones in dark mode when it has them.
    const KConfig globals(u"kdeglobals"_s, KConfig::SimpleConfig);
    const QColor window = globals.group(u"Colors:Window"_s).readEntry("BackgroundNormal", QColor(Qt::white));
    const bool dark = window.lightnessF() < 0.5;
    QDir images(path + "/contents/images_dark"_L1);
    if (!dark || !images.exists()) {
        images.setPath(path + "/contents/images"_L1);
    }
    const QStringList files = images.entryList({u"*.jpg"_s, u"*.jpeg"_s, u"*.png"_s, u"*.webp"_s, u"*.avif"_s, u"*.jxl"_s}, QDir::Files, QDir::Name);
    return files.isEmpty() ? QString() : images.filePath(files.first());
}

void WallpaperTone::update()
{
    const QString picture = findPicture();
    qreal brightness = -1;
    if (!picture.isEmpty()) {
        QImageReader reader(picture);
        reader.setAutoTransform(true);
        const QSize size = reader.size();
        if (size.isValid() && size.width() > 0) {
            reader.setScaledSize(QSize(192, std::max(1, size.height() * 192 / size.width())));
        }
        const QImage image = reader.read().convertToFormat(QImage::Format_RGB32);
        if (!image.isNull()) {
            const int rows = std::max(1, int(image.height() * StripShare));
            double sum = 0;
            for (int y = 0; y < rows; ++y) {
                const QRgb *line = reinterpret_cast<const QRgb *>(image.constScanLine(y));
                for (int x = 0; x < image.width(); ++x) {
                    // Rec. 709 luma of the gamma-encoded colour.
                    sum += 0.2126 * qRed(line[x]) + 0.7152 * qGreen(line[x]) + 0.0722 * qBlue(line[x]);
                }
            }
            brightness = sum / (255.0 * rows * image.width());
        }
    }
    if (qFuzzyCompare(brightness + 2, m_brightness + 2) && picture == m_picture) {
        return;
    }
    m_brightness = brightness;
    m_picture = picture;
    Q_EMIT brightnessChanged();
}
