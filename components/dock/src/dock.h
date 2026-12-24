// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#pragma once

#include <QVariantList>

#include <KConfigWatcher>

class QTimer;
#include <KSharedConfig>
#include <QDBusMessage>
#include <QHash>
#include <QObject>
#include <QRectF>
#include <QStringList>
#include <QUrl>
#include <QVariantMap>
#include <QWindow>
#include <QtQmlIntegration>

class KDirWatch;
class QDBusServiceWatcher;

/**
 * The dock's settings, and what QML cannot do itself: window regions, starting apps, the Trash,
 * Open at Login, app badges and the shortcut that hides the dock.
 *
 * Settings live in airlydockrc ([General]); System Settings writes them and the dock follows
 * changes immediately through KConfigWatcher.
 */
class Dock : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_CLASSINFO("D-Bus Interface", "org.airlyos.Dock")

    Q_PROPERTY(int iconSize READ iconSize NOTIFY settingsChanged)
    Q_PROPERTY(bool magnification READ magnification NOTIFY settingsChanged)
    Q_PROPERTY(int magnifiedSize READ magnifiedSize NOTIFY settingsChanged)
    Q_PROPERTY(QString position READ position NOTIFY settingsChanged)
    Q_PROPERTY(bool autoHide READ autoHide WRITE setAutoHide NOTIFY settingsChanged)
    /// The dock hides, and windows use its room, while a window on this Space is maximised.
    Q_PROPERTY(bool hideForMaximized READ hideForMaximized NOTIFY settingsChanged)
    /// KWin script airly-fullscreen brought the menu bar over a full-screen window: the dock
    /// shows that window's title bar under it, like a Mac. titleBarTop is the menu bar's height.
    Q_PROPERTY(bool titleBarShown READ titleBarShown NOTIFY titleBarShownChanged)
    Q_PROPERTY(int titleBarTop READ titleBarTop NOTIFY titleBarShownChanged)
    /// Up to three recently used apps that are not kept in the dock get their own section.
    Q_PROPERTY(bool showRecents READ showRecents NOTIFY settingsChanged)
    /// Minimised windows go into their app's icon instead of beside the Trash.
    Q_PROPERTY(bool minimizeToApp READ minimizeToApp NOTIFY settingsChanged)
    /// How the Downloads stack opens: "auto" (fan for a few items, else grid), "fan" or "grid".
    Q_PROPERTY(QString stackView READ stackView WRITE setStackView NOTIFY settingsChanged)
    Q_PROPERTY(QStringList launchers READ launchers WRITE setLaunchers NOTIFY launchersChanged)
    /// Recently used apps, newest first: maps with url, name and icon.
    Q_PROPERTY(QVariantList recentApps READ recentApps NOTIFY recentAppsChanged)
    Q_PROPERTY(QUrl downloadsUrl READ downloadsUrl CONSTANT)
    Q_PROPERTY(bool trashFull READ trashFull NOTIFY trashFullChanged)
    /// True for a moment after the icon theme changed: icons bound with
    /// `source: Dock.iconsResetting ? "" : name` load again from the new theme.
    Q_PROPERTY(bool iconsResetting READ iconsResetting NOTIFY iconsResettingChanged)
    /// App icons in the Clear look (kdeglobals [Airly] IconStyle "clear"): the dock and Launchpad
    /// draw every icon in greys, as the core apps' own Clear icons are.
    Q_PROPERTY(bool clearIcons READ clearIcons NOTIFY iconsResettingChanged)
    /// Changes whenever any app's badge changes; read badges with badge().
    Q_PROPERTY(int badgeRevision READ badgeRevision NOTIFY badgesChanged)
    /// The notch at the top centre of the screen (what's playing, the date, the shelf) is shown.
    Q_PROPERTY(bool notch READ notch NOTIFY settingsChanged)
    /// Files kept on the notch's shelf, to drag somewhere else later.
    Q_PROPERTY(QList<QUrl> shelf READ shelf WRITE setShelf NOTIFY shelfChanged)
    /// The notch's tasks, in order: maps with text and done.
    Q_PROPERTY(QVariantList tasks READ tasks NOTIFY tasksChanged)
    /// The notch's little dot-matrix face lives in the tab while nothing else shows there.
    Q_PROPERTY(bool notchCharacter READ notchCharacter NOTIFY settingsChanged)
    /// The face's eyes and their colour (org.airlyos.shell NotchFace knows them by name).
    Q_PROPERTY(QString notchEyes READ notchEyes NOTIFY settingsChanged)
    Q_PROPERTY(QString notchEyeColor READ notchEyeColor NOTIFY settingsChanged)
    /// A red light and a timer in the notch while an app uses the microphone or a camera.
    Q_PROPERTY(bool notchRecording READ notchRecording NOTIFY settingsChanged)
    /// The notch writes "hello" when a session starts.
    Q_PROPERTY(bool notchHello READ notchHello NOTIFY settingsChanged)
    /// Icons bounce while their app starts (General LaunchBounce).
    Q_PROPERTY(bool launchBounce READ launchBounce NOTIFY settingsChanged)
    /// A dot under each open app (General ShowIndicators).
    Q_PROPERTY(bool showIndicators READ showIndicators NOTIFY settingsChanged)
    /// Only open apps in the dock: kept apps show only while open (General OpenAppsOnly).
    Q_PROPERTY(bool openAppsOnly READ openAppsOnly NOTIFY settingsChanged)
    /// Apps whose windows are all minimised show faded (General DimHidden).
    Q_PROPERTY(bool dimHidden READ dimHidden NOTIFY settingsChanged)
    /// The dock's glass: "glass" (the default), "frosted", "tinted" (the accent colour) or "clear".
    Q_PROPERTY(QString style READ style NOTIFY settingsChanged)
    /// Launchpad at the start of the dock and the Downloads stack at its end.
    Q_PROPERTY(bool showLaunchpad READ showLaunchpad NOTIFY settingsChanged)
    Q_PROPERTY(bool showDownloads READ showDownloads NOTIFY settingsChanged)
    /// How tall the menu bar at the top of the screen is (Plasma's top panel), in logical
    /// pixels; 0 while unknown. The notch is exactly this tall, so it never reaches into the
    /// windows below the menu bar.
    Q_PROPERTY(int menuBarHeight READ menuBarHeight NOTIFY menuBarHeightChanged)

