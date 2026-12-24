// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "dock.h"

#include <KDirWatch>
#include <KGlobalAccel>
#include <KIO/ApplicationLauncherJob>
#include <KIO/CopyJob>
#include <KIO/EmptyTrashJob>
#include <KPluginMetaData>
#include <KService>
#include <KWindowEffects>
#include <QAction>
#include <QDBusConnection>
#include <QDBusPendingCall>
#include <QDBusServiceWatcher>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QIcon>
#include <QJsonDocument>
#include <QJsonArray>
#include <QMimeDatabase>
#include <QPainterPath>
#include <QProcess>
#include <QRegion>
#include <QRegularExpression>
#include <QScreen>
#include <QStandardPaths>
#include <QTimer>
#include <QWindow>
#include <algorithm>
#include <cmath>

using namespace Qt::StringLiterals;

namespace
{
constexpr int MinIconSize = 32;
constexpr int MaxIconSize = 128;
constexpr int RecentsKept = 6; // the dock shows the first three not kept in the dock or open

QRegion roundedRegion(const QRectF &rect, qreal radius)
{
    QPainterPath path;
    path.addRoundedRect(rect, radius, radius);
    return QRegion(path.toFillPolygon().toPolygon());
}

/// "applications:firefox.desktop" (or a path to a .desktop file) -> "firefox.desktop".
QString storageIdOf(const QString &launcherUrl)
{
    const QUrl url(launcherUrl);
    if (url.scheme() == "applications"_L1) {
        return url.path();
    }
    if (url.isLocalFile() && url.path().endsWith(".desktop"_L1)) {
        return url.fileName();
    }
    return {};
}

KService::Ptr serviceOf(const QString &launcherUrl)
{
    const QString id = storageIdOf(launcherUrl);
    return id.isEmpty() ? KService::Ptr() : KService::serviceByStorageId(id);
}

QString autostartPath(const QString &storageId)
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/autostart/"_L1 + storageId;
}
}

bool Dock::hasDisplay() const
{
    const QList<QScreen *> screens = QGuiApplication::screens();
    return std::any_of(screens.cbegin(), screens.cend(), [](const QScreen *screen) {
        return !screen->name().isEmpty();
    });
}

