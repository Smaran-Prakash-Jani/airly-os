// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// Like a Mac, the on-screen display (volume, brightness, microphone...) appears under the menu
// bar at the right edge of the screen it is shown on, instead of low in the middle. Its look is
// components/osd; Plasma cannot position it itself, so KWin does it here.

const gap = 8;

function place(window) {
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
