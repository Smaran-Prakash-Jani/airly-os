// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include "saver.h"

#include <KAboutData>
#include <KDBusService>
#include <QCommandLineParser>
#include <QFile>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QTimer>

#include <unistd.h>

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
    // Showing loads the scenes, the video player and the lyrics: about 150 MB that would stay for
    // good. Once the screen saver has gone, the program starts itself afresh, small again.
    QObject::connect(saver, &Saver::activeChanged, saver, [saver] {
        if (saver->active()) {
            return;
        }
        QTimer::singleShot(1500, saver, [saver] {
            if (!saver->active()) {
                QByteArray program = QFile::encodeName(QCoreApplication::applicationFilePath());
                char *const arguments[] = {program.data(), nullptr};
                execv(program.constData(), arguments); // returns only if it failed: carry on as before
            }
        });
    });
    if (parser.isSet(preview)) {
        saver->start();
    }
    return app.exec();
}
