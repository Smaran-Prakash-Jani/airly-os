// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS

#include <QApplication>
#include <QIcon>
#include <QQmlApplicationEngine>

int main(int argc, char *argv[])
{
    // QApplication, not QGuiApplication: Plasma's style for the controls draws with QStyle.
    QApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("airly-benchmark"));
    app.setApplicationDisplayName(QStringLiteral("Benchmark"));
    app.setOrganizationDomain(QStringLiteral("airlyos.org"));
    app.setDesktopFileName(QStringLiteral("org.airlyos.benchmark"));
    app.setWindowIcon(QIcon::fromTheme(QStringLiteral("org.airlyos.benchmark"), QIcon::fromTheme(QStringLiteral("utilities-system-monitor"))));

    QQmlApplicationEngine engine;
    engine.loadFromModule("org.airlyos.benchmark", "Main");
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }
    return app.exec();
}
