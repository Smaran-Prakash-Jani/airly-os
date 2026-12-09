/*
    SPDX-FileCopyrightText: 2026 Vanguard OS contributors
    SPDX-License-Identifier: GPL-3.0-or-later
*/

#include "appearance.h"

#include <KConfigGroup>
#include <KPluginFactory>

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QProcess>

#include <algorithm>
#include <cmath>

K_PLUGIN_CLASS_WITH_JSON(VanguardAppearance, "kcm_vanguard_appearance.json")

namespace
{
const QString s_lightLook = QStringLiteral("org.vanguard.desktop.light");
const QString s_darkLook = QStringLiteral("org.vanguard.desktop");
const QString s_glassEffect = QStringLiteral("vanguard_glass");
const QString s_properties = QStringLiteral("org.freedesktop.DBus.Properties");

// Dock icon sizes in logical pixels for Small, Medium and Large, and the size each grows to
// under the pointer. The dock reads these from vanguarddockrc and follows every change.
constexpr int s_dockSizes[] = {44, 56, 72};
constexpr int s_dockMagnified[] = {72, 88, 112};
}

VanguardAppearance::VanguardAppearance(QObject *parent, const KPluginMetaData &data)
    : KQuickConfigModule(parent, data)
    , m_globals(KSharedConfig::openConfig(QStringLiteral("kdeglobals")))
    , m_kwin(KSharedConfig::openConfig(QStringLiteral("kwinrc")))
    , m_dock(KSharedConfig::openConfig(QStringLiteral("vanguarddockrc")))
    , m_saver(KSharedConfig::openConfig(QStringLiteral("vanguardscreensaverrc")))
{
    // Like the rest of Vanguard: changes apply as soon as they are made.
    setButtons(NoAdditionalButton);
}

void VanguardAppearance::load()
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
    m_widgetStyle = m_globals->group(QStringLiteral("Vanguard")).readEntry("WidgetStyle", QStringLiteral("clear")).toLower();

    const KConfigGroup general = m_globals->group(QStringLiteral("General"));
    m_accent = general.hasKey("AccentColor") ? general.readEntry("AccentColor", QColor()) : QColor();

    const bool glassOn = m_kwin->group(QStringLiteral("Plugins")).readEntry("vanguard_glassEnabled", true);
    m_glass = glassOn ? std::clamp(m_kwin->group(QStringLiteral("Effect-vanguard_glass")).readEntry("Level", 2), 1, 2) : 0;
    m_windowClarity = std::clamp(m_kwin->group(QStringLiteral("Effect-vanguard_glass")).readEntry("WindowClarity", 50), 0, 100);
    m_menuBarBackground = m_kwin->group(QStringLiteral("Effect-vanguard_glass")).readEntry("MenuBarBackground", false);

    Q_EMIT themeChanged();
    Q_EMIT reducedMotionChanged();
    Q_EMIT widgetStyleChanged();
    Q_EMIT accentColorChanged();
    Q_EMIT glassChanged();

    readPower();
    readDock();
    readScreenSaver();
}

// Light, dark or automatic ////////////////////////////////////////////////////

int VanguardAppearance::theme() const
{
    return m_theme;
}

void VanguardAppearance::setTheme(int theme)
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

QColor VanguardAppearance::accentColor() const
{
    return m_accent;
}

bool VanguardAppearance::customAccent() const
{
    return m_accent.isValid();
}

void VanguardAppearance::setAccent(const QColor &color)
{
    if (!color.isValid() || color == m_accent) {
        return;
    }
    m_accent = color;
    // Plasma keeps text on the accent readable and keeps the accent across light and dark.
    QProcess::startDetached(QStringLiteral("plasma-apply-colorscheme"), {QStringLiteral("--accent-color"), color.name()});
    Q_EMIT accentColorChanged();
}

void VanguardAppearance::resetAccent()
{
    if (!m_accent.isValid()) {
        return;
    }
    m_accent = QColor();

    KConfigGroup general = m_globals->group(QStringLiteral("General"));
    const QString scheme = general.readEntry("ColorScheme", QStringLiteral("VanguardDark"));
    general.deleteEntry("AccentColor");
    // plasma-apply-colorscheme refuses to apply the scheme that is already set, so clear the name first.
    general.writeEntry("ColorScheme", QString());
    m_globals->sync();
    QProcess::startDetached(QStringLiteral("plasma-apply-colorscheme"), {scheme});
    Q_EMIT accentColorChanged();
}