Dock::Dock(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(u"airlydockrc"_s))
    , m_watcher(KConfigWatcher::create(m_config))
{
    readIconStyle();
    // Plasma's on-screen messages, for the notch to show (Notch.qml). Plasma sends them out with
    // every display, from whichever service runs the shell.
    QDBusConnection::sessionBus().connect(QString(), u"/org/kde/osdService"_s, u"org.kde.osdService"_s, u"osdProgress"_s, this,
                                          SLOT(onOsdProgress(QString,int,int,QString)));
    QDBusConnection::sessionBus().connect(QString(), u"/org/kde/osdService"_s, u"org.kde.osdService"_s, u"osdText"_s, this,
                                          SLOT(onOsdText(QString,QString)));

    connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &changed, const QByteArrayList &names) {
        if (changed.name() == "Shelf"_L1) {
            Q_EMIT shelfChanged();
            return;
        }
        if (changed.name() == "Tasks"_L1) {
            Q_EMIT tasksChanged();
            return;
        }
        if (changed.name() != "General"_L1) {
            return;
        }
        if (names.contains("Launchers")) {
            Q_EMIT launchersChanged();
        }
        if (names.contains("RecentApps")) {
            Q_EMIT recentAppsChanged();
        }
        Q_EMIT settingsChanged();
    });

    // The Trash shows full or empty. Only the home Trash is watched; that is where nearly
    // everything goes.
    m_trashFiles = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/Trash/files"_L1;
    // Made now if missing (as the Trash itself would), so the watch sees the first file go in.
    QDir().mkpath(m_trashFiles);
    QDir().mkpath(QFileInfo(m_trashFiles).absolutePath() + "/info"_L1);
    m_trashWatch = new KDirWatch(this);
    m_trashWatch->addDir(m_trashFiles);
    connect(m_trashWatch, &KDirWatch::dirty, this, &Dock::updateTrash);
    connect(m_trashWatch, &KDirWatch::created, this, &Dock::updateTrash);
    connect(m_trashWatch, &KDirWatch::deleted, this, &Dock::updateTrash);
    updateTrash();

    // The menu bar's height, for the notch: from Plasma's own settings for the top panel, read
    // again whenever Plasma saves them (a moment later, as it writes them in more than one go).
    m_menuBarRead = new QTimer(this);
    m_menuBarRead->setSingleShot(true);
    m_menuBarRead->setInterval(250);
    connect(m_menuBarRead, &QTimer::timeout, this, &Dock::readMenuBarHeight);
    auto *shellWatch = new KDirWatch(this);
    const QString configDir = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    shellWatch->addFile(configDir + "/plasmashellrc"_L1);
    shellWatch->addFile(configDir + "/plasma-org.kde.plasma.desktop-appletsrc"_L1);
    for (auto signal : {&KDirWatch::dirty, &KDirWatch::created}) {
        connect(shellWatch, signal, m_menuBarRead, qOverload<>(&QTimer::start));
    }
    readMenuBarHeight();

    // Badges and progress that apps publish for their launcher (Unity LauncherEntry), as Plasma's
    // task manager reads them: unread counts, download progress, urgent requests.
    QDBusConnection bus = QDBusConnection::sessionBus();
    bus.connect(QString(), QString(), u"com.canonical.Unity.LauncherEntry"_s, u"Update"_s, this,
                SLOT(onLauncherEntryUpdate(QString, QVariantMap, QDBusMessage)));
    m_badgeWatcher = new QDBusServiceWatcher(this);
    m_badgeWatcher->setConnection(bus);
    m_badgeWatcher->setWatchMode(QDBusServiceWatcher::WatchForUnregistration);
    connect(m_badgeWatcher, &QDBusServiceWatcher::serviceUnregistered, this, [this](const QString &service) {
        bool changed = false;
        for (auto it = m_badgeSenders.begin(); it != m_badgeSenders.end();) {
            if (it.value() == service) {
                m_badges.remove(it.key());
                it = m_badgeSenders.erase(it);
                changed = true;
            } else {
                ++it;
            }
        }
        m_badgeWatcher->removeWatchedService(service);
        if (changed) {
            ++m_badgeRevision;
            Q_EMIT badgesChanged();
        }
    });

    setupShortcut();

    // KWin script airly-fullscreen and the trackpad gestures reach the dock here.
    bus.registerObject(u"/Dock"_s, this, QDBusConnection::ExportScriptableSlots);
    bus.registerService(u"org.airlyos.Dock"_s);
}

KConfigGroup Dock::group() const
{
    return m_config->group(u"General"_s);
}

void Dock::writeSetting(const char *key, const QVariant &value)
{
    KConfigGroup general = group();
    general.writeEntry(key, value, KConfig::Notify);
    m_config->sync();
}

int Dock::iconSize() const
{
    return std::clamp(group().readEntry("IconSize", 56), MinIconSize, MaxIconSize);
}

bool Dock::magnification() const
{
    return group().readEntry("Magnification", true);
}

int Dock::magnifiedSize() const
{
    return std::clamp(group().readEntry("MagnifiedSize", 88), iconSize(), MaxIconSize);
}

QString Dock::position() const
{
    const QString position = group().readEntry("Position", u"bottom"_s);
    return (position == "left"_L1 || position == "right"_L1) ? position : u"bottom"_s;
}

bool Dock::autoHide() const
{
    return group().readEntry("AutoHide", false);
}

void Dock::setAutoHide(bool on)
{
    if (on == autoHide()) {
        return;
    }
    writeSetting("AutoHide", on);
    Q_EMIT settingsChanged();
}

