// Vanguard OS default layout: the menu bar along the top. The dock is Vanguard's own program
// (vanguard-dock), not a Plasma panel. Plasma runs this once, the first time a user's session starts.

const wallpaper = "file:///usr/share/wallpapers/VanguardTide/";
const desktops = desktopsForActivity(currentActivity());
for (let i = 0; i < desktops.length; i++) {
    desktops[i].wallpaperPlugin = "org.kde.image";
    desktops[i].currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    desktops[i].writeConfig("Image", wallpaper);
    // Desktop icons line up from the top right, downwards, as on a Mac; the widgets have the left.
    desktops[i].currentConfigGroup = ["General"];
    desktops[i].writeConfig("arrangement", 1);
    desktops[i].writeConfig("alignment", 1);
}

// Widgets on the desktop, like macOS Tahoe's: in the top left corner below the menu bar (Control
// Centre opens on the right), the weather across the top, the clock and the system rings side by
// side under it, then the calendar. Plasma snaps them to its grid, so the gaps are generous enough
// that none is pushed elsewhere. Right-click the desktop to add more.
for (let i = 0; i < desktops.length; i++) {
    const desktop = desktops[i];
    if (desktop.screen < 0) {
        continue;
    }
    const unit = Math.round(gridUnit * 9); // a small widget, square
    const gap = Math.round(gridUnit * 2);
    const left = Math.round(gridUnit * 1.2);
    const top = Math.round(gridUnit * 2.6);
    desktop.addWidget("org.vanguard.widget.weather", left, top, 2 * unit + gap, unit);
    desktop.addWidget("org.vanguard.widget.clock", left, top + unit + gap, unit, unit);
    desktop.addWidget("org.vanguard.widget.system", left + unit + gap, top + unit + gap, unit, unit);
    desktop.addWidget("org.vanguard.widget.calendar", left, top + 2 * (unit + gap), 2 * unit + gap, unit);
}

// Menu bar: the Vanguard menu and the front app's name, that app's menus, then status and the clock.
const bar = new Panel();
bar.location = "top";
// 28 px at the standard font size: room around the text, like a Mac's menu bar.
bar.height = 2 * Math.round((gridUnit * 1.75) / 2);
bar.floating = false;
bar.hiding = "none";
// See-through, like macOS Tahoe's menu bar, even while a window is maximised (Plasma would turn
// it solid then). The theme draws no fill and the glass effect no glass behind it (an option in
// Appearance brings the glass back); the text takes black or white from the picture behind it.
bar.opacity = "translucent";

bar.addWidget("org.vanguard.menubar");

bar.addWidget("org.kde.plasma.appmenu");
bar.addWidget("org.kde.plasma.panelspacer");

// Status, like a Mac's menu bar, left to right: other apps' icons (and notifications), the
// running cat, then the battery and Wi-Fi, drawn like a Mac's (components/status). Keyboard
// layout and the camera light appear only while needed. Sound, brightness, Bluetooth, media and
// drives live in Control Centre instead, and their keys are handled by background services
// (audio shortcuts, PowerDevil), so nothing waits behind an arrow.
const tray = bar.addWidget("org.kde.plasma.systemtray");
tray.currentConfigGroup = ["General"];
// Every widget installed counts as known, so the tray doesn't add new status items by itself
// (Plasma 6.8 would add weather and dwell clicking, which wait behind an arrow when idle).
const trayItems = [
    "org.kde.plasma.notifications", "org.kde.plasma.keyboardlayout", "org.kde.plasma.cameraindicator",
];
const notInTray = [
    "org.kde.plasma.battery", "org.kde.plasma.networkmanagement",
    "org.kde.plasma.volume", "org.kde.plasma.brightness", "org.kde.plasma.bluetooth",
    "org.kde.plasma.devicenotifier", "org.kde.plasma.mediacontroller", "org.kde.plasma.clipboard",
    "org.kde.plasma.keyboardindicator", "org.kde.plasma.printmanager", "org.kde.plasma.vault",
    "org.kde.plasma.manage-inputmethod", "org.kde.kdeconnect", "org.kde.kscreen",
    "org.kde.plasma.nightlight",
];
tray.writeConfig("knownItems", Array.from(new Set(knownWidgetTypes.concat(trayItems, notInTray))));
tray.writeConfig("extraItems", trayItems);
tray.writeConfig("shownItems", ["org.kde.plasma.notifications"]);
tray.writeConfig("hiddenItems", []);
// The tray tucks idle ("passive") icons behind an arrow. Xwayland Video Bridge, which lets older
// apps share Wayland windows, keeps one there; it works the same without its icon. (Showing all
// items would bring it back, so the tray keeps its usual rule; keyboard layout and the camera
// light are hidden outright while idle, so no arrow comes from them.)
tray.writeConfig("disabledStatusNotifiers", ["Xwayland Video Bridge"]);

bar.addWidget("org.vanguard.runner");
bar.addWidget("org.vanguard.status.battery");
bar.addWidget("org.vanguard.status.network");

// Search, like Spotlight; Plasma gives it the Meta key (see components/search).
bar.addWidget("org.vanguard.search");
bar.addWidget("org.vanguard.controlcentre");

const clock = bar.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("showDate", true);
clock.writeConfig("dateDisplayFormat", "BesideTime");
clock.writeConfig("dateFormat", "custom");
clock.writeConfig("customDateFormat", "ddd d MMM");
// The same type as the menus, rather than text stretched to the bar's height.
clock.writeConfig("autoFontAndSize", false);
clock.writeConfig("fontFamily", "Inter");
clock.writeConfig("fontSize", 10);
clock.writeConfig("fontWeight", 400);
// A little room after the clock, like the logo's on the left.
const end = bar.addWidget("org.kde.plasma.panelspacer");
end.currentConfigGroup = ["General"];
end.writeConfig("expanding", false);
end.writeConfig("length", 6);
