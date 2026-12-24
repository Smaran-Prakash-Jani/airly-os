/*
    SPDX-FileCopyrightText: 2026 Airly OS contributors
    SPDX-License-Identifier: GPL-3.0-or-later
*/

#include "display.h"

#include <KConfigGroup>
#include <KLocalizedString>
#include <KPluginFactory>

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QStandardPaths>

#include <lcms2.h>

#include <algorithm>
#include <cmath>
#include <utility>
#include <vector>

K_PLUGIN_CLASS_WITH_JSON(AirlyDisplay, "kcm_airly_display.json")

using namespace Qt::StringLiterals;

namespace
{
constexpr int ProfileTableSize = 1024;

/// White balance of a black body at this colour temperature, 0..1 per channel (after Tanner
/// Helland's fit of the CIE data), the same kind of curve Night Light follows.
double blackBody(double kelvin, int channel)
{
    const double t = kelvin / 100.0;
    double value = 255;
    if (channel == 0) {
        value = t <= 66 ? 255 : 329.698727446 * std::pow(t - 60, -0.1332047592);
    } else if (channel == 1) {
        value = t <= 66 ? 99.4708025861 * std::log(t) - 161.1195681661 : 288.1221695283 * std::pow(t - 60, -0.0755148492);
    } else {
        value = t >= 66 ? 255 : t <= 19 ? 0 : 138.5177312231 * std::log(t - 10) - 305.0447927307;
    }
    return std::clamp(value, 0.0, 255.0) / 255.0;
}
}

AirlyDisplay::AirlyDisplay(QObject *parent, const KPluginMetaData &data)
    : KQuickConfigModule(parent, data)
    , m_config(KSharedConfig::openConfig(u"airlydisplayrc"_s))
{
    setButtons(NoAdditionalButton);
    m_applyTimer.setSingleShot(true);
    m_applyTimer.setInterval(120); // while a slider is dragged, about eight updates a second
    connect(&m_applyTimer, &QTimer::timeout, this, &AirlyDisplay::applyPicture);
}

void AirlyDisplay::load()
{
    readScreens();
}

double AirlyDisplay::recommendedScale(bool internal, double widthMm, double heightMm, int widthPx, int heightPx)
{
    if (widthMm < 30 || heightMm < 30 || widthPx <= 0 || heightPx <= 0) {
        return 1.0; // the screen doesn't say how big it is
    }
    const double ppi = std::min(widthPx / (widthMm / 25.4), heightPx / (heightMm / 25.4));
    const double target = internal ? 120.0 : 110.0;
    // Room for at least 760 rows on a laptop (720 on a monitor), and never smaller than 1x.
    const double largest = std::max(1.0, heightPx / (internal ? 760.0 : 720.0));
    double scale = std::round(ppi / target * 4.0) / 4.0;
    if (scale > largest) {
        scale = std::floor(largest * 4.0) / 4.0;
    }
    return std::clamp(scale, 1.0, 3.0);
}

void AirlyDisplay::readScreens()
{
    // In the background: the page opens at once, and a slow answer never freezes System Settings.
    if (m_reader) {
        return;
    }
    m_reader = new QProcess(this);
    const auto done = [this](bool ok) {
        QProcess *reader = std::exchange(m_reader, nullptr);
        if (!reader) {
            return; // already dealt with
        }
        reader->disconnect(this);
        const QByteArray answer = reader->readAllStandardOutput();
        reader->kill(); // does nothing when it has ended
        reader->deleteLater();
        if (ok) {
            setError(QString());
            showScreens(answer);
        } else {
            setError(i18n("The screens could not be read (kscreen-doctor did not answer)."));
        }
    };
    connect(m_reader, &QProcess::finished, this, [done](int code, QProcess::ExitStatus status) {
        done(status == QProcess::NormalExit && code == 0);
    });
    connect(m_reader, &QProcess::errorOccurred, this, [done] { done(false); });
    QTimer::singleShot(5000, m_reader, [done] { done(false); });
    m_reader->start(u"kscreen-doctor"_s, {u"-j"_s});
}

