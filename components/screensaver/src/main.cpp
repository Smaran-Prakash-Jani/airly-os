// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "saver.h"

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

    KAboutData about(u"airly-screensaver"_s, u"Airly Screen Saver"_s, u"0.1"_s,
                     u"Pixel snow or an ASCII scene over every screen while the computer is left alone"_s, KAboutLicense::GPL_V3,
                     u"© 2026 Airly OS"_s);
    about.setDesktopFileName(u"org.airlyos.screensaver"_s);
    KAboutData::setApplicationData(about);

    QCommandLineParser parser;
    const QCommandLineOption preview(u"preview"_s, u"Show the screen saver now, until the next key, click or movement."_s);
    parser.addOption(preview);
    about.setupCommandLine(&parser);
    parser.process(app);
    about.processCommandLine(&parser);

    // One per session. A second start hands its arguments to the running one and exits, so
    // `airly-screensaver --preview` (System Settings) shows the screen saver straight away.
    KDBusService service(KDBusService::Unique);

    QQmlApplicationEngine engine;
    engine.loadFromModule("org.airlyos.screensaver", "Main");
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }
    auto *saver = engine.singletonInstance<Saver *>("org.airlyos.screensaver", "Saver");
    QObject::connect(&service, &KDBusService::activateRequested, saver, [saver](const QStringList &arguments) {
        if (arguments.contains(u"--preview"_s)) {
            saver->start();
        }
    });
    if (parser.isSet(preview)) {
        saver->start();
    }
    return app.exec();
}
