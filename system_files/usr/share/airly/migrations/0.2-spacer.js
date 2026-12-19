// Airly OS 0.2, for menu bars made before it: Plasma's spaces in the menu bar become Airly's own
// (org.airlyos.spacer), in the same places and sizes. Plasma's fill themselves with the accent
// colour while the desktop is edited. Run live by migrate-shell, once per user.

for (const bar of panels()) {
    for (const old of bar.widgets().filter(widget => widget.type === "org.kde.plasma.panelspacer")) {
        old.currentConfigGroup = ["General"];
        const expanding = old.readConfig("expanding", true);
        const length = old.readConfig("length", -1);
        const index = old.index;
        const space = bar.addWidget("org.airlyos.spacer");
        space.currentConfigGroup = ["General"];
        space.writeConfig("expanding", expanding);
        space.writeConfig("length", length);
        // Into the old one's place first (it moves one along), then the old one goes.
        space.index = index;
        old.remove();
    }
}
