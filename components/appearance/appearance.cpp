/*
    SPDX-FileCopyrightText: 2026 Airly OS contributors
    SPDX-License-Identifier: GPL-3.0-or-later
*/

#include "appearance.h"
#include <QUrl>
#include <QJsonObject>
#include <QJsonDocument>
#include <QJsonArray>

#include <KConfig>
#include <KConfigGroup>
#include <KPluginFactory>

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QStandardPaths>

#include <algorithm>
#include <cmath>

K_PLUGIN_CLASS_WITH_JSON(AirlyAppearance, "kcm_airly_appearance.json")

namespace
{
const QString s_lightLook = QStringLiteral("org.airlyos.desktop.light");
const QString s_darkLook = QStringLiteral("org.airlyos.desktop");
const QString s_glassEffect = QStringLiteral("airly_glass");
const QString s_properties = QStringLiteral("org.freedesktop.DBus.Properties");

// Dock icon sizes in logical pixels for Small, Medium and Large, and the size each grows to
// under the pointer. The dock reads these from airlydockrc and follows every change.
constexpr int s_dockSizes[] = {44, 56, 72};
constexpr int s_dockMagnified[] = {72, 88, 112};
}

AirlyAppearance::AirlyAppearance(QObject *parent, const KPluginMetaData &data)
    : KQuickConfigModule(parent, data)
    , m_globals(KSharedConfig::openConfig(QStringLiteral("kdeglobals")))
    , m_kwin(KSharedConfig::openConfig(QStringLiteral("kwinrc")))
    , m_dock(KSharedConfig::openConfig(QStringLiteral("airlydockrc")))
    , m_saver(KSharedConfig::openConfig(QStringLiteral("airlyscreensaverrc")))
{
    // Like the rest of Airly: changes apply as soon as they are made.
    setButtons(NoAdditionalButton);
}

void AirlyAppearance::load()
{
    m_globals->reparseConfiguration();
    m_kwin->reparseConfiguration();

    const KConfigGroup kde = m_globals->group(QStringLiteral("KDE"));
    if (kde.readEntry("AutomaticLookAndFeel", false)) {
        m_theme = 2;
    } else {
        m_theme = kde.readEntry("LookAndFeelPackage", s_darkLook) == s_lightLook ? 0 : 1;
    }
    m_reducedMotion = kde.readEntry("AnimationDurationFactor", 1.0) <= 0.0;
    m_songLyrics = m_globals->group(QStringLiteral("Airly")).readEntry("SongLyrics", true);
    Q_EMIT songLyricsChanged();
    m_widgetStyle = m_globals->group(QStringLiteral("Airly")).readEntry("WidgetStyle", QStringLiteral("clear")).toLower();
    m_iconStyle = m_globals->group(QStringLiteral("Airly")).readEntry("IconStyle", QStringLiteral("default")).toLower();

    const KConfigGroup general = m_globals->group(QStringLiteral("General"));
    m_accent = general.hasKey("AccentColor") ? general.readEntry("AccentColor", QColor()) : QColor();

    const bool glassOn = m_kwin->group(QStringLiteral("Plugins")).readEntry("airly_glassEnabled", true);
    m_glass = glassOn ? std::clamp(m_kwin->group(QStringLiteral("Effect-airly_glass")).readEntry("Level", 2), 1, 2) : 0;
    m_windowClarity = std::clamp(m_kwin->group(QStringLiteral("Effect-airly_glass")).readEntry("WindowClarity", 50), 0, 100);
    m_menuBarBackground = m_kwin->group(QStringLiteral("Effect-airly_glass")).readEntry("MenuBarBackground", false);

    Q_EMIT themeChanged();
    Q_EMIT reducedMotionChanged();
    Q_EMIT widgetStyleChanged();
    Q_EMIT iconStyleChanged();
    Q_EMIT accentColorChanged();
    Q_EMIT glassChanged();

    readPower();
    readDock();
    readScreenSaver();
}

// Light, dark or automatic ////////////////////////////////////////////////////