// Glass ///////////////////////////////////////////////////////////////////////

int VanguardAppearance::glass() const
{
    return m_glass;
}

void VanguardAppearance::setGlass(int level)
{
    if (level == m_glass || level < 0 || level > 2) {
        return;
    }
    m_glass = level;

    m_kwin->group(QStringLiteral("Plugins")).writeEntry("vanguard_glassEnabled", level > 0);
    if (level > 0) {
        m_kwin->group(QStringLiteral("Effect-vanguard_glass")).writeEntry("Level", level);
    }
    m_kwin->sync();

    // Off unloads the effect, so it costs nothing; panels and menus then turn solid.
    if (level == 0) {
        callKWinEffects(QStringLiteral("unloadEffect"));
    } else {
        callKWinEffects(QStringLiteral("loadEffect"));
        callKWinEffects(QStringLiteral("reconfigureEffect"));
    }
    Q_EMIT glassChanged();
}

int VanguardAppearance::windowClarity() const
{
    return m_windowClarity;
}

void VanguardAppearance::setWindowClarity(int clarity)
{
    clarity = std::clamp(clarity, 0, 100);
    if (clarity == m_windowClarity) {
        return;
    }
    m_windowClarity = clarity;
    m_kwin->group(QStringLiteral("Effect-vanguard_glass")).writeEntry("WindowClarity", clarity);
    m_kwin->sync();
    if (m_glass > 0) {
        callKWinEffects(QStringLiteral("reconfigureEffect")); // open windows follow at once
    }
    Q_EMIT glassChanged();
}

bool VanguardAppearance::menuBarBackground() const
{
    return m_menuBarBackground;
}

void VanguardAppearance::setMenuBarBackground(bool shown)
{
    if (shown == m_menuBarBackground) {
        return;
    }
    m_menuBarBackground = shown;
    m_kwin->group(QStringLiteral("Effect-vanguard_glass")).writeEntry("MenuBarBackground", shown);
    m_kwin->sync();
    if (m_glass > 0) {
        callKWinEffects(QStringLiteral("reconfigureEffect"));
    }
    Q_EMIT glassChanged();
}

void VanguardAppearance::callKWinEffects(const QString &method)
{
    QDBusMessage message = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/Effects"),
                                                          QStringLiteral("org.kde.kwin.Effects"), method);
    message << s_glassEffect;
    QDBusConnection::sessionBus().asyncCall(message);
}

// Motion //////////////////////////////////////////////////////////////////////

bool VanguardAppearance::reducedMotion() const
{
    return m_reducedMotion;
}

QString VanguardAppearance::widgetStyle() const
{
    return m_widgetStyle;
}

void VanguardAppearance::setWidgetStyle(const QString &style)
{
    if (style == m_widgetStyle) {
        return;
    }
    m_widgetStyle = style;
    // Notify: the widgets on the desktop follow at once (WallpaperTone watches kdeglobals).
    m_globals->group(QStringLiteral("Vanguard")).writeEntry("WidgetStyle", style, KConfig::Notify);
    m_globals->sync();
    Q_EMIT widgetStyleChanged();
}

void VanguardAppearance::setReducedMotion(bool reduced)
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

QString VanguardAppearance::powerProfile() const
{
    return m_powerProfile;
}

QStringList VanguardAppearance::powerProfiles() const
{
    return m_powerProfiles;
}

void VanguardAppearance::readPower()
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

void VanguardAppearance::setPowerProfile(const QString &profile)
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

int VanguardAppearance::dockSize() const
{
    return m_dockSize;
}

QString VanguardAppearance::dockPosition() const
{
    return m_dockPosition;
}

bool VanguardAppearance::dockMagnification() const
{
    return m_dockMagnification;
}

bool VanguardAppearance::dockAutoHide() const
{
    return m_dockAutoHide;
}

bool VanguardAppearance::dockRecents() const
{
    return m_dockRecents;
}

bool VanguardAppearance::dockHideForMaximized() const
{
    return m_dockHideForMaximized;
}

