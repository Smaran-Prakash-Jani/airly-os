// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

// A screen plugged in gets a Mac-like scale (see /usr/libexec/vanguard/display-scale), the first
// time it is seen. At login the service runs by itself.
workspace.screensChanged.connect(() => {
    callDBus("org.freedesktop.systemd1", "/org/freedesktop/systemd1", "org.freedesktop.systemd1.Manager",
             "StartUnit", "vanguard-display-scale.service", "replace");
});
