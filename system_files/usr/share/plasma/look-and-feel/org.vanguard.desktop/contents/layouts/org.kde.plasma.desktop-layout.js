// Vanguard OS default layout: the menu bar along the top. The dock is Vanguard's own program
// (vanguard-dock), not a Plasma panel. Plasma runs this once, the first time a user's session starts.

const wallpaper = "file:///usr/share/wallpapers/VanguardTide/";
const desktops = desktopsForActivity(currentActivity());
for (let i = 0; i < desktops.length; i++) {
    desktops[i].wallpaperPlugin = "org.kde.image";
    desktops[i].currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    desktops[i].writeConfig("Image", wallpaper);
}

// Menu bar: the Vanguard menu and the front app's name, that app's menus, then status and the clock.
const bar = new Panel();
bar.location = "top";
bar.height = 2 * Math.floor((gridUnit * 1.6) / 2);
bar.floating = false;
bar.hiding = "none";

bar.addWidget("org.vanguard.menubar");

bar.addWidget("org.kde.plasma.appmenu");
bar.addWidget("org.kde.plasma.panelspacer");
// Like a Mac, sound, brightness, Bluetooth and drives stay out of the menu bar: the Control
// Centre and Dolphin cover them. They keep running, so the volume and brightness keys work.
const tray = bar.addWidget("org.kde.plasma.systemtray");
tray.currentConfigGroup = ["General"];
tray.writeConfig("hiddenItems", "org.kde.plasma.volume,org.kde.plasma.brightness,org.kde.plasma.bluetooth,org.kde.plasma.devicenotifier");
// Search, like Spotlight; Plasma gives it the Meta key (see components/search).
bar.addWidget("org.vanguard.search");
bar.addWidget("org.vanguard.controlcentre");

const clock = bar.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("showDate", true);
clock.writeConfig("dateDisplayFormat", "BesideTime");
clock.writeConfig("dateFormat", "custom");
clock.writeConfig("customDateFormat", "ddd d MMM");