int AirlyAppearance::theme() const
{
    return m_theme;
}

void AirlyAppearance::setTheme(int theme)
{
    if (theme == m_theme || theme < 0 || theme > 2) {
        return;
    }
    m_theme = theme;

    KConfigGroup kde = m_globals->group(QStringLiteral("KDE"));
    kde.writeEntry("DefaultLightLookAndFeel", s_lightLook, KConfig::Notify);
    kde.writeEntry("DefaultDarkLookAndFeel", s_darkLook, KConfig::Notify);
    kde.writeEntry("AutomaticLookAndFeel", theme == 2, KConfig::Notify);
    m_globals->sync();

    // Automatic is handled by Plasma, which switches at sunrise and sunset.
    if (theme != 2) {
        QProcess::startDetached(QStringLiteral("plasma-apply-lookandfeel"), {QStringLiteral("--apply"), theme == 0 ? s_lightLook : s_darkLook});
    }
    Q_EMIT themeChanged();
}

// Accent colour ///////////////////////////////////////////////////////////////

QColor AirlyAppearance::accentColor() const
{
    return m_accent;
}

bool AirlyAppearance::customAccent() const
{
    return m_accent.isValid();
}

void AirlyAppearance::setAccent(const QColor &color)
{
    if (!color.isValid() || color == m_accent) {
        return;
    }
    m_accent = color;
    // Plasma keeps text on the accent readable and keeps the accent across light and dark.
    QProcess::startDetached(QStringLiteral("plasma-apply-colorscheme"), {QStringLiteral("--accent-color"), color.name()});
    Q_EMIT accentColorChanged();
}

void AirlyAppearance::resetAccent()
{
    if (!m_accent.isValid()) {
        return;
    }
    m_accent = QColor();

    KConfigGroup general = m_globals->group(QStringLiteral("General"));
    const QString scheme = general.readEntry("ColorScheme", QStringLiteral("AirlyDark"));
    general.deleteEntry("AccentColor");
    // plasma-apply-colorscheme refuses to apply the scheme that is already set, so clear the name first.
    general.writeEntry("ColorScheme", QString());
    m_globals->sync();
    QProcess::startDetached(QStringLiteral("plasma-apply-colorscheme"), {scheme});
    Q_EMIT accentColorChanged();
}

// Glass ///////////////////////////////////////////////////////////////////////

int AirlyAppearance::glass() const
{
    return m_glass;
}

void AirlyAppearance::setGlass(int level)
{
    if (level == m_glass || level < 0 || level > 2) {
        return;
    }
    m_glass = level;

    m_kwin->group(QStringLiteral("Plugins")).writeEntry("airly_glassEnabled", level > 0);
    if (level > 0) {
        m_kwin->group(QStringLiteral("Effect-airly_glass")).writeEntry("Level", level);
    }
    m_kwin->sync();

    // Off unloads the effect, so it costs nothing; panels and menus then turn solid.
    if (level == 0) {
        callKWinEffects(QStringLiteral("unloadEffect"));
    } else {
        callKWinEffects(QStringLiteral("loadEffect"));
        callKWinEffects(QStringLiteral("reconfigureEffect"));
    }
    syncTerminal();
    Q_EMIT glassChanged();
}

int AirlyAppearance::windowClarity() const
{
    return m_windowClarity;
}

void AirlyAppearance::setWindowClarity(int clarity)
{
    clarity = std::clamp(clarity, 0, 100);
    if (clarity == m_windowClarity) {
        return;
    }
    m_windowClarity = clarity;
    m_kwin->group(QStringLiteral("Effect-airly_glass")).writeEntry("WindowClarity", clarity);
    m_kwin->sync();
    if (m_glass > 0) {
        callKWinEffects(QStringLiteral("reconfigureEffect")); // open windows follow at once
    }
    syncTerminal();
    Q_EMIT glassChanged();
}

