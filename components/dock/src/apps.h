// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#pragma once

#include <KService>
#include <QAbstractListModel>
#include <QtQmlIntegration>

/**
 * Every installed application, sorted by name, for Launchpad. Typing into `query` narrows the
 * list to apps whose name, description or keywords match. Follows installs and removals.
 */
class Apps : public QAbstractListModel
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(QString query READ query WRITE setQuery NOTIFY queryChanged)
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)

public:
    enum Role {
        NameRole = Qt::UserRole + 1,
        IconRole,
        StorageIdRole,
    };
    Q_ENUM(Role)

    explicit Apps(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString query() const;
    void setQuery(const QString &query);

    /// Name and icon of the app at `row` of the current (filtered) list, for paged views.
    Q_INVOKABLE QVariantMap at(int row) const;
    /// Starts the app at `row` of the current (filtered) list.
    Q_INVOKABLE void launch(int row);

Q_SIGNALS:
    void queryChanged();
    void countChanged();

private:
    void reload();
    void applyQuery();

    KService::List m_all;
    KService::List m_shown;
    QString m_query;
};