bool Dock::hideForMaximized() const
{
    return group().readEntry("HideForMaximized", true);
}

bool Dock::notch() const
{
    return group().readEntry("Notch", true);
}

int Dock::menuBarHeight() const
{
    return m_menuBarHeight;
}

void Dock::readMenuBarHeight()
{
    // The top panel is the containment with plugin org.kde.panel at location 3 (the top edge);
    // its thickness is kept in plasmashellrc under [PlasmaViews][Panel <id>].
    const KSharedConfig::Ptr applets = KSharedConfig::openConfig(u"plasma-org.kde.plasma.desktop-appletsrc"_s, KConfig::SimpleConfig);
    const KSharedConfig::Ptr shell = KSharedConfig::openConfig(u"plasmashellrc"_s, KConfig::SimpleConfig);
    applets->reparseConfiguration();
    shell->reparseConfiguration();
    int height = 0;
    const KConfigGroup containments = applets->group(u"Containments"_s);
    const QStringList ids = containments.groupList();
    for (const QString &id : ids) {
        const KConfigGroup containment = containments.group(id);
        if (containment.readEntry("plugin", QString()) != "org.kde.panel"_L1 || containment.readEntry("location", 0) != 3) {
            continue;
        }
        const KConfigGroup view = shell->group(u"PlasmaViews"_s).group(u"Panel "_s + id);
        int thickness = view.group(u"Defaults"_s).readEntry("thickness", 0);
        if (thickness <= 0) {
            thickness = view.readEntry("thickness", 0);
        }
        if (thickness > 0) {
            height = thickness;
            break;
        }
    }
    if (height != m_menuBarHeight) {
        m_menuBarHeight = height;
        Q_EMIT menuBarHeightChanged();
    }
}

QList<QUrl> Dock::shelf() const
{
    QList<QUrl> files;
    const QStringList entries = m_config->group(u"Shelf"_s).readEntry("Files", QStringList());
    for (const QString &entry : entries) {
        const QUrl url(entry);
        // Files moved or deleted since are dropped from the shelf.
        if (url.isValid() && (!url.isLocalFile() || QFileInfo::exists(url.toLocalFile()))) {
            files.append(url);
        }
    }
    return files;
}

void Dock::setShelf(const QList<QUrl> &files)
{
    QStringList entries;
    for (const QUrl &url : files) {
        if (url.isValid() && !entries.contains(url.toString())) {
            entries.append(url.toString());
        }
    }
    KConfigGroup shelfGroup = m_config->group(u"Shelf"_s);
    shelfGroup.writeEntry("Files", entries, KConfig::Notify);
    m_config->sync();
    Q_EMIT shelfChanged();
}

// The notch's tasks: [Tasks] Items in airlydockrc, one entry each, "1\t" or "0\t" (done or not)
// and the text.
QVariantList Dock::tasks() const
{
    QVariantList tasks;
    const QStringList entries = m_config->group(u"Tasks"_s).readEntry("Items", QStringList());
    for (const QString &entry : entries) {
        const bool done = entry.startsWith(u"1\t"_s);
        const QString text = entry.section(u'\t', 1);
        if (!text.isEmpty()) {
            tasks.append(QVariantMap{{u"text"_s, text}, {u"done"_s, done}});
        }
    }
    return tasks;
}

void Dock::writeTasks(const QVariantList &tasks)
{
    QStringList entries;
    for (const QVariant &task : tasks) {
        const QVariantMap map = task.toMap();
        const QString text = map.value(u"text"_s).toString().simplified();
        if (!text.isEmpty()) {
            entries.append((map.value(u"done"_s).toBool() ? u"1\t"_s : u"0\t"_s) + text);
        }
    }
    KConfigGroup group = m_config->group(u"Tasks"_s);
    group.writeEntry("Items", entries, KConfig::Notify);
    m_config->sync();
    Q_EMIT tasksChanged();
}