// The Terminal draws only its background see-through (Airly's colour schemes, half solid), and
// the glass effect sets how see-through, live, over its frosted glass: from Liquid Clear, or the
// level picked in Terminal > Transparency... (TerminalOpacity); the text stays solid. With no
// glass at all nothing would frost what shows through, so then copies of the schemes in the
// user's Konsole folder keep it solid (new Terminal windows read them); otherwise any such copy
// of ours goes again (a scheme the user made is never touched).
void AirlyAppearance::syncTerminal()
{
    const QString folder = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/konsole/");
    const bool solid = m_glass <= 0;
    const QString mark = QStringLiteral("X-Airly-LiquidClear");
    for (const QString &name : {QStringLiteral("AirlyLight"), QStringLiteral("AirlyDark")}) {
        const QString own = folder + name + QStringLiteral(".colorscheme");
        // A scheme of the same name the user made themselves is theirs: never touched.
        if (QFile::exists(own) && !KConfig(own, KConfig::SimpleConfig).group(QStringLiteral("General")).hasKey(mark)) {
            continue;
        }
        QFile::remove(own);
        if (!solid) {
            continue;
        }
        const QString system = QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("konsole/%1.colorscheme").arg(name));
        if (system.isEmpty() || !QDir().mkpath(folder) || !QFile::copy(system, own)) {
            continue;
        }
        // A copy of a file in /usr is read-only like it.
        QFile::setPermissions(own, QFile::ReadOwner | QFile::WriteOwner | QFile::ReadGroup | QFile::ReadOther);
        KConfig scheme(own, KConfig::SimpleConfig);
        KConfigGroup general = scheme.group(QStringLiteral("General"));
        general.writeEntry("Opacity", 1);
        general.writeEntry("Blur", false);
        general.writeEntry(mark, true);
        scheme.sync();
    }
}

bool AirlyAppearance::menuBarBackground() const
{
    return m_menuBarBackground;
}

void AirlyAppearance::setMenuBarBackground(bool shown)
{
    if (shown == m_menuBarBackground) {
        return;
    }
    m_menuBarBackground = shown;
    m_kwin->group(QStringLiteral("Effect-airly_glass")).writeEntry("MenuBarBackground", shown);
    m_kwin->sync();
    if (m_glass > 0) {
        callKWinEffects(QStringLiteral("reconfigureEffect"));
    }
    Q_EMIT glassChanged();
}

void AirlyAppearance::callKWinEffects(const QString &method, const QString &effect)
{
    QDBusMessage message = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/Effects"),
                                                          QStringLiteral("org.kde.kwin.Effects"), method);
    message << (effect.isEmpty() ? s_glassEffect : effect);
    QDBusConnection::sessionBus().asyncCall(message);
}

// Motion //////////////////////////////////////////////////////////////////////

bool AirlyAppearance::reducedMotion() const
{
    return m_reducedMotion;
}

QString AirlyAppearance::widgetStyle() const
{
    return m_widgetStyle;
}

void AirlyAppearance::setWidgetStyle(const QString &style)
{
    if (style == m_widgetStyle) {
        return;
    }
    m_widgetStyle = style;
    // Notify: the widgets on the desktop follow at once (WallpaperTone watches kdeglobals).
    m_globals->group(QStringLiteral("Airly")).writeEntry("WidgetStyle", style, KConfig::Notify);
    m_globals->sync();
    Q_EMIT widgetStyleChanged();
}

QString AirlyAppearance::iconStyle() const
{
    return m_iconStyle;
}

void AirlyAppearance::setIconStyle(const QString &style)
{
    if (style == m_iconStyle) {
        return;
    }
    m_iconStyle = style;
    // Notify: the dock puts in the matching icon theme at once (IconStyle in the dock).
    m_globals->group(QStringLiteral("Airly")).writeEntry("IconStyle", style, KConfig::Notify);
    m_globals->sync();
    Q_EMIT iconStyleChanged();
}

