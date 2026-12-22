// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Says when the battery runs low: once at 20 % and once at 10 %, and again only after it has been
// charged. At 5 % Plasma's own warning comes (it also says the computer is about to sleep).

import QtQuick
import org.kde.plasma.private.battery
import org.kde.plasma.private.batterymonitor as BatteryMonitor

Item {
    id: low

    /// The charge fell to a new level worth a warning; `percent` is what is left.
    signal warn(int percent)

    readonly property int percent: Math.round(battery.percent)
    readonly property bool draining: battery.hasInternalBatteries && !battery.pluggedIn && percent > 0
    readonly property bool canSave: profiles.isPowerProfileDaemonInstalled && profiles.activeProfile !== "power-saver"
        && profiles.profiles.indexOf("power-saver") >= 0
    property int warnedAt: 101 // the level last warned about

    function savePower() {
        profiles.setProfile("power-saver")
    }
    function check() {
        if (battery.pluggedIn || percent > 22) {
            warnedAt = 101
            return
        }
        const level = percent <= 10 ? 10 : percent <= 20 ? 20 : 101
        if (draining && level < warnedAt) {
            warnedAt = level
            if (percent > 5) {
                low.warn(percent)
            }
        }
    }
    onPercentChanged: settle.restart()
    onDrainingChanged: settle.restart()

    // The charge and the power adapter are reported one after the other: looked at together.
    Timer {
        id: settle
        interval: 1500
        running: true
        onTriggered: low.check()
    }
    BatteryControlModel { id: battery }
    BatteryMonitor.PowerProfilesControl {
        id: profiles
        isSilent: true
    }
}