void AirlyDisplay::showScreens(const QByteArray &answer)
{
    const QString previous = m_screen >= 0 && m_screen < m_screens.size() ? m_screens[m_screen].name : QString();
    m_screens.clear();

    const QJsonArray outputs = QJsonDocument::fromJson(answer).object().value(u"outputs"_s).toArray();
    for (const QJsonValue &value : outputs) {
        const QJsonObject output = value.toObject();
        if (!output.value(u"connected"_s).toBool() || !output.value(u"enabled"_s).toBool(true)) {
            continue;
        }
        Screen screen;
        screen.name = output.value(u"name"_s).toString();
        screen.internal = output.value(u"type"_s).toInt() == 7; // KScreen::Output::Panel
        screen.label = screen.internal ? i18n("Built-in Display") : screen.name;
        screen.scale = output.value(u"scale"_s).toDouble(1.0);
        const QString modeId = output.value(u"currentModeId"_s).toVariant().toString();
        for (const QJsonValue &mode : output.value(u"modes"_s).toArray()) {
            const QJsonObject m = mode.toObject();
            if (m.value(u"id"_s).toVariant().toString() == modeId) {
                screen.widthPx = m.value(u"size"_s).toObject().value(u"width"_s).toInt();
                screen.heightPx = m.value(u"size"_s).toObject().value(u"height"_s).toInt();
            }
        }
        const QJsonObject mm = output.value(u"sizeMM"_s).toObject();
        screen.widthMm = mm.value(u"width"_s).toDouble();
        screen.heightMm = mm.value(u"height"_s).toDouble();

        const KConfigGroup group = m_config->group(u"Screen-"_s + screen.name);
        screen.picture.contrast = std::clamp(group.readEntry("Contrast", 100), 50, 150);
        screen.picture.gamma = std::clamp(group.readEntry("Gamma", 220), 160, 280);
        screen.picture.saturation = std::clamp(group.readEntry("Saturation", 100), 50, 180);
        screen.picture.warmth = std::clamp(group.readEntry("Warmth", 0), -100, 100);
        screen.picture.red = std::clamp(group.readEntry("Red", 100), 50, 100);
        screen.picture.green = std::clamp(group.readEntry("Green", 100), 50, 100);
        screen.picture.blue = std::clamp(group.readEntry("Blue", 100), 50, 100);
        m_screens.append(screen);
    }
    // The built-in screen first, as a Mac lists it.
    std::stable_sort(m_screens.begin(), m_screens.end(), [](const Screen &a, const Screen &b) {
        return a.internal && !b.internal;
    });
    m_screen = 0;
    for (int i = 0; i < m_screens.size(); ++i) {
        if (m_screens[i].name == previous) {
            m_screen = i;
        }
    }
    Q_EMIT screensChanged();
    Q_EMIT screenChanged();
    Q_EMIT pictureChanged();
}

QVariantList AirlyDisplay::screens() const
{
    QVariantList list;
    for (const Screen &screen : m_screens) {
        list.append(QVariantMap{{u"name"_s, screen.name}, {u"label"_s, screen.label}});
    }
    return list;
}

int AirlyDisplay::screen() const
{
    return m_screen;
}

void AirlyDisplay::setScreen(int index)
{
    if (index == m_screen || index < 0 || index >= m_screens.size()) {
        return;
    }
    m_screen = index;
    Q_EMIT screenChanged();
    Q_EMIT pictureChanged();
}

