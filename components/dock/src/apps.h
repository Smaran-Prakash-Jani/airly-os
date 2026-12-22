// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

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
    /// Goes up with every change of the list, also when the count stays the same.
    Q_PROPERTY(int revision READ revision NOTIFY countChanged)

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

    /// Reads the installed apps again. Launchpad does so as it opens: word of an install can be missed.
    Q_INVOKABLE void reload();
    /// Name, icon and storage id of the app at `row` of the current (filtered) list, for paged views.
    /// `revision` is there for bindings: naming it makes them read again when the list changes.
    Q_INVOKABLE QVariantMap at(int row, int revision) const;
    int revision() const;
    /// Starts the app with this storage id: the one shown under the pointer, whatever its place in
    /// the list is by now.
    Q_INVOKABLE void launch(const QString &storageId);

Q_SIGNALS:
    void queryChanged();
    void countChanged();

private:
    void applyQuery();

    KService::List m_all;
    KService::List m_shown;
    QString m_query;
    int m_revision = 0;
};
