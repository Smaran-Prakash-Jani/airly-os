// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// Full screen like a Mac.
//
// - A window that goes full screen (the green button, Ctrl+Meta+F, or the app itself, such as a
//   video) moves into a Space of its own: a new desktop right after the one it was on, and the
//   screen slides over to it. Leaving full screen slides back and removes that desktop again.
//   Clicking the app in the dock, or Ctrl+Meta+Left/Right, moves between Spaces.
// - Resting the pointer on the top edge of a full-screen window brings the menu bar over it, with
//   the window's title bar and buttons under it (the dock draws those); both go again once the
//   pointer leaves them and the menus. The dock does the same at its own edge by itself.
// - Ctrl+Meta+F, Control-Command-F on a Mac, enters or leaves full screen. Windows that cannot go
//   full screen fill the screen instead.

const revealDelay = 250;  // milliseconds the pointer rests on the top edge
const checkEvery = 150;   // milliseconds between checks while the menu bar is shown
// The window's title bar comes down under the menu bar (drawn by the dock), this tall.
const titleBarHeight = 30;
// Full-screen Spaces end their name with this invisible mark, so ones left behind (after a crash)
// are known and removed when the script starts.
const spaceMark = "​";

const spaces = new Map(); // window id -> { window, home: desktop id, space: desktop id }

function keyOf(window) {
    return String(window.internalId);
}

function desktopById(id) {
    return workspace.desktops.find(desktop => desktop.id === id) || null;
}

function appName(window) {
    const caption = (window.caption || "").split(" — ").pop().trim();
    return caption || window.resourceClass || "Full Screen";
}

function isOn(window, desktop) {
    return !window.onAllDesktops && window.desktops.some(d => d.id === desktop.id);
}

// True when a window other than `except` is on the desktop.
function inUse(desktop, except) {
    const skip = except ? keyOf(except) : null;
    return workspace.windowList().some(w => keyOf(w) !== skip && (w.normalWindow || w.dialog) && isOn(w, desktop));
}

function removeIfEmpty(id, leaving) {
    const desktop = desktopById(id);
    if (desktop && workspace.desktops.length > 1 && !inUse(desktop, leaving)) {
        workspace.removeDesktop(desktop);
    }
}

function enter(window) {
    const key = keyOf(window);
    if (spaces.has(key) || !window.normalWindow || window.transient || window.onAllDesktops || window.desktops.length !== 1) {
        return;
    }
    const home = window.desktops[0];
    const index = workspace.desktops.findIndex(desktop => desktop.id === home.id);
    if (home.name.endsWith(spaceMark) && !inUse(home, window)) {
        // Already alone in a full-screen Space (KWin restarted): keep using it.
        const before = workspace.desktops[Math.max(0, index - 1)];
        spaces.set(key, { window: window, home: before.id, space: home.id });
        return;
    }
    const position = index + 1;
    workspace.createDesktop(position, appName(window) + spaceMark);
    const space = workspace.desktops[position];
    if (!space || space.id === home.id) {
        return;
    }
    spaces.set(key, { window: window, home: home.id, space: space.id });
    window.desktops = [space];
    workspace.currentDesktop = space;
    workspace.activeWindow = window;
}

function leave(window, closing) {
    const key = keyOf(window);
    const entry = spaces.get(key);
    if (!entry) {
        return;
    }
    spaces.delete(key);
    const space = desktopById(entry.space);
    const home = desktopById(entry.home) || workspace.desktops[0];
    if (!closing && space && isOn(window, space)) {
        window.desktops = [home];
    }
    if (space && workspace.currentDesktop.id === space.id) {
        workspace.currentDesktop = home;
    }
    if (!closing) {
        workspace.activeWindow = window;
    }
    removeIfEmpty(entry.space, closing ? window : null);
}

// A Mac can't minimise a full-screen window. Here a minimise that still arrives (a keyboard
// shortcut) first takes the window out of full screen and back to its own Space, and then pours it
// into the dock there, where the dock is, instead of leaving an empty Space behind.
let pendingMinimize = null;
const minimizeTimer = new QTimer();
minimizeTimer.singleShot = true;
minimizeTimer.interval = 450; // the slide back to the window's Space
minimizeTimer.timeout.connect(() => {
    const window = pendingMinimize;
    pendingMinimize = null;
    if (window && !window.deleted && !window.fullScreen) {
        window.minimized = true;
    }
});