QVariantList AirlyDisplay::sizes() const
{
    QVariantList list;
    if (m_screens.isEmpty()) {
        return list;
    }
    const Screen &screen = m_screens[m_screen];
    if (screen.widthPx <= 0 || screen.heightPx <= 0) {
        return list;
    }
    const double recommended = recommendedScale(screen.internal, screen.widthMm, screen.heightMm, screen.widthPx, screen.heightPx);
    // Two steps either side of the recommended size, as long as at least 600 rows fit.
    const double largest = std::min(3.0, std::max(1.0, screen.heightPx / 600.0));
    QList<double> scales;
    for (int step = 2; step >= -2; --step) {
        const double scale = recommended + 0.25 * step;
        if (scale >= 1.0 - 1e-6 && scale <= largest + 1e-6) {
            scales.append(scale);
        }
    }
    // A scale chosen elsewhere (such as 155%) shows as a choice too, so it can be seen.
    if (std::none_of(scales.cbegin(), scales.cend(), [&](double s) { return std::abs(s - screen.scale) < 0.01; })) {
        scales.append(screen.scale);
    }
    std::sort(scales.begin(), scales.end(), std::greater<double>());
    for (const double scale : std::as_const(scales)) {
        list.append(QVariantMap{
            {u"scale"_s, scale},
            {u"width"_s, int(std::round(screen.widthPx / scale))},
            {u"height"_s, int(std::round(screen.heightPx / scale))},
            {u"recommended"_s, std::abs(scale - recommended) < 0.01},
        });
    }
    return list;
}

double AirlyDisplay::scale() const
{
    return m_screens.isEmpty() ? 1.0 : m_screens[m_screen].scale;
}

void AirlyDisplay::setScale(double scale)
{
    if (m_screens.isEmpty() || std::abs(m_screens[m_screen].scale - scale) < 0.001) {
        return;
    }
    Screen &screen = m_screens[m_screen];
    screen.scale = scale;
    runDoctor({u"output.%1.scale.%2"_s.arg(screen.name, QString::number(scale, 'f', 2))});
    Q_EMIT screenChanged();
}

AirlyDisplay::Picture &AirlyDisplay::current()
{
    static Picture none;
    return m_screens.isEmpty() ? none : m_screens[m_screen].picture;
}

const AirlyDisplay::Picture &AirlyDisplay::current() const
{
    static const Picture none;
    return m_screens.isEmpty() ? none : m_screens[m_screen].picture;
}

int AirlyDisplay::contrast() const { return current().contrast; }
int AirlyDisplay::gamma() const { return current().gamma; }
int AirlyDisplay::saturation() const { return current().saturation; }
int AirlyDisplay::warmth() const { return current().warmth; }
int AirlyDisplay::red() const { return current().red; }
int AirlyDisplay::green() const { return current().green; }
int AirlyDisplay::blue() const { return current().blue; }

void AirlyDisplay::setContrast(int value) { changePicture([value](Picture &p) { p.contrast = std::clamp(value, 50, 150); }); }
void AirlyDisplay::setGamma(int value) { changePicture([value](Picture &p) { p.gamma = std::clamp(value, 160, 280); }); }
void AirlyDisplay::setSaturation(int value) { changePicture([value](Picture &p) { p.saturation = std::clamp(value, 50, 180); }); }
void AirlyDisplay::setWarmth(int value) { changePicture([value](Picture &p) { p.warmth = std::clamp(value, -100, 100); }); }
void AirlyDisplay::setRed(int value) { changePicture([value](Picture &p) { p.red = std::clamp(value, 50, 100); }); }
void AirlyDisplay::setGreen(int value) { changePicture([value](Picture &p) { p.green = std::clamp(value, 50, 100); }); }
void AirlyDisplay::setBlue(int value) { changePicture([value](Picture &p) { p.blue = std::clamp(value, 50, 100); }); }

const QList<std::pair<QString, AirlyDisplay::Picture>> &AirlyDisplay::presetList()
{
    static const QList<std::pair<QString, Picture>> list{
        {i18nc("@item picture preset", "Standard"), Picture{}},
        {i18nc("@item picture preset", "Vivid"), Picture{.contrast = 106, .gamma = 220, .saturation = 125}},
        {i18nc("@item picture preset", "Warm"), Picture{.warmth = -35}},
        {i18nc("@item picture preset", "Cool"), Picture{.warmth = 25}},
        {i18nc("@item picture preset, darker mid-tones like a cinema", "Cinema"), Picture{.contrast = 104, .gamma = 240, .warmth = -10}},
        {i18nc("@item picture preset, soft colours for reading", "Reading"), Picture{.contrast = 94, .saturation = 75, .warmth = -30}},
    };
    return list;
}

