// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#include "dock.h"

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

    KAboutData about(u"vanguard-dock"_s, u"Vanguard Dock"_s, u"0.1"_s, u"The dock and Launchpad of Vanguard OS"_s,
                     KAboutLicense::GPL_V3, u"© 2026 Vanguard OS"_s);
    // The app ID matches org.vanguard.dock.desktop, so the desktop portal and KWin know the dock.
    // (Set here: setApplicationData would otherwise replace it with "org.kde.vanguard-dock".)
    about.setDesktopFileName(u"org.vanguard.dock"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    const QCommandLineOption launchpad(u"launchpad"_s, u"Open or close Launchpad."_s);
    parser.addOption(launchpad);
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    // One dock per session. A second start hands its arguments to the running dock and exits,
    // so `vanguard-dock --launchpad` (a shortcut, the Launchpad search entry) opens Launchpad.
    KDBusService service(KDBusService::Unique);

    QQmlApplicationEngine engine;
    engine.loadFromModule("org.vanguard.dock", "Main");
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }
    auto *dock = engine.singletonInstance<Dock *>("org.vanguard.dock", "Dock");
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
