// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#pragma once

#include <QObject>
#include <QtQmlIntegration/qqmlintegration.h>

/// Which of the shell's own windows has the keyboard: the desktop, a popup or menu (opened from
/// the menu bar, say), or none of them. Opening a popup takes the keyboard from the app in front,
/// so to the window list no app is in front while it's open. The menu bar keeps the app in front
/// until the desktop itself is clicked, like on a Mac, instead of switching to "Desktop".
class FocusWatch : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    /// One of the shell's popups or menus has the keyboard.
    Q_PROPERTY(bool popupFocused READ popupFocused NOTIFY popupFocusedChanged)
    /// The desktop (behind all windows) has the keyboard: it was clicked.
    Q_PROPERTY(bool desktopFocused READ desktopFocused NOTIFY desktopFocusedChanged)

public:
    explicit FocusWatch(QObject *parent = nullptr);

    bool popupFocused() const;
    bool desktopFocused() const;

Q_SIGNALS:
    void popupFocusedChanged();
    void desktopFocusedChanged();

private:
    void update();

    bool m_popupFocused = false;
    bool m_desktopFocused = false;
};
