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
        if (group.name() == "Vanguard"_L1) {
            readWidgetStyle();
        }
    });
    readWidgetStyle();
    update();
}

void WallpaperTone::readWidgetStyle()
{
    const QString style = KSharedConfig::openConfig(u"kdeglobals"_s)->group(u"Vanguard"_s).readEntry("WidgetStyle", u"clear"_s).toLower();
    if (style != m_widgetStyle) {
        m_widgetStyle = style;
        Q_EMIT widgetStyleChanged();
    }
}

QString WallpaperTone::widgetStyle() const
{
    return m_widgetStyle;
}

QColor WallpaperTone::accent() const
{
    return m_accent;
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
    QColor accent;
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

            // The picture's colour: hues in 24 bins, each pixel counted by how vivid it is
            // (saturation times value), so a large green field outweighs grey sky or dark shade.
            // The colour is the average of the pixels in the heaviest bin.
            constexpr int Bins = 24;
            double weight[Bins] = {};
            double red[Bins] = {};
            double green[Bins] = {};
            double blue[Bins] = {};
            for (int y = 0; y < image.height(); ++y) {
                const QRgb *line = reinterpret_cast<const QRgb *>(image.constScanLine(y));
                for (int x = 0; x < image.width(); ++x) {
                    const QColor c = QColor::fromRgb(line[x]);
                    const int hue = c.hsvHue();
                    if (hue < 0) {
                        continue; // grey
                    }
                    const double w = c.hsvSaturationF() * c.valueF();
                    const int bin = std::min(Bins - 1, hue * Bins / 360);
                    weight[bin] += w;
                    red[bin] += w * qRed(line[x]);
                    green[bin] += w * qGreen(line[x]);
                    blue[bin] += w * qBlue(line[x]);
                }
            }
            const int best = int(std::max_element(weight, weight + Bins) - weight);
            if (weight[best] > 0) {
                accent = QColor::fromRgbF(red[best] / weight[best] / 255.0, green[best] / weight[best] / 255.0, blue[best] / weight[best] / 255.0);
            }
        }
    }
    if (qFuzzyCompare(brightness + 2, m_brightness + 2) && picture == m_picture && accent == m_accent) {
        return;
    }
    m_brightness = brightness;
    m_picture = picture;
    m_accent = accent;
    Q_EMIT brightnessChanged();
}