void AirlyAppearance::setReducedMotion(bool reduced)
{
    if (reduced == m_reducedMotion) {
        return;
    }
    m_reducedMotion = reduced;
    m_globals->group(QStringLiteral("KDE")).writeEntry("AnimationDurationFactor", reduced ? 0.0 : 1.0, KConfig::Notify);
    m_globals->sync();

    QDBusMessage reconfigure = QDBusMessage::createSignal(QStringLiteral("/KWin"), QStringLiteral("org.kde.KWin"), QStringLiteral("reloadConfig"));
    QDBusConnection::sessionBus().send(reconfigure);
    Q_EMIT reducedMotionChanged();
}

// Power mode //////////////////////////////////////////////////////////////////

QString AirlyAppearance::powerProfile() const
{
    return m_powerProfile;
}

QStringList AirlyAppearance::powerProfiles() const
{
    return m_powerProfiles;
}

void AirlyAppearance::readPower()
{
    // tuned-ppd and power-profiles-daemon both answer on these names; try the newer one first.
    const QList<std::pair<QString, QString>> services = {
        {QStringLiteral("org.freedesktop.UPower.PowerProfiles"), QStringLiteral("/org/freedesktop/UPower/PowerProfiles")},
        {QStringLiteral("net.hadess.PowerProfiles"), QStringLiteral("/net/hadess/PowerProfiles")},
    };
    for (const auto &[service, path] : services) {
        QDBusMessage message = QDBusMessage::createMethodCall(service, path, s_properties, QStringLiteral("GetAll"));
        message << service;
        const QDBusMessage reply = QDBusConnection::systemBus().call(message, QDBus::Block, 1500);
        if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
            continue;
        }
        const QVariantMap properties = qdbus_cast<QVariantMap>(reply.arguments().constFirst());
        m_powerService = service;
        m_powerPath = path;
        m_powerProfile = properties.value(QStringLiteral("ActiveProfile")).toString();

        m_powerProfiles.clear();
        const QDBusArgument profiles = properties.value(QStringLiteral("Profiles")).value<QDBusArgument>();
        QList<QVariantMap> list;
        profiles >> list;
        for (const QVariantMap &profile : std::as_const(list)) {
            m_powerProfiles << profile.value(QStringLiteral("Profile")).toString();
        }
        break;
    }
    Q_EMIT powerProfileChanged();
}

void AirlyAppearance::setPowerProfile(const QString &profile)
{
    if (profile == m_powerProfile || m_powerService.isEmpty() || !m_powerProfiles.contains(profile)) {
        return;
    }
    QDBusMessage message = QDBusMessage::createMethodCall(m_powerService, m_powerPath, s_properties, QStringLiteral("Set"));
    message << m_powerService << QStringLiteral("ActiveProfile") << QVariant::fromValue(QDBusVariant(profile));
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *self) {
        self->deleteLater();
        readPower(); // show what the service actually chose
    });
    m_powerProfile = profile;
    Q_EMIT powerProfileChanged();
}

// Dock ////////////////////////////////////////////////////////////////////////

int AirlyAppearance::dockSize() const
{
    return m_dockSize;
}

QString AirlyAppearance::dockPosition() const
{
    return m_dockPosition;
}

bool AirlyAppearance::dockMagnification() const
{
    return m_dockMagnification;
}

bool AirlyAppearance::dockAutoHide() const
{
    return m_dockAutoHide;
}

bool AirlyAppearance::dockRecents() const
{
    return m_dockRecents;
}

bool AirlyAppearance::dockHideForMaximized() const
{
    return m_dockHideForMaximized;
}

bool AirlyAppearance::dockMinimizeToApp() const
{
    return m_dockMinimizeToApp;
}

QString AirlyAppearance::minimizeEffect() const
{
    return m_minimizeEffect;
}

void AirlyAppearance::setMinimizeEffect(const QString &effect)
{
    if (effect == m_minimizeEffect || (effect != QLatin1String("genie") && effect != QLatin1String("scale"))) {
        return;
    }
    m_minimizeEffect = effect;
    const bool genie = effect == QLatin1String("genie");
    KConfigGroup plugins = m_kwin->group(QStringLiteral("Plugins"));
    plugins.writeEntry("magiclampEnabled", genie);
    plugins.writeEntry("squashEnabled", !genie);
    m_kwin->sync();
    // Swap them in the running KWin too, so the next window minimised already uses the new one.
    callKWinEffects(QStringLiteral("unloadEffect"), genie ? QStringLiteral("squash") : QStringLiteral("magiclamp"));
    callKWinEffects(QStringLiteral("loadEffect"), genie ? QStringLiteral("magiclamp") : QStringLiteral("squash"));
    Q_EMIT dockChanged();
}

