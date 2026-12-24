// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS
// Airly Benchmark: moves only the windows the benchmark opened (the runner fills in their process ids and the number of steps).
const pids = PIDS;
const mine = workspace.windowList().filter(w => pids.includes(w.pid) && w.normalWindow);
let step = 0;
const timer = new QTimer();
timer.interval = 900;
timer.timeout.connect(() => {
    if (step >= STEPS || !mine.length) {
        timer.stop();
        mine.forEach(w => { try { w.fullScreen = false; w.minimized = false; } catch (e) {} });
        return;
    }
    const w = mine[Math.floor(step / 6) % mine.length];
    try {
        switch (step % 6) {
        case 0: w.minimized = true; break;
        case 1: w.minimized = false; workspace.activeWindow = w; break;
        case 2: w.setMaximize(true, true); break;
        case 3: w.setMaximize(false, false); break;
        case 4: w.fullScreen = true; break;
        case 5: w.fullScreen = false; break;
        }
    } catch (e) { print("airly-benchmark: " + e); }
    step++;
});
timer.start();
print("airly-benchmark: windows " + mine.length);
