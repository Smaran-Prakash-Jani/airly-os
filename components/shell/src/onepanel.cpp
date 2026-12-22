// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "onepanel.h"

#include <QList>
#include <QPointer>

namespace
{
// Every panel of the process, whichever widget (and QML engine) it belongs to.
QList<OnePanel *> s_panels;
}

OnePanel::OnePanel(QObject *parent)
    : QObject(parent)
{
    s_panels.append(this);
}

OnePanel::~OnePanel()
{
    s_panels.removeOne(this);
}

bool OnePanel::isOpen() const
{
    return m_open;
}

void OnePanel::setOpen(bool open)
{
    if (open == m_open) {
        return;
    }
    m_open = open;
    Q_EMIT openChanged();
    if (open && closeOthers()) {
        Q_EMIT tookOver();
    }
}

bool OnePanel::closeOthers()
{
    // Closing one can remove another (a widget taken off the menu bar), so each is looked at anew.
    QList<QPointer<OnePanel>> others;
    for (OnePanel *panel : std::as_const(s_panels)) {
        if (panel != this && panel->m_open) {
            others.append(panel);
        }
    }
    for (const QPointer<OnePanel> &panel : std::as_const(others)) {
        if (panel) {
            Q_EMIT panel->dismissed();
        }
    }
    return !others.isEmpty();
}
