// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

// The menu bar and full screen, moving like a Mac's.
//
// - Going into a full-screen Space (KWin script airly-fullscreen makes one per full-screen app,
//   its name ending in an invisible mark), the menu bar slides up out of the way while the screen
//   slides over; coming back to a desktop, it slides down again. (While the screen slides, KWin
//   draws the menu bar over everything, so without this it stayed over the app for a moment.)
// - Over a full-screen app, the script brings the menu bar back by keeping the window below for a
//   while (see showMenuBar there): the menu bar then slides down from the top edge instead of
//   appearing at once. Before the window comes back over it, the script asks for "Airly Menu Bar
//   Hide" and waits while it slides up.

"use strict";

const spaceMark = "\u200b";

var menuBarEffect = {
    duration: animationTime(220),
    away: [],      // animation ids: menu bars held up out of sight while the screen slides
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
            const frame = w.geometry;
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
        menuBarEffect.releaseAway();
        menuBarEffect.stopHiding(screenName);
        menuBarEffect.barsOn(screenName).forEach(function (bar) {
            animate({
                window: bar,
                duration: menuBarEffect.duration,
                animations: [{
                    type: Effect.Translation,
                    from: { value1: 0, value2: -bar.geometry.height },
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
                        to: { value1: 0, value2: -bar.geometry.height },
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

    allBars: function () {
        return effects.stackingOrder.filter(function (w) {
            if (!w.dock || !w.screen) {
                return false;
            }
            const screen = w.screen.geometry;
            const frame = w.geometry;
            return Math.abs(frame.y - screen.y) < 2 && frame.height < screen.height / 4;
        });
    },

    releaseAway: function () {
        menuBarEffect.away.forEach(function (id) {
            cancel(id);
        });
        menuBarEffect.away = [];
    },

    desktopChanged: function (oldDesktop, newDesktop) {
        const intoSpace = !!newDesktop && newDesktop.name.endsWith(spaceMark);
        const fromSpace = !!oldDesktop && oldDesktop.name.endsWith(spaceMark);
        if (intoSpace) {
            if (menuBarEffect.away.length > 0) {
                return;
            }
            menuBarEffect.allBars().forEach(function (bar) {
                menuBarEffect.away.push(set({
                    window: bar,
                    duration: menuBarEffect.duration,
                    animations: [{
                        type: Effect.Translation,
                        from: { value1: 0, value2: 0 },
                        to: { value1: 0, value2: -bar.geometry.height },
                        curve: QEasingCurve.InCubic
                    }]
                }));
            });
            // Put back once the slide is over (or when the menu bar is brought over the app, or
            // on the way out of the Space); until then it is out of sight either way.
        } else if (fromSpace) {
            menuBarEffect.releaseAway();
            menuBarEffect.allBars().forEach(function (bar) {
                animate({
                    window: bar,
                    duration: menuBarEffect.duration,
                    animations: [{
                        type: Effect.Translation,
                        from: { value1: 0, value2: -bar.geometry.height },
                        to: { value1: 0, value2: 0 },
                        curve: QEasingCurve.OutCubic
                    }]
                });
            });
        }
        menuBarEffect.update();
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
        // KWin 6.8 doesn't pass desktop switches on to scripted effects, so the switch is noticed
        // when the slide starts (or the stacking changes) and the current desktop is another one.
        menuBarEffect.lastDesktop = effects.currentDesktop;
        const noticeSwitch = function () {
            const now = effects.currentDesktop;
            const before = menuBarEffect.lastDesktop;
            if (now && (!before || now.id !== before.id)) {
                menuBarEffect.lastDesktop = now;
                menuBarEffect.desktopChanged(before, now);
            }
        };
        effects.hasActiveFullScreenEffectChanged.connect(function () {
            if (effects.hasActiveFullScreenEffect) {
                noticeSwitch();
            } else {
                // The slide is over: the bars go back to their place, under the full-screen app.
                menuBarEffect.releaseAway();
            }
        });
        effects.stackingOrderChanged.connect(noticeSwitch);
        registerShortcut("Airly Menu Bar Hide", "Slide the menu bar up over a full-screen app", "",
                         menuBarEffect.slideOut);
        registerShortcut("Airly Menu Bar Show", "Slide the menu bar down over a full-screen app again", "",
                         menuBarEffect.slideBackIn);
        menuBarEffect.revealed = menuBarEffect.revealedNow();
    }
};

menuBarEffect.init();