void Dock::addTask(const QString &text)
{
    if (text.simplified().isEmpty()) {
        return;
    }
    QVariantList list = tasks();
    list.append(QVariantMap{{u"text"_s, text}, {u"done"_s, false}});
    writeTasks(list);
}

void Dock::setTaskDone(int index, bool done)
{
    QVariantList list = tasks();
    if (index < 0 || index >= list.size()) {
        return;
    }
    QVariantMap task = list.at(index).toMap();
    task[u"done"_s] = done;
    list[index] = task;
    writeTasks(list);
}

void Dock::removeTask(int index)
{
    QVariantList list = tasks();
    if (index >= 0 && index < list.size()) {
        list.removeAt(index);
        writeTasks(list);
    }
}

void Dock::clearDoneTasks()
{
    QVariantList list = tasks();
    list.erase(std::remove_if(list.begin(), list.end(), [](const QVariant &task) {
                   return task.toMap().value(u"done"_s).toBool();
               }),
               list.end());
    writeTasks(list);
}

QString Dock::tasksJson() const
{
    return QString::fromUtf8(QJsonDocument(QJsonArray::fromVariantList(tasks())).toJson(QJsonDocument::Compact));
}

void Dock::markTask(int index, bool done)
{
    setTaskDone(index, done);
}

bool Dock::notchCharacter() const
{
    return group().readEntry("NotchCharacter", true);
}

QString Dock::notchEyes() const
{
    return group().readEntry("NotchEyes", u"classic"_s);
}

QString Dock::notchEyeColor() const
{
    return group().readEntry("NotchEyeColor", u"white"_s);
}

bool Dock::notchRecording() const
{
    return group().readEntry("NotchRecording", true);
}

bool Dock::notchHello() const
{
    return group().readEntry("NotchHello", true);
}

bool Dock::launchBounce() const
{
    return group().readEntry("LaunchBounce", true);
}

bool Dock::showIndicators() const
{
    return group().readEntry("ShowIndicators", true);
}

bool Dock::openAppsOnly() const
{
    return group().readEntry("OpenAppsOnly", false);
}

bool Dock::dimHidden() const
{
    return group().readEntry("DimHidden", false);
}

QString Dock::style() const
{
    static const QStringList styles = {u"glass"_s, u"frosted"_s, u"tinted"_s, u"clear"_s};
    const QString style = group().readEntry("Style", styles.first());
    return styles.contains(style) ? style : styles.first();
}

bool Dock::showLaunchpad() const
{
    return group().readEntry("ShowLaunchpad", true);
}

bool Dock::showDownloads() const
{
    return group().readEntry("ShowDownloads", true);
}

bool Dock::claimHello()
{
    // A mark in the session's runtime folder, which goes when the user logs out.
    const QString runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    if (runtime.isEmpty()) {
        return false;
    }
    QFile mark(runtime + u"/airly-notch-hello"_s);
    if (mark.exists()) {
        return false;
    }
    return mark.open(QIODevice::WriteOnly) && notchHello();
}

void Dock::notify(const QString &icon, const QString &title, const QString &text)
{
    QDBusMessage call = QDBusMessage::createMethodCall(u"org.freedesktop.Notifications"_s, u"/org/freedesktop/Notifications"_s,
                                                       u"org.freedesktop.Notifications"_s, u"Notify"_s);
    call << u"Battery"_s << uint(0) << icon << title << text << QStringList() << QVariantMap{{u"urgency"_s, QVariant::fromValue(uchar(2))}} << -1;
    QDBusConnection::sessionBus().asyncCall(call);
}

void Dock::shareToPhone(const QList<QUrl> &urls)
{
    // KDE Connect's handler asks which device and sends the file, one file per call.
    for (const QUrl &url : urls) {
        QProcess::startDetached(u"kdeconnect-handler"_s, {url.toString()});
    }
}

bool Dock::titleBarShown() const
{
    return m_titleBarShown;
}

int Dock::titleBarTop() const
{
    return m_titleBarTop;
}

