/*
    The Airly OS Appearance page: one place for light or dark, the accent colour, glass,
    motion, the power mode and the dock. Every change applies straight away.

    SPDX-FileCopyrightText: 2026 Airly OS contributors
    SPDX-License-Identifier: GPL-3.0-or-later
*/

#pragma once

#include <QVariantList>

#include <KQuickConfigModule>
#include <KSharedConfig>

#include <QColor>
#include <QStringList>


class AirlyAppearance : public KQuickConfigModule
{
    Q_OBJECT

    /// 0 light, 1 dark, 2 automatic (light by day, dark at night)
    Q_PROPERTY(int theme READ theme WRITE setTheme NOTIFY themeChanged)
    /// The chosen accent colour; invalid when the colour scheme's own accent is used.
    Q_PROPERTY(QColor accentColor READ accentColor NOTIFY accentColorChanged)
    Q_PROPERTY(bool customAccent READ customAccent NOTIFY accentColorChanged)
    /// 0 off, 1 subtle, 2 full
    Q_PROPERTY(int glass READ glass WRITE setGlass NOTIFY glassChanged)
    /// Liquid Clear: how much of every app window's own background turns to glass, 0..100.
    Q_PROPERTY(int windowClarity READ windowClarity WRITE setWindowClarity NOTIFY glassChanged)
    // Glass behind the menu bar; off by default, like macOS Tahoe's see-through menu bar.
    Q_PROPERTY(bool menuBarBackground READ menuBarBackground WRITE setMenuBarBackground NOTIFY glassChanged)
    Q_PROPERTY(bool reducedMotion READ reducedMotion WRITE setReducedMotion NOTIFY reducedMotionChanged)
    /// Desktop widgets: "clear" glass, or "tinted" in the desktop picture's colour (kdeglobals [Airly] WidgetStyle).
    Q_PROPERTY(QString widgetStyle READ widgetStyle WRITE setWidgetStyle NOTIFY widgetStyleChanged)
    /// App icons: "default", "tinted" in the accent colour, or "clear" glass in greys (kdeglobals [Airly] IconStyle; the dock
    /// switches the icon theme, so it holds across light and dark).
    Q_PROPERTY(QString iconStyle READ iconStyle WRITE setIconStyle NOTIFY iconStyleChanged)
    /// "power-saver", "balanced" or "performance"; empty when the power service isn't running.
    Q_PROPERTY(QString powerProfile READ powerProfile WRITE setPowerProfile NOTIFY powerProfileChanged)
    Q_PROPERTY(QStringList powerProfiles READ powerProfiles NOTIFY powerProfileChanged)
    /// 0 small, 1 medium, 2 large
    Q_PROPERTY(int dockSize READ dockSize WRITE setDockSize NOTIFY dockChanged)
    /// "bottom", "left" or "right"
    Q_PROPERTY(QString dockPosition READ dockPosition WRITE setDockPosition NOTIFY dockChanged)
    /// Icons grow under the pointer.
    Q_PROPERTY(bool dockMagnification READ dockMagnification WRITE setDockMagnification NOTIFY dockChanged)
    /// The dock hides until the pointer reaches its screen edge.
    Q_PROPERTY(bool dockAutoHide READ dockAutoHide WRITE setDockAutoHide NOTIFY dockChanged)
    /// Up to three recently used apps get their own section in the dock.
    Q_PROPERTY(bool dockRecents READ dockRecents WRITE setDockRecents NOTIFY dockChanged)
    Q_PROPERTY(bool dockHideForMaximized READ dockHideForMaximized WRITE setDockHideForMaximized NOTIFY dockChanged)
    Q_PROPERTY(bool notch READ notch WRITE setNotch NOTIFY dockChanged)
    // The notch's dot-matrix face, and its "hello" when a session starts.
    Q_PROPERTY(bool notchCharacter READ notchCharacter WRITE setNotchCharacter NOTIFY dockChanged)
    Q_PROPERTY(bool notchHello READ notchHello WRITE setNotchHello NOTIFY dockChanged)
    /// Windows minimise into their app's icon instead of beside the Trash.
    Q_PROPERTY(bool dockMinimizeToApp READ dockMinimizeToApp WRITE setDockMinimizeToApp NOTIFY dockChanged)
    /// How windows minimise into the dock: "genie" (bends in, the default) or "scale" (shrinks in).
    Q_PROPERTY(QString minimizeEffect READ minimizeEffect WRITE setMinimizeEffect NOTIFY dockChanged)
    /// The dock's other settings, by their airlydockrc key: LaunchBounce, ShowIndicators,
    /// OpenAppsOnly, DimHidden, Style, ShowLaunchpad, ShowDownloads, IconSize, MagnifiedSize.
    /// Changed with setDock().
    Q_PROPERTY(QVariantMap dock READ dock NOTIFY dockChanged)
    // Pixel snow after some idle minutes (components/screensaver).
    Q_PROPERTY(bool screenSaver READ screenSaver WRITE setScreenSaver NOTIFY screenSaverChanged)
    Q_PROPERTY(int screenSaverMinutes READ screenSaverMinutes WRITE setScreenSaverMinutes NOTIFY screenSaverChanged)
    // What the screen saver shows: "shuffle", "snow" or a scene's id; the scenes installed (maps with
    // id, name and still).
    Q_PROPERTY(QString screenSaverScene READ screenSaverScene WRITE setScreenSaverScene NOTIFY screenSaverChanged)
    Q_PROPERTY(QVariantList screenSaverScenes READ screenSaverScenes CONSTANT)
    // Lyrics of the song playing, looked up on lrclib.net (the notch and the screen saver).
    Q_PROPERTY(bool songLyrics READ songLyrics WRITE setSongLyrics NOTIFY songLyricsChanged)

public:
    AirlyAppearance(QObject *parent, const KPluginMetaData &data);