void AirlyAppearance::readDock()
{
    m_dock->reparseConfiguration();
    const KConfigGroup general = m_dock->group(QStringLiteral("General"));

    const int iconSize = general.readEntry("IconSize", s_dockSizes[1]);
    m_dockSize = 0;
    for (int i = 1; i < 3; ++i) {
        if (std::abs(s_dockSizes[i] - iconSize) < std::abs(s_dockSizes[m_dockSize] - iconSize)) {
            m_dockSize = i;
        }
    }
    static const QStringList positions = {QStringLiteral("bottom"), QStringLiteral("left"), QStringLiteral("right")};
    const QString position = general.readEntry("Position", positions.first());
    m_dockPosition = positions.contains(position) ? position : positions.first();
    m_dockMagnification = general.readEntry("Magnification", true);
    m_dockAutoHide = general.readEntry("AutoHide", false);
    m_dockRecents = general.readEntry("ShowRecents", true);
    m_dockHideForMaximized = general.readEntry("HideForMaximized", true);
    m_notch = general.readEntry("Notch", true);
    m_notchCharacter = general.readEntry("NotchCharacter", true);
    m_notchHello = general.readEntry("NotchHello", true);
    m_dockMinimizeToApp = general.readEntry("MinimizeToApp", false);
    // KWin's Magic Lamp is the genie, its Squash the scale effect (Airly's kwinrc turns on Magic Lamp).
    const KConfigGroup plugins = m_kwin->group(QStringLiteral("Plugins"));
    m_minimizeEffect = !plugins.readEntry("magiclampEnabled", true) && plugins.readEntry("squashEnabled", false)
        ? QStringLiteral("scale")
        : QStringLiteral("genie");
    Q_EMIT dockChanged();
}

void AirlyAppearance::writeDock(const char *key, const QVariant &value)
{
    // Notify: the running dock watches this file and changes at once.
    KConfigGroup general = m_dock->group(QStringLiteral("General"));
    general.writeEntry(key, value, KConfig::Notify);
    m_dock->sync();
    Q_EMIT dockChanged();
}

void AirlyAppearance::setDockSize(int size)
{
    if (size == m_dockSize || size < 0 || size > 2) {
        return;
    }
    m_dockSize = size;
    KConfigGroup general = m_dock->group(QStringLiteral("General"));
    general.writeEntry("MagnifiedSize", s_dockMagnified[size], KConfig::Notify);
    writeDock("IconSize", s_dockSizes[size]);
}

void AirlyAppearance::setDockPosition(const QString &position)
{
    static const QStringList allowed = {QStringLiteral("bottom"), QStringLiteral("left"), QStringLiteral("right")};
    if (position == m_dockPosition || !allowed.contains(position)) {
        return;
    }
    m_dockPosition = position;
    writeDock("Position", position);
}

void AirlyAppearance::setDockMagnification(bool on)
{
    if (on == m_dockMagnification) {
        return;
    }
    m_dockMagnification = on;
    writeDock("Magnification", on);
}

void AirlyAppearance::setDockAutoHide(bool on)
{
    if (on == m_dockAutoHide) {
        return;
    }
    m_dockAutoHide = on;
    writeDock("AutoHide", on);
}

void AirlyAppearance::setDockRecents(bool on)
{
    if (on == m_dockRecents) {
        return;
    }
    m_dockRecents = on;
    writeDock("ShowRecents", on);
}

void AirlyAppearance::setDockHideForMaximized(bool on)
{
    if (on == m_dockHideForMaximized) {
        return;
    }
    m_dockHideForMaximized = on;
    writeDock("HideForMaximized", on);
}