void Dock::showTitleBar(int top)
{
    if (!m_titleBarShown || top != m_titleBarTop) {
        m_titleBarShown = true;
        m_titleBarTop = std::max(0, top);
        Q_EMIT titleBarShownChanged();
    }
}

void Dock::hideTitleBar()
{
    if (m_titleBarShown) {
        m_titleBarShown = false;
        Q_EMIT titleBarShownChanged();
    }
}

void Dock::toggleLaunchpad()
{
    Q_EMIT launchpadRequested();
}

bool Dock::showRecents() const
{
    return group().readEntry("ShowRecents", true);
}

bool Dock::minimizeToApp() const
{
    return group().readEntry("MinimizeToApp", false);
}

QString Dock::stackView() const
{
    const QString view = group().readEntry("DownloadsView", u"auto"_s);
    return (view == "fan"_L1 || view == "grid"_L1) ? view : u"auto"_s;
}

void Dock::setStackView(const QString &view)
{
    if (view == stackView()) {
        return;
    }
    writeSetting("DownloadsView", view);
    Q_EMIT settingsChanged();
}

void Dock::setIconSize(int size)
{
    size = std::clamp(size, MinIconSize, MaxIconSize);
    const qreal ratio = qreal(magnifiedSize()) / iconSize();
    const int magnified = std::clamp(int(std::lround(size * ratio)), size, MaxIconSize);
    KConfigGroup general = group();
    general.writeEntry("MagnifiedSize", magnified, KConfig::Notify);
    general.writeEntry("IconSize", size, KConfig::Notify);
    m_config->sync();
    Q_EMIT settingsChanged();
}

QStringList Dock::launchers() const
{
    return group().readEntry("Launchers", QStringList());
}

void Dock::setLaunchers(const QStringList &launchers)
{
    if (launchers == this->launchers()) {
        return;
    }
    writeSetting("Launchers", launchers);
    Q_EMIT launchersChanged();
}

// Apps ////////////////////////////////////////////////////////////////////////

QVariantMap Dock::appInfo(const QString &launcherUrl) const
{
    const KService::Ptr service = serviceOf(launcherUrl);
    if (!service) {
        return {};
    }
    return {{u"url"_s, launcherUrl}, {u"name"_s, service->name()}, {u"icon"_s, service->icon()}};
}

void Dock::launch(const QString &launcherUrl, const QList<QUrl> &urls)
{
    const KService::Ptr service = serviceOf(launcherUrl);
    if (!service) {
        return;
    }
    auto *job = new KIO::ApplicationLauncherJob(service);
    job->setUrls(urls);
    job->start();
}

QVariantList Dock::recentApps() const
{
    QVariantList apps;
    const QStringList urls = group().readEntry("RecentApps", QStringList());
    for (const QString &url : urls) {
        const QVariantMap info = appInfo(url);
        if (!info.isEmpty()) {
            apps.append(info);
        }
    }
    return apps;
}

void Dock::noteRecent(const QString &launcherUrl)
{
    const KService::Ptr service = serviceOf(launcherUrl);
    if (!service || service->noDisplay()) {
        return;
    }
    const QString url = u"applications:"_s + service->storageId();
    QStringList urls = group().readEntry("RecentApps", QStringList());
    urls.removeAll(url);
    urls.prepend(url);
    while (urls.size() > RecentsKept) {
        urls.removeLast();
    }
    writeSetting("RecentApps", urls);
    Q_EMIT recentAppsChanged();
}

void Dock::forgetRecent(const QString &launcherUrl)
{
    QStringList urls = group().readEntry("RecentApps", QStringList());
    if (urls.removeAll(launcherUrl) > 0) {
        writeSetting("RecentApps", urls);
        Q_EMIT recentAppsChanged();
    }
}

bool Dock::isAutostart(const QString &launcherUrl) const
{
    const KService::Ptr service = serviceOf(launcherUrl);
    return service && QFile::exists(autostartPath(service->storageId()));
}

