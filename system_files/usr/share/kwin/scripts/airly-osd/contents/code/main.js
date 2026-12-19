// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// Plasma's on-screen display (volume, brightness, microphone, "Performance Mode"...).
//
// With the notch on the screen, the notch shows it: it drops down an island under its tab
// (components/dock, Notch.qml, which hears the same messages from Plasma), so Plasma's own popup
// is kept out of sight. Without the notch (turned off in Appearance, or hidden over a full-screen
// app), the popup shows like a Mac's, under the menu bar at the right edge of its screen, instead
// of low in the middle. Its look is components/osd; Plasma cannot position it itself, so KWin
// does it here.

const gap = 8;

// The notch: the dock's surface at the top centre of the screen, narrower than half of it (the
// title strip over full-screen apps is as wide as the screen).
function isNotch(window, output) {
    if (window.resourceClass !== "airly-dock" || window.hidden || window.output !== output) {
        return false;
    }
    const screen = workspace.clientArea(KWin.FullScreenArea, window);
    const frame = window.frameGeometry;
    return Math.abs(frame.y - screen.y) < 1 && frame.width < screen.width / 2
        && Math.abs(frame.x + frame.width / 2 - (screen.x + screen.width / 2)) < 2;
}

function notchShown(output) {
    return workspace.stackingOrder.some(window => isNotch(window, output));
}

function place(window) {
    if (notchShown(window.output)) {
        window.opacity = 0;
        return;
    }
    window.opacity = 1;
    const area = workspace.clientArea(KWin.PlacementArea, window);
    const frame = window.frameGeometry;
    const x = area.x + area.width - frame.width - gap;
    const y = area.y + gap;
    if (frame.x !== x || frame.y !== y) {
        window.frameGeometry = { x: x, y: y, width: frame.width, height: frame.height };
    }
}

function watch(window) {
    if (!window.onScreenDisplay) {
        return;
    }
    place(window);
    // The display grows or shrinks with its text.
    window.frameGeometryChanged.connect(() => place(window));
}

workspace.windowAdded.connect(watch);
workspace.windowList().forEach(watch);
