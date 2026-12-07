// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// Alt+Q quits the app in front, like Command-Q on a Mac: every window of that app is asked to
// close, so apps can still offer to save unsaved work. The key can be changed in System
// Settings, Keyboard, Shortcuts, under KWin.

function appOf(window) {
    return window.desktopFileName || window.resourceClass;
}

function quitFrontApp() {
    const front = workspace.activeWindow;
    if (!front || front.specialWindow || !appOf(front)) {
        return;
    }
    const app = appOf(front);
    workspace.windowList()
        .filter(window => appOf(window) === app && window.closeable && (window.normalWindow || window.dialog))
        .forEach(window => window.closeWindow());
}

registerShortcut("Vanguard Quit App", "Quit the App in Front", "Alt+Q", quitFrontApp);