bool AirlyAppearance::notchCharacter() const
{
    return m_notchCharacter;
}

void AirlyAppearance::setNotchCharacter(bool on)
{
    if (on == m_notchCharacter) {
        return;
    }
    m_notchCharacter = on;
    writeDock("NotchCharacter", on);
}

bool AirlyAppearance::notchHello() const
{
    return m_notchHello;
}

void AirlyAppearance::setNotchHello(bool on)
{
    if (on == m_notchHello) {
        return;
    }
    m_notchHello = on;
    writeDock("NotchHello", on);
}

bool AirlyAppearance::notch() const
{
    return m_notch;
}

void AirlyAppearance::setNotch(bool on)
{
    if (on == m_notch) {
        return;
    }
    m_notch = on;
    writeDock("Notch", on);
}

void AirlyAppearance::setDockMinimizeToApp(bool on)
{
    if (on == m_dockMinimizeToApp) {
        return;
    }
    m_dockMinimizeToApp = on;
    writeDock("MinimizeToApp", on);
}

QVariantMap AirlyAppearance::dock() const
{
    const KConfigGroup general = m_dock->group(QStringLiteral("General"));
    const int iconSize = general.readEntry("IconSize", s_dockSizes[1]);
    return {
        {QStringLiteral("LaunchBounce"), general.readEntry("LaunchBounce", true)},
        {QStringLiteral("ShowIndicators"), general.readEntry("ShowIndicators", true)},
        {QStringLiteral("OpenAppsOnly"), general.readEntry("OpenAppsOnly", false)},
        {QStringLiteral("DimHidden"), general.readEntry("DimHidden", false)},
        {QStringLiteral("Style"), general.readEntry("Style", QStringLiteral("glass"))},
        {QStringLiteral("ShowLaunchpad"), general.readEntry("ShowLaunchpad", true)},
        {QStringLiteral("ShowDownloads"), general.readEntry("ShowDownloads", true)},
        {QStringLiteral("NotchEyes"), general.readEntry("NotchEyes", QStringLiteral("classic"))},
        {QStringLiteral("NotchEyeColor"), general.readEntry("NotchEyeColor", QStringLiteral("white"))},
        {QStringLiteral("NotchRecording"), general.readEntry("NotchRecording", true)},
        {QStringLiteral("IconSize"), iconSize},
        {QStringLiteral("MagnifiedSize"), std::clamp(general.readEntry("MagnifiedSize", 88), iconSize, 128)},
    };
}

void AirlyAppearance::setDock(const QString &key, const QVariant &value)
{
    static const QStringList switches = {QStringLiteral("LaunchBounce"), QStringLiteral("ShowIndicators"), QStringLiteral("OpenAppsOnly"),
                                         QStringLiteral("DimHidden"), QStringLiteral("ShowLaunchpad"), QStringLiteral("ShowDownloads"), QStringLiteral("NotchRecording")};
    static const QStringList styles = {QStringLiteral("glass"), QStringLiteral("frosted"), QStringLiteral("tinted"), QStringLiteral("clear")};
    static const QStringList eyes = {QStringLiteral("classic"), QStringLiteral("round"), QStringLiteral("tall"),
                                     QStringLiteral("hearts"), QStringLiteral("stars"), QStringLiteral("visor")};
    static const QStringList inks = {QStringLiteral("white"), QStringLiteral("blue"), QStringLiteral("green"),
                                     QStringLiteral("amber"), QStringLiteral("pink"), QStringLiteral("violet")};
    const QByteArray name = key.toUtf8();
    if (switches.contains(key)) {
        writeDock(name.constData(), value.toBool());
    } else if (key == QLatin1String("Style") && styles.contains(value.toString())) {
        writeDock(name.constData(), value.toString());
    } else if ((key == QLatin1String("NotchEyes") && eyes.contains(value.toString()))
               || (key == QLatin1String("NotchEyeColor") && inks.contains(value.toString()))) {
        writeDock(name.constData(), value.toString());
    } else if (key == QLatin1String("MagnifiedSize")) {
        const int iconSize = dock().value(QStringLiteral("IconSize")).toInt();
        writeDock(name.constData(), std::clamp(value.toInt(), iconSize, 128));
    }
}

