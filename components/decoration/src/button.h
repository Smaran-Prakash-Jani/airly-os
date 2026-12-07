// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#pragma once

#include <KDecoration3/DecorationButton>
#include <QVariantList>

namespace Vanguard
{
class Decoration;

/// A traffic-light button: close (red), minimise (yellow) or maximise (green).
class Button : public KDecoration3::DecorationButton
{
    Q_OBJECT

public:
    Button(KDecoration3::DecorationButtonType type, Decoration *decoration, QObject *parent = nullptr);
    /// Used by System Settings to preview buttons.
    Button(QObject *parent, const QVariantList &args);

    /// Makes the buttons Vanguard draws; other kinds are left out of the title bar.
    static KDecoration3::DecorationButton *create(KDecoration3::DecorationButtonType type, KDecoration3::Decoration *decoration, QObject *parent);

    void paint(QPainter *painter, const QRectF &repaintArea) override;

protected:
    void mouseReleaseEvent(QMouseEvent *event) override;

private:
    void paintGlyph(QPainter *painter, const QPointF &centre, const QColor &color) const;
    /// The green button: full screen, or with Alt (and with the other mouse buttons) KDE's maximise.
    void zoom(Qt::MouseButton button);

    bool m_altClick = false;
};
}