public:
    explicit Dock(QObject *parent = nullptr);

    int iconSize() const;
    bool magnification() const;
    int magnifiedSize() const;
    QString position() const;
    bool autoHide() const;
    void setAutoHide(bool on);
    bool hideForMaximized() const;
    bool titleBarShown() const;
    int titleBarTop() const;
    bool showRecents() const;
    bool minimizeToApp() const;
    QString stackView() const;
    void setStackView(const QString &view);
    QStringList launchers() const;
    void setLaunchers(const QStringList &launchers);
    QVariantList recentApps() const;
    QUrl downloadsUrl() const;
    bool trashFull() const;
    int badgeRevision() const;
    bool notch() const;
    int menuBarHeight() const;
    QList<QUrl> shelf() const;
    void setShelf(const QList<QUrl> &files);
    QVariantList tasks() const;
    bool notchCharacter() const;
    bool notchHello() const;
    QString notchEyes() const;
    QString notchEyeColor() const;
    bool notchRecording() const;
    bool launchBounce() const;
    bool showIndicators() const;
    bool openAppsOnly() const;
    bool dimHidden() const;
    QString style() const;
    bool showLaunchpad() const;
    bool showDownloads() const;
    // Whether a real display is there (without one Qt has a nameless stand-in).
    Q_INVOKABLE bool hasDisplay() const;
    Q_INVOKABLE void addTask(const QString &text);
    Q_INVOKABLE void setTaskDone(int index, bool done);
    Q_INVOKABLE void removeTask(int index);
    Q_INVOKABLE void clearDoneTasks();
    /// True the first time it is asked in a login (the notch's "hello"); false after, also when the
    /// dock restarts.
    Q_INVOKABLE bool claimHello();

    /// An ordinary notification, for when the notch isn't there to say it.
    Q_INVOKABLE void notify(const QString &icon, const QString &title, const QString &text);

    /// Airly Glass is drawn behind this rounded rectangle of the window (empty rect: none).
    Q_INVOKABLE void setGlassRegion(QWindow *window, const QRectF &rect, qreal radius);
    /// Only this part of the window takes pointer input; the rest passes through to windows below.
    Q_INVOKABLE void setInputRegion(QWindow *window, const QRectF &rect);

    /// Saves a new icon size (dragging the dock's divider); the magnified size keeps its ratio.
    Q_INVOKABLE void setIconSize(int size);

    /// Name and icon of an app given as "applications:<desktop file>".
    Q_INVOKABLE QVariantMap appInfo(const QString &launcherUrl) const;
    /// Starts an app given as "applications:<desktop file>", optionally opening files with it.
    Q_INVOKABLE void launch(const QString &launcherUrl, const QList<QUrl> &urls = {});
    /// Remembers an app that was just quit, for the recent apps section.
    Q_INVOKABLE void noteRecent(const QString &launcherUrl);
    Q_INVOKABLE void forgetRecent(const QString &launcherUrl);

    Q_INVOKABLE bool isAutostart(const QString &launcherUrl) const;
    Q_INVOKABLE void setAutostart(const QString &launcherUrl, bool on);

    Q_INVOKABLE void moveToTrash(const QList<QUrl> &urls);
    Q_INVOKABLE void emptyTrash();

    /// Icon name for a file, from its type.
    Q_INVOKABLE QString iconForFile(const QUrl &url) const;
    // The icon for one of the shell's own windows, the settings of a widget ("Weather Settings"):
    // the widget's icon, not Plasma's logo (the shell's). Empty if the title names no widget.
    Q_INVOKABLE QString shellWindowIcon(const QString &title) const;
    Q_INVOKABLE bool isImage(const QUrl &url) const;

    /// Badge of an app: count, countVisible, progress, progressVisible and urgent.
    Q_INVOKABLE QVariantMap badge(const QString &launcherUrl) const;

    /// Sends files to a phone with KDE Connect (its device picker), like AirDrop.
    Q_INVOKABLE void shareToPhone(const QList<QUrl> &urls);

    /// Shows these windows side by side (KWin's window view), like App Exposé.
    Q_INVOKABLE void showWindows(const QVariantList &windowIds);

    bool iconsResetting() const
    {
        return m_iconsResetting;
    }
    bool clearIcons() const
    {
        return m_clearIcons;
    }
    /// The icon theme changed: draw every icon again.
    void reloadIcons();

