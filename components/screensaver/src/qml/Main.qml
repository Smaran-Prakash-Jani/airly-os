// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

import QtQuick
import org.airlyos.screensaver

// One screen saver window on every screen while the screen saver shows; none otherwise.
QtObject {
    property Instantiator windows: Instantiator {
        active: Saver.active
        model: Qt.application.screens
        delegate: SaverWindow {}
    }
}
