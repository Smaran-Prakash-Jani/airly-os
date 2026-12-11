// Airly OS 0.2, for menu bars made by 0.1: the clock becomes Airly's own (components/clock), which
// shows notifications as banners and opens Notification Centre, and Plasma's notifications item
// leaves the tray so notifications aren't shown twice. Run live by migrate-shell, once per user.

for (const bar of panels()) {
    const widgets = bar.widgets();
    const clock = widgets.find(widget => widget.type === "org.kde.plasma.digitalclock");
    if (!clock || widgets.some(widget => widget.type === "org.airlyos.clock")) {
        continue;
    }
    // A new widget goes at the end of the bar: the ones after the old clock (the little space at
    // the end) come off and go back after the new clock, with their settings.
    const after = widgets.slice(widgets.indexOf(clock) + 1).map(widget => {
        widget.currentConfigGroup = ["General"];
        return {
            widget: widget,
            type: widget.type,
            expanding: widget.readConfig("expanding", true),
            length: widget.readConfig("length", 0),
        };
    });
    clock.remove();
    after.forEach(entry => entry.widget.remove());
    bar.addWidget("org.airlyos.clock");
    for (const entry of after) {
        const widget = bar.addWidget(entry.type);
        if (entry.type === "org.kde.plasma.panelspacer") {
            widget.currentConfigGroup = ["General"];
            widget.writeConfig("expanding", entry.expanding);
            widget.writeConfig("length", entry.length);
        }
    }

    for (const tray of widgets.filter(widget => widget.type === "org.kde.plasma.systemtray")) {
        tray.currentConfigGroup = ["General"];
        const drop = items => (items || []).filter(item => item !== "org.kde.plasma.notifications");
        tray.writeConfig("extraItems", drop(tray.readConfig("extraItems", [])));
        tray.writeConfig("shownItems", drop(tray.readConfig("shownItems", [])));
    }
}