    int theme() const;
    void setTheme(int theme);

    QColor accentColor() const;
    bool customAccent() const;
    Q_INVOKABLE void setAccent(const QColor &color);
    Q_INVOKABLE void resetAccent();

    int glass() const;
    void setGlass(int level);
    int windowClarity() const;
    void setWindowClarity(int clarity);
    bool menuBarBackground() const;
    void setMenuBarBackground(bool shown);

    bool reducedMotion() const;
    void setReducedMotion(bool reduced);
    QString widgetStyle() const;
    void setWidgetStyle(const QString &style);
    QString iconStyle() const;
    void setIconStyle(const QString &style);

    QString powerProfile() const;
    QStringList powerProfiles() const;
    void setPowerProfile(const QString &profile);

    int dockSize() const;
    void setDockSize(int size);
    QString dockPosition() const;
    void setDockPosition(const QString &position);
    bool dockMagnification() const;
    void setDockMagnification(bool on);
    bool dockAutoHide() const;
    void setDockAutoHide(bool on);
    bool dockRecents() const;
    void setDockRecents(bool on);
    bool dockHideForMaximized() const;
    void setDockHideForMaximized(bool on);
    bool notch() const;
    void setNotch(bool on);
    bool notchCharacter() const;
    void setNotchCharacter(bool on);
    bool notchHello() const;
    void setNotchHello(bool on);
    bool dockMinimizeToApp() const;
    QVariantMap dock() const;
    Q_INVOKABLE void setDock(const QString &key, const QVariant &value);
    QString minimizeEffect() const;
    void setMinimizeEffect(const QString &effect);
    void setDockMinimizeToApp(bool on);
    bool screenSaver() const;
    void setScreenSaver(bool on);
    int screenSaverMinutes() const;
    void setScreenSaverMinutes(int minutes);
    QString screenSaverScene() const;
    void setScreenSaverScene(const QString &scene);
    QVariantList screenSaverScenes() const;
    bool songLyrics() const;
    void setSongLyrics(bool on);

    Q_INVOKABLE void previewScreenSaver();

public Q_SLOTS:
    void load() override;

Q_SIGNALS:
    void themeChanged();
    void accentColorChanged();
    void glassChanged();
    void reducedMotionChanged();
    void widgetStyleChanged();
    void iconStyleChanged();
    void powerProfileChanged();
    void dockChanged();
    void screenSaverChanged();
    void songLyricsChanged();

private:
    void readPower();
    void readDock();
    void writeDock(const char *key, const QVariant &value);
    void readScreenSaver();
    void writeScreenSaver(const char *key, const QVariant &value);
    void callKWinEffects(const QString &method, const QString &effect = QString());
    void syncTerminal();

    KSharedConfigPtr m_globals;
    KSharedConfigPtr m_kwin;
    KSharedConfigPtr m_dock;
    KSharedConfigPtr m_saver;

    int m_theme = 1;
    QColor m_accent;
    int m_glass = 2;
    int m_windowClarity = 50;
    bool m_menuBarBackground = false;
    bool m_reducedMotion = false;
    QString m_widgetStyle = QStringLiteral("clear");
    QString m_iconStyle = QStringLiteral("default");
    QString m_powerService;
    QString m_powerPath;
    QString m_powerProfile;
    QStringList m_powerProfiles;
    int m_dockSize = 1;
    QString m_dockPosition = QStringLiteral("bottom");
    bool m_dockMagnification = true;
    bool m_dockAutoHide = false;
    bool m_dockRecents = true;
    bool m_dockHideForMaximized = true;
    bool m_notch = true;
    bool m_notchCharacter = true;
    bool m_notchHello = true;
    bool m_dockMinimizeToApp = false;
    QString m_minimizeEffect = QStringLiteral("genie");
    bool m_screenSaver = true;
    int m_screenSaverMinutes = 3;
    QString m_screenSaverScene;
    QVariantList m_screenSaverScenes;
    bool m_songLyrics = true;
};
