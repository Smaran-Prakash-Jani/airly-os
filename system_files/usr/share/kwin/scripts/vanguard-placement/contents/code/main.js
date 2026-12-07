// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// Opens windows in the middle of the screen, like a Mac.
//
// KWin centres a window with the first size the app gives it, but many apps then grow to the
// size they had last time, from the top-left corner, so the window lands low and to the right.
// This centres each new window at its real size, and keeps it centred if the app is still
// growing it during the first moments. Another window of an app that already has one open is
// cascaded from that app's front window instead, like new Finder or TextEdit windows. It lets go
// as soon as the window moves for any other reason (the user drags it, it is maximised or tiled),
// so later resizes behave as usual. Dialogs, full-screen windows and Plasma's own panels are left
// to KWin.

const settleTime = 1500; // milliseconds
const cascadeStep = 28;  // pixels right and down, about one title bar

function appOf(window) {
    return window.desktopFileName || window.resourceClass;
}

function onCurrentDesktop(window) {
    const current = workspace.currentDesktop;
    return window.onAllDesktops || window.desktops.some(desktop => desktop.id === current.id);
}

// The front window of the same app on this desktop, if the app already has one open.
function frontWindowOf(window) {
    const stack = workspace.stackingOrder;
    for (let i = stack.length - 1; i >= 0; --i) {
        const other = stack[i];
        if (other !== window && other.normalWindow && !other.minimized && appOf(other) === appOf(window) && onCurrentDesktop(other)) {
            return other;
        }
    }
    return null;
}

function clamp(value, low, high) {
    return Math.round(Math.max(low, Math.min(value, high)));
}

// Moves the window so its centre is at `centre`, kept inside the area for windows.
function moveCentre(window, centre) {
    const frame = window.frameGeometry;
    const area = workspace.clientArea(KWin.PlacementArea, window);
    const x = clamp(centre.x - frame.width / 2, area.x, area.x + area.width - frame.width);
    const y = clamp(centre.y - frame.height / 2, area.y, area.y + area.height - frame.height);
    if (x !== frame.x || y !== frame.y) {
        window.frameGeometry = { x: x, y: y, width: frame.width, height: frame.height };
    }
    return { x: x, y: y };
}

function place(window) {
    if (!window.normalWindow || window.transient || window.fullScreen || window.skipTaskbar) {
        return;
    }
    const frame = window.frameGeometry;
    const front = frontWindowOf(window);
    if (front) {
        // An app growing its window keeps the top-left corner, so a cascaded window stays put.
        const corner = front.frameGeometry;
        moveCentre(window, { x: corner.x + cascadeStep + frame.width / 2, y: corner.y + cascadeStep + frame.height / 2 });
        return;
    }
    const area = workspace.clientArea(KWin.PlacementArea, window);
    const centre = { x: area.x + area.width / 2, y: area.y + area.height / 2 };
    let corner = moveCentre(window, centre);

    // While the app settles into its size, an app resizing its own window keeps the top-left
    // corner where it was; anything else moving the window ends the settling.
    const timer = new QTimer();
    function settle() {
        const now = window.frameGeometry;
        if (Math.abs(now.x - corner.x) > 1 || Math.abs(now.y - corner.y) > 1) {
            stop();
            return;
        }
        corner = moveCentre(window, centre);
    }
    function stop() {
        timer.stop();
        timer.timeout.disconnect(stop);
        // A window closed while settling has no signals left to disconnect.
        if (window.frameGeometryChanged) {
            window.frameGeometryChanged.disconnect(settle);
            window.interactiveMoveResizeStarted.disconnect(stop);
        }
    }
    window.frameGeometryChanged.connect(settle);
    window.interactiveMoveResizeStarted.connect(stop);
    timer.singleShot = true;
    timer.interval = settleTime;
    timer.timeout.connect(stop);
    timer.start();
}

workspace.windowAdded.connect(place);
