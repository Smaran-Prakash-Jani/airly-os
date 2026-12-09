// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

import QtQuick
import org.vanguard.screensaver

// One snow window on every screen while the screen saver shows; none otherwise.
QtObject {
    property Instantiator windows: Instantiator {
        active: Saver.active
        model: Qt.application.screens
        delegate: SnowWindow {}
    }
}