void Dock::setAutostart(const QString &launcherUrl, bool on)
{
    const KService::Ptr service = serviceOf(launcherUrl);
    if (!service) {
        return;
    }
    const QString path = autostartPath(service->storageId());
    if (!on) {
        QFile::remove(path);
        return;
    }
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile::remove(path);
    QFile::copy(service->entryPath(), path);
}

// Trash and files /////////////////////////////////////////////////////////////

bool Dock::trashFull() const
{
    return m_trashFull;
}

void Dock::updateTrash()
{
    const bool full = !QDir(m_trashFiles).isEmpty(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
    if (full != m_trashFull) {
        m_trashFull = full;
        Q_EMIT trashFullChanged();
    }
}

void Dock::moveToTrash(const QList<QUrl> &urls)
{
    if (!urls.isEmpty()) {
        KIO::trash(urls);
    }
}

void Dock::emptyTrash()
{
    KIO::emptyTrash();
}

QUrl Dock::downloadsUrl() const
{
    return QUrl::fromLocalFile(QStandardPaths::writableLocation(QStandardPaths::DownloadLocation));
}

QString Dock::iconForFile(const QUrl &url) const
{
    const QMimeType mime = QMimeDatabase().mimeTypeForUrl(url);
    const QString name = mime.iconName();
    return QIcon::hasThemeIcon(name) ? name : mime.genericIconName();
}

void Dock::onOsdProgress(const QString &icon, int value, int maximum, const QString &text)
{
    Q_EMIT osdLevel(icon, value, maximum, text);
}

void Dock::onOsdText(const QString &icon, const QString &text)
{
    Q_EMIT osdMessage(icon, text);
}

QString Dock::shellWindowIcon(const QString &title) const
{
    if (m_widgets.isEmpty()) {
        QList<KPluginMetaData> found = KPluginMetaData::findPlugins(u"plasma/applets"_s);
        const QStringList roots = QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, u"plasma/plasmoids"_s,
                                                            QStandardPaths::LocateDirectory);
        for (const QString &root : roots) {
            const QStringList ids = QDir(root).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
            for (const QString &id : ids) {
                const QString file = root + u'/' + id + u"/metadata.json"_s;
                if (QFile::exists(file)) {
                    found.append(KPluginMetaData::fromJsonFile(file));
                }
            }
        }
        for (const KPluginMetaData &widget : std::as_const(found)) {
            if (!widget.name().isEmpty() && !widget.iconName().isEmpty()) {
                m_widgets.append({widget.name(), widget.iconName()});
            }
        }
        std::sort(m_widgets.begin(), m_widgets.end(), [](const auto &a, const auto &b) {
            return a.first.size() > b.first.size();
        });
    }
    // "Weather Settings" in English; other languages put the name elsewhere in the title.
    for (const auto &[name, icon] : std::as_const(m_widgets)) {
        if (title.startsWith(name + u' ') || title == name) {
            return icon;
        }
    }
    for (const auto &[name, icon] : std::as_const(m_widgets)) {
        if (name.size() > 3 && title.contains(name)) {
            return icon;
        }
    }
    return {};
}

bool Dock::isImage(const QUrl &url) const
{
    return QMimeDatabase().mimeTypeForUrl(url).name().startsWith("image/"_L1);
}

// Badges //////////////////////////////////////////////////////////////////////

int Dock::badgeRevision() const
{
    return m_badgeRevision;
}

QVariantMap Dock::badge(const QString &launcherUrl) const
{
    const QString id = storageIdOf(launcherUrl);
    return id.isEmpty() ? QVariantMap() : m_badges.value(id);
}