bool VanguardAppearance::dockMinimizeToApp() const
{
    return m_dockMinimizeToApp;
}

void VanguardAppearance::readDock()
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
    m_dockMinimizeToApp = general.readEntry("MinimizeToApp", false);
    Q_EMIT dockChanged();
}

void VanguardAppearance::writeDock(const char *key, const QVariant &value)
{
    // Notify: the running dock watches this file and changes at once.
    KConfigGroup general = m_dock->group(QStringLiteral("General"));
    general.writeEntry(key, value, KConfig::Notify);
    m_dock->sync();
    Q_EMIT dockChanged();
}

void VanguardAppearance::setDockSize(int size)
{
    if (size == m_dockSize || size < 0 || size > 2) {
        return;
    }
    m_dockSize = size;
    KConfigGroup general = m_dock->group(QStringLiteral("General"));
    general.writeEntry("MagnifiedSize", s_dockMagnified[size], KConfig::Notify);
    writeDock("IconSize", s_dockSizes[size]);
}

void VanguardAppearance::setDockPosition(const QString &position)
{
    static const QStringList allowed = {QStringLiteral("bottom"), QStringLiteral("left"), QStringLiteral("right")};
    if (position == m_dockPosition || !allowed.contains(position)) {
        return;
    }
    m_dockPosition = position;
    writeDock("Position", position);
}

void VanguardAppearance::setDockMagnification(bool on)
{
    if (on == m_dockMagnification) {
        return;
    }
    m_dockMagnification = on;
    writeDock("Magnification", on);
}

void VanguardAppearance::setDockAutoHide(bool on)
{
    if (on == m_dockAutoHide) {
        return;
    }
    m_dockAutoHide = on;
    writeDock("AutoHide", on);
}

void VanguardAppearance::setDockRecents(bool on)
{
    if (on == m_dockRecents) {
        return;
    }
    m_dockRecents = on;
    writeDock("ShowRecents", on);
}

void VanguardAppearance::setDockHideForMaximized(bool on)
{
    if (on == m_dockHideForMaximized) {
        return;
    }
    m_dockHideForMaximized = on;
    writeDock("HideForMaximized", on);
}

bool VanguardAppearance::notch() const
{
    return m_notch;
}

void VanguardAppearance::setNotch(bool on)
{
    if (on == m_notch) {
        return;
    }
    m_notch = on;
    writeDock("Notch", on);
}

void VanguardAppearance::setDockMinimizeToApp(bool on)
{
    if (on == m_dockMinimizeToApp) {
        return;
    }
    m_dockMinimizeToApp = on;
    writeDock("MinimizeToApp", on);
}

void VanguardAppearance::readScreenSaver()
{
    m_saver->reparseConfiguration();
    const KConfigGroup general = m_saver->group(QStringLiteral("General"));
    m_screenSaver = general.readEntry("Enabled", true);
    m_screenSaverMinutes = std::clamp(general.readEntry("IdleMinutes", 3), 1, 180);
    Q_EMIT screenSaverChanged();
}

void VanguardAppearance::writeScreenSaver(const char *key, const QVariant &value)
{
    // Notify: the running screen saver watches this file and changes at once.
    KConfigGroup general = m_saver->group(QStringLiteral("General"));
    general.writeEntry(key, value, KConfig::Notify);
    m_saver->sync();
    Q_EMIT screenSaverChanged();
}

bool VanguardAppearance::screenSaver() const
{
    return m_screenSaver;
}

void VanguardAppearance::setScreenSaver(bool on)
{
    if (on == m_screenSaver) {
        return;
    }
    m_screenSaver = on;
    writeScreenSaver("Enabled", on);
}

int VanguardAppearance::screenSaverMinutes() const
{
    return m_screenSaverMinutes;
}

void VanguardAppearance::setScreenSaverMinutes(int minutes)
{
    minutes = std::clamp(minutes, 1, 180);
    if (minutes == m_screenSaverMinutes) {
        return;
    }
    m_screenSaverMinutes = minutes;
    writeScreenSaver("IdleMinutes", minutes);
}

void VanguardAppearance::previewScreenSaver()
{
    QProcess::startDetached(QStringLiteral("vanguard-screensaver"), {QStringLiteral("--preview")});
}

#include "appearance.moc"
