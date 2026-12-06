// Vanguard OS default layout: a menu bar along the top and a floating dock at the bottom.
// Plasma runs this once, the first time a user's session starts.

const wallpaper = "file:///usr/share/wallpapers/Vanguard/";
const desktops = desktopsForActivity(currentActivity());
for (let i = 0; i < desktops.length; i++) {
    desktops[i].wallpaperPlugin = "org.kde.image";
    desktops[i].currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    desktops[i].writeConfig("Image", wallpaper);
}

// Menu bar: the Vanguard menu, the active app's menus, then status and the clock.
const bar = new Panel();
bar.location = "top";
bar.height = 2 * Math.floor((gridUnit * 1.6) / 2);
bar.floating = false;
bar.hiding = "none";

const menu = bar.addWidget("org.kde.plasma.kickoff");
menu.currentConfigGroup = ["General"];
menu.writeConfig("icon", "vanguard-os-symbolic");
menu.currentConfigGroup = ["Shortcuts"];
menu.writeConfig("global", "Alt+F1");

bar.addWidget("org.kde.plasma.appmenu");
bar.addWidget("org.kde.plasma.panelspacer");
bar.addWidget("org.kde.plasma.systemtray");

const clock = bar.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("showDate", true);
clock.writeConfig("dateDisplayFormat", "BesideTime");
clock.writeConfig("dateFormat", "custom");
clock.writeConfig("customDateFormat", "ddd d MMM");

// Dock: icons only, centred, floating, and it moves out of the way of windows.
const dock = new Panel();
dock.location = "bottom";
dock.height = 2 * Math.floor((gridUnit * 3.2) / 2);
dock.floating = true;
dock.alignment = "center";
dock.lengthMode = "fit";
dock.hiding = "dodgewindows";

const tasks = dock.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", [
    "applications:org.kde.dolphin.desktop",
    "preferred://browser",
    "applications:org.kde.konsole.desktop",
    "applications:org.kde.discover.desktop",
    "applications:systemsettings.desktop",
]);
tasks.writeConfig("maxStripes", 1);
tasks.writeConfig("indicateAudioStreams", true);