void Dock::onLauncherEntryUpdate(const QString &appUri, const QVariantMap &properties, const QDBusMessage &message)
{
    // "application://firefox.desktop"
    QString id = appUri;
    id.remove(QRegularExpression(u"^application://"_s));
    if (id.isEmpty()) {
        return;
    }
    QVariantMap &badge = m_badges[id];
    static const QStringList keys = {u"count"_s, u"count-visible"_s, u"progress"_s, u"progress-visible"_s, u"urgent"_s};
    for (const QString &key : keys) {
        if (properties.contains(key)) {
            QString name = key;
            name.replace(u"-visible"_s, u"Visible"_s);
            badge.insert(name, properties.value(key));
        }
    }
    const QString sender = message.service();
    if (!sender.isEmpty()) {
        m_badgeSenders.insert(id, sender);
        m_badgeWatcher->addWatchedService(sender);
    }
    ++m_badgeRevision;
    Q_EMIT badgesChanged();
}

// Windows /////////////////////////////////////////////////////////////////////

void Dock::showWindows(const QVariantList &windowIds)
{
    QStringList ids;
    for (const QVariant &id : windowIds) {
        ids.append(id.toString());
    }
    if (ids.isEmpty()) {
        return;
    }
    QDBusMessage call = QDBusMessage::createMethodCall(u"org.kde.KWin.Effect.WindowView1"_s,
                                                       u"/org/kde/KWin/Effect/WindowView1"_s,
                                                       u"org.kde.KWin.Effect.WindowView1"_s,
                                                       u"activate"_s);
    call << ids;
    QDBusConnection::sessionBus().asyncCall(call);
}

void Dock::setGlassRegion(QWindow *window, const QRectF &rect, qreal radius)
{
    if (!window) {
        return;
    }
    if (rect.isEmpty()) {
        KWindowEffects::enableBlurBehind(window, false);
        return;
    }
    KWindowEffects::enableBlurBehind(window, true, roundedRegion(rect, radius));
}

void Dock::setInputRegion(QWindow *window, const QRectF &rect)
{
    if (window) {
        window->setMask(rect.toAlignedRect());
    }
}

// Option-Command-D on a Mac turns dock hiding on and off; here Meta+Alt+D. Changeable in System
// Settings, Keyboard, Shortcuts, under Airly Dock.
void Dock::setupShortcut()
{
    auto *action = new QAction(this);
    action->setObjectName(u"toggle-autohide"_s);
    action->setText(u"Turn Dock Hiding On or Off"_s);
    action->setProperty("componentName", u"airly-dock"_s);
    action->setProperty("componentDisplayName", u"Airly Dock"_s);
    const QList<QKeySequence> keys = {QKeySequence(Qt::META | Qt::ALT | Qt::Key_D)};
    KGlobalAccel::self()->setDefaultShortcut(action, keys);
    KGlobalAccel::self()->setShortcut(action, keys);
    connect(action, &QAction::triggered, this, [this] {
        setAutoHide(!autoHide());
    });

    // Launchpad, for a key of the user's choosing (F4 on a Mac) and the trackpad pinch.
    auto *launchpad = new QAction(this);
    launchpad->setObjectName(u"show-launchpad"_s);
    launchpad->setText(u"Show Launchpad"_s);
    launchpad->setProperty("componentName", u"airly-dock"_s);
    launchpad->setProperty("componentDisplayName", u"Airly Dock"_s);
    KGlobalAccel::self()->setDefaultShortcut(launchpad, {});
    KGlobalAccel::self()->setShortcut(launchpad, {});
    connect(launchpad, &QAction::triggered, this, &Dock::launchpadRequested);
}

void Dock::readIconStyle()
{
    const KSharedConfigPtr globals = KSharedConfig::openConfig(u"kdeglobals"_s);
    globals->reparseConfiguration();
    m_clearIcons = globals->group(u"Airly"_s).readEntry("IconStyle", QString()) == "clear"_L1;
}

void Dock::reloadIcons()
{
    readIconStyle();
    m_iconsResetting = true;
    Q_EMIT iconsResettingChanged();
    QTimer::singleShot(0, this, [this] {
        m_iconsResetting = false;
        Q_EMIT iconsResettingChanged();
    });
}
