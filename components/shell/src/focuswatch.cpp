// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "focuswatch.h"

#include <QGuiApplication>
#include <QWindow>

FocusWatch::FocusWatch(QObject *parent)
    : QObject(parent)
{
    connect(qGuiApp, &QGuiApplication::focusWindowChanged, this, &FocusWatch::update);
    update();
}

bool FocusWatch::popupFocused() const
{
    return m_popupFocused;
}

void FocusWatch::update()
{
    const QWindow *window = QGuiApplication::focusWindow();
    // Menus are popup windows; the widgets' popups (Control Centre, the calendar...) are Plasma's
    // own popup and dialog windows. The desktop and the panels themselves are neither.
    const bool popup = window
        && (window->type() == Qt::Popup || window->inherits("PlasmaQuick::PopupPlasmaWindow") || window->inherits("PlasmaQuick::Dialog"));
    if (popup != m_popupFocused) {
        m_popupFocused = popup;
        Q_EMIT popupFocusedChanged();
    }
}