void AirlyAppearance::readScreenSaver()
{
    m_saver->reparseConfiguration();
    const KConfigGroup general = m_saver->group(QStringLiteral("General"));
    m_screenSaver = general.readEntry("Enabled", true);
    m_screenSaverMinutes = std::clamp(general.readEntry("IdleMinutes", 3), 1, 180);
    m_screenSaverScene = general.readEntry("Scene", QStringLiteral("shuffle"));
    if (m_screenSaverScenes.isEmpty()) {
        // The scenes the screen saver has (components/screensaver reads the same list).
        const QString list = QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("airly/screensaver/scenes.json"));
        QFile file(list);
        if (!list.isEmpty() && file.open(QIODevice::ReadOnly)) {
            const QString folder = list.section(QLatin1Char('/'), 0, -2) + QLatin1Char('/');
            const QJsonArray entries = QJsonDocument::fromJson(file.readAll()).array();
            for (const QJsonValue &value : entries) {
                const QJsonObject entry = value.toObject();
                if (!QFile::exists(folder + entry.value(QStringLiteral("video")).toString())) {
                    continue;
                }
                m_screenSaverScenes.append(QVariantMap{
                    {QStringLiteral("id"), entry.value(QStringLiteral("id")).toString()},
                    {QStringLiteral("name"), entry.value(QStringLiteral("name")).toString()},
                    {QStringLiteral("still"), QUrl::fromLocalFile(folder + entry.value(QStringLiteral("still")).toString())},
                });
            }
        }
    }
    if (m_screenSaverScenes.isEmpty()) {
        m_screenSaverScene = QStringLiteral("snow");
    }
    Q_EMIT screenSaverChanged();
}

QString AirlyAppearance::screenSaverScene() const
{
    return m_screenSaverScene;
}

void AirlyAppearance::setScreenSaverScene(const QString &scene)
{
    if (scene == m_screenSaverScene) {
        return;
    }
    m_screenSaverScene = scene;
    writeScreenSaver("Scene", scene);
}

QVariantList AirlyAppearance::screenSaverScenes() const
{
    return m_screenSaverScenes;
}

bool AirlyAppearance::songLyrics() const
{
    return m_songLyrics;
}

void AirlyAppearance::setSongLyrics(bool on)
{
    if (on == m_songLyrics) {
        return;
    }
    m_songLyrics = on;
    // Notify: the notch and the screen saver follow at once (org.airlyos.shell's Lyrics).
    m_globals->group(QStringLiteral("Airly")).writeEntry("SongLyrics", on, KConfig::Notify);
    m_globals->sync();
    Q_EMIT songLyricsChanged();
}

void AirlyAppearance::writeScreenSaver(const char *key, const QVariant &value)
{
    // Notify: the running screen saver watches this file and changes at once.
    KConfigGroup general = m_saver->group(QStringLiteral("General"));
    general.writeEntry(key, value, KConfig::Notify);
    m_saver->sync();
    Q_EMIT screenSaverChanged();
}

bool AirlyAppearance::screenSaver() const
{
    return m_screenSaver;
}

void AirlyAppearance::setScreenSaver(bool on)
{
    if (on == m_screenSaver) {
        return;
    }
    m_screenSaver = on;
    writeScreenSaver("Enabled", on);
}

int AirlyAppearance::screenSaverMinutes() const
{
    return m_screenSaverMinutes;
}

void AirlyAppearance::setScreenSaverMinutes(int minutes)
{
    minutes = std::clamp(minutes, 1, 180);
    if (minutes == m_screenSaverMinutes) {
        return;
    }
    m_screenSaverMinutes = minutes;
    writeScreenSaver("IdleMinutes", minutes);
}

void AirlyAppearance::previewScreenSaver()
{
    QProcess::startDetached(QStringLiteral("airly-screensaver"), {QStringLiteral("--preview")});
}

#include "appearance.moc"
