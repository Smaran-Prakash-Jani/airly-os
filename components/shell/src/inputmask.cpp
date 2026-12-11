// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "inputmask.h"

#include <QRegion>

InputMask::InputMask(QObject *parent)
    : QObject(parent)
{
}

QWindow *InputMask::window() const
{
    return m_window;
}

void InputMask::setWindow(QWindow *window)
{
    if (window == m_window) {
        return;
    }
    m_window = window;
    apply();
    Q_EMIT windowChanged();
}

QRectF InputMask::rect() const
{
    return m_rect;
}

void InputMask::setRect(const QRectF &rect)
{
    if (rect == m_rect) {
        return;
    }
    m_rect = rect;
    apply();
    Q_EMIT rectChanged();
}

void InputMask::apply()
{
    if (!m_window) {
        return;
    }
    // An empty mask means no mask at all (the whole window takes the pointer), so "none of it" is
    // a single pixel in the window's top-left corner.
    const QRect area = m_rect.toAlignedRect();
    m_window->setMask(area.isEmpty() ? QRegion(0, 0, 1, 1) : QRegion(area));
}
