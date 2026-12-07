// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#pragma once

#include <KConfigWatcher>
#include <KSharedConfig>
#include <QObject>
#include <QRectF>
#include <QStringList>
#include <QWindow>
#include <QtQmlIntegration>

/**
 * The dock's settings and the window calls QML cannot make itself.
 *
 * Settings live in vanguarddockrc ([General]); System Settings writes them and the dock follows
 * changes immediately through KConfigWatcher.
 */
class Dock : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(int iconSize READ iconSize NOTIFY settingsChanged)
    Q_PROPERTY(bool magnification READ magnification NOTIFY settingsChanged)
    Q_PROPERTY(int magnifiedSize READ magnifiedSize NOTIFY settingsChanged)
    Q_PROPERTY(QString position READ position NOTIFY settingsChanged)
    Q_PROPERTY(bool autoHide READ autoHide NOTIFY settingsChanged)
    Q_PROPERTY(QStringList launchers READ launchers WRITE setLaunchers NOTIFY launchersChanged)

public:
    explicit Dock(QObject *parent = nullptr);

    int iconSize() const;
    bool magnification() const;
    int magnifiedSize() const;
    QString position() const;
    bool autoHide() const;
    QStringList launchers() const;
    void setLaunchers(const QStringList &launchers);

    /// Vanguard Glass is drawn behind this rounded rectangle of the window (empty rect: none).
    Q_INVOKABLE void setGlassRegion(QWindow *window, const QRectF &rect, qreal radius);
    /// Only this part of the window takes pointer input; the rest passes through to windows below.
    Q_INVOKABLE void setInputRegion(QWindow *window, const QRectF &rect);

Q_SIGNALS:
    void settingsChanged();
    void launchersChanged();
    /// Launchpad should open, or close if it is open.
    void launchpadRequested();

private:
    KConfigGroup group() const;

    KSharedConfig::Ptr m_config;
    KConfigWatcher::Ptr m_watcher;
};
