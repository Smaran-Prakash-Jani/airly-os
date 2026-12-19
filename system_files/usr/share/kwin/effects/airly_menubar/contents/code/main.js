// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// The menu bar over a full-screen app, moving like a Mac's.
//
// KWin script airly-fullscreen brings the menu bar over a full-screen window by keeping that
// window below for a while (see showMenuBar there). This effect makes the menu bar slide down
// from the top edge when that happens, instead of appearing at once. Before the window comes back
// over it, the script asks for "Airly Menu Bar Hide" and waits while the menu bar slides up.

"use strict";

var menuBarEffect = {
    duration: animationTime(220),
    revealed: [],  // names of the screens where a full-screen window is held below the menu bar
    hiding: [],    // { window, id }: menu bars held up out of sight until the window covers them

    loadConfig: function () {
        menuBarEffect.duration = animationTime(220);
    },

    // The bars along the top edge of a screen (the menu bar), not the dock at the bottom.
    barsOn: function (screenName) {
        return effects.stackingOrder.filter(function (w) {
            if (!w.dock || !w.screen || w.screen.name !== screenName) {
                return false;
            }
            const screen = w.screen.geometry;
            const frame = w.frameGeometry;
            return Math.abs(frame.y - screen.y) < 2 && frame.height < screen.height / 4;
        });
    },

    revealedNow: function () {
        const names = [];
        effects.stackingOrder.forEach(function (w) {
            if (w.fullScreen && w.keepBelow && !w.minimized && w.onCurrentDesktop && w.screen
                    && names.indexOf(w.screen.name) < 0) {
                names.push(w.screen.name);
            }
        });
        return names;
    },

    stopHiding: function (screenName) {
        menuBarEffect.hiding = menuBarEffect.hiding.filter(function (entry) {
            if (screenName !== undefined && (!entry.window.screen || entry.window.screen.name !== screenName)) {
                return true;
            }
            cancel(entry.id);
            return false;
        });
    },

    slideIn: function (screenName) {
        menuBarEffect.stopHiding(screenName);
        menuBarEffect.barsOn(screenName).forEach(function (bar) {
            animate({
                window: bar,
                duration: menuBarEffect.duration,
                animations: [{
                    type: Effect.Translation,
                    from: { value1: 0, value2: -bar.frameGeometry.height },
                    to: { value1: 0, value2: 0 },
                    curve: QEasingCurve.OutCubic
                }]
            });
        });
    },

    slideOut: function () {
        menuBarEffect.revealed.forEach(function (screenName) {
            menuBarEffect.barsOn(screenName).forEach(function (bar) {
                // Stays up there until the full-screen window covers the bar again.
                const id = set({
                    window: bar,
                    duration: menuBarEffect.duration,
                    animations: [{
                        type: Effect.Translation,
                        from: { value1: 0, value2: 0 },
                        to: { value1: 0, value2: -bar.frameGeometry.height },
                        curve: QEasingCurve.InCubic
                    }]
                });
                menuBarEffect.hiding.push({ window: bar, id: id });
            });
        });
    },

    // Asked by the script again while the bar was going up: it comes back down.
    slideBackIn: function () {
        menuBarEffect.revealed.forEach(function (screenName) {
            if (menuBarEffect.hiding.some(function (entry) {
                return entry.window.screen && entry.window.screen.name === screenName;
            })) {
                menuBarEffect.slideIn(screenName);
            }
        });
    },

    update: function () {
        const now = menuBarEffect.revealedNow();
        now.forEach(function (screenName) {
            if (menuBarEffect.revealed.indexOf(screenName) < 0) {
                menuBarEffect.slideIn(screenName);
            }
        });
        menuBarEffect.revealed.forEach(function (screenName) {
            if (now.indexOf(screenName) < 0) {
                // Covered by the full-screen window again (or it went away): the bar is put
                // back where it belongs, out of sight under the window.
                menuBarEffect.stopHiding(screenName);
            }
        });
        menuBarEffect.revealed = now;
    },

    init: function () {
        effect.configChanged.connect(menuBarEffect.loadConfig);
        effects.stackingOrderChanged.connect(menuBarEffect.update);
        effects.windowClosed.connect(function (window) {
            menuBarEffect.hiding = menuBarEffect.hiding.filter(function (entry) {
                return entry.window !== window;
            });
        });
        effects.desktopChanged.connect(menuBarEffect.update);
        registerShortcut("Airly Menu Bar Hide", "Slide the menu bar up over a full-screen app", "",
                         menuBarEffect.slideOut);
        registerShortcut("Airly Menu Bar Show", "Slide the menu bar down over a full-screen app again", "",
                         menuBarEffect.slideBackIn);
        menuBarEffect.revealed = menuBarEffect.revealedNow();
    }
};

menuBarEffect.init();
