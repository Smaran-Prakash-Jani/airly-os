// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "dock.h"
#include "iconstyle.h"

#include <KAboutData>
#include <KDBusService>
#include <QCommandLineParser>
#include <QGuiApplication>
#include <QQmlApplicationEngine>

using namespace Qt::StringLiterals;

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    app.setQuitOnLastWindowClosed(false);

    KAboutData about(u"airly-dock"_s, u"Airly Dock"_s, u"0.1"_s, u"The dock and Launchpad of Airly OS"_s,
                     KAboutLicense::GPL_V3, u"© 2026 Airly OS"_s);
    // The app ID matches org.airlyos.dock.desktop, so the desktop portal and KWin know the dock.
    // (Set here: setApplicationData would otherwise replace it with "org.kde.airly-dock".)
    about.setDesktopFileName(u"org.airlyos.dock"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    const QCommandLineOption launchpad(u"launchpad"_s, u"Open or close Launchpad."_s);
    parser.addOption(launchpad);
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    // One dock per session. A second start hands its arguments to the running dock and exits,
    // so `airly-dock --launchpad` (a shortcut, the Launchpad search entry) opens Launchpad.
    KDBusService service(KDBusService::Unique);

    // Keeps the app icons tinted across light and dark when Appearance says so.
    IconStyle iconStyle;

    QQmlApplicationEngine engine;
    engine.loadFromModule("org.airlyos.dock", "Main");
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }
    auto *dock = engine.singletonInstance<Dock *>("org.airlyos.dock", "Dock");
    QObject::connect(&iconStyle, &IconStyle::iconThemeChanged, dock, &Dock::reloadIcons);
    QObject::connect(&service, &KDBusService::activateRequested, dock, [dock](const QStringList &arguments) {
        if (arguments.contains(u"--launchpad"_s)) {
            Q_EMIT dock->launchpadRequested();
        }
    });
    if (parser.isSet(launchpad)) {
        Q_EMIT dock->launchpadRequested();
    }
    return app.exec();
}
