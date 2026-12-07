// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#pragma once

#include <KDecoration3/Decoration>
#include <QVariantList>

namespace KDecoration3
{
class DecorationButtonGroup;
}

namespace Vanguard
{
/**
 * A Vanguard window frame: a title bar in the window's own colour with traffic-light buttons and
 * a centred title, rounded corners (KWin clips the window to them), a hairline outline and a soft
 * shadow. In "shadow" style (windows that draw their own title bar) only the corners, outline and
 * shadow are added.
 */
class Decoration : public KDecoration3::Decoration
{
    Q_OBJECT

public:
    explicit Decoration(QObject *parent = nullptr, const QVariantList &args = QVariantList());
    ~Decoration() override;

    bool init() override;
    void paint(QPainter *painter, const QRectF &repaintArea) override;

    /// True while the pointer is over the buttons; all three then show their symbols, as on a Mac.
    bool buttonsHovered() const;
    /// True while Alt is held over the frame: the green button then fills instead of full screen.
    bool altHeld() const;
    /// Light or dark, judged from the title bar colour.
    bool isDark() const;
    QColor titleBarColor() const;

protected:
    void hoverMoveEvent(QHoverEvent *event) override;
    void hoverLeaveEvent(QHoverEvent *event) override;

private:
    bool titled() const;
    bool cornersRounded() const;
    qreal titleBarHeight() const;
    void updateLayout();
    void updateButtons();
    void updateShadow();
    void setButtonsHovered(bool hovered);
    QRectF buttonsArea() const;

    KDecoration3::DecorationButtonGroup *m_left = nullptr;
    KDecoration3::DecorationButtonGroup *m_right = nullptr;
    bool m_buttonsHovered = false;
    bool m_altHeld = false;
};
}