public Q_SLOTS:
    // Over D-Bus (org.airlyos.Dock, /Dock).
    Q_SCRIPTABLE void showTitleBar(int top);
    Q_SCRIPTABLE void hideTitleBar();
    Q_SCRIPTABLE void toggleLaunchpad();
    /// The notch's tasks as JSON ([{"text": ..., "done": ...}]), and ticking one off, for
    /// Notification Centre's Tasks widget.
    Q_SCRIPTABLE QString tasksJson() const;
    Q_SCRIPTABLE void markTask(int index, bool done);

Q_SIGNALS:
    void iconsResettingChanged();
    void titleBarShownChanged();
    void settingsChanged();
    void launchersChanged();
    void recentAppsChanged();
    void trashFullChanged();
    void badgesChanged();
    void shelfChanged();
    void tasksChanged();
    void menuBarHeightChanged();
    /// Launchpad should open, or close if it is open.
    void launchpadRequested();
    /// Plasma's on-screen messages (org.kde.osdService), shown in the notch: a level (volume,
    /// brightness...) or a line of text ("Performance Mode").
    void osdLevel(const QString &icon, int value, int maximum, const QString &text);
    void osdMessage(const QString &icon, const QString &text);

private Q_SLOTS:
    void onOsdProgress(const QString &icon, int value, int maximum, const QString &text);
    void onOsdText(const QString &icon, const QString &text);
    void onLauncherEntryUpdate(const QString &appUri, const QVariantMap &properties, const QDBusMessage &message);

private:
    void readIconStyle();
    bool m_iconsResetting = false;
    bool m_clearIcons = false;
    KConfigGroup group() const;
    void writeSetting(const char *key, const QVariant &value);
    void updateTrash();
    void setupShortcut();
    void readMenuBarHeight();

    KSharedConfig::Ptr m_config;
    KConfigWatcher::Ptr m_watcher;
    KDirWatch *m_trashWatch = nullptr;
    QString m_trashFiles;
    bool m_trashFull = false;
    int m_menuBarHeight = 0;
    void writeTasks(const QVariantList &tasks);
    mutable QList<QPair<QString, QString>> m_widgets; // name, icon of each installed widget, longest name first
    QTimer *m_menuBarRead = nullptr;

    // Badges sent by apps over com.canonical.Unity.LauncherEntry, by desktop file name, and which
    // D-Bus connection sent each, so they go when the app quits.
    QHash<QString, QVariantMap> m_badges;
    QHash<QString, QString> m_badgeSenders;
    QDBusServiceWatcher *m_badgeWatcher = nullptr;
    int m_badgeRevision = 0;
    bool m_titleBarShown = false;
    int m_titleBarTop = 0;
};
