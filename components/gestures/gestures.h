/*
    The Vanguard OS Trackpad Gestures page: what each swipe and pinch with three, four or five
    fingers does. Saved in kwinrc (group Script-vanguard-gestures) for KWin script
    vanguard-gestures, which is restarted to pick up each change at once.

    SPDX-FileCopyrightText: 2026 Vanguard OS contributors
    SPDX-License-Identifier: GPL-3.0-or-later
*/

#pragma once

#include <KQuickConfigModule>
#include <KSharedConfig>

class VanguardGestures : public KQuickConfigModule
{
    Q_OBJECT

    /// Goes up with every change, so the page reads the choices again.
    Q_PROPERTY(int revision READ revision NOTIFY choicesChanged)
    /// True when every gesture does what it does out of the box.
    Q_PROPERTY(bool atDefaults READ atDefaults NOTIFY choicesChanged)

public:
    VanguardGestures(QObject *parent, const KPluginMetaData &data);

    int revision() const;
    bool atDefaults() const;

    /// The action for a gesture key such as "Swipe3Up" or "Pinch4In": an id like "overview".
    Q_INVOKABLE QString choice(const QString &key) const;
    Q_INVOKABLE void setChoice(const QString &key, const QString &action);
    Q_INVOKABLE void restoreDefaults();

    void load() override;

Q_SIGNALS:
    void choicesChanged();

private:
    void apply();

    KSharedConfig::Ptr m_kwin;
    int m_revision = 0;
};
