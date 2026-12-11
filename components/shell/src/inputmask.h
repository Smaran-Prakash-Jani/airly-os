// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#pragma once

#include <QObject>
#include <QPointer>
#include <QRectF>
#include <QWindow>
#include <QtQmlIntegration/qqmlintegration.h>

/// Only part of a window takes the pointer: clicks anywhere else in it go through to what is
/// below, as if the window weren't there. For see-through windows that stay on screen at one
/// size while what they show comes and goes (the notification banners, say): changing the
/// size of a shown layer window is unreliable, a mask is not.
class InputMask : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QWindow *window READ window WRITE setWindow NOTIFY windowChanged)
    /// The part that takes the pointer, in the window's coordinates. Empty: none of it.
    Q_PROPERTY(QRectF rect READ rect WRITE setRect NOTIFY rectChanged)

public:
    explicit InputMask(QObject *parent = nullptr);

    QWindow *window() const;
    void setWindow(QWindow *window);
    QRectF rect() const;
    void setRect(const QRectF &rect);

Q_SIGNALS:
    void windowChanged();
    void rectChanged();

private:
    void apply();

    QPointer<QWindow> m_window;
    QRectF m_rect;
};
