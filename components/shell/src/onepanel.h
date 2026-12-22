// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#pragma once

#include <QObject>
#include <QtQmlIntegration/qqmlintegration.h>

/// One panel at a time, like on a Mac: Control Centre, Notification Centre and the menus of the
/// menu bar each keep one of these, with `open` following the panel. As one opens, `dismissed`
/// tells every other open one to close. They are separate widgets in one process (plasmashell)
/// that don't know each other, and waiting for the keyboard to leave a panel isn't enough: a
/// panel can lose it late, or never.
class OnePanel : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool open READ isOpen WRITE setOpen NOTIFY openChanged)

public:
    explicit OnePanel(QObject *parent = nullptr);
    ~OnePanel() override;

    bool isOpen() const;
    void setOpen(bool open);

Q_SIGNALS:
    void openChanged();
    /// Another panel opened: close this one.
    void dismissed();

private:
    bool m_open = false;
};