QStringList AirlyDisplay::presets() const
{
    QStringList names;
    for (const auto &[name, picture] : presetList()) {
        names.append(name);
    }
    return names;
}

int AirlyDisplay::preset() const
{
    const auto &list = presetList();
    for (int i = 0; i < list.size(); ++i) {
        if (list[i].second == current()) {
            return i;
        }
    }
    return -1;
}

bool AirlyDisplay::standard() const
{
    return current() == Picture{};
}

void AirlyDisplay::applyPreset(int index)
{
    if (index < 0 || index >= presetList().size()) {
        return;
    }
    const Picture picture = presetList()[index].second;
    changePicture([picture](Picture &p) { p = picture; });
}

void AirlyDisplay::reset()
{
    applyPreset(0);
}

void AirlyDisplay::changePicture(const std::function<void(Picture &)> &change)
{
    if (m_screens.isEmpty()) {
        return;
    }
    Picture &picture = current();
    const Picture before = picture;
    change(picture);
    if (picture == before) {
        return;
    }
    savePicture();
    Q_EMIT pictureChanged();
    m_applyTimer.start();
}

void AirlyDisplay::savePicture()
{
    const Screen &screen = m_screens[m_screen];
    KConfigGroup group = m_config->group(u"Screen-"_s + screen.name);
    group.writeEntry("Contrast", screen.picture.contrast);
    group.writeEntry("Gamma", screen.picture.gamma);
    group.writeEntry("Saturation", screen.picture.saturation);
    group.writeEntry("Warmth", screen.picture.warmth);
    group.writeEntry("Red", screen.picture.red);
    group.writeEntry("Green", screen.picture.green);
    group.writeEntry("Blue", screen.picture.blue);
    group.sync();
}

void AirlyDisplay::applyPicture()
{
    if (m_screens.isEmpty()) {
        return;
    }
    const Screen &screen = m_screens[m_screen];
    KConfigGroup group = m_config->group(u"Screen-"_s + screen.name);
    if (screen.picture == Picture{}) {
        // Back to the plain picture, but only if this page changed it (a profile of the user's
        // own, from Display Configuration, stays).
        if (group.readEntry("ProfileApplied", false)) {
            runDoctor({u"output.%1.colorProfileSource.sRGB"_s.arg(screen.name)});
            group.writeEntry("ProfileApplied", false);
            group.sync();
        }
        return;
    }
    const QString path = writeProfile(screen);
    if (path.isEmpty()) {
        setError(i18n("The colour profile could not be written."));
        return;
    }
    runDoctor({u"output.%1.iccprofile.%2"_s.arg(screen.name, path), u"output.%1.colorProfileSource.ICC"_s.arg(screen.name)});
    group.writeEntry("ProfileApplied", true);
    group.writeEntry("Profile", path);
    group.sync();
}

