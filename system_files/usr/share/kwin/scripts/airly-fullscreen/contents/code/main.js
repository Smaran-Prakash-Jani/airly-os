// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Full screen like a Mac.
//
// - A window that goes full screen (the green button, Ctrl+Meta+F, or the app itself, such as a
//   video) moves into a Space of its own: a new desktop right after the one it was on. Like on a
//   Mac, the window grows to fill the screen where it is while the desktop behind it slides away;
//   leaving full screen, it shrinks back while its desktop slides in again, and the full-screen
//   desktop is removed.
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
// How long the screen takes to slide between Spaces (KWin's Slide, a spring that comes to rest
// after about 0.95 s), with a little to spare. For that long a window going into or out of full
// screen is on every Space, so the slide leaves it where it is and only the desktop behind it
// moves; then it is put on its own Space. Any sooner and the window jumped by the few pixels the
// slide still had to go, or the slide was cut off (removing a Space ends it).
const slideTime = 1100;

const spaces = new Map(); // window id -> { window, home: desktop id, space: desktop id }
const settling = new Map(); // window id -> { timer, then }: what to do once the slide is over

// After the slide, `then` runs for the window.
function afterSlide(window, then) {
    finishSlide(window);
    const key = keyOf(window);
    const timer = new QTimer();
    timer.singleShot = true;
    timer.interval = slideTime;
    const pending = { timer: timer, then: then };
    timer.timeout.connect(() => {
        if (settling.get(key) === pending) {
            settling.delete(key);
            if (!window.deleted) {
                then();
            }
        }
    });
    settling.set(key, pending);
    timer.start();
}

// Does now what was waiting for the slide (the window went in or out of full screen again).
function finishSlide(window) {
    const key = keyOf(window);
    const pending = settling.get(key);
    if (pending) {
        pending.timer.stop();
        settling.delete(key);
        pending.then();
    }
}

function stopSettling(window) {
    const pending = settling.get(keyOf(window));
    if (pending) {
        pending.timer.stop();
        settling.delete(keyOf(window));
    }
}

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
    finishSlide(window);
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
    // On every Space while the screen slides, so it grows in place instead of sliding in.
    window.onAllDesktops = true;
    workspace.currentDesktop = space;
    workspace.activeWindow = window;
    afterSlide(window, () => {
        const entry = spaces.get(key);
        const desktop = entry ? desktopById(entry.space) : null;
        if (window.fullScreen && desktop) {
            window.desktops = [desktop];
        }
    });
}

function leave(window, closing) {
    const key = keyOf(window);
    const entry = spaces.get(key);
    if (!entry) {
        return;
    }
    finishSlide(window);
    spaces.delete(key);
    const space = desktopById(entry.space);
    const home = desktopById(entry.home) || workspace.desktops[0];
    if (closing) {
        if (space && workspace.currentDesktop.id === space.id) {
            workspace.currentDesktop = home;
        }
        removeIfEmpty(entry.space, window);
        return;
    }
    const sliding = space && workspace.currentDesktop.id === space.id;
    if (sliding) {
        // On every Space while its desktop slides back in, so it shrinks in place.
        window.onAllDesktops = true;
        workspace.currentDesktop = home;
    } else if (space && (window.onAllDesktops || isOn(window, space))) {
        window.desktops = [home];
    }
    workspace.activeWindow = window;
    const finish = () => {
        // Back on its own desktop (also when it is going full screen again: that starts there).
        const back = desktopById(entry.home) || workspace.desktops[0];
        if (window.onAllDesktops || (space && isOn(window, space))) {
            window.desktops = [back];
        }
        removeIfEmpty(entry.space, null);
    };
    if (sliding) {
        afterSlide(window, finish);
    } else {
        finish();
    }
}

// A Mac can't minimise a full-screen window. Here a minimise that still arrives (a keyboard
// shortcut) first takes the window out of full screen and back to its own Space, and then pours it
// into the dock there, where the dock is, instead of leaving an empty Space behind.
let pendingMinimize = null;
const minimizeTimer = new QTimer();
minimizeTimer.singleShot = true;
const minimizeFallback = 450; // if the app is slow to say it left full screen
const minimizeSoon = 40;      // it has left: the genie starts on one of the next frames
minimizeTimer.timeout.connect(() => {
    const window = pendingMinimize;
    pendingMinimize = null;
    if (window && !window.deleted && !window.fullScreen) {
        window.minimized = true;
    }
});

