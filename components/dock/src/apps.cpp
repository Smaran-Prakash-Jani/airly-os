// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "apps.h"

#include <KApplicationTrader>
#include <KIO/ApplicationLauncherJob>
#include <KSycoca>
#include <QCollator>

Apps::Apps(QObject *parent)
    : QAbstractListModel(parent)
{
    reload();
    connect(KSycoca::self(), &KSycoca::databaseChanged, this, &Apps::reload);
}

void Apps::reload()
{
    // Like on a Mac, the grid shows apps with windows: Launchpad itself, tools that run inside a
    // terminal (htop, nvtop...) and the developer and debugging tools below stay out of it, though
    // search still finds them. Entries meant for other desktops (NotShowIn=KDE) stay out too.
    static const QSet<QString> tools = {
        QStringLiteral("org.airlyos.launchpad"),
        QStringLiteral("org.kde.drkonqi.coredump.gui"),
        QStringLiteral("org.kde.kdebugsettings"),
        QStringLiteral("org.kde.kjournaldbrowser"),
        QStringLiteral("org.kde.kmenuedit"),
        QStringLiteral("org.kde.kdeconnect.nonplasma"),
        QStringLiteral("org.kde.kdeconnect.sms"),
        QStringLiteral("kvantummanager"),
    };
    KService::List found = KApplicationTrader::query([](const KService::Ptr &service) {
        return !service->noDisplay() && service->showOnCurrentPlatform() && service->showInCurrentDesktop()
            && !service->terminal() && !tools.contains(service->desktopEntryName());
    });
    QCollator collator;
    collator.setCaseSensitivity(Qt::CaseInsensitive);
    std::stable_sort(found.begin(), found.end(), [&collator](const KService::Ptr &a, const KService::Ptr &b) {
        return collator.compare(a->name(), b->name()) < 0;
    });
    // The same apps as before: the icons on screen stay as they are.
    const bool same = std::equal(found.cbegin(), found.cend(), m_all.cbegin(), m_all.cend(), [](const KService::Ptr &a, const KService::Ptr &b) {
        return a->storageId() == b->storageId() && a->name() == b->name() && a->icon() == b->icon();
    });
    m_all = found;
    if (!same || m_shown.isEmpty()) {
        applyQuery();
    }
}

void Apps::applyQuery()
{
    beginResetModel();
    m_shown.clear();
    const QString query = m_query.trimmed();
    for (const KService::Ptr &service : std::as_const(m_all)) {
        if (query.isEmpty() || service->name().contains(query, Qt::CaseInsensitive)
            || service->genericName().contains(query, Qt::CaseInsensitive)
            || service->keywords().join(QLatin1Char(' ')).contains(query, Qt::CaseInsensitive)) {
            m_shown.append(service);
        }
    }
    endResetModel();
    ++m_revision;
    Q_EMIT countChanged();
}

int Apps::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_shown.size();
}

QVariant Apps::data(const QModelIndex &index, int role) const
{
    if (!checkIndex(index, CheckIndexOption::IndexIsValid | CheckIndexOption::ParentIsInvalid)) {
        return {};
    }
    const KService::Ptr &service = m_shown.at(index.row());
    switch (role) {
    case NameRole:
        return service->name();
    case IconRole:
        return service->icon();
    case StorageIdRole:
        return service->storageId();
    default:
        return {};
    }
}

QHash<int, QByteArray> Apps::roleNames() const
{
    return {{NameRole, "name"}, {IconRole, "iconName"}, {StorageIdRole, "storageId"}};
}

QString Apps::query() const
{
    return m_query;
}

void Apps::setQuery(const QString &query)
{
    if (query == m_query) {
        return;
    }
    m_query = query;
    applyQuery();
    Q_EMIT queryChanged();
}

int Apps::revision() const
{
    return m_revision;
}

QVariantMap Apps::at(int row, int) const
{
    if (row < 0 || row >= m_shown.size()) {
        return {};
    }
    const KService::Ptr &service = m_shown.at(row);
    return {{QStringLiteral("name"), service->name()}, {QStringLiteral("iconName"), service->icon()}, {QStringLiteral("storageId"), service->storageId()}};
}

void Apps::launch(const QString &storageId)
{
    const auto it = std::find_if(m_all.cbegin(), m_all.cend(), [&storageId](const KService::Ptr &service) {
        return service->storageId() == storageId;
    });
    if (storageId.isEmpty() || it == m_all.cend()) {
        return;
    }
    auto *job = new KIO::ApplicationLauncherJob(*it);
    job->start();
}