QString AirlyDisplay::writeProfile(const Screen &screen)
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + u"/airly/display"_s;
    if (!QDir().mkpath(dir)) {
        return {};
    }
    // A new file each time: KWin reads a profile when its path changes.
    const QString path = u"%1/%2-%3.icc"_s.arg(dir, screen.name).arg(QDateTime::currentMSecsSinceEpoch());
    const Picture &p = screen.picture;

    // Saturation: the profile says the screen's primaries are paler (or deeper) than sRGB's, so
    // KWin drives them harder (or softer). White stays at D65.
    const cmsCIExyY white{0.3127, 0.3290, 1.0};
    const double s = p.saturation / 100.0;
    const auto primary = [&](double x, double y) {
        return cmsCIExyY{white.x + (x - white.x) / s, white.y + (y - white.y) / s, 1.0};
    };
    cmsCIExyYTRIPLE primaries{primary(0.64, 0.33), primary(0.30, 0.60), primary(0.15, 0.06)};
    cmsToneCurve *gamma22 = cmsBuildGamma(nullptr, 2.2); // what KWin assumes for ordinary content
    cmsToneCurve *trc[3] = {gamma22, gamma22, gamma22};
    cmsHPROFILE profile = cmsCreateRGBProfile(&white, &primaries, trc);
    cmsFreeToneCurve(gamma22);
    if (!profile) {
        return {};
    }

    const QByteArray description = u"Airly Display (%1)"_s.arg(screen.label).toUtf8();
    if (cmsMLU *mlu = cmsMLUalloc(nullptr, 1)) {
        cmsMLUsetASCII(mlu, "en", "US", description.constData());
        cmsWriteTag(profile, cmsSigProfileDescriptionTag, mlu);
        cmsMLUfree(mlu);
    }

    // The gamma table the display hardware applies: gamma, contrast around mid-grey, then white
    // balance (colour temperature and the three gains).
    const double kelvin = 6500.0 + 30.0 * p.warmth; // 3500 K .. 9500 K
    double balance[3];
    for (int c = 0; c < 3; ++c) {
        balance[c] = blackBody(kelvin, c) / blackBody(6500.0, c);
    }
    const double brightest = std::max({balance[0], balance[1], balance[2]});
    const double gains[3] = {p.red / 100.0, p.green / 100.0, p.blue / 100.0};
    const double exponent = (p.gamma / 100.0) / 2.2;
    const double contrast = p.contrast / 100.0;

    cmsToneCurve *vcgt[3] = {nullptr, nullptr, nullptr};
    std::vector<cmsUInt16Number> table(ProfileTableSize);
    for (int c = 0; c < 3; ++c) {
        for (int i = 0; i < ProfileTableSize; ++i) {
            double y = std::pow(i / double(ProfileTableSize - 1), exponent);
            y = 0.5 + (y - 0.5) * contrast;
            y *= balance[c] / brightest * gains[c];
            table[i] = cmsUInt16Number(std::lround(std::clamp(y, 0.0, 1.0) * 65535.0));
        }
        vcgt[c] = cmsBuildTabulatedToneCurve16(nullptr, ProfileTableSize, table.data());
    }
    bool ok = vcgt[0] && vcgt[1] && vcgt[2] && cmsWriteTag(profile, cmsSigVcgtTag, vcgt);
    for (cmsToneCurve *curve : vcgt) {
        if (curve) {
            cmsFreeToneCurve(curve);
        }
    }
    ok = ok && cmsSaveProfileToFile(profile, QFile::encodeName(path).constData());
    cmsCloseProfile(profile);
    if (!ok) {
        QFile::remove(path);
        return {};
    }

    // Older profiles of this screen go, except the one KWin may still be using.
    const QString previous = m_config->group(u"Screen-"_s + screen.name).readEntry("Profile", QString());
    const QStringList old = QDir(dir).entryList({screen.name + u"-*.icc"_s}, QDir::Files);
    for (const QString &file : old) {
        const QString full = dir + u'/' + file;
        if (full != path && full != previous) {
            QFile::remove(full);
        }
    }
    return path;
}

void AirlyDisplay::runDoctor(const QStringList &arguments)
{
    // One kscreen-doctor at a time; while one runs, the latest change waits (older ones are
    // replaced by it).
    if (m_doctor) {
        m_pendingDoctor = arguments;
        return;
    }
    m_doctor = new QProcess(this);
    connect(m_doctor, &QProcess::finished, this, [this](int exitCode, QProcess::ExitStatus status) {
        const QString errors = QString::fromLocal8Bit(m_doctor->readAllStandardError()).trimmed();
        m_doctor->deleteLater();
        m_doctor = nullptr;
        setError(status == QProcess::NormalExit && exitCode == 0 ? QString() : i18n("The screen did not take the change: %1", errors));
        if (!m_pendingDoctor.isEmpty()) {
            const QStringList next = std::exchange(m_pendingDoctor, {});
            runDoctor(next);
        }
    });
    m_doctor->start(u"kscreen-doctor"_s, arguments);
}

QString AirlyDisplay::error() const
{
    return m_error;
}

void AirlyDisplay::setError(const QString &error)
{
    if (m_error != error) {
        m_error = error;
        Q_EMIT errorChanged();
    }
}

#include "display.moc"