function watch(window) {
    window.minimizedChanged.connect(() => {
        followPointer();
        if (window.minimized && window.fullScreen) {
            window.minimized = false;
            hideMenuBar(true);
            // Before leaving, so the change to fullScreen below finds it.
            pendingMinimize = window;
            minimizeTimer.interval = minimizeFallback;
            minimizeTimer.start();
            window.fullScreen = false;
        }
    });
    window.fullScreenChanged.connect(() => {
        if (window.fullScreen) {
            enter(window);
        } else {
            hideMenuBar(true);
            leave(window, false);
            if (pendingMinimize === window) {
                minimizeTimer.interval = minimizeSoon;
                minimizeTimer.start();
            }
        }
        followPointer();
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

// The menu bar slides down and back up (KWin effect airly_menubar; the dock slides the title bar
// along). Going, the window comes back over it once it is up.
const slideUpTime = 220;
let hiding = null;        // the full-screen window waiting for the menu bar to slide up
const hideTimer = new QTimer();
hideTimer.singleShot = true;
hideTimer.interval = slideUpTime;
hideTimer.timeout.connect(() => {
    const window = hiding;
    hiding = null;
    if (window && !window.deleted) {
        window.keepBelow = false;
    }
});

function menuBarEffect(name) {
    callDBus("org.kde.kglobalaccel", "/component/kwin", "org.kde.kglobalaccel.Component",
             "invokeShortcut", name);
}

function finishHiding() {
    if (hiding) {
        hideTimer.stop();
        const window = hiding;
        hiding = null;
        if (!window.deleted) {
            window.keepBelow = false;
        }
    }
}

function showMenuBar() {
    const front = fullScreenFront();
    if (!front || lowered || !atTopEdge(front)) {
        return;
    }
    if (hiding === front) {
        // Back to the top edge while it was going up: it comes down again.
        hideTimer.stop();
        hiding = null;
        lowered = front;
        menuBarEffect("Airly Menu Bar Show");
    } else {
        finishHiding();
        lowered = front;
        lowered.keepBelow = true;
    }
    checkTimer.start();
    callDBus("org.airlyos.Dock", "/Dock", "org.airlyos.Dock", "showTitleBar",
             menuBarBottom(front) - front.output.geometry.y);
}

// `now`: no sliding up (the window leaves full screen, is minimised, or another app comes in).
function hideMenuBar(now) {
    checkTimer.stop();
    if (lowered) {
        const window = lowered;
        lowered = null;
        callDBus("org.airlyos.Dock", "/Dock", "org.airlyos.Dock", "hideTitleBar");
        if (now) {
            window.keepBelow = false;
        } else {
            hiding = window;
            menuBarEffect("Airly Menu Bar Hide");
            hideTimer.start();
        }
    }
    if (now) {
        finishHiding();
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

function pointerMoved() {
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
}

// The pointer is followed only while a full-screen window is in front: it can move a thousand
// times a second.
let following = false;
function followPointer() {
    const wanted = !!fullScreenFront();
    if (wanted === following) {
        return;
    }
    following = wanted;
    if (wanted) {
        workspace.cursorPosChanged.connect(pointerMoved);
    } else {
        workspace.cursorPosChanged.disconnect(pointerMoved);
        revealTimer.stop();
    }
}
followPointer();

// The user goes on to another Space while a window is still settling into its own: it is put there
// now, or it would come along.
workspace.currentDesktopChanged.connect(() => {
    for (const [key, entry] of spaces) {
        if (settling.has(key) && entry.window.fullScreen && workspace.currentDesktop.id !== entry.space) {
            finishSlide(entry.window);
        }
    }
});

workspace.windowActivated.connect(window => {
    followPointer();
    // Another app in front (from the dock, Command-Tab, a click on the menu bar's search): the
    // full-screen window goes back to its normal place once the menu bar is no longer needed.
    if (lowered && window && window !== lowered && !window.popupWindow && !window.appletPopup && !window.dock) {
        hideMenuBar(true);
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

registerShortcut("Airly Full Screen", "Enter or Leave Full Screen", "Ctrl+Meta+F", toggleFullScreen);

workspace.windowAdded.connect(watch);
workspace.windowRemoved.connect(window => {
    stopSettling(window);
    if (hiding === window) {
        hideTimer.stop();
        hiding = null;
    }
    if (lowered === window) {
        lowered = null;
        checkTimer.stop();
        callDBus("org.airlyos.Dock", "/Dock", "org.airlyos.Dock", "hideTitleBar");
    }
    leave(window, true);
});
workspace.windowList().forEach(watch);

// Spaces left behind by an earlier session or a crash.
workspace.desktops
    .filter(desktop => desktop.name.endsWith(spaceMark))
    .forEach(desktop => removeIfEmpty(desktop.id, null));