function watch(window) {
    window.minimizedChanged.connect(() => {
        if (window.minimized && window.fullScreen) {
            window.minimized = false;
            hideMenuBar();
            window.fullScreen = false;
            pendingMinimize = window;
            minimizeTimer.start();
        }
    });
    window.fullScreenChanged.connect(() => {
        if (window.fullScreen) {
            enter(window);
        } else {
            hideMenuBar();
            leave(window, false);
        }
    });
    if (window.fullScreen) {
        enter(window);
    }
}

// Menu bar over a full-screen window ----------------------------------------------------------
// A full-screen window sits above the menu bar. While the menu bar is wanted, the window is kept
// below for a moment instead; nothing else is on its Space, so only the menu bar shows over it.

let lowered = null;       // the full-screen window kept below while the menu bar shows
const revealTimer = new QTimer();
revealTimer.singleShot = true;
revealTimer.interval = revealDelay;
const checkTimer = new QTimer();
checkTimer.interval = checkEvery;

function fullScreenFront() {
    const front = workspace.activeWindow;
    return front && front.fullScreen && !front.minimized ? front : null;
}

function atTopEdge(window) {
    const screen = window.output.geometry;
    const pos = workspace.cursorPos;
    return pos.x >= screen.x && pos.x < screen.x + screen.width && pos.y <= screen.y + 1;
}

// The bottom of the menu bar on the window's screen: where the area for windows starts.
function menuBarBottom(window) {
    return workspace.clientArea(KWin.MaximizeArea, window.output, workspace.currentDesktop).y;
}

function menusOpen() {
    return workspace.stackingOrder.some(w => (w.popupWindow || w.appletPopup) && !w.minimized);
}

function showMenuBar() {
    const front = fullScreenFront();
    if (!front || lowered || !atTopEdge(front)) {
        return;
    }
    lowered = front;
    lowered.keepBelow = true;
    checkTimer.start();
    callDBus("org.vanguard.Dock", "/Dock", "org.vanguard.Dock", "showTitleBar",
             menuBarBottom(front) - front.output.geometry.y);
}

function hideMenuBar() {
    checkTimer.stop();
    if (lowered) {
        const window = lowered;
        lowered = null;
        window.keepBelow = false;
        callDBus("org.vanguard.Dock", "/Dock", "org.vanguard.Dock", "hideTitleBar");
    }
}

revealTimer.timeout.connect(showMenuBar);
checkTimer.timeout.connect(() => {
    if (!lowered) {
        checkTimer.stop();
        return;
    }
    const pos = workspace.cursorPos;
    const screen = lowered.output.geometry;
    const onScreen = pos.x >= screen.x && pos.x < screen.x + screen.width;
    const below = pos.y > menuBarBottom(lowered) + titleBarHeight + 4;
    if (!lowered.fullScreen || lowered.minimized || (onScreen && below && !menusOpen()) || !onScreen) {
        hideMenuBar();
    }
});

workspace.cursorPosChanged.connect(() => {
    if (lowered) {
        return;
    }
    const front = fullScreenFront();
    if (front && atTopEdge(front)) {
        if (!revealTimer.active) {
            revealTimer.start();
        }
    } else if (revealTimer.active) {
        revealTimer.stop();
    }
});

workspace.windowActivated.connect(window => {
    // Another app in front (from the dock, Command-Tab, a click on the menu bar's search): the
    // full-screen window goes back to its normal place once the menu bar is no longer needed.
    if (lowered && window && window !== lowered && !window.popupWindow && !window.appletPopup && !window.dock) {
        hideMenuBar();
    }
});

// ---------------------------------------------------------------------------------------------

function toggleFullScreen() {
    const front = workspace.activeWindow;
    if (!front || front.specialWindow) {
        return;
    }
    if (front.fullScreenable) {
        front.fullScreen = !front.fullScreen;
    } else if (front.maximizable) {
        const area = workspace.clientArea(KWin.MaximizeArea, front);
        const frame = front.frameGeometry;
        const filled = frame.width >= area.width && frame.height >= area.height;
        front.setMaximize(!filled, !filled);
    }
}

registerShortcut("Vanguard Full Screen", "Enter or Leave Full Screen", "Ctrl+Meta+F", toggleFullScreen);

workspace.windowAdded.connect(watch);
workspace.windowRemoved.connect(window => {
    if (lowered === window) {
        lowered = null;
        checkTimer.stop();
        callDBus("org.vanguard.Dock", "/Dock", "org.vanguard.Dock", "hideTitleBar");
    }
    leave(window, true);
});
workspace.windowList().forEach(watch);

// Spaces left behind by an earlier session or a crash.
workspace.desktops
    .filter(desktop => desktop.name.endsWith(spaceMark))
    .forEach(desktop => removeIfEmpty(desktop.id, null));
