// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#pragma once

#include <QObject>
#include <QtQmlIntegration/qqmlintegration.h>

/// Which of the shell's own windows has the keyboard: a popup or menu (opened from the menu bar,
/// say) or none. Opening one takes the keyboard from the app in front, so to the window list no
/// app is in front while it's open; the menu bar uses this to keep the app's name meanwhile
/// instead of switching to "Desktop".
class FocusWatch : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    /// One of the shell's popups or menus has the keyboard.
    Q_PROPERTY(bool popupFocused READ popupFocused NOTIFY popupFocusedChanged)

public:
    explicit FocusWatch(QObject *parent = nullptr);

    bool popupFocused() const;

Q_SIGNALS:
    void popupFocusedChanged();

private:
    void update();

    bool m_popupFocused = false;
};
