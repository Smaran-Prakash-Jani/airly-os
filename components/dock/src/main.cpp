// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#include <KAboutData>
#include <KDBusService>
#include <QGuiApplication>
#include <QQmlApplicationEngine>

using namespace Qt::StringLiterals;

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    app.setQuitOnLastWindowClosed(false);
    QGuiApplication::setDesktopFileName(u"org.vanguard.dock"_s);

    KAboutData about(u"vanguard-dock"_s, u"Vanguard Dock"_s, u"0.1"_s, u"The dock and Launchpad of Vanguard OS"_s,
                     KAboutLicense::GPL_V3, u"© 2026 Vanguard OS"_s);
    KAboutData::setApplicationData(about);

    // One dock per session; a second start just exits.
    KDBusService service(KDBusService::Unique);

    QQmlApplicationEngine engine;
    engine.loadFromModule("org.vanguard.dock", "Main");
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }
    return app.exec();
}
